# Glossary

Canonical vocabulary for the second-brain plugin. Code, docs and ADRs use these terms;
when a term here conflicts with usage elsewhere, this file wins and the other text is stale.

## Domain

A knowledge-bank filing area, one folder under `projects/` in the vault. The fixed set of
domains is the single source of truth every consumer validates against. A domain is an area
of work (`a2x`, `cc`), never a repository, directory or component — those are tags.

## Project (property)

The frontmatter property on a session note that names the [[#Domain]] the session's work
belongs to. Kept as `project` for continuity even though its value is a domain. Empty means
unresolved: visibly missing rather than quietly invented.

## Proposed domain

A domain that does not yet exist, derived by a recap from the session it is recapping, put
to a person for approval before anything is created or filed under it. Only a person's
approval turns a proposed domain into a [[#Domain]].

## Session folder

The knowledge-bank folder that belongs to one Claude Code session, filed by day under
`_sessions/` and named by the session id: a `/clear` keeps the same id and so the same folder;
a fork has its own. It holds the [[#Session note]], the [[#Docs path]] and the plugin's own
records of the session (compaction points, a copy of its memory, the recap's log and lock).

## Session note

The `session.md` at the root of a [[#Session folder]]: the session's frontmatter record (name,
[[#Project (property)]], tags, summary, lineage, recap status) and what the plugin reads a
session's metadata from; when it is lost, the hooks rebuild it from the transcript. "Note" alone,
in hook comments, means this file.

## Docs path

The `docs/` folder inside a [[#Session folder]], where the session writes its working documents
(designs, plans, reviews, SOPs and issues each in a subfolder of their own; handoffs and the rest
at its root).

## Session label

The hc label `second-brain.session` that a session's hooks keep on the terminal hosting it,
valued with that machine's absolute path to the [[#Session folder]]. Present while the session
runs, gone when it ends, so whatever shows the terminal can show its folder without guessing
from a working directory. Declared by the session itself, never detected.

## Subject

The session a recap is about: the one whose transcript is read and whose note receives the
description (`project`, `tags`, `summary`) and final `recap_status`.

## Recap session

A dedicated session, started by the launcher, that recaps exactly one [[#Subject]], a
batch of them, or one [[#Recap group]]. Registered by `recap_of` on its own note; never recapped itself. Ends itself
once its recap is done, unless a person has stepped in.

## Recap group

The sessions declared at launch to be recapped together as one piece of work, under one key.
Whatever launched them declares the group complete; nothing infers it.

## Group recap

The recap of a [[#Recap group]]: one set of documents distilled from all of its sessions
together, each of them a [[#Subject]] whose own note still receives its description and recap
status. Not a batch, which gives every subject a recap of its own.

## Deferred session

A session that belongs to a [[#Recap group]]: not recapped when it exits, recapped with its
group once the group is declared complete. Recorded as deferred, so it is never mistaken for
an exempt session or a missed one.

## Terminal host

The program that owns the terminal a session runs in, and that the plugin can ask to start a
session, type into one or watch one: the Herdr TUI, the Herdr app, Rex, or none. None is every
terminal the plugin cannot ask, tmux and a bare terminal among them. A [[#Recap session]] runs
where its terminal host puts it, in the pane a person just left or in a terminal of its own, and
ends itself only where the host can type into it. The Herdr TUI and the Herdr app are different
hosts, so "Herdr" alone names neither.

## Rex session

Rex's group of tabs, which Rex itself calls a session. Always qualified, because a session alone
is a Claude Code session. What Rex calls a window is a tab here, and what it calls a block is a
pane, the words the plugin uses on every [[#Terminal host]].

## Reflection

A backward-looking record of how a [[#Subject]]'s work went — what worked, what didn't,
what failed and why — written by a recap and filed in the knowledge bank for later pattern
mining. A reflection records; it never proposes. Suggesting a change to the environment is
a [[#Proposed improvement]], produced beside the reflection, not inside it.

## Proposed improvement

A change to the agent's environment — a tool, check, steering file or structure — derived
by a recap from evidence in the [[#Subject]]'s transcript and put to a person for approval
before anything is changed. It names a concrete target and carries a severity; only a
person's approval turns a proposed improvement into a change.

## Verification approach

A way of proving a claim about work on direct evidence, named by the question it answers and
carrying the method, the concrete command or tool, and the incidents it caught. The depth behind
it stays wherever the bank already records it: a best practice, a [[#Reflection]], a skill. The
approach is the one entry that points at all of them. "Validation" names the same thing and is
retired in favour of this term. The verify skill chooses one before a claim is made; a
[[#Decode]] explains, after the fact, which one was used.

## Decode

Re-explaining a stretch of agent work to the person supervising it, from zero: for a reader
who is new to the work and to the session. A decode is anchored in that session's own
evidence, and reads the background that the reader needs from its source. The wdym skill
performs decodes. A decode happens on request; the [[#Comprehension register]] applies to
every response without one.

## Agent output

What a [[#Decode]] explains: the agent's prose conclusions, the raw tool output it surfaced
(logs, diffs, traces, query results), and background-agent reports. Recap artifacts are not
agent output here; they have their own vocabulary above.

## Comprehension register

The stable calibration applied to every response a person receives — register, analogy
policy, native formats, daily-stack anchors — whether or not a [[#Decode]] was asked for.
Carried by the person's own always-on instructions, never by the plugin: it is about the
person, not the mechanism.

## Comprehension profile

The evolving, person-specific record a [[#Decode]] reads: known confusion clusters, the
question ladder as the person climbs it, and the inbox of [[#Confusion record]]s. The stable
calibration is the [[#Comprehension register]], kept beside it, not inside it. Lives in the
knowledge bank, never in the plugin — the mechanism is public, the person is not.

## Confusion record

A dated note that a particular output confused the person. Raw material a profile recompile
folds into the [[#Comprehension profile]]; it records, it never calibrates by itself.

## Interrogation ladder

The escalation a supervising person climbs when probing agent work: what changed → where
does it come from → what is it → why this way → prove it. A [[#Decode]] answers the rung
that the person asks. The last rung asks what verification already happened; choosing a
[[#Verification approach]] before the claim is the verify skill's job, not a decode's. The
person climbs the ladder; the agent delivers a [[#Debrief]].

## Debrief

The agent's end-of-task account that pre-answers the [[#Interrogation ladder]] in one go —
what changed, where it came from, new terms, why this shape, the proof — and closes with what
remains: the next steps, each held by someone, or "none". Compact when it closes a task
unasked, full when asked for (`wdym debrief`). Not a ladder: nobody climbs it.

## Promotion

Moving a session explanation into the knowledge bank as a concept doc, analogy preserved.
Always offered, never automatic.
