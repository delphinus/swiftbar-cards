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
/// そこで macOS のバージョンで決め、SWIFTBAR_CARDS_LIVE_ACTIVITY で上書きできるようにする。
/// - `on`: Music.app のライブアクティビティが出ているとみなす
/// - `off`: 出ていないとみなす (27.3 より前と同じ表示)
/// - `app`: Music.app のものは切ってあり、代わりに自前のライブアクティビティ
///   (Sources/live/、LiveActivityApp.swift) を出す。曲があるあいだ、メニューバーは再生中の
///   曲名だけでメニューは付けない (一時停止中・最小表示では項目ごと出さない)
enum LiveActivity {
    enum Mode {
        case music, app, none
    }

    static let mode: Mode = {
        switch ProcessInfo.processInfo.environment["SWIFTBAR_CARDS_LIVE_ACTIVITY"]?.lowercased() {
        case "on": .music
        case "off": .none
        case "app": .app
        default: ProcessInfo.processInfo.isOperatingSystemAtLeast(
            OperatingSystemVersion(majorVersion: 27, minorVersion: 3, patchVersion: 0)) ? .music : .none
        }
    }()

    /// ライブアクティビティ (Music.app のものか自前のもの) がメニューバーに出ているとみなすか
    static var isShown: Bool { mode != .none }
}
