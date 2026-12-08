# Second Brain

A Claude Code plugin that records each coding session as a durable note in a knowledge bank, and files
the working documents produced during that session alongside it.

## Language

### Sessions

**Session**:
One conversation with Claude Code, identified by a session id that the harness assigns.
_Avoid_: chat, thread, run

**Session folder**:
The dated container holding one session's note and its working documents.
_Avoid_: session dir, cubby, bucket

**Session note**:
The record of a single session, carrying its identity, timing, project, name, tags and summary.
_Avoid_: session file, metadata file, frontmatter

**Project**:
The knowledge-bank domain a session's work belongs to, drawn from the fixed set of domains the bank
already files knowledge under. Not the repository, directory or component a session touched: those are
tags. Left unset when the work belongs to no established domain, so that an unrecognised one is
visibly missing rather than quietly invented.
_Avoid_: repo, package, workspace, component, folder name

**Registration**:
Creating a session's folder and note at the moment the session begins, so later stages have something
to update rather than invent.
_Avoid_: init, bootstrap, provisioning

**Description**:
The part of a session note that says what the work was about: its project, its tags and its summary.
Registration records what is visible at launch; the description records what the work turned out to
be, so it is written by a person while the session runs or filled once the conversation can be read
whole.
_Avoid_: session metadata, derived metadata, model-derived fields, tags and summary

**Terminal host**:
The program that owns the terminal a session runs in and that the plugin can ask to start a session, type
into one or watch one: the Herdr TUI, the Herdr app, Rex, or none. None is every terminal the plugin cannot
ask, tmux and a bare terminal among them. The Herdr TUI and the Herdr app are different hosts, so "Herdr"
alone names neither.
_Avoid_: multiplexer, terminal manager, Herdr (unqualified), tmux (as a host)

**Rex session**:
Rex's group of tabs, which Rex itself calls a session. Always qualified, because a session alone is a
Claude Code session.
_Avoid_: session (unqualified), Rex window (for a tab)

### Session lineage

**Fork session**:
A session whose conversation continues an existing one under a new session id. A fork is a real
session that deserves its own note, not an artifact to be discarded.
_Avoid_: duplicate session, copy, clone

**Parent session**:
The session a fork continues. Recorded on the fork so lineage can be followed in either direction.
_Avoid_: origin, source session, root

**Delegated session**:
A session that another session starts to carry out work on its behalf. It has its own id, transcript
and note, and its own conversation from the first prompt. Distinct from a fork, which continues a
conversation instead of starting one.
_Avoid_: sub session, child session, spawned session, background session

**Launching session**:
The session that started a delegated session. Named on the delegate, alongside its id, so work can be
traced back to the request that caused it. A launching session may also declare its delegate exempt from
the automatic recap.
_Avoid_: parent session, caller, owner, orchestrator, dispatcher

**Subagent**:
A helper the model runs inside a session, sharing that session's id and transcript. Not a session, so
it is never registered, never named and never recapped. What a delegated session is not.
_Avoid_: sub session, child session, delegated session

**Ghost folder**:
A folder registered for a session id that never became a conversation, recognised by a note nobody
ever updated and a transcript that never grew. Distinct from a fork, which does become a
conversation, and from a stub, which is created after the fact.
_Avoid_: phantom, orphan, empty session

**End stub**:
A session folder created only at session end, because no note was found to update. It carries an end
time but no start metadata, which is what makes it look like an empty duplicate of a real session. A
stub means registration was missed or the note was lost, never that the conversation was empty.
_Avoid_: empty duplicate, orphan folder

### Recording stages

**Resume**:
Continuing an existing session under its own id. Distinct from a fork, which mints a new id.
_Avoid_: reopen, restore, continue

**Compaction boundary**:
The point at which a session's conversation was summarised to reclaim context, recorded so the
session's history can be read in segments.
_Avoid_: compact point, checkpoint, truncation

### Recap

**Recap session**:
A session whose only purpose is to produce the recap of another session. It is a real session and ends
like any other, with `/exit`, which it types itself once its recap is done unless a person has stepped in; it
is never the session it describes.
_Avoid_: separate session, child session, recap child, background recap

**Recap**:
The knowledge-bank documents distilled from one subject session: its daily log, and any concepts,
components, practices and reflections drawn from it. A group recap distils one such set from a whole
recap group.
_Avoid_: summary, digest, write-up, session notes

**Subject session**:
The session a recap describes. It is the subject before, during and after the recap, and it never
produces its own recap.
_Avoid_: recapped session, target session, source session, original session, parent session

**Recap status**:
The recorded outcome of recapping a subject session, carried by the subject's own session note.
_Avoid_: recap marker, recap flag, done marker, sidecar

**Stalled recap**:
A recap whose status has stopped advancing without being marked failed: requested but never started,
or running far longer than a recap takes. A judgement made from elapsed time, not a stored state.
_Avoid_: stuck, hung, timed out, zombie, orphaned recap

**Exempt session**:
A session that is deliberately never recapped: a recap session itself, a session too small to carry
knowledge worth distilling, or a delegated session its launching session declared exempt. Exemption is
recorded, so an exempt session is never mistaken for a missed one.
_Avoid_: skipped session, trivial session, ignored session, noise

**Deferred session**:
A session declared at launch to belong to a recap group: it is not recapped when it exits, and is
recapped with its group once the group is declared complete. Deferral is recorded, so a deferred
session is never mistaken for an exempt one or a missed one.
_Avoid_: exempt session, postponed session, queued session, pending recap

**Recap group**:
The sessions declared at launch to be recapped together as one piece of work, under one key. Whatever
launched them declares the group complete; nothing infers it.
_Avoid_: batch, cohort, bundle, dispatch

**Group recap**:
The recap of a recap group: one set of documents distilled from all of its sessions together, while
each session's note still gets its own description and recap status. Distinct from a batch, which
gives every subject session a recap of its own.
_Avoid_: batch recap, dispatch recap, combined recap
