#!/bin/bash
# Optional SessionStart hook for the checkpoint skill's status line.
# Injects this session's id into Claude's context so the skill can stamp it
# into the checkpoint file it works (`<!-- ckpt-session: <id> -->` as the first
# line). The status line (statusline.sh) then shows only the checkpoint stamped
# with the asking session's id, so a cleared or parallel session never shows a
# checkpoint that was not its own. The model has no other way to learn its own
# session_id, since there is no environment variable for it.
#
# Wire it into your Claude Code settings as a SessionStart hook (see README):
#   "hooks": { "SessionStart": [ { "hooks": [
#     { "type": "command", "command": "bash '/abs/path/to/session-id.sh'" }
#   ] } ] }
# Fires on every SessionStart source (startup, resume, clear, compact).
# Restart Claude Code to load it. Skip this hook if you only want the in-flow
# `checkpoint ✅` marker and don't need a session-scoped status line.

input=$(cat)
sid=""
command -v jq >/dev/null 2>&1 && sid=$(printf '%s' "$input" | jq -r '.session_id // empty' 2>/dev/null)
[ -z "$sid" ] && exit 0

ctx="This Claude Code session's id is \`${sid}\`. When the checkpoint skill writes, refreshes, or resumes a checkpoint, make the file's first line exactly \`<!-- ckpt-session: ${sid} -->\` (overwrite any existing ckpt-session line). This is how the status line shows this session's checkpoint and only this session's."

if command -v jq >/dev/null 2>&1; then
  jq -n --arg c "$ctx" '{hookSpecificOutput:{hookEventName:"SessionStart",additionalContext:$c}}'
fi
