// プラグインがメニューバーの項目をどれだけ縮めて描くか (Sources/Shared/MenuBarDensity.swift) を
// 決める、常駐するプログラム。描き方は通常表示 (full)・縮小表示 (compact)・最小表示
// (minimal) の 3 段階。
//
// MacBook のノッチの右にメニューバーの項目が収まらないと、macOS は収まらない分を隠し、
// 代わりに「非表示のメニューバー項目を表示」のボタンを出す (MenuBarAgent の項目で、
// AXIdentifier が menu-bar-overflow-indicator)。このボタンがあるかと、項目が並んでいる
// 位置をアクセシビリティ API で読み、縮めるか戻すかを決めてキャッシュのフォルダに書く。
//
// アクセシビリティの許可は、ほかのアプリを操作できる強い許可。このプログラムは
// メニューバーの項目の属性 (位置・大きさ・識別子) を読むだけで、操作 (クリック・
// 値の書き換え・キーの送信) は一切しない。
//
// 位置情報の Locate.app (Sources/locate/) と同じく、SwiftBar から起動したプログラムには
// 自分の許可を持たせられないので .app の形にし (scripts/lib.sh の build_app)、
// `open` で起動してもらう。プラグインは、このプログラムが動いていなければ起動する。
//
//   open -g -a <.app> --args <キャッシュのフォルダ>
//
// キャッシュのフォルダ (~/Library/Caches/swiftbar-cards) のファイル:
// - menubar-state          ここが書く。「pid 描き方 理由」の 1 行。描き方はプラグインごとの
//                          描き方を `,` で並べたもの (sysmon=full,weather=compact,
//                          nowplaying=minimal,*=compact)。`*` はまだ幅を報告していない
//                          プラグインの描き方。決められないときは unknown で、プラグインは
//                          ディスプレイの構成で決める
// - menubar-extra-<名前>   プラグインが書く。「今の描き方 (full|compact|minimal) 1 段戻した
//                          ときに増える幅 (pt) 1 段縮めたときに減る幅 (pt)」の 1 行。減る幅が
//                          0 なら、それ以上は縮めない (最小表示を持たない weather の縮小表示、
//                          曲名を出していない nowplaying)
// - menubar-asked          許可を求めたら置く。起動のたびにダイアログを出さない (ビルドし
//                          直して、これより .app が新しくなったら、もう一度求める)
//
// 決め方 (プラグインごとに 1 段ずつ動かす。優先順は sysmon、weather、nowplaying):
// - 1 段縮める順番は、今の段が浅いもの (通常表示 → 縮小表示 → 最小表示) から、同じ段
//   なら優先順の低いものから。全部を縮小表示にしてから、最小表示にする。戻す順番はその逆。
// - ボタンが出ていたら (隠れている項目があれば)、まだ縮められる (1 段縮めたときに減る
//   幅が 0 でない) プラグインのうち、縮める順番のいちばん先のものを 1 段縮める。
// - ボタンが無ければ、縮めているプラグインのうち、1 段戻したときに増える幅が空いている
//   幅に収まるもので、戻す順番のいちばん先のものを 1 段戻す。先のものが収まらなければ、
//   後のものだけでも戻す。収まる状態が 6 秒続き、そのプラグインを縮めてから 60 秒たって
//   いたら戻す (見積もりが外れて、縮める・戻すを繰り返さないように)。60 秒たつのを
//   待っている間は、それより後のプラグインも戻さない。
// - 縮めているプラグインが収まらなくても、縮める順番がその戻す 1 段より先のプラグインを
//   縮めれば収まるなら、そちらを縮めて空きを回す (後のものが先に戻って空きを使ったときに、
//   先のものが戻れなくならないように)。縮めれば収まる状態が 6 秒続いたら縮める。縮めた
//   プラグインは 60 秒戻さないので、その間に先のものが戻る。順番で比べるので、回した
//   空きを逆向きに回し返すことは無い。
// - 1 回に動かすのは 1 つだけ。動かしたら、そのプラグインが描き直した (報告の描き方が
//   変わった) のを見届けてから、次の判断をする (描き直す前のメニューバーの幅で、
//   もう 1 つ動かしてしまわないように)。
// - 項目を読めなかったアプリがあった回は、判断しない。
// - 空いている幅は、いちばん左の項目の x から、ノッチの右端に余白を足した位置を
//   引いたもの。余白は、全部が収まっていたときにいちばん左の項目が置かれた位置から
//   測った (ノッチの右端 848.5、項目 891)。

