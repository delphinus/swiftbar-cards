# swiftbar-cards

[日本語](README.ja.md)

[SwiftBar](https://github.com/swiftbar/SwiftBar) plugins that render their dropdowns as image cards instead of rows of text.

| Plugin | Menu bar | Card |
|---|---|---|
| `nowplaying` | Artwork and title of the track playing in Music.app (on macOS 27.3 or later, BPM instead of the artwork) | Artwork, title, artist, album, playback position, and BPM (click to open the track's page), with play/pause and next-track items (before macOS 27.3) and a copy "Artist - Title" item |
| `sysmon` | CPU history, memory, the Mac's own battery with time remaining when on battery (on a MacBook), and temperature | CPU (usage, last 10 minutes, E/P cores, temperatures), memory, top processes by CPU and memory, and batteries: the Mac's own battery (on a MacBook, with charging status and time remaining or until full) and Bluetooth devices |
| `weather` | Today's weather icon, current temperature, chance of rain, and a warning mark | Current observations, a 24-hour temperature graph with weather, chance of rain, and wind, the regional forecast, and the weekly forecast with climate normals from the Japan Meteorological Agency (JMA) |

Each card is drawn by a small Swift program and passed to SwiftBar as an image, with separate colors for light and dark appearances. The plugins show English or Japanese text, following the language setting of macOS.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/en/nowplaying-dark.png">
    <img src="docs/images/en/nowplaying-light.png" alt="nowplaying" width="280">
  </picture>
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/en/sysmon-dark.png">
    <img src="docs/images/en/sysmon-light.png" alt="sysmon" width="280">
  </picture>
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/en/weather-dark.png">
    <img src="docs/images/en/weather-light.png" alt="weather" width="280">
  </picture>
</p>

The `nowplaying` and `sysmon` images use made-up values from `samples/`; the `weather` image shows a real forecast for Tokyo, with Osaka as a second location.

## Requirements

- macOS 15 or later on Apple Silicon (tested on an M1 Max with macOS 26)
- SwiftBar with support for streamable plugins
- Xcode Command Line Tools (`xcode-select --install`), for `swiftc`
- Location Services, for showing your location in `weather` (without them, it shows Tokyo)

## Installation

```sh
git clone https://github.com/delphinus/swiftbar-cards.git
```

In SwiftBar's settings, set the plugin folder to the `plugins` directory of the clone. The plugins build their Swift programs from the sibling `Sources` and `scripts` directories, so do not copy or link individual plugin files elsewhere.

Each plugin compiles its Swift program on first run and again whenever the source changes. The binaries are kept under `~/Library/Caches/`.

`nowplaying` asks Music.app for the current track through Apple Events (ScriptingBridge). The first time it runs, macOS asks whether SwiftBar may control Music. Music.app does not hand over the artwork of tracks played straight from the Apple Music catalog (not added to your library), so for those `nowplaying` looks it up with the iTunes Search API, sending the track name, artist and album to Apple.

Clicking the card in the menu opens the page of the current track. `nowplaying` searches Apple Music, Bandcamp, SoundCloud, Beatport, Discogs and YouTube in that order by title and artist, and opens the first match (hover over the card to see which one). Each time the track changes, it sends the track name, artist and album to these services. If nothing matches, the card is not clickable.

Below the playback position, the card shows the track's BPM. Many tracks have no BPM tag, so it is estimated from the audio. For tracks with a local file, `nowplaying` reads the file; for Apple Music and iCloud Music Library tracks, it captures Music.app's output with a Core Audio process tap (macOS 14.2 or later) while the track plays. It captures only Music.app, and only until the BPM settles (usually about 15 seconds); meanwhile the card shows "Measuring BPM…" in place of the BPM. SwiftBar cannot ask for the system audio recording permission (its Info.plist has no usage description), so `nowplaying` builds a small app that only captures the audio (`swiftbar-cards`; it appears in neither the Dock nor the menu bar) in `~/Library/Caches/swiftbar-nowplaying/`. The first time, macOS asks whether this app may record system audio (Privacy & Security → Screen & System Audio Recording). Without the permission, tracks with no local file show no BPM. The app is ad-hoc signed too, so it asks again when an update changes it. The audio is analyzed on the spot and never sent anywhere. Estimates are kept in `~/Library/Caches/swiftbar-nowplaying/tempo.json`, so a track is estimated only once. If a track cannot be estimated, the BPM field in Music.app is shown instead, if set. Double and half tempo are hard to tell apart, so for a track like 85/170 it shows whichever is closer to 130 within 60–200 BPM. `nowplaying.sh --bpm <audio file>` estimates the BPM of a file, for checking.

The Discogs API requires authentication for every request, so searching Discogs needs a personal access token. Create one with "Generate new token" in Discogs Settings → Developers and write only the token on a single line in `~/.config/swiftbar-cards/discogs.token` (`chmod 600` is recommended). Without the file, Discogs is skipped.

From macOS 27.3, the track playing in Music.app also appears in the menu bar as a Live Activity (the artwork when collapsed; the title, artist, playback position, and previous/pause/next buttons when expanded). To avoid showing the same things twice, `nowplaying` shows less on macOS 27.3 or later. In the menu bar, the BPM (a metronome symbol and the value, or "…" while measuring) takes the place of the artwork, to the left of the title. While paused, only the play icon is shown. The menu drops the play, pause, next-track, and previous-track items, and keeps the card, the copy "Artist - Title" item, and Open Music.

If you have turned off the Live Activity for Music in System Settings → Menu Bar, set `SWIFTBAR_CARDS_LIVE_ACTIVITY=off` for SwiftBar to get the layout used before macOS 27.3 (`on` uses the new layout even before 27.3). Whether the Live Activity is turned off cannot be read from outside, so `nowplaying` does not switch on its own.

The BPM cannot be added to Music's Live Activity, so `nowplaying` can show its own Live Activity instead. Set `SWIFTBAR_CARDS_LIVE_ACTIVITY=app` for SwiftBar, and `nowplaying` builds a small app (`swiftbar-cards Now Playing`; it appears in neither the Dock nor the menu bar) at `~/Applications/NowPlayingLive.app` and uses it. Collapsed, it shows the artwork and the BPM. Expanded, it is the same size as Music's and shows the artwork, title, artist, album, playback position, and previous/play-pause/next buttons, plus the BPM at the bottom left and a button that copies "Artist - Title" at the bottom right. Clicking around the title opens the track's page, like the card. To avoid two Live Activities for the same track, turn off Music in System Settings → Menu Bar → Live Activities. While there is a track, the `nowplaying` item in the menu bar shows only the title of the playing track, with no menu (clicking it opens Music): everything else, including the BPM, is in the Live Activity. While paused, or in the minimal layout, which has no room for the title, the item is not shown at all. When Music is not running or has no track, the item shows the play icon and its menu has Open Music, as with `on`.

Unlike Music's Live Activity, there is no waveform, and long titles do not scroll, because the contents of a Live Activity cannot be animated. Only about three digits fit in the collapsed Live Activity, so the title stays in the SwiftBar item.
- Building the app needs macOS 27.3 or later, Xcode itself (the Command Line Tools are not enough), and an Apple Development certificate. You can create the certificate by signing in with your Apple ID in Xcode's Accounts settings (a free account works; it is valid for a year). Without these, the app is not built and the layout stays the same as `on`. The reason is written to `~/Library/Caches/swiftbar-cards/live-build.log`.
- The build takes about a minute, so it runs in the background and the app is used once it is ready. It is rebuilt when an update changes its sources.
- The Live Activity starts when playback starts. macOS does not let an app that is not in the Dock start a Live Activity from the background, so only when starting one, the app shows an invisible window and comes to the front for a moment (about 0.3 seconds). Keystrokes during that moment may not reach the app you were using. The Live Activity stays through track changes and pauses, and goes away when playback stops or Music quits. When SwiftBar quits, the app removes it and quits too.
- The first time you press a button, macOS asks whether this app may control Music. The app is signed with Apple Development, so rebuilding it does not drop the permission.
- To remove a leftover Live Activity, run `open -n -g ~/Applications/NowPlayingLive.app --args --end`.

`weather` finds your location through Location Services. The first time, macOS asks whether an app named `swiftbar-cards` may use your location (see [Configuration](#configuration)).

## Language

The plugins use Japanese when the first preferred language in macOS is Japanese, and English otherwise. To choose one regardless of the setting, set `SWIFTBAR_CARDS_LANG` to `ja` or `en` for SwiftBar.

In English, `weather` uses JMA's English names for stations and areas. JMA publishes the forecast text only in Japanese, so the card shows the English name of each day's weather code (such as "Partly cloudy") instead.

## Narrow menu bars

On a MacBook, the menu bar has little room to the right of the notch, and macOS hides the items that do not fit. When that happens, the plugins draw shorter menu bar items (the compact layout), and even shorter ones (the minimal layout) if they still do not fit, so that as many of them as possible stay visible. The layouts differ as follows:

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/en/menubar-density-dark.png">
    <img src="docs/images/en/menubar-density-light.png" alt="Full, compact and minimal layouts" width="602">
  </picture>
</p>

| Plugin | Part | Full | Compact | Minimal |
|---|---|---|---|---|
| `sysmon` | CPU and memory heading icons | Shown | Shown | Hidden |
| | CPU graph | 40pt wide | 24pt wide | 16pt wide |
| | Memory bar | 26pt wide | 16pt wide | 12pt wide |
| | Temperature | Always shown | Shown only at 70°C or higher | Shown only at 85°C or higher |
| | Battery time | Shown when on battery | Shown only when on battery and below 20% | Same as compact |
| | Gaps between parts | 10pt | 6pt | 4pt |
| `weather` | Chance of rain | Always shown | Shown only at 30% or higher | Same as compact |
| | Gaps between parts | 7pt | 5pt | Same as compact |
| `nowplaying` | Title | Cut at 220pt | Cut at 100pt | Hidden (artwork only; BPM only on macOS 27.3 or later; the whole item is hidden with `SWIFTBAR_CARDS_LIVE_ACTIVITY=app` while there is a track) |
| | BPM (macOS 27.3 or later) | Shown when known | Hidden | Always shown (only the symbol when unknown) |

These stay the same in every layout:

- The battery shape in `sysmon`. Its fill and color show the charge (green at 40% or more, orange at 20% or more, red below 20%), with a bolt (charging) or a plug (not charging) on top when the Mac is on power.
- On power, `sysmon` does not show the time until full in the menu bar (the card still shows it). macOS shows 100% before the battery is actually full and then takes about 30 minutes to finish charging, so the time is of little use in the menu bar.
- The weather icon, temperature, and warning mark in `weather`.

In the compact and minimal layouts, the battery time takes about 30pt, and may make the items overflow even after they are shortened. It is shown anyway, because when the Mac is on battery and running low, it matters more than the other items.

To find out whether items are hidden, the plugins build a small app (`swiftbar-cards`, which appears neither in the Dock nor in the menu bar) under `~/Library/Caches/swiftbar-cards/` and keep it running. Every 2 seconds it checks, through the Accessibility API, whether macOS shows the button for hidden menu bar items, and where the items are. Each plugin is shortened or restored on its own, one step at a time. When items are hidden, all plugins are first switched to the compact layout, and then to the minimal layout if items are still hidden; in both steps the lowest-priority plugin goes first (`weather` has no minimal layout and stays compact). When the room left is enough to restore a shortened plugin by one step, plugins are restored in the reverse order, each after the room has been there for 6 seconds (and at least a minute after it was shortened). The order is `sysmon`, `weather`, then `nowplaying`. A plugin later in that order is restored when it fits even if an earlier one does not. But when shortening a later plugin would make room for an earlier one, the later one is shortened to hand its room over. For example, if `weather` is restored and there is not enough room for `sysmon`, `weather` is shortened so that `sysmon` can come back, but only when that frees enough room; otherwise `weather` stays as it is. The app only reads the position, size and identifier of menu bar items; it never clicks, types, or changes anything.

The first time, macOS asks whether `swiftbar-cards` may use Accessibility (listed under **Accessibility** in **Privacy & Security**; the name of the list differs on newer versions of macOS). The app is signed ad hoc, so macOS stops honoring the permission whenever an update changes the app. When the plugins rebuild the app, they remove its old entry from the list, and the app asks again; turn it on again.

Without the permission (or on a version of macOS without the button for hidden items), the plugins draw the shorter items when no external display is connected. SwiftBar shows the same image on the menu bar of every display, so they draw the full items whenever any external display is connected.

To choose one regardless of all this, set `SWIFTBAR_CARDS_COMPACT` for SwiftBar: `off` for the full layout, `on` for the compact layout, or `minimal` for the minimal layout.

## Configuration

The settings that this README describes as environment variables for SwiftBar (the ones starting with `SWIFTBAR_CARDS_`) can also be written in `~/.config/swiftbar-cards/env`, because SwiftBar has no screen for choosing the environment variables passed to a plugin. Write one `NAME=value` per line (lines starting with `#` are skipped). A variable passed in SwiftBar's environment takes precedence. After editing the file, restart the plugins (for example with Refresh All in SwiftBar's menu) to apply it.

```ini
SWIFTBAR_CARDS_LIVE_ACTIVITY=app
```

`weather` shows the weather at the AMeDAS station (one that observes temperature) nearest to your current location, found through macOS Location Services. SwiftBar itself cannot use Location Services, so the plugin builds a small app that only reads the location (`swiftbar-cards`, which appears neither in the Dock nor in the menu bar) under `~/Library/Caches/swiftbar-weather/`. The first time, macOS asks whether this app may use your location. The location is checked again every 10 minutes. When access is not allowed or the location is unavailable, the plugin shows Tokyo and says why in the menu.

To add other locations, write names of AMeDAS stations (in Japanese, as listed on the [JMA AMeDAS page](https://www.jma.go.jp/bosai/amedas/)) to `~/.config/swiftbar-cards/weather.conf`:

```ini
place=東京
place=大阪
```

The menu lists **My Location (Fuchu)** first (with the station in use in parentheses), followed by the stations you wrote, and you can switch between them. Each item shows the weather icon, temperature, and chance of rain from the last time that location was updated, the same as in the menu bar. The icon of the one shown is filled, and the plugin remembers the one you chose. After editing the file, choose **Refresh Now** to apply it without waiting for the next update (every 10 minutes). The **Open Configuration File** item in the menu creates this file with comments if it does not exist.

The plugin finds the forecast area from the station: it uses the forecast area whose representative temperature point is nearest to the station, within the same region.

When weather warnings or advisories are in effect for the municipality of the station (for My Location, the municipality you are actually in), the menu lists them above the card, under a heading like **Warnings and Advisories for Chiyoda City**. Choosing one opens the JMA warnings page for that municipality. For warnings and higher (warning, urgent warning, and emergency warning), the menu bar also shows a mark in the JMA color for the level: red, purple, and black or white. Advisories, such as for thunderstorms or dry air, are common, so they appear only in the menu.

Right below the card, **Rain Radar** sums up the rain around the location shown ("Raining, 1–5 mm/h", "Rain expected in 1 hour", "Rain nearby (up to 30–50 mm/h)", or "No rain nearby"). Hover over it to see the map of the JMA [rain radar](https://www.jma.go.jp/bosai/nowc/): the current rain in about 300 km around the location (high-resolution precipitation nowcasts), and the forecasts for 1 and 3 hours ahead (very-short-range precipitation forecasts, showing the amount over the previous hour). The rain is drawn over [GSI Tiles](https://maps.gsi.go.jp/development/ichiran.html) (the hillshade and blank maps) from the Geospatial Information Authority of Japan. Choose the item to open the JMA page at that location.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/en/weather-radar-dark.png">
    <img src="docs/images/en/weather-radar-light.png" alt="Rain Radar" width="280">
  </picture>
</p>

The image shows a place where it was raining when it was drawn.

When the plugin cannot update the data from JMA, it shows the data from before with a gray cloud mark in the menu bar, and says so above the card in the menu.

The weekly forecast may give temperatures for only one point in the prefecture (only Shimonoseki in Yamaguchi). When that point is not the representative temperature point, the heading names it, as in "Weekly forecast (Shimonoseki)", and the days covered by the short-range forecast (today and tomorrow) show the short-range values for the representative point instead.

The weekdays of the forecast dates are blue for Saturdays and red for Sundays and national holidays. Holidays come from the CSV of the [Cabinet Office list of national holidays](https://www8.cao.go.jp/chosei/shukujitsu/gaiyou.html), fetched once a week (substitute holidays and citizens' holidays included).

To put your location somewhere other than first, write `place=here` (or `place=現在地`) in that position:

```ini
place=東京
place=here
```

When more than one station has the same name, the menu lists them with their station numbers. Write the number instead of the name:

```ini
place=44116
```

## Development

- The Swift programs are laid out as a Swift package (`Package.swift`), so `swift build` and editors work as usual. The plugins themselves compile them with `swiftc` directly, without SwiftPM.
- Only the app for the own Live Activity (`Sources/live/`) is built from an Xcode project. The project is generated by [XcodeGen](https://github.com/yonaskolb/XcodeGen) from `Sources/live/project.yml`, and the generated `NowPlayingLive.xcodeproj` is committed too (so users do not need XcodeGen). After changing `project.yml`, run `xcodegen generate` and commit both. Its category in the unified log is `live`.
- `tests/smoke.sh` builds the Swift programs, runs each plugin, and checks that the menu bar line and the card image come out. CI runs it on every push.
- `samples/render.sh` redraws the images in `docs/images/en/` and `docs/images/ja/`. `nowplaying` and `sysmon` can draw a card once from given values with `--render <JSON> <output directory>`; the values are in `samples/`. `weather` prints its menu once and exits with `--once`, and draws only the menu bar item from given values with `--render-menubar <weather icon> <temperature> <chance of rain> <output directory>` (used for the image comparing the full, compact and minimal layouts). `SWIFTBAR_CARDS_COMPACT` chooses which layout to draw, and `SWIFTBAR_CARDS_LIVE_ACTIVITY` chooses whether `nowplaying` draws its menu bar item as it does next to a Live Activity (the README images use `off`).
- Releases follow [Semantic Versioning](https://semver.org/) and are tagged `vX.Y.Z`. All plugins share the version in their `<xbar.version>` header (shown in SwiftBar's plugin settings); `tests/smoke.sh` checks that they match.
- Releases are made by [release-please](https://github.com/googleapis/release-please). Commit messages follow [Conventional Commits](https://www.conventionalcommits.org/) (`feat(nowplaying): ...`, `fix(weather): ...`), and a release PR stays open with the next version, `CHANGELOG.md`, and the `<xbar.version>` headers updated. Merging it creates the tag and the GitHub release. Do not edit the version by hand.
- When fetching or reading something fails, the reason goes to the macOS unified log (SwiftBar does not show the standard error of streamable plugins). The subsystem is `dev.delphinus.swiftbar-cards` and the category is the plugin name (`weather`, `sysmon`, `nowplaying`, `locate`, `menubar`). View it with `/usr/bin/log show --last 1h --predicate 'subsystem == "dev.delphinus.swiftbar-cards"'` (use the full path in zsh, where `log` is a builtin).
- `scripts/update-telops.sh` regenerates `data/jma-telops.json`, the table of weather codes (English name, Japanese name, and representative weather), from the table embedded in the JMA forecast page. The weather icons follow the representative weather in this table (clear, cloudy, rain, or snow).

## Acknowledgements

`sysmon` reads temperatures from the SMC in the same way as [macmon](https://github.com/vladkens/macmon) (MIT License).

## License

[MIT](LICENSE)
