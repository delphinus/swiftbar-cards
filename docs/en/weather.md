# weather

[日本語](../ja/weather.md) | [Back to README](../../README.md)

A plugin that shows the weather from the Japan Meteorological Agency (JMA) in the menu bar and in a card.

## Your location

`weather` shows the weather at the AMeDAS station (one that observes temperature) nearest to your current location, found through macOS Location Services. SwiftBar itself cannot use Location Services, so the plugin builds a small app that only reads the location (`swiftbar-cards`, which appears neither in the Dock nor in the menu bar) under `~/Library/Caches/swiftbar-weather/`. The first time, macOS asks whether this app may use your location. The location is checked again every 10 minutes. When access is not allowed or the location is unavailable, the plugin shows Tokyo and says why in the menu.

The plugin finds the forecast area from the station: it uses the forecast area whose representative temperature point is nearest to the station, within the same region.

## Other locations

To add other locations, write names of AMeDAS stations (in Japanese, as listed on the [JMA AMeDAS page](https://www.jma.go.jp/bosai/amedas/)) to `~/.config/swiftbar-cards/weather.conf`:

```ini
place=東京
place=大阪
```

The menu lists **My Location (Fuchu)** first (with the station in use in parentheses), followed by the stations you wrote, and you can switch between them. Each item shows the weather icon, temperature, and chance of rain from the last time that location was updated, the same as in the menu bar. The icon of the one shown is filled, and the plugin remembers the one you chose. After editing the file, choose **Refresh Now** to apply it without waiting for the next update (every 10 minutes). The **Open Configuration File** item in the menu creates this file with comments if it does not exist.

To put your location somewhere other than first, write `place=here` (or `place=現在地`) in that position:

```ini
place=東京
place=here
```

When more than one station has the same name, the menu lists them with their station numbers. Write the number instead of the name:

```ini
place=44116
```

## Warnings and advisories

When weather warnings or advisories are in effect for the municipality of the station (for My Location, the municipality you are actually in), the menu lists them above the card, under a heading like **Warnings and Advisories for Chiyoda City**. Choosing one opens the JMA warnings page for that municipality. For warnings and higher (warning, urgent warning, and emergency warning), the menu bar also shows a mark in the JMA color for the level: red, purple, and black or white. Advisories, such as for thunderstorms or dry air, are common, so they appear only in the menu.

## Rain radar

Right below the card, **Rain Radar** sums up the rain around the location shown ("Raining, 1–5 mm/h", "Rain expected in 1 hour", "Rain nearby (up to 30–50 mm/h)", or "No rain nearby"). Hover over it to see the map of the JMA [rain radar](https://www.jma.go.jp/bosai/nowc/): the current rain in about 300 km around the location (high-resolution precipitation nowcasts), and the forecasts for 1 and 3 hours ahead (very-short-range precipitation forecasts, showing the amount over the previous hour). The rain is drawn over [GSI Tiles](https://maps.gsi.go.jp/development/ichiran.html) (the hillshade and blank maps) from the Geospatial Information Authority of Japan. Choose the item to open the JMA page at that location.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="../images/en/weather-radar-dark.png">
    <img src="../images/en/weather-radar-light.png" alt="Rain Radar" width="280">
  </picture>
</p>

The image shows a place where it was raining when it was drawn.

## Forecasts

The weekly forecast may give temperatures for only one point in the prefecture (only Shimonoseki in Yamaguchi). When that point is not the representative temperature point, the heading names it, as in "Weekly forecast (Shimonoseki)", and the days covered by the short-range forecast (today and tomorrow) show the short-range values for the representative point instead.

The weekdays of the forecast dates are blue for Saturdays and red for Sundays and national holidays. Holidays come from the CSV of the [Cabinet Office list of national holidays](https://www8.cao.go.jp/chosei/shukujitsu/gaiyou.html), fetched once a week (substitute holidays and citizens' holidays included).

In English, the plugin uses JMA's English names for stations and areas. JMA publishes the forecast text only in Japanese, so the card shows the English name of each day's weather code (such as "Partly cloudy") instead.

## When updating fails

When the plugin cannot update the data from JMA, it shows the data from before with a gray cloud mark in the menu bar, and says so above the card in the menu.
