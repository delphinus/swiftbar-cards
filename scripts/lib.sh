# プラグインが読み込む共通の関数。SwiftBar はプラグインのフォルダにある実行できる
# ファイルをプラグインとして扱うので、ここ (plugins の外) に置く。
# shellcheck shell=bash

cards_root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)

# Swift のプログラムをビルドする。Sources/Shared と Sources/<名前> の *.swift を
# まとめて swiftc に渡す (SwiftPM を通さないので、初回も数秒で済む)。ソースの
# どれかがバイナリより新しいときだけビルドし直す。
#   build_helper <名前> <バイナリのパス>
build_helper() {
	local name=$1 bin=$2 src newer=
	local sources=("$cards_root"/Sources/Shared/*.swift "$cards_root/Sources/$name"/*.swift)
	if [[ -x $bin ]]; then
		for src in "${sources[@]}"; do [[ $src -nt $bin ]] && newer=1; done
	else
		newer=1
	fi
	[[ -n $newer ]] || return 0
	swiftc -O -suppress-warnings -o "$bin.tmp" "${sources[@]}" 2>/dev/null && mv "$bin.tmp" "$bin"
}

# Swift のプログラムを .app の形にビルドする。Sources/<名前> の *.swift だけを
# コンパイルし (Sources/Shared は使わない)、同じフォルダの Info.plist と *.lproj を
# 入れて、アドホック署名する。ソースのどれかが .app より新しいときだけビルドし直す。
# 位置情報のように、macOS の許可をプログラム自身が持つ必要があるときに使う。
#   build_app <名前> <.app のパス>
build_app() {
	local name=$1 app=$2 src tmp newer=
	local dir=$cards_root/Sources/$name
	if [[ -x $app/Contents/MacOS/$name ]]; then
		while IFS= read -r src; do [[ $src -nt $app/Contents/MacOS/$name ]] && newer=1; done < <(find "$dir" -type f)
	else
		newer=1
	fi
	[[ -n $newer ]] || return 0
	tmp=$app.tmp.$$
	rm -rf "$tmp"
	mkdir -p "$tmp/Contents/MacOS" "$tmp/Contents/Resources"
	cp "$dir/Info.plist" "$tmp/Contents/"
	cp -R "$dir"/*.lproj "$tmp/Contents/Resources/" 2>/dev/null
	cp "$dir"/*.icns "$tmp/Contents/Resources/" 2>/dev/null
	if swiftc -O -suppress-warnings -o "$tmp/Contents/MacOS/$name" "$dir"/*.swift 2>/dev/null &&
		codesign --force --sign - "$tmp" 2>/dev/null; then
		rm -rf "$app"
		mv "$tmp" "$app"
	else
		rm -rf "$tmp"
		return 1
	fi
}

# メニューバーの項目を縮めるかを決める .app (Sources/menubar/) をビルドする。3 つの
# プラグインが同時に起動しても 1 つだけがビルドするよう、ディレクトリを作れたもの
# だけが進む。起動はプラグインの Swift のプログラムが行う (Shared の MenuBarDensity)。
# SWIFTBAR_CARDS_COMPACT で決め打ちしているときは使わないので、ビルドしない。
#
# .app のファイル名は、システム設定の許可の一覧にそのまま出るので swiftbar-cards.app
# にする。アドホック署名なので、ビルドし直すと前に与えた許可が通らなくなり、しかも
# 一覧の項目を OFF → ON しても直らない (項目が前の署名のまま残る)。そこでビルドし
# 直したら、この .app の許可の項目を消す。.app は次に起動したときに許可を求め直す。
#   build_menubar_app
build_menubar_app() {
	[[ -z ${SWIFTBAR_CARDS_COMPACT:-} ]] || return 0
	local dir=$HOME/Library/Caches/swiftbar-cards lock app before after
	lock=$dir/build.lock
	app=$dir/swiftbar-cards.app
	mkdir -p "$dir"
	# 前のビルドが途中で落ちて残ったロックは、10 分経ったら捨てる
	find "$lock" -maxdepth 0 -mmin +10 -exec rmdir {} \; 2>/dev/null
	mkdir "$lock" 2>/dev/null || return 0
	before=$(stat -f %m "$app/Contents/MacOS/menubar" 2>/dev/null)
	build_app menubar "$app"
	after=$(stat -f %m "$app/Contents/MacOS/menubar" 2>/dev/null)
	if [[ -n $before && -n $after && $before != "$after" ]]; then
		tccutil reset Accessibility dev.delphinus.swiftbar-cards.menubar >/dev/null 2>&1
	fi
	rmdir "$lock"
}

# 自前のライブアクティビティを出す .app (Sources/live/) をビルドし、
# ~/Applications/NowPlayingLive.app に置く。SWIFTBAR_CARDS_LIVE_ACTIVITY=app のときだけ使う。
#
# App Intents (ライブアクティビティのボタン) を使うので、ほかの .app と違って swiftc と
# アドホック署名では組めない。Xcode 本体 (Command Line Tools には App Intents の
# メタデータを作るツールが無い) と、Apple Development の証明書 (Team ID の付いた署名が
# 要る。無料の Apple ID の Personal Team でよい) が要る。揃っていなければビルドせず、
# 理由をログに書く。ライブアクティビティは macOS 27.3 から。
#
# xcodebuild は 1 分ほどかかるので裏で動かし、プラグインの起動を待たせない。nowplaying は
# .app ができてから使い始める。ソースのどれかが .app より新しいときだけビルドし直す。
# .app を ~/Applications に置くのは、それ以外の場所にあると macOS が Widget Extension を
# 読み込まないため。ビルドしたフォルダの .app は登録を外して消す (同じバンドル ID の
# .app が複数登録されていると、macOS が古いほうの App Intents を使う)。
#   build_live_app
build_live_app() {
	[[ ${SWIFTBAR_CARDS_LIVE_ACTIVITY:-} == app ]] || return 0
	local dir=$cards_root/Sources/live cache=$HOME/Library/Caches/swiftbar-cards
	local app=$HOME/Applications/NowPlayingLive.app lock log src newer=
	lock=$cache/live-build.lock
	log=$cache/live-build.log
	mkdir -p "$cache"
	if [[ -x $app/Contents/MacOS/NowPlayingLive ]]; then
		while IFS= read -r src; do [[ $src -nt $app/Contents/MacOS/NowPlayingLive ]] && newer=1; done < <(find "$dir" -type f -not -path "*/xcuserdata/*")
	else
		newer=1
	fi
	[[ -n $newer ]] || return 0
	# 前のビルドが途中で落ちて残ったロックは、30 分経ったら捨てる
	find "$lock" -maxdepth 0 -mmin +30 -exec rmdir {} \; 2>/dev/null
	mkdir "$lock" 2>/dev/null || return 0
	(
		_build_live_app "$dir" "$app" "$cache/live-build"
		rmdir "$lock"
	) >"$log" 2>&1 </dev/null &
}

# build_live_app が裏で動かす本体。
#   _build_live_app <Sources/live> <置き場所の .app> <ビルドに使うフォルダ>
_build_live_app() {
	local dir=$1 app=$2 derived=$3 version team hash built
	local lsregister=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
	version=$(sw_vers -productVersion)
	if [[ $(printf '%s\n' 27.3 "$version" | sort -V | head -1) != 27.3 ]]; then
		echo "ライブアクティビティは macOS 27.3 から (この Mac は $version)"
		return 1
	fi
	if ! xcrun --find appintentsmetadataprocessor >/dev/null 2>&1; then
		echo "Xcode 本体が要る (xcode-select -p: $(xcode-select -p))"
		return 1
	fi
	# 有効な Apple Development の証明書の SHA-1 を引き、その証明書の OU (Team ID) を読む
	hash=$(security find-identity -v -p codesigning | awk '/"Apple Development: / { print $2; exit }')
	if [[ -z $hash ]]; then
		echo "Apple Development の証明書が無い (Xcode の設定の Accounts で Apple ID にサインインすると作れる)"
		return 1
	fi
	team=$(security find-certificate -a -Z -p -c "Apple Development" |
		awk -v hash="$hash" '/^SHA-1 hash:/ { take = ($3 == hash); next } take' |
		openssl x509 -noout -subject -nameopt multiline 2>/dev/null |
		awk -F' = ' '/organizationalUnitName/ { print $2; exit }')
	if [[ -z $team ]]; then
		echo "証明書から Team ID を読めない ($hash)"
		return 1
	fi
	echo "Team ID: $team"
	xcodebuild -project "$dir/NowPlayingLive.xcodeproj" -scheme NowPlayingLive -configuration Release \
		-derivedDataPath "$derived" -allowProvisioningUpdates DEVELOPMENT_TEAM="$team" build || return 1
	built=$derived/Build/Products/Release/NowPlayingLive.app
	"$lsregister" -u "$built"
	# 動いている .app と Widget Extension を止める (止めないと古いものが動き続ける)。
	# ライブアクティビティは macOS の側に残り、nowplaying が起動し直した .app が引き継ぐ
	pkill -x NowPlayingLive
	pkill -x NowPlayingLiveWidget
	mkdir -p "$(dirname "$app")"
	rm -rf "$app"
	ditto "$built" "$app" && rm -rf "$built"
	"$lsregister" -f "$app"
	echo "ビルドした: $app"
}
