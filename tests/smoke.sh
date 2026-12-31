#!/bin/bash
# プラグインを実際に起動して、メニューの行とカードの画像が出るかを確かめる。
# CI (.github/workflows/ci.yml) と手元の両方で使う。
#
#   tests/smoke.sh [出力先]
#
# 描いた画像は出力先 (既定は ./smoke-out) に PNG で置く。HOME を一時ディレクトリに
# するので、手元のキャッシュや設定ファイルには触らない。weather が取りに行く気象庁・
# 国土地理院・内閣府のデータは、tests/fixtures/http に録ったものを使う
# (tests/record-fixtures.sh で録り直す)。SWIFTBAR_CARDS_LIVE_HTTP=1 なら実際に取りに行く。

set -euo pipefail

repo=$(cd "$(dirname "$0")/.." && pwd)
out=$(mkdir -p "${1:-smoke-out}" && cd "${1:-smoke-out}" && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export HOME=$work/home XDG_CONFIG_HOME=$work/home/.config
# SwiftBar と同じく、プラグインは shebang の /bin/bash (macOS 標準の 3.2) で、
# UTF-8 のロケールで動かす。bash 3.2 は UTF-8 のロケールで "$var」" の 」 まで
# 変数名として読むなど、新しい bash と振る舞いが違う。
export LANG=en_US.UTF-8
unset LC_ALL
# 表示の言語は OS の設定に従うので、確かめる文言に合わせて日本語に決め打ちする
# (CI の仮想マシンは英語)。英語の確認だけ SWIFTBAR_CARDS_LANG=en にする。
export SWIFTBAR_CARDS_LANG=ja
# weather の現在地は、位置情報を読む .app を起動せず、東京駅の座標を使う
# (CI では位置情報を読めず、手元では許可のダイアログが出てしまう)
export SWIFTBAR_CARDS_LOCATION="35.6812 139.7671"
# メニューバーは縮めずに描く (手元の MacBook で外部のディスプレイが無いと、何もしないと縮める)。
# 縮めた形は「メニューバーを縮める」で決め打ちして確かめる
export SWIFTBAR_CARDS_COMPACT=off
# nowplaying はアートワーク付きの形で描く (何もしないと macOS 27.3 以降はライブアクティビティと
# 分担する形になる)。分担する形は「ライブアクティビティと分担する」で決め打ちして確かめる
export SWIFTBAR_CARDS_LIVE_ACTIVITY=off
mkdir -p "$HOME"
# 取りに行くデータは録ったものにし、「今」も録った時刻にする (Sources/weather/JMAClient.swift の
# HTTPFixtures)。CI のマシンから気象庁への取得は遅いか途切れることがあり、常駐の試験が
# 待ち時間を超えて失敗していた
if [[ -z ${SWIFTBAR_CARDS_HTTP_RECORD:-} && -z ${SWIFTBAR_CARDS_LIVE_HTTP:-} ]]; then
	export SWIFTBAR_CARDS_HTTP_FIXTURES=$repo/tests/fixtures/http
	SWIFTBAR_CARDS_NOW=$(cat "$repo/tests/fixtures/now")
	export SWIFTBAR_CARDS_NOW
fi

failures=0
ok() { echo "ok - $*"; }
ng() {
	echo "not ok - $*"
	failures=$((failures + 1))
}

# 出力の中の image=<Base64> を PNG にして置く。1 つめの画像だけを取る
# (メニューバーの image= は「明るい用,暗い用」の 2 枚を , で並べている)。
save_image() { # <出力のファイル> <行番号> <名前>
	local b64
	[[ -n $2 ]] || return 1
	b64=$(sed -n "$2p" "$1" | sed -nE 's/.*image=([^ ,]+).*/\1/p')
	[[ -n $b64 ]] && base64 -d <<<"$b64" >"$out/$3.png" 2>/dev/null && grep -q '^PNG image' <<<"$(file -b "$out/$3.png")"
}
# weather のカードの行番号。カードはメニューバーの次の画像だけの行 ("<幅の無い文字> | image=...")。
# 警報・注意報が出ているとその上に行が入るので、行番号は決め打ちしない
card_line() { # <出力のファイル>
	awk 'NR > 1 && /^[^|]* \| image=/ { print NR; exit }' "$1"
}

echo "# shellcheck"
if command -v shellcheck >/dev/null; then
	if shellcheck -x "$repo"/plugins/*.sh "$repo"/tests/*.sh "$repo"/samples/*.sh "$repo"/scripts/*.sh; then ok shellcheck; else ng shellcheck; fi
else
	echo "skip - shellcheck が無い"
fi

echo "# プラグインの版"
# 版はリポジトリで 1 つ。どのプラグインも同じ <xbar.version> を持つ
versions=$(sed -nE 's#^\# <xbar\.version>(.*)</xbar\.version>#\1#p' "$repo"/plugins/*.sh | sort -u)
count=$(grep -c . <<<"$versions" || true)
if [[ $count == 1 && $versions =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]]; then ok "version $versions"; else ng "プラグインの版がそろっていない: $(tr "\n" " " <<<"$versions")"; fi

echo "# ビルド"
# 互いに独立しているので並列にビルドし、結果は名前の順に出す (CI の時間の半分近くを
# 占めていた)
build_names=() build_pids=()
for main in "$repo"/Sources/*/main.swift; do
	dir=$(dirname "$main")
	name=$(basename "$dir")
	swiftc -O -o "$work/$name" "$repo"/Sources/Shared/*.swift "$dir"/*.swift 2>"$work/$name.log" &
	build_names+=("$name") build_pids+=($!)
done
for i in "${!build_names[@]}"; do
	name=${build_names[$i]}
	if wait "${build_pids[$i]}"; then ok "build $name"; else
		cat "$work/$name.log"
		ng "build $name"
	fi
done

echo "# サンプルの値で描く (--render)"
# nowplaying は曲の入ったカードを、CI でも描けるのはこの方法だけ (再生中の曲が無い)
swift "$repo/samples/artwork.swift" "$work/artwork.png"
sed "s#\"artwork.png\"#\"$work/artwork.png\"#" "$repo/samples/nowplaying.json" >"$work/nowplaying.json"
for h in nowplaying sysmon; do
	json=$repo/samples/$h.json
	[[ $h == nowplaying ]] && json=$work/nowplaying.json
	for l in ja en; do
		ok_all=1
		if SWIFTBAR_CARDS_LANG=$l "$work/$h" --render "$json" "$work/render-$h-$l"; then
			for f in menubar-light menubar-dark card-light card-dark; do
				if grep -q '^PNG image' <<<"$(file -b "$work/render-$h-$l/$f.png")"; then
					cp "$work/render-$h-$l/$f.png" "$out/render-$h-$l-$f.png"
				else ok_all=; fi
			done
		else ok_all=; fi
		if [[ -n $ok_all ]]; then ok "render $h ($l)"; else ng "render $h ($l)"; fi
	done
done

echo "# nowplaying の BPM の推定 (--bpm)"
# 指定した速さで作ったドラムの音で確かめる。±1 BPM に入れば合格
for b in 128 140 174; do
	swift "$repo/samples/beat.swift" "$b" "$work/beat-$b.wav"
	got=$("$work/nowplaying" --bpm "$work/beat-$b.wav" | cut -f1)
	if awk -v g="$got" -v b="$b" 'BEGIN { exit !(g != "" && g - b <= 1 && b - g <= 1) }'; then
		ok "BPM $b ($got)"
	else
		ng "BPM $b の推定が $got"
	fi
done
# この音の 180 は半分の 90 と推定される (samples/beat.swift)。ジャンルが Hardcore なら 180 と出る。
# Hardcore でも 128・140 は倍にならない
for case in "180 90" "180 180 Hardcore" "174 174 Hardcore" "140 140 Hardcore" "128 128 Hardcore"; do
	read -r b want genre <<<"$case"
	[[ -f $work/beat-$b.wav ]] || swift "$repo/samples/beat.swift" "$b" "$work/beat-$b.wav"
	got=$("$work/nowplaying" --bpm ${genre:+--genre "$genre"} "$work/beat-$b.wav" | cut -f1)
	if awk -v g="$got" -v b="$want" 'BEGIN { exit !(g != "" && g - b <= 1 && b - g <= 1) }'; then
		ok "BPM $b (${genre:-ジャンル無し}) → $got"
	else
		ng "BPM $b (${genre:-ジャンル無し}) の推定が $got ($want を期待)"
	fi
done

echo "# メニューバーを縮める (SWIFTBAR_CARDS_COMPACT)"
# 外部のディスプレイが無いときに縮めた形は、縮めない形より幅が狭い。CI の仮想マシンには
# 内蔵のディスプレイが無いので、決め打ちで両方を描いて比べる
png_width() { sips -g pixelWidth "$1" | awk '/pixelWidth/ { print $2 }'; }
for c in on off minimal; do
	SWIFTBAR_CARDS_COMPACT=$c "$work/sysmon" --render "$repo/samples/sysmon.json" "$work/compact-$c"
done
on_width=$(png_width "$work/compact-on/menubar-light.png")
off_width=$(png_width "$work/compact-off/menubar-light.png")
minimal_width=$(png_width "$work/compact-minimal/menubar-light.png")
if ((on_width < off_width)); then ok "sysmon 縮めた形 ($on_width < $off_width)"; else ng "sysmon 縮めた形の幅が狭くない ($on_width, $off_width)"; fi
if ((minimal_width < on_width)); then ok "sysmon 最小の形 ($minimal_width < $on_width)"; else ng "sysmon 最小の形の幅が縮めた形より狭くない ($minimal_width, $on_width)"; fi
# nowplaying の最小の形は、曲名を出さずアートワークだけ (18pt = 36px)
SWIFTBAR_CARDS_COMPACT=minimal "$work/nowplaying" --render "$work/nowplaying.json" "$work/compact-nowplaying-minimal"
np_width=$(png_width "$work/compact-nowplaying-minimal/menubar-light.png")
if ((np_width == 36)); then ok "nowplaying 最小の形はアートワークだけ"; else ng "nowplaying 最小の形の幅が 36px でない ($np_width)"; fi

echo "# nowplaying: ライブアクティビティと分担する (SWIFTBAR_CARDS_LIVE_ACTIVITY)"
# アートワークの代わりに BPM を置く。通常表示は BPM と曲名、縮小表示は曲名だけ、最小表示は BPM だけ。
# 一時停止中は再生のアイコンだけ
for c in off on minimal; do
	SWIFTBAR_CARDS_LIVE_ACTIVITY=on SWIFTBAR_CARDS_COMPACT=$c "$work/nowplaying" --render "$work/nowplaying.json" "$work/la-$c"
done
sed 's/"state": "playing"/"state": "paused"/' "$work/nowplaying.json" >"$work/nowplaying-paused.json"
SWIFTBAR_CARDS_LIVE_ACTIVITY=on "$work/nowplaying" --render "$work/nowplaying-paused.json" "$work/la-paused"
la_full=$(png_width "$work/la-off/menubar-light.png")
la_compact=$(png_width "$work/la-on/menubar-light.png")
la_minimal=$(png_width "$work/la-minimal/menubar-light.png")
la_paused=$(png_width "$work/la-paused/menubar-light.png")
classic_full=$(png_width "$work/render-nowplaying-ja/menubar-light.png")
# 通常表示は、アートワーク (18pt と余白 3pt と間 3pt) を BPM (記号と値) に替えたぶん広い
if ((la_full > classic_full)); then ok "分担する通常の形は BPM と曲名 ($la_full > $classic_full)"; else ng "分担する通常の形が広くない ($la_full, $classic_full)"; fi
if ((la_compact < la_full)); then ok "分担する縮めた形 ($la_compact < $la_full)"; else ng "分担する縮めた形が狭くない ($la_compact, $la_full)"; fi
if ((la_minimal < la_compact && la_minimal != 36)); then ok "分担する最小の形は BPM だけ ($la_minimal)"; else ng "分担する最小の形の幅 ($la_minimal)"; fi
if ((la_paused < la_minimal)); then ok "分担する一時停止中は再生のアイコンだけ ($la_paused)"; else ng "分担する一時停止中の幅 ($la_paused)"; fi
# 自前のライブアクティビティを出すとき (app) は、BPM はライブアクティビティに出すので、通常表示は曲名だけ
SWIFTBAR_CARDS_LIVE_ACTIVITY=app SWIFTBAR_CARDS_COMPACT=off "$work/nowplaying" --render "$work/nowplaying.json" "$work/la-app"
la_app=$(png_width "$work/la-app/menubar-light.png")
if ((la_app < la_full)); then ok "自前のライブアクティビティのときは曲名だけ ($la_app < $la_full)"; else ng "自前のライブアクティビティのときの幅 ($la_app, $la_full)"; fi

echo "# 曲名の縮め方と、幅の報告 (tests/unit)"
# nowplaying の main.swift の代わりに tests/unit/main.swift を入れてビルドする
unit_sources=("$repo"/Sources/Shared/*.swift "$repo/tests/unit/main.swift")
for src in "$repo"/Sources/nowplaying/*.swift; do
	[[ $src == */main.swift ]] || unit_sources+=("$src")
