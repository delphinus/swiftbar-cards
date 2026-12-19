import Accelerate
import AVFoundation

/// 曲の音から BPM を推定する。
///
/// 1. 音を 11025 Hz のモノラルにし、短時間フーリエ変換の対数振幅が増えた分の和
///    (spectral flux) を並べる。音の立ち上がり (キックやハイハット) で大きくなる。
/// 2. その自己相関を取る。拍の間隔だけずらしたところで山になる。
/// 3. 60〜200 BPM の候補ごとに、その間隔と 2 倍・4 倍・半分の間隔の山の高さを足して
///    点数を付け、速さの事前分布 (130 BPM を中心にした対数正規分布) を掛けて選ぶ。
///    倍・半分の取り違え (85 と 170 など) は事前分布で決まる。ハードコアなどのジャンルでは
///    中心を 175 にする (centerBPM(genre:))。
/// 4. 選んだ間隔の 8 倍・4 倍…の近くで自己相関の山を探し、頂点を放物線で補間して
///    割り戻す。遠い山ほど 1 フレームの誤差が割り戻したあとで小さくなるので、0.1 BPM ほどの精度になる。
///
/// 58988-mac のライブラリで BPM のタグが付いた 84 曲 (トランス・ハードコア・ユーロビート
/// など) で試し、倍・半分の違いを除いて 82 曲が ±1 BPM 以内に入った。
enum TempoEstimator {
    static let sampleRate = 11025.0
    private static let frameSize = 1024
    private static let hop = 128
    /// 立ち上がりの強さを 1 秒に何個並べるか (約 86)
    private static var frameRate: Double { sampleRate / Double(hop) }

    /// 事前分布の既定の中心
    static let defaultCenterBPM = 130.0

    /// ジャンルの名前に含まれていたら事前分布の中心を変える語 (小文字で比べる) と、その中心。
    ///
    /// 130 を中心にすると、87.5 と 175 の重みの差は 1 割ほどしかない。ハードコアや DnB は
    /// 2 拍で一回りする刻みが強く、自己相関では半分の速さのほうが高く出やすいので、その差では
    /// 足りず、170〜180 の曲が 85〜90 と出ていた (2026-12 に Hardcore の 23 曲中 2 曲)。
    /// 中心を 175 にすると、87.5 の重みは 175 の半分ほどになる。
    /// トランス (120〜140 が多い) は既定の 130 のままでよい。
    private static let genreCenters: [(keywords: [String], center: Double)] = [
        (["hardcore", "ハードコア", "gabber", "drum & bass", "drum and bass", "drum'n'bass", "drum n bass",
          "dnb", "jungle", "ジャングル", "ドラムンベース"], 175),
    ]

    /// 曲のジャンルに合わせた事前分布の中心。表に無いジャンル (空も含む) は既定の 130
    static func centerBPM(genre: String) -> Double {
        let name = genre.lowercased()
        return genreCenters.first { $0.keywords.contains(where: name.contains) }?.center ?? defaultCenterBPM
    }

    struct Estimate {
        let bpm: Double
        /// 1 位の点数と、1 位の ±4% の外での最高点との比。大きいほど確か
        let confidence: Double
    }

