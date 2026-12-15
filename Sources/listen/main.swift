// nowplaying が使う、Music.app が鳴らしている音を拾うプログラム。ファイルを持たない曲
// (Apple Music・iCloud ミュージックライブラリ) の BPM を推定するのに使う。
//
// 音は Core Audio の process tap (macOS 14.2 から) で拾う。これにはシステムオーディオ録音の
// 許可が要るが、SwiftBar から起動したプログラムが求めると macOS は SwiftBar の許可として
// 扱い、SwiftBar は用途の説明 (Info.plist の NSAudioCaptureUsageDescription) を持って
// いないので、尋ねることすらせずに断る。そこで locate と同じく .app の形にして
// (scripts/lib.sh の build_app)、NSWorkspace で起動してもらう。こうすると自分の許可を持てる。
//
//   open -g -n -a <.app> --args <Music.app の PID> <出力先> <最長の秒数>
//
// 拾った音は 11025 Hz のモノラルの Float32 (リトルエンディアン) にして、出力先のファイルに
// 書き足していく。BPM の推定は nowplaying が行う (推定を直すたびにこの .app がビルドし
// 直されて、許可が外れないようにするため)。次のどれかで終わる:
// - 出力先のファイルが消えた (nowplaying が、もう要らないときに消す)
// - 最長の秒数が経った
// - Music.app が終了した
//
// 初回は許可を求めるダイアログが出る。許可されていないと、tap は作れても無音しか届かない。

import AVFoundation
import CoreAudio
import os

let logger = Logger(subsystem: "dev.delphinus.swiftbar-cards", category: "listen")
let sampleRate = 11025.0

let args = CommandLine.arguments
guard args.count >= 4, let pid = pid_t(args[1]), let maxSeconds = Double(args[3]) else {
    FileHandle.standardError.write("usage: listen <Music.app の PID> <出力先> <最長の秒数>\n".data(using: .utf8)!)
    exit(2)
}
let output = URL(fileURLWithPath: args[2])
guard let handle = try? FileHandle(forWritingTo: output) else {
    // nowplaying が先に空のファイルを作っておく。無ければもう要らないということ
    exit(0)
}

func fail(_ message: String, _ status: OSStatus) -> Never {
    logger.error("\(message, privacy: .public) (\(status))")
    exit(1)
}

/// 音を拾い、終わる条件がそろったら終わる
@available(macOS 14.2, *)
func listen(pid: pid_t, output: URL, handle: FileHandle, maxSeconds: Double) -> Never {
    // Music.app の Core Audio のプロセスのオブジェクト
    var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyTranslatePIDToProcessObject,
                                             mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    var musicPID = pid
    var process = AudioObjectID(kAudioObjectUnknown)
    var size = UInt32(MemoryLayout<AudioObjectID>.size)
    var status = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address,
                                            UInt32(MemoryLayout<pid_t>.size), &musicPID, &size, &process)
    guard status == noErr, process != kAudioObjectUnknown else { fail("Music.app の Core Audio のプロセスを引けない", status) }

    // Music.app の出力だけを拾う tap。スピーカーへの出力はそのまま (消音しない)
    let description = CATapDescription(stereoMixdownOfProcesses: [process])
    description.uuid = UUID()
    description.isPrivate = true
    description.muteBehavior = .unmuted
    var tapID = AudioObjectID(kAudioObjectUnknown)
    status = AudioHardwareCreateProcessTap(description, &tapID)
    guard status == noErr else { fail("tap を作れない", status) }

    address = AudioObjectPropertyAddress(mSelector: kAudioTapPropertyFormat, mScope: kAudioObjectPropertyScopeGlobal,
                                         mElement: kAudioObjectPropertyElementMain)
    var stream = AudioStreamBasicDescription()
    size = UInt32(MemoryLayout<AudioStreamBasicDescription>.size)
    status = AudioObjectGetPropertyData(tapID, &address, 0, nil, &size, &stream)
    guard status == noErr, let inputFormat = AVAudioFormat(streamDescription: &stream),
          let outputFormat = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: sampleRate, channels: 1, interleaved: false),
          let converter = AVAudioConverter(from: inputFormat, to: outputFormat)
    else { fail("tap の形式を読めない", status) }

    // tap は、それを入力に持つ (このプロセスだけに見える) 集約デバイスを作って読む
    let aggregate: [String: Any] = [
        kAudioAggregateDeviceNameKey: "swiftbar-cards listen",
        kAudioAggregateDeviceUIDKey: UUID().uuidString,
        kAudioAggregateDeviceIsPrivateKey: true,
        kAudioAggregateDeviceIsStackedKey: false,
        kAudioAggregateDeviceTapAutoStartKey: true,
        kAudioAggregateDeviceTapListKey: [[kAudioSubTapUIDKey: description.uuid.uuidString]],
    ]
    var aggregateID = AudioObjectID(kAudioObjectUnknown)
    status = AudioHardwareCreateAggregateDevice(aggregate as CFDictionary, &aggregateID)
    guard status == noErr else { fail("集約デバイスを作れない", status) }

    // 届いた音を変換して書く処理は、Core Audio の入出力のスレッドではなく、このキューで行う
    let queue = DispatchQueue(label: "dev.delphinus.swiftbar-cards.listen")
    var procID: AudioDeviceIOProcID?
    status = AudioDeviceCreateIOProcIDWithBlock(&procID, aggregateID, queue) { _, data, _, _, _ in
        guard let input = AVAudioPCMBuffer(pcmFormat: inputFormat, bufferListNoCopy: data, deallocator: nil),
              let converted = AVAudioPCMBuffer(pcmFormat: outputFormat,
                                               frameCapacity: AVAudioFrameCount(Double(input.frameLength) * sampleRate / inputFormat.sampleRate) + 64)
        else { return }
        var given = false
        converter.convert(to: converted, error: nil) { _, inputStatus in
            if given {
                // 続きはまだ無い (次に届いたときに渡す)。endOfStream にすると変換器が閉じる
                inputStatus.pointee = .noDataNow
                return nil
            }
            given = true
            inputStatus.pointee = .haveData
            return input
        }
        let bytes = Data(bytes: converted.floatChannelData![0], count: Int(converted.frameLength) * MemoryLayout<Float>.size)
        try? handle.write(contentsOf: bytes)
    }
    guard status == noErr else { fail("IOProc を作れない", status) }
    status = AudioDeviceStart(aggregateID, procID)
    guard status == noErr else { fail("集約デバイスを始められない", status) }

    // 1 秒ごとに、終わる条件を見る
    let started = Date()
    while true {
        Thread.sleep(forTimeInterval: 1)
        if !FileManager.default.fileExists(atPath: output.path) { break }
        if Date().timeIntervalSince(started) >= maxSeconds { break }
        if kill(pid, 0) != 0 { break }
    }
    AudioDeviceStop(aggregateID, procID)
    if let procID { AudioDeviceDestroyIOProcID(aggregateID, procID) }
    AudioHardwareDestroyAggregateDevice(aggregateID)
    AudioHardwareDestroyProcessTap(tapID)
    exit(0)
}

if #available(macOS 14.2, *) {
    listen(pid: pid, output: output, handle: handle, maxSeconds: maxSeconds)
}
logger.error("process tap は macOS 14.2 から")
exit(1)
