# Conky Normandy

How normandy is doing, on the desktop and in the bar. normandy is a NixOS homelab on a mini PC that is managed from a
terminal; its web page has one read-only address for widgets like these. The desktop widget is the fifth of the
[Conky Desk](../conky-desk/README.md) family: the same branching lines, monospaced labels, palette and glyphs.

![Both widgets: all is well, a service down, a change on trial, and no answer](images/preview.png)

<sub>Drawn from the plugin's own frames with sample data and a sample palette, not a screenshot.</sub>

## Plugin

| Field | Value |
| --- | --- |
| ID | `ricardo/conky-normandy` |
| Entries | Desktop widget: `desktop`; bar widget: `bar`; service: `poller` |
| Needs | Noctalia with plugin API 51, `ssh` for the click, and normandy |

Nothing appears by itself. Add the desktop widget in **Settings → Desktop → Toggle Editor** and turn its background off,
or add the bar widget from the widget picker. Either works without the other.

## Set it up

1. This computer has to trust normandy's own certificate authority: see `docs/devices.md` in normandy's repository.
   Noctalia checks certificates against the system's list. Restart Noctalia if it was running before.
2. Make a token for this computer. normandy shows it once:

   ```sh
   ssh -t panel.normandy.internal normandy widget add desktop
   ```

3. Put it in its file: run this, paste the token, then Enter and Ctrl+D.

   ```sh
   mkdir -p ~/.local/state/normandy
   install -m 600 /dev/stdin ~/.local/state/normandy/widget-token
   ```

The widget finds the token by its next look, at most the **Seconds between looks** later. The token is in a file and not in a
setting, so that it never ends up in dotfiles with the rest of Noctalia's settings. It opens that one address and can
change nothing. `normandy widget remove desktop` ends it.

## What they show

| | Desktop | Bar |
| --- | --- | --- |
| All is well | The ship in the primary colour, and the numbers | Only the ship |
| Something waits for you | Ship and news in the tertiary colour | A bell |
| A service is down | Ship, count and news in the error colour | A warning, and `13/14` |
| A change is on trial | The time left to keep it, counting down | The time left |
| No answer | The dimmed ship, when it was last seen and the last backup. Not an alarm: away from home without WireGuard looks the same | The dimmed ship and a pulled plug |

The news are normandy's own lines, the same as its greeting over SSH. The bar's tooltip has the rest: load, memory, storage,
network, uptime, backup and disks.

A click opens normandy's manager in your terminal (`$TERMINAL`, or the first one Noctalia finds). If SSH fails, the
terminal stays open so that you can read why. A right click on the bar widget looks again at once, and so does:

```sh
noctalia msg plugin ricardo/conky-normandy:poller all refresh
```

One service asks for both widgets, every 10 seconds by default and once a minute after five minutes without input. A single
lost answer is ignored.

## Settings

For the plugin: the status address, the token file, the command on click, and the seconds between looks. The token is only
sent over https, or to this computer itself, and never follows a redirect.

For the desktop widget: the side its tree grows from, its width, the font, and **Bar connector length** as in the rest of the
family. For the bar widget: whether there is text beside the ship.

## Development

`tree.luau` is a copy of [conky-desk's](../conky-desk/tree.luau); run `python3 tools/sync-conky-shared.py` after editing that
one. `python3 conky-normandy/tests/run.py` runs the scripts against a stand-in for Noctalia and needs the `luau`
command. To see the widgets without the house, run `cargo run -- web --demo` in `normandy/` of its repository, set the
address to `http://127.0.0.1:8100/api/widget`, and put `nw_demo` in a token file.

## License

GPL-3.0-or-later. See the repository's [LICENSE](../LICENSE).

## Credits

Thanks to these open source projects:

- [Conky](https://github.com/brndnmtthws/conky) (GPL-3.0 and BSD-3-Clause components): inspiration for the family.
- [Noctalia](https://github.com/noctalia-dev/noctalia) (MIT): runtime, palette, glyphs and widget API.
- [Syncthing](../syncthing) by Marco Ziliani (MIT): the way to tint a picture with the palette. The ship is original.