    /// `samples` は `sampleRate` のモノラル。8 秒より短ければ nil
    static func estimate(samples: [Float], minBPM: Double = 60, maxBPM: Double = 200, centerBPM: Double = defaultCenterBPM) -> Estimate? {
        let envelope = onsetEnvelope(samples)
        guard envelope.count > Int(frameRate * 8) else { return nil }
        let acf = autocorrelation(envelope, maxLag: Int(frameRate * 60 / minBPM * 2) + 2)
        guard !acf.isEmpty else { return nil }

        func value(at lag: Double) -> Double {
            let i = Int(lag)
            guard i >= 0, i + 1 < acf.count else { return 0 }
            let f = lag - Double(i)
            return Double(acf[i]) * (1 - f) + Double(acf[i + 1]) * f
        }
        // 拍の揺れに強いよう、前後 1 フレームの最大を取る
        func peak(_ lag: Double) -> Double {
            max(value(at: lag - 1), value(at: lag), value(at: lag + 1))
        }

        var scores: [(bpm: Double, score: Double)] = []
        var bpm = minBPM
        while bpm <= maxBPM {
            let lag = frameRate * 60 / bpm
            let score = peak(lag) + 0.5 * peak(lag * 2) + 0.25 * peak(lag * 4) + 0.25 * peak(lag / 2)
            let octaves = log2(bpm / centerBPM)
            let prior = exp(-0.5 * pow(octaves / 0.9, 2))
            scores.append((bpm, max(0, score) * prior))
            bpm += 0.1
        }
        guard let best = scores.max(by: { $0.score < $1.score }), best.score > 0 else { return nil }
        let second = scores.filter { abs($0.bpm / best.bpm - 1) > 0.04 }.max(by: { $0.score < $1.score })?.score ?? 0

        let lag = frameRate * 60 / best.bpm
        var refined = lag
        for k in [8.0, 4.0, 2.0, 1.0] {
            let low = Int(lag * k * 0.97), high = Int(lag * k * 1.03) + 1
            guard low >= 1, high + 1 < acf.count else { continue }
            var top = low
            for i in low ... high where acf[i] > acf[top] { top = i }
            guard top > low, top < high, acf[top] > 0.05 else { continue }
            let a = Double(acf[top - 1]), b = Double(acf[top]), c = Double(acf[top + 1])
            let denominator = a - 2 * b + c
            refined = (Double(top) + (denominator != 0 ? 0.5 * (a - c) / denominator : 0)) / k
            break
        }
        return Estimate(bpm: frameRate * 60 / refined, confidence: second > 0 ? best.score / second : .infinity)
    }

    /// 音のファイルから推定する。イントロやブレイクに拍が無い曲があるので、曲の 1/4・1/2・3/4 の
    /// 位置から 30 秒ずつ読んでそれぞれ推定し、互いに 2% 以内で揃った数がいちばん多いものを選ぶ。
    /// 揃ったものが無ければ、確かさがいちばん高いもの
    static func estimate(fileURL: URL, centerBPM: Double = defaultCenterBPM) throws -> Estimate? {
        let file = try AVAudioFile(forReading: fileURL)
        let duration = Double(file.length) / file.processingFormat.sampleRate
        let length = min(30, duration)
        // 曲の終わりを越えて読むと失敗するので、読む範囲を曲の中に収める
        let starts = duration > 60
            ? [0.25, 0.5, 0.75].map { min(max(0, duration * $0 - length / 2), duration - length) }
            : [0]
        let estimates = try starts.compactMap { start in
            try estimate(samples: read(file, from: start, length: length), centerBPM: centerBPM)
        }
        func agreeing(_ e: Estimate) -> [Estimate] { estimates.filter { abs($0.bpm / e.bpm - 1) < 0.02 } }
        guard let best = estimates.max(by: { (agreeing($0).count, $0.confidence) < (agreeing($1).count, $1.confidence) })
        else { return nil }
        let group = agreeing(best)
        return Estimate(bpm: group.map(\.bpm).reduce(0, +) / Double(group.count), confidence: best.confidence)
    }

    /// 推定の多数決。互いに 2% 以内のものをまとめ、数のいちばん多いもの (同じ数なら確からしさの
    /// 和が大きいもの) の平均を返す。イントロやブレイクで半分の速さが続いても、拍のある
    /// 部分のほうが長ければそちらになる
    static func majority(_ estimates: [Estimate]) -> Double? {
        func group(_ e: Estimate) -> [Estimate] { estimates.filter { abs($0.bpm / e.bpm - 1) < 0.02 } }
        func rank(_ e: Estimate) -> (Int, Double) {
            let g = group(e)
            return (g.count, g.map(\.confidence).reduce(0, +))
        }
        guard let best = estimates.max(by: { rank($0) < rank($1) }) else { return nil }
        let g = group(best)
        return g.map(\.bpm).reduce(0, +) / Double(g.count)
    }

