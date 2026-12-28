#!/bin/sh
# Optional Claude Code hook: compact.sh start|end, for PreCompact and PostCompact.
# Claude Code writes nothing to disk when a compaction starts, so without this the owl can only show
# it once it is over. All this does is create or remove an empty marker file named after the session.
# It must stay silent: Claude Code reads a PreCompact hook's stdout as instructions for the summary.
[ -n "$XDG_RUNTIME_DIR" ] || exit 0
dir="$XDG_RUNTIME_DIR/noctalia-chouette"
id=$(tr -d '\n' | sed -n 's/.*"session_id"[[:space:]]*:[[:space:]]*"\([A-Za-z0-9-]*\)".*/\1/p')
[ -n "$id" ] || exit 0
case $1 in
  start) mkdir -p "$dir" && : > "$dir/$id.compact" ;;
  end) rm -f "$dir/$id.compact" ;;
esac 2>/dev/null
exit 0
