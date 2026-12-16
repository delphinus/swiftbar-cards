// ライブアクティビティのボタンの操作。.app と Widget Extension の両方でコンパイルするが、
// `LiveActivityIntent` の `perform()` は、ボタンが押されると .app のプロセスの中で動く
// (Extension はサンドボックスの中にいて、Music.app を操作できない)。
import AppIntents
import Foundation

/// Music.app の操作。Apple Events なので、初回は .app に Music の操作を許可するかを
/// macOS が尋ねる。
enum MusicControl {
    @MainActor
    static func send(_ command: String) {
        var error: NSDictionary?
        NSAppleScript(source: "tell application id \"com.apple.Music\" to \(command)")?.executeAndReturnError(&error)
    }
}

struct PlayPauseIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Play or Pause"
    static let isDiscoverable = false

    func perform() async throws -> some IntentResult {
        await MusicControl.send("playpause")
        return .result()
    }
}

struct NextTrackIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Next Track"
    static let isDiscoverable = false

    func perform() async throws -> some IntentResult {
        await MusicControl.send("next track")
        return .result()
    }
}

/// 前の曲。Music.app のボタンと同じく、曲の途中なら頭に戻る (back track)
struct PreviousTrackIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Previous Track"
    static let isDiscoverable = false

    func perform() async throws -> some IntentResult {
        await MusicControl.send("back track")
        return .result()
    }
}

/// .app にだけ届く知らせ。曲のページと曲名は .app が持っているので、ボタンの操作は
/// .app の LiveController に任せる
extension Notification.Name {
    static let liveOpenSourceLink = Notification.Name("dev.delphinus.swiftbar-cards.live.open-source-link")
    static let liveCopyTrack = Notification.Name("dev.delphinus.swiftbar-cards.live.copy-track")
}

/// 曲のページを開く (nowplaying のカードをクリックしたときと同じ)
struct OpenSourceLinkIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Open Track Page"
    static let isDiscoverable = false

    func perform() async throws -> some IntentResult {
        await MainActor.run { NotificationCenter.default.post(name: .liveOpenSourceLink, object: nil) }
        return .result()
    }
}

/// 「アーティスト - タイトル」をコピーする (nowplaying のメニューの項目と同じ)
struct CopyTrackIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Copy Artist and Title"
    static let isDiscoverable = false

    func perform() async throws -> some IntentResult {
        await MainActor.run { NotificationCenter.default.post(name: .liveCopyTrack, object: nil) }
        return .result()
    }
}
