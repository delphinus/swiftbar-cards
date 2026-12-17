# swiftbar-cards

[日本語](README.ja.md)

[SwiftBar](https://github.com/swiftbar/SwiftBar) plugins that render their dropdowns as image cards instead of rows of text. Each card is drawn by a small Swift program, with separate colors for light and dark appearances. The plugins show English or Japanese text, following the language setting of macOS.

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

## Plugins

### nowplaying

Shows the artwork (the BPM on macOS 27.3 or later) and title of the track playing in Music.app in the menu bar, and the album, playback position, and BPM in the card. Clicking the card opens the track's page found on Apple Music, Bandcamp, SoundCloud, and other services. When the track has no BPM tag, the BPM is estimated from the audio.

On macOS 27.3 or later, it can also show its own Live Activity with the BPM.

<p align="center">
  <img src="docs/images/en/liveactivity.png" alt="Its own Live Activity" width="309">
</p>

See [nowplaying](docs/en/nowplaying.md) for details.

### sysmon

Shows CPU history, memory, batteries, and temperature in the menu bar, and E/P core usage, the top processes by CPU and memory, Bluetooth device batteries, and more in the card. See [sysmon](docs/en/sysmon.md) for details.

### weather

Shows the weather for your location (through Location Services) or the locations you set in the menu bar, using data from the Japan Meteorological Agency (JMA), and a 24-hour temperature graph, the regional forecast, and the weekly forecast in the card. Warnings, advisories, and the rain radar are available too. See [weather](docs/en/weather.md) for details.

## Requirements

- macOS 15 or later on Apple Silicon (tested on an M1 Max with macOS 26)
- SwiftBar with support for streamable plugins
- Xcode Command Line Tools (`xcode-select --install`), for `swiftc`
- Location Services, for showing your location in `weather` (without them, it shows Tokyo)
- For the own Live Activity of `nowplaying`: macOS 27.3 or later, Xcode itself, and an Apple Development certificate (a free account works)

## Installation

```sh
git clone https://github.com/delphinus/swiftbar-cards.git
```

In SwiftBar's settings, set the plugin folder to the `plugins` directory of the clone. The plugins build their Swift programs from the sibling `Sources` and `scripts` directories, so do not copy or link individual plugin files elsewhere.

Each plugin compiles its Swift program on first run and again whenever the source changes. The binaries are kept under `~/Library/Caches/`.

The first time, macOS asks for these permissions:

| Plugin | Permission | Used for |
|---|---|---|
| `nowplaying` | SwiftBar controlling Music | Asking for the current track |
| `nowplaying` | System audio recording by `swiftbar-cards` | Estimating the BPM of tracks with no local file |
| `weather` | Location by `swiftbar-cards` | Showing the weather for your location |
| All | Accessibility by `swiftbar-cards` | Finding out whether the menu bar is too narrow |

## Narrow menu bars

When the items do not fit to the right of the notch on a MacBook, the plugins draw shorter items (the compact and minimal layouts) so that as many of them as possible stay visible.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/en/menubar-density-dark.png">
    <img src="docs/images/en/menubar-density-light.png" alt="Full, compact and minimal layouts" width="602">
  </picture>
</p>

See [Narrow menu bars](docs/en/menubar-density.md) for what is left out and how the layout is chosen.

## Configuration

The plugins are configured with environment variables passed from SwiftBar. SwiftBar has no screen for choosing them, so write them in `~/.config/swiftbar-cards/env`, one `NAME=value` per line (lines starting with `#` are skipped). A variable passed in SwiftBar's environment takes precedence. After editing the file, restart the plugins (for example with Refresh All in SwiftBar's menu) to apply it.

```ini
SWIFTBAR_CARDS_LIVE_ACTIVITY=app
```

| Name | Values | Description |
|---|---|---|
| `SWIFTBAR_CARDS_LANG` | `ja` / `en` | The language. By default, Japanese when the first preferred language in macOS is Japanese, and English otherwise |
| `SWIFTBAR_CARDS_COMPACT` | `off` / `on` / `minimal` | Always use the full, compact, or minimal layout (see [Narrow menu bars](docs/en/menubar-density.md)) |
| `SWIFTBAR_CARDS_LIVE_ACTIVITY` | `on` / `off` / `app` | How `nowplaying` shares the work with Live Activities (see [nowplaying](docs/en/nowplaying.md#live-activities-macos-273-or-later)) |

The plugins also read these files:

- `~/.config/swiftbar-cards/weather.conf`: the locations for `weather` (see [weather](docs/en/weather.md#other-locations))
- `~/.config/swiftbar-cards/discogs.token`: the token for searching Discogs in `nowplaying` (see [nowplaying](docs/en/nowplaying.md#opening-the-tracks-page))

## Development

See [Development](docs/en/development.md) for building, tests, redrawing the images, releases, and logs.

## Acknowledgements

`sysmon` reads temperatures from the SMC in the same way as [macmon](https://github.com/vladkens/macmon) (MIT License).

## License

[MIT](LICENSE)
