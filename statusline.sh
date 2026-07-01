#!/bin/bash
# Optional status line for the checkpoint skill.
# Shows the freshness of THIS session's checkpoint, the one stamped with the
# session's id, so you can see at a glance that the lifeline is current,
# without asking, and without a parallel or cleared session showing a stale
# checkpoint that was never yours.
#
# How it stays session-scoped: each checkpoint file carries its owning session's
# id as its first line (`<!-- ckpt-session: <id> -->`), stamped by the skill on
# each write. This script reads the current session_id from the status-line JSON
# and shows only the newest checkpoint stamped with it, as a YYYYMMDD-HH:MM:SS
# timestamp. A fresh or /clear-ed session has a new id that matches nothing yet,
# so it shows "• no checkpoint" instead of someone else's. For the stamp to be
# written, pair this with the SessionStart hook (session-id.sh). See the README.
#
# Wire it into your Claude Code settings as a statusLine command (see README):
#   "statusLine": { "type": "command", "command": "bash '/abs/path/to/statusline.sh'", "padding": 0 }
# Put it in ~/.claude/settings.json for all projects, or .claude/settings.json
# for one. Restart Claude Code to load it.
#
# If you keep checkpoints in a folder other than .checkpoints/, change CKDIR_NAME.

CKDIR_NAME=".checkpoints"

input=$(cat)

# Project dir + model + session_id from the status-line JSON (jq if present).
proj=""; model=""; session_id=""
if command -v jq >/dev/null 2>&1; then
  proj=$(printf '%s' "$input" | jq -r '.workspace.project_dir // .workspace.current_dir // .cwd // empty' 2>/dev/null)
  model=$(printf '%s' "$input" | jq -r '.model.display_name // empty' 2>/dev/null)
  session_id=$(printf '%s' "$input" | jq -r '.session_id // empty' 2>/dev/null)
fi
[ -z "$proj" ] && proj="$PWD"
[ -z "$model" ] && model="Claude"

dirname=$(basename "$proj")

# Newest checkpoint stamped with THIS session's id.
ckdir="$proj/$CKDIR_NAME"
ckcolor='\033[2m'          # dim grey when this session has nothing saved
cktext='• no checkpoint'
if [ -n "$session_id" ] && [ -d "$ckdir" ]; then
  newest=""; newest_mt=0
  for f in "$ckdir"/*-checkpoint.md; do
    [ -e "$f" ] || continue
    IFS= read -r first < "$f" || first=""
    case "$first" in
      *"ckpt-session: $session_id"*)
        mt=$(stat -f %m "$f" 2>/dev/null || stat -c %Y "$f" 2>/dev/null)
        [ -z "$mt" ] && continue
        if [ "$mt" -gt "$newest_mt" ]; then newest_mt="$mt"; newest="$f"; fi
        ;;
    esac
  done
  if [ -n "$newest" ]; then
    # BSD date (-r), then GNU date (-d @epoch).
    ts=$(date -r "$newest_mt" +%Y%m%d-%H:%M:%S 2>/dev/null || date -d "@$newest_mt" +%Y%m%d-%H:%M:%S 2>/dev/null)
    topic=$(basename "$newest"); topic="${topic%-checkpoint.md}"
    ckcolor='\033[32m'     # green when this session has a checkpoint
    cktext="✓ ckpt ${topic} ${ts}"
  fi
fi

line="\033[36m${dirname}\033[0m \033[2m·\033[0m \033[2m${model}\033[0m \033[2m·\033[0m ${ckcolor}${cktext}\033[0m"
printf '%b' "$line"
