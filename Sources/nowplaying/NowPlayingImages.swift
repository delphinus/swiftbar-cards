import AppKit
#if canImport(Shared)
import Shared
#endif

/// 曲の情報から、メニューバーとカードの画像を描く
struct NowPlayingImages {
    let track: Track
    let artwork: NSImage?
    /// カードの再生位置の下、真ん中に出す BPM。分からなければ出さない
    var bpm: Double?
    /// BPM を計測しているところなら true。BPM の代わりに「BPM 計測中…」を出す
    var measuringBPM = false

    // MARK: - メニューバー

    /// メニューバーの曲名を切る幅。メニューバーが狭いとき (MenuBarDensity) は詰め、
    /// 最小表示では曲名を出さない (アートワークだけ、ライブアクティビティが出ていれば
    /// BPM だけにする)。ただし自前のライブアクティビティを出しているとき (LiveActivity.mode
    /// が app) は、曲名を出さないと項目ごと消えてしまうので、最小表示でも短く出す。
    ///
    /// 通常表示の幅は、外部のディスプレイがあれば広げる。ノッチの右に並べる内蔵の
    /// ディスプレイだけのときに広げると、曲名がすぐに溢れて縮小表示まで縮んでしまう
    static func menuBarTitleWidth(_ level: MenuBarDensity.Level) -> CGFloat {
        switch level {
        case .full: MenuBarDensity.hasExternalDisplay() ? 400 : 220
        case .compact: 100
        case .minimal: LiveActivity.mode == .app ? 60 : 0
        }
    }
    /// メニューバーのアートワークの大きさ
    static let menuBarArtworkSize: CGFloat = 18
    /// メニューバーのアートワークの右に足す余白
    static let menuBarArtworkGap: CGFloat = 3

    /// メニューバーのアートワーク (18pt)。曲名は画像に描かず、SwiftBar の文字として
    /// 並べる (SwiftBar.menuBarLine)。アートワークが無いときの音符は、明るい地にも
    /// 暗い地にも見える中間の灰色で描く。
    ///
    /// 右に透明な余白 (`menuBarArtworkGap`) を足す。画像と文字の間はメニューバーの
    /// ボタンが決める 3pt しか空かず、sysmon や weather のアイコンと数字の間 (5〜6pt)
    /// より狭く見えた。SwiftBar には大きさを整数の pt で渡すので、余白も整数にする
    /// (端数にすると、切り上げた幅に画像が引き伸ばされる)。曲名を出さないとき
    /// (`withGap` が false) は余白を足さない。
    func menuBarArtwork(withGap: Bool = true) -> PNGImage {
        let artSize = Self.menuBarArtworkSize
        return PNGImage.draw(width: artSize + (withGap ? Self.menuBarArtworkGap : 0), height: artSize) { context in
            drawArtwork(context, in: CGRect(x: 0, y: 0, width: artSize, height: artSize),
                        radius: 3, placeholderColor: NSColor(white: 0.55, alpha: 1), shadow: false)
        }
    }

    /// メニューバーの曲名。`menuBarTitleWidth` に収まればそのまま出す。収まらなければ、
    /// まず括弧の中 (「(… Remix)」「[Mixed]」など) を、収まるまで後ろから 1 つずつ省く。
    /// それでも超える分は末尾を「…」にして切る。幅が 0 なら空にする。
    func menuBarTitle(_ level: MenuBarDensity.Level = MenuBarDensity.level("nowplaying")) -> String {
        menuBarTitle(maxWidth: Self.menuBarTitleWidth(level))
    }

    func menuBarTitle(maxWidth: CGFloat) -> String {
        let font = NSFont.menuBarFont(ofSize: 0)
        var name = track.name
        guard maxWidth > 0 else { return "" }
        while textWidth(name, font: font) > maxWidth, let shorter = Self.withoutLastBracket(name) {
            name = shorter
        }
        guard textWidth(name, font: font) > maxWidth else { return name }
        var characters = Array(name)
        while !characters.isEmpty, textWidth(String(characters) + "…", font: font) > maxWidth {
            characters.removeLast()
        }
        return String(characters).trimmingCharacters(in: .whitespaces) + "…"
    }

    /// 曲名から、いちばん後ろの括弧とその中を除いたもの。入れ子は内側から除く。閉じていない
    /// 括弧は残す。除ける括弧が無いか、除くと何も残らないなら nil
    static func withoutLastBracket(_ name: String) -> String? {
        let pattern = #/\s*(?:\([^()]*\)|\[[^\[\]]*\]|（[^（）]*）|［[^［］]*］|【[^【】]*】)/#
        guard let last = name.matches(of: pattern).last else { return nil }
        let result = name.replacingCharacters(in: last.range, with: "").trimmingCharacters(in: .whitespaces)
        return result.isEmpty ? nil : result
    }