done
if swiftc -suppress-warnings -o "$work/unit" "${unit_sources[@]}" 2>"$work/unit.log"; then
	# 幅の報告は、SWIFTBAR_CARDS_COMPACT で決め打ちしていると書かれないので外す
	if env -u SWIFTBAR_CARDS_COMPACT SWIFTBAR_CARDS_LIVE_ACTIVITY=app "$work/unit"; then ok "unit"; else ng "unit"; fi
else
	cat "$work/unit.log"
	ng "build unit"
fi

echo "# 設定ファイルの環境変数 (~/.config/swiftbar-cards/env)"
# SWIFTBAR_CARDS_ で始まる名前だけを読み、環境で渡されている変数は書き換えない
mkdir -p "$XDG_CONFIG_HOME/swiftbar-cards"
printf '%s\n' '# comment' 'SWIFTBAR_CARDS_TEST_A = "from file"' 'SWIFTBAR_CARDS_TEST_B=from file' 'OTHER_TEST=x' >"$XDG_CONFIG_HOME/swiftbar-cards/env"
env_out=$(SWIFTBAR_CARDS_TEST_B=from-env /bin/bash -c '. "$1/scripts/lib.sh"; echo "${SWIFTBAR_CARDS_TEST_A}|${SWIFTBAR_CARDS_TEST_B}|${OTHER_TEST:-unset}"' _ "$repo")
rm -f "$XDG_CONFIG_HOME/swiftbar-cards/env"
if [[ $env_out == "from file|from-env|unset" ]]; then ok "設定ファイルの環境変数"; else ng "設定ファイルの環境変数 ($env_out)"; fi

