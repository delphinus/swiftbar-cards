# sysmon

[日本語](../ja/sysmon.md) | [Back to README](../../README.md)

A plugin that shows the CPU, memory, batteries, and temperature in the menu bar and in a card.

## Menu bar

- A graph of recent CPU usage and a bar for memory usage.
- On a MacBook, the Mac's own battery as a battery shape. Its fill and color show the charge (green at 40% or more, orange at 20% or more, red below 20%), with a bolt (charging) or a plug (not charging) on top when the Mac is on power.
- The time remaining when on battery. On power, the time until full is not shown in the menu bar (the card still shows it). macOS shows 100% before the battery is actually full and then takes about 30 minutes to finish charging, so the time is of little use in the menu bar.
- The temperature.

What is left out when the menu bar is narrow is described in [Narrow menu bars](menubar-density.md).

## Card

- CPU: usage, the last 10 minutes, E and P cores, and temperatures
- Memory
- Top processes by CPU and memory
- Batteries: on a MacBook, the Mac's own battery with charging status, time remaining, and time until full; also Bluetooth devices.

Temperatures are read from the SMC in the same way as [macmon](https://github.com/vladkens/macmon) (MIT License).
