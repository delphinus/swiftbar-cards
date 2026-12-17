import Foundation
#if canImport(Shared)
import Shared
#endif

/// 気象庁のサイトからデータを取る。API キーは要らない。
///
/// アメダスは 10 分ごと、予報は 1 日 3 回 (5 時・11 時・17 時) 更新される。
/// 取ったものはキャッシュのフォルダに書き、読むときはファイルから読む (取得に失敗
/// しても、前に取れたものを出せるように)。
struct JMAClient {
    static let base = URL(string: "https://www.jma.go.jp/bosai/")!

    private let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        // 取ったものはキャッシュのフォルダに置くので、URLSession のキャッシュは使わない。
        // ephemeral でもメモリ上にキャッシュがあり、気象庁の 404 (Last-Modified があり
        // Cache-Control が無い) を数十日有効なものとして残す。まだできていない時系列の
        // ファイルを一度 404 で掴むと、常駐している間は取り直しても通信せずに 404 が
        // 返り、気温のグラフの破線が途中で切れたままになった (2026-11-11)
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.timeoutIntervalForRequest = 10
        configuration.timeoutIntervalForResource = 10
        return URLSession(configuration: configuration)
    }()

    /// `path` (base からの相対) を取る。取れなければ (応答が 200 でなければ) nil。
    /// 気象庁以外のファイル (内閣府の祝日の一覧) は、`path` に URL をそのまま渡す
    func data(_ path: String) async -> Data? {
        let (data, status) = await response(path)
        guard status == 200 else {
            if status != 0 { logger.error("取得に失敗: \(path, privacy: .public): HTTP \(status)") }
            return nil
        }
        return data
    }

    /// `path` を取り、中身と応答の状態コードを返す。通信できなければ状態コードは 0。
    /// 「無い」(404) と「取れなかった」を分けたいとき (地図のタイル) に使う
    func response(_ path: String) async -> (data: Data?, status: Int) {
        guard let url = URL(string: path, relativeTo: Self.base) else { return (nil, 0) }
        if let fixtures = HTTPFixtures.replay {
            return fixtures.response(for: url)
        }
        do {
            let (data, response) = try await session.data(from: url)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            if status == 200 { HTTPFixtures.record?.save(data, for: url) }
            return (data, status)
        } catch {
            logger.error("取得に失敗: \(path, privacy: .public): \(error.localizedDescription, privacy: .public)")
            return (nil, 0)
        }
    }

    /// `path` を取って `file` に書く。取れなければファイルはそのままにして false を返す
    @discardableResult
    func download(_ path: String, to file: URL) async -> Bool {
        guard let data = await data(path) else { return false }
        return (try? data.write(to: file, options: .atomic)) != nil
    }

    /// 予報のファイルが別の府県予報区のものに入っている区域がある (2026-11 に全
    /// 58 区域を取って確かめた)
    static func forecastOffice(for office: String) -> String {
        switch office {
        case "014030": "014100" // 十勝地方 → 釧路・根室地方
        case "460040": "460100" // 奄美地方 → 鹿児島県
        default: office
        }
    }
}

/// 試験で使う、取ったものの写し。気象庁などのサーバへの取得は CI のマシン (海外) からだと
/// 遅いか途切れることがあり、試験が待ち時間を超えて失敗していた。そこで一度録ったものを
/// tests/fixtures/http に置き、試験ではそれを返す。
///
/// - `SWIFTBAR_CARDS_HTTP_FIXTURES=<フォルダ>`: 通信せず、`<フォルダ>/<ホスト>/<パス>` の
///   ファイルを返す。無ければ 404 とみなす
/// - `SWIFTBAR_CARDS_HTTP_RECORD=<フォルダ>`: 通信して、取れたもの (200) を同じ形で書き出す
///
/// どちらも試験用で、利用者が設定するものではない
struct HTTPFixtures {
    let folder: URL

    static let replay = from("SWIFTBAR_CARDS_HTTP_FIXTURES")
    static let record = from("SWIFTBAR_CARDS_HTTP_RECORD")

    private static func from(_ name: String) -> HTTPFixtures? {
        guard let path = ProcessInfo.processInfo.environment[name], !path.isEmpty else { return nil }
        return HTTPFixtures(folder: URL(fileURLWithPath: path))
    }

    func file(for url: URL) -> URL {
        folder.appendingPathComponent(url.host ?? "_").appendingPathComponent(url.path)
    }

    func response(for url: URL) -> (data: Data?, status: Int) {
        guard let data = try? Data(contentsOf: file(for: url)) else { return (nil, 404) }
        return (data, 200)
    }

    func save(_ data: Data, for url: URL) {
        let file = file(for: url)
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: file, options: .atomic)
    }
}