    /// ファイルの `start` 秒目から `length` 秒を、`sampleRate` のモノラルにして読む
    private static func read(_ file: AVAudioFile, from start: Double, length: Double) throws -> [Float] {
        let inFormat = file.processingFormat
        file.framePosition = AVAudioFramePosition(max(0, start) * inFormat.sampleRate)
        let frames = AVAudioFrameCount(min(AVAudioFramePosition(length * inFormat.sampleRate), file.length - file.framePosition))
        guard let input = AVAudioPCMBuffer(pcmFormat: inFormat, frameCapacity: frames),
              let outFormat = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: sampleRate, channels: 1, interleaved: false),
              let converter = AVAudioConverter(from: inFormat, to: outFormat),
              let output = AVAudioPCMBuffer(pcmFormat: outFormat,
                                            frameCapacity: AVAudioFrameCount(length * sampleRate) + 1024)
        else { return [] }
        try file.read(into: input, frameCount: frames)
        var given = false
        var error: NSError?
        converter.convert(to: output, error: &error) { _, status in
            if given {
                status.pointee = .endOfStream
                return nil
            }
            given = true
            status.pointee = .haveData
            return input
        }
        if let error { throw error }
        return Array(UnsafeBufferPointer(start: output.floatChannelData![0], count: Int(output.frameLength)))
    }

    /// 立ち上がりの強さ (spectral flux)。約 1 秒の移動平均を引き、正の部分だけを残す
    private static func onsetEnvelope(_ samples: [Float]) -> [Float] {
        let n = frameSize
        guard let fft = vDSP.FFT(log2n: vDSP_Length(log2(Double(n))), radix: .radix2, ofType: DSPSplitComplex.self)
        else { return [] }
        let window = vDSP.window(ofType: Float.self, usingSequence: .hanningDenormalized, count: n, isHalfWindow: false)
        let bins = n / 2
        var real = [Float](repeating: 0, count: bins)
        var imaginary = [Float](repeating: 0, count: bins)
        var magnitude = [Float](repeating: 0, count: bins)
        var previous = [Float](repeating: 0, count: bins)
        var flux: [Float] = []
        flux.reserveCapacity(samples.count / hop)

        var start = 0
        while start + n <= samples.count {
            let windowed = vDSP.multiply(samples[start ..< start + n], window)
            real.withUnsafeMutableBufferPointer { realPointer in
                imaginary.withUnsafeMutableBufferPointer { imaginaryPointer in
                    var split = DSPSplitComplex(realp: realPointer.baseAddress!, imagp: imaginaryPointer.baseAddress!)
                    windowed.withUnsafeBytes { raw in
                        vDSP_ctoz(raw.bindMemory(to: DSPComplex.self).baseAddress!, 2, &split, 1, vDSP_Length(bins))
                    }
                    fft.forward(input: split, output: &split)
                    vDSP.absolute(split, result: &magnitude)
                }
            }
            var sum: Float = 0
            for i in 0 ..< bins {
                magnitude[i] = log1p(magnitude[i] * 10)
                if i > 0 { sum += max(0, magnitude[i] - previous[i]) }
            }
            swap(&previous, &magnitude)
            flux.append(sum)
            start += hop
        }

        let width = Int(frameRate)
        var running: Float = 0
        return flux.indices.map { i in
            running += flux[i]
            if i >= width { running -= flux[i - width] }
            return max(0, flux[i] - running / Float(min(i + 1, width)))
        }
    }

    /// 平均を引いた自己相関を、ずらし 0 の値で割ったもの
    private static func autocorrelation(_ envelope: [Float], maxLag: Int) -> [Float] {
        let x = vDSP.add(-vDSP.mean(envelope), envelope)
        let count = x.count
        guard maxLag < count else { return [] }
        var acf = [Float](repeating: 0, count: maxLag + 1)
        x.withUnsafeBufferPointer { p in
            for lag in 0 ... maxLag {
                var sum: Float = 0
                vDSP_dotpr(p.baseAddress!, 1, p.baseAddress! + lag, 1, &sum, vDSP_Length(count - lag))
                acf[lag] = sum / Float(count - lag)
            }
        }
        guard acf[0] > 0 else { return [] }
        return vDSP.divide(acf, acf[0])
    }
}
