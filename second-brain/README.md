<div align="center">
  <img src="misc/second-brain-icon.png" alt="Second Brain" width="200"/>

  # Second Brain

  ![Version](https://img.shields.io/badge/version-2.2.0-blue)
  ![License](https://img.shields.io/badge/license-Apache--2.0-green)
  ![Claude Code](https://img.shields.io/badge/Claude%20Code-Plugin-purple)
  ![Author](https://img.shields.io/badge/author-sxhmilyoyo-orange)
</div>

> **Give your AI a memory it deserves.**

Transform Claude from a brilliant goldfish into an elephant—with persistent knowledge, organized sessions, and compound learning across every conversation.

---

## Two Problems, One Plugin

### Problem 1: The Claude Code Session Management Problem

Claude Code sessions are a black hole. Work goes in, nothing comes out.

- **No organization**: Sessions pile up with no way to tag, group, or categorize related work
- **No discoverability**: "What did I work on last Tuesday?" requires scrolling through a flat list of cryptic session IDs
- **No continuity**: Design docs, implementation plans, and specs generated during sessions scatter across repos with no connection to the conversation that produced them
- **No metadata**: No duration, no summary, no connection between sessions that tackled the same task

You're generating hours of valuable engineering work every day—and losing it all to an unstructured void.

### Problem 2: The "Brilliant Goldfish" Problem

Your AI is a genius with no long-term memory.

- **The Amnesia Loop**: Claude forgets your architecture, decisions, and history the moment the session ends—forcing you to re-explain context every single time
- **The Productivity Tax**: Each new session starts from absolute zero. The pattern you discovered last week? Gone. The gotcha you debugged yesterday? Forgotten
- **No Learning**: Claude can't learn lessons across sessions, making you demonstrate the correct approach over and over

Every new session is like working with a brilliant goldfish—amazing capabilities, but zero memory of what you taught it yesterday.

### How They Connect

These problems feed each other. Without session management, there's nothing to learn from. Without memory, organized sessions sit unused. **Second Brain solves both—and connects them into a continuous learning loop.**

---

## The Solution: An Agentic Workflow

<div align="center">
  <img src="misc/workflow-diagram.png" alt="Workflow Diagram" width="700"/>
</div>

Second Brain works in three layers, each building on the last:

| Layer | What It Does | Components |
|-------|-------------|------------|
| **1. Capture** | Automatically organizes every session with rich metadata | Session hooks, `session.md`, `session-manager` |
| **2. Distill** | Transforms raw session data into actionable knowledge | `session-recap` |
| **3. Retrieve** | Surfaces relevant knowledge at the start of every new session | `knowledge-bank-lookup` |

**The loop**: You work → sessions are captured → knowledge is distilled → future sessions start smarter → you work better → repeat.

---

## Layer 1: Session Management

The foundation. Hooks into Claude Code's lifecycle to automatically capture, organize, and make sessions discoverable.

### How It Works

<div align="center">
  <img src="misc/session-management.png" alt="Session Management Architecture" width="700"/>
</div>

**Lifecycle Hooks:**
- **SessionStart** — Creates a `session.md` hub note with frontmatter metadata via atomic filesystem write. Injects the session docs path into Claude's context so working documents land in the right place
- **SessionResume** — Re-injects context when resuming a session
- **PreCompact** — Records compaction boundary (line count + timestamp) before context summarization
- **SessionEnd** — Records duration, session name, transcript source path, and auto-memory snapshot. Rebuilds `session.md` as a hub note linking to all artifacts

**What Gets Captured:**

```
_sessions/2026-03-06/{session-id}/
├── session.md              # Hub note: metadata + references to everything
├── docs/                   # Working documents (designs, plans, reviews, issues)
├── memory/                 # Auto-memory snapshot at session end
└── compaction-points.txt   # Segment boundaries (line counts + timestamps)
```

### Working Documents — No More Scattered Artifacts

Skills that follow Prompt-Driven Development — like [superpowers](https://github.com/obra/superpowers)' `brainstorming` and `writing-plans` — generate design docs, implementation plans, and specs. Without Second Brain, these land in each repo's `docs/plans/` and scatter across your workspace:

```
repo-a/docs/plans/2026-03-06-auth-redesign-design.md
repo-b/docs/plans/2026-03-05-caching-layer-plan.md
repo-c/docs/plans/2026-03-04-api-migration-design.md
```

With Second Brain, the SessionStart hook injects the session docs path into Claude's context. Any skill that writes working documents automatically lands them in the session folder:

```
_sessions/2026-03-06/{session-id}/docs/
├── 2026-03-06-auth-redesign-design.md
└── 2026-03-06-auth-redesign-plan.md
```

Every artifact is linked from `session.md`, searchable via `ccfind`, and traceable back to the session that created it.

### `session-manager` — Tag and Organize Sessions

Tag sessions while you work—no extra steps after the fact.

```
/session-manager
```

| Property | Purpose | Example |
|----------|---------|---------|
| `session_name` | The session's name, kept in step with `/rename` | `refactor-auth` |
| `project` | The knowledge-bank domain the work belongs to, or empty | `cc` |
| `tags` | Freeform categorization | `brainstorming`, `debugging`, `refactor-auth` |
| `summary` | One-line description | "Designed new auth flow for v2" |

The name and the domain are filled in when the session starts, so running the skill is usually about
tags and a summary. It never guesses a domain: an unmapped directory leaves `project` empty rather than
recording the directory's own name.

### `ccfind` — Find and Resume Any Session

Think [sesh](https://github.com/joshmedeski/sesh) for tmux sessions, but for Claude Code sessions. A shell + fzf tool that makes your AI sessions searchable, browsable, and instantly resumable.

<div align="center">
  <img src="misc/ccfind-terminal.png" alt="ccfind in terminal" width="700"/>
  <p><em>ccfind in a standalone terminal — fuzzy search across all sessions with live preview</em></p>
</div>

<div align="center">

<video src="https://github.com/user-attachments/assets/29b0e0d2-efef-4541-b18c-c950fdb71cb5" width="700" autoplay loop muted playsinline></video>
  <p><em>ccfind demo — search, filter, and resume sessions</em></p>

</div>

```bash
ccfind                  # Fuzzy search all sessions
ccfind --by-name        # Show only named sessions
ccfind --by-tag         # Browse by tag
ccfind --tags           # List all unique tags
```

**Keybindings (in fzf):**

| Key       | Action                                    |
|-----------|-------------------------------------------|
| `Enter`   | Resume session in new tmux tab             |
| `Ctrl-O`  | Open session folder in nvim                |
| `Ctrl-Y`  | Copy session folder path to clipboard      |
| `Ctrl-A`  | Switch to all sessions                     |
| `Ctrl-N`  | Switch to by-name mode (named only)        |
| `Ctrl-T`  | Switch to by-tag mode                      |

**tmux Integration:**

Just like sesh binds to a tmux key for instant session switching, ccfind integrates as a tmux popup:

<div align="center">
  <img src="misc/ccfind-tmux.png" alt="ccfind as tmux popup" width="700"/>
  <p><em>ccfind as a tmux popup (<code>prefix + F</code>) — search sessions without leaving your workflow</em></p>
</div>

<div align="center">

<video src="https://github.com/user-attachments/assets/3473ef55-a9d3-4dbd-a864-f131f0f85fa3" width="700" autoplay loop muted playsinline></video>
  <p><em>ccfind tmux popup demo — search and resume without leaving your workflow</em></p>

</div>

```bash
# Add to .zshrc
alias ccfind="<plugin-path>/tools/ccfind/ccfind.sh"

# Add to .tmux.conf — popup with prefix + F
bind-key "F" display-popup -E -w 80% -h 70% "<plugin-path>/tools/ccfind/ccfind.sh"
```

Where `<plugin-path>` is the plugin installation directory (e.g., `~/.claude/plugins/cache/sundayhao-plugins/second-brain/1.0.0`).

**Dependencies:** [fzf](https://github.com/junegunn/fzf), Claude Code CLI

---

## Layer 2: Knowledge Distillation — `session-recap`

Takes the raw session data that Layer 1 captured and distills it into actionable, cross-referenced knowledge.

- **Not chat logs** — distilled, structured knowledge documents
- **95% size reduction** with 100% knowledge retention (139 KB → 5 KB typical)
- Creates concepts, components, best practices, and process reflections
- Rich cross-referencing (10-15 WikiLinks) across knowledge categories

**Triggers**: "recap the session", "summarize the work", or after significant work

**Usage:**
```bash
# Recap the session you just left, in a session of its own:
<plugin-path>/hooks/scripts/recap_launcher.sh --manual /path/to/session-folder
```

Run that at a shell prompt and the recap takes over the pane you typed it in, returning you to the prompt
when it finishes. Run it from inside a Claude session and it opens a pane beside that one instead, since the
pane you are in is busy.

A recap runs in a **dedicated recap session**, not in whatever session you have open. That session's note
records which session it recapped, so it is never recapped in turn, and the recap can write the subject's
description without any doubt about which note is which.

### Automatic recap on session end

Set `auto_recap` and the plugin keeps track of which sessions still need one:

```bash
<plugin-path>/skills/common/setup_kb_path.sh --set auto_recap notify
```

| Value | What happens when a session ends |
|-------|----------------------------------|
| `off` (default) | Nothing. No property is written and no notice appears |
| `notify` | The session's note is stamped `recap_status: requested`, or `exempt` if the session was too small to hold knowledge. The next session you start shows what is waiting, with the command to run |
| `on` | The same, and the recap starts itself: it runs in the pane you just left, if that pane is back at its shell prompt, and otherwise beside it, as a split pane in the Herdr TUI, as a worker listed in the agents sidebar in the Herdr app, or as a tab of its own in Rex. Those three hosts only, and it needs the SessionEnd budget raised (see below); anywhere else it behaves as `notify` |

The notice is shown to **you**, not added to Claude's context, because it carries a command to run and
because a recap belongs in its own session rather than in the middle of your work. It lists recaps that
failed and recaps that are waiting, newest first, at most five, and never mentions a session that is done,
one that is exempt, or one that was never requested.

The status lives on the session's own note, next to everything else you already look at:

| Property | Holds |
|----------|-------|
| `recap_status` | `requested`, `running`, `done`, `failed`, `exempt`, or `deferred` |
| `recapped_at`, `recap_session` | When the recap finished, and which session did it |
| `recap_of` | On a recap session, the session it describes, or `group:<key>` for the recap session of a recap group |
| `recap_exempt` | On a session its launcher declared exempt from the automatic recap: who declared it, `launcher` |
| `recap_group` | On a session its launcher declared to belong to a recap group: the group's key |

Once a recap finishes it writes the subject's `project`, `tags` and `summary` as well, since by then it has
read the whole conversation. Nothing is ever deleted: a retry updates the documents from the first attempt
in place. To turn it all off again, `--set auto_recap off`; the properties already written are inert.

**A launcher can keep the sessions it starts out of the automatic recap.** A tool that starts sessions and
ends them itself, such as a dispatcher that types `/exit` into each ticket session once its ticket is closed,
usually keeps its own record of the work, and the end hook cannot tell its `/exit` from yours. Such a launcher
sets `SECOND_BRAIN_RECAP_EXEMPT=1` in the session's environment at launch: inline on the command, or through
`claude --settings '{"env":{"SECOND_BRAIN_RECAP_EXEMPT":"1"}}'` where the terminal host passes no
environment. The start hook records `recap_exempt: launcher` on the note, and every exit of that session
stamps `exempt` with the reason in `recap.log`, never `requested`, however much the session did; a recap you
make of it by hand is final. Like `recap_of`, the marker counts on a genuine startup only and the exit reads
the note, so a variable that leaked into a shell cannot exempt real work. To recap such a session anyway, run
`recap_launcher.sh --manual <folder>` ([ADR-0009](../docs/adr/0009-a-launcher-can-declare-its-delegate-exempt-from-the-automatic-recap.md)).

**A launcher can also defer the sessions it starts to one group recap.** Sessions that are slices of one piece
of work, such as the ticket sessions of one spec and the session that oversees them, are worth one recap read
together and not one recap each: a full recap takes about 43 minutes at the median, and a pattern across
sessions shows only to a recap that reads them all. Such a launcher sets `SECOND_BRAIN_RECAP_GROUP=<key>` in
each session's environment at launch, in the same two ways as the exemption; the key holds letters, digits,
`.`, `_` and `-`, at most 64 characters. The start hook records `recap_group` on the note, and every exit of
that session stamps `deferred` and starts nothing. A member too small to hold knowledge is `exempt` like any
session, and a note that carries both declarations is deferred, so a launcher can send both while an older
plugin may still be installed. The notice never lists a deferred session.

When the launcher says the group is complete, it calls one command, and calls it again until it exits 0:

```bash
~/.claude/plugins/config/second-brain/bin/recap-group <key> --complete-at <UTC time> [--label k=v]...
```

| Exit | Meaning |
|------|---------|
| 0 | Settled: no member waits and none is alive. The caller stops calling |
| 1 | In progress, or waiting for members that are still alive. The caller calls again later |
| 2 | Needs a person. The one line it prints says why. The caller keeps calling |

That path is stable: the start hook keeps it linked to the installed plugin copy. The command starts **one
recap session** for every member that has ended, with the labels it was given, which is what puts the session
in a tab of the launcher's choosing in the Herdr app. Code writes a short digest of each member, the recap
reads the digests and opens a transcript only where a digest shows trouble, and it writes one set of
documents for the group; each member's note still gets its own project, tags, summary and `done`. A member
still alive is waited for until an hour after `--complete-at`, then left for a later run, which updates the
group's documents in place. A recap that dies is started again by a later call, three times at most. A
member whose transcript is gone or cannot be read is marked `failed` with its reason and the group settles
without it; the start-of-session notice lists it like any failed recap, with the command to recap that one
session, and the group's daily log entry names every such member with its reason, since the notice reaches
only the fourteen newest date folders. The
command starts a session only where a terminal host can start one from outside a terminal, which today is the
Herdr app, and only under `auto_recap: on`. Anywhere else it exits 2 and prints the command to run by hand:
the same call with `--here`, which runs the recap in your own terminal. You can still recap one deferred
session alone with `recap_launcher.sh --manual <folder>`, and the group's recap then leaves it out
([ADR-0013](../docs/adr/0013-a-launcher-can-defer-its-delegates-recaps-to-one-group-recap.md)).

**To recap a session again**, clear its status and it will be requested at its next exit:

```bash
<plugin-path>/skills/common/recap_status.sh /path/to/session-folder clear --force
```

The status only moves forwards otherwise, which is deliberate: nothing automatic may un-request a subject,
so `requested`, `done` and `failed` are all dead ends to the end hook. Clearing is the way back, it needs
`--force` because it is a decision rather than a transition, and it is recorded in that session's
`recap.log` like everything else. For a recap that is stuck part-way, `... requested --force` re-stamps it
instead, which is what the start-of-session notice offers you.

**If you see `SessionEnd hook ... failed: Hook cancelled` on exit**, the hook ran out of time rather than
breaking. Claude Code gives *all* SessionEnd hooks 1.5 seconds together, and on a session with a large
transcript this one needs about 1.7. The note is normally written and stamped before the cancellation
lands, so the message is usually noise, but on a slower run the end time and transcript pointer can be
lost.

A plugin cannot raise that budget: timeouts on plugin-provided hooks are documented not to. You can, in
your own settings:

```json
// ~/.claude/settings.json
"env": { "CLAUDE_CODE_SESSIONEND_HOOKS_TIMEOUT_MS": "5000" }
```

Note that the budget is shared, so other plugins with SessionEnd hooks are drawing from it too, and
`auto_recap: off` does not avoid the problem: measured on a real session, the hook was already at 1.5 to
1.6 seconds with the recap work switched off entirely.

**`on` mode depends on that budget.** Starting the recap is the last thing the end hook does, after it has
written the note and stamped it, so a hook cancelled at its budget never reaches the launch. Nothing breaks
when that happens: the session stays `requested` and the next session's notice offers you the command. But
it does mean `on` only fires reliably once the budget is raised.

Once it fires, the recap runs **in the pane you just left**, which is normally sitting at its shell prompt
by then, and the pane takes the recap's name. If you have already started something else there it runs
beside it instead, so reuse never takes a pane out from under you: the Herdr TUI splits a pane for it, the
Herdr app, whose window is on another machine, starts it as a worker with no pane, listed in the window's
agents sidebar and opened in peek from there (`hc attach <terminal>` reaches it too), and
[Rex](https://www.superlogical.com/rex/docs) opens it in a tab of its own in the same Rex session, left in the
background so the tab in front stays in front, which closes itself when the recap ends. You can watch it,
interrupt it, or close the pane; closing it marks the subject `failed` so the notice picks it up rather than
leaving it looking like a recap still in flight. Once the recap is done and its session has sat idle for two
minutes, the session ends itself with `/exit`, so a finished recap stops holding memory; type anything in the
pane first and it stays yours. In the Herdr app and in Rex the box is read as plain text, so the recap session starts
with Claude Code's own prompt suggestions off and with the debrief plugin off for that session, since its
`go ahead` draft is ghost text too; any text left in the box keeps the session open.

---

## Layer 3: Context Retrieval — `knowledge-bank-lookup`

Closes the loop. When you start a new session, instantly retrieves relevant knowledge from everything that came before.

- **No manual searching** or documentation diving
- **69-94% context reduction** per lookup (varies by depth: Quick/Standard/Deep)
- **Reflections-first strategy** — learns from past mistakes before consulting documentation
- **WikiLink following** with DFS traversal for comprehensive knowledge discovery
- **Frontmatter filtering** — property-based document discovery

**Triggers**: Project mentions, investigation requests, or "how should I..."

**Usage:**
```bash
/knowledge-bank-lookup

# Or natural language:
"Look up the knowledge bank and tell me how to implement X"
"What's the pattern for Y in our codebase?"
```

---

## Who Is This For?

### For You — The Solo Developer

Stop re-explaining your codebase every session. Return to a project after weeks away and Claude already knows your architecture, your patterns, your decisions. Use `ccfind` to jump back to any past session in seconds.

> *"I keep telling Claude the same thing about our state management. Now I don't have to—the plugin captures it automatically. That's 2-3 hours per week back in my pocket."*

### For Your Team

Scale your senior engineer's brain to the whole team. When a junior asks "how should I structure this?", Claude doesn't give generic advice—it references the actual patterns your team uses, the gotchas you've learned, and why you made specific trade-offs.

> *"It's like having me in the room without me being in the room. New hires onboard in hours, not weeks."*

### For The Organization

Knowledge compounds instead of evaporating. Every session builds on the last. Every insight, every debugging war story, every architectural decision feeds back into the system. Your AI becomes as experienced as your most senior architect.

> *"We stopped working with goldfish and started building institutional intelligence."*

---

## The Knowledge Bank Philosophy

> **Knowledge Bank = BRAIN, not ARCHIVE**

Preserve what matters (workflows, edge cases, decisions), not every detail (investigation traces, all alternatives, verbose analysis).

- **Compound Learning**: Your AI literally gets smarter every day
- **Institutional Intelligence**: Stop working with goldfish, start building institutional intelligence

---

## Skills Reference

| Skill | Trigger Examples | Output |
|-------|------------------|--------|
| `session-recap` | "recap the session", significant work completion | Concepts, components, best practices, daily logs |
| `knowledge-bank-lookup` | Service mentions, "how should I..." | Structured insights with patterns, gotchas, recommendations |
| `session-manager` | "tag this session", "set project to" | Updated session.md frontmatter (tags, summary) |

---

## Prerequisites

- **Claude Code CLI** installed and configured
- **Bash shell** (macOS/Linux or WSL on Windows)
- A directory for your **knowledge bank** (where session data will be stored)
- **Obsidian** (required) for viewing the knowledge bank and session management
- **Obsidian CLI** (required) for `session-manager` skill (property:set, property:read)
  - Install from: https://help.obsidian.md/cli
- **Obsidian skills** (recommended) for proper Obsidian Flavored Markdown generation
  - Install from: https://github.com/kepano/obsidian-skills

---

## Installation

### Step 1: Add the Marketplace (one-time)

**Via Claude Code CLI:**
```bash
claude plugin marketplace add sxhmilyoyo/sundayhao-plugins
```

**Or via slash command (in Claude Code):**
```
/plugin marketplace add sxhmilyoyo/sundayhao-plugins
```

### Step 2: Install the Plugin

**Via Claude Code CLI:**
```bash
claude plugin install second-brain@sundayhao-plugins
```

**Or via slash command (in Claude Code):**
```
/plugin install second-brain@sundayhao-plugins
```

### Step 3: Configure Knowledge Bank Path

Create the config file at `~/.claude/plugins/config/second-brain/config.json`:

```bash
mkdir -p ~/.claude/plugins/config/second-brain
cat > ~/.claude/plugins/config/second-brain/config.json << 'EOF'
{
  "version": "1.0",
  "knowledge_bank_path": "/path/to/your/knowledge-bank"
}
EOF
```

Replace `/path/to/your/knowledge-bank` with your actual knowledge bank directory path.

**Then restart Claude Code.**

### Step 4: Map your directories to domains (optional)

A session's `project` is the knowledge-bank **domain** its work belongs to, one of the folders under
`projects/` in your bank. It is not the repository or directory the session ran in: those are tags.
Until a directory is mapped, sessions there record no project, which is the intended signal rather
than a directory name standing in for a domain.

```bash
# One directory tree
<plugin-path>/skills/common/setup_kb_path.sh --set-domain /path/to/service aax aax

# A whole family of sibling packages: a trailing * matches any deeper path
<plugin-path>/skills/common/setup_kb_path.sh --set-domain '/path/to/Service*' aax aax

# Review what is mapped
<plugin-path>/skills/common/setup_kb_path.sh --show
```

The third argument is optional default tags, used only as hints when the plugin asks Claude to
describe a new session. The longest matching prefix wins, so a specific subdirectory can override a
broader entry, and a domain that does not exist in your bank is refused rather than stored.

Use `--set <key> <value>` for any other single key. Both commands preserve every key they do not
touch, unlike `--configure`, which rewrites the path and timestamp.

### What the plugin fills in on its own

When a session starts, its note is seeded with what can be established mechanically: the name you gave
it with `-n` or `/rename`, the domain its directory maps to, and, for a fork or a delegated session,
the lineage and tags of the session it came from. Tags for an ordinary named session cannot be derived
from a name alone, so instead of guessing the plugin asks Claude to run the `session-manager` skill
once, early in the session. Nothing is asked twice: the request is recorded on the note.

To start a session that records who launched it:

```bash
<plugin-path>/skills/common/launch_delegate.sh review "Review the auth refactor on this branch"
```

Under the Herdr TUI this opens a pane and names the new session after its role and its launcher. In the
Herdr app it starts the delegate as an hc worker instead, a terminal with no pane that the window's agents
sidebar lists: an hc child of your own pane, with hc's notes on, so you hear when it blocks or ends, and its
prompt ends with hc's own reach line, `Report with hc send <your terminal> when done or stuck.`, so the
delegate reports back the same way ([ADR-0011](../docs/adr/0011-the-herdr-app-is-driven-through-hc.md)).
Elsewhere it prints the command to run. The delegate's note then carries `delegated_by`, so work can be
traced back to the request that caused it.

---

## Obsidian Integration

### Viewing the Knowledge Bank

The knowledge bank directory can be opened directly as an **Obsidian vault**:

1. Open Obsidian
2. Select "Open folder as vault"
3. Choose your knowledge bank directory

**Benefits:**
- **Graph View** — Visualize connections between concepts, components, and reflections
- **WikiLink Navigation** — Click `[[links]]` to jump between related documents
- **Full-text Search** — Find anything across your entire knowledge base
- **Backlinks** — See all documents that reference the current note

<div align="center">
  <img src="misc/obsidian-graph.png" alt="Obsidian Graph View" width="700"/>
  <p><em>Knowledge bank graph showing interconnected concepts and components</em></p>
</div>

### Obsidian Skills Integration

For optimal document generation, install the **[obsidian-skills](https://github.com/kepano/obsidian-skills)** plugin for Claude Code.

**Installation:**

```bash
# 1. Add the marketplace (one-time)
/plugin marketplace add kepano/obsidian-skills

# 2. Install the plugin
/plugin install obsidian-markdown@kepano/obsidian-skills
```

Or via Claude Code CLI:
```bash
claude plugin marketplace add kepano/obsidian-skills
claude plugin install obsidian-markdown@kepano/obsidian-skills
```

When creating knowledge bank documents, the skill is automatically invoked:
```
/obsidian:obsidian-markdown
```

This ensures proper Obsidian Flavored Markdown syntax:
- WikiLinks: `[[Note]]`, `[[Note#Heading]]`, `[[Note|Display]]`
- Callouts: `> [!note]`, `> [!warning]`, `> [!tip]`
- Properties (YAML frontmatter)
- Tags: `#tag`, `#nested/tag`
- Embeds: `![[Note]]`, `![[image.png]]`

---

## License

Apache-2.0
