# Chouette

A small pixel owl who acts out what [Claude Code](https://claude.com/claude-code) is doing, in your Noctalia bar or on
the desktop. While Claude Code is quiet she reacts to the desktop itself: music, the battery, notifications. *Chouette* is French for owl, and for "neat".

![In Noctalia: on a horizontal bar, on a vertical one and as a desktop widget, in a dark and a light theme](images/screenshot.png)

<sub>Noctalia 5.8 with its Tokyo Night colours: Claude Code edits a file while two subagents run.</sub>

![She thinks, reads, edits, runs a command, writes and is done](images/turn.gif)

![The owl in each of her scenes](images/scenes.png)

![The same scenes in a light theme](images/scenes-light.png)

<sub>These three are drawn from the plugin's own frames with two sample palettes. In the shell she takes the colours of your theme.</sub>

The idea comes from [busy-clawd](https://github.com/samyin999/busy-clawd), which puts a character on Claude Code's own
message box. Chouette lives in the shell instead, so she can be seen from any workspace, and follows whichever session
needs you most.

## Plugin

| Field | Value |
| --- | --- |
| ID | `ricardo/chouette` |
| Entries | Bar widget: `bar`; desktop widget: `desktop`; service: `watcher` |
| Needs | Noctalia with plugin API 51, `python3` 3.11 or newer (standard library only), Claude Code 2.1 or newer; `busctl` (part of systemd) for notifications |

Add **Chouette** to a bar from the widget picker, or to the desktop from the desktop widgets editor.

## What she does

### Claude Code

| What Claude Code does | What she does |
| --- | --- |
| Thinks | Looks up at a thought bubble |
| Runs a command, edits, reads or searches | Works at a screen: a terminal, a red line out and a new one in, a line followed down a page |
| Browses the web | Watches a globe turn |
| Has written a piece of text | Fills a page with lines |
| Uses any other tool | Minds a cog |
| Runs subagents | Has an owlet for each, up to five, and looks after them once there is nothing else to do. One that fails turns red and one you stop turns grey, before they leave |
| Messages a subagent, or another session | Sends a paper plane, or a letter |
| Compacts the conversation | Works a press ([live only with a hook](#seeing-compaction-live)) |
| Needs a permission or an answer | Hops and waves beside a red **!** |
| Has a command running in the background | A small terminal stays on, and ends with a tick or a cross |
| Loses the connection, or the API is overloaded | Watches a signal that never gets through |
| Is out of usage | Sleeps beside a clock, until the reset time Claude Code gave |
| Stops on another error | Is dizzy, beside a crossed-out screen |
| Finishes | Hops twice among sparks. Not when you interrupted it, or when Claude declined |
| Nothing | Blinks, and every 40 seconds or so does one of eight small things. She sleeps once you are away |

### The desktop

| What happens | What she does | How long |
| --- | --- | --- |
| Music or a video plays | Dances with headphones on | While it plays |
| A notification comes | Looks up at a bell. Not in do not disturb | 6 seconds |
| The battery falls to 20 % | Worries beside it | 10 seconds |
| The battery falls to 10 % | The same, and beside Claude's work a small one keeps blinking | Until you plug in |
| You plug in the charger | Watches it fill | 8 seconds |
| The processor stays above 85 % for 15 seconds | Pants beside a hot chip | Until it calms down |
| A download stays above 3 MB/s for 10 seconds | Watches boxes come down | Until it is over |
| You come back to the computer | Waves | 3 seconds |

**Claude Code always comes first.** The desktop only has the stage while Claude Code waits for a prompt, is out of usage
or isn't running. The one thing that shows beside its work is a nearly empty battery, small, and it never replaces a
question from Claude. A notification that comes while Claude works is not shown later.

*React to the desktop* in the settings turns all of it off, and each kind can be turned off alone.

### Clicks

**Click her** and she waves. **Right click** opens the Claude Sessions panel. **Hover** for the project, what is going on,
and how many subagents, background commands and other sessions there are.

With several sessions she plays the most urgent one: first one that waits for you, then one that works, then one that
just finished. She stays with it until another is more urgent.

## Settings

| Setting | Where | Default | |
| --- | --- | --- | --- |
| Fall asleep after | plugin | 5 minutes | Without you at the computer; with desktop reactions off, without a turn of Claude Code. 0 keeps her awake, and so do Caffeine and a playing film |
| React to the desktop | plugin | on | Below it: music and videos, notifications, battery, heavy load and downloads |
| Owlets | plugin | 5 | 0 to 5 |
| Small idles | plugin | on | |
| Movement | plugin | automatic | Automatic holds still while Noctalia's animations are off |
| Extra Claude config dirs | plugin | none | `~/.claude` and those of running sessions are found without it |
| Pixel size | bar | 2 | She is 12 pixels high, or 13 wide on a vertical bar, so 2 fits the default 34 px bar |
| Show | bar | owl and prop | The owl alone keeps the widget narrow |
| Hide without a session | bar | off | Hides her even when the desktop has something for her |
| Right click opens | bar | Claude Sessions | Any panel id, or empty |
| Pixel size, Caption | desktop | 6, on | Even sizes look sharpest |

### Looking at a scene

```sh
noctalia msg plugin ricardo/chouette:bar all show edit   # any scene from the list below
noctalia msg plugin ricardo/chouette:bar all show        # back to what Claude does
noctalia msg plugin ricardo/chouette:bar all wave
```

`idle` `thinking` `command` `edit` `read` `web` `reply` `tool` `team` `failed` `background` `plane` `letter` `compact`
`waiting` `offline` `error` `limit` `done` `asleep` `music` `notice` `charge` `low` `lowbeside` `hot` `download` `back`

### Seeing compaction live

Claude Code writes nothing to disk when a compaction starts, so on her own she only shows it for three seconds once it is
over. Two [hooks](https://code.claude.com/docs/en/hooks) in `~/.claude/settings.json` tell her when it begins and ends:

```json
{
  "hooks": {
    "PreCompact": [{ "hooks": [{ "type": "command", "command": "/path/to/chouette/hooks/compact.sh start" }] }],
    "PostCompact": [{ "hooks": [{ "type": "command", "command": "/path/to/chouette/hooks/compact.sh end" }] }]
  }
}
```

The script creates and removes an empty file named after the session in `$XDG_RUNTIME_DIR/noctalia-chouette/`.

## Privacy

`watch.py` reads the files Claude Code writes anyway: `<config dir>/sessions/*.json` and the transcripts of running
sessions. It hands on the kind of tool, ids, statuses, times and the project folder's name, never what you or Claude
write, nor a command or a file name. It uses no network and no credentials, and writes nothing. To find other config dirs
it looks at the environment of processes called `claude`, and takes only `CLAUDE_CONFIG_DIR` from it.

For the desktop:

- **Notifications:** she only learns that one came. `watch.py` listens on the session bus for the *replies* of the
  notification service, and a reply holds nothing but the new notification's number. It never sees the title, the text or
  the app. To tell those replies from the ones about keeping the screen on, it also hears those requests (an app's name
  and its reason), and drops them.
- **Music and videos:** Noctalia's media player answer includes the title; only "is it playing" is taken from it.
- **Battery, load, away:** two numbers from the system, a percentage and a yes or no.

None of it is logged or written anywhere.

Claude Code's files are not a public interface, so a Claude Code update can change them. She then rests or thinks more than she
should; nothing else depends on her.

## The character

The owl, her owlets and everything around them were drawn for this plugin. busy-clawd's MIT licence says it doesn't cover
Clawd or the Claude logo, which belong to Anthropic, so nothing of either is used here, nor any of busy-clawd's drawings.
Chouette is not made or endorsed by Anthropic.

## Working on it

```sh
python3 tests/run.py        # LUAU=/path/to/luau if it isn't on PATH; without it the Luau tests are skipped
noctalia plugins lint .
```

| File | |
| --- | --- |
| `watch.py` | Follows the sessions, the battery and the count of notifications, one JSON line per change |
| `service.luau` | Runs `watch.py`, shares its lines as state `pet`, and the desktop as state `desk` |
| `lib/desk.luau` | What counts as a scene of the desktop, and for how long |
| `lib/stage.luau` | Which pose, prop and company go with an act, the idles, and the timing |
| `lib/owl.luau`, `lib/props.luau` | The drawings |
| `lib/canvas.luau` | A grid of pixels, and the `ui.*` tree that shows it |
| `bar.luau`, `desktop.luau` | The two widgets |

A new act needs its name in `act_for` or `Session.act` (`watch.py`), a pose in `POSE` (`stage.luau`), a function of the same
name in `props.luau` if it has a prop, and its words in `words.luau` and `translations/en.json`. One of the desktop also goes
into `desk.luau`, in `SCENES` too.

## License and credits

GPL-3.0-or-later, see the [repository's LICENSE](../LICENSE).

- [busy-clawd](https://github.com/samyin999/busy-clawd) by samyin999 (MIT): the idea, which moments are worth acting out,
  and the grouping of tools into acts, adapted in `watch.py`. Its notice is in [LICENSE](LICENSE).
- [Claude Sessions](https://noctalia.dev/plugins/community/claude-sessions) by lfdominguez (MIT): where Claude Code keeps
  its live session state.
