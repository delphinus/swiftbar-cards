import Foundation

/// Music.app のライブアクティビティがメニューバーに出ているとみなすか。
///
/// macOS 27.3 から、Music.app で再生中の曲がライブアクティビティとしてメニューバーに出る
/// (閉じているとアートワークと波形、開くと曲名・アーティスト・再生位置と、前の曲・
/// 一時停止・次の曲のボタン)。出ているあいだは、このプラグインのアートワークと操作の
/// 項目がそれと重なるので、メニューバーは BPM と曲名、メニューはライブアクティビティに
/// 無いもの (カード・曲のページ・コピー) に絞る (NowPlayingMenu)。
///
/// ライブアクティビティはシステム設定の「メニューバー」でアプリごとに切れるが、その設定を
/// 外から読む手段が見当たらない (com.apple.liveactivitiesd の設定ファイルにも無い)。
/// そこで macOS のバージョンで決め、SWIFTBAR_CARDS_LIVE_ACTIVITY (on / off) で上書きできるようにする。
/// Music.app のライブアクティビティを切っているなら off にすると、27.3 より前と同じ表示になる。
enum LiveActivity {
    static let isShown: Bool = {
        switch ProcessInfo.processInfo.environment["SWIFTBAR_CARDS_LIVE_ACTIVITY"]?.lowercased() {
        case "on": true
        case "off": false
        default: ProcessInfo.processInfo.isOperatingSystemAtLeast(
            OperatingSystemVersion(majorVersion: 27, minorVersion: 3, patchVersion: 0))
        }
    }()
}
