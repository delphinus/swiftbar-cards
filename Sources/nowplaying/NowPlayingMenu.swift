import AppKit
#if canImport(Shared)
import Shared
#endif

/// SwiftBar に渡すメニューの行を組み立てる。
///
/// 再生中のメニューバー: 角を丸めたアートワークと曲名。一時停止中はアートワークだけ。
/// 曲が無いときと Music が起動していないときは再生のアイコンだけ。メニュー: アートワーク・
/// 曲名・アーティスト・アルバム・再生位置のカードと、操作の項目 (操作は画像の中ではクリックした位置を区別できないので文字の
/// 項目にする)。
///
/// Music.app のライブアクティビティがメニューバーに出ているとき (LiveActivity) は、
/// 重なるものを外す。メニューバーはアートワークの代わりに BPM を置き、一時停止中は
/// 再生のアイコンだけにする。メニューからは再生・一時停止・次の曲・前の曲を外す
/// (ライブアクティビティのボタンで操作できる)。
///
/// 自前のライブアクティビティを出しているとき (LiveActivity.mode が app) は、曲がある
/// あいだ (ライブアクティビティが出ているあいだ) メニューバーの項目を曲名だけにし、
/// メニューは付けない。アートワーク・BPM・操作・コピー・曲のページは、どれもライブ
/// アクティビティにある。曲名を出さないとき (一時停止中・最小表示) は項目ごと出さない。
struct NowPlayingMenu {
    let track: Track
    let artwork: NSImage?
    /// カードに出す BPM。まだ分からなければ nil
    let bpm: Double?
    /// 再生中の音から BPM を推定しているところなら true。カードに「BPM 計測中…」と出す
    let measuringBPM: Bool
    /// カードをクリックしたときに開く、曲のソース。見つかっていなければ nil
    let sourceLink: SourceLink?
    let musicIsRunning: Bool

    func lines() -> [String] {
        reportExtraWidth()
        guard musicIsRunning else {
            return [Self.idleIcon, "---", Self.openMusic]
        }
        if LiveActivity.mode == .app && track.hasTrack {
            return liveActivityAppLines()
        }
        var lines: [String] = []
        if track.hasTrack {
            lines += trackLines()
        } else {
            lines += [Self.idleIcon, "---"]
        }
        lines += controlLines()
        return lines
    }

    /// どれだけ縮めるか (MenuBarDensity)。1 回のメニューの中ではそろえる
    private let level = MenuBarDensity.level("nowplaying")

    /// 1 段戻したときに増える幅と、1 段縮めたときに減る幅を、縮めるかを決める側に伝える。
    /// 曲名を出すのは再生中だけで、一時停止中のアートワークや再生のアイコンだけのときは
    /// 縮めても戻しても幅は同じ
    private func reportExtraWidth() {
        guard musicIsRunning && track.hasTrack && track.isPlaying else {
            return MenuBarDensity.report(plugin: "nowplaying", level: level, wider: 0, narrower: 0)
        }
        let images = NowPlayingImages(track: track, artwork: nil, bpm: bpm, measuringBPM: measuringBPM)
        let width = images.menuBarWidth(level)
        MenuBarDensity.report(plugin: "nowplaying", level: level,
                              wider: level.wider.map { images.menuBarWidth($0) - width } ?? 0,
                              narrower: level.narrower.map { width - images.menuBarWidth($0) } ?? 0)
    }

    /// メニューバーの画像とカード
    private func trackLines() -> [String] {
        let images = NowPlayingImages(track: track, artwork: artwork, bpm: bpm, measuringBPM: measuringBPM)
        // 一時停止中は曲名を出さず、アートワークだけにする (最小表示と同じ形)。どの曲で
        // 止まっているかはアートワークで分かり、曲名が消えることで止まっていることも分かる
        let title = track.isPlaying ? images.menuBarTitle(level) : ""
        let menuBar = LiveActivity.isShown
            ? liveActivityMenuBarLine(images, title: title)
            : SwiftBar.menuBarLine(title: title, image: images.menuBarArtwork(withGap: !title.isEmpty))
        var card = SwiftBar.imageLine(images.card(dark: isDarkAppearance()))
        if let sourceLink {
            // 動作を付けると、マウスを載せたときにカードが選択の色で塗られる。それでクリック
            // できることが分かるので、そのままにする
            card += " href=\(sourceLink.url.absoluteString) tooltip=\"\(L("\(sourceLink.source.rawValue) で開く", "Open in \(sourceLink.source.rawValue)"))\""
        }
        // カードの下には区切り線を引かない (カードの地の縁が境目になる)
        return [menuBar, "---", card]
    }

    /// ライブアクティビティが出ているときのメニューバー。アートワークはライブアクティビティが
    /// すぐ左に出しているので、代わりに BPM (ライブアクティビティに無いもの) を曲名の左に
    /// 置く。SwiftBar は画像を文字の左にしか置けず、文字の中で書式を変えることもできない
    /// ので、BPM は画像にする。一時停止中は、どの曲かはライブアクティビティで分かるので
    /// 再生のアイコンだけにする
    private func liveActivityMenuBarLine(_ images: NowPlayingImages, title: String) -> String {
        guard track.isPlaying else { return Self.idleIcon }
        guard let bpm = images.menuBarBPM(level) else { return SwiftBar.menuBarLine(title: title) }
        let image = images.menuBarBPMImage(bpm, withGap: !title.isEmpty)
        return title.isEmpty
            ? SwiftBar.menuBarTemplateImageLine(image)
            : SwiftBar.menuBarLine(title: title, templateImage: image)
    }

