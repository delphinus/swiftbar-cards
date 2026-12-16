import ActivityKit
import AppKit
import os

let logger = Logger(subsystem: "dev.delphinus.swiftbar-cards", category: "live")

/// nowplaying が書く状態のファイルの中身 (nowplaying の LiveActivityApp.swift の State と同じ形)
struct PlayerState: Decodable {
    /// nowplaying の pid。無くなったら、この .app も終わる
    var pid: Int32
    /// playing・paused・stopped
    var state: String
    /// 曲の persistent ID。曲が無ければ空
    var id: String
    var title: String
    var artist: String
    var position: Double?
    var duration: Double?
    var bpm: Double?
    var measuringBPM: Bool
    var artwork: Data?

    var isPlaying: Bool { state == "playing" }
    var hasTrack: Bool { !id.isEmpty && state != "stopped" }

    var content: NowPlayingAttributes.ContentState {
        var content = NowPlayingAttributes.ContentState(
            title: title, artist: artist, isPlaying: isPlaying, bpm: bpm, measuringBPM: measuringBPM,
            artwork: artwork, startedAt: nil, position: position, duration: duration,
            tint: artwork.flatMap(Self.tint))
        if isPlaying, let position {
            content.startedAt = Date().addingTimeInterval(-position)
            content.position = nil
        }
        // 4,096 バイトを超えると更新が断られるので、超えるならアートワークを外す
        if let size = try? JSONEncoder().encode(content).count, size > 4000 {
            content.artwork = nil
        }
        return content
    }

    /// 波形を塗る色。アートワークを 8×8 に縮め、彩度と明るさがいちばん高い画素を選んで、
    /// 暗い地のメニューバーで見えるよう明るくする
    static func tint(_ artwork: Data) -> [Double]? {
        guard let image = NSImage(data: artwork),
              let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 8, pixelsHigh: 8, bitsPerSample: 8,
                                            samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
        else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        image.draw(in: NSRect(x: 0, y: 0, width: 8, height: 8))
        NSGraphicsContext.restoreGraphicsState()
        var best: NSColor?
        var bestScore = -1.0
        for y in 0..<8 {
            for x in 0..<8 {
                guard let color = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB) else { continue }
                let score = Double(color.saturationComponent * color.brightnessComponent)
                if score > bestScore { best = color; bestScore = score }
            }
        }
        guard let best else { return nil }
        // 色相はそのままに、彩度を抑えて明るくする (Music.app の波形も淡い色で描かれている)
        let color = NSColor(hue: best.hueComponent, saturation: min(best.saturationComponent, 0.55),
                            brightness: max(best.brightnessComponent, 0.9), alpha: 1)
        return [Double(color.redComponent), Double(color.greenComponent), Double(color.blueComponent)]
    }
}

/// ライブアクティビティを始める・更新する・終える。
///
/// 始めるのは再生しているときだけ。一時停止しても終えず、曲が変わっても同じ
/// ライブアクティビティの中身を差し替える。Music.app を終了したり、停止したりしたら終える。
@MainActor
final class LiveController {
    typealias NowPlayingActivity = Activity<NowPlayingAttributes>

    private static let stateFile = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Caches/swiftbar-cards/live-state.json")
    private static let notification = Notification.Name("dev.delphinus.swiftbar-cards.live.changed")
    /// 始めるのに失敗したら、これだけ (秒) 試し直さない。始めるたびに前面に出るので、
    /// 失敗し続けたときに 5 秒ごとにフォーカスを奪わないように
    private static let retryInterval: TimeInterval = 300

    private var activity: NowPlayingActivity?
    private var lastContent: NowPlayingAttributes.ContentState?
    private var current: PlayerState?
    private var starting = false
    private var lastFailure: Date?
    /// 利用者がライブアクティビティを閉じたときの曲。曲が変わるまでは始め直さない
    private var dismissedTrackID: String?
    private var observers: [NSObjectProtocol] = []