import AppKit
import os

let args = CommandLine.arguments
guard args.count >= 2 else {
    FileHandle.standardError.write("usage: menubar <キャッシュのフォルダ>\n".data(using: .utf8)!)
    exit(2)
}
let cacheDir = URL(fileURLWithPath: args[1], isDirectory: true)
let stateFile = cacheDir.appendingPathComponent("menubar-state")
let askedFile = cacheDir.appendingPathComponent("menubar-asked")

/// 失敗したときの記録。Shared を使わないので、Shared の makeLogger と同じ subsystem で作る
let logger = Logger(subsystem: "dev.delphinus.swiftbar-cards", category: "menubar")

/// メニューバーの項目のうち、判定に使う属性
struct MenuBarItem {
    let frame: CGRect
    let identifier: String
}

/// 描き方。値が大きいほど狭い。Shared の MenuBarDensity.Level と同じもの (この .app は
/// Shared を使わずにビルドする)
enum Level: Int, Comparable, CaseIterable {
    case full, compact, minimal

    var name: String {
        switch self {
        case .full: "full"
        case .compact: "compact"
        case .minimal: "minimal"
        }
    }

    init?(name: some StringProtocol) {
        guard let level = Level.allCases.first(where: { $0.name == name }) else { return nil }
        self = level
    }

    /// 1 段広い描き方。通常表示なら nil
    var wider: Level? { Level(rawValue: rawValue - 1) }
    /// 1 段狭い描き方。最小表示なら nil
    var narrower: Level? { Level(rawValue: rawValue + 1) }

    static func < (a: Level, b: Level) -> Bool { a.rawValue < b.rawValue }
}

/// プラグインが書いた、今の描き方と幅
struct Report {
    let level: Level
    /// 1 段戻したときに増える幅
    let wider: CGFloat
    /// 1 段縮めたときに減る幅
    let narrower: CGFloat
}

final class Watcher {
    /// 何秒ごとに読むか
    let interval: TimeInterval = 2
    /// 縮めてから戻すまで、最低限空ける秒数
    let holdAfterCompact: TimeInterval = 60
    /// ノッチの右端から、いちばん左の項目までの余白
    let notchMargin: CGFloat = 42.5
    /// 戻すときに、増える幅に足しておく余裕
    let slack: CGFloat = 4
    /// 戻すのは、空きが足りる状態がこの秒数続いてから。1 回だけ読み違えた値で戻さない
    /// (SwiftBar の項目が一瞬読めず、空きを 435pt と見積もって戻し、2 秒後に溢れて
    /// 縮め直したことがあった)
    let fitsFor: TimeInterval = 6

    /// 戻す優先順。ここに無いプラグインは、これらの後に名前の順で並べる
    let priority = ["sysmon", "weather", "nowplaying"]
    /// 動かしたプラグインが描き直すのを待つ秒数。過ぎたら待たずに次の判断をする
    let redrawTimeout: TimeInterval = 10

    /// プラグインごとの描き方
    private var modes: [String: Level] = [:]
    /// プラグインごとの、最後に縮めた時刻
    private var compactedAt: [String: Date] = [:]
    /// 戻す候補と、空きが足りると見え始めた時刻。足りなくなったら nil に戻す
    private var fitsSince: (plugin: String, date: Date)?
    /// 縮めて空きを譲る候補と、譲れば上が収まると見え始めた時刻
    private var yieldSince: (plugin: String, date: Date)?
    /// 動かしたプラグインと、そのときの描き方。描き直すまで次の判断をしない
    private var waiting: (plugin: String, level: Level, date: Date)?
    private var lastWritten = ""
    /// メニューバーに項目を出しているアプリ。全部のアプリを毎回調べると、応答しない
    /// プロセスの打ち切り (0.5 秒) を待つことがあるので、調べ直すのは間を空ける
    private var appsWithItems: [pid_t] = []
    private var scannedAt = Date.distantPast
    private let executableDate = Watcher.modificationDate(Bundle.main.executableURL)

