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
    /// 大きいアートワークを置くフォルダ。中身の 4,096 バイトには入らないので、Widget Extension に
    /// ファイルで渡す (Extension の entitlement で、このフォルダだけ読めるようにしてある)
    static let artworkDir = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Caches/swiftbar-cards/live-artwork")
    /// 大きいアートワークの一辺 (ピクセル)。開いたときの表示 (約 56pt) を Retina で描ける大きさ
    static let artworkFilePixels = 192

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
        /// `artworkDir` に置いた大きいアートワークのファイル名
        var artworkFile: String?
        /// 曲のページ (SourceLink.swift)。ライブアクティビティの曲名をクリックすると開く
        var link: String?
    }

    private var lastState: State?
    /// `artworkData` がどの画像から作ったものか。曲が変わったときだけ作り直す
    private var artworkSource: NSImage?
    private var artworkData: Data?
    private var artworkFile: String?

    /// 使うか。モードが app で、.app がビルドされていれば使う
    static var isEnabled: Bool {
        LiveActivity.mode == .app && FileManager.default.fileExists(atPath: appURL.path)
    }

    func publish(track: Track, artwork: NSImage?, bpm: Double?, measuringBPM: Bool, sourceLink: SourceLink?) {
        guard Self.isEnabled else { return }
        if artwork !== artworkSource {
            artworkSource = artwork
            artworkData = artwork.flatMap(Self.jpeg)
            artworkFile = artwork.flatMap(Self.writeArtworkFile)
        }
        let state = State(pid: getpid(), state: track.state.rawValue, id: track.id,
                          title: String(track.name.prefix(120)), artist: String(track.artist.prefix(120)),
                          album: String(track.album.prefix(120)),
                          position: track.position, duration: track.duration,
                          bpm: bpm, measuringBPM: measuringBPM, artwork: track.hasTrack ? artworkData : nil,
                          artworkFile: track.hasTrack ? artworkFile : nil,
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

    /// アートワークを正方形の小さな JPEG にする。`artworkLimit` に収まるまで、大きさと画質を下げる。
    /// ファイルを読めなかったときに Widget Extension が代わりに使う
    static func jpeg(_ image: NSImage) -> Data? {
        for (pixels, quality) in [(96, 0.6), (80, 0.55), (64, 0.5), (48, 0.45)] {
            if let data = squareJPEG(image, pixels: pixels, quality: quality), data.count <= artworkLimit {
                return data
            }
        }
        return nil
    }

    /// 大きいアートワークを `artworkDir` に書き、ファイル名を返す。曲ごとに別の名前にして、
    /// Widget Extension が名前の変化で読み直すようにする。古いものは、表示中のものを
    /// 消さないよう直前の 1 つだけ残して消す
    static func writeArtworkFile(_ image: NSImage) -> String? {
        guard let data = squareJPEG(image, pixels: artworkFilePixels, quality: 0.9) else { return nil }
        let name = UUID().uuidString + ".jpg"
        let fm = FileManager.default
        do {
            try fm.createDirectory(at: artworkDir, withIntermediateDirectories: true)
            try data.write(to: artworkDir.appendingPathComponent(name), options: .atomic)
        } catch {
            logger.error("アートワークを書けない: \(error.localizedDescription, privacy: .public)")
            return nil
        }
        let old = ((try? fm.contentsOfDirectory(at: artworkDir, includingPropertiesForKeys: [.contentModificationDateKey])) ?? [])
            .filter { $0.lastPathComponent != name }
            .sorted {
                let a = (try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                let b = (try? $1.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                return a > b
            }
        for url in old.dropFirst() { try? fm.removeItem(at: url) }
        return name
    }

    /// 正方形に描き直して JPEG にする (透明な部分は黒にする)
    private static func squareJPEG(_ image: NSImage, pixels: Int, quality: Double) -> Data? {
        guard let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
                                            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
        else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        NSGraphicsContext.current?.imageInterpolation = .high
        NSColor.black.setFill()
        NSRect(x: 0, y: 0, width: pixels, height: pixels).fill()
        image.draw(in: NSRect(x: 0, y: 0, width: pixels, height: pixels), from: .zero, operation: .sourceOver, fraction: 1)
        NSGraphicsContext.restoreGraphicsState()
        return bitmap.representation(using: .jpeg, properties: [.compressionFactor: quality])
    }
}
