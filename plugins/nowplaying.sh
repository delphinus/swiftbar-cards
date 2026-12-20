#!/bin/bash
# <xbar.title>Now Playing (Music.app)</xbar.title>
# <xbar.desc>Music.app で再生中の曲をメニューバーに出す</xbar.desc>
# x-release-please-start-version
# <xbar.version>v1.13.5</xbar.version>
# x-release-please-end
# <xbar.author>delphinus</xbar.author>
# <xbar.author.github>delphinus</xbar.author.github>
# <xbar.abouturl>https://github.com/delphinus/swiftbar-cards</xbar.abouturl>
# <swiftbar.type>streamable</swiftbar.type>
# <swiftbar.useTrailingStreamSeparator>true</swiftbar.useTrailingStreamSeparator>
# <swiftbar.hideAbout>true</swiftbar.hideAbout>
# <swiftbar.hideRunInTerminal>true</swiftbar.hideRunInTerminal>
# <swiftbar.hideDisablePlugin>true</swiftbar.hideDisablePlugin>
# <swiftbar.hideSwiftBar>true</swiftbar.hideSwiftBar>
#
# 常駐型 (streamable) のプラグイン。中身は ../Sources/nowplaying/ の Swift のプログラムで、ここでは
# それをコンパイルして起動するだけ。Music.app の通知で更新し、再生中だけ 5 秒ごとに
# 再生位置を問い合わせる。一時停止中・停止中は何もしない。
#
# Music.app に Apple Events (ScriptingBridge) で問い合わせるだけなので、macOS 15.4 で
# 塞がれた MediaRemote には頼らない。初回は SwiftBar から Music を操作する許可を
# 求められる。メニューの操作の項目は、このスクリプトを `control <操作>` の引数で
# 起動する (引数はそのままプログラムに渡す)。
#
# ファイルを持たない曲 (Apple Music など) の BPM は、Music.app の音を拾って推定する。
# 音を拾うにはシステムオーディオ録音の許可が要り、SwiftBar から起動したプログラムには
# それを持たせられないので、音を拾う小さな .app (../Sources/listen/) をここでビルドする。
# アドホック署名なので、ビルドし直すと前に与えた許可が通らなくなる。そこでビルドし
# 直したら許可の項目を消し、.app が次に音を拾うときに許可を求め直させる
# (scripts/lib.sh の build_menubar_app と同じ)。
#
# 中身の区切りの「~~~」は、中身の後ろに出す (useTrailingStreamSeparator)。既定の
# 「前に出す」方式では、SwiftBar はパイプから届いたかたまりごとに中身を書き足して
# メニューを作り直す。カードの画像は Base64 で 200 KB ほどあり、1 回の更新が
# 複数のかたまりで届くので、SwiftBar 本体が 1 コアの 5% ほどを使っていた。
# 後ろに出す方式なら、「~~~」が届いたときに 1 回だけ差し替える。

export PATH=/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin

cache=~/Library/Caches/swiftbar-nowplaying
mkdir -p "$cache"
# shellcheck source=SCRIPTDIR/../scripts/lib.sh
. "$(dirname "$0")/../scripts/lib.sh"
bin=$cache/nowplaying
build_helper nowplaying "$bin"
build_menubar_app
listen=$cache/Listen.app/Contents/MacOS/listen
before=$(stat -f %m "$listen" 2>/dev/null)
build_app listen "$cache/Listen.app"
after=$(stat -f %m "$listen" 2>/dev/null)
# 初めてビルドしたときも消す (試しにビルドした .app などの項目が残っていると、許可を
# 求め直されない)
if [[ -n $after && $before != "$after" ]]; then
	tccutil reset AudioCapture dev.delphinus.swiftbar-cards.listen >/dev/null 2>&1
fi
# SWIFTBAR_CARDS_LIVE_ACTIVITY=app のときだけ、自前のライブアクティビティの .app を裏で
# ビルドする (scripts/lib.sh の build_live_app)
build_live_app
if [[ ! -x $bin ]]; then
	echo " | sfimage=play.circle"
	echo "---"
	echo "nowplaying: コンパイルできない"
	exit 0
fi
# 以前の形 (nowplaying.5s.sh) で使っていたファイルを消す
rm -f "$cache/nowplaying-card" "$cache/out.txt" "$cache"/*.jpg "$cache"/*.small "$cache"/*.large
exec "$bin" "$@"
