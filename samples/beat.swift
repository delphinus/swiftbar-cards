// nowplaying の BPM の推定を確かめるための、指定した速さのドラムの音を作る。
//   swift samples/beat.swift <BPM> <出力先.wav>
// 拍の頭にキック (減衰する 55 Hz の正弦波)、裏拍にハイハット (短いノイズ)、2・4 拍目に
// 控えめなスネアを置き、ずっと鳴り続ける和音を重ねる。長さは 40 秒。
//
// スネアを強くすると 2 拍の周期が目立ち、半分の速さと推定されやすくなる (174 が 87 になる)。
// 180 以上は、この音では控えめにしても半分になる。実際の曲では 170〜180 も正しく出るので、
// 推定器はこの音に合わせず、テストは 128・140・174 で行う。
import AVFoundation

let arguments = CommandLine.arguments
guard arguments.count == 3, let bpm = Double(arguments[1]) else {
    FileHandle.standardError.write("usage: beat.swift <BPM> <出力先.wav>\n".data(using: .utf8)!)
    exit(2)
}
let sampleRate = 44100.0
let seconds = 40.0
let count = Int(sampleRate * seconds)
var samples = [Float](repeating: 0, count: count)
let beat = 60 / bpm

// 毎回同じ音になるよう、ノイズは決まった種から作る
var seed: UInt32 = 1
func noise() -> Float {
    seed = seed &* 1_664_525 &+ 1_013_904_223
    return Float(seed >> 8) / Float(1 << 24) * 2 - 1
}

func add(at time: Double, length: Double, _ sound: (Double) -> Float) {
    let start = Int(time * sampleRate)
    for i in 0 ..< Int(length * sampleRate) where start + i < count {
        samples[start + i] += sound(Double(i) / sampleRate)
    }
}

var index = 0
var time = 0.0
while time < seconds {
    add(at: time, length: 0.25) { t in Float(sin(2 * .pi * 55 * t) * exp(-t * 18)) * 0.8 }
    add(at: time + beat / 2, length: 0.05) { t in noise() * Float(exp(-t * 80)) * 0.25 }
    if index % 2 == 1 {
        add(at: time, length: 0.15) { t in noise() * Float(exp(-t * 30)) * 0.15 }
    }
    index += 1
    time += beat
}
for i in 0 ..< count {
    let t = Double(i) / sampleRate
    samples[i] += Float(sin(2 * .pi * 220 * t) + sin(2 * .pi * 277.18 * t) + sin(2 * .pi * 329.63 * t)) * 0.05
}

let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1)!
let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(count))!
buffer.frameLength = AVAudioFrameCount(count)
samples.withUnsafeBufferPointer { buffer.floatChannelData![0].update(from: $0.baseAddress!, count: count) }
// AVAudioFile はオブジェクトが解放されたときにヘッダを書いて閉じる。トップレベルの変数は
// 終了するまで解放されないので、関数の中で書く
func write() throws {
    let file = try AVAudioFile(forWriting: URL(fileURLWithPath: arguments[2]), settings: format.settings)
    try file.write(from: buffer)
}
try write()
