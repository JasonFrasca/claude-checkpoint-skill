#!/bin/bash
# Optional PostToolUse hook for the checkpoint skill's status line.
# Makes the session stamp model-proof: after any Write/Edit to a checkpoint
# file, it forces line 1 to `<!-- ckpt-session: <id> -->` for the acting session.
#
# Why you want it: the status line (statusline.sh) scopes the checkpoint
# indicator by reading line 1 of each checkpoint file for that stamp. Leaving the
# stamp to the model is unreliable. The model leads a markdown file with its
# heading, not an HTML comment, so files can go unstamped and the status line
# reads "• no checkpoint" even though a checkpoint exists. This hook removes the
# model from that loop. Idempotent: replaces a stale stamp, prepends a missing
# one, no-ops when already correct. Safe to fire on every write.
#
# Wire it into your Claude Code settings as a PostToolUse hook (see README):
#   "hooks": { "PostToolUse": [ { "matcher": "Write|Edit", "hooks": [
#     { "type": "command", "command": "bash '/abs/path/to/checkpoint-stamp.sh'" }
#   ] } ] }
# Restart Claude Code to load it. Skip this hook if you don't use the status line.
#
# If your checkpoints live in a folder other than .checkpoints/, change
# CKDIR_NAME to match statusline.sh. Uses jq to read the hook payload; no-ops
# quietly if jq is absent.

CKDIR_NAME=".checkpoints"

command -v jq >/dev/null 2>&1 || exit 0
input=$(cat)
sid=$(printf '%s' "$input" | jq -r '.session_id // empty' 2>/dev/null)
fp=$(printf '%s' "$input" | jq -r '.tool_input.file_path // empty' 2>/dev/null)

[ -z "$sid" ] && exit 0
[ -z "$fp" ] && exit 0

case "$fp" in
  */"$CKDIR_NAME"/*-checkpoint.md) ;;
  *) exit 0 ;;
esac
[ -f "$fp" ] || exit 0

stamp="<!-- ckpt-session: ${sid} -->"
IFS= read -r first < "$fp" || first=""

# Already correct for this session, nothing to do.
[ "$first" = "$stamp" ] && exit 0

tmp=$(mktemp) || exit 0
case "$first" in
  "<!-- ckpt-session: "*"-->"*)
    # Replace a stale stamp (another session, or malformed) in place.
    { printf '%s\n' "$stamp"; tail -n +2 "$fp"; } > "$tmp"
    ;;
  *)
    # No stamp yet, prepend one above the heading.
    { printf '%s\n' "$stamp"; cat "$fp"; } > "$tmp"
    ;;
esac
cat "$tmp" > "$fp"
rm -f "$tmp"
exit 0