    func run(arguments: [String]) {
        if arguments.contains("--end") {
            Task {
                for activity in NowPlayingActivity.activities {
                    await activity.end(nil, dismissalPolicy: .immediate)
                }
                exit(0)
            }
            return
        }

        // 前に動いていたときのライブアクティビティが残っていれば引き継ぐ (1 つだけ残す)
        let existing = NowPlayingActivity.activities
        for extra in existing.dropFirst() {
            Task { await extra.end(nil, dismissalPolicy: .immediate) }
        }
        if let first = existing.first { adopt(first) }

        observers.append(DistributedNotificationCenter.default().addObserver(
            forName: Self.notification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.reload() }
            })
        Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.exitIfOwnerIsGone() }
        }
        reload()
    }

    // MARK: - 状態のファイル

    private func reload() {
        guard let data = try? Data(contentsOf: Self.stateFile) else { return }
        let state: PlayerState
        do {
            state = try JSONDecoder().decode(PlayerState.self, from: data)
        } catch {
            logger.error("状態のファイルを読めない: \(error.localizedDescription, privacy: .public)")
            return
        }
        current = state
        guard state.hasTrack else {
            end()
            return
        }
        let content = state.content
        if let activity {
            if let lastContent, content.isNearlyEqual(to: lastContent) { return }
            lastContent = content
            Task { await activity.update(ActivityContent(state: content, staleDate: nil)) }
        } else if state.isPlaying, state.id != dismissedTrackID {
            start(with: content)
        }
    }

    /// nowplaying が終了していたら (SwiftBar を終了したときなど)、ライブアクティビティを
    /// 終えて終わる
    private func exitIfOwnerIsGone() {
        guard let pid = current?.pid, kill(pid, 0) != 0, errno == ESRCH else { return }
        Task {
            if let activity { await activity.end(nil, dismissalPolicy: .immediate) }
            exit(0)
        }
    }

    // MARK: - ライブアクティビティ

    /// ライブアクティビティを始める。
    ///
    /// 常駐の (Dock に出ない) アプリが裏から `Activity.request` を呼ぶと、macOS は
    /// `visibility` で断る。見えないウィンドウ (枠なし・1×1・透明) を出して前面に出ると
    /// 通るので、始めるときだけそうして、すぐに前にいたアプリへフォーカスを戻す。前面に
    /// 出してすぐに呼ぶと断られる (0.2 秒待てば通った) ので、0.3 秒待つ。
    private func start(with content: NowPlayingAttributes.ContentState) {
        guard !starting else { return }
        if let lastFailure, Date().timeIntervalSince(lastFailure) < Self.retryInterval { return }
        starting = true

        let previous = NSWorkspace.shared.frontmostApplication
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1, height: 1), styleMask: .borderless,
                              backing: .buffered, defer: false)
        // 閉じたときに解放させない (Swift の側でも持っているので、二重に解放されて落ちる)
        window.isReleasedWhenClosed = false
        window.alphaValue = 0
        window.ignoresMouseEvents = true
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [self] in
            MainActor.assumeIsolated {
                defer {
                    window.close()
                    NSApp.hide(nil)
                    if previous?.processIdentifier != getpid() { previous?.activate() }
                    starting = false
                }
                // 待っているあいだに止まっていたら始めない
                guard let current, current.hasTrack, activity == nil else { return }
                do {
                    let started = try NowPlayingActivity.request(
                        attributes: NowPlayingAttributes(), content: ActivityContent(state: current.content, staleDate: nil))
                    lastFailure = nil
                    adopt(started)
                    lastContent = current.content
                } catch {
                    lastFailure = Date()
                    logger.error("ライブアクティビティを始められない: \(String(describing: error), privacy: .public)")
                }
            }
        }
    }

    /// ライブアクティビティを持ち、終わったら (8 時間たった・利用者が閉じた) 手放す
    private func adopt(_ activity: NowPlayingActivity) {
        self.activity = activity
        Task { [weak self] in
            for await state in activity.activityStateUpdates where state == .ended || state == .dismissed {
                guard let self, self.activity?.id == activity.id else { return }
                self.activity = nil
                self.lastContent = nil
                // 次に始めるのは曲が変わってから。終わった直後に始め直して、閉じたのに
                // また出てくることがないように
                self.dismissedTrackID = self.current?.id
                return
            }
        }
    }

    private func end() {
        dismissedTrackID = nil
        guard let activity else { return }
        self.activity = nil
        lastContent = nil
        Task { await activity.end(nil, dismissalPolicy: .immediate) }
    }
}
