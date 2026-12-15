import AVFoundation
import CoreAudio
#if canImport(Shared)
import Shared
#endif

/// Music.app が鳴らしている音を、Core Audio の process tap (macOS 14.2 から) で拾う。
/// ファイルを持たない曲 (Apple Music・iCloud ミュージックライブラリ) の BPM を推定するのに使う。
///
/// Music.app の出力だけを拾い、ほかのアプリの音やマイクは拾わない。スピーカーへの出力は
/// そのまま (消音しない)。拾った音は `TempoEstimator.sampleRate` のモノラルにして、
/// 直近の 40 秒ぶんだけを持つ。
///
/// 初回は、SwiftBar にシステムオーディオ録音を許可するかを macOS が尋ねる。許可されて
/// いないと、tap は作れても無音しか届かない (エラーにはならない)。
@available(macOS 14.2, *)
final class MusicAudioTap {
    private static let logger = makeLogger("nowplaying")
    private static let keptSeconds = 40.0

    private var tapID = AudioObjectID(kAudioObjectUnknown)
    private var aggregateID = AudioObjectID(kAudioObjectUnknown)
    private var procID: AudioDeviceIOProcID?
    /// 届いた音を変換して貯める処理は、Core Audio の入出力のスレッドではなく、このキューで行う
    private let queue = DispatchQueue(label: "dev.delphinus.swiftbar-cards.nowplaying.tap")
    private var converter: AVAudioConverter?
    private var inputFormat: AVAudioFormat?
    /// 音は Core Audio のスレッドで届き、読むのはメインスレッドなので、鍵をかけて渡す
    private let lock = NSLock()
    private var buffer: [Float] = []
    private var received = 0

    /// 直近の音 (最大 40 秒)
    var samples: [Float] {
        lock.lock()
        defer { lock.unlock() }
        return buffer
    }

    /// 拾い始めてから届いた音の長さ (秒)
    var receivedSeconds: Double {
        lock.lock()
        defer { lock.unlock() }
        return Double(received) / TempoEstimator.sampleRate
    }

    /// Music.app の音を拾い始める。Music.app が音を出す準備をしていない (起動直後など) と失敗する
    init?(pid: pid_t) {
        guard start(pid: pid) else {
            stop()
            return nil
        }
    }

    deinit { stop() }

    private func start(pid: pid_t) -> Bool {
        guard let process = Self.processObject(pid: pid) else { return false }
        let description = CATapDescription(stereoMixdownOfProcesses: [process])
        description.uuid = UUID()
        description.isPrivate = true
        description.muteBehavior = .unmuted
        guard check(AudioHardwareCreateProcessTap(description, &tapID), "tap を作れない") else { return false }

        var address = AudioObjectPropertyAddress(mSelector: kAudioTapPropertyFormat, mScope: kAudioObjectPropertyScopeGlobal,
                                                 mElement: kAudioObjectPropertyElementMain)
        var stream = AudioStreamBasicDescription()
        var size = UInt32(MemoryLayout<AudioStreamBasicDescription>.size)
        guard check(AudioObjectGetPropertyData(tapID, &address, 0, nil, &size, &stream), "tap の形式を読めない"),
              let format = AVAudioFormat(streamDescription: &stream),
              let outFormat = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: TempoEstimator.sampleRate,
                                            channels: 1, interleaved: false)
        else { return false }
        inputFormat = format
        converter = AVAudioConverter(from: format, to: outFormat)

        // tap は、それを入力に持つ (このプロセスだけに見える) 集約デバイスを作って読む
        let aggregate: [String: Any] = [
            kAudioAggregateDeviceNameKey: "swiftbar-cards nowplaying",
            kAudioAggregateDeviceUIDKey: UUID().uuidString,
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceIsStackedKey: false,
            kAudioAggregateDeviceTapAutoStartKey: true,
            kAudioAggregateDeviceTapListKey: [[kAudioSubTapUIDKey: description.uuid.uuidString]],
        ]
        guard check(AudioHardwareCreateAggregateDevice(aggregate as CFDictionary, &aggregateID), "集約デバイスを作れない"),
              check(AudioDeviceCreateIOProcIDWithBlock(&procID, aggregateID, queue) { [weak self] _, input, _, _, _ in
                  self?.receive(input)
              }, "IOProc を作れない"),
              check(AudioDeviceStart(aggregateID, procID), "集約デバイスを始められない")
        else { return false }
        return true
    }

    func stop() {
        if aggregateID != kAudioObjectUnknown {
            AudioDeviceStop(aggregateID, procID)
            if let procID { AudioDeviceDestroyIOProcID(aggregateID, procID) }
            AudioHardwareDestroyAggregateDevice(aggregateID)
            aggregateID = AudioObjectID(kAudioObjectUnknown)
            procID = nil
        }
        if tapID != kAudioObjectUnknown {
            AudioHardwareDestroyProcessTap(tapID)
            tapID = AudioObjectID(kAudioObjectUnknown)
        }
    }

    /// Core Audio のスレッドで呼ばれる。モノラルの 11025 Hz にして貯める
    private func receive(_ data: UnsafePointer<AudioBufferList>) {
        guard let inputFormat, let converter,
              let input = AVAudioPCMBuffer(pcmFormat: inputFormat, bufferListNoCopy: data, deallocator: nil),
              let output = AVAudioPCMBuffer(pcmFormat: converter.outputFormat,
                                            frameCapacity: AVAudioFrameCount(Double(input.frameLength) * TempoEstimator.sampleRate / inputFormat.sampleRate) + 64)
        else { return }
        var given = false
        converter.convert(to: output, error: nil) { _, status in
            if given {
                // 続きはまだ無い (次に届いたときに渡す)。endOfStream にすると変換器が閉じる
                status.pointee = .noDataNow
                return nil
            }
            given = true
            status.pointee = .haveData
            return input
        }
        let chunk = UnsafeBufferPointer(start: output.floatChannelData![0], count: Int(output.frameLength))
        lock.lock()
        buffer.append(contentsOf: chunk)
        received += chunk.count
        let kept = Int(Self.keptSeconds * TempoEstimator.sampleRate)
        if buffer.count > kept * 3 / 2 { buffer.removeFirst(buffer.count - kept) }
        lock.unlock()
    }

    /// プロセス ID から Core Audio のプロセスのオブジェクトを引く。音を出したことの無いプロセスは引けない
    private static func processObject(pid: pid_t) -> AudioObjectID? {
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyTranslatePIDToProcessObject,
                                                 mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var pid = pid
        var object = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        let status = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address,
                                                UInt32(MemoryLayout<pid_t>.size), &pid, &size, &object)
        guard status == noErr, object != kAudioObjectUnknown else {
            logger.error("Music.app の Core Audio のプロセスを引けない (\(status))")
            return nil
        }
        return object
    }

    private func check(_ status: OSStatus, _ message: String) -> Bool {
        if status != noErr { Self.logger.error("\(message) (\(status))") }
        return status == noErr
    }
}
