// .app と Widget Extension の両方でコンパイルする、ライブアクティビティの中身の型。
import ActivityKit
import Foundation

struct NowPlayingAttributes: ActivityAttributes {
    /// 曲ごと・再生の状態ごとに変わる中身。.app が `Activity.update` で差し替える。
    ///
    /// JSON にした大きさは 4,096 バイトまで (ActivityKit の制限)。アートワークは小さな
    /// JPEG にして入れる (nowplaying の LiveActivityApp.swift が 2,000 バイトに収める)。
    /// 小さいと粗く見えるので、大きいものはファイルに置き、その名前を `artworkFile` で渡す。
    struct ContentState: Codable, Hashable {
        var title: String
        var artist: String
        var album: String
        var isPlaying: Bool
        /// 推定した BPM。分からなければ nil
        var bpm: Double?
        /// BPM を推定しているところなら true
        var measuringBPM: Bool
        /// アートワーク (JPEG)
        var artwork: Data?
        /// 大きいアートワーク (JPEG) のファイル名。~/Library/Caches/swiftbar-cards/live-artwork/
        /// に置いてある。読めなければ `artwork` を使う
        var artworkFile: String?
        /// 再生中なら、曲の頭を再生していたはずの時刻 (今 − 再生位置)。再生位置のバーを
        /// Widget の側で進めるのに使う。一時停止中は nil
        var startedAt: Date?
        /// 一時停止中の再生位置 (秒)
        var position: Double?
        /// 曲の長さ (秒)
        var duration: Double?
        /// 曲のページが見つかっているか。見つかっていれば、曲名をクリックすると開く
        /// (URL は .app が持っていて、ここには入れない)
        var hasLink = false

        /// 再生位置のずれが小さいだけなら同じとみなす。nowplaying は再生中は 5 秒ごとに
        /// 再生位置を書くので、そのたびに更新しないように
        func isNearlyEqual(to other: ContentState) -> Bool {
            var a = self, b = other
            let aStart = a.startedAt, bStart = b.startedAt
            a.startedAt = nil
            b.startedAt = nil
            guard a == b else { return false }
            switch (aStart, bStart) {
            case (nil, nil): return true
            case let (x?, y?): return abs(x.timeIntervalSince(y)) < 2
            default: return false
            }
        }
    }
}
