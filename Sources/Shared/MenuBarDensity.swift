import AppKit

/// メニューバーの項目をどれだけ縮めて描くか。
///
/// MacBook のメニューバーの右側 (ノッチの右) に項目が収まらないと、macOS は収まらない
/// 分を隠す。そのときは各プラグインが項目を縮めて (出す値を減らし、グラフや間隔を
/// 詰めて) 描き、できるだけ全部が出るようにする。縮め方は通常表示 (`full`)・縮小表示
/// (`compact`)・最小表示 (`minimal`) の 3 段階。最小表示を持たないプラグイン (weather) は、
/// 最小表示でも縮小表示と同じに描く。
///
/// 決めるのは、常駐する小さな .app (Sources/menubar/、キャッシュの swiftbar-cards.app)。
/// アクセシビリティ API でメニューバーの項目を読み、隠れている項目があれば 1 段縮め、
/// 1 段戻しても収まるだけ空いていれば戻すと決めて、キャッシュのフォルダに書く。決めるのは
/// プラグインごとで、全部を縮小表示にしてから最小表示にする。空いている幅に収まるものから
/// 戻す (sysmon、weather、nowplaying の順)。プラグインはそれを読み、1 段戻したときに増える
/// 幅と 1 段縮めたときに減る幅を書いて返す (`report`)。
///
/// .app が決められないとき (アクセシビリティが許可されていない、動いていない、
/// 隠れた項目のボタンが無い macOS) は、ディスプレイの構成で決める。外部の
/// ディスプレイが 1 台も無ければ縮小表示にする。SwiftBar はどのディスプレイのメニューバーにも
/// 同じ画像を出すので、外部のディスプレイがあれば広いほうで見る前提で縮めない。
///
/// SWIFTBAR_CARDS_COMPACT を off / on / minimal にすると、通常表示・縮小表示・最小表示の
/// どれかに決め打ちできる。
public enum MenuBarDensity {
    /// 縮め方。値が大きいほど狭い
    public enum Level: Int, Comparable, CaseIterable, Sendable {
        case full, compact, minimal

        /// 状態ファイルや報告のファイルに書く名前
        public var name: String {
            switch self {
            case .full: "full"
            case .compact: "compact"
            case .minimal: "minimal"
            }
        }

        public init?(name: some StringProtocol) {
            guard let level = Level.allCases.first(where: { $0.name == name }) else { return nil }
            self = level
        }

        /// 1 段広い描き方。通常表示なら nil
        public var wider: Level? { Level(rawValue: rawValue - 1) }
        /// 1 段狭い描き方。最小表示なら nil
        public var narrower: Level? { Level(rawValue: rawValue + 1) }

        public static func < (a: Level, b: Level) -> Bool { a.rawValue < b.rawValue }
    }

    /// `plugin` の描き方。`plugin` は `report` に渡すものと同じ名前
    public static func level(_ plugin: String) -> Level {
        let (value, source): (Level, String)
        if let override {
            (value, source) = (override, "SWIFTBAR_CARDS_COMPACT")
        } else if let decision = watcherDecision(plugin) {
            (value, source) = (decision, "swiftbar-cards.app")
        } else {
            (value, source) = (hasExternalDisplay() ? .full : .compact, "displays")
        }
        // 変わったときだけ、何で決めたかを統合ログに残す (切り替わりの原因を追うため)
        if value != lastLogged?.value || source != lastLogged?.source {
            lastLogged = (value, source)
            makeLogger("menubar").notice("\(ProcessInfo.processInfo.processName, privacy: .public): \(value.name, privacy: .public) (\(source, privacy: .public))")
        }
        return value
    }

    nonisolated(unsafe) private static var lastLogged: (value: Level, source: String)?

