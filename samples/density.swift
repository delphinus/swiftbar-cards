// README 用に、メニューバーの項目の通常表示・縮小表示・最小表示を並べた絵を組む。
//   swift samples/density.swift <light|dark> <出力の PNG> <見出し>... -- \
//       <プラグインの名前> <PNG>... [<プラグインの名前> <PNG>...]
// 列は見出しの数だけ作る。プラグインごとに 1 行で、左に名前、その右に各列の項目を、
// それぞれメニューバーの帯に載せて並べる。帯の外は透明にする (README の地の色に任せる)。
import AppKit

let a = CommandLine.arguments
let separator = a.firstIndex(of: "--") ?? a.count
let headings = a.count > 3 ? Array(a[3..<separator]) : []
let rest = separator < a.count ? Array(a[(separator + 1)...]) : []
let columns = headings.count
guard a.count >= 3, columns > 0, !rest.isEmpty, rest.count % (columns + 1) == 0 else {
    FileHandle.standardError.write("usage: density.swift <light|dark> <出力> <見出し>... -- <名前> <PNG>... [...]\n".data(using: .utf8)!)
    exit(2)
}
let dark = a[1] == "dark"

/// 2 倍で描いた PNG と、pt の大きさ
func load(_ path: String) -> (NSImage, CGSize) {
    let img = NSImage(contentsOfFile: path)!
    let px = img.representations[0]
    return (img, CGSize(width: CGFloat(px.pixelsWide) / 2, height: CGFloat(px.pixelsHigh) / 2))
}
let rows: [(name: String, images: [(NSImage, CGSize)])] =
    stride(from: 0, to: rest.count, by: columns + 1).map { i in (rest[i], (1...columns).map { load(rest[i + $0]) }) }

let fg = dark ? NSColor(white: 0.93, alpha: 1) : NSColor(white: 0.1, alpha: 1)
let sub = dark ? NSColor(white: 0.65, alpha: 1) : NSColor(white: 0.4, alpha: 1)
let barBG = dark ? NSColor(white: 0.16, alpha: 1) : NSColor(white: 0.93, alpha: 1)
let nameFont = NSFont.monospacedSystemFont(ofSize: 12, weight: .regular)
let headFont = NSFont.systemFont(ofSize: 12, weight: .semibold)
func text(_ s: String, _ font: NSFont, _ color: NSColor) -> NSAttributedString {
    NSAttributedString(string: s, attributes: [.font: font, .foregroundColor: color])
}

let barH: CGFloat = 26, barPad: CGFloat = 10, gap: CGFloat = 16, rowGap: CGFloat = 10, headH: CGFloat = 22
let names = rows.map { text($0.name, nameFont, sub) }
let heads = headings.map { text($0, headFont, fg) }
let nameW = ceil(names.map { $0.size().width }.max() ?? 0)
// 列の幅は、その列でいちばん広い帯 (と見出し) に合わせる
let columnW = (0..<columns).map { c in
    max(ceil(heads[c].size().width), rows.map { $0.images[c].1.width + barPad * 2 }.max() ?? 0)
}
/// 外周の余白 (縁で文字や帯が切れて見えないように)
let margin: CGFloat = 4
let columnX = columnW.indices.map { c in margin + nameW + gap + columnW[..<c].reduce(0) { $0 + $1 + gap } }
let width = columnX[columns - 1] + columnW[columns - 1] + margin
let height = margin + headH + CGFloat(rows.count) * barH + CGFloat(rows.count - 1) * rowGap + margin
let scale: CGFloat = 2

let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(ceil(width * scale)), pixelsHigh: Int(ceil(height * scale)),
                           bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                           colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
rep.size = NSSize(width: width, height: height)
let cg = NSGraphicsContext(bitmapImageRep: rep)!.cgContext
cg.translateBy(x: 0, y: height)
cg.scaleBy(x: 1, y: -1)
NSGraphicsContext.current = NSGraphicsContext(cgContext: cg, flipped: true)

for (c, head) in heads.enumerated() {
    head.draw(at: CGPoint(x: columnX[c], y: margin))
}
for (i, row) in rows.enumerated() {
    let y = margin + headH + CGFloat(i) * (barH + rowGap)
    let name = names[i]
    name.draw(at: CGPoint(x: margin + nameW - name.size().width, y: y + (barH - name.size().height) / 2))
    for (c, (image, size)) in row.images.enumerated() {
        // 帯は項目の幅に合わせる (縮んだ分が帯の長さで分かるように)
        let x = columnX[c]
        let bar = CGRect(x: x, y: y, width: size.width + barPad * 2, height: barH)
        cg.setFillColor(barBG.cgColor)
        cg.addPath(CGPath(roundedRect: bar, cornerWidth: 6, cornerHeight: 6, transform: nil))
        cg.fillPath()
        image.draw(in: CGRect(x: x + barPad, y: y + (barH - size.height) / 2, width: size.width, height: size.height),
                   from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    }
}

try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: a[2]))
