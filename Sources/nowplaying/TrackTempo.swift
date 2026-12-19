import AppKit
#if canImport(Shared)
import Shared
#endif

/// 再生中の曲の BPM を推定し、曲の ID ごとに覚えておく。
///
/// - 手元にファイルがある曲は、ファイルを読んで推定する (TempoEstimator)。1 曲 0.1 秒ほど。
/// - ファイルが無い曲と、ファイルを読めなかった曲 (保護された古い AAC など) (Apple Music・iCloud ミュージックライブラリ) は、再生中の音を
///   Music.app から拾って推定する (MusicListener)。拾うのは再生中だけで、10 秒ぶん
///   貯まったら 5 秒ごとに直近 30 秒で推定し、それまでの推定の多数決 (TempoEstimator.majority)
///   をその時点の値として出す。90 秒拾ったら多数決で決め、拾うのをやめる。曲が 90 秒より
///   前に変わったときは、25 秒以上拾っていればそこまでの多数決で決める。
///
///   以前は「2 回続けて 1% 以内で揃ったら決める」にしていたが、イントロやブレイクで半分の
///   速さ (177 BPM の曲で 89 など) が続くと、それで決まってしまった。2026-12 にハッピー
///   ハードコア 25 曲で試すと、頭のブレイクで決まって外した曲が 3 曲あり、90 秒の多数決では
///   2/3 の速さと割れる 1 曲 (もともと曖昧) を除いてそろった。推定の確からしさでは見分け
///   られなかった (半分の速さでも確からしさが高いことがある)。
/// - 推定できなかった曲は、Music.app の BPM の欄の値があればそれを使う。欄の値は
///   推定より後回しにする (どれも 120 のような仮の値が入っていることがあるため)。
/// - どちらの推定も、倍と半分のどちらを採るかを曲のジャンルで変える
///   (TempoEstimator.centerBPM(genre:))。
///
/// 推定した値は ~/Library/Caches/swiftbar-nowplaying/tempo-v3.json に書き、同じ曲が
/// またかかったときは推定し直さない。以前の tempo.json と tempo-v2.json は捨てる。
/// tempo.json は再生中の音から前の決め方で決めた値に、tempo-v2.json はジャンルを見ずに
/// 決めた値に、半分の速さが混じっている (ファイルのある曲は 0.1 秒で推定し直せる)。
///
/// メインスレッドから呼ぶ (NowPlayingPlugin が通知とタイマーから呼ぶ)。
final class TrackTempo {
    private static let logger = makeLogger("nowplaying")
    private static let cacheURL = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Caches/swiftbar-nowplaying/tempo-v3.json")
    private static let oldCacheURLs = ["tempo.json", "tempo-v2.json"].map {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Caches/swiftbar-nowplaying/\($0)")
    }
    /// 拾った音で推定を始めるまでに貯める長さ (秒)
    private static let minimumSeconds = 10.0
    /// これだけ拾ったら多数決で決める (秒)
    private static let decideSeconds = 90.0
    /// 曲が途中で変わったとき、これだけ推定が貯まっていれば (10 秒 + 5 秒 × 3 で 25 秒) 決める
    private static let minimumEstimatesToConclude = 4

    /// 推定した BPM。キーは曲の persistent ID
    private var estimates: [String: Double]
    /// 推定できなかった曲 (このプログラムが動いているあいだだけ覚える)
    private var failed: Set<String> = []
    /// ファイルを読んでいる曲
    private var analyzing: Set<String> = []
    /// ファイルからは推定できなかった曲。再生中の音から推定する
    private var fileFailed: Set<String> = []
    /// 音を拾っている曲と、そのあいだの推定
    private var tap: MusicListener?
    private var tapTrackID = ""
    /// 拾っている曲の、5 秒ごとの推定
    private var tapEstimates: [TempoEstimator.Estimate] = []
    /// 拾っている曲の、その時点の多数決の値
    private var provisional: Double?

