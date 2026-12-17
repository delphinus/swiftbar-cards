# swiftbar-cards

[English](README.md)

メニューの中身を、文字の行ではなく画像のカードで描く [SwiftBar](https://github.com/swiftbar/SwiftBar) のプラグインです。カードは小さな Swift のプログラムが描き、ライトモードとダークモードで別の色を使います。表示は macOS の言語の設定に合わせて、日本語か英語になります。

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/ja/nowplaying-dark.png">
    <img src="docs/images/ja/nowplaying-light.png" alt="nowplaying" width="280">
  </picture>
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/ja/sysmon-dark.png">
    <img src="docs/images/ja/sysmon-light.png" alt="sysmon" width="280">
  </picture>
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/ja/weather-dark.png">
    <img src="docs/images/ja/weather-light.png" alt="weather" width="280">
  </picture>
</p>

`nowplaying` と `sysmon` の画像は `samples/` の架空の値で描いたもので、`weather` の画像は東京の実際の予報です (2 つめの地点に大阪を設定しています)。

## プラグイン

### nowplaying

Music.app で再生中の曲のアートワーク (macOS 27.3 以降は BPM) と曲名をメニューバーに出し、カードにアルバム・再生位置・BPM を出します。カードをクリックすると、Apple Music・Bandcamp・SoundCloud などで見つけた曲のページを開きます。BPM はタグに無ければ音から推定します。

macOS 27.3 以降では、BPM 付きの自前のライブアクティビティも出せます。

<p align="center">
  <img src="docs/images/ja/liveactivity.png" alt="自前のライブアクティビティ" width="309">
</p>

詳しくは「[nowplaying](docs/ja/nowplaying.md)」。

### sysmon

CPU の推移・メモリ・バッテリー・温度をメニューバーに出し、カードに E / P コアの使用率、CPU とメモリを使っているプロセスの上位、Bluetooth 機器の残量などを出します。詳しくは「[sysmon](docs/ja/sysmon.md)」。

### weather

気象庁のデータで、現在地 (位置情報サービス) や設定した地点の天気をメニューバーに出し、カードに 24 時間の気温のグラフ・地方の予報・週間予報を出します。警報・注意報と雨雲の動きも見られます。詳しくは「[weather](docs/ja/weather.md)」。

## 必要なもの

- macOS 15 以降の Apple シリコンの Mac (M1 Max・macOS 26 で確かめています)
- 常駐型 (streamable) のプラグインに対応した SwiftBar
- `swiftc` を使うための Xcode Command Line Tools (`xcode-select --install`)
- `weather` で現在地を出すには、位置情報サービス (無くても東京を表示します)
- `nowplaying` の自前のライブアクティビティには、macOS 27.3 以降・Xcode 本体・Apple Development の証明書 (無料のアカウントで作れます)

## インストール

```sh
git clone https://github.com/delphinus/swiftbar-cards.git
```

SwiftBar の設定で、プラグインのフォルダをクローンした中の `plugins` ディレクトリにします。プラグインは隣の `Sources` と `scripts` ディレクトリから Swift のプログラムをビルドするので、プラグインのファイルを 1 つずつ別の場所へコピーしたりリンクしたりしないでください。

各プラグインは、初回とソースを変えたときに Swift のプログラムをコンパイルします。できたバイナリは `~/Library/Caches/` の下に置かれます。

初回は、プラグインごとに macOS が許可を求めます。

| プラグイン | 許可 | 使い道 |
|---|---|---|
| `nowplaying` | SwiftBar から Music の操作 | 再生中の曲を問い合わせる |
| `nowplaying` | `swiftbar-cards` のシステムオーディオ録音 | ファイルの無い曲の BPM を音から推定する |
| `weather` | `swiftbar-cards` の位置情報 | 現在地の天気を出す |
| すべて | `swiftbar-cards` のアクセシビリティ | メニューバーが狭いかを調べる |

## メニューバーが狭いとき

MacBook のノッチの右に項目が収まらないと、プラグインは項目を縮めて描き (縮小表示・最小表示)、できるだけ全部が出るようにします。

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/ja/menubar-density-dark.png">
    <img src="docs/images/ja/menubar-density-light.png" alt="通常表示・縮小表示・最小表示" width="598">
  </picture>
</p>

何を省くかと、縮める・戻すの決め方は「[メニューバーが狭いとき](docs/ja/menubar-density.md)」。

## 設定

設定は SwiftBar からプラグインに渡す環境変数で行います。SwiftBar には環境変数を決める画面が無いので、`~/.config/swiftbar-cards/env` に 1 行に 1 つ、`名前=値` の形で書きます (`#` で始まる行は読み飛ばします)。SwiftBar から環境変数で渡したときは、そちらを優先します。書き換えたあとは、SwiftBar のメニューの「Refresh All」などでプラグインを起動し直すと反映されます。

```ini
SWIFTBAR_CARDS_LIVE_ACTIVITY=app
```

| 名前 | 値 | 説明 |
|---|---|---|
| `SWIFTBAR_CARDS_LANG` | `ja` / `en` | 表示の言語。既定は macOS の優先する言語の先頭が日本語なら日本語、それ以外は英語 |
| `SWIFTBAR_CARDS_COMPACT` | `off` / `on` / `minimal` | 通常表示・縮小表示・最小表示に決め打ちする (「[メニューバーが狭いとき](docs/ja/menubar-density.md)」) |
| `SWIFTBAR_CARDS_LIVE_ACTIVITY` | `on` / `off` / `app` | `nowplaying` とライブアクティビティの分担 (「[nowplaying](docs/ja/nowplaying.md#ライブアクティビティ-macos-273-以降)」) |

ほかに次のファイルを読みます。

- `~/.config/swiftbar-cards/weather.conf`: `weather` で見る地点 (「[weather](docs/ja/weather.md#ほかの地点)」)
- `~/.config/swiftbar-cards/discogs.token`: `nowplaying` で Discogs を探すためのトークン (「[nowplaying](docs/ja/nowplaying.md#曲のページを開く)」)

## 開発

ビルド・試験・画像の描き直し・リリース・ログの見方は「[開発](docs/ja/development.md)」。

## 謝辞

`sysmon` は、[macmon](https://github.com/vladkens/macmon) (MIT License) と同じ方法で SMC から温度を読んでいます。

## ライセンス

[MIT](LICENSE)
