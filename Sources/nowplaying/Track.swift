import Foundation

/// Music.app の再生の状態と、再生中の曲
struct Track {
    enum State: String {
        case playing, paused, stopped
    }

    var state: State = .stopped
    /// 曲の persistent ID。曲が変わったかを見分けるのに使う。曲が無ければ空
    var id = ""
    var name = ""
    var artist = ""
    var album = ""
    /// Music.app のジャンルの欄の値。BPM を推定するときの手掛かりにする
    var genre = ""
    /// 再生位置 (秒)
    var position: Double?
    /// 曲の長さ (秒)
    var duration: Double?
    /// Music.app の BPM の欄の値。空なら nil
    var bpmTag: Int?
    /// 手元にある音のファイル。Apple Music・iCloud ミュージックライブラリの曲は nil
    var fileURL: URL?

    var isPlaying: Bool { state == .playing }
    var hasTrack: Bool { !id.isEmpty }

    /// コピーする「アーティスト - タイトル」。アーティストが無ければ曲名だけ
    var artistAndTitle: String {
        artist.isEmpty ? name : "\(artist) - \(name)"
    }
}
