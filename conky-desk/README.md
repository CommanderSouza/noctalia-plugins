# Conky Desk

A transparent system readout for the Noctalia desktop. It combines the dense, monospaced layout of a Conky configuration with Noctalia's palette, glyphs, and native desktop-widget editor.

![Conky Desk with demo telemetry, weather, and lyrics](docs/screenshot.png)

## Add it to your desktop

Enable **Conky Desk** from your Noctalia plugin source, then add **Conky Desk** in **Settings → Desktop → Toggle Editor**. Turn off the widget's background for the transparent look. The widget is sized for a vertical column and can be paired with Noctalia's separate audio visualizer.

- **Weather:** Enter a city such as `Porto, PT` in the widget settings. Open-Meteo supplies current conditions and three days of highs and lows. A blank city makes no weather requests.
- **System:** See kernel, uptime, CPU and GPU temperature and utilization, up to sixteen logical CPU meters, load averages, memory and swap, top CPU and memory processes, available fans and temperature sensors, filesystem usage and read/write rates, and network address and traffic. Process CPU percentages are lifetime averages reported by `ps`, not instantaneous rates.
- **Now playing:** Uses Noctalia's active MPRIS player. Previous, play/pause, and next work from the widget. For local songs it tries a sibling `.lrc` file first. The optional LRCLIB lookup sends title, artist and, when known, duration. Disable **Look up lyrics on LRCLIB** to use only local lyrics.

Conky Desk uses Noctalia's shared monitor, Linux `/proc` and `/sys`, and the standard `ps` and `ip` tools. Missing sensors or unavailable metrics are shown without requiring extra packages. Turn off **Monitor GPU** to avoid requesting discrete-GPU samples for this widget.

## Development

Requires Noctalia plugin API 51 or later. Run `noctalia plugins lint conky-desk` from the repository root.

## License

GPL-3.0-or-later. See the repository's [LICENSE](../LICENSE).

## Credits

Thanks to these open source projects:

- [Conky](https://github.com/brndnmtthws/conky) (GPL-3.0 and BSD-3-Clause components): inspiration for the dense desktop system monitor.
- [Noctalia](https://github.com/noctalia-dev/noctalia) (MIT) and its [Lyrics plugin](https://github.com/noctalia-dev/official-plugins/tree/main/lyrics) (MIT): runtime, palette and desktop-widget API, with Lyrics as the API reference for following MPRIS playback.
- [Open-Meteo](https://github.com/open-meteo/open-meteo) (AGPL-3.0): weather and city lookup.
- [LRCLIB](https://github.com/tranxuanthang/lrclib) (MIT): optional lyrics lookup.
