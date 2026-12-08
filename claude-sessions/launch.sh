#!/bin/sh
# launch.sh DIR [CMD...]: open a new kitty window in DIR, running CMD or just a shell.
# Exits 10 when kitty is missing or fails to start; the plugin then falls back to Noctalia's
# configured terminal.
dir=$1; shift
command -v kitty >/dev/null || exit 10
# Resolve a bare "claude" (possibly after `env CLAUDE_CONFIG_DIR=...`) to its full path: tabs and
# terminals may not have ~/.local/bin on PATH.
claude=$(command -v claude || echo "$HOME/.local/bin/claude")
for a in "$@"; do shift; [ "$a" = claude ] && a=$claude; set -- "$@" "$a"; done
# Fork change (Ricardo): open its own kitty window instead of a tab in an existing kitty. A Claude
# command gets the claude-code app ID and title, like the Claude Code launcher, so the window shows
# the Claude Code icon; a plain shell gets an ordinary kitty window.
if [ $# -gt 0 ]; then
  set -- --app-id claude-code --title "Claude Code" --directory "$dir" -- "$@"
else
  set -- --directory "$dir"
fi
setsid -f env -u TMUX -u TMUX_PANE -u TERM_PROGRAM kitty "$@" >/dev/null 2>&1 </dev/null || exit 10
exit 0
