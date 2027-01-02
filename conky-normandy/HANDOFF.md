# Handoff: Conky Normandy 0.1.0

For Claude Code on Ricardo's desktop. Branch `duet/conky-normandy`, made from `main` at 77003e4. Delete this file when merging.

## What was made

- `conky-normandy/`, a new plugin: one service that asks normandy, a desktop widget in the Conky family's style, and a bar
  widget for when the bar has room. Both are only there once Ricardo adds them.
- `tools/sync-conky-shared.py` also copies the shared tree into it. `conky-desk/tree.luau` itself is unchanged.
- A row in the root README, a section in `conky-desk/README.md`, and a row in `catalog.toml`.

`service.luau` asks and shares one status; `house.luau` turns it into words; `desktop.luau` and `bar.luau` draw them;
`ship.luau` tints the ship.

## Decisions worth a look

- **The token is in a file**, not in a `secret` setting, because Noctalia's settings may end up in the dotfiles.
- **Certificates are always checked.** There is no switch for it. From Noctalia's source (`src/net/http_client.cpp`): plugin
  requests set no CA file, so libcurl reads the system's list, where `trust anchor` puts normandy's authority.
- **A failed certificate looks like no answer**, since Noctalia gives plugins status 0 for both. Before the first answer the
  widget says so. Noctalia's log has the real reason.
- **The widget keeps 620 px of height**, because Noctalia centres a widget on its place and the tree would jump with each
  line of news. Above that it grows, by half to each side.
- **The line about a change on trial is left out of the news**, since the change has its own branch with a live countdown. It is
  recognised by starting with the change's title and a colon.
- **The bar's click opens the manager**, with the details in the tooltip, so there is no panel.

## Tested

On the cloud computer, outside Noctalia: 20 tests run the three scripts as they are against a stand-in, with an answer of
normandy's own demo. They cover the token (not logged, not shared, never without https), lost and late answers, each state
on both sides, holes in the answer, the countdown, the clicks and the tooltip. The glyph names were checked against
Noctalia's own font.

**Not tested:** Noctalia has never loaded this plugin, and `noctalia plugins lint` has not run. So the layout, the tinted ship,
the click into a terminal, the idle slow-down and a real request with Ricardo's certificate are untried. The picture is a
drawing.

## To review, test and merge

1. Read the diff, then run `python3 conky-normandy/tests/run.py` and `noctalia plugins lint conky-normandy`.
2. Link the folder into `~/.local/share/noctalia/plugins/` and enable it. Add the desktop widget, then try the demo: in
   normandy's repository `cargo run -- web --demo` in `normandy/`, the address `http://127.0.0.1:8100/api/widget`, and
   `nw_demo` in a token file of its own.
3. Check: the tree's lines join on both sides, no row is cut off in Ricardo's font, the ship takes the palette's colour and
   follows a theme change, the countdown runs, and stopping the demo dims the widget after two looks. Add the bar widget
   too, on a horizontal and a vertical bar, then take it out again unless Ricardo wants it.
4. With normandy installed: follow the README's set-up, set the address back, and click the widget. If
   `ssh panel.normandy.internal` needs another user or port, change **Command on click**.
5. Replace `images/preview.png` with a real screenshot if it is a drawing, and its caption.
6. Delete this file, merge, run `python3 .github/workflows/scripts/update-catalog.py` with the full history, and remove the
   link. Push to Disroot, then GitHub, when Ricardo says so.
