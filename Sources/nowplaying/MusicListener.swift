import AppKit
#if canImport(Shared)
import Shared
#endif

/// Music.app が鳴らしている音を、音を拾う小さな .app (Sources/listen/、キャッシュの
/// Listen.app) に拾わせて、書かれたファイルを読む。ファイルを持たない曲
/// (Apple Music・iCloud ミュージックライブラリ) の BPM を推定するのに使う。
///
/// 音を拾うにはシステムオーディオ録音の許可が要り、SwiftBar から起動したプログラムには
/// それを持たせられないので、.app に拾わせる (Sources/listen/main.swift に経緯を書いた)。
/// .app は `TempoEstimator.sampleRate` のモノラルの Float32 を出力先に書き足していき、
/// 出力先が消えると終わる。
final class MusicListener {
    private static let logger = makeLogger("nowplaying")
    static let folder = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Caches/swiftbar-nowplaying")
    private static let app = folder.appendingPathComponent("Listen.app")
    /// これだけ経ったら .app が自分で終わる (秒)。nowplaying が途中で異常終了しても残らないように
    private static let maxSeconds = 150

    private let output: URL
    private var stopped = false

    /// Music.app の音を拾い始める。.app が無ければ nil
    init?(musicPID: pid_t) {
        guard FileManager.default.fileExists(atPath: Self.app.path) else {
            Self.logger.error("音を拾う .app が無い: \(Self.app.path, privacy: .public)")
            return nil
        }
        output = Self.folder.appendingPathComponent("listen-\(UUID().uuidString).f32")
        // .app は出力先が無ければ何もせずに終わるので、先に空のファイルを作っておく
        guard FileManager.default.createFile(atPath: output.path, contents: nil) else { return nil }

        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = false // open -g と同じく、前に出さない
        configuration.createsNewApplicationInstance = true // 前の曲の .app が終わりきっていなくても起動する
        configuration.arguments = [String(musicPID), output.path, String(Self.maxSeconds)]
        NSWorkspace.shared.openApplication(at: Self.app, configuration: configuration) { _, error in
            if let error {
                Self.logger.error("音を拾う .app を起動できない: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    deinit { stop() }

    /// 拾い始めてから届いた音の長さ (秒)
    var receivedSeconds: Double {
        let size = (try? FileManager.default.attributesOfItem(atPath: output.path)[.size] as? Int) ?? 0
        return Double(size / MemoryLayout<Float>.size) / TempoEstimator.sampleRate
    }

    /// 直近の `seconds` 秒の音
    func samples(last seconds: Double) -> [Float] {
        guard let handle = try? FileHandle(forReadingFrom: output) else { return [] }
        defer { try? handle.close() }
        let size = (try? handle.seekToEnd()) ?? 0
        let wanted = UInt64(seconds * TempoEstimator.sampleRate) * UInt64(MemoryLayout<Float>.size)
        let start = size > wanted ? size - wanted : 0
        // 書きかけの値をまたがないよう、Float の大きさにそろえる
        try? handle.seek(toOffset: start - start % UInt64(MemoryLayout<Float>.size))
        guard let data = try? handle.readToEnd() else { return [] }
        return data.withUnsafeBytes { Array($0.bindMemory(to: Float.self).prefix(data.count / MemoryLayout<Float>.size)) }
    }

    /// 拾うのをやめる。出力先を消すと、.app が 1 秒以内に気付いて終わる
    func stop() {
        guard !stopped else { return }
        stopped = true
        try? FileManager.default.removeItem(at: output)
    }

    /// 前に動いていたときの出力先が残っていたら消す (nowplaying が落ちたときなど)
    static func removeLeftovers() {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        for file in files where file.lastPathComponent.hasPrefix("listen-") && file.pathExtension == "f32" {
            try? FileManager.default.removeItem(at: file)
        }
    }
}
