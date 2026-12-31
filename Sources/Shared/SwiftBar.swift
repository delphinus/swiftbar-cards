import AppKit

/// SwiftBar のプラグインとしての出力。メニューの行の書式は
/// https://github.com/swiftbar/SwiftBar#plugin-api にある。
public enum SwiftBar {
    /// 画像だけの行。動作を付けない (無効な項目になる) ので、マウスを載せても選択の色で
    /// 塗られない。画像は無効な項目でも薄くならない。
    ///
    /// macOS 26 の SwiftBar は、画像の後ろに空白を 2 つ、項目の文字と同じフォントで足す
    /// (MenuBarItem.swift の menuTitle)。文字が空だとメニューの標準の大きさになり、カードの
    /// 右が 7pt 余計に空く。幅の無い文字 (U+2060) を 1pt で置いて、空白も 1pt にする。
    /// U+200B は SwiftBar が前後の空白として取り除くので使えない。
    public static func imageLine(_ image: PNGImage) -> String {
        let parameters = "image=\(image.base64) \(sizeParameters(image.size))"
        if #available(macOS 26, *) { return "\u{2060} | \(parameters) size=1" }
        return " | \(parameters)"
    }

    /// `imageLine` で書いた行の画像の左に、透明な幅 `space` を足す。`imageLine` の形で
    /// ない行はそのまま返す。
    public static func imageLine(_ line: String, addingLeadingSpace space: CGFloat) -> String {
        let prefix = " | image="
        guard space > 0, let start = line.range(of: prefix)?.upperBound else { return line }
        guard let end = line[start...].firstIndex(of: " "),
              let data = Data(base64Encoded: String(line[start..<end])),
              let width = parameter("width", in: line), let height = parameter("height", in: line)
        else { return line }
        let image = PNGImage(data: data, size: CGSize(width: width, height: height))
        return imageLine(image.addingLeadingSpace(space))
    }

    private static func parameter(_ name: String, in line: String) -> CGFloat? {
        guard let range = line.range(of: " \(name)=") else { return nil }
        return Double(line[range.upperBound...].prefix { $0.isNumber }).map { CGFloat($0) }
    }

    /// メニューバーの画像の行。SwiftBar は「明るい用,暗い用」の 2 枚から、メニューバーの
    /// 見た目に合うほうを選ぶ。2 枚は同じ大きさであること。
    public static func menuBarImageLine(light: PNGImage, dark: PNGImage) -> String {
        " | image=\(light.base64),\(dark.base64) \(sizeParameters(light.size))"
    }

    /// テンプレート画像だけのメニューバーの行。画像の色は使わず、形 (不透明なところ) を
    /// メニューバーの地に合わせた色で描く。モニタごとの地にも合う。
    public static func menuBarTemplateImageLine(_ image: PNGImage) -> String {
        " | templateImage=\(image.base64) \(sizeParameters(image.size))"
    }

    /// 画像と文字を並べたメニューバーの行。文字は SwiftBar がメニューバーの文字として
    /// 描くので、色がモニタごとのメニューバーの地に合う (画像に描いた白や黒の文字は、
    /// メインのモニタに合わせた 1 枚がほかのモニタにも出るので、地によって消える)。
    /// 画像は明るい用と暗い用を分けない。
    ///
    /// 文字の中の「|」は引数との区切りに、「\」はエスケープに使われるので置き換える。
    /// 「:名前:」を SF Symbols や絵文字に置き換える機能 (symbolize・emojize) も切る。
    public static func menuBarLine(title: String, image: PNGImage) -> String {
        "\(escapedTitle(title)) | image=\(image.base64) \(sizeParameters(image.size)) symbolize=false emojize=false"
    }

    /// テンプレート画像と文字を並べたメニューバーの行。画像も文字もメニューバーの地に
    /// 合わせた色で描かれる。文字の扱いは `menuBarLine(title:image:)` と同じ
    public static func menuBarLine(title: String, templateImage image: PNGImage) -> String {
        "\(escapedTitle(title)) | templateImage=\(image.base64) \(sizeParameters(image.size)) symbolize=false emojize=false"
    }

    /// 文字だけのメニューバーの行。文字の扱いは `menuBarLine(title:image:)` と同じ
    public static func menuBarLine(title: String) -> String {
        "\(escapedTitle(title)) | symbolize=false emojize=false"
    }

    private static func escapedTitle(_ title: String) -> String {
        title
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "|", with: "｜")
            .replacingOccurrences(of: "\n", with: " ")
    }

    private static func sizeParameters(_ size: CGSize) -> String {
        "width=\(Int(ceil(size.width))) height=\(Int(ceil(size.height)))"
    }

    /// 常駐型 (streamable) のプラグインとして出力する前に呼ぶ。標準出力を行ごとに
    /// 書き出すようにする (何もしないと、パイプへの出力はまとめて書き出される)。
    public static func beginStreaming() {
        setvbuf(stdout, nil, _IOLBF, 0)
    }

    /// 常駐型のプラグインのメニューを差し替える。中身の後ろに区切りの「~~~」を書く
    /// (プラグインのシェルスクリプトにある useTrailingStreamSeparator)。
    public static func replaceMenu(with lines: [String]) {
        print(lines.joined(separator: "\n") + "\n~~~")
        fflush(stdout)
    }
}

/// OS の外観がダークモードか
public func isDarkAppearance() -> Bool {
    // 常駐していると UserDefaults の値が古いままになるので、読み直させる
    CFPreferencesAppSynchronize(kCFPreferencesAnyApplication)
    return UserDefaults.standard.string(forKey: "AppleInterfaceStyle") == "Dark"
}

/// 標準エラー出力にメッセージを書いて、終了コード 1 で終わる
public func exitWithError(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
}
