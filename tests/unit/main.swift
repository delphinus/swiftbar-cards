// 画像の幅だけでは確かめられないものの試験 (tests/smoke.sh がビルドして動かす)。
// HOME は一時ディレクトリ、SWIFTBAR_CARDS_LIVE_ACTIVITY は app で動かす。
import AppKit

var failures = 0
func check<T: Equatable>(_ what: String, _ got: T, _ want: T) {
    if got == want { return }
    failures += 1
    print("  \(what): \(got) (\(want) を期待)")
}
func title(_ name: String, _ level: MenuBarDensity.Level) -> String {
    let track = Track(state: .playing, id: "unit", name: name, artist: "", album: "", position: nil, duration: nil)
    return NowPlayingImages(track: track, artwork: nil).menuBarTitle(level)
}

// 括弧を除く
for (name, want) in [
    ("Sample Song (Someone Remix) [Mixed]", "Sample Song"),
    ("Sample (feat. A (B)) Song", "Sample Song"),
    ("(Intro) Sample", "Sample"),
    ("サンプル（リミックス）【限定】", "サンプル"),
    ("(Untitled)", "(Untitled)"),
    ("Sample (unclosed", "Sample (unclosed"),
    ("Sample", "Sample"),
] {
    check("withoutBrackets(\(name))", NowPlayingImages.withoutBrackets(name), want)
}

// 収まるなら省かず、収まらなければ括弧の中から省き、それでも長ければ切る
check("通常表示", title("Sample Song (Remix) [Mixed]", .full), "Sample Song (Remix) [Mixed]")
check("縮小表示", title("Sample Song (Remix) [Mixed]", .compact), "Sample Song")
check("縮小表示で収まる曲名", title("Abc (Mix)", .compact), "Abc (Mix)")
let long = title("A Very Long Sample Title (Remix)", .minimal)
check("最小表示でも曲名を出す", long.hasPrefix("A") && long.hasSuffix("…") && !long.contains("("), true)

// 値が変わらなくても、古くなった報告は更新時刻を新しくする
let file = MenuBarDensity.folder.appendingPathComponent("menubar-extra-unit")
func modified() -> Date { (try? FileManager.default.attributesOfItem(atPath: file.path))?[.modificationDate] as? Date ?? .distantPast }
func report() { MenuBarDensity.report(plugin: "unit", level: .full, wider: 0, narrower: 10) }
report()
check("報告の中身", (try? String(contentsOf: file, encoding: .utf8)) ?? "", "full 0 10\n")
let recent = Date(timeIntervalSinceNow: -300)
try FileManager.default.setAttributes([.modificationDate: recent], ofItemAtPath: file.path)
report()
check("新しい報告には触らない", abs(modified().timeIntervalSince(recent)) < 1, true)
try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSinceNow: -7200)], ofItemAtPath: file.path)
report()
check("古い報告の時刻を新しくする", Date().timeIntervalSince(modified()) < 60, true)
try FileManager.default.removeItem(at: file)
report()
check("消えた報告を書き直す", FileManager.default.fileExists(atPath: file.path), true)

exit(failures == 0 ? 0 : 1)
