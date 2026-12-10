# Conky Desk

A right-aligned system tree with separate left-aligned player and calendar trees for the Noctalia desktop. Branching lines, monospaced labels, and Noctalia's palette and glyphs give the widgets a Conky-style layout.

![Conky Desk with demo telemetry, forecast, album art, lyrics, and calendar](docs/screenshot.png)

## Add it to your desktop

Enable **Conky Desk** from your Noctalia plugin source, then add its system, music, and calendar entries in **Settings → Desktop → Toggle Editor**. Turn off their backgrounds for the transparent look. They can be paired with Noctalia's separate audio visualizer. Wallpaper depth effects can obscure widgets where foreground scenery is drawn over them.

- **Weather:** Enter a city such as `Porto, PT` in the system widget settings. Open-Meteo supplies current conditions, feels-like temperature, wind, humidity, sunrise and sunset, plus three days of weather glyphs and highs and lows. A blank city makes no weather requests.
- **System:** See distribution, kernel, uptime, CPU and GPU history and temperatures, up to sixteen logical CPU meters, load averages, memory and swap, top processes, sensors and fans, filesystem usage, and network traffic. Read and write lights blink independently beside the disk I/O rates. Process CPU percentages are lifetime averages reported by `ps`.
- **Now playing:** Shows artwork supplied by Noctalia's active MPRIS player, including local files and HTTPS covers. Previous, play/pause, and next work from the widget. For local songs it tries a sibling `.lrc` file first. The optional LRCLIB lookup sends title, artist and, when known, duration. Disable **Look up lyrics on LRCLIB** to use only local lyrics.
- **Calendar:** Displays the local month in a compact Monday-first grid, with the current day accented and no background.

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