    /// `level` で描いたときの、メニューバーの項目の幅 (アートワークか BPM と、曲名)。
    /// 曲名の前は、メニューバーのボタンが空ける 3pt と画像の右の余白を足したもの
    func menuBarWidth(_ level: MenuBarDensity.Level) -> CGFloat {
        let title = menuBarTitle(level)
        let titleWidth = title.isEmpty ? 0 : textWidth(title, font: NSFont.menuBarFont(ofSize: 0))
        guard LiveActivity.isShown else {
            guard !title.isEmpty else { return Self.menuBarArtworkSize }
            return Self.menuBarArtworkSize + 3 + Self.menuBarArtworkGap + titleWidth
        }
        guard let bpm = menuBarBPM(level) else { return titleWidth }
        let badge = Self.menuBarBPMWidth(bpm)
        return title.isEmpty ? badge : badge + 3 + Self.menuBarArtworkGap + titleWidth
    }

    // MARK: - メニューバーの BPM (ライブアクティビティが出ているとき)

    /// ライブアクティビティが出ているとき (LiveActivity)、メニューバーでアートワークの
    /// 代わりに曲名の左に置く BPM の文字。nil なら置かない。空なら記号だけを置く。
    ///
    /// - 通常表示: 分かっていれば値、計測中なら「…」。分からなければ置かない
    /// - 縮小表示: 置かない (曲名を優先する)
    /// - 最小表示: 曲名を出さないので、いつも置く (値が分からなければ記号だけ)
    ///
    /// 自前のライブアクティビティを出しているとき (LiveActivity.mode が app) は、BPM は
    /// ライブアクティビティの右側に出ているので置かない
    func menuBarBPM(_ level: MenuBarDensity.Level) -> String? {
        if LiveActivity.mode == .app { return nil }
        let value: String? = if let bpm {
            "\(Int(bpm.rounded()))"
        } else if measuringBPM {
            "…"
        } else {
            nil
        }
        switch level {
        case .full: return value
        case .compact: return nil
        case .minimal: return value ?? ""
        }
    }

    /// BPM の前に置く記号
    private static var menuBarBPMIcon: NSImage? {
        NSImage.symbol("metronome", pointSize: MenuBarLayout.iconPointSize, color: .black)
    }
    /// 記号と値の間
    private static let menuBarBPMSpacing: CGFloat = 2

    private static func menuBarBPMWidth(_ text: String) -> CGFloat {
        let iconWidth = ceil(menuBarBPMIcon?.size.width ?? 0)
        guard !text.isEmpty else { return iconWidth }
        return iconWidth + menuBarBPMSpacing + ceil(textWidth(text, font: MenuBarLayout.font))
    }

    /// メニューバーの BPM (メトロノームの記号と値)。テンプレート画像として渡すので、黒で描けば
    /// SwiftBar がメニューバーの地に合わせた色にする。記号と文字の高さは sysmon と同じく
    /// MenuBarLayout にそろえる。曲名が続くときは、アートワークと同じく右に余白を足す
    func menuBarBPMImage(_ text: String, withGap: Bool) -> PNGImage {
        let width = Self.menuBarBPMWidth(text)
        return PNGImage.draw(width: width + (withGap ? Self.menuBarArtworkGap : 0), height: MenuBarLayout.height) { _ in
            drawMenuBarBPM(text, color: .black, x: 0)
        }
    }

    private func drawMenuBarBPM(_ text: String, color: NSColor, x: CGFloat) {
        var x = x
        if let icon = NSImage.symbol("metronome", pointSize: MenuBarLayout.iconPointSize, color: color) {
            icon.drawUpright(in: MenuBarLayout.iconRect(icon, x: x))
            x += ceil(icon.size.width) + Self.menuBarBPMSpacing
        }
        guard !text.isEmpty else { return }
        NSAttributedString(string: text, attributes: [.font: MenuBarLayout.font, .foregroundColor: color])
            .draw(at: CGPoint(x: x, y: MenuBarLayout.textTop))
    }

