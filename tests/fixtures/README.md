# tests/fixtures

`tests/smoke.sh` が `weather` の試験で使う、取りに行くデータの写しです。CI のマシンから気象庁への取得は遅いか途切れることがあり、試験が待ち時間を超えて失敗していたため、一度録ったものを使います。

- `http/<ホスト>/<パス>`: 録ったデータ。`SWIFTBAR_CARDS_HTTP_FIXTURES` を立てると、`weather` は通信せずにここから読みます (`Sources/weather/JMAClient.swift` の `HTTPFixtures`)。
- `now`: 録った時刻 (UNIX 時刻)。試験ではこれを「今」にします (`SWIFTBAR_CARDS_NOW`)。

録り直すには `tests/record-fixtures.sh` を流します。地点や試験を足して、録ったものに無いデータを取るようになったときに要ります。

## 出典

- `http/www.jma.go.jp/`: 出典: 気象庁ホームページ ([気象庁ホームページについて](https://www.jma.go.jp/jma/kishou/info/coment.html))
- `http/cyberjapandata.gsi.go.jp/`: 出典: 国土地理院 (地理院タイルの陰影起伏図・白地図。[地理院タイル利用規約](https://maps.gsi.go.jp/development/ichiran.html))
- `http/www8.cao.go.jp/`: 出典: 内閣府 (「国民の祝日」の一覧。[内閣府ホームページの利用規約](https://www.cao.go.jp/notice/rules.html))
