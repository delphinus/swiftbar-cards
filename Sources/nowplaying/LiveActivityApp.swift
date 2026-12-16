import AppKit
#if canImport(Shared)
import Shared
#endif

/// 自前のライブアクティビティを出す .app (Sources/live/、~/Applications/NowPlayingLive.app) へ、
/// 再生中の曲を渡す。SWIFTBAR_CARDS_LIVE_ACTIVITY=app のときだけ働く (LiveActivity)。
///
/// 曲の情報 (BPM と小さなアートワークを含む) を JSON にしてキャッシュのフォルダに書き、
/// 分散通知で知らせる。.app はそれを読んでライブアクティビティを更新する。再生中で .app が
/// 動いていなければ起動する。.app は nowplaying が終了すると (pid が無くなると) 自分で終わる。
final class LiveActivityApp {
    private static let logger = makeLogger("nowplaying")
    static let bundleID = "dev.delphinus.swiftbar-cards.live"
    static let appURL = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Applications/NowPlayingLive.app")
    static let stateFile = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Caches/swiftbar-cards/live-state.json")
    static let notification = Notification.Name("dev.delphinus.swiftbar-cards.live.changed")
    /// アートワークの JPEG の上限 (バイト)。ライブアクティビティの中身は JSON で 4,096 バイト
    /// までで、JSON の中では Base64 (約 1.37 倍) になるので、曲名などの分を残してこれに収める
    static let artworkLimit = 2000

    /// .app に渡す中身 (Sources/live/App/LiveController.swift の PlayerState と同じ形)
    struct State: Encodable, Equatable {
        var pid: Int32
        var state: String
        var id: String
        var title: String
        var artist: String
        var album: String
        var position: Double?
        var duration: Double?
        var bpm: Double?
        var measuringBPM: Bool
        var artwork: Data?
        /// 曲のページ (SourceLink.swift)。ライブアクティビティの曲名をクリックすると開く
        var link: String?
    }

    private var lastState: State?
    /// `artworkData` がどの画像から作ったものか。曲が変わったときだけ作り直す
    private var artworkSource: NSImage?
    private var artworkData: Data?

    /// 使うか。モードが app で、.app がビルドされていれば使う
    static var isEnabled: Bool {
        LiveActivity.mode == .app && FileManager.default.fileExists(atPath: appURL.path)
    }

    func publish(track: Track, artwork: NSImage?, bpm: Double?, measuringBPM: Bool, sourceLink: SourceLink?) {
        guard Self.isEnabled else { return }
        if artwork !== artworkSource {
            artworkSource = artwork
            artworkData = artwork.flatMap(Self.jpeg)
        }
        let state = State(pid: getpid(), state: track.state.rawValue, id: track.id,
                          title: String(track.name.prefix(120)), artist: String(track.artist.prefix(120)),
                          album: String(track.album.prefix(120)),
                          position: track.position, duration: track.duration,
                          bpm: bpm, measuringBPM: measuringBPM, artwork: track.hasTrack ? artworkData : nil,
                          link: sourceLink?.url.absoluteString)
        if state != lastState {
            lastState = state
            do {
                try FileManager.default.createDirectory(at: Self.stateFile.deletingLastPathComponent(),
                                                        withIntermediateDirectories: true)
                try JSONEncoder().encode(state).write(to: Self.stateFile, options: .atomic)
            } catch {
                Self.logger.error("ライブアクティビティの状態を書けない: \(error.localizedDescription, privacy: .public)")
                return
            }
            DistributedNotificationCenter.default().postNotificationName(Self.notification, object: nil,
                                                                         userInfo: nil, deliverImmediately: true)
        }
        if track.isPlaying { launchIfNeeded() }
    }

    /// .app が動いていなければ起動する。起動した .app は、まず状態のファイルを読む
    private func launchIfNeeded() {
        guard NSRunningApplication.runningApplications(withBundleIdentifier: Self.bundleID).isEmpty else { return }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = false
        NSWorkspace.shared.openApplication(at: Self.appURL, configuration: configuration) { _, error in
            if let error {
                Self.logger.error("ライブアクティビティの .app を起動できない: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    /// アートワークを正方形の小さな JPEG にする。`artworkLimit` に収まるまで、大きさと画質を下げる
    static func jpeg(_ image: NSImage) -> Data? {
        for (pixels, quality) in [(96, 0.6), (80, 0.55), (64, 0.5), (48, 0.45)] {
            guard let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
                                                bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                                colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
            else { return nil }
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
            NSColor.black.setFill()
            NSRect(x: 0, y: 0, width: pixels, height: pixels).fill()
            image.draw(in: NSRect(x: 0, y: 0, width: pixels, height: pixels), from: .zero, operation: .sourceOver, fraction: 1)
            NSGraphicsContext.restoreGraphicsState()
            if let data = bitmap.representation(using: .jpeg, properties: [.compressionFactor: quality]),
               data.count <= artworkLimit {
                return data
            }
        }
        return nil
    }
}