echo "# weather"
conf=$XDG_CONFIG_HOME/swiftbar-cards/weather.conf
mkdir -p "$(dirname "$conf")"
# 1 回だけメニューを出して終わる (--once)。選んでいない地点のカードも描いてから終わる
run_weather() { # <名前> <外観 (light / dark)> [設定ファイルの中身]
	if [[ -n ${3:-} ]]; then printf '%s\n' "$3" >"$conf"; else rm -f "$conf"; fi
	SWIFTBAR_CARDS_APPEARANCE=$2 "$repo/plugins/weather.sh" --once >"$work/weather-$1.txt"
}
for appearance in light dark; do
	name=default-$appearance
	run_weather "$name" "$appearance"
	if save_image "$work/weather-$name.txt" 1 "weather-$name-menubar" && save_image "$work/weather-$name.txt" "$(card_line "$work/weather-$name.txt")" "weather-$name"; then
		ok "weather $name"
	else
		cut -c1-200 "$work/weather-$name.txt"
		ng "weather $name"
	fi
done
# 雨雲の動き: カードの下のサブメニューの親の項目と、その中の地図のカード。
# 雨が降っているかは日によるので、項目と画像が出ているかだけを確かめる
for appearance in light dark; do
	name=default-$appearance
	if grep -qE '^雨雲の動き   .* \| sfimage=[a-z.]+ href=https://www\.jma\.go\.jp/bosai/nowc/' "$work/weather-$name.txt" &&
		save_image "$work/weather-$name.txt" "$(grep -n -m1 '^--[^|]* | image=' "$work/weather-$name.txt" | cut -d: -f1)" "weather-radar-$appearance"; then
		ok "weather 雨雲の動き $appearance"
	else
		grep -v ' image=' "$work/weather-$name.txt"
		ng "weather 雨雲の動き $appearance"
	fi
