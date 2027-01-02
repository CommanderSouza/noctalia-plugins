# Ricardo's Noctalia plugins

This Git source follows the community-plugins layout: each plugin lives in a
top-level directory named after the second half of its manifest ID. Forks retain
their original IDs to preserve existing settings.

| Directory | Plugin ID |
| --- | --- |
| `keybind-cheatsheet/` | `kenn/keybind-cheatsheet` |
| `umbriel-settings/` | `ricardo/umbriel-settings` |
| `vm-manager/` | `ricardo/vm-manager` |
| `claude-sessions/` | `lfdominguez/claude-sessions` |
| `syncthing/` | `rylos/syncthing` |
| `chouette/` | `ricardo/chouette` |
| [Conky System](conky-desk/#conky-system) | `ricardo/conky-desk` |
| [Conky Forecast](conky-desk/#conky-forecast) | `ricardo/conky-forecast` |
| [Conky Calendar](conky-desk/#conky-calendar) | `ricardo/conky-calendar` |
| [Conky Now Playing](conky-desk/#conky-now-playing) | `ricardo/conky-music` |
| [Conky Normandy](conky-normandy/) | `ricardo/conky-normandy` |

`catalog.toml` is generated from the manifests and is required by Noctalia
when this repository is used as a Git source. After a manifest/version change,
run `python3 .github/workflows/scripts/update-catalog.py` and include the
updated catalog in the same commit as the plugin.

Add the source once (GitHub, since Disroot asks for a login):

```sh
noctalia msg plugins source add my-plugins-git git https://github.com/CommanderSouza/noctalia-plugins
```

After pushing changes to Disroot and then GitHub, run `noctalia msg plugins update my-plugins-git`
to refresh the catalog and the enabled plugins. Local development links under
`~/.local/share/noctalia/plugins/` override copies from the Git source; keep them
out of that directory when using the published plugins.

## License

My changes, and the plugins as distributed here, are free software under the GNU General Public License, version 3 or (at your option) any later version. See [LICENSE](LICENSE). The upstream code each folder is based on keeps its MIT notice in that folder.

## Credits

Thanks to these open source projects:

- [Keybind Cheatsheet](https://noctalia.dev/plugins/community/keybind-cheatsheet) by kenn (MIT), itself inspired by the [Noctalia v4 Keybind Cheatsheet](https://github.com/4rmcyt/noctalia-plugins/tree/main/keybind-cheatsheet) by [blackbartblues](https://github.com/blackbartblues): base of `keybind-cheatsheet/`.
- [Umbriel Settings](https://github.com/0rz0rz0rz/Umbriel-Settings) by 0rz0rz0rz (MIT): base of `umbriel-settings/`.
- VM Manager by tiobaka (MIT): base of `vm-manager/`.
- [Claude Sessions](https://noctalia.dev/plugins/community/claude-sessions) by lfdominguez (MIT): base of `claude-sessions/`. The fork opens sessions in their own kitty window with the `claude-code` app ID instead of a tab in an existing kitty, shows the names set with `/rename` before the AI titles, and animates the bar icon after [Claude Companion](https://noctalia.dev/plugins/community/claude-companion) by lowcache (MIT).
- [Syncthing](https://noctalia.dev/plugins/community/syncthing) by Marco Ziliani (MIT), a port of the v4 syncthing-status plugin by Pir0c0pter0: base of `syncthing/`. The fork keeps the badge below the logo on a vertical bar, follows the shell's corner rounding and drops the outlined button.
- [busy-clawd](https://github.com/samyin999/busy-clawd) by samyin999 (MIT): the idea behind `chouette/` and its grouping of tools. The owl is original; Clawd and the Claude logo belong to Anthropic and are not used.
- [Noctalia community plugins](https://github.com/noctalia-dev/community-plugins): the repository layout and catalog script this source follows.
- [Conky](https://github.com/brndnmtthws/conky) (GPL-3.0 and BSD-3-Clause components): design inspiration for [Conky Desk](conky-desk/).