    /// 推定が決まったときに呼ぶ。引数は曲の ID
    var onUpdate: ((String) -> Void)?

    init() {
        MusicListener.removeLeftovers()
        for url in Self.oldCacheURLs { try? FileManager.default.removeItem(at: url) }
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
        if tapTrackID == track.id, let provisional { return provisional }
        if failed.contains(track.id), let tag = track.bpmTag, tag > 0 { return Double(tag) }
        return nil
    }

    /// 再生中の音を拾って BPM を推定しているところなら true。ファイルから推定する曲は
    /// 0.1 秒ほどで決まるので、そのあいだは計測中とは出さない (出すと一瞬だけちらつく)
    func isMeasuring(_ track: Track) -> Bool {
        track.hasTrack && tap != nil && tapTrackID == track.id
    }

    /// 曲や状態が変わったときと、再生中の 5 秒ごとに呼ぶ
    func update(for track: Track) {
        if !tapTrackID.isEmpty, tapTrackID != track.id { concludeTap() }
        guard track.hasTrack, estimates[track.id] == nil, !failed.contains(track.id) else {
            stopTap()
            return
        }
        if let fileURL = track.fileURL, !fileFailed.contains(track.id) {
            stopTap()
            analyze(fileURL, trackID: track.id, centerBPM: TempoEstimator.centerBPM(genre: track.genre))
        } else if track.isPlaying {
            listen(to: track)
        } else {
            // 一時停止中は拾わない。再開したら初めから拾い直す
            stopTap()
        }
    }

    func stopTap() {
        tap?.stop()
        tap = nil
        tapTrackID = ""
        tapEstimates = []
        provisional = nil
    }

    /// 曲が決まる前に変わったとき、推定が十分に貯まっていれば、そこまでの多数決で決める
    private func concludeTap() {
        guard tapEstimates.count >= Self.minimumEstimatesToConclude, let bpm = TempoEstimator.majority(tapEstimates) else {
            return stopTap()
        }
        finish(trackID: tapTrackID, bpm: bpm)
    }

    // MARK: - ファイルから

    private func analyze(_ url: URL, trackID: String, centerBPM: Double) {
        guard !analyzing.contains(trackID) else { return }
        analyzing.insert(trackID)
        Task { @MainActor [weak self] in
            // 読むのと計算するのはメインスレッドの外で行う
            let estimate = await Task.detached(priority: .utility) { () -> TempoEstimator.Estimate? in
                do {
                    return try TempoEstimator.estimate(fileURL: url, centerBPM: centerBPM)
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
        if tapTrackID != track.id {
            stopTap()
            guard let pid = NSRunningApplication.runningApplications(withBundleIdentifier: MusicApp.bundleID).first?.processIdentifier,
                  let newTap = MusicListener(musicPID: pid)
            else {
                // Music.app の起動直後など。次の 5 秒後にまた試す
                return
            }
            tap = newTap
            tapTrackID = track.id
            return
        }
        guard let tap else { return }
        let received = tap.receivedSeconds
        guard received >= Self.minimumSeconds else { return }
        // 直近の 30 秒で推定し、それまでの推定の多数決をその時点の値にする
        if let estimate = TempoEstimator.estimate(samples: tap.samples(last: 30),
                                                  centerBPM: TempoEstimator.centerBPM(genre: track.genre)) {
            tapEstimates.append(estimate)
        }
        let majority = TempoEstimator.majority(tapEstimates)
        if received >= Self.decideSeconds {
            if majority == nil {
                Self.logger.info("\(Int(received)) 秒拾っても BPM を推定できない: \(track.artistAndTitle, privacy: .public)")
            }
            finish(trackID: track.id, bpm: majority)
            return
        }
        // 表示が変わるときだけ出し直す (小数点以下の揺れでは出し直さない)
        if majority.map({ Int($0.rounded()) }) != provisional.map({ Int($0.rounded()) }) {
            provisional = majority
            onUpdate?(track.id)
        } else {
            provisional = majority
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