    /// 自前のライブアクティビティが出ているときの中身。曲名だけでメニューは付けない。
    /// 曲名を出さないなら (一時停止中・最小表示) 項目ごと出さない (SwiftBar は中身が空なら
    /// 項目を消す)。
    ///
    /// 曲名をクリックすると Music.app を開く。SwiftBar は、項目に動作が付いていればメニューを
    /// 出さずにその動作をする。付けないと、中身が無くても「Updated … Ago」だけのメニューが出た
    private func liveActivityAppLines() -> [String] {
        guard track.isPlaying else { return [] }
        let title = NowPlayingImages(track: track, artwork: nil, bpm: bpm, measuringBPM: measuringBPM)
            .menuBarTitle(level)
        return title.isEmpty ? [] : [SwiftBar.menuBarLine(title: title) + " href=\(Self.musicAppURL)"]
    }

    /// 操作の項目。前の曲に戻る操作は頻度が低いので、⌥ を押している間だけ「次の曲」と
    /// 差し替える (SwiftBar の alternate)。曲があるときは「アーティスト - タイトル」を
    /// コピーする項目も出す。ライブアクティビティが出ているときは、再生の操作を出さない
    private func controlLines() -> [String] {
        var lines = LiveActivity.isShown ? [] : [
            track.isPlaying
                ? Self.control(L("一時停止", "Pause"), icon: "pause.circle", command: .playpause)
                : Self.control(L("再生", "Play"), icon: "play.circle", command: .play),
            Self.control(L("次の曲", "Next Track"), icon: "forward.end.circle", command: .next),
            Self.control(L("前の曲", "Previous Track"), icon: "backward.end.circle", command: .previous,
                         extra: " alternate=true"),
        ]
        if track.hasTrack {
            lines.append(Self.copyArtistAndTitle)
        }
        lines.append(Self.openMusic)
        return lines
    }

    // メニューのアイコンは幅 15pt のもの (円で囲んだ系統など) でそろえる。SF Symbols は
    // アイコンごとに幅が違い、その差だけ文字の書き出し位置がずれる。

    /// 曲が無いときと Music が起動していないときのメニューバーのアイコン。sysmon の
    /// アイコンと同じ大きさ (13pt) で、同じ高さ (文字のベースラインに乗せる。
    /// MenuBarLayout) に描き、テンプレート画像として渡す。色はメニューバーの地に合わせて
    /// 描かれる。
    ///
    /// 以前は音符 (music.note) だったが、枠の無い細い記号で、枠で囲んだ線画の sysmon の
    /// アイコン (cpu・memorychip) と並ぶと浮いて見え、何の状態かも読めなかった。円で
    /// 囲んだ再生のアイコンにして系統をそろえる。
    ///
    /// SwiftBar の sfimage で渡すと、メニューバーの真ん中に置かれ、v1.1.3 で文字の高さに
    /// そろえた sysmon や weather のアイコンより 1pt ほど下に出た。
    private static let idleIcon: String = {
        guard let icon = NSImage.symbol("play.circle", pointSize: MenuBarLayout.iconPointSize, color: .black)
        else { return " | sfimage=play.circle" }
        let image = PNGImage.draw(width: ceil(icon.size.width), height: MenuBarLayout.height) { _ in
            icon.drawUpright(in: MenuBarLayout.iconRect(icon, x: 0))
        }
        return SwiftBar.menuBarTemplateImageLine(image)
    }()

    /// .app の場所を href に渡すと、SwiftBar がそれを開く (Music.app を起動する)
    private static let musicAppURL = "file:///System/Applications/Music.app"
    private static let openMusic = L("Music を開く", "Open Music")
        + " | sfimage=arrow.up.forward.circle href=\(musicAppURL)"

    /// 再生中の曲の「アーティスト - タイトル」をクリップボードにコピーする項目。クリックすると、
    /// SwiftBar がこのプラグインを `copy` の引数で起動し直す (main.swift)。
    /// doc.on.doc はほかのアイコンより 1pt 広いが、コピーを表す円で囲んだ系統のものが無い
    private static var copyArtistAndTitle: String {
        L("「アーティスト - タイトル」をコピー", "Copy \u{201C}Artist - Title\u{201D}")
            + " | sfimage=doc.on.doc bash=\(pluginPath) param1=copy terminal=false"
    }

    /// プラグインの場所。SwiftBar が環境変数 SWIFTBAR_PLUGIN_PATH で渡す
    private static var pluginPath: String {
        ProcessInfo.processInfo.environment["SWIFTBAR_PLUGIN_PATH"] ?? "nowplaying.sh"
    }

    /// Music.app を操作する項目。クリックすると、SwiftBar がこのプラグインを
    /// `control <操作>` の引数で起動し直し、その実行が操作だけをして終わる (main.swift)。
    /// 常駐しているほうは、Music.app の通知を受けてメニューを差し替える。
    private static func control(_ title: String, icon: String, command: MusicApp.Command, extra: String = "") -> String {
        "\(title) | sfimage=\(icon) bash=\(pluginPath) param1=control param2=\(command.rawValue) terminal=false\(extra)"
    }
}