    /// `width` (描き方ごとの項目の幅) から、1 段戻したときに増える幅と 1 段縮めたときに
    /// 減る幅を出して `report` する。
    ///
    /// 減る幅は、幅が実際に減る段まで先を見て出す。1 段縮めても幅が変わらない (曲名が
    /// 縮小表示の幅に収まっている nowplaying の通常表示など) ときに 0 と報告すると、
    /// 決める側はそれ以上縮められないとみなし、最小表示まで縮めれば収まるのに隠れた
    /// ままになる。決める側は 1 段ずつ縮めるので、幅の変わらない段を経て次の段まで縮める
    public static func report(plugin: String, level: Level, width: (Level) -> CGFloat) {
        let current = width(level)
        var narrower: CGFloat = 0
        var next = level.narrower
        while let step = next {
            narrower = current - width(step)
            if narrower > 0 { break }
            next = step.narrower
        }
        report(plugin: plugin, level: level, wider: level.wider.map { width($0) - current } ?? 0, narrower: max(0, narrower))
    }

    /// 1 段戻したときに増える幅 (`wider`) と、1 段縮めたときに減る幅 (`narrower`) を、
    /// 決める側 (swiftbar-cards.app) に伝える。戻せない (通常表示) なら `wider` は 0、
    /// それ以上縮められないなら `narrower` は 0 にする。描くたびに呼んでよい (変わったとき
    /// だけ書く)。`plugin` はファイル名に使う。
    ///
    /// 決める側は、1 時間より古い報告を止めたプラグインのものとみなして使わない。値が
    /// 変わらないまま動いているプラグインが外れないよう、10 分たったら更新時刻だけを
    /// 新しくする (中身を書き直すとフォルダの変化として全部のプラグインに届くため)
    public static func report(plugin: String, level: Level, wider: CGFloat, narrower: CGFloat) {
        guard override == nil else { return }
        func points(_ width: CGFloat) -> Int { Int(ceil(max(0, width))) }
        let line = "\(level.name) \(points(wider)) \(points(narrower))"
        let file = folder.appendingPathComponent("menubar-extra-\(plugin)")
        // ファイルが無いか時刻を読めなければ、書き直す
        if reported[plugin] == line,
           let date = (try? FileManager.default.attributesOfItem(atPath: file.path))?[.modificationDate] as? Date {
            guard Date().timeIntervalSince(date) >= 600 else { return }
            if (try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: file.path)) != nil { return }
        }
        reported[plugin] = line
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try (line + "\n").write(to: file, atomically: true, encoding: .utf8)
        } catch {
            makeLogger("menubar").error("書けない: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// キャッシュのフォルダ。~ の展開は環境変数 HOME を見ないので、HOME から組む
    /// (HOME を一時ディレクトリにして動かすテストで、本物を書き換えない)
    public static let folder: URL = {
        let home = ProcessInfo.processInfo.environment["HOME"] ?? NSHomeDirectory()
        return URL(fileURLWithPath: home).appendingPathComponent("Library/Caches/swiftbar-cards")
    }()

    /// SWIFTBAR_CARDS_COMPACT で決め打ちした描き方
    private static var override: Level? {
        switch ProcessInfo.processInfo.environment["SWIFTBAR_CARDS_COMPACT"] {
        case "off": .full
        case "on": .compact
        case "minimal": .minimal
        default: nil
        }
    }

    nonisolated(unsafe) private static var reported: [String: String] = [:]

    // MARK: - swiftbar-cards.app

    private static var stateFile: URL { folder.appendingPathComponent("menubar-state") }
    private static var app: URL { folder.appendingPathComponent("swiftbar-cards.app") }
    nonisolated(unsafe) private static var launchedAt = Date.distantPast

    /// swiftbar-cards.app が決めた `plugin` の描き方。決められていなければ nil。動いていなければ
    /// 起動する。
    ///
    /// 状態ファイルの 2 つめの欄は、プラグインごとの描き方を `,` で並べたもの
    /// (`sysmon=full,weather=compact,nowplaying=minimal,*=compact`)。`*` は、まだ幅を
    /// 報告していないプラグインの描き方。`unknown` なら決められていない。描き方の名前
    /// だけのときは全部のプラグインに当てる (プラグインごとに決めるようになる前の .app が書いたもの)。
    private static func watcherDecision(_ plugin: String) -> Level? {
        guard let fields = (try? String(contentsOf: stateFile, encoding: .utf8))?.split(separator: " "),
              fields.count >= 2, let pid = pid_t(fields[0]), kill(pid, 0) == 0 else {
            launchWatcher()
            return nil
        }
        return decision(in: String(fields[1]), for: plugin)
    }

    /// 状態ファイルの 2 つめの欄から、`plugin` の描き方を引く (`watcherDecision`)
    static func decision(in field: String, for plugin: String) -> Level? {
        guard field.contains("=") else { return Level(name: field) }
        var modes: [Substring: Substring] = [:]
        for pair in field.split(separator: ",") {
            let parts = pair.split(separator: "=", maxSplits: 1)
            if parts.count == 2 { modes[parts[0]] = parts[1] }
        }
        return (modes[Substring(plugin)] ?? modes["*"]).flatMap { Level(name: $0) }
    }

    /// swiftbar-cards.app を裏で起動する (open -g と同じく前に出さない)。.app が二重に動かない
    /// ようにしているので、3 つのプラグインが起動しても 1 つだけが残る
    private static func launchWatcher() {
        guard FileManager.default.fileExists(atPath: app.path), Date().timeIntervalSince(launchedAt) > 30 else { return }
        launchedAt = Date()
        let open = Process()
        open.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        open.arguments = ["-g", "-a", app.path, "--args", folder.path]
        do {
            try open.run()
        } catch {
            makeLogger("menubar").error("swiftbar-cards.app を起動できない: \(error.localizedDescription, privacy: .public)")
        }
    }

    // MARK: - ディスプレイの構成

    /// 内蔵でないディスプレイが動いているか。調べられなければ true (縮めない)
    private static func hasExternalDisplay() -> Bool {
        var count: UInt32 = 0
        guard CGGetActiveDisplayList(0, nil, &count) == .success, count > 0 else { return true }
        var displays = [CGDirectDisplayID](repeating: 0, count: Int(count))
        guard CGGetActiveDisplayList(count, &displays, &count) == .success else { return true }
        return displays.prefix(Int(count)).contains { CGDisplayIsBuiltin($0) == 0 }
    }

    // MARK: - 変化の通知

    nonisolated(unsafe) private static var handler: (() -> Void)?
    nonisolated(unsafe) private static var observedPlugin = ""
    nonisolated(unsafe) private static var queue = DispatchQueue.main
    nonisolated(unsafe) private static var lastValue: Level?
    nonisolated(unsafe) private static var folderWatcher: DispatchSourceFileSystemObject?

    /// `level(plugin)` が変わったら、`handler` を `queue` で呼ぶ。1 つのプログラムで 1 回だけ
    /// 呼ぶ。気付くきっかけは次の 2 つ。
    /// - キャッシュのフォルダの変化 (swiftbar-cards.app が決め直した)
    /// - ディスプレイの抜き差し (.app が決められないとき)。登録したスレッドの RunLoop に
    ///   届くので、RunLoop.main を回しているプログラムでだけ働く。回していない sysmon は
    ///   10 秒ごとに描き直すときに `level` を見るので、それで足りる
    public static func observeChanges(plugin: String, on queue: DispatchQueue = .main, _ handler: @escaping () -> Void) {
        guard self.handler == nil else { return }
        self.handler = handler
        self.observedPlugin = plugin
        self.queue = queue
        lastValue = level(plugin)

        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let descriptor = open(folder.path, O_EVTONLY)
        if descriptor >= 0 {
            let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: descriptor, eventMask: .write, queue: queue)
            source.setEventHandler { notifyIfChanged() }
            source.setCancelHandler { close(descriptor) }
            source.resume()
            folderWatcher = source
        }
        CGDisplayRegisterReconfigurationCallback({ _, flags, _ in
            // 構成が変わり始めるときにも呼ばれるので、変わり終わったときだけ見る。
            // ディスプレイ 1 台ごとに呼ばれるが、前と同じなら何もしない
            guard !flags.contains(.beginConfigurationFlag) else { return }
            MenuBarDensity.queue.async { MenuBarDensity.notifyIfChanged() }
        }, nil)
    }

    /// フォルダの変化はプラグインが `report` で書いたときにも届くが、描き方が前と
    /// 同じなら何もしない
    private static func notifyIfChanged() {
        let value = level(observedPlugin)
        guard value != lastValue else { return }
        lastValue = value
        handler?()
    }
}
