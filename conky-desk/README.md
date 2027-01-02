# Conky Desk

A family of five desktop widgets for Noctalia. Branching lines, monospaced labels, and Noctalia's palette and glyphs give them a Conky-style layout.

![Conky Desk with demo telemetry, forecast, album art, lyrics, and calendar](docs/screenshot.png)

## Add it to your desktop

Enable the plugins you want from your Noctalia plugin source, then add them by name in **Settings → Desktop → Toggle Editor**. Turn off their backgrounds for the transparent look. **Bar connector length** extends the tree toward its bar in logical pixels; zero leaves it detached. The widgets can be paired with Noctalia's separate audio visualizer. Wallpaper depth effects can obscure widgets where foreground scenery is drawn over them.

### Conky System

The hostname branch shows the kernel release from `uname`, architecture, uptime, and battery. CPU/GPU histories and filesystem and RAM meters sit beneath their readings. The core grid shows up to sixteen logical CPU percentages, and the process lists align names and values in columns. Read and write squares blink independently beside the disk I/O rates, and up and down squares beside the network rates. Process CPU percentages are lifetime averages reported by `ps`.

Conky System uses Noctalia's shared monitor, Linux `/proc` and `/sys`, and the standard `ps` and `ip` tools. Missing sensors or unavailable metrics are shown without requiring extra packages. Turn off **Monitor GPU** to avoid requesting discrete-GPU samples for this widget.

### Conky Forecast

Enter a city such as `Porto, PT` in the forecast widget settings. Open-Meteo supplies current conditions, feels-like temperature, wind, humidity, sunrise and sunset, plus two days of weather glyphs and highs/lows. A blank city makes no weather requests.

### Conky Calendar

Displays a compact Sunday-first month grid, with an option to start on Monday. The chevrons browse months and the calendar glyph returns to the current month. Dates with events from Noctalia's configured calendars have a dot; select one to open its read-only agenda branch.

### Conky Now Playing

Visible only while a track is playing. Shows artwork supplied by Noctalia's active MPRIS player, including local files and HTTPS covers, with previous, pause, and next controls. The lyrics branch appears when lyrics are available. For local songs it tries a sibling `.lrc` file first. The optional LRCLIB lookup sends title, artist and, when known, duration. Disable **Look up lyrics on LRCLIB** to use only local lyrics.

### Conky Normandy

How normandy, the NixOS homelab, is doing: its services, load, storage, backup and a change on trial. It comes with a small ship for the bar too, and has [a page of its own](../conky-normandy/README.md).

### Upgrade from Conky Desk 0.6

Enable the new plugins before reloading the layout. To preserve existing placements and settings, update only the `type` of each affected desktop widget in Noctalia's settings:

| Old type | New type |
| --- | --- |
| `ricardo/conky-desk:forecast` | `ricardo/conky-forecast:forecast` |
| `ricardo/conky-desk:calendar` | `ricardo/conky-calendar:calendar` |
| `ricardo/conky-desk:music` | `ricardo/conky-music:music` |

Conky System keeps `ricardo/conky-desk:desktop`.

## Development

Requires Noctalia plugin API 51 or later. Run `noctalia plugins lint <plugin-directory>` from the repository root. After editing the shared tree or HTTP helpers, run `python3 tools/sync-conky-shared.py` to refresh the copies shipped with the other plugins.

## License

GPL-3.0-or-later. See the repository's [LICENSE](../LICENSE).

## Credits

Thanks to these open source projects:

- [Conky](https://github.com/brndnmtthws/conky) (GPL-3.0 and BSD-3-Clause components): inspiration for the dense desktop system monitor.
- [Noctalia](https://github.com/noctalia-dev/noctalia) (MIT) and its [Lyrics plugin](https://github.com/noctalia-dev/official-plugins/tree/main/lyrics) (MIT): runtime, palette and desktop-widget API, with Lyrics as the API reference for following MPRIS playback.
- [Retro HDD LED](https://noctalia.dev/plugins/community/retro-hdd-led) (MIT): inspiration for the separate disk read and write indicators.
- [Open-Meteo](https://github.com/open-meteo/open-meteo) (AGPL-3.0): weather and city lookup.
- [LRCLIB](https://github.com/tranxuanthang/lrclib) (MIT): optional lyrics lookup.