    /// README とテスト用に、メニューバーの見た目 (アートワークか BPM と、曲名) を 1 枚に描く。
    /// 実際のメニューバーでは、曲名は SwiftBar が文字として描く。
    func menuBarPreview(dark: Bool) -> PNGImage {
        if LiveActivity.isShown { return liveActivityMenuBarPreview(dark: dark) }
        let height: CGFloat = 22
        let artSize = Self.menuBarArtworkSize
        let font = NSFont.menuBarFont(ofSize: 0)
        // 一時停止中は、実際のメニューバー (NowPlayingMenu) と同じくアートワークだけ
        let title = track.isPlaying ? menuBarTitle() : ""
        let titleWidth = ceil(textWidth(title, font: font))
        // アートワークと曲名の間は、メニューバーのボタンが空ける 3pt と、アートワークの
        // 画像の右の余白を足したもの。曲名が無ければ (最小表示) アートワークだけ
        let titleX = artSize + 3 + Self.menuBarArtworkGap
        let width = title.isEmpty ? artSize : titleX + titleWidth + 1
        let color = dark ? NSColor(white: 1, alpha: 0.92) : NSColor(white: 0, alpha: 0.85)

        return PNGImage.draw(width: width, height: height) { context in
            drawArtwork(context, in: CGRect(x: 0, y: (height - artSize) / 2, width: artSize, height: artSize),
                        radius: 3, placeholderColor: NSColor(white: 0.55, alpha: 1), shadow: false)
            let lineHeight = ceil(font.ascender - font.descender + font.leading)
            drawText(title, in: CGRect(x: titleX, y: (height - lineHeight) / 2 - 1, width: titleWidth + 1, height: lineHeight),
                     font: font, color: color)
        }
    }

    /// ライブアクティビティが出ているときの `menuBarPreview`。BPM と曲名を並べる。
    /// 一時停止中は、実際のメニューバーと同じく再生のアイコンだけ
    private func liveActivityMenuBarPreview(dark: Bool) -> PNGImage {
        let height = MenuBarLayout.height
        let font = NSFont.menuBarFont(ofSize: 0)
        let color = dark ? NSColor(white: 1, alpha: 0.92) : NSColor(white: 0, alpha: 0.85)
        let level = MenuBarDensity.level("nowplaying")
        guard track.isPlaying else {
            let icon = NSImage.symbol("play.circle", pointSize: MenuBarLayout.iconPointSize, color: color)
            return PNGImage.draw(width: ceil(icon?.size.width ?? 0), height: height) { _ in
                if let icon { icon.drawUpright(in: MenuBarLayout.iconRect(icon, x: 0)) }
            }
        }
        let title = menuBarTitle(level)
        let titleWidth = ceil(textWidth(title, font: font))
        let bpm = menuBarBPM(level)
        let titleX = bpm.map { Self.menuBarBPMWidth($0) + 3 + Self.menuBarArtworkGap } ?? 0
        let width = title.isEmpty ? (bpm.map { Self.menuBarBPMWidth($0) } ?? 0) : titleX + titleWidth + 1
        return PNGImage.draw(width: max(width, 1), height: height) { _ in
            if let bpm { drawMenuBarBPM(bpm, color: color, x: 0) }
            let lineHeight = ceil(font.ascender - font.descender + font.leading)
            drawText(title, in: CGRect(x: titleX, y: (height - lineHeight) / 2 - 1, width: titleWidth + 1, height: lineHeight),
                     font: font, color: color)
        }
    }

    // MARK: - カード

    /// カード: 左にアートワーク (96pt)、右に曲名 (2 行まで)・アーティスト・アルバム、下に再生位置。
    /// BPM が分かっていれば、再生位置の経過時間と残り時間の間に出す。計測しているあいだは
    /// そこに「BPM 計測中…」と出す
    func card(dark: Bool) -> PNGImage {
        let width: CGFloat = 320
        let artSize: CGFloat = 96
        let showsProgress = (track.duration ?? 0) > 0
        let height = artSize + (showsProgress ? 34 : 4)

        // 明るい外観の色は、背後が透けて灰色に見えるポップアップでも読めるように濃くする
        // (sysmon の CardColors に経緯を書いた)
        let primary = dark ? NSColor(white: 0.93, alpha: 1) : NSColor(white: 0.05, alpha: 1)
        let secondary = dark ? NSColor(white: 0.62, alpha: 1) : NSColor(white: 0.2, alpha: 1)
        let progressTrack = dark ? NSColor(white: 1, alpha: 0.15) : NSColor(white: 0, alpha: 0.18)

        return PNGImage.drawCard(width: width, height: height, dark: dark) { context in
            drawArtwork(context, in: CGRect(x: 2, y: 2, width: artSize, height: artSize),
                        radius: 8, placeholderColor: secondary, shadow: true)

            // 右側の文字
            let textX = artSize + 16
            let textAreaWidth = width - textX - 2
            let titleFont = NSFont.card(size: 15, weight: .semibold)
            drawText(track.name, in: CGRect(x: textX, y: 6, width: textAreaWidth, height: 40),
                     font: titleFont, color: primary, lines: 2)
            // 曲名が 1 行に収まるときは、アーティストとアルバムを上に詰める
            let titleHeight = NSAttributedString(string: track.name, attributes: [.font: titleFont])
                .boundingRect(with: CGSize(width: textAreaWidth, height: 40), options: [.usesLineFragmentOrigin]).height
            var y = 6 + min(ceil(titleHeight), 40) + 6
            drawText(track.artist, in: CGRect(x: textX, y: y, width: textAreaWidth, height: 18),
                     font: .card(size: 13), color: primary)
            y += 19
            if !track.album.isEmpty {
                drawText(track.album, in: CGRect(x: textX, y: y, width: textAreaWidth, height: 18),
                         font: .card(size: 12), color: secondary)
            }
            if !track.isPlaying {
                drawText(L("一時停止中", "Paused"), in: CGRect(x: textX, y: artSize - 14, width: textAreaWidth, height: 16),
                         font: .card(size: 11), color: secondary)
            }

            // 下の再生位置
            if showsProgress, let duration = track.duration {
                drawProgress(context, top: artSize + 14, width: width, duration: duration,
                             colors: (bar: primary, track: progressTrack, text: secondary))
            }
        }
    }

