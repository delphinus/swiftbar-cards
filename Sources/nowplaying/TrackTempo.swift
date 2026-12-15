import AppKit
#if canImport(Shared)
import Shared
#endif

/// 再生中の曲の BPM を推定し、曲の ID ごとに覚えておく。
///
/// - 手元にファイルがある曲は、ファイルを読んで推定する (TempoEstimator)。1 曲 0.1 秒ほど。
/// - ファイルが無い曲と、ファイルを読めなかった曲 (保護された古い AAC など) (Apple Music・iCloud ミュージックライブラリ) は、再生中の音を
///   Music.app から拾って推定する (MusicAudioTap)。拾うのは再生中だけで、10 秒ぶん
///   貯まったら 5 秒ごとに推定し、2 回続けて 1% 以内で揃ったら決める。2 分拾っても
///   揃わなければあきらめる。決まるかあきらめたら、拾うのをやめる。
/// - 推定できなかった曲は、Music.app の BPM の欄の値があればそれを使う。欄の値は
///   推定より後回しにする (どれも 120 のような仮の値が入っていることがあるため)。
///
/// 推定した値は ~/Library/Caches/swiftbar-nowplaying/tempo.json に書き、同じ曲が
/// またかかったときは推定し直さない。
///
/// メインスレッドから呼ぶ (NowPlayingPlugin が通知とタイマーから呼ぶ)。
final class TrackTempo {
    private static let logger = makeLogger("nowplaying")
    private static let cacheURL = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Caches/swiftbar-nowplaying/tempo.json")
    /// 拾った音で推定を始めるまでに貯める長さ (秒)
    private static let minimumSeconds = 10.0
    /// これだけ拾っても決まらなければあきらめる (秒)
    private static let giveUpSeconds = 120.0

    /// 推定した BPM。キーは曲の persistent ID
    private var estimates: [String: Double]
    /// 推定できなかった曲 (このプログラムが動いているあいだだけ覚える)
    private var failed: Set<String> = []
    /// ファイルを読んでいる曲
    private var analyzing: Set<String> = []
    /// ファイルからは推定できなかった曲。再生中の音から推定する
    private var fileFailed: Set<String> = []
    /// 音を拾っている曲と、そのあいだの推定
    private var tap: AnyObject?
    private var tapTrackID = ""
    private var lastTapEstimate: Double?

    /// 推定が決まったときに呼ぶ。引数は曲の ID
    var onUpdate: ((String) -> Void)?

    init() {
        if let data = try? Data(contentsOf: Self.cacheURL),
           let saved = try? JSONDecoder().decode([String: Double].self, from: data) {
            estimates = saved
        } else {
            estimates = [:]
        }
    }

    /// 表示する BPM。まだ分からなければ nil
    func bpm(for track: Track) -> Double? {
        guard track.hasTrack else { return nil }
        if let estimate = estimates[track.id] { return estimate }
        if failed.contains(track.id), let tag = track.bpmTag, tag > 0 { return Double(tag) }
        return nil
    }

    /// 曲や状態が変わったときと、再生中の 5 秒ごとに呼ぶ
    func update(for track: Track) {
        guard track.hasTrack, estimates[track.id] == nil, !failed.contains(track.id) else {
            stopTap()
            return
        }
        if let fileURL = track.fileURL, !fileFailed.contains(track.id) {
            stopTap()
            analyze(fileURL, trackID: track.id)
        } else if track.isPlaying {
            listen(to: track)
        } else {
            // 一時停止中は拾わない。再開したら初めから拾い直す
            stopTap()
        }
    }

    func stopTap() {
        if #available(macOS 14.2, *) { (tap as? MusicAudioTap)?.stop() }
        tap = nil
        tapTrackID = ""
        lastTapEstimate = nil
    }

    // MARK: - ファイルから

    private func analyze(_ url: URL, trackID: String) {
        guard !analyzing.contains(trackID) else { return }
        analyzing.insert(trackID)
        Task { @MainActor [weak self] in
            // 読むのと計算するのはメインスレッドの外で行う
            let estimate = await Task.detached(priority: .utility) { () -> TempoEstimator.Estimate? in
                do {
                    return try TempoEstimator.estimate(fileURL: url)
                } catch {
                    Self.logger.error("BPM を推定するファイルを読めない: \(url.path, privacy: .public): \(error.localizedDescription, privacy: .public)")
                    return nil
                }
            }.value
            guard let self else { return }
            self.analyzing.remove(trackID)
            if let estimate {
                self.finish(trackID: trackID, bpm: estimate.bpm)
            } else {
                // 次に update が呼ばれたとき (再生中なら 5 秒後) から、再生中の音で推定する
                self.fileFailed.insert(trackID)
            }
        }
    }

    // MARK: - 再生中の音から

    private func listen(to track: Track) {
        guard #available(macOS 14.2, *) else {
            finish(trackID: track.id, bpm: nil)
            return
        }
        if tapTrackID != track.id {
            stopTap()
            guard let pid = NSRunningApplication.runningApplications(withBundleIdentifier: MusicApp.bundleID).first?.processIdentifier,
                  let newTap = MusicAudioTap(pid: pid)
            else {
                // Music.app の起動直後など。次の 5 秒後にまた試す
                return
            }
            tap = newTap
            tapTrackID = track.id
            return
        }
        guard let tap = tap as? MusicAudioTap else { return }
        let received = tap.receivedSeconds
        guard received >= Self.minimumSeconds else { return }
        // 直近の 30 秒で推定する。イントロに拍が無くても、拍が始まれば古い部分は抜ける
        let samples = tap.samples.suffix(Int(30 * TempoEstimator.sampleRate))
        let estimate = TempoEstimator.estimate(samples: Array(samples))
        if let bpm = estimate?.bpm, let last = lastTapEstimate, abs(bpm / last - 1) < 0.01 {
            finish(trackID: track.id, bpm: (bpm + last) / 2)
            return
        }
        lastTapEstimate = estimate?.bpm
        if received >= Self.giveUpSeconds {
            Self.logger.info("\(Int(received)) 秒拾っても BPM が定まらない: \(track.artistAndTitle, privacy: .public)")
            finish(trackID: track.id, bpm: nil)
        }
    }

    // MARK: - 決まったとき

    private func finish(trackID: String, bpm: Double?) {
        if tapTrackID == trackID { stopTap() }
        if let bpm {
            // 増えすぎないよう、覚えておくのは 20000 曲まで
            if estimates.count >= 20000 { estimates.removeAll() }
            estimates[trackID] = bpm
            save()
        } else {
            failed.insert(trackID)
        }
        onUpdate?(trackID)
    }

    private func save() {
        do {
            try FileManager.default.createDirectory(at: Self.cacheURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(estimates).write(to: Self.cacheURL, options: .atomic)
        } catch {
            Self.logger.error("推定した BPM を書けない: \(error.localizedDescription, privacy: .public)")
        }
    }
}