done
# 祝日の一覧 (内閣府、Shift_JIS) を取ってキャッシュに置く。取れていなければ、
# 内閣府のサイトにこの環境から届くかを curl で確かめ、届かなければ飛ばす
# (届かないときは、プラグインは曜日だけで色を決める)。
# 中身はパイプで grep -q に渡さず、変数に読んでから調べる (grep -q が先に終わると、
# 書き込み中の iconv が SIGPIPE で失敗し、pipefail で全体が失敗になる)
holidays=$HOME/Library/Caches/swiftbar-weather/const/syukujitsu.csv
holiday_text=$(iconv -f SHIFT_JIS -t UTF-8 "$holidays" 2>/dev/null || true)
if [[ $holiday_text == *',元日'* ]]; then
	ok "weather 祝日の一覧"
elif status=$(curl -sS -o /dev/null -w '%{http_code}' --max-time 20 https://www8.cao.go.jp/chosei/shukujitsu/syukujitsu.csv 2>&1) &&
	[[ $status == 200 ]]; then
	ng "weather 祝日の一覧"
else
	echo "skip - 内閣府のサイトに届かない: $status"
fi
# 設定ファイルが無ければ現在地だけ (切り替えの項目は出ない)。東京駅にいちばん
# 近い気温の観測点は東京
if grep -q 'area_code=130000' "$work/weather-default-light.txt" && ! grep -q 'param1=select' "$work/weather-default-light.txt"; then
	ok "weather 既定は現在地"
else ng "weather 既定は現在地"; fi
# 警報・注意報は、現在地 (東京駅) の市町村を境界のデータで決め、その府県予報区の
# ファイルを取る。出ているかどうかは日によるので、取れたかだけを確かめる
weather_cache=$HOME/Library/Caches/swiftbar-weather
if [[ -s $weather_cache/warning-130000.json ]] && compgen -G "$weather_cache/const/class20s/13*.json" >/dev/null; then
	ok "weather 警報・注意報を取る"
else
	ls "$weather_cache" "$weather_cache/const"
	ng "weather 警報・注意報を取る"
fi
SWIFTBAR_CARDS_LOCATION="43.0618 141.3545" run_weather here-sapporo light "place=東京"
if grep -q 'area_code=016000' "$work/weather-here-sapporo.txt" && grep -q '^現在地（札幌） .*sfimage=location.circle.fill ' "$work/weather-here-sapporo.txt"; then
	ok "weather 現在地（札幌）"
else
	grep -v ' image=' "$work/weather-here-sapporo.txt"
	ng "weather 現在地（札幌）"
fi
SWIFTBAR_CARDS_LOCATION=none run_weather here-none light
if grep -q 'area_code=130000' "$work/weather-here-none.txt" && grep -q '^現在地を取得できないので、東京を表示中' "$work/weather-here-none.txt"; then
	ok "weather 現在地が分からなければ東京"
else
	grep -v ' image=' "$work/weather-here-none.txt"
	ng "weather 現在地が分からなければ東京"
fi
run_weather yokohama light "place=横浜"
if grep -q 'image=' "$work/weather-yokohama.txt" && save_image "$work/weather-yokohama.txt" "$(card_line "$work/weather-yokohama.txt")" weather-yokohama; then
	ok "weather place=横浜"
else ng "weather place=横浜"; fi
# 何も選んでいなければ現在地を出すので、設定の不備はその地点を選んでから確かめる
"$repo/plugins/weather.sh" select 府中
run_weather fuchu light "place=府中"
if grep -q 'place=44116' "$work/weather-fuchu.txt" && grep -q 'place=67326' "$work/weather-fuchu.txt"; then
	ok "weather place=府中 は候補を出す"
else
	cat "$work/weather-fuchu.txt"
	ng "weather place=府中 は候補を出す"
fi
# 切り替えのメニューの地点名を、カンマでつないで出す。地点名の後ろの天気
# (空白 3 つの後ろ) と、| から後ろは除く。
place_labels() { grep 'param1=select' "$1" | sed 's/ |.*//; s/   .*//' | tr '\n' ,; }
# 現在地は書かなくても先頭に出る。書いてあればその位置に出る
run_weather multi light "$(printf 'place=東京\nplace=横浜')"
if [[ $(grep -c 'param1=select' "$work/weather-multi.txt") == 3 ]] && grep -q '^現在地（東京） .*sfimage=location.circle.fill ' "$work/weather-multi.txt" &&
	[[ $(place_labels "$work/weather-multi.txt") == '現在地（東京）,東京,横浜,' ]]; then
	ok "weather 現在地と設定した地点を切り替えのメニューに出す"
else
	grep -v image= "$work/weather-multi.txt"
	ng "weather 現在地と設定した地点を切り替えのメニューに出す"
fi
# 地点の項目には、キャッシュにあるその地点の天気 (気温と色の指定) を添える。
# メニューバーの行は明るい用と暗い用の 2 枚の画像で、項目は文中のアイコンで書く。
if grep -qE '^ \| image=[^ ,]+,[^ ,]+ ' <<<"$(head -1 "$work/weather-multi.txt")" &&
	grep -q '^現在地（東京）   :[a-z.]*: [0-9-]*°.* | sfimage=location.circle.fill sfcolor=' "$work/weather-multi.txt"; then
	ok "weather 地点の項目に天気を添える"
else
	grep -v ' image=' "$work/weather-multi.txt"
	ng "weather 地点の項目に天気を添える"
fi
run_weather here-last light "$(printf 'place=東京\nplace=現在地')"
if [[ $(place_labels "$work/weather-here-last.txt") == '東京,現在地（東京）,' ]]; then
	ok "weather 現在地を書いた位置に出す"
else
	grep -v ' image=' "$work/weather-here-last.txt"
	ng "weather 現在地を書いた位置に出す"
fi
# 東京にいるとき (現在地の観測点も東京) に東京を選んでも、現在地を選んだことにならない
"$repo/plugins/weather.sh" select 東京
run_weather here-same light "$(printf 'place=東京\nplace=横浜')"
if grep -q '^東京 .*sfimage=mappin.circle.fill ' "$work/weather-here-same.txt" && grep -q '^現在地（東京） .*sfimage=location.circle ' "$work/weather-here-same.txt"; then
	ok "weather 現在地と同じ観測点を選んでも区別する"
else
	grep 'param1=select' "$work/weather-here-same.txt" | sed 's/ bash=.*//'
	ng "weather 現在地と同じ観測点を選んでも区別する"
fi
# 選んでいない地点 (横浜) のカードも描いてキャッシュに置く
if compgen -G "$HOME/Library/Caches/swiftbar-weather/body-46106-*" >/dev/null; then
	ok "weather 選んでいない地点のカードを裏で描く"
else ng "weather 選んでいない地点のカードを裏で描く"; fi
"$repo/plugins/weather.sh" select 横浜
run_weather multi-selected light "$(printf 'place=東京\nplace=横浜')"
if grep -q '^横浜 .*sfimage=mappin.circle.fill ' "$work/weather-multi-selected.txt"; then ok "weather 選んだ地点を覚える"; else ng "weather 選んだ地点を覚える"; fi
# 同名の観測点がある地点を選んだあと、番号に書き換えても選んだままになる
"$repo/plugins/weather.sh" select 府中
run_weather renumbered light "$(printf 'place=東京\nplace=44116 # 府中')"
if grep -q '^府中 .*sfimage=mappin.circle.fill ' "$work/weather-renumbered.txt" && grep -q ' | image=' <<<"$(head -1 "$work/weather-renumbered.txt")"; then
	ok "weather 番号に書き換えても選んだ地点のまま"
else ng "weather 番号に書き換えても選んだ地点のまま"; fi
"$repo/plugins/weather.sh" select 東京
SWIFTBAR_CARDS_LANG=en run_weather english light "place=横浜"
if grep -q 'Open JMA Forecast' "$work/weather-english.txt" && save_image "$work/weather-english.txt" "$(card_line "$work/weather-english.txt")" weather-english; then
	ok "weather 英語"
else ng "weather 英語"; fi
# 何も選んでいなければ現在地を出すので、設定の不備はその地点を選んでから確かめる
"$repo/plugins/weather.sh" select 存在しない地点
run_weather missing light "place=存在しない地点"
if grep -q '見つからない' "$work/weather-missing.txt"; then ok "weather 見つからない地点"; else
	cat "$work/weather-missing.txt"
	ng "weather 見つからない地点"
fi

# 常駐型のプラグインは、最初の区切り (~~~) が届いたら止める
run_stream() { # <プラグイン> <出力のファイル>
	"$repo/plugins/$1" >"$2" 2>/dev/null &
	local pid=$! i
	for ((i = 0; i < 120; i++)); do
		grep -qx '~~~' "$2" 2>/dev/null && break
		sleep 0.5
	done
	pkill -P "$pid" 2>/dev/null || true
	kill "$pid" 2>/dev/null || true
	wait "$pid" 2>/dev/null || true
	grep -qx '~~~' "$2"
}

echo "# weather (常駐)"
# 常駐させて、メニューの項目の動作 (select・refresh-now) でメニューが差し替わるかを
# 確かめる。出力のメニューを「~~~」で区切った番号を付けて読む。
stream=$work/weather-stream.txt
blocks() { awk '/^~~~$/ { n++; next } { print n + 0 "\t" $0 }' "$stream"; }
# 条件のコマンドが成り立つまで、最長 60 秒待つ
wait_until() {
	local i
	for ((i = 0; i < 120; i++)); do
		"$@" && return 0
		sleep 0.5
	done
	return 1
}
# <番号> より後に、<地点> を選んでいて「更新中…」の無いメニューがあるか
fresh_after() { # <番号> <地点>
	local b
	for b in $(blocks | awk -F'\t' -v u="$1" -v p="$2" '$1 > u && index($2, p " ") == 1 && $2 ~ /sfimage=mappin.circle.fill / { print $1 }'); do
		grep -q $'\t更新中…' <<<"$(blocks | awk -F'\t' -v b="$b" '$1 == b')" || return 0
	done
	return 1
}
# 最後の「更新中…」のメニューの番号 (無ければ空)
updating_block() { blocks | awk -F'\t' 'index($2, "更新中…") == 1 { n = $1 } END { print n }'; }
# wait_until に渡す条件は関数にする。`wait_until test -n "$(updating_block)"` と書くと、
# $(…) は呼ぶ前に 1 回だけ展開され、待っているあいだに値が変わっても気付かない
# <番号> と違う「更新中…」のメニューがあり、<地点> を選んだカードが出ているか
updating_since() { # <番号> <地点>
	local u
	u=$(updating_block)
	[[ -n $u && $u != "$1" ]] && grep -q 'mappin.circle.fill' <<<"$(blocks | grep $'\t'"$2"' ')"
}
printf 'place=東京\nplace=横浜\n' >"$conf"
"$repo/plugins/weather.sh" select 東京
SWIFTBAR_CARDS_APPEARANCE=light "$repo/plugins/weather.sh" >"$stream" 2>/dev/null &
weather_pid=$!
if wait_until grep -qx '~~~' "$stream" && wait_until fresh_after -1 東京; then
	ok "weather 常駐してメニューを出す"
else ng "weather 常駐してメニューを出す"; fi
# 選んだ直後はキャッシュのカードと「更新中…」を出し、取り直したら差し替える
before=$(updating_block)
"$repo/plugins/weather.sh" select 横浜
if wait_until updating_since "$before" 横浜; then
	ok "weather 選んだ直後は更新中と出す"
else ng "weather 選んだ直後は更新中と出す"; fi
if wait_until fresh_after "$(updating_block)" 横浜; then ok "weather 取り直し終わったら更新中を消す"; else
	blocks | grep -v image= | tail -20
	ng "weather 取り直し終わったら更新中を消す"
fi
before=$(updating_block)
"$repo/plugins/weather.sh" refresh-now
if wait_until updating_since "$before" 横浜 && wait_until fresh_after "$(updating_block)" 横浜; then
	ok "weather 今すぐ更新"
else ng "weather 今すぐ更新"; fi
kill "$weather_pid" 2>/dev/null || true
wait "$weather_pid" 2>/dev/null || true
"$repo/plugins/weather.sh" select 東京

echo "# sysmon"
if run_stream sysmon.sh "$work/sysmon.txt" && save_image "$work/sysmon.txt" 1 sysmon-menubar && save_image "$work/sysmon.txt" 3 sysmon-card; then
	ok sysmon
else
	cut -c1-200 "$work/sysmon.txt"
	ng sysmon
fi

echo "# nowplaying"
if run_stream nowplaying.sh "$work/nowplaying.txt" && [[ -n $(head -1 "$work/nowplaying.txt") ]]; then
	ok nowplaying
else
	cut -c1-200 "$work/nowplaying.txt"
	ng nowplaying
fi

echo "# 画像: $out"
ls "$out"
if ((failures > 0)); then
	echo "失敗 $failures 件"
	exit 1
fi