    /// 再生位置のバーと、経過時間・残り時間
    private func drawProgress(_ context: CGContext, top: CGFloat, width: CGFloat, duration: Double,
                              colors: (bar: NSColor, track: NSColor, text: NSColor)) {
        let position = min(max(track.position ?? 0, 0), duration)
        let bar = CGRect(x: 2, y: top, width: width - 4, height: 4)
        context.fillRoundedRect(bar, radius: 2, color: colors.track)
        let filled = CGRect(x: bar.minX, y: bar.minY, width: max(4, bar.width * CGFloat(position / duration)), height: 4)
        context.fillRoundedRect(filled, radius: 2, color: colors.bar)

        func minutesAndSeconds(_ t: Double) -> String { String(format: "%d:%02d", Int(t) / 60, Int(t) % 60) }
        let font = NSFont.card(size: 10, digits: .tabular)
        drawText(minutesAndSeconds(position), in: CGRect(x: 2, y: top + 6, width: 60, height: 14),
                 font: font, color: colors.text)
        let remaining = "-" + minutesAndSeconds(duration - position)
        let remainingWidth = ceil(textWidth(remaining, font: font))
        drawText(remaining, in: CGRect(x: width - 2 - remainingWidth, y: top + 6, width: remainingWidth + 1, height: 14),
                 font: font, color: colors.text)
        let bpmText: String? = if let bpm {
            "\(Int(bpm.rounded())) BPM"
        } else if measuringBPM {
            L("BPM 計測中…", "Measuring BPM…")
        } else {
            nil
        }
        if let text = bpmText {
            let bpmWidth = ceil(textWidth(text, font: font))
            drawText(text, in: CGRect(x: (width - bpmWidth) / 2, y: top + 6, width: bpmWidth + 1, height: 14),
                     font: font, color: colors.text)
        }
    }

    // MARK: - アートワークと文字

    /// 角を丸めたアートワーク。無ければ音符のアイコンを置いた四角を描く。
    private func drawArtwork(_ context: CGContext, in rect: CGRect, radius: CGFloat,
                             placeholderColor: NSColor, shadow: Bool) {
        let shape = CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
        if shadow {
            // 影は、アートワークと同じ形の灰色の四角に付けて描く
            context.saveGState()
            context.setShadow(offset: CGSize(width: 0, height: 2), blur: 6, color: NSColor(white: 0, alpha: 0.35).cgColor)
            context.setFillColor(NSColor(white: 0.5, alpha: 1).cgColor)
            context.addPath(shape)
            context.fillPath()
            context.restoreGState()
        }

        context.saveGState()
        context.addPath(shape)
        context.clip()
        if let artwork {
            artwork.drawUpright(in: rect)
        } else {
            context.setFillColor(placeholderColor.withAlphaComponent(0.25).cgColor)
            context.fill(rect)
            NSImage.symbol("music.note", pointSize: rect.height * 0.45, color: placeholderColor)?
                .drawUpright(centeredAt: CGPoint(x: rect.midX, y: rect.midY))
        }
        context.restoreGState()
    }

    /// 文字を四角の中に描く。はみ出す分は末尾を「…」で切る。
    private func drawText(_ string: String, in rect: CGRect, font: NSFont, color: NSColor, lines: Int = 1) {
        let style = NSMutableParagraphStyle()
        style.lineBreakMode = lines == 1 ? .byTruncatingTail : .byWordWrapping
        let text = NSAttributedString(string: string, attributes: [.font: font, .foregroundColor: color, .paragraphStyle: style])
        text.draw(with: rect, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
    }
}
