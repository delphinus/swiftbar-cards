# 開発

[English](../en/development.md) | [README に戻る](../../README.ja.md)

## ビルド

- Swift のプログラムは Swift のパッケージの形 (`Package.swift`) にしてあるので、`swift build` やエディタの補完がそのまま使えます。プラグイン自身は SwiftPM を通さず、`swiftc` で直接コンパイルします。
- 自前のライブアクティビティのアプリ (`Sources/live/`) だけは Xcode のプロジェクトでビルドします。プロジェクトは [XcodeGen](https://github.com/yonaskolb/XcodeGen) の `Sources/live/project.yml` から作ったもので、生成した `NowPlayingLive.xcodeproj` もコミットしてあります (使う人に XcodeGen を要らなくするため)。`project.yml` を変えたら `xcodegen generate` で作り直し、両方をコミットしてください。

## 試験と画像

- `tests/smoke.sh` は、Swift のプログラムをビルドし、各プラグインを動かして、メニューバーの行とカードの画像が出るかを確かめます。CI が push のたびに流します。
  - `weather` が取りに行く気象庁・国土地理院・内閣府のデータは、`tests/fixtures/http` に録ったものを使い、「今」も録った時刻にします。CI のマシンから気象庁への取得は遅いか途切れることがあり、常駐の試験が待ち時間を超えて失敗していたためです。実際に取りに行くときは `SWIFTBAR_CARDS_LIVE_HTTP=1` を付けます。
  - 地点や試験を足して、録ったものに無いデータを取るようになったら、`tests/record-fixtures.sh` で録り直します (「[tests/fixtures](../../tests/fixtures/README.md)」)。
- `samples/render.sh` は `docs/images/en/` と `docs/images/ja/` の画像を描き直します。
  - `nowplaying` と `sysmon` は `--render <JSON> <出力先>` で、与えた値から 1 回だけカードを描けます。値は `samples/` にあります。
  - `weather` は `--once` で、メニューを 1 回だけ出して終わります。また `--render-menubar <天気のアイコン> <気温> <降水確率> <出力先>` で、与えた値からメニューバーの項目だけを描けます (通常表示・縮小表示・最小表示を並べた画像に使います)。
  - 自前のライブアクティビティの画像は、`samples/liveactivity.swift` が Widget のビューを同じ架空の曲で描きます。
  - どれだけ縮めて描くかは `SWIFTBAR_CARDS_COMPACT` で、`nowplaying` のメニューバーをライブアクティビティがあるときの形で描くかは `SWIFTBAR_CARDS_LIVE_ACTIVITY` で決め打ちします (README の画像は `off` で描きます)。

## リリース

- リリースは [Semantic Versioning](https://semver.org/lang/ja/) に従い、`vX.Y.Z` のタグを打ちます。バージョンはすべてのプラグインで共通で、ヘッダの `<xbar.version>` に書きます (SwiftBar のプラグインの設定画面に出ます)。そろっているかは `tests/smoke.sh` が確かめます。
- リリースは [release-please](https://github.com/googleapis/release-please) で行います。コミットメッセージは [Conventional Commits](https://www.conventionalcommits.org/ja/) の形 (`feat(nowplaying): ...`、`fix(weather): ...`) で書きます。次のバージョン・`CHANGELOG.md`・ヘッダの `<xbar.version>` を更新したリリース PR が開いたままになり、それをマージするとタグと GitHub Release ができます。バージョンを手で書き換えないでください。

## ログ

取得や読み込みに失敗したときは、理由を macOS の統合ログに書きます (SwiftBar は常駐型のプラグインの標準エラーを見せないため)。subsystem は `dev.delphinus.swiftbar-cards`、category はプラグインの名前 (`weather`・`sysmon`・`nowplaying`・`locate`・`menubar`) と、自前のライブアクティビティのアプリの `live` です。

```sh
/usr/bin/log show --last 1h --predicate 'subsystem == "dev.delphinus.swiftbar-cards"'
```

zsh では `log` が組み込みコマンドとぶつかるので、フルパスで書きます。

## データ

`scripts/update-telops.sh` は、天気コードの表 `data/jma-telops.json` (英語名・日本語名・代表の天気) を、気象庁の予報のページに埋め込まれた表から作り直します。天気のアイコンは、この表の代表の天気 (晴・曇・雨・雪) で決めます。
