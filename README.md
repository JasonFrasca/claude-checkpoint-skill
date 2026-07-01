# Checkpoint: a durable, full-state resume file for Claude Code

A Claude Code [skill](https://code.claude.com/docs/en/skills) that keeps a complete, human-readable
work-in-progress checkpoint live in your project, so any session can be paused and resumed cold without
losing detail. No install, no plugin, no database. One markdown file you can read with your own eyes.

## The problem

Claude Code holds no persistent memory between sessions. Close the terminal, lose power, switch machines,
or let `claude --resume` prune after 30 days, and the in-flight work is gone. That hurts most where you can
least afford it: long multi-step tasks, remote or headless runs, and the gap between one work session and
the next.

The usual answer is "use `claude --resume`." But that resumes a *chat*, and the chat is the fragile thing.
If the chat is gone, the work is gone with it.

## How this is different

Native `/rewind`, memory plugins like claude-mem, and several other skills all address session continuity.
This skill makes three choices the others mostly don't.

| | This skill | Native `/rewind` | claude-mem | Other persistence skills |
|---|---|---|---|---|
| **Storage** | Plain markdown file in *your* repo | Local session store, prunes ~30 days | SQLite + AI-compressed observations | Local state files, varies |
| **Form** | Full state, uncompressed | Code + conversation snapshots | Compressed summaries injected on start | Usually summarized |
| **Trigger** | Claude judges a "significance line" | Every prompt, automatic | Every tool use, automatic | Mixed |
| **Install** | None, drop in a folder | Built in | `npx` install + hooks | Varies |
| **Survives machine loss** | Yes, if your folder is synced/committed | No | Only with its store | Varies |
| **You can read it** | Yes, it's a document | Not directly | Not directly | Sometimes |

1. **Full state, not a summary.** Most tools compress. This one doesn't. A compressed summary drops the one
   detail the resume needed. The checkpoint holds everything required to continue cold, in prose you can
   read and edit.
2. **A file, not a store.** The checkpoint is a markdown file in a directory *you* control and back up
   (git, Dropbox, iCloud). It survives a dead session, a power loss, and a new machine, because it never
   depended on the session in the first place.
3. **Reasoning-gated, not mechanical.** It doesn't log every keystroke. Claude runs a silent test, *if this
   session ended now, would I lose anything worth keeping?*, and writes only when the answer is yes. The
   signal stays high.

If you want automatic, compressed, install-and-forget memory, [claude-mem](https://github.com/thedotmack/claude-mem)
and the native [`/rewind`](https://code.claude.com/docs/en/checkpointing) checkpointing are excellent and
you should use them. This skill is for people who want the resume artifact to be a durable document they
own, can read, and can hand to a fresh session or a teammate with nothing lost.

## How it works

The skill runs in two modes, both writing the same file.

**Ambient (default).** Claude maintains the checkpoint on its own across the session. The first time the
work crosses the significance line (a decision made, a file created or substantially edited, a multi-step
task underway, analysis piling up that isn't saved), it creates `.checkpoints/<topic>-checkpoint.md` and
announces the path once. After that it refreshes each round the resumable state changes, touching only the
sections that moved, and drops a one-line `checkpoint ✅` marker into its reply so you see it happen without
asking.

**Explicit.** Say "checkpoint this," "pause here," "I'm rebooting," or "save where we are," and it forces a
full refresh on the spot.

The checkpoint holds six sections: Mission, Decisions made so far, Live artifacts and paths, Status, Open
items, and Next action. To resume, launch Claude from the project and say "resume `<topic>`." It reads the
file and continues from the Next action line. No `claude --resume` required.

### Reset mode and the token side benefit

When a live session grows long, muddy, or expensive, say "reset this chat" or "compress the context." The
skill refreshes the durable file, then emits a compact paste-back block (under ~400 words) rendered from
it. You paste that block as your next message to replace the bloated history and keep working. The full
record stays in the file the block names, one read away. That is also where the token savings come from:
you clear an expensive context window without losing the state, because the state was never in the window
to begin with.

## Install

Skills live in a `skills/` directory inside `.claude/`.

```bash
# Project-level (this repo only)
mkdir -p .claude/skills
cp -r checkpoint .claude/skills/

# Or user-level (all your projects)
mkdir -p ~/.claude/skills
cp -r checkpoint ~/.claude/skills/
```

That is the entire install. The skill loads automatically; its description tells Claude when to act. Set
your preferred checkpoint location once (default `.checkpoints/`) and make sure that folder is committed to
git or sits in a synced directory. That is what makes it durable.

## Usage

```
# It runs on its own once the work gets real. To drive it directly:
"checkpoint this"            -> force a full refresh now
"I'm rebooting"              -> refresh, then stop
"reset this chat"            -> refresh + emit a paste-back block to clear context
"resume <topic>"             -> read the checkpoint and continue from Next action
```

A checkpoint file looks like this:

```markdown
# Auth Refactor: Checkpoint

## Mission
Replace the session-cookie auth with JWT across the API and the web client.

## Decisions made so far
- 2026-06-10: tokens in httpOnly cookies, not localStorage (XSS).
- Refresh tokens rotate on every use.

## Live artifacts and paths
- src/auth/jwt.ts: new, token issue/verify (done)
- src/middleware/auth.ts: in progress, swapping cookie check for JWT

## Status
✓ token issue/verify written and unit-tested
→ middleware migration underway
✗ web client not started

## Open items
- Confirm refresh-token TTL (7d vs 30d).

## Next action
Finish src/middleware/auth.ts: replace readSessionCookie() with verifyJwt(),
then run the auth integration suite.
```

## Optional: a status-line indicator

Two ways to see the lifeline without asking for it.

The first is built into the skill: on any round it writes the checkpoint, Claude drops a one-line
`checkpoint ✅` marker into its reply, in the flow of the conversation, never a separate step.

The marker is model-driven, though, so a missed turn could read as a false "nothing saved." For an
always-on, deterministic signal, wire up the included `statusline.sh`. It shows **this session's**
checkpoint, newest first, as a timestamp:

```
my-project · Claude · ✓ ckpt auth-refactor 20260611-13:18:42
```

Green when this session has a checkpoint, dim `• no checkpoint` when it doesn't. It is session-scoped, not
newest-file-on-disk: each checkpoint file carries its owning session's id as its first line
(`<!-- ckpt-session: <id> -->`), and the status line shows only the one matching the session asking. So a
fresh or `/clear`-ed session shows nothing instead of a stale checkpoint from another session, and two
terminals running in parallel never bleed into each other. (`claude --resume` and `/compact` keep the same
id, so a resumed workstream keeps showing.)

For the stamp to get written, two things have to happen: Claude needs to know its own session id (it can't
see it on its own), and the stamp has to land on line 1 of the file. Two included scripts handle that.
`session-id.sh` is a `SessionStart` hook that injects the id into context. `checkpoint-stamp.sh` is a
`PostToolUse` hook that writes the stamp onto line 1 after every checkpoint write. Without it, stamping is
left to the model, which leads a markdown file with its heading and skips the stamp, so the status line can
read `• no checkpoint` even when a checkpoint exists. Wire up **all three** scripts in your settings
(`~/.claude/settings.json` for all projects, or `.claude/settings.json` for one):

```json
{
  "statusLine": {
    "type": "command",
    "command": "bash '/absolute/path/to/statusline.sh'",
    "padding": 0
  },
  "hooks": {
    "SessionStart": [
      {
        "hooks": [
          { "type": "command", "command": "bash '/absolute/path/to/session-id.sh'" }
        ]
      }
    ],
    "PostToolUse": [
      {
        "matcher": "Write|Edit",
        "hooks": [
          { "type": "command", "command": "bash '/absolute/path/to/checkpoint-stamp.sh'" }
        ]
      }
    ]
  }
}
```

Point every command at an absolute path, and keep the scripts somewhere backed up (your repo), not in
`~/.claude/` (unsynced). Restart Claude Code to load them. If your checkpoints live in a folder other than
`.checkpoints/`, edit `CKDIR_NAME` at the top of both `statusline.sh` and `checkpoint-stamp.sh` so they
match. All three scripts use `jq` if it's present and degrade quietly without it. The marker is the in-flow
signal; the status line is the always-on backstop.

If you only want the in-flow `checkpoint ✅` marker, skip all three scripts. The skill works without them.

## Design notes

**Why uncompressed?** The failure mode of every summary is dropping the load-bearing detail. The checkpoint
trades disk space (trivial) for completeness (the whole job).

**Why a file and not a database?** A file is portable, readable, diffable, and survives the death of the
process that wrote it. You can open it, edit it, and commit it. A store ties the record's life to the
tool's life.

**Why a standing instruction and not a hook?** Claude Code hooks run shell commands, not reasoning. A hook
can name a file; it can't fill it with the session's actual state. The contextual judgment, what matters
and what to write, has to be done by the model, so the skill is an instruction the model follows, not a
script that fires. (A `Stop`-hook nudge to refresh is a fine reinforcement, but it supplements the
instruction; it doesn't replace it.)

## License

MIT. See [LICENSE](LICENSE).

Built by Jason Frasca. I build AI capacity for small businesses at [Discernia](https://discernia.io) and
work on AI-first systems and education. If this is useful to you, a star helps others find it.