    func start() {
        // 許可を求めるダイアログ (システム設定の「デバイスの制御とデータへのアクセス」へ案内される) は、初回と、
        // ビルドし直したあとの最初の起動でだけ出す。アドホック署名なので、ビルドし直すと
        // 前の許可は通らなくなる (設定には ON のまま出る。一度外して付け直す)
        let askedDate = Watcher.modificationDate(askedFile) ?? .distantPast
        if !AXIsProcessTrusted(), askedDate < executableDate ?? .distantPast {
            _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
            FileManager.default.createFile(atPath: askedFile.path, contents: Data())
        }
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                self?.scannedAt = .distantPast
            }
        }
        Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in self?.tick() }
        tick()
    }

    private func tick() {
        // ビルドし直されたら終わる。次にプラグインが新しいほうを起動する
        if Watcher.modificationDate(Bundle.main.executableURL) != executableDate { exit(0) }
        guard AXIsProcessTrusted() else { return writeUnknown("untrusted") }
        guard NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.MenuBarAgent").first != nil else {
            return writeUnknown("no-menubar-agent")
        }
        if Date().timeIntervalSince(scannedAt) > 60 { scanApps() }

        // 項目を読めなかったアプリが 1 つでもあれば、その回は判断しない (空きを広く
        // 見積もってしまう)。アプリが終わっていたときは、次に調べ直すときに外れる
        let perApp = appsWithItems.map(Watcher.items(of:))
        guard !perApp.contains(where: { $0 == nil }) else {
            scannedAt = .distantPast
            return
        }
        let items = perApp.flatMap { $0 ?? [] }
        let overflowing = items.contains { $0.identifier.hasPrefix("menu-bar-overflow-indicator") }
        let reports = readReports()
        // 初めて見たプラグイン (起動したときは全部) は、今の描き方から始める
        for (plugin, report) in reports where modes[plugin] == nil {
            modes[plugin] = report.level
        }

        // 動かしたプラグインが描き直すのを待つ。描き直したのを見たら、メニューバーに
        // 並び直すのを待って、次の回から判断する
        if let waiting {
            if reports[waiting.plugin]?.level == waiting.level || Date().timeIntervalSince(waiting.date) > redrawTimeout {
                self.waiting = nil
            }
            return
        }

        // 判断するのは、幅を報告しているプラグインだけ。優先順の高いものから並べる
        let ordered = reports.keys.sorted { a, b in
            let (ia, ib) = (priority.firstIndex(of: a) ?? priority.count, priority.firstIndex(of: b) ?? priority.count)
            return ia != ib ? ia < ib : a < b
        }
        let rank = Dictionary(uniqueKeysWithValues: ordered.enumerated().map { ($1, $0) })
        /// `plugin` を `level` から 1 段縮める手順が、縮める順番の何番目か。段が浅いものが先、
        /// 同じ段なら優先順の低いものが先。1 段戻す手順は、戻した先の段から縮める手順の逆
        func shrinkKey(_ plugin: String, from level: Level) -> (Int, Int) { (level.rawValue, -rank[plugin]!) }
        func before(_ a: (Int, Int), _ b: (Int, Int)) -> Bool { a.0 != b.0 ? a.0 < b.0 : a.1 < b.1 }
        func level(_ plugin: String) -> Level { modes[plugin] ?? .full }

        if overflowing {
            fitsSince = nil
            let shrinkable = ordered.filter { reports[$0]!.narrower > 0 && level($0).narrower != nil }
            if let plugin = shrinkable.min(by: { before(shrinkKey($0, from: level($0)), shrinkKey($1, from: level($1))) }) {
                set(plugin, level(plugin).narrower!)
                return write("overflow \(plugin)")
            }
            return write("overflow")
        }

        let free = freeWidth(items)
        // 戻す候補を、戻す順番に並べたもの (縮める順番の逆)
        let restorable = ordered
            .filter { level($0).wider != nil }
            .sorted { before(shrinkKey($1, from: level($1).wider!), shrinkKey($0, from: level($0).wider!)) }

        // 縮めているプラグインが空きに収まらなくても、縮める順番がそれより先のプラグインを
        // 縮めれば収まるなら、そちらを縮めて空きを回す (後のものが先に戻って空きを使い、
        // 先のものが戻れなくなった状態を直す)
        if let (plugin, beneficiary) = yieldTarget(restorable, ordered, reports, free, key: shrinkKey, before: before, level: level) {
            fitsSince = nil
            if yieldSince?.plugin != plugin { yieldSince = (plugin, Date()) }
            if let since = yieldSince?.date, Date().timeIntervalSince(since) >= fitsFor {
                yieldSince = nil
                set(plugin, level(plugin).narrower!)
            }
            return write(String(format: "yield=%@>%@ free=%.0f", plugin, beneficiary, free))
        }
        yieldSince = nil

        // 戻すのは、収まるもののうち戻す順番のいちばん先のもの。先のものが収まらなければ、
        // 後のものだけでも戻す
        guard let candidate = restorable.first(where: { free >= reports[$0]!.wider + slack }) else {
            fitsSince = nil
            return write(String(format: "free=%.0f", free))
        }
        let reason = String(format: "free=%.0f next=%@+%.0f", free, candidate, reports[candidate]!.wider)
        if fitsSince?.plugin != candidate { fitsSince = (candidate, Date()) }
        if let since = fitsSince?.date, Date().timeIntervalSince(since) >= fitsFor,
           Date().timeIntervalSince(compactedAt[candidate] ?? .distantPast) >= holdAfterCompact {
            fitsSince = nil
            set(candidate, level(candidate).wider!)
        }
        write(reason)
    }

    /// 空きを回すために縮めるプラグインと、回されるプラグイン。戻す候補を戻す順番に見て、
    /// 空きに収まるものがあればそれを戻せばよいので回さない。収まらないものは、縮める
    /// 順番がその戻す 1 段より先のプラグインを、先のものから 1 段ずつ縮めていったときに
    /// 収まるなら、いちばん先のものを縮める (1 回に縮めるのは 1 つ。足りなければ描き直した
    /// あとに次を縮める)
    private func yieldTarget(_ restorable: [String], _ ordered: [String], _ reports: [String: Report], _ free: CGFloat,
                             key: (String, Level) -> (Int, Int), before: ((Int, Int), (Int, Int)) -> Bool,
                             level: (String) -> Level) -> (plugin: String, beneficiary: String)? {
        for plugin in restorable {
            let need = reports[plugin]!.wider + slack
            if free >= need { return nil }
            let restoreKey = key(plugin, level(plugin).wider!)
            let donors = ordered
                .filter { $0 != plugin && reports[$0]!.narrower > 0 && level($0).narrower != nil
                    && before(key($0, level($0)), restoreKey) }
                .sorted { before(key($0, level($0)), key($1, level($1))) }
            var gained: CGFloat = 0
            for donor in donors {
                gained += reports[donor]!.narrower
                if free + gained >= need { return (donors[0], plugin) }
            }
        }
        return nil
    }

    /// `plugin` の描き方を変え、描き直すのを待つ
    private func set(_ plugin: String, _ level: Level) {
        if level > modes[plugin] ?? .full { compactedAt[plugin] = Date() }
        modes[plugin] = level
        waiting = (plugin, level, Date())
    }

    /// 状態ファイルの描き方の欄。`*` (まだ報告していないプラグイン) は、どれかを
    /// 縮めていれば縮小表示にする
    private var modesField: String {
        let pairs = modes.keys.sorted().map { "\($0)=\(modes[$0]!.name)" }
        let fallback = modes.values.contains { $0 > .full } ? "compact" : "full"
        return (pairs + ["*=\(fallback)"]).joined(separator: ",")
    }

    /// 項目のある画面のノッチの右端から、いちばん左の項目までの幅。ノッチの無い画面
    /// (外部のディスプレイ) では、左側はアプリのメニューで、どこまで使えるか分からない
    /// ので、十分に空いているとみなす
    private func freeWidth(_ items: [MenuBarItem]) -> CGFloat {
        guard let leftmost = items.map(\.frame.minX).min() else { return .greatestFiniteMagnitude }
        let screen = NSScreen.screens.first { $0.frame.minX <= leftmost && leftmost < $0.frame.maxX }
        guard let notch = screen?.auxiliaryTopRightArea else { return .greatestFiniteMagnitude }
        return leftmost - (notch.minX + notchMargin)
    }

    /// 全部のアプリから、メニューバーに項目を出しているものを探し直す
    private func scanApps() {
        scannedAt = Date()
        appsWithItems = NSWorkspace.shared.runningApplications.map(\.processIdentifier).filter { pid in
            let app = AXUIElementCreateApplication(pid)
            AXUIElementSetMessagingTimeout(app, 0.5)
            return Watcher.attribute(app, "AXExtrasMenuBar") != nil
        }
    }

    /// アプリがメニューバーに出している項目。読めなければ nil
    private static func items(of pid: pid_t) -> [MenuBarItem]? {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.5)
        guard let bar = attribute(app, "AXExtrasMenuBar"),
              let children = attribute(bar as! AXUIElement, kAXChildrenAttribute) as? [AXUIElement] else { return nil }
        return children.map { child in
            var origin = CGPoint.zero, size = CGSize.zero
            if let value = attribute(child, kAXPositionAttribute) { AXValueGetValue(value as! AXValue, .cgPoint, &origin) }
            if let value = attribute(child, kAXSizeAttribute) { AXValueGetValue(value as! AXValue, .cgSize, &size) }
            return MenuBarItem(frame: CGRect(origin: origin, size: size),
                               identifier: attribute(child, "AXIdentifier") as? String ?? "")
        }
    }

    private static func attribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
    }

    /// プラグインごとの、今の描き方と、1 段戻したときに増える幅・1 段縮めたときに減る幅。
    /// 1 時間より古いもの (止めたプラグイン) は使わない。ただし描き方 (`modes`) は覚えておき、
    /// 状態ファイルにも書き続ける (曲を止めたままの nowplaying のように、書き直さずに
    /// 動いているものがある)。
    ///
    /// 幅が 1 つだけの行 (「compact 38」) は、2 段階だったころのプラグインが書いたもの。
    /// 縮小表示なら戻したときに増える幅、通常表示なら縮めたときに減る幅として読む。
    private func readReports() -> [String: Report] {
        let prefix = "menubar-extra-"
        let files = (try? FileManager.default.contentsOfDirectory(at: cacheDir, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        var reports: [String: Report] = [:]
        for file in files where file.lastPathComponent.hasPrefix(prefix) {
            guard let date = Watcher.modificationDate(file), Date().timeIntervalSince(date) < 3600,
                  let fields = (try? String(contentsOf: file, encoding: .utf8))?
                      .trimmingCharacters(in: .whitespacesAndNewlines).split(separator: " "),
                  fields.count >= 2, let level = Level(name: fields[0])
            else { continue }
            let widths = fields.dropFirst().compactMap { Double($0).map { CGFloat($0) } }
            guard widths.count == fields.count - 1 else { continue }
            let report = widths.count >= 2
                ? Report(level: level, wider: widths[0], narrower: widths[1])
                : Report(level: level, wider: level == .full ? 0 : widths[0], narrower: level == .full ? widths[0] : 0)
            reports[String(file.lastPathComponent.dropFirst(prefix.count))] = report
        }
        return reports
    }

    /// 決めた描き方を書く
    private func write(_ reason: String) { write(modesField, reason) }

    /// 決められないことを書く。次に決められたときは、プラグインの今の描き方から始める
    private func writeUnknown(_ reason: String) {
        modes = [:]
        fitsSince = nil
        yieldSince = nil
        waiting = nil
        write("unknown", reason)
    }

    /// 状態ファイルを書く。プラグインはフォルダの変化で気付くので、描き方か理由の種類が
    /// 変わったときだけ書く (理由の数字の空いている幅は、変わっても書き直さない)
    private func write(_ mode: String, _ reason: String) {
        let key = "\(mode) \(reason.prefix { $0 != "=" })"
        guard key != lastWritten else { return }
        lastWritten = key
        let line = "\(getpid()) \(mode) \(reason)"
        logger.notice("\(line, privacy: .public)")
        do {
            try (line + "\n").write(to: stateFile, atomically: true, encoding: .utf8)
        } catch {
            logger.error("書けない: \(stateFile.path, privacy: .public): \(error.localizedDescription, privacy: .public)")
        }
    }

    private static func modificationDate(_ url: URL?) -> Date? {
        url.flatMap { try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate }
    }
}

// 二重に動かさない (プラグインが 3 つとも起動しようとする)
let others = NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier ?? "")
    .filter { $0.processIdentifier != getpid() }
if !others.isEmpty { exit(0) }

try? FileManager.default.createDirectory(at: cacheDir, withIntermediateDirectories: true)

// .app として起動されるので、NSApplication の run loop の上で動かす。Dock にも
// メニューバーにも出さない (Info.plist の LSUIElement)。
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let watcher = Watcher()
watcher.start()
app.run()
