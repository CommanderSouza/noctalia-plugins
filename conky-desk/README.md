# Conky Desk

A right-aligned system tree with separate left-aligned forecast, calendar, and player trees for the Noctalia desktop. Branching lines, monospaced labels, and Noctalia's palette and glyphs give the widgets a Conky-style layout.

![Conky Desk with demo telemetry, forecast, album art, lyrics, and calendar](docs/screenshot.png)

## Add it to your desktop

Enable **Conky Desk** from your Noctalia plugin source, then add any of its four desktop entries in **Settings → Desktop → Toggle Editor**. Turn off their backgrounds for the transparent look. **Bar connector length** extends the tree toward its bar in logical pixels; zero leaves it detached. The widgets can be paired with Noctalia's separate audio visualizer. Wallpaper depth effects can obscure widgets where foreground scenery is drawn over them.

- **Forecast:** Enter a city such as `Porto, PT` in the forecast widget settings. Open-Meteo supplies current conditions, feels-like temperature, wind, humidity, sunrise and sunset, plus two days of weather glyphs and highs/lows. A blank city makes no weather requests.
- **System:** The hostname branch shows the kernel release from `uname`, architecture, uptime, and battery. CPU/GPU histories and filesystem and RAM meters sit beneath their readings. The core grid shows up to sixteen logical CPU percentages, and the process lists align names and values in columns. Read and write squares blink independently beside the disk I/O rates. Process CPU percentages are lifetime averages reported by `ps`.
- **Now playing:** Shows artwork supplied by Noctalia's active MPRIS player, including local files and HTTPS covers. Previous, play/pause, and next work from the widget. The lyrics branch appears only while a track plays and lyrics are available. For local songs it tries a sibling `.lrc` file first. The optional LRCLIB lookup sends title, artist and, when known, duration. Disable **Look up lyrics on LRCLIB** to use only local lyrics.
- **Calendar:** Displays a compact Sunday-first month grid, with an option to start on Monday. The chevrons browse months and the calendar glyph returns to the current month. Dates with events from Noctalia's configured calendars have a dot; select one to open its read-only agenda branch.

Conky Desk uses Noctalia's shared monitor, Linux `/proc` and `/sys`, and the standard `ps` and `ip` tools. Missing sensors or unavailable metrics are shown without requiring extra packages. Turn off **Monitor GPU** to avoid requesting discrete-GPU samples for this widget.

## Development

Requires Noctalia plugin API 51 or later. Run `noctalia plugins lint conky-desk` from the repository root.

## License

GPL-3.0-or-later. See the repository's [LICENSE](../LICENSE).

## Credits

Thanks to these open source projects:

- [Conky](https://github.com/brndnmtthws/conky) (GPL-3.0 and BSD-3-Clause components): inspiration for the dense desktop system monitor.
- [Noctalia](https://github.com/noctalia-dev/noctalia) (MIT) and its [Lyrics plugin](https://github.com/noctalia-dev/official-plugins/tree/main/lyrics) (MIT): runtime, palette and desktop-widget API, with Lyrics as the API reference for following MPRIS playback.
- [Retro HDD LED](https://noctalia.dev/plugins/community/retro-hdd-led) (MIT): inspiration for the separate disk read and write indicators.
- [Open-Meteo](https://github.com/open-meteo/open-meteo) (AGPL-3.0): weather and city lookup.
- [LRCLIB](https://github.com/tranxuanthang/lrclib) (MIT): optional lyrics lookup.
