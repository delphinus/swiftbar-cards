# Narrow menu bars

[日本語](../ja/menubar-density.md) | [Back to README](../../README.md)

On a MacBook, the menu bar has little room to the right of the notch, and macOS hides the items that do not fit. When that happens, the plugins draw shorter menu bar items (the compact layout), and even shorter ones (the minimal layout) if they still do not fit, so that as many of them as possible stay visible.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="../images/en/menubar-density-dark.png">
    <img src="../images/en/menubar-density-light.png" alt="Full, compact and minimal layouts" width="602">
  </picture>
</p>

## What is left out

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
| `nowplaying` | Title | Cut at 220pt (400pt with an external display) | Cut at 100pt | Hidden (artwork only; BPM only on macOS 27.3 or later; cut at 60pt instead with `SWIFTBAR_CARDS_LIVE_ACTIVITY=app`) |
| | BPM (macOS 27.3 or later) | Shown when known | Hidden | Always shown (only the symbol when unknown) |

When the `nowplaying` title does not fit, the parts in brackets, such as "(… Remix)" and "[Mixed]", are dropped first, one at a time from the end until it fits. If it still does not fit, the end is cut with "…".

These stay the same in every layout:

- The battery shape in `sysmon` (see [sysmon](sysmon.md)).
- The weather icon, temperature, and warning mark in `weather`.

In the compact and minimal layouts, the battery time takes about 30pt, and may make the items overflow even after they are shortened. It is shown anyway, because when the Mac is on battery and running low, it matters more than the other items.

## How the layout is chosen

To find out whether items are hidden, the plugins build a small app (`swiftbar-cards`, which appears neither in the Dock nor in the menu bar) under `~/Library/Caches/swiftbar-cards/` and keep it running. Every 2 seconds it checks, through the Accessibility API, whether macOS shows the button for hidden menu bar items, and where the items are. The app only reads the position, size and identifier of menu bar items; it never clicks, types, or changes anything.

- Each plugin is shortened or restored on its own, one step at a time.
- When items are hidden, all plugins are first switched to the compact layout, and then to the minimal layout if items are still hidden; in both steps the lowest-priority plugin goes first (`weather` has no minimal layout and stays compact).
- When the room left is enough to restore a shortened plugin by one step, plugins are restored in the reverse order, each after the room has been there for 6 seconds (and at least a minute after it was shortened).
- The order is `sysmon`, `weather`, then `nowplaying`. A plugin later in that order is restored when it fits even if an earlier one does not.
- But when shortening a later plugin would make room for an earlier one, the later one is shortened to hand its room over. For example, if `weather` is restored and there is not enough room for `sysmon`, `weather` is shortened so that `sysmon` can come back, but only when that frees enough room; otherwise `weather` stays as it is.

The first time, macOS asks whether `swiftbar-cards` may use Accessibility (listed under **Accessibility** in **Privacy & Security**; the name of the list differs on newer versions of macOS). The app is signed ad hoc, so macOS stops honoring the permission whenever an update changes the app. When the plugins rebuild the app, they remove its old entry from the list, and the app asks again; turn it on again.

Without the permission (or on a version of macOS without the button for hidden items), the plugins draw the shorter items when no external display is connected. SwiftBar shows the same image on the menu bar of every display, so they draw the full items whenever any external display is connected.

To choose one regardless of all this, set `SWIFTBAR_CARDS_COMPACT` to `off` (full), `on` (compact), or `minimal` (minimal).
