# Changelog

## [1.13.9](https://github.com/delphinus/swiftbar-cards/compare/v1.13.8...v1.13.9) (2026-12-31)


### Bug Fixes

* カードの左右の空白を 7pt ずつ狭める ([#93](https://github.com/delphinus/swiftbar-cards/issues/93)) ([68611f4](https://github.com/delphinus/swiftbar-cards/commit/68611f4e9cb5217f82a94cff52ac23976390ba28))

## [1.13.8](https://github.com/delphinus/swiftbar-cards/compare/v1.13.7...v1.13.8) (2026-12-28)


### Bug Fixes

* **nowplaying:** 空きがあるときは長い曲名を括弧ごと出す ([#91](https://github.com/delphinus/swiftbar-cards/issues/91)) ([b6d98c0](https://github.com/delphinus/swiftbar-cards/commit/b6d98c0e8030ed0a707968abe1e6d4bc09fd6f09))

## [1.13.7](https://github.com/delphinus/swiftbar-cards/compare/v1.13.6...v1.13.7) (2026-12-28)


### Bug Fixes

* **nowplaying:** Music.app を終了すると起動し直すのを直す ([#88](https://github.com/delphinus/swiftbar-cards/issues/88)) ([7049632](https://github.com/delphinus/swiftbar-cards/commit/70496329f288d23e069e332bd329a6241c308805))

## [1.13.6](https://github.com/delphinus/swiftbar-cards/compare/v1.13.5...v1.13.6) (2026-12-27)


### Bug Fixes

* **nowplaying:** 狭いメニューバーでも再生中の曲名を残し、縮めるときは括弧の中から省く ([#86](https://github.com/delphinus/swiftbar-cards/issues/86)) ([19a0acd](https://github.com/delphinus/swiftbar-cards/commit/19a0acd6d31304d03654a7bd0fcd389b2c96e9e6))

## [1.13.5](https://github.com/delphinus/swiftbar-cards/compare/v1.13.4...v1.13.5) (2026-12-20)


### Bug Fixes

* **nowplaying:** 曲が変わったときのライブアクティビティの更新をまとめ、表示の切り替わりを速くする ([#84](https://github.com/delphinus/swiftbar-cards/issues/84)) ([1e4e91d](https://github.com/delphinus/swiftbar-cards/commit/1e4e91dc7ce7a512010023a0c83a809d10c2ac95))

## [1.13.4](https://github.com/delphinus/swiftbar-cards/compare/v1.13.3...v1.13.4) (2026-12-20)


### Bug Fixes

* **weather:** 古い観測値を今の位置に置かず、取り直しに失敗したら早めにやり直す ([#82](https://github.com/delphinus/swiftbar-cards/issues/82)) ([9ade62a](https://github.com/delphinus/swiftbar-cards/commit/9ade62a13b201592162f2070e8c8f7194183e62d))

## [1.13.3](https://github.com/delphinus/swiftbar-cards/compare/v1.13.2...v1.13.3) (2026-12-19)


### Bug Fixes

* **nowplaying:** ハードコアや DnB の BPM が半分の速さに出ないよう、ジャンルで倍と半分の選び方を変える ([#80](https://github.com/delphinus/swiftbar-cards/issues/80)) ([3b89a50](https://github.com/delphinus/swiftbar-cards/commit/3b89a50ee48c84c1c019ecdb8457d3b010d1b4c1))

## [1.13.2](https://github.com/delphinus/swiftbar-cards/compare/v1.13.1...v1.13.2) (2026-12-19)


### Bug Fixes

* 1 段縮めても幅が変わらない段を越えて縮められるようにする ([#78](https://github.com/delphinus/swiftbar-cards/issues/78)) ([80c4b42](https://github.com/delphinus/swiftbar-cards/commit/80c4b4221b546b94514c089b1f5692ac7c7e26f3))

## [1.13.1](https://github.com/delphinus/swiftbar-cards/compare/v1.13.0...v1.13.1) (2026-12-17)


### Bug Fixes

* **nowplaying:** 再生中の音から推定する BPM を 90 秒の多数決で決める ([#74](https://github.com/delphinus/swiftbar-cards/issues/74)) ([5b7f1cb](https://github.com/delphinus/swiftbar-cards/commit/5b7f1cbf445b59d52c2cf3882322bea3113323ff))

## [1.13.0](https://github.com/delphinus/swiftbar-cards/compare/v1.12.1...v1.13.0) (2026-12-17)


### Features

* 自前のライブアクティビティを出しているとき nowplaying は曲名だけにする ([#70](https://github.com/delphinus/swiftbar-cards/issues/70)) ([098f84a](https://github.com/delphinus/swiftbar-cards/commit/098f84ab6d4350e01500ec4c24d2b1bd0c17ab70))

## [1.12.1](https://github.com/delphinus/swiftbar-cards/compare/v1.12.0...v1.12.1) (2026-12-17)


### Bug Fixes

* ライブアクティビティのアートワークを鮮明にする ([#68](https://github.com/delphinus/swiftbar-cards/issues/68)) ([c771cbb](https://github.com/delphinus/swiftbar-cards/commit/c771cbbbd3c5b1e869da9aecea175464df7c0fbc))

## [1.12.0](https://github.com/delphinus/swiftbar-cards/compare/v1.11.0...v1.12.0) (2026-12-17)


### Features

* 環境変数を設定ファイル (~/.config/swiftbar-cards/env) に書けるようにする ([#66](https://github.com/delphinus/swiftbar-cards/issues/66)) ([eddb442](https://github.com/delphinus/swiftbar-cards/commit/eddb442390c990aacd8953e4843064b907c60a1c))

## [1.11.0](https://github.com/delphinus/swiftbar-cards/compare/v1.10.0...v1.11.0) (2026-12-16)


### Features

* **nowplaying:** 自前のライブアクティビティを出せるようにする (SWIFTBAR_CARDS_LIVE_ACTIVITY=app) ([#64](https://github.com/delphinus/swiftbar-cards/issues/64)) ([2f66945](https://github.com/delphinus/swiftbar-cards/commit/2f6694554c758a17b498c4a29d5dabd497887b20))

## [1.10.0](https://github.com/delphinus/swiftbar-cards/compare/v1.9.0...v1.10.0) (2026-12-16)


### Features

* **nowplaying:** macOS 27.3 のライブアクティビティと重なる表示を外す ([#62](https://github.com/delphinus/swiftbar-cards/issues/62)) ([abc941e](https://github.com/delphinus/swiftbar-cards/commit/abc941ebe85817ee480318e6a25f745fb9384de3))

## [1.9.0](https://github.com/delphinus/swiftbar-cards/compare/v1.8.1...v1.9.0) (2026-12-16)


### Features

* **nowplaying:** 再生中の音から BPM を推定しているあいだは「BPM 計測中…」と出す ([#60](https://github.com/delphinus/swiftbar-cards/issues/60)) ([2f0aa4f](https://github.com/delphinus/swiftbar-cards/commit/2f0aa4f50ce0c772382699594a6b333676826cfc))

## [1.8.1](https://github.com/delphinus/swiftbar-cards/compare/v1.8.0...v1.8.1) (2026-12-15)


### Bug Fixes

* **nowplaying:** Music.app の音は小さな .app に拾わせ、録音の許可を求められるようにする ([#58](https://github.com/delphinus/swiftbar-cards/issues/58)) ([b7d4957](https://github.com/delphinus/swiftbar-cards/commit/b7d4957649e27af2dd871a89f6986b29aacb893f))

## [1.8.0](https://github.com/delphinus/swiftbar-cards/compare/v1.7.0...v1.8.0) (2026-12-15)


### Features

* **nowplaying:** 再生中の曲の BPM を推定してカードに出す ([#56](https://github.com/delphinus/swiftbar-cards/issues/56)) ([8085afd](https://github.com/delphinus/swiftbar-cards/commit/8085afdcefefee999035f61415ad56ca86566014))

## [1.7.0](https://github.com/delphinus/swiftbar-cards/compare/v1.6.0...v1.7.0) (2026-12-15)


### Features

* 一時停止中のメニューバーをアートワークだけにし、音符のアイコンをやめる ([#54](https://github.com/delphinus/swiftbar-cards/issues/54)) ([d46b808](https://github.com/delphinus/swiftbar-cards/commit/d46b808d7998d8cd4543c6232df714d8467b67ac))

## [1.6.0](https://github.com/delphinus/swiftbar-cards/compare/v1.5.2...v1.6.0) (2026-12-15)


### Features

* メニューバーが縮小表示でも収まらないときの最小表示を足す ([#52](https://github.com/delphinus/swiftbar-cards/issues/52)) ([017b867](https://github.com/delphinus/swiftbar-cards/commit/017b8673ffabe3b2f7c65829be9c7d1d09863dd6))

## [1.5.2](https://github.com/delphinus/swiftbar-cards/compare/v1.5.1...v1.5.2) (2026-12-09)


### Bug Fixes

* **weather:** 雨雲のサブメニューがあるときもカードをメニューの中央に置く ([#50](https://github.com/delphinus/swiftbar-cards/issues/50)) ([91952bf](https://github.com/delphinus/swiftbar-cards/commit/91952bf8659e5e7c48509bcf892facbf7c32c7b3))
