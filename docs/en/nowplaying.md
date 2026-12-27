# nowplaying

[日本語](../ja/nowplaying.md) | [Back to README](../../README.md)

A plugin that shows the track playing in Music.app in the menu bar and in a card.

## Track information and artwork

`nowplaying` asks Music.app for the current track through Apple Events (ScriptingBridge). The first time it runs, macOS asks whether SwiftBar may control Music.

Music.app does not hand over the artwork of tracks played straight from the Apple Music catalog (not added to your library), so for those `nowplaying` looks it up with the iTunes Search API, sending the track name, artist and album to Apple.

## Opening the track's page

Clicking the card in the menu opens the page of the current track. `nowplaying` searches Apple Music, Bandcamp, SoundCloud, Beatport, Discogs and YouTube in that order by title and artist, and opens the first match (hover over the card to see which one). Each time the track changes, it sends the track name, artist and album to these services. If nothing matches, the card is not clickable.

The Discogs API requires authentication for every request, so searching Discogs needs a personal access token. Create one with "Generate new token" in Discogs Settings → Developers and write only the token on a single line in `~/.config/swiftbar-cards/discogs.token` (`chmod 600` is recommended). Without the file, Discogs is skipped.

## BPM

Below the playback position, the card shows the track's BPM. Many tracks have no BPM tag, so it is estimated from the audio.

- For tracks with a local file, `nowplaying` reads the file.
- For Apple Music and iCloud Music Library tracks, it captures Music.app's output with a Core Audio process tap (macOS 14.2 or later) while the track plays. It captures only Music.app, and only for the first 90 seconds of playback. After 10 seconds, it estimates every 5 seconds and shows the majority of the estimates so far ("Measuring BPM…" for the first 10 seconds). At 90 seconds, the majority becomes the BPM. Intros and breakdowns often sound like half the tempo, so the BPM is not settled right away.
- Estimates are kept in `~/Library/Caches/swiftbar-nowplaying/tempo-v3.json`, so a track is estimated only once.
- If a track cannot be estimated, the BPM field in Music.app is shown instead, if set.
- Double and half tempo are hard to tell apart, so for a track like 85/170 it shows whichever is closer to 130 within 60–200 BPM. For tracks whose genre in Music.app is Hardcore, Drum & Bass, Jungle and the like, it shows whichever is closer to 175 instead (their two-beat pattern makes half the tempo stand out).
- `nowplaying.sh --bpm [--genre <genre>] <audio file>` estimates the BPM of a file, for checking.

SwiftBar cannot ask for the system audio recording permission (its Info.plist has no usage description), so `nowplaying` builds a small app that only captures the audio (`swiftbar-cards`; it appears in neither the Dock nor the menu bar) in `~/Library/Caches/swiftbar-nowplaying/`. The first time, macOS asks whether this app may record system audio (Privacy & Security → Screen & System Audio Recording). Without the permission, tracks with no local file show no BPM. The app is ad-hoc signed, so it asks again when an update changes it. The audio is analyzed on the spot and never sent anywhere.

## Live Activities (macOS 27.3 or later)

From macOS 27.3, the track playing in Music.app also appears in the menu bar as a Live Activity (the artwork when collapsed; the title, artist, playback position, and previous/pause/next buttons when expanded). Set `SWIFTBAR_CARDS_LIVE_ACTIVITY` for SwiftBar to choose how `nowplaying` shares the work with it:

| Value | Live Activity | `nowplaying` in the menu bar | Menu |
|---|---|---|---|
| `on` (default on macOS 27.3 or later) | Music's | BPM and title | Card, copy, Open Music |
| `off` (default before 27.3) | None (when Music's is turned off) | Artwork and title | Card, playback controls, copy, Open Music |
| `app` | Its own, with the BPM | Title only | None (clicking opens Music) |

Whether Music's Live Activity is turned off cannot be read from outside, so `nowplaying` does not switch on its own.

### Sharing with Music's Live Activity (`on`)

In the menu bar, the BPM (a metronome symbol and the value, or "…" while measuring) takes the place of the artwork, to the left of the title. While paused, only the play icon is shown. The menu drops the play, pause, next-track, and previous-track items, and keeps the card, the copy "Artist - Title" item, and Open Music.

If you have turned off the Live Activity for Music in System Settings → Menu Bar, use `off` to get the layout used before macOS 27.3.

### Showing its own Live Activity (`app`)

The BPM cannot be added to Music's Live Activity, so `nowplaying` can show its own Live Activity instead.

<p align="center">
  <img src="../images/en/liveactivity.png" alt="Its own Live Activity" width="309">
</p>

The image uses a made-up track from `samples/`: collapsed at the top, expanded at the bottom.

- Collapsed, it shows the artwork and the BPM.
- Expanded, it is the same size as Music's and shows the artwork, title, artist, album, playback position, and previous/play-pause/next buttons, plus the BPM at the bottom left and a button that copies "Artist - Title" at the bottom right. Clicking around the title opens the track's page, like the card.
- Unlike Music's, there is no waveform, and long titles do not scroll, because the contents of a Live Activity cannot be animated.
- While there is a track, the `nowplaying` item in the menu bar shows only the title of the playing track, with no menu (clicking it opens Music). Only about three digits fit in the collapsed Live Activity, so the title stays in the SwiftBar item. The title gets shorter when the menu bar is narrow, but stays visible even in the minimal layout while playing. While paused, the item is not shown at all. When Music is not running or has no track, the item shows the play icon and its menu has Open Music, as with `on`.

To start using it:

1. Write `SWIFTBAR_CARDS_LIVE_ACTIVITY=app` in `~/.config/swiftbar-cards/env` and restart the plugins (see [Configuration](../../README.md#configuration) in the README).
2. To avoid two Live Activities for the same track, turn off Music in System Settings → Menu Bar → Live Activities.
3. The first time you press a button, macOS asks whether this app may control Music.

#### Requirements and building

- `nowplaying` builds a small app (`swiftbar-cards Now Playing`; it appears in neither the Dock nor the menu bar) at `~/Applications/NowPlayingLive.app` and uses it.
- Building the app needs macOS 27.3 or later, Xcode itself (the Command Line Tools are not enough), and an Apple Development certificate. You can create the certificate by signing in with your Apple ID in Xcode's Accounts settings (a free account works; it is valid for a year). Without these, the app is not built and the layout stays the same as `on`. The reason is written to `~/Library/Caches/swiftbar-cards/live-build.log`.
- The build takes about a minute, so it runs in the background and the app is used once it is ready. It is rebuilt when an update changes its sources.
- The app is signed with Apple Development, so rebuilding it does not drop the permission to control Music.

#### When it appears and goes away

- It starts when playback starts. macOS does not let an app that is not in the Dock start a Live Activity from the background, so only when starting one, the app shows an invisible window and comes to the front for a moment (about 0.3 seconds). Keystrokes during that moment may not reach the app you were using.
- It stays through track changes and pauses, and goes away when playback stops or Music quits. When SwiftBar quits, the app removes it and quits too.
- When you close it, or when macOS ends it (after at most 8 hours), it comes back when the track changes.
- When the menu bar is full, macOS hides lower-priority Live Activities first.
- To remove a leftover Live Activity, run `open -n -g ~/Applications/NowPlayingLive.app --args --end`.
