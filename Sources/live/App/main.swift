// nowplaying が再生中の曲を、自前のライブアクティビティとしてメニューバーに出す常駐の .app。
// SWIFTBAR_CARDS_LIVE_ACTIVITY=app のときだけ、scripts/lib.sh の build_live_app が
// ~/Applications/NowPlayingLive.app にビルドし、nowplaying が起動する。
//
// nowplaying は、曲が変わるたび・再生中は 5 秒ごとに、曲の情報 (BPM・小さなアートワークを含む) を
// ~/Library/Caches/swiftbar-cards/live-state.json に書き、分散通知
// dev.delphinus.swiftbar-cards.live.changed で知らせる。この .app はそれを読んで
// ライブアクティビティを始める・更新する・終える (LiveController.swift)。
//
// Dock にもメニューバーにも出ない (Info.plist の LSUIElement)。次のどれかで終わる:
// - nowplaying が終了した (状態のファイルに書かれた pid が無くなった)
// - `--end` を付けて起動された (ライブアクティビティを全部終えて終わる)

import AppKit

// 起動したときの処理はメインスレッドで動く。Swift 5 の言語モードでは、ここが
// メインアクターの上だとコンパイラが知らないので、assumeIsolated で伝える
MainActor.assumeIsolated {
    let application = NSApplication.shared
    application.setActivationPolicy(.accessory)
    let controller = LiveController()
    controller.run(arguments: CommandLine.arguments)
    application.run()
}
