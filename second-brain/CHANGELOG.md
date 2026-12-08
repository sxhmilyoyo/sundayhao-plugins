# Changelog - Second Brain Plugin

All notable changes to the second-brain plugin are documented in this file.
This covers plugin-level changes (hooks, tools, configuration, cross-cutting features).
For skill-specific changes, see the CHANGELOG.md in each skill's directory.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [2.28.0] - 2026-12-08

### Added
- **The automatic recap starts in Rex.** [Rex](https://www.superlogical.com/rex/docs) is the third terminal host,
  after the Herdr TUI and the Herdr app. A pane of Rex is named by `REX_BLOCK`, and the plugin admits it only in
  its full `block:` form. Before this, `terminal_host` answered `none` in Rex, so `auto_recap: on` left every
  subject `requested` for the notice. Now the end hook's recap runs by the rule of the other two hosts. If the pane
  you left is back at its shell prompt, the recap is typed into it with `rex send --submit`. Otherwise it opens in
  a tab of its own in the same Rex session. The tab is unfocused, has no shell and runs in the vault, and it closes
  itself when the recap ends. Free means a shell holds the pane's foreground and is the pane's root program, or
  runs under `login` alone as on macOS. A tab whose root is `claude`, or a shell started from the prompt, is busy.
  `recap_launcher.sh --manual` works in Rex too, so the notice's command does. Every `rex` call passes
  `--autostart=false`, so a Rex server that is down is logged as such and never started by a hook.
- **A recap in Rex ends itself.** The exit watcher runs the Herdr app's five steps through `rex`: the subject is
  `done`, the session's own state in `program_status` goes idle, a grace passes with no new turn, the prompt box
  read with `rex capture` is exactly empty, and then `/exit` goes in with `rex send --submit`. `rex capture` is
  plain text, so the Rex recap runs with Claude Code's suggestions and the debrief plugin off, as the app's does.
- Delegates and group recaps do not use Rex yet: from a pane of Rex they behave as from a terminal no host owns.
  The glossary names tmux under `none` rather than as a host, and adds "Rex session" for Rex's group of tabs.
- The hook regression suite clears every `REX_` variable, keeps a tripwire `rex` on PATH, and adds cases 62
  (placement in Rex) and 63 (the Rex exit watcher).

## [2.27.2] - 2026-12-07

### Fixed
- **The end hook starts no process for each memory or docs file.** The note lists every memory and docs file, and
  the loops that built those lists ran `basename` once for each file. A project with 533 memory files on a machine
  at load ~100, where one `basename` cost 41 ms, took the hook past the 5-second SessionEnd budget. Claude Code then
  cancelled it before it wrote the note: the exit printed `SessionEnd hook [...] failed: Hook cancelled`, and the
  note kept its old `ended_at`, `duration_seconds` and lists. The recap request was not affected, because the hook
  writes it first. The names are now cut with parameter expansion. Measured at load ~102 on a copy of a real
  session with 531 memory files, the hook went from cancelled at 5.1 s to done in 1.9 to 2.7 s (4 runs of each).
  Case 61 of the hook regression suite counts the processes an exit starts, so the guard does not depend on load.

## [2.27.1] - 2026-11-22

### Fixed
- **`wdym`: three wordings that could be read two ways, and one placeholder that did not render** (wdym 2.0.1). A
  follow-up still ends with a decision that the person set aside. A follow-up that asks about one phrase keeps the
  follow-up word limit. The sentence on a built example starts "When you build an example", so that it no longer
  reads as an order to build one. The placeholder of `as of <time>, not re-read` is in a code span. See
  `skills/wdym/CHANGELOG.md`.

## [2.27.0] - 2026-11-21

### Changed
- **`wdym` writes every decode from zero** (wdym 2.0.0). A decode used to assume that the person already held the
  names of the session's work. The skill now tells the agent to write for a new hire on the person's team. The
  answer gives the point first in everyday words and explains each name where it first appears. It gives the reason
  for the rule the point rests on, shows the whole table when the subject is one case of a rule set, and says what
  it means for the person. A decision that the person set aside to ask is put to them again after the answer. The
  agent reads what the answer needs from its source and cites it. The answer is sized to the ask, with a word limit
  for each kind of ask. Before it sends the answer, the agent re-reads it as that reader. The ladder stays for
  `wdym debrief` and no longer drives a decode. A claim carries one of four marks, a claim about a set is limited
  to the part that was read, and a status claim carries its read time. An ask from zero that names no other
  audience belongs to `wdym`, and so does a persona that the person takes on for themself (GLOSSARY.md: Decode,
  Interrogation ladder). See `skills/wdym/CHANGELOG.md`.

## [2.26.0] - 2026-11-11

### Added
- **A launcher can defer the sessions it starts to one group recap.** Since 2.20.0 a launcher that ends its own
  sessions could only declare them exempt, and the ticket dispatcher did, for every session it starts, its
  standing session included: on 2026-11-11, 451 notes carried `recap_exempt: launcher` and nothing automatic
  would ever recap one. The owner had wanted those recaps postponed, not dropped. A launcher now sets
  `SECOND_BRAIN_RECAP_GROUP=<key>` on each launch instead, or as well (ADR-0013; GLOSSARY.md: Recap group,
  Group recap, Deferred session). The key holds letters, digits, `.`, `_` and `-`, at most 64 characters;
  any other value is ignored. `session_start.sh` records `recap_group` on the note at a genuine startup, as
  it records `recap_exempt`. `session_end.sh` checks the group after `recap_of` and before `recap_exempt`,
  so a note with both declarations is deferred and a launcher can send both while an older plugin is still
  installed: at five assistant records the exit stamps `deferred`, with the reason in `recap.log`, and starts
  nothing, under `on` too; under five, or with no transcript, it stamps `exempt` like any session, and
  `deferred` at a later exit once the session has grown; `deferred`, `requested`, `running` and `failed` are
  left alone; a `done` member that grew by five records goes back to `deferred`, forced, with the growth in
  `recap.log`. `recap_status.sh` gains `deferred`, a sixth status, and four transitions: empty and `exempt`
  reach it, `running` leaves it (the claim), and `done` returns to it only with `--force`. The notice never
  lists a deferred session, a batch recap skips it, and `ccfind --not-recapped` leaves it out.
- **The group command, `recap-group <key> --complete-at <UTC time> [--label k=v]... [--here]`**
  (`hooks/scripts/recap_group.sh`). The launcher calls it when it declares the group complete and repeats the
  call until it exits 0. It is reached through one stable path,
  `~/.claude/plugins/config/second-brain/bin/recap-group`, a link that the start hook keeps pointing at the
  installed plugin copy at every genuine startup, so a caller in another package knows a path and three exit
  codes and nothing of the versioned install folder: 0 settled, 1 call again, 2 needs a person, with one
  line on stdout that says why. One call takes nine steps: it does nothing unless `auto_recap` is `on`;
  finds the members, every note whose `recap_group` equals the key, in every date folder (0.25 s for the
  scan on 3000 notes, 1.2 to 1.6 s for a whole call with 200 members); sorts them, alive meaning that Claude
  Code's session registry (`~/.claude/sessions/`) shows a live process for the session's id with the same pid
  and start, and a registry that cannot be read meaning alive; stamps a member that ended without its end
  hook `deferred` or `exempt` on the hook's behalf, with its transcript found from its cwd and id; answers 1
  while a run is in progress and 2 once it has been in progress over three hours; marks the members of a run
  that died `failed`; and, when members wait and none is alive, or an hour has passed since
  `--complete-at`, starts one run. It holds a lock per key while it decides, so two callers start one run.
- **The run**, the same script detached. It writes one digest per member under
  `~/.local/state/second-brain/groups/<key>/digests/`: a header, the output of `parse_transcript.sh all`,
  and the member's own Debrief blocks, which the new `parse_transcript.sh debriefs` prints. It claims and
  then fails, with its reason, a member whose transcript is missing or cannot be read, and leaves it out.
  From then on that member does not wait: no further run starts for it, the run that found it counts for
  nothing against the three, and with nothing else waiting and no member alive the command answers 0, with a
  line that says how many members failed that way. A member whose transcript can be read again waits again,
  and one that failed because its run died still waits. A transcript that is there and cannot be digested is
  a fault of the parser, not of the member: that member waits and its run counts. Every run writes
  `left-out.tsv`, the group's whole list of the members it has left out that way as it stands at that run,
  each with its name, folder and reason, and the manifest names the file: the start-of-session notice shows
  a failed recap only from the fourteen newest date folders and a group spans weeks, so the recap names
  these members in the group's daily log entry, and a later run rewrites the file and the line, which is how
  a member that was recapped after all drops out of both. A group whose every member is unreadable starts no
  session and writes no entry; the command's line and the group's `recap.log` are its record. The run claims
  the rest compare-and-set, and starts one recap session on the Herdr app's core with `hc run --bg --no-parent --name recap-<key>`, the
  vault as its folder and the labels the caller passed. The markers travel inline on that command, with
  `SECOND_BRAIN_RECAP_OF=group:<key>`, and so does the caller's PATH, because a program the core starts gets
  the core's environment, which on this host held no `claude` on 2026-11-11. It then waits for the session by
  its process, fails every member the session left `running`, counts a run that got no member done, and
  removes the terminal with `hc rm` when every member is done; a terminal with a member short of done stays
  for a person to read. Three runs in a row with no member done, and the command answers 2. The run leaves
  the caller's process group and session through `spawn_detached` before the call returns, because the
  first caller, the dispatcher's tick, kills that group when the call returns; without perl the command
  answers 2. It also answers 2, with the command to run by hand, in a Herdr TUI pane, where there is no
  `hc`, and from outside a terminal when the call names no label, which is how a tick on the TUI calls it.
  `--here` is that command: the same call, with the recap run in the caller's own terminal.
- **`recap_child.sh --group <key>` and `recap_exit_watch.sh --group <state folder>`** answer for every member
  of a run: the child claims nothing, records its process for the run to wait on, and fails each member still
  `running` on its way out; the watcher types `/exit` once every member is done. Both read the members once,
  so a later run of the same group does not change what they answer for.
- **The session-recap skill's group mode**, `/second-brain:session-recap --group <key>` (skill 3.7.0): the
  phases run once for the group, the recap reads digests and opens a transcript only where a digest shows
  trouble, every document carries `recap-group: <key>`, the daily log entry names the members the group has
  left out, and each member gets its own `done` call.
- A recap session of a group registers with `recap_of: group:<key>`: its note takes the domain the run
  recorded for the group, and an unnamed one is titled `recap-<key in lower case>`.

### Fixed
- **A recap or a delegate that runs as an hc worker finds `claude` again.** A program the Herdr app's core
  starts gets the core's environment, and since the core's restart of 2026-11-08, from a login whose PATH
  lacked claude's folder, its PATH on one host holds no claude: a worker printed "claude: NOT FOUND".
  `recap_launcher.sh`, where the pane it left is busy or gone, and `launch_delegate.sh`, under the Herdr
  app, now put their caller's PATH inline on the worker's command, ahead of the markers, as the group's run
  does; `launch_delegate.sh` also starts claude by the path that PATH gives, unresolved, so that a link to a
  launcher that picks the version to run is started as the link. A command typed into a free pane or
  printed for a person is unchanged: that shell has a PATH of its own. Regression cases 28, 49 (A1, A2) and
  51 (D1, D2b, D4, D5).
- The regression suite cleared the recap markers it inherits and not the other launch markers. Run from a
  delegated session it reported 519 passed and 2 failed against 521 and 0. It now clears the delegation
  markers, the exemption and the group as well.

### Notes
- Verified live once, on 2026-11-11, with hc 0.1.20 and Claude Code 2.1.322, on the commit before the last
  round of four small changes: one run recapped a group of three sessions, and a fourth member, ended with
  SIGKILL so that no end hook ran, was stamped on the hook's behalf and recapped by a catch-up run; each
  ended with the command's exit 0. On these versions `hc kill` runs the end hook, with reason `other`
  (ADR-0011 has the measurement). Changed after that probe, and covered by the suite and not by a live run:
  the wording of three log lines of the run, and the link check's title search (skill 3.7.0). Regression
  cases 52 to 59 (263 checks) run against fake notes, a fake session registry, a fake `/proc` and a fake `hc`:
  52 (18) the status and its four transitions, and the notice; 53 (34) the marker at a genuine startup only,
  the key rule, the stable path, and a group's recap session; 54 (34) each row of the exit table, with a
  launcher that only records, under `on`; 55 (7) the Debrief blocks; 56 (54) steps 1 to 8 of the command, a
  registry that cannot be read five ways, a pid since reused, a zombie; 57 (96) step 9 and the run: what stops
  a run, the `hc run` it makes, the digests, a member left short of done, a session that will not start, a
  taken name, a refused claim, three callers at once, `--here`, a member that ends late and its catch-up run,
  a call made as the tick makes it, stdin closed and its process group killed on return, which a run started
  with `&` does not survive, and a member that cannot be read (28 checks): claimed then failed, no further
  run, nothing counted against the three, the group settled with a line that counts it, the notice's reason
  and retry command run as printed, a transcript readable again, a parser that fails, which counts, and
  `left-out.tsv`: its rows, the three reasons, the whole list and not only the run's own members, the
  manifest's entry, and a member that drops out once a later run has recapped it; 58 (18) the child and the
  watcher for a group; 59 (2) ccfind's backlog. Eight more checks in cases 28, 49 and 51 cover the two older
  start paths, and case 60 (9) the link check's title search. Suite: 801 passed, 0 failed, bash 4.2.

## [2.25.1] - 2026-11-05

### Changed
- **The Files panel mod moved out of this plugin.** `tools/herdr-app/mods/session-folder/`, the Herdr app mod that
  2.24.0 added to show a session's folder from the `second-brain.session` label, now lives in the owner's dotfiles
  repository beside the other hand-made Herdr app mods, where one deploy script installs and checks them all. The
  copy here is removed rather than left to go stale. The label contract is unchanged: the hooks write it as
  ADR-0012 says and the mod reads it; ADR-0012 is amended to name the mod's new home. Nothing else changes.

## [2.25.0] - 2026-11-04

### Added
- **The automatic recap, the manual launcher, the recap's self-exit and the delegate launcher work in the
  Herdr app.** All four gated on the Herdr TUI alone (`HERDR_ENV=1`, a pane id, the `herdr` binary), and a
  Herdr app pane has none of those: it is an hc terminal, `HC_TERMINAL_ID` and the `hc` binary, with the app's
  window on another machine. In app panes `auto_recap: on` degraded to `notify` without a word (the first
  subject left `requested` that way, on 2026-11-02, has `launcher not under Herdr` in its `recap.log`), the
  manual launcher printed a command to paste, a finished recap session never ended itself, and a delegate was
  a pasted command. `terminal_host` (obsidian_helpers.sh) now names the host from the variables each one sets,
  the Herdr TUI first, then the Herdr app, else none, never from which binaries are installed, since this
  machine has both; the launcher, the child, the exit watcher and `launch_delegate.sh` branch on it (ADR-0011;
  GLOSSARY.md: Terminal host). Under the app the rule is the TUI's: the recap is typed into the pane you left
  with `hc send` when that pane's shell is free, which `hc get` shows as the foreground process being the
  pane's root shell (`hc_terminal_state`), and otherwise runs as an hc worker, a terminal with no pane that
  the window's agents sidebar lists, started with `hc run --bg --no-notify --outlive-parent --cwd <vault>` and
  retried once under a `-2` name when the name is taken. The exit watcher runs its five steps through hc: `hc
  wait` for the turn to end, repeated a poll later whenever `hc get` still shows the turn running, `hc get`
  polled through the grace, `hc read` for the box, which hc returns as plain text, so only a box that is
  exactly empty takes `/exit` (the pointer, alone or with the no-break space Claude Code draws after it), and
  `/exit` typed as key presses with `hc keys`, never `hc send`, which wraps what it pastes in hc's `<hc>` tag
  and hands the session a prompt (measured 2026-11-03), and never `hc kill`, after which the SessionEnd hook
  does not run. The app's recap session starts with Claude Code's own prompt suggestions off,
  `CLAUDE_CODE_ENABLE_PROMPT_SUGGESTION=false` on its command rather than the `promptSuggestionEnabled` key,
  because the variable wins over the key and on a third-party provider it is the only switch that turns
  suggestions on at all, and with the debrief plugin off for that session, a `--settings` that names that one
  plugin, because its `go ahead` draft is ghost text the variable does not reach; so the one text that still
  holds a box open there is a person's. A delegate under the app is an hc worker too, an hc child of the
  launching pane with hc's notes on, `--outlive-parent`, and hc's reach line appended to its prompt, `Report
  with hc send <parent> when done or stuck.` Without a host, `--auto` logs `no terminal host to open a session
  in` (was `not under Herdr`) and `--manual` names both hosts in its hint. Regression cases 49 (37 checks:
  reuse, worker, taken name, failed worker, manual inline, manual from a busy pane, gone terminal, refused
  hand-off), 50 (26: the five steps through a stub hc that draws the box as Claude Code does, text and ghost
  both keep the session, the menu's indented pointer is not the box, an early `hc wait` return is waited out,
  the child starts the watcher by hc terminal id, passes both switches, and signals no watcher that already
  left) and 51 (21: the delegate worker, its reach line, the retry, the hand-over on failure, the TUI and
  no-host paths unchanged); case 47 pins that the TUI child passes neither. Suite: 521 passed, 0 failed, bash
  4.2. Verified live from a Herdr app pane on the clouddesk with hc 0.1.16: the automatic launcher, run as the
  end hook runs it, typed a pending recap into a free shell terminal (`reusing terminal t43`); the manual
  launcher from a busy pane started worker t44 with notes off and outliving its parent; both recaps ran to
  `done`. A delegate reported `probe ok` back through `hc send` and ended on `/exit` typed as keys, its end
  hook run. The first live watchers left both done sessions open, which is how the box's empty form and the
  early `hc wait` return were found; after the fixes the watcher ended the done recap in t44 (`typing /exit
  into t44 as key presses: done, idle through the grace, prompt box empty`) and the recap session's note was
  stamped `ended_at`. On 2026-11-04 a real exit with `auto_recap: on` from shell terminal t4c stamped
  `requested`, and 6 s later the launcher typed the recap into t4c, `reusing terminal t4c`; that recap reached
  `done`, but the watcher left it open on the draft debrief had offered after the recap's first turn, which is
  why the recap now runs without debrief. The same real exit with this release's recap scripts, from t5r, ran
  the recap with debrief off: it reached `done` at 08:43:12, the watcher typed `/exit` into an empty box 147 s
  later, the child logged `exit status=done`, and the recap session's own end hook stamped it `exempt`.

### Fixed
- **A recap child no longer signals an exit watcher that has already left.** Since 2.21.0 (ADR-0010)
  `post_check` sent SIGTERM to the watcher's saved PID whenever a recap session ended, also when that watcher
  had left the session open hours before and been reaped. On the clouddesk the PID cursor wrapped all 32768
  PIDs within minutes, and 9729 of them named a live thread or process when measured; a thread's id signals
  its whole process. So the end of a long-open recap could terminate an unrelated process, such as another
  Claude session. The child now stops the watcher only while bash's job table lists it as running
  (`jobs -rp`). Regression check H10.

### Changed
- README, the session-recap and session-manager skills and ADR-0010 say "Herdr TUI" or "Herdr app" where
  they said "Herdr", since the two are different terminal hosts; GLOSSARY.md and CONTEXT.md define
  "Terminal host".

## [2.24.2] - 2026-11-03

### Fixed
- **The start hook's label lands on a busy clouddesk: the write runs in a detached job that retries.** Made
  inside the start hook, 2.24.1's write landed in one clouddesk start of four. A session start is that
  machine's busiest moment, with Claude Code's first render, a dozen MCP servers spawning and every plugin's
  start hooks, and hc stalled or missed the half-second bound. `label_hc_terminal`, at every start and resume,
  now hands the write to a background job the hook does not wait for. The job leaves the hook's process group
  through `spawn_detached`'s double fork, because Claude Code kills that group when it cancels a hook:
  measured on both machines, a plain `&` child and a `( … & )` child died at a 2 s hook timeout and the double
  fork lived, while a hook that exits normally leaves all three alone. Its stdin, stdout and stderr are
  `/dev/null`. It tries for up to about ten seconds, each attempt running the whole gate again with about two
  seconds to finish, since nothing waits on it, and a second's pause between; it stops as soon as the label is
  written or claude is gone. The removal at a real end stays synchronous, bounded at about half a second,
  because the gate needs claude alive and in front, which it is only while its end hook runs. Also fixed in
  the gate: on jq 1.6, the clouddesk's, a plain `jq -e` reads no input as a pass, so an `hc get` that answered
  nothing let the write through. The answer is now read with `jq -n` and `input`, which fails on no input.
  Verified in real session starts launched the way a Herdr tab launches them, with a copy of this tree whose
  label key was renamed: on the clouddesk, 5 consecutive starts of the final code at a load of 47 to 50, three
  of them at once, all labelled within 10 s and cleared at exit, and 2 on the Mac. Regression case 48 (24
  checks) now waits for the asynchronous write with a deadline and lets each check's jobs finish before the
  next; it covers a write that fails at first and lands on a retry, a start hook that returns at once while hc
  hangs, a job that gives up after its window with nothing left running, a nested claude refused on every
  attempt, and an empty answer from hc. Against the 2.24.1 helper it fails the retry checks.

## [2.24.1] - 2026-11-03

### Fixed
- **The Session label is set on the clouddesk again: the nested-session guard compares process groups, not
  pids.** 2.24.0 wrote the label only when hc's `foreground.pid` equalled `$CLAUDE_PID`, and on the clouddesk
  that is never true. Toolbox starts Claude Code as a shim that runs a wrapper that runs it, with no `exec` at
  any step, so hc reports the shim while `$CLAUDE_PID` is Claude Code, and every session there was refused: a
  clouddesk session's Files panel showed no Session section. hc's `foreground.pid` is the terminal's
  foreground process-group id, `tcgetpgrp`, which equals `ps -o tpgid=` on both machines. So
  `_hc_session_label` now reads `$CLAUDE_PID`'s group with `ps -o pgid=` and compares that, inside the same
  half-second bound, and refuses a `$CLAUDE_PID` that names no live process. A nested claude is still refused,
  because a Bash-tool command runs in a session of its own with no terminal, so nothing it starts is ever in a
  terminal's foreground group. A claude under a wrapper that stays in the foreground job, `recap_child.sh`'s
  included, is now labelled; the panel still shows a label only while the foreground program is named `claude`,
  so a session under a wrapper led by `bash` is labelled but not shown. Verified on the clouddesk against a real
  toolbox chain, with the shim, the wrapper and Claude Code all in the shim's group: the 2.24.0 helper refused
  Claude Code and the wrapper, and the fixed one refused a process in a group of its own, then set the label for
  Claude Code and removed it. On the Mac, a member of the foreground group that does not lead it is labelled by
  the fixed helper and refused by the 2.24.0 one, and a Bash-tool shell is refused. Regression case 48 (18
  checks) now runs on live processes: the suite itself, a member of its group that does not lead it, a process
  in a group of its own and an exited pid. Against the 2.24.0 helper it fails exactly the member check and the
  exited-pid check. The case also no longer starts a `( )` subshell, which bash under job control gives a group
  of its own, printing a setpgid complaint where that is not permitted.

## [2.24.0] - 2026-11-03

### Added
- **A session labels the hc terminal hosting it with its session folder.** A session's plans, reviews and
  handoffs land in its session folder, and nothing outside the session could say which folder that was:
  inferring it from a working directory is ambiguous, since six sessions shared one in three days. The
  session now declares it (ADR-0012) as the hc label `second-brain.session=<absolute session folder on that
  machine>`. `session_start.sh` sets it at every startup, `/clear` and fork, and `session_resume.sh` at every
  resume and compaction; `/clear` keeps the id and so sets the same value again. `session_end.sh` removes it
  in hc's `key=` form at a real end, right after the recap stamp and before the slow work: a stale label
  costs nothing when hc cannot reach a core, since the Herdr app, a client of that core, shows nothing
  either, while a lost recap request is the one silent failure that hook exists to prevent. The `clear` and
  `resume` reasons leave the label, and the SessionStart that follows each sets it again. The helpers,
  `label_hc_terminal` and `unlabel_hc_terminal`, sit beside `rename_terminal_window` in
  `skills/common/obsidian_helpers.sh`: they act only when `$HC_TERMINAL_ID` is set, find hc on `$PATH` or at
  `~/.local/bin/hc` (the clouddesk's non-interactive PATH lacks it), print nothing and never fail a hook.
  Only the session the terminal runs may touch its label: with `$CLAUDE_PID` set, the helpers write only
  when hc reports that pid as the terminal's foreground, so a nested `claude -p` run from a Bash tool, which
  inherits `$HC_TERMINAL_ID`, can neither relabel the host nor take its label away. A claude started by a
  wrapper that does not `exec` it, `recap_child.sh` among them, shows the wrapper in front and is not
  labelled. The check and the write together are bounded at about half a second, because a core that is down
  or restarting keeps hc waiting for seconds while it tries to start one and a hook that overruns its budget
  is cancelled. Measured, a label costs 8–17 ms on the clouddesk and 55–75 ms on the Mac.
  Verified against a scratch hc terminal with the real hooks: the label appeared at startup, survived an end
  for `/clear` and was gone after a real end, with only the JSON payload on stdout and nothing on stderr.
  Regression case 48 (16 checks), with an hc stub ahead of the suite's tripwire that answers `get` with a
  given foreground pid: a nested claude asks and then touches nothing, without `$CLAUDE_PID` the label is
  set ungated, without `$HC_TERMINAL_ID` no hook reaches hc at all, a hung hc holds neither hook for long and
  the recap stamp still lands, and the helpers survive a caller's `set -e` and `set -u`.
- **The Herdr app's Files panel shows that folder, as a mod of this plugin.** `tools/herdr-app/mods/session-folder/`
  is a clone of the app's shipped `files` mod, which Herdr restores on every start, so it cannot be edited in
  place. It reads the label off the focused pane's own terminal and nothing else (no label, no section), and
  trusts it only while claude is that terminal's foreground: a session that dies without its end hook leaves
  its label behind, and measured in the app, `program.agent` and `status` keep a dead agent's last report
  (still agent and idle 35 s after a SIGKILL left zsh in front) while `foreground` follows within a second.
  It shows the folder as a collapsible Session section above the Project tree, named from the note's
  `session_name`, else `<date> · <id8>`, with `docs/` open, and each section is drawn as soon as it is listed
  rather than after both and the project's git status. Files preview as before; a folder on another
  machine is listed and read on that machine, the one the terminal's address names; local folders are
  watched, one watch per folder however often focus moves, and remote ones refresh on the 10 s timer; a
  session folder that cannot be listed keeps its header and says "Session folder unavailable", and an opened
  subfolder that has gone is closed. Verified live in the app with labels set by hand: the section appeared
  0.39 s after a label was set and was gone 0.42 s after it was removed; a file written under `docs/`
  appeared within 0.6 s, twice in a row, which the 10 s timer cannot explain; a shell split beside the
  session hid the section and focusing back showed it; a clouddesk session's folder was listed under its
  name and its `session.md` previewed; and the same label showed the section for a running claude and
  nothing for the shell a SIGKILLed claude left behind. Install on the Mac, where the app runs:
  `cp -R tools/herdr-app/mods/session-folder ~/.config/herdr-app/mods/`, then
  `herdr-app check ~/.config/herdr-app/mods/session-folder`, then point a personal layout's `files` block at
  it, `"mod": "files"` to `"mod": "session-folder"` (the shipped `main` is replaced on every start, so clone
  it first: `herdr-app do layout.clone '{"name":"main","as":"<yours>"}'`). The tab bar's Files button targets
  the block id `files`, not the mod, so it keeps working. To roll back, point the block at `files` again and
  delete the folder.

## [2.22.0] - 2026-11-02

### Added
- **ccfind opens its pick in the Herdr app, and reports it from a space on another machine.** In a Herdr app
  pane, Enter and Ctrl-O printed `Not inside tmux or herdr; cannot open a new pane.` and exited 1:
  `open_alongside` knew only `$TMUX` and the herdr TUI's `HERDR_ENV=1`, and an app pane is an hc terminal with
  neither. A Herdr-app branch, taken when `$HC_TERMINAL_ID` is set and `herdr-app` is on `$PATH`, splits the
  pane `herdr-app status` reports as `focused_pane` (under ccfind's popup, the pane it covers), falls back to a
  new tab in the folder, and prints herdr-app's reason when that fails too. `herdr_app_argv` builds the new
  pane's command: `pane.split` takes no folder and runs it directly, so it changes into the folder itself,
  waits 0.2 s for the pane's size (without that, nvim kept drawing at the stale 40×120 in 1 of 4 runs; 0 of 16
  with it) and leaves a shell. A space on another machine has no `herdr-app` and no route back to the window,
  so a caller can set `CCFIND_REPORT=labels`: ccfind then opens nothing and leaves the pick on its own hc
  terminal as two labels, `ccfind.argv` (that same command, as JSON) and `ccfind.cwd` (its folder). An
  environment variable rather than a flag, because the picker's `^a`/`^n`/`^t`/`^r` binds re-exec the script
  through fzf's `become`. The Herdr app's ccfind popup uses it in clouddesk spaces: it reads the labels once
  ccfind exits and makes the split itself. Verified live on the clouddesk with the real fzf, bash 4.2 and hc:
  Enter, Ctrl-O and Esc leave the expected labels, or none, and the reported command, run there, changes into
  the folder and leaves a shell. Regression cases 40b (7 checks) and 40c (4). The suite's guard against the
  real Herdr now has tripwires for `herdr-app` and `hc` too, clears `$HC_TERMINAL_ID`, and reads the tripwire
  log again after the last case, since case 36 runs before the ccfind cases.

### Fixed
- **Enter and Ctrl-O no longer end ccfind silently with 141.** The picker took fzf's key line with
  `printf | head -1` under `set -euo pipefail`: `head` exits after one line, a `printf` still writing then dies
  of SIGPIPE, and `set -e` ended ccfind before anything opened, with nothing on screen. A race: on the clouddesk
  all three traced Enter presses died there, yet 2,000 quiet runs on either host never hit it. The key and the
  pick are now taken apart by parameter expansion, with no pipe. Regression case 42b makes the race certain
  with an answer longer than a pipe buffer; the old line fails it with 141.

## [2.21.0] - 2026-10-27

### Added
- **A recap session ends itself once its recap is done.** Recap sessions are interactive so a person can step
  in, and nothing ended one: a finished recap held about 2.5 GiB until its pane was closed, once for 66 hours,
  and on 2026-10-27 the host ran out of memory with 24 recap sessions open. `recap_child.sh` now starts
  `hooks/scripts/recap_exit_watch.sh` beside `claude`, behind the launcher's Herdr gate. Once the subject's
  note reads `done`, the session has finished its turn, two minutes pass with no new turn, and the prompt box
  is empty or holds only dim ghost text, the watcher types `/exit` through Herdr, the dispatcher's own end
  path; any check that fails leaves the session open, with the reason in `recap.log`. The box is read with
  its attributes, a port of the ticket dispatcher's own ghost-text check, because the debrief mod's `go ahead: ...` ghost and
  Claude's own suggestions read as typed text otherwise. `post_check` stops the watcher, and the pane prints
  one line when the session ends. Verified live in a Herdr pane with a real Claude session and a scratch
  subject: `/exit` typed at the end of the grace, the session gone about two seconds later. Regression case 47
  (26 checks), each refusal pinned by a deliberate break the suite catches; ADR-0010; README; CONTEXT.md and
  GLOSSARY.md *Recap session*.

## [2.20.0] - 2026-10-27

### Added
- **A launcher can declare the session it starts exempt from the automatic recap.** The ticket dispatcher
  ends each ticket session with `/exit` typed through Herdr, which reaches the end hook as
  `prompt_input_exit`, the same reason as the owner's own `/exit`, so with `auto_recap: on` every one of
  them was recapped in the pane it left: 29 of the 96 sessions registered on 2026-10-27, most of them
  ticket sessions whose work the dispatcher already records. A launcher now sets
  `SECOND_BRAIN_RECAP_EXEMPT=1` in the launched session's environment, inline on the command or through
  `claude --settings '{"env":{...}}'` where the terminal manager passes none; `session_start.sh` records
  `recap_exempt: launcher` on the note at a genuine startup, and `session_end.sh` stamps such a note
  `exempt`, with the reason in `recap.log`, at every exit: never `requested`, never promoted on growth,
  never re-requested after a hand recap. Global `auto_recap: off` still stamps nothing, and a hand recap
  stays `recap_launcher.sh --manual <folder>`. Verified end to end with a print-mode probe carrying the
  marker in `--settings`. Regression case 26d (15 checks); ADR-0009; CONTEXT.md's *Exempt session* and
  *Launching session*; README property table and section; the recap skill's triage table (3.6.3).

## [2.19.9] - 2026-10-19

### Fixed
- A subject marked `done` that kept working was never recapped again: the end hook read `done` and stamped nothing, so a session recapped once and run for five more days (fe3c98d2, 2026-10-13 to 18) left those days with no recap and nothing to say so. `recap_status.sh … done` now stamps `recap_assistant_records`, the transcript's assistant-record count at the recap, and `session_end.sh` moves a `done` note back to `requested` (forced past the transition table, with a `grew by N assistant records` line in `recap.log`) once the live count exceeds the stamp by the trivial band of five; a note without the stamp is left alone. Regression suite case 26c. The recap skill's status tables say so (proposal `2026-10-19-a-subject-marked-done-that-keeps-working-is-never-re-requested-so-five-days-of-the-dispatchers-work-have-no-recap`).

## [2.19.8] - 2026-10-19

### Changed
- **`wdym debrief` closes with next steps** (wdym 1.0.2): every pending item, one line each,
  naming who holds it — the person, the agent on the person's word, something in flight, or a
  blocker — or `none`. The compact debrief block a person's own instructions may add at the end
  of a turn carries the same rung, so the two stay one definition; GLOSSARY.md's Debrief entry
  says so.

## [2.19.7] - 2026-10-14

### Fixed
- **The recap's modified-files list named an option and cut paths as files.** 2.19.6's Bash
  write-target scan took the second `-e` of `sed -i -e … -e … file` as the file, because its pattern
  allowed one script before the file, and it listed `/tmp/x-$(date` for a target built from
  `LOG=/tmp/x-$(date +%s).log`, because the `VAR=value` scan ends a value at its first space. On the
  transcript that found it, 5 of the 66 entries in `Files modified via Bash` were not files. The
  `sed -i` pattern now takes any number of scripts, each after its own options, and a target that
  starts with `-` or holds a `$(` is dropped. Regression case 43e.

## [2.19.6] - 2026-10-13

### Fixed
- **The recap's modified-files list saw only `Edit` and `Write` calls.** Under auto mode the harness
  asks for file changes through Bash, so a six-file change made with `cat > … <<'EOF'` and
  `python3 - <<'EOF'` heredocs on a real transcript read `Files modified: 0` with an empty
  `=== Files Modified ===` section, and the recap recovered the list from the CR description by hand.
  `parse_transcript.sh files-mod` now also lists the files a Bash command writes, as `Bash: <path>`:
  redirect targets (`>` and `>>`, when they look like a path and hold no `<`, `>`, quote or `*`, so
  `>` inside an awk, sed or python script or a markdown blockquote in a heredoc body is skipped), `tee`
  targets, `sed -i` files, and `open(…, "w"|"a")` or `Path(…).write_text` in a python heredoc, with
  `$VAR` expanded from a `VAR=value` in the same command. `stats` counts them in `Files modified` and
  adds `Files modified via Bash: N`. On the transcript that found this: 20 files, where it read 0.
  Regression case 43d.

## [2.19.5] - 2026-10-11

### Fixed
- **The recap's transcript statistics counted lines instead of calls, never saw an `Agent`
  spawn, and missed most messages from other sessions.** `parse_transcript.sh stats` piped
  every record that held a Bash call through `wc -l`, so `Bash commands` counted pretty-printed
  lines: 2061 for 31 calls, 9591 for 135. `Subagents spawned` looked for a tool named `Task`;
  the tool is `Agent`, so it read 0 for every recap that had sub-agents. `Inbound session
  messages` matched only the `isMeta` cross-session envelope, while agent-team reports arrive
  as plain user records holding one or more `<teammate-message>` blocks (eight in one record on
  a real transcript), a peer message or a subagent hand-back that arrives while the session is
  busy is a `queued_command` attachment, and a hand-back delivered to an idle session is an
  `isMeta` record that begins "Another Claude session sent a message:" around an
  `<agent-message>` frame. And with no insight block, `all` exited 1 under `set -e` from the
  trailing `grep -v`. The two counts now count `tool_use` blocks (`Agent` or `Task`), the
  inbound line counts all five envelopes with teammate messages per block, the Subagent
  Invocations listing names `Agent` calls as well, and `all` exits 0. Regression case 43b.
- **The recap gate died on an apostrophe in a `--docs` or `--proposals` path.**
  `verify_session_recap.sh` trimmed each entry with `xargs`, which reads a single quote as the
  start of a quoted string and exits 1; under `set -e` the gate ended in section 3 or 4 with no
  verdict line, which a recap reads as a failed gate rather than a tool fault. 18 documents in
  a real vault carry an apostrophe. `xargs` also collapsed a double space inside a name. Both
  trims are parameter expansions now. Regression case 46.
- **The recap's "Errors & Failures" section listed words, not failures.** It grepped every
  tool result for error, fail or exception, so on a long session quoted ticket text filled its
  30 lines while the 6 results with `is_error: true` (four reads of a missing file, a check that
  exited 1 after printing "syntax ok", a Write refused as modified since read) never appeared.
  It now lists the results whose `is_error` is true, whitespace collapsed, 200 characters each.
  Regression case 43c.

## [2.19.4] - 2026-10-11

### Fixed
- **Every session was recorded as a fork of whichever session the recap notice listed last.**
  `transcript_forked_from` took a session id from any `_sessions/<date>/<id>` path inside an
  attachment record that mentioned the registration marker. Claude Code stores the start hook's
  whole stdout as one such record, and that stdout carries the recap notice beside the marker, so
  the notice's last entry (the oldest pending recap) became `forked_from` for every session started
  while it was listed: 34 notes named `ccfind-session-finder`, 33 before them named
  `dtf_adsp_forecasting-onboard`, 116 in all across a real vault, against one genuine fork. Each
  also inherited that stranger's tags and domain at registration, and a genuine fork was credited
  to the notice entry instead of its parent. The id is now read only from the marker's own path,
  which ends at the JSON-escaped newline. The hook-regression suite gains 14b, which registers a
  session whose own record carries a notice line and asserts no lineage, no inherited tags, and a
  fork with a notice still naming its parent. Notes already carrying the wrong lineage are not
  rewritten by this fix.

## [2.19.3] - 2026-10-10

### Fixed
- **`wdym` sourced its common script by a cwd-relative path** (wdym 1.0.1). Step 0 ran
  `source skills/common/get_kb_path.sh`, which resolves only when the shell happens to sit at
  the plugin root; the three decodes that reached the profile did so because the model worked
  around it. It now sources `${CLAUDE_PLUGIN_ROOT}/skills/common/get_kb_path.sh`, the path the
  hooks already use. `knowledge-bank-lookup` documents the same relative idiom and is left as is.
  Step 0 also now describes the profile as carrying the calibration not already in the person's
  always-on instructions, so a CLAUDE.md that carries the register is the expected shape.

## [2.19.2] - 2026-10-07

### Fixed
- **A resumed session's later exits refresh its memory snapshot instead of nesting it.**
  `session_end.sh` copied the project memory with `cp -r <memory> <folder>/memory`. On every exit
  after the first, `memory/` already exists, so `cp` put the fresh snapshot *inside* it as
  `memory/memory/`. The note's Memory Snapshot section is rebuilt from the top-level files, so it
  kept linking the first exit's copies while the current ones sat unlinked, and a recap reading
  those links read stale memory. Seven session folders in a real vault were found nested. The hook
  now copies the directory's contents (`cp -r <memory>/. <folder>/memory/`), which refreshes changed
  memories and adds new ones; memories deleted at the source stay, as ADR-0001 asks. Folders that
  are already nested are left for a person to flatten. Regression case 44.
- **The recap's transcript parser shows every prompt and every message from other sessions**
  (session-recap 3.6.2). Regression case 43.
- **Renames and durations work on Linux, and the suite runs clean there.** Two BSD-only commands
  were left after the earlier portability pass, both with stderr discarded, so on GNU they failed
  without a trace:
  - **`tail -r`.** Three reverse scans for the latest `/rename` used it: session-manager's
    `read_custom_title` sync, the lost-note rebuild in `rebuild_session_md`, and the end hook. On
    Linux each came back empty, so a renamed session kept its old name. A new `reverse_lines`
    helper uses `tac` where it exists and falls back to `tail -r` on macOS, which has no `tac`.
  - **`date -j -f`.** The end hook computed `duration_seconds` with it, so no note on Linux ever
    got a duration: 0 of 80 in a real vault. It now branches on `$OSTYPE`, as `recap_child.sh`
    already does, and parses with `date -u -d` on GNU.

  Fixing the suite showed these were the "single `session_name`/`summary` preservation cluster"
  that the 2.16.2 portability entry left at 4 Linux failures. Two fixtures used macOS
  `sed -i ''`, which GNU reads as an empty script plus a filename, so they were never applied.
  Two paths were a hardcoded `/private/tmp`, which doesn't exist on Linux. The suite now resolves
  the real temp directory once (`cd /tmp && pwd -P`). That revived two checks that had passed
  vacuously: "no rendezvous key written" (a `find` in a missing directory) and section 15's
  `forked_from_name` backfill (a blanking the broken `sed` never did). It also made the fixture
  cleanup work. Regression case 45 covers the latest rename and a recorded duration. On Linux:
  318 passed, 0 failed, the suite's first clean run there.

## [2.19.1] - 2026-10-07

### Fixed
- **WikiLink validation resolves aliased, anchored, and path targets** (session-recap 3.6.1).
  `validate_cross_references.sh` kept a link's whole inner text, so `[[Target|alias]]`,
  `[[Target#Heading]]`, and vault-relative paths like `[[_sessions/.../session]]` were all
  reported broken — resolution searched for a file literally named `Target|alias.md`, and the
  basename-only `find -name` could never match a path. Targets are now stripped at the first
  `|` or `#` (the same sed knowledge-bank-lookup's `wikilink-utils.sh` uses), same-note anchors
  (`[[#Heading]]`) are skipped, and path-style targets resolve via a direct
  `$KB_PATH/<target>.md` check. Also fixes `verify_session_recap.sh`'s daily-log WikiLink gate,
  which grepped the validator's output for `NOT FOUND` — a string it never prints — and so
  passed unconditionally; it now matches the actual `File not found` marker.

## [2.19.0] - 2026-10-06

### Added
- **A recap proposes environment improvements, ratified by a person** (session-recap 3.6.0,
  ADR-0008). The new Phase 2.7 scan walks the subject's transcript against seven use-when
  categories (adapted from mattpocock's `retro` skill) and files each finding as a pending
  proposal in `{KB}/_proposals/` — severity, concrete target, mechanical-or-judgment
  classification, evidence. Nothing new prompts: an improvement never blocks the recap, so the
  one sanctioned prompt remains the Phase 2.6 domain proposal. The start-of-session notice now
  counts the queue ("N proposed improvements pending — review {KB}/_proposals/"), independent of
  `auto_recap` since manual recaps write proposals too, so the queue cannot go write-only.
  Reflections lose their improvement-prose half and become pure records (GLOSSARY: Reflection,
  Proposed improvement); a validation technique that is knowledge rather than a mechanizable
  check routes to a best-practice doc instead.

## [2.18.0] - 2026-10-06

### Added
- **New skill: `wdym`** ("what do you mean") — an on-demand decoder for agent output. Fires on
  self-directed comprehension or verification asks with no named audience ("wdym", "I don't
  follow", "how did you verify", "prove it") and re-explains the session's own work — prose
  conclusions, raw tool output, subagent reports — grounded in session evidence with explicit
  verified-vs-inferred marking. Calibrates from a personal comprehension profile at
  `$KB_PATH/rules/comprehension-profile.md` (generic engineer-peer defaults without one),
  escalates 80%-STE prose → diagram → interactive HTML (Karpathy's 2026-10-02 format ladder,
  rungs 1–3), answers the questioner's interrogation ladder ending at "prove it", appends dated
  confusion records to the profile's Inbox, offers promotion of landed explanations to
  knowledge-bank concept docs, and provides a `wdym debrief` end-of-task mode. Composes with
  eli5 (named audiences) and show-me (visual grammar); modifies neither. See
  `skills/wdym/CHANGELOG.md`.

## [2.17.0] - 2026-10-06

### Added
- **A recap can propose a new knowledge-bank domain** when the session's knowledge fits no existing
  one, and create it on the user's approval (session-recap 3.5.0, ADR-0007). The proposal is the
  skill's one sanctioned prompt, asked in the recap's own pane after planning, when the evidence —
  which docs need a home, why each near-miss domain is wrong — is concrete. Approval runs the new
  `skills/common/create_domain.sh`: slug-validated folder under `projects/`, then the
  `project_domains` map entry delegated to `setup_kb_path.sh --set-domain`, which stays the one
  writer of the map. Naming an existing domain files there instead; "no project" completes the
  recap `done`, deliberately domainless, recorded as `proposal=`/`decision=` lines in `recap.log` —
  instead of a `failed` that nags forever. Sessions with nothing to propose keep the old failure
  path and its notice reason.

## [2.16.5] - 2026-09-21

### Fixed
- **`Ctrl-O` in the ccfind popup opened nvim in another tab, some of the time.** The action resolved
  which pane to split by scraping `herdr api snapshot` for `focused_pane_id`, and a real snapshot is a
  single line carrying one `focused_pane_id` **per layout** as well as the session's own. The pattern
  opened with a greedy `.*`, which on one line matches the **last** of them: the remembered focus of
  whichever tab sorts last in the array, not the tab in front. `pane split --pane X` puts the new pane
  in X's tab, so the editor opened wherever that pane happened to live.

  Which is also the whole of "some of the time". When the front tab *is* the last layout the two
  values coincide and the action is right by luck — so it is right with one tab, right in the last
  tab, and right in every demo. A captured snapshot with a second tab present made it deterministic:
  the session's focus was `w1:p1B` in tab `w1:tD`, the last layout's was `w1:p1J` in tab `w1:tE`, and
  the scrape returned `w1:p1J`.

  Only the popup launcher was affected, which is why the keybinding was the only way to see it. With
  `HERDR_PANE_ID` set — ccfind run from an ordinary pane — the snapshot is never consulted at all and
  the caller's own pane is split. A popup has that identity deliberately removed, so it is the one
  caller that has to ask.

  The target now comes from `herdr pane current`, which answers with a single pane and therefore a
  single `pane_id`: there is nothing to order and nothing to pick wrongly. Asking a purpose-built
  question rather than parsing a document that happens to contain the answer several times.

  Worth recording why case 40 passed throughout. Its `api snapshot` stub answered with one
  `focused_pane_id` and an empty pane list — a shape the real server never sends — so the fixture
  could not express the bug, and a test asserting the popup splits "the focused pane" was really
  asserting it splits the only pane on offer. Case 42 models a captured snapshot instead: session
  focus, per-layout focus after it, and a last layout pointing elsewhere. It answers both `pane
  current` and `api snapshot` truthfully, so it asserts which pane was split rather than which call
  was used to choose it, and it fails on the old code either way. Case 40 is updated to the new
  mechanism, since its stub and one assertion encoded the old one.

  Left alone deliberately: the sibling scrape that reads the new pane's id out of the `pane split`
  reply. It is the same shape, but that reply carries exactly one `pane_id`, and its failure mode is
  an empty id and the explicit refusal below it rather than a plausible wrong pane. `recap_launcher.sh`
  never had either problem — it reads `.result.pane.pane_id` with `jq`, and it always runs in a pane
  with an identity.

## [2.16.4] - 2026-09-21

### Fixed
- **`ccfind`'s popup died 35ms after opening, so `prefix+shift+c` read as a dead keybinding.** The
  keybinding fired, Herdr spawned the popup pane, and the pane exited with status 141 before anything
  rendered — measured from the server log, 4ms from keypress to `pane.spawn.start` and 35ms from there
  to `pane.exit`. Nothing was ever on screen long enough to read, which is why the tool looked
  unbound rather than broken.

  The cause is the fact 2.16.1 already recorded for the `herdr` binary, one call earlier and left
  unapplied to the rest: Herdr runs a keybinding's command **directly, not through a login shell**, so
  `$PATH` is not the one `~/.zshrc` builds. `fzf` lives in `~/.local/bin` on the clouddesk and under
  Homebrew's prefix on the Mac, and a popup inherits neither. The server this was found on ran with
  `PATH=~/.aim/mcp-servers:~/.cargo/bin:/usr/local/bin:/usr/bin` — no `~/.local/bin` — and that PATH
  is not incidental: a Herdr server started locally inherits a login shell's PATH, while one started
  over SSH by `herdr --remote` gets the non-interactive one. The remote attach is what makes the
  minimal PATH the normal case here.

  Nor did the miss fail cleanly. The picker is the read end of `get_sessions | fzf`, so a 127 there
  breaks the pipe, the write end takes SIGPIPE, and `pipefail` reports 141 while the `command not
  found` line goes to a popup that has already closed. `--by-tag` was quieter still: its tag picker's
  `|| exit 0` swallowed the failure into a clean exit 0. `fzf` is now resolved the way the plugin
  already resolves binaries off a minimal PATH — `command -v`, then `$CCFIND_FZF` as the escape hatch
  `$HERDR_BIN_PATH` is for `herdr`, then the directories fzf installs into on either host — and its
  directory is prepended to `PATH` rather than kept in a variable, because the picker's own `^a`/`^n`/
  `^t` binds re-exec this script through fzf's `become` and a child inherits `PATH`, not a local. When
  fzf genuinely cannot be found the message now names what was tried and, under a popup, holds the
  screen until a key is pressed, so the next missing dependency is legible instead of a 35ms flash.
  `--tags` and `--refresh` still need no fzf at all; resolution is per interactive mode, not up front.

  Only `fzf` was exposed. `parse_sessions.sh` needs `awk`, `date`, `find` and `sort` and `preview.sh`
  needs `cat`, all of which a minimal PATH has, and `nvim`/`claude` are reached through
  `herdr pane run` or `tmux new-window`, which go via a shell. Case 41 covers the popup PATH, the
  second picker `--by-tag` opens, the non-interactive modes, a hit at a later candidate than the first
  (the Mac's layout, and the only row that exercises the search past a miss), and the unusable-binary
  message. Its fzf stub drains stdin because the real one does: a reader that exits without draining
  hands SIGPIPE back to `get_sessions` and manufactures the very 141 the case asserts the absence of.

### Note
- **Which host runs the popup depends on how you reached the remote session, and only one of the two
  ways runs it at all.** Established against Herdr 0.9.1, because it decides whose `config.toml`
  supplies the binding and therefore which checkout path has to be in it:

  *Saved SSH machine* (`herdr machine add`, the machine's spaces shown in a local TUI) — the binding
  fires, and the popup is created on the **machine's** server and resolved from the **machine's own
  config**. So the clouddesk's `[[keys.command]]` block, pointing at the clouddesk checkout, is the
  one that runs, and nothing needs to change on the client. Confirmed live: with a machine's pane
  focused, `prefix+shift+c` spawned a popup on the remote server, not the local one. This is also why
  the bug above was the whole bug — that popup is spawned by a server started over SSH, which is
  precisely the one without `fzf` on its PATH.

  *`herdr --remote`* — different, and worth knowing before reaching for it as a workaround. It
  defaults to `--remote-keybindings local`, and in that mode the client's table carries **only
  built-in actions**: every `[[keys.command]]` binding is dropped, from both hosts' configs. Verified
  against Herdr's own `prefix+?` overlay, where filtering for `scratch` and `viewer` both return "no
  matching keybinds", and by a marker binding in the client's config that never fired. `fzf` aside,
  `--remote-keybindings server` is what restores them there.

## [2.16.3] - 2026-09-18

### Fixed
- **The regression suite reported 8 false failures when run from inside a recap session.** 266 passed /
  12 failed, against 274 / 4 from an ordinary shell — and it said nothing about why, so the difference
  read as twelve real defects. The recap launcher exports `SECOND_BRAIN_RECAP_OF` (plus `_PLUGIN_ROOT`,
  `_RECAP_NAME`, `_PARENT_PID`) into the pane it starts and every child inherits them. `RECAP_OF` alone
  marks the process as a recap, so the end hook stamps `exempt` where the tests expect `requested` — the
  whole 5-case exempt cluster — and the notice and launcher assertions follow from it. Bisected by
  restoring one variable at a time: all four cleared gives 274/4, `RECAP_OF` alone restored gives back
  all 12, and the other three are innocent. Now unset at the top of the suite, alongside the Herdr
  variables and for the same reason; cases that want the marker pass it per invocation through `env`, so
  nothing is taken away from them.

  Worth recording that ADR-0003 exists precisely because this marker must be read from the persisted note
  and never from the inherited environment. The suite that guards that decision was itself caught by the
  hazard the decision is about. The header now also states that the suite is not re-entrant, since fixed
  fixture ids mean two concurrent copies corrupt each other.

## [2.16.2] - 2026-09-18

### Fixed
- **Four more `stat -f` sites were BSD-only, in the same way `ccfind` was in 2.16.1.** Chaining the two
  `stat` forms with `||` relies on the wrong-platform binary failing silently, and GNU does the opposite:
  `-f` means `--file-system`, so it prints a filesystem block on **stdout** and exits 1, and the fallback
  appends the real value to that block. All four are now branched on `$OSTYPE`, and the comments that
  predicted the right symptom from the wrong mechanism ("every mtime read as 0" — it does not read as 0,
  it reads as six lines of filesystem statistics) are corrected.

  *Lock staleness never fired* (`skills/common/obsidian_helpers.sh`). `[ "$mtime" -gt 0 ]` on the block
  errored with "integer expression expected" and read false, so the staleness branch was skipped
  entirely. One leaked lock refused every recap of that session forever — the exact failure the code
  comment above it warned about.

  *Session age was empty* (`hooks/scripts/session_start.sh`). The arithmetic errored and left `age` unset,
  so no staleness threshold below it could ever fire.

  *The transcript-settling wait exited after six seconds* (`hooks/scripts/recap_child.sh`). This site had
  no GNU form at all. The loop compares sizes as strings, so it saw the identical filesystem block on
  every pass, `same` reached its limit on the sixth iteration, and the wait returned regardless of whether
  the transcript was still being written. The GNU spelling of `-f %z` is `-c %s`.

  *`started_at` was blank and a rebuilt session was filed under today* (`skills/common/obsidian_helpers.sh`).
  `stat -f '%B'` is a BSD birth time; on GNU it produced the filesystem block, which is **non-empty**, so
  the `[ -n "$birth" ]` guard passed and `date -u -r` was handed that block. `date -r` is itself BSD-only —
  GNU reads a reference *file* there and errors on an epoch, so it needs `-d @<seconds>`. There is no
  portable birth time (GNU's `%W` arrived in coreutils 8.31 and reads 0 where the filesystem has none), so
  off darwin this degrades to mtime; the tradeoff against using the transcript's own first timestamp is
  recorded at the call site, since that timestamp belongs to the parent for a forked session.

  Together these clear 13 of the 17 pre-existing failures in `tests/hook-regression-suite.sh` on Linux:
  261 passed / 17 failed → **274 passed / 4 failed**. Ten of the thirteen come from the `session_start.sh`
  age fix alone: with `age` empty, every `[ "$age" -gt N ]` errored and read false, so the start-of-session
  notice excluded every row it should have listed. The 4 that remain are a single `session_name`/`summary`
  preservation cluster, unrelated to any of this.

- **The two knowledge-bank validators aborted on their first file and printed nothing but a banner.**
  `((VAR++))` under `set -euo pipefail` is fatal when the counter is 0: post-increment returns the *old*
  value, so the arithmetic expression evaluates false, exits 1, and `set -e` kills the script. This is not
  platform-specific — it never worked anywhere, and the empty output read as "validation failed with no
  findings" rather than as a crash, which is how it survived. Now `((++VAR))`, in
  `validate_obsidian_syntax.sh`, `validate_cross_references.sh` and `generate_moc_canvas.sh` (7 sites).

- **`generate_moc_canvas.sh` produced a 1-node canvas from any MOC.** `'[^\]]'` is not a POSIX bracket
  expression: a backslash is literal inside brackets, so the pattern demanded `]]]` and GNU grep matched
  zero links. Now `'[^]]'` — the Claude Code MOC goes from 0 links to 96.

- **`search_cross_references.sh` hard-failed at startup.** `COMMON_DIR` was `$SCRIPT_DIR/../common`; the
  five sibling scripts all use `../../common`. A stray `local` in the main loop then errored once per
  project on every run.

- **`validate_cross_references.sh` false-positived on documented WikiLink syntax.** Fenced and inline code
  are now stripped before links are extracted, so a note that *describes* `[[…]]` is not reported broken.

- **Sourcing the shared helpers from zsh emitted about 30 `invalid option(s)` lines.** zsh has no
  `export -f`. The export blocks in `skills/common/{generate_index,get_kb_path,obsidian_helpers,
  resolve_project}.sh` are guarded on `BASH_VERSION`, which is a no-op under bash — the functions are
  still exported to child processes there.

## [2.16.1] - 2026-09-18

### Fixed
- **`ccfind` works on Linux and under Herdr; all three of its actions were broken there.** The tool assumed
  macOS inside tmux. On a Linux host launched from a Herdr keybinding, every mode failed and every action
  failed, in three independent ways.

  *The cache age read poisoned itself.* `cache_age` chained the two `stat` forms with `||`, BSD first. That
  relies on the wrong-platform binary failing silently, and GNU `stat` does the opposite: `-f` means
  `--file-system` there, so it prints a filesystem block on **stdout** and exits 1. The fallback then appended
  the real epoch to that block, and the arithmetic died on the word `File` under `set -u`. `cache_age` returns
  early when no cache file exists, so this only fired once a cache was present — every run but the first, and
  never on macOS, which is why a smoke test on a cold cache passed. Now branched on `$OSTYPE`, the way
  `kb-lint` already did it, so neither platform depends on how the other one fails.

  *`Ctrl-Y` had no clipboard.* `pbcopy` is macOS-only. `copy_to_clipboard` now tiers pbcopy → wl-copy → xclip
  → OSC 52 → tmux buffer. OSC 52 is what fires on a headless host: there is no local clipboard worth writing
  to, so the text goes to the terminal at the far end of the SSH session, and Herdr relays a pane's OSC 52
  write to its attached client. The call site reports failure instead of letting `set -e` kill the UI before
  the confirmation line prints.

  *`Enter` and `Ctrl-O` called tmux unconditionally.* Herdr is not tmux, sets no `$TMUX` and runs no tmux
  server, so both died with `failed to connect to server`. `open_alongside` now branches on the variable each
  multiplexer owns rather than on which binaries exist — a host can have tmux installed with no server
  running. Under Herdr it splits rightward and runs the command in the new pane.

  Three things about the Herdr path were wrong on paper and only showed up against the real binary, because
  every test ran from a shell while the tool is launched from a keybinding.

  *`--focus` is not the default.* `tmux new-window` switches to the new window; Herdr creates panes in the
  background, and omitting `--no-focus` is not the same as passing `--focus`. Without it the actions looked
  completely inert while working perfectly — `nvim` was running the whole time in a pane nobody could see,
  and the only visible evidence was a stray process.

  *A popup has no pane identity.* Herdr runs a keybinding's command directly rather than through a login
  shell. So `$PATH` is not the one the shell profile builds and `command -v herdr` finds nothing — the binary
  now resolves through `$HERDR_BIN_PATH`, which Herdr injects into every pane for this purpose. And a popup's
  `HERDR_PANE_ID` is deliberately removed, leaving no own pane to split; the target falls back to the focused
  pane from `herdr api snapshot`, which is the pane the popup is covering and what "beside this" means to
  someone looking at the screen.

  *The reply shapes differ.* `pane split` returns the new id under `.result.pane`, `tab create` under
  `.result.root_pane`. Ids are read from the reply, never predicted.

  Regression cases 39 and 40 cover all of it: a warm-cache run, clipboard tier selection, the tmux branch, the
  Herdr split, that the new pane is focused, a popup-shaped invocation with Herdr off `$PATH` and no pane id,
  an unusable binary, and no multiplexer at all.

## [2.16.0] - 2026-09-16

### Changed
- **A recap reuses the subject's pane when it is at a shell prompt, splits otherwise; manual launches run
  inline at a prompt.** One rule covers both ways in: run where the shell is free, otherwise beside it. A
  person leaves a pane sitting at its prompt after exiting a session, so that pane is the natural home for
  that session's recap, and a new pane for every recap was clutter. A `--manual` launch typed at a prompt now
  takes over that pane directly, with no Herdr call at all, and hands the prompt back when the recap ends; run
  from inside a Claude session's Bash tool it still splits, because that pane is busy.

  "Free" is Herdr's own definition of an available shell pane, read from `pane process-info` rather than
  guessed from a prompt pattern: `foreground_process_group_id` is the process group that owns the pane's
  terminal, `shell_pid` is its root shell, and `foreground_processes` lists what is in that group. `agent
  start` decides availability from the same fact but cannot be used here, having no way to carry the child
  wrapper's inline markers, so reuse is a `pane run` after the check.

  Freeness has two halves under `--auto`, and the second is not redundant. A shell hands each job its own
  process group, so a shell that owns the foreground normally owns it alone — an idle pane reports one
  process, `zsh`, while this pane with Claude in it reports a different group id and twenty-one. A second
  process inside the shell's own group is therefore something running without a group of its own, and the
  pane is busy however the ids compare. The count is read with `-le 1` rather than `-eq 1` so that a Herdr
  build which does not report the list at all answers zero and cannot quietly switch reuse off. It does not
  transfer to `--manual`, where the group is ours and holds us, so counting would only count ourselves.

  Two things about that check were wrong on paper and are worth recording, because both were measured rather
  than reasoned about and both would have shipped a feature that did nothing.

  *The comparison is not the same in both modes.* The rule was specified as `foreground_process_group_id`
  equals `shell_pid`. That is right for `--auto`, which is detached and outside the pane, and structurally
  wrong for `--manual`, which is running *inside* it: a script typed at a shell prompt becomes the pane's
  foreground process group itself, so the shell's own group is precisely what a free pane does not report.
  Measured — a script at a zsh prompt has pgid equal to the tty's foreground group, while the same script
  under a Claude session's Bash tool sits in its own group beneath `claude`, which holds the foreground.
  Comparing against `shell_pid` would have called every manual launch busy and left the inline path
  unreachable. So the question is the same in both modes, "is anything except us holding this pane", and only
  the vantage point differs: the shell under `--auto`, our own process group under `--manual`.

  *The launcher has to wait, and it was not waiting.* The design assumed this process already waits for the
  ending session to exit before it decides. It does not; `recap_child.sh` does, and that runs after the pane
  decision. Since the launcher is spawned by the ending session's own SessionEnd hook it is a descendant of
  that session's `claude`, so `claude` is necessarily still alive and still owns the pane's terminal at that
  instant. Measured directly: `CLAUDE_PID` in the hook environment is the very number `pane process-info`
  returns as `foreground_process_group_id`, with `shell_pid` its parent. A single check would therefore have
  read `busy` every single time and reuse would never once have engaged. The launcher now waits for the pane
  itself to come free, which is the condition the decision actually needs, bounded at ten seconds so that a
  pane claimed for something else cannot hold a recap up — when the window closes on a busy pane the split
  runs, exactly as before. The wait costs nothing anyone is waiting on: this process is detached and off the
  hook's clock. A pane that has been closed answers nothing and is not waited on at all, since it will not
  come free and the split will fail against it too, which is what leaves the subject `requested` for the
  notice.

  This is the sort of defect a test can hide rather than catch. The first version of the new cases used a
  stub that answered "free" on its first read, so they passed whether or not the launcher waited — validating
  the code against the design's assumption instead of against the machine. The stub now reports busy twice
  and then free, the real sequence, and a differential run with the wait disabled turns six assertions red.

  Reuse adds one risk a fresh pane did not carry, and it is left standing on purpose. `pane run` submits text
  to a shell, and several situations a person would call busy read as free here, because `process-info` reads
  processes rather than the line editor or the job table: a prompt with something typed at it but not yet
  entered, a job suspended with Ctrl-Z (which hands the terminal back, so the foreground group is the shell
  again and holds only the shell), and anything the shell runs inside its own group instead of a job of its
  own — a shell function, a compound command, a `read` prompt. In each case the recap command lands somewhere
  it does nothing. The shell then reports a command it cannot find,
  the subject stays `requested`, and the next notice offers it — visible, and costing a recap rather than any
  data. Clearing the line first would buy the recap by discarding what someone was in the middle of typing,
  which is the worse trade.

- **`recap_child.sh` changes into the vault before starting `claude`.** Reuse brings no `--cwd`, and the
  split passed the vault for a reason: it keeps the work repo's own project settings and instructions out of
  the recap's context. Doing it in the child instead makes it hold however the recap was started — reused
  pane, fresh split, or a command pasted into some other terminal. `get_kb_path` was already in scope through
  `obsidian_helpers` and `resolve_project`, so this needed no new dependency.

  Nothing renames the reused pane. It still carries the subject's name, and the recap session's own
  SessionStart renames pane and agent to the recap name just as it does for a split; claiming the label
  before anything had run would tell a watcher the wrong thing if the hand-off failed. After the recap the
  pane returns to a prompt carrying the recap's label, and the next session started there renames it.

### Added
- Case 38 of the regression suite: twenty-five assertions over the documented reuse scenarios — an idle
  pane hosting the recap with no new pane and no rename of ours, a busy pane getting a split beside it, a
  manual launch at a prompt running inline with the vault as its working directory and Herdr only read and
  never told, a manual launch from inside a Claude session splitting, and a closed pane leaving the subject
  `requested` for the notice, plus a pane whose ids agree but whose foreground group holds a second process.
  Three of them exist only to pin down the wait: that `--auto` polls a busy pane, that it gives up rather
  than queue, and that `--manual` asks once, since a person standing at that prompt is not going to change
  their mind by being polled.
- `SECOND_BRAIN_PANE_WAIT_ATTEMPTS` overrides the pane wait's twenty half-second attempts, following
  `SECOND_BRAIN_LOCK_ATTEMPTS`. It exists so the suite can assert the give-up path without spending ten
  seconds on it.

### Fixed
- **The subject folder is made absolute before anything is built from it.** The string outlives the directory
  it was typed in, and the child now changes into the vault before using it, so a relative path handed to
  `--manual` would afterwards resolve `recap.log`, the note the exit check reads, and the folder given to the
  status writer against the vault instead. The silent case is the one that matters: a relative path that also
  exists under the vault writes to a different session's note with no error. The split and paste paths already
  had this exposure through their own `cd`; one line at the top covers all three.
- **Case 34's stub was answering as a pane that no longer exists.** It reported `shell_pid` with no
  `foreground_process_group_id`, which `pane_state` reads as `gone`. Its "it splits the ending session's pane"
  assertions kept passing, but through the closed-pane branch rather than the busy one they were written for —
  the split looks identical from the outside, which is exactly what hid it. The stub now reports the ending
  session's claude holding the pane, and a new assertion pins the read count at two so the case cannot drift
  back to the wrong branch unnoticed.
- **The no-poll assertion was in the one case that could not fail it.** It sat under a free pane, where the
  wait loop is skipped whether or not it is scoped to `--auto`; deleting the mode guard left the count at one
  and the assertion still passed. Moved to the busy `--manual` case, where removing the guard now turns it
  red at three reads.
- **The pane wait's attempt count is validated rather than trusted.** An unusable value made `-lt` fail with
  "integer expression expected", so the loop body never ran and the wait collapsed to exactly the single
  check it exists to avoid — with the complaint going to the `/dev/null` this process is detached onto, so
  nothing recorded it. The machine-supplied process count was already guarded this way; the one a person can
  set was not.
- **Nothing pinned the rule that the launcher never writes the subject's status.** Found by mutation: a status
  write inserted into the reuse branch left all twenty-five reuse assertions green. Only the end hook, before
  the launch, and the child, after it, may move a subject; the launcher hands over and records to `recap.log`.
  Both reuse and split now assert the subject is still `requested` when the launcher is done.
- **The reuse failure branch was unreachable in the suite.** The stub had no `pane run` case, so every reuse
  succeeded and the two `--auto` contracts — never print, never exit non-zero — were pinned on the happy path
  alone. A new state makes a free pane refuse the hand-off, and asserts all four contracts on it: exit 0,
  silence, the reason in `recap.log`, and the subject left `requested` for the notice.

## [2.15.1] - 2026-09-16

### Fixed
- **A signal trap released the recap lock and then carried on holding nothing.** The end hook installed one
  bare handler on `EXIT HUP INT TERM`. Bash runs a signal handler and then *resumes* the script, so on TERM
  the hook released the lock and continued straight through the read-rebuild-write with nothing held. That is
  precisely the lost-update window the lock exists to close: a `done` written by a recap in that gap would be
  read, discarded and overwritten by the rewrite. It also made the hook ignore TERM outright, which is
  surprising for anything a harness may signal before escalating.

  Only `EXIT` wants a handler that returns. The three signals now exit, with the conventional 128 plus
  signal number, so a TERM leaves exit 143, no lock, an intact note, and no unlocked rewrite. Verified in
  isolation first, because the semantics are the whole bug: with a bare handler the line after the work
  still runs, and with an exiting handler it does not.

  `recap_status.sh` is deliberately left alone. `EXIT` alone is correct there, and although an untrapped
  signal would leak its lock, that process is short-lived and the sixty-second staleness breaker covers it.

  Worth being exact about what this covers, because it is narrower than it sounds. The traps are installed
  after the recap stamp has already landed, so they govern the locked rewrite and nothing else. Everything
  before that line runs with no trap at all, so a signal there takes the default action and terminates with
  nothing stamped — which was equally true before this change, since the previous version cleared its traps
  before the predicate ran. This commit neither opened that window nor closed it; what made it small was
  moving the stamp to the top in 2.15.0, so it is now one batched property read and one bounded grep wide.
  There is therefore no trade here: during the rewrite the new behaviour dominates the old one on every axis.

  One question is left open next to the traps rather than guessed at: which signal Claude Code uses to cancel
  a hook. If it is SIGKILL then no trap takes part in a cancellation at all, the lock is leaked and broken
  later by the staleness rule, and the TERM path matters only for a closing terminal, a manual kill or a
  supervisor. The double-fork result points that way, since a tree-walking kill is what defeated a bare
  `setsid`.

  This defect and a wrong conclusion I drew were the same thing. The SIGTERM differential I ran to justify
  the previous commit's reordering showed no difference between the two orders, and I read that as "the
  ordering does not matter" when the truth was "my instrument is broken": the trap swallowed the signal, so
  the hook completed either way. SIGKILL was the only instrument that could see it. The rule worth keeping
  is that a hook under test must be killed with a signal it cannot trap, or the test measures the trap.

- Three assertions guard the shape: no bare handler on a signal, every signal trap exits, and `EXIT` keeps
  the one that returns. 228 pass.

## [2.15.0] - 2026-09-16

Two rulings from the planning session, and a correctness fix its ordering argument uncovered.

### Fixed
- **A cancelled SessionEnd hook dropped the session out of the recap pipeline, silently.** The stamp was the
  last thing the hook did, after the memory copy and the note rewrite. Measured under `SIGKILL` at every
  point from 0.3 s to 1.1 s, the old order left `recap_status` empty every time: the note looked complete,
  and the start-of-session notice skips an empty status, so the session was never recapped and never
  described, with nothing visible to say so. The predicate and the stamp now run **first**, before the lock
  and before the rewrite. Same kills, same transcript: `requested` every time. This matters because the hook
  costs about 1.6 s against a default budget of 1.5 s, so cancellation is the normal case, not the edge.

  The failure inverts to the better one. A hook cancelled after the stamp leaves a note missing `ended_at`
  and `duration_seconds`, which is visible and which the recap can work around, for a session that will
  still be recapped. Both reads the predicate needs are safe outside the lock: `recap_of` is written once at
  registration and never changes, and a stale `recap_status` only makes the compare-and-set writer refuse a
  transition, which is the safe direction.
- **The note rewrite could be observed truncated.** `write_session_md` used a plain redirect, which empties
  the target before filling it, and the hook reaches that line at about 1.4 s against a 1.5-second budget,
  so a cancellation can land inside the write. What a half-written note loses is the `## Transcript` pointer,
  which under the reference-only architecture is the only record of where the conversation lives. It now
  writes through a temp file and renames, like every other writer here, and returns non-zero rather than
  leaving a partial note if the write itself fails. Verified with seven kills straddling the rewrite: no
  truncated note, no leftover temp file.

### Added
- **`recap_status.sh <folder> clear --force`**, the documented way to recap a session again. The status only
  moves forwards, so `requested`, `done` and `failed` are all dead ends to the end hook, which acts only on
  a status that is empty or `exempt`. Nothing automatic may un-request a subject, which is why this is a
  removal rather than a transition, why it needs `--force`, and why it is logged as `reset <from>->empty`
  beside the writer's own lines. `--force requested` is unchanged and still re-stamps a subject that is
  done or stuck. This closes a gap that had forced a hand edit of a real note.

### Changed
- **The recap skill verifies its claim instead of re-taking it.** In every sanctioned path the wrapper has
  already moved the subject from `requested` to `running` before `claude` starts, so Phase 1.0's old
  instruction to claim it produced a guaranteed refusal and told the skill to stop every single time. It was
  visible in a real run as `refused running->running` in the log, 43 seconds after the child's own claim.
  The skill now reads the status and decides: `running` with its own `recap_of` naming that subject means the
  claim is already its own, so it proceeds and makes no writer call; `requested` or `failed` means the
  wrapper never claimed and it claims now; `done`, an empty status, or `running` under a different subject
  mean stop. A refusal is fatal only when this session is not the registered recap session for the subject.
- Batch triage says the same thing from the other side: a batch claims each subject itself, because no
  wrapper ran for the ones it picks up.
- The regression suite clears six Herdr variables rather than four. `HERDR_SOCKET_PATH` is the channel to
  the running daemon, so the real binary reaches the live workspace through it whatever pane id it is handed,
  and `HERDR_BIN_PATH` is an absolute path that would bypass `PATH` order and the tripwire with it. Nothing
  in the plugin reads the second one today, which makes it latent rather than live.
- Seventeen new assertions: `clear` from every state with the rest of the note intact, that it refuses
  without `--force` and takes no description, that `--force` still serves only `requested` and `clear`, that
  every reset is logged, that the stamp precedes both the lock and the rewrite, and that the two extra Herdr
  variables are cleared. 225 pass.

## [2.14.1] - 2026-09-16

### Fixed
- **The regression suite could open real Herdr panes.** It split the pane of the session running the tests,
  twice, and pointed each new pane at the scratch vault the suite then deleted, so both arrived dead. Only
  a test fault, never reachable in normal use, but it left debris in a real workspace.

  Clearing `HERDR_PANE_ID` per invocation was not enough: the launcher resolves the binary itself with
  `command -v herdr`, falling back to `$HOME/.local/bin/herdr`, so any call site that forgot to clear the
  detection variables, or that reached the launcher through an `eval` of a printed command, picked up the
  real binary and a real pane id from the ambient environment. The suite now makes the environment hostile
  once at the top instead of per call site: a tripwire `herdr` first on `PATH` that records the attempt and
  exits non-zero, so `command -v` can never resolve the real binary and the fallback is unreachable, and the
  detection variables cleared for every child so the launcher's gate is shut unless a case opens it with a
  stub of its own. Case 36 asserts the tripwire log is empty, so reaching the real Herdr is a test failure
  rather than a surprise in someone's terminal.

  The specific call site that leaked is not identified. With the guard in place nothing reaches Herdr, and a
  diagnostic run with the gate forced open produced no tripwire entry either, so the reproduction is gone
  along with the hole. What is known: the path in both panes was the suite's scratch vault, and the command
  carried a real `SECOND_BRAIN_PARENT_PID`, which only `--auto` sets. The likely candidate is the one
  `--auto` case that inherits the ambient `CLAUDE_PID`.

## [2.14.0] - 2026-09-16

Stage 2 of the recap work: `auto_recap: on` starts the recap itself, in a session of its own, inside
Herdr. Everything else about a recap is unchanged, because Stage 1 already shipped the launcher, the
child, the status protocol and the notice; this adds one call site and the `--auto` behaviour behind it.

### Added
- **`recap_launcher.sh --auto`**, called by `session_end.sh` when `auto_recap` is `on` and the size test
  passed. It splits the ending session's Herdr pane, waits for the new pane's shell, labels it, and runs
  the recap child there with the subject, the name and the ending session's pid as inline assignments on
  the command. Never `--env`: Herdr documents that as pane-lifetime, so every later session in that pane
  would inherit the marker, register as a recap and be stamped `exempt` at its own exit.
- **It has no terminal, so it writes to the subject's `recap.log`** rather than stdout, the same file the
  child and the status writer append to, so one file tells the whole story of a recap. Outside Herdr it
  does nothing and says so there: `on` degrades to `notify`, the subject stays `requested`, and the
  start-of-session notice covers it. A failed split or hand-off is logged and exits 0, never non-zero into
  a hook that has already gone.
- **`spawn_detached`**, which is how the launch survives. Measured against a project-level SessionEnd hook
  that overran its timeout: when Claude Code cancels a hook it kills the hook's whole process tree. A child
  backgrounded with a plain `&` died, and so did one that called `setsid` and exec'd, because that leaves
  it a direct child and a tree walk still finds it. Only a double fork survived, the intermediate exiting
  at once so the worker is reparented away from the tree being walked. With the same hook exiting normally
  all three survived, so this matters exactly when a SessionEnd hook is under time pressure, which is
  always.
- **The pane readiness wait.** `pane split` returns as soon as the pane exists, which is before its shell
  can accept text, and `pane run` submits text plus Enter to that shell, so text sent too early is simply
  lost and leaves a correctly labelled pane at an empty prompt. The launcher polls `pane process-info`
  until it reports a `shell_pid`, which is a fact about the pane rather than a guess at what a prompt looks
  like, so it holds whatever shell and theme are in use. It costs nothing anyone waits on, since the
  launcher is detached by then.
- **Regression cases 34 and 35**, seventeen assertions against a stub Herdr that records every call: the
  split targets the ending session's pane, no `--env` is ever used, the shell is waited for, the pane is
  labelled before anything runs in it, the markers and the parent pid travel inline, a failed split is
  logged and exits 0, `notify` and `off` launch nothing while `on` launches exactly once, and a detached
  child outlives a `SIGKILL`ed parent.

### Changed
- The launch goes **after** the `requested` stamp, never before. A recap claims its subject by moving
  `requested` to `running`, so a child that won that race would find an empty status, be refused by the
  transition table, and exit having done nothing.
- `SECOND_BRAIN_PARENT_PID` now carries the ending session's `CLAUDE_PID`, verified present in the hook
  environment. Until this stage the child's wait-for-parent loop had nothing to wait on and was dead code;
  it is what stops the recap reading a transcript the ending session is still flushing.

### Known limits
- **`on` needs the SessionEnd budget raised.** The launch is the last thing the hook does, so if the hook
  is cancelled at its budget first, nothing is launched and the session stays `requested` for the notice.
  That is a safe degradation rather than a fault, but it means `on` is only reliable with
  `CLAUDE_CODE_SESSIONEND_HOOKS_TIMEOUT_MS` set, for the reasons in the 2.13.0 Performance section.
- **Herdr only.** Anywhere else `on` behaves as `notify`. Stage 3 in the plan covers the headless and
  scheduled alternatives, and is deliberately not built.

## [2.13.0] - 2026-09-15

Sessions now keep track of whether their knowledge has been distilled. When a session ends the hook records
whether it needs a recap; a recap runs in a session of its own and writes the subject's description as well
as its outcome. Nothing is deleted and nothing runs unless you switch it on. See
`docs/adr/0002-recap-status-lives-on-the-session-note.md`,
`docs/adr/0003-recap-sessions-are-registered-guarded-by-env.md` and
`docs/adr/0006-the-description-is-written-after-the-session-ends.md`.
### Performance

The SessionEnd hook does not fit its budget on a large session, and did not before this release either.
Claude Code gives all SessionEnd hooks **1.5 seconds together**, and on a session with a 4 MB transcript
and an 80-file memory directory this hook measured **1.5 to 1.6 s at 2.12.0** — already at the limit — and
**1.9 to 2.0 s** once this release's recap work was added. Past the budget the hook is cancelled, which
reads as `SessionEnd hook ... failed: Hook cancelled` on exit even though the note has already been
written and stamped, because the cancellation lands after the work.

Three cuts bring it back to **1.7 s**, roughly where 2.12.0 was:

- **`read_frontmatter_props`**, a batch reader: one pass for all fifteen scalars the hook needs instead of
  one `sed | grep | sed` pipeline each. Forty-five processes become one, worth about 0.30 s. It returns one
  line per property in the order asked, and applies the same quoted-versus-plain unescaping branch as the
  single reader, which the suite checks value for value.
- **One `jq` pass for the payload**, as `session_start.sh` already did, rather than three.
- **The predicate reads `recap_status` and `recap_of` from that batch** rather than reopening the note.

What this does not do is make the hook fit reliably. The remaining 1.7 s is a long tail of per-line process
spawns across a 280-line script, with no single dominant cost, and the corpus holds transcripts ten times
larger than the one measured. A plugin cannot raise the budget: timeouts on plugin-provided hooks are
documented not to. Raising it is the user's to do, either with `CLAUDE_CODE_SESSIONEND_HOOKS_TIMEOUT_MS` in
milliseconds or a per-hook `timeout` in a settings file, and `auto_recap: off` does **not** avoid the
problem, since the hook was already at the limit without it.


### Added
- **`auto_recap`**, off by default, with three values. `notify` stamps `recap_status` on a session's note as
  it ends and shows the pending ones the next time you start a session. `on` also launches the recap, and
  needs Herdr in this version. `off` writes nothing and shows nothing. A config that cannot be read reads as
  `off`, so a broken config disables the feature rather than enabling it.
- **`skills/common/recap_status.sh`**, the only writer of `recap_*` and, after a session ends, of its
  description. It is compare-and-set rather than a setter: each transition has one legitimate writer, and
  anything outside the table changes nothing, exits 3 and is logged to the session folder's `recap.log`.
  Twenty concurrent claims on one subject yield exactly one winner, which is what stops a hand-run retry and
  a launched recap from both producing a daily log for the same session.
- **A per-folder lock**, `mkdir`-based because macOS has no `flock`, shared with `session_end.sh` through
  `recap_lock_acquire`/`recap_lock_release`. The end hook holds it across its whole read-rebuild-write, so a
  `done` written by a recap while that rewrite is in flight can no longer be read, discarded and overwritten.
  It releases before stamping, since the stamp takes the same lock and nesting would deadlock the hook
  against itself; each half is atomic and the transition table refuses whatever slipped into the gap.
- **The SessionEnd predicate.** On a true ending it stamps `requested`, or `exempt` for a session too small
  to carry knowledge, and it touches nothing that is already `requested`, `running`, `done` or `failed`. A
  `/clear` or a resume stamps nothing, because neither ends the work. `exempt` is re-evaluated on every
  later exit, so a session resumed after a small start becomes `requested` once it has done real work.
- **The start-of-session notice**, in `systemMessage` so it reaches you rather than Claude's context: a
  retry command Claude can see and you cannot is useless, and a recap instruction in Claude's context invites
  it to run a multi-minute recap in the middle of your work. It lists failed recaps first, then pending ones,
  newest first, at most five over fourteen days, and never lists a recap that is done, a session that is
  exempt or was never requested, or a recap session. One `awk` pass over the window, matching a status with
  or without quotes because Obsidian strips quotes when a person saves a note. The whole notice costs
  0.09 s on a vault of 525 notes across 158 date directories.
- **`hooks/scripts/recap_launcher.sh --manual`** and **`hooks/scripts/recap_child.sh`**. The launcher opens a
  Herdr pane, or prints the command to paste when there is no Herdr, and passes the subject marker and the
  name **inline on the launched command** — never through the pane's environment, where every later session
  in that pane would inherit it, register as a recap and be stamped exempt at its own exit. The child claims
  the subject, runs the recap in the foreground so you can watch it, and marks `failed` on the way out if the
  recap never reached `done`, so a closed pane surfaces in the notice instead of looking like work in flight.
- **A recap session is registered as one.** With the marker set on a genuine startup, its note records
  `recap_of`, takes its subject's domain rather than the vault's own directory, and carries the single tag
  `session-recap`. Its own exit stamps it `exempt`, decided by the note and never by the marker: honouring an
  inherited variable there would let any process that picked one up write off a working session's knowledge.
- **`set_frontmatter_list`**, the list counterpart of the scalar setter, needed because the recap writes the
  subject's tags under the status lock. Empty input writes nothing, since matching no canonical tag is not a
  decision to erase the tags a session inherited; a non-slug item is refused and logged rather than quoted
  around; and a bare `tags:` with no items, the shape of every fresh note, is a replace rather than an insert.
- **`tools/ccfind/`**: `recap_status` as a seventh field, and `--not-recapped` for the full backlog the
  notice deliberately does not show.
- **Regression cases 24 to 29**, 69 new assertions: the list setter's three rules, every legal and illegal
  status transition, twenty-way concurrency, stale-lock recovery, the predicate across nine transcript and
  reason shapes, the notice's contents and its placement, the launcher's inline markers, and recap-session
  registration. 167 assertions pass.
### Removed
- **The start-time derivation request and its stamp.** 2.12.0 had `session_start.sh` inject an
  instruction asking the model to run the session-manager skill in automatic mode, and stamp
  `metadata_requested_at` so it asked only once. Measured on the first real session to carry it, the
  instruction was ignored: five user prompts and thirty-nine assistant turns produced no tags, no
  property write and no skill invocation, while the stamp recorded a request that was never carried out.
  A hook's `additionalContext` places text in the model's context and compels nothing, so a request made
  that way cannot be relied on. The recap, which runs after a session ends and reads the whole
  conversation, writes the description instead (ADR-0006).
- `metadata_requested_at` is no longer written by anything. It stays on the notes that already carry it,
  travelling through the end hook's unknown-property preserve loop as before: it is inert, it records
  that a request was made on a day when one was, and removing it would be a delete for tidiness
  (ADR-0001). It is deliberately still absent from `KNOWN_PROPS`.

### Changed
- `skills/session-manager/SKILL.md` states ownership by stage rather than by writer: the hooks seed at
  registration and never overwrite, the skill is the only writer while a session runs, and the recap
  writes the description once the session has ended. The automatic-mode paragraph, which existed only to
  respond to the removed instruction, is gone.
- `skills/session-manager/tag-canonicalization.md` gives each mode exactly one writer. Its step 4 opened
  with the Obsidian CLI `property:set` command before the modes split, so a recap following it literally
  would have written tags through the vault, outside the lock the status writer holds, and either
  duplicated or contradicted the write inside it. The CLI command now belongs to interactive mode;
  automatic mode produces the canonical list and hands it to `recap_status.sh --tags`, writing nothing
  itself. Automatic mode is triggered by a recap describing an ended session, and may coin a tag the
  vault has never seen only on repeated evidence in the conversation, recording it as a proposal
  otherwise.
- Registration keeps every mechanical seed it had: the domain from the directory map, fork and delegate
  lineage and inheritance, the naming of an unnamed delegate, and the Herdr pane and agent rename.
- **The knowledge bank's schema documents the session note.** `_meta/schema.md` gains a Session Note
  Properties section: every property, who writes it, and the full `recap_status` transition table. The
  generator was updated so a new vault gets it; the live vault was hand-edited to match, because
  `generate_schema.sh` does not produce that file's study, source-type and stub sections and running it
  against a real vault would erase them. A generator that overwrites hand-written content is a delete in
  disguise (ADR-0001).
- **The recap decides a session's domain**, from the note, then the directory map, then the conversation,
  and it never prompts. See the session-recap changelog for the phase-by-phase detail.
- `skills/session-recap/SKILL.md` documents the launcher as the way in, since a slash command typed into an
  ordinary session now stops at the Phase 1.0 gate by design.

### Fixed
- **A session's prompts were counted with its tool results.** Both carry `"type":"user"`, so the recap's
  statistics read 1080 where the session had 42 prompts. `count_user_messages` counts prompt-shaped records
  and is reported as "User prompts (approx.)", with the raw number kept beside it under its own name. It is
  deliberately not what the predicate uses: measured across the vault, a five-prompt rule would have
  exempted a third of real sessions, several above a thousand lines, because sessions here are long
  autonomous runs on a handful of prompts. The predicate counts assistant records instead, which separate
  trivial from real with an empty band between four and ten, and it reads the head of the file rather than
  all of it.
- **The recap's project fallback could invent a domain.** `parse_transcript.sh project` called a detector
  that matched the working directory against project directory names and printed `unknown` when nothing
  matched, which is exactly the invented domain ADR-0004 exists to keep visibly missing. That script is
  removed and the command now reports the directory and the domain it maps to, as information rather than a
  decision.
- `tests/hook-regression-suite.sh` asserts the absence: case 11 now checks that a named startup is asked
  for nothing, which fails if an injection is ever re-added, and case 15 plants
  `metadata_requested_at` by hand so the unknown-property survival assertion still guards the preserve
  loop that `recap_status` depends on. Nine assertions that tested the removed mechanism are gone, 98

### Fixed after review

A code review of the above found fifteen defects, each reproduced before being fixed. Suite grows to 176
assertions. The ones worth knowing about:

- **A killed SessionEnd hook leaked the lock and blocked every recap of that session.** It acquired the
  lock 177 lines before releasing it and installed no trap, so a hook killed inside that window — by its
  own budget, a slow `git` call, a large memory directory to copy — left `.recap.lock` behind and every
  later writer was refused until the lock aged past a minute. Verified by killing the hook mid-run at
  seven points: all seven leaked before, none after.
- **The lock could consume the whole hook budget.** The acquire spun for the helper's default while the
  hook has about 1.5 s in total, and it paid that wait twice, once for its own rewrite and once for the
  stamp. A contended lock therefore risked the hook being killed *before writing the note at all*, losing
  `ended_at`, the duration, the transcript pointer and the rebuilt body: strictly worse than the lost
  update the lock exists to prevent. The hook now asks for a short wait and the stamp for a shorter one,
  and the acquire itself was restructured to check staleness once instead of once per iteration, since a
  `sleep` fork measures nearer 70 ms than the 50 ms requested. A contended end-to-end exit went from
  1.80 s to 1.16 s, and the uncontended one from 1.02 s to 0.86 s.
- **The staleness check could never fire outside macOS.** It read `stat -f %m`, which on GNU reports the
  filesystem rather than the mtime, so every lock read as age zero, no leaked lock was ever broken, and
  one leak would have disabled recaps for that session permanently. The same bug made every age in the
  notice zero, so no staleness threshold could fire. Both now try BSD then GNU, the idiom already used in
  `ccfind.sh` and the kb-lint scripts three files away.
- **The notice could tell you to recap the session you were sitting in.** A `/clear` fires the start hook
  with the same session id, so a session already stamped `requested` was offered as a candidate to itself.
  Following that advice reads a transcript still being written and marks the session `done`, after which
  its real exit sees a settled status and the real recap never happens. It now skips its own folder.
- **A recap stuck in `running` was a dead end.** There is deliberately no `running` to `running`
  transition, so the launcher command the notice printed was refused as "another recap holds the claim" —
  true of a process that no longer existed. The notice now prints the reopen instead, and lists a stale
  `running` in `notify` as well as `on`, which matters because `notify` is the only mode this version
  ships and a manual launch can die without its wrapper running.
- **The child reported every failure as "another recap holds the claim".** A lock timeout, a missing note
  and a plugin root that no longer exists all produced that message, and the last of those is realistic
  because the plugin cache holds several version directories. It also cleared its failure trap on them, so
  the subject sat `requested` with nothing recording why. Only a refused transition says that now; the
  plugin root is checked before anything is sourced.
- **`ccfind --not-recapped` reported an empty backlog after the upgrade.** The cache carries no version and
  is served stale-while-revalidate, so the new seventh field was missing from a cache an older version
  wrote and the filter matched nothing, reading as "everything has been recapped". A field-count mismatch
  now forces a synchronous refresh.
- **The launcher called a failed hand-off a success.** `pane run`'s exit status was discarded, so a failure
  left an empty pane open, the subject at `requested`, and the user told a recap had started. It also
  merged herdr's stderr into the buffer it parsed as JSON, where one warning line would have sent a
  successful split down the error path and orphaned the pane it had just made.
- **The notice printed commands that broke on a vault path containing a space**, and the launcher never
  passed `SECOND_BRAIN_PARENT_PID`, leaving the child's wait for the ending session dead — harmless for a
  manual launch, but that wait is the whole point of the Stage 2 path the launcher was written for.
- **The suite's twenty-way race ran with an empty HOME.** It passed `$4` to `sh -c`, which receives the
  word after the script as `$0`, so the scratch HOME never arrived. Harmless only because nothing in that
  path reads HOME today; the moment one did, twenty parallel writers would have reached the real config.
- Stale text the removals left behind: the recap skill's inventory grep passed four search roots and
  reported every hit twice, `resolve_project.sh` still described tag hints as feeding a derivation request
  that no longer exists, the recap README listed `metadata_requested_at` as a written property, and
  ADR-0002 still said the hook requests a recap only when the status is empty. `session-manager` also
  gained the changelog entry the repo's own policy requires for a skill whose behaviour changed.
  remain, and the suite ends the release at 167.

## [2.12.0] - 2026-09-15

Session metadata is now seeded when a session starts instead of waiting to be asked for. See
`docs/adr/0004-project-names-a-knowledge-bank-domain.md` and
`docs/adr/0005-delegation-is-declared-not-detected.md`.

### Added
- **`project` is a knowledge-bank domain**, resolved by a new shared `skills/common/resolve_project.sh` from a `project_domains` map in the plugin config. A map key matches a directory it equals or contains, and a key ending in `*` matches any path beginning with the stem, so one entry covers a family of sibling packages. The longest match wins. Anything unmapped resolves to empty, and so does any stored value outside the domain set, which is what lets older notes keep their directory basenames without a reader ever mistaking one for a domain. `list_project_domains` is the single source of truth every consumer validates against.
- **The name is taken from the hook's stdin.** `session_start.sh` now reads the `session_title` and `source` input fields, so `session_name` is written at registration instead of being recovered later from a transcript that is documented to lag.
- **Lineage properties `forked_from_name`, `delegated_by` and `delegated_by_name`**, and a `## Lineage` body section that both the start and the end hook regenerate from those properties. The section links the counterpart's full `_sessions/<date>/<id>/session` path with its name as the alias, because every note is called `session.md` and a bare link would be ambiguous across the whole vault.
- **Delegation is recorded when it is declared.** A launcher sets `SECOND_BRAIN_DELEGATED_BY` and `SECOND_BRAIN_DELEGATED_BY_NAME` inline on the launched command and the delegate's own hook records them. Honoured only when `source` is `startup`, so a variable that leaked into a shell cannot make every later session in it look delegated.
- **`skills/common/launch_delegate.sh`**, one thin helper that starts a delegated session with the marker set, names it `<role>-<launcher>` so the distinguishing part survives the 32-character agent-name limit, and opens a Herdr pane or prints the command when there is none.
- **Forks and delegates inherit** their source's domain and tags at registration. An untagged source leaves them untagged rather than falling through to the model, whose request would otherwise land in the middle of a fork's conversation or on top of a delegate's first instruction.
- **The hook asks for what it cannot derive.** A named session with no stamp gets an instruction to run the `session-manager` skill in automatic mode, carrying the resolved domain and the mapped directory's tag hints. Gated on a genuine startup with no declared launcher, no parent and a known name, and stamped with `metadata_requested_at` at the moment the request is made, so a session whose model never ran the skill is asked once rather than on every later start.
- **The terminal is named at startup.** The name is on stdin from the first event, so a freshly launched session no longer sits in an unlabelled pane until its first resume.
- **`--set` and `--set-domain`** in `setup_kb_path.sh`, both read-modify-write, and `get_plugin_config_value` in `get_kb_path.sh`, which falls back on every failure so a broken config disables a feature rather than enabling it. A domain that does not exist in the bank is refused rather than stored.
- **`set_frontmatter_prop`, `yaml_escape`, `session_folder_relpath` and `session_lineage_body`** in `skills/common/obsidian_helpers.sh`.
- **Regression cases 9 to 15** in `tests/hook-regression-suite.sh`, 49 new assertions: the resolver's boundary, wildcard, longest-prefix and out-of-set rules, config preservation, the full injection gate, a stray marker on a resume, fork and delegate inheritance including the untagged case, the quoted-marker false positive, and lineage backfill at exit.

### Fixed
- **A conversation that merely quoted another session's registration line was read as its fork.** `transcript_forked_from` matched the marker text anywhere in the first 200 lines. It now also requires the record to be an `attachment`, which is the only shape a replayed marker has; verified against four fork transcripts in the corpus. A session that reads a hook script or another transcript early, which a recap session does, was the case at risk.
- **Notes rebuilt mid-session no longer invent a project.** `rebuild_session_md` computed its own `basename "$cwd"`, so a note recovered at resume, pre-compact or exit kept getting a directory name after the change. It calls the shared resolver, and writes the lineage properties, so a rebuilt note matches a freshly registered one.
- **`--configure` no longer discards the rest of the config.** It rewrote `config.json` wholesale from a heredoc, which would have wiped the domain map and any other key on every reconfigure.
- **The start hook's output is built with `jq`** instead of a heredoc. Two of the strings it carries are chosen by a person, and a single quote in a session name produced invalid JSON that silenced the hook for every consumer of it.

### Changed
- `session_end.sh` backfills `forked_from_name` alongside `forked_from`, never tags: inheritance belongs at registration, where a fork had not yet done work of its own to describe. It also manages the three new lineage properties, while `metadata_requested_at` flows through the unknown-property preserve loop untouched.
- `skills/session-manager/SKILL.md`: the ownership rule now reads as hooks seed at registration and the skill is the only mid-session writer; `project` is described as a domain from a closed set; the report gains a lineage line.
- `skills/session-manager/tag-canonicalization.md` step 4 splits into interactive and automatic modes. Automatic writes tags that already have a canonical form without asking, reports any it could not match, and never prompts, so a derivation never interrupts the user's first request.

### Removed
- `skills/common/detect_project.sh`. Its `basename "$cwd"` was the single reason a session note ever recorded `data`, `src` or a bare home-directory name as a project.

### Fixed after review

A code review of the above found fifteen defects, each reproduced before being fixed. The ones worth
knowing about:

- **A quote in a session name could leave a whole note unparseable.** `read_frontmatter_prop` stripped the surrounding quotes but not the escaping inside them, so a value read off a note and written back was escaped twice. Seeding `session_name` from the launch name made this reachable on a session's first exit rather than never. There is now a `yaml_unescape` inverse and reading applies it, so a value round-trips unchanged however many times it passes through.
- **Unescaping was applied to plain scalars too,** which YAML does not escape: an unquoted value's backslashes are literal, so `C:\\srv` read back as `C:\srv`. Reading now looks at which form the value is in and unescapes only a double-quoted one. The plugin quotes everything a person can influence, so its own data was unaffected, but a property written unquoted by anything else was being rewritten.
- **`set_frontmatter_prop` handed its value to `awk -v`,** which processes escape sequences: a `\"` came back out as a bare quote, and a `\n` became a real newline that split the scalar and injected a second YAML key. The value now travels through the environment, and newlines are stripped.
- **`rebuild_session_md` wrote every value unescaped.** It is the one writer nothing rewrites afterwards, so a quote there left a note broken for the rest of the session rather than for one hop.
- **The helpers did not load under zsh,** which is the shell the session-manager skill is documented to source them from. `BASH_SOURCE` is unset there, so the resolver was looked for in the caller's directory and silently never defined. Both files now fall back to `$0`.
- **Seeding a name at registration exempted every named session from the ghost-folder check,** which treated a non-empty `session_name` as proof that work happened. That inference was sound only while a finished conversation was the only thing that could set it. Since hooks never delete a folder, kb-lint is the only collector, so a failed launch would have accumulated permanently. The check no longer looks at the name; the transcript, the documents, the end time and the summary decide.
- **The start hook assumed the session's folder was under today's date** instead of resolving it, which the other three hooks already do. A `/clear` after midnight, or a reused `--session-id`, therefore checked a path that was not the session's folder: the "write only when absent" guard saw nothing, a second blank note appeared, and the note holding the real metadata was orphaned.
- **The one-shot derivation request could be spent without being made.** The stamp was written before the instruction was emitted, so a timeout or a jq failure consumed it, and since `startup` fires once per session id nothing could ask again. It is now written last. The gate also checks that the note has no tags, which the instruction had been asserting without verifying.
- **Declared delegation was recorded in one narrow window.** The launcher's name was resolved only while creating a note, so a session whose note already existed lost the relationship for good: the marker is gone by exit and nothing downstream can rediscover it. A session that is both forked and delegated now records both.
- **A wildcard mapping outranked a more specific exact one,** because specificity counted the trailing `*`. Since `project` decides where distilled knowledge is filed, that filed a whole tree under the wrong domain silently.
- **Two mappings the tool accepted could never match anything**: a prefix with a trailing slash, which is what shell completion produces, and a `*` anywhere but the end. The first is now normalised and the second refused. `--set-domain` without tags failed outright, which was the form the help text and the README both documented.
- **`--set` could overwrite keys with their own validated writers.** Setting the knowledge bank path through it skipped the directory check and left every hook reporting an unconfigured bank; setting the domain map replaced the object with a string, after which every directory resolved to empty with nothing to show why. Both are now refused with a pointer to the right command.
- **The unknown-property preserve loop dropped list values.** It kept only key lines, so an unknown list property survived as a bare null key with every item deleted. That is exactly the preservation ADR-0002 promises. Continuation lines now travel with their key.
- **Person-chosen names reached a `printf '%b'`.** A name containing `\c` truncated the note body and took the `## Transcript` pointer with it, which under the reference-only architecture is the only pointer to the conversation. The lineage section is assembled outside that expansion.
- **`validate_project` matched its argument as a regular expression,** so a legacy basename like `a.x` validated against the domain `a2x`.
- **`PLUGIN_CONFIG_FILE` was not exported** although the functions reading it were, so a child shell resolved every project to empty. `resolve_project.sh` also no longer clobbers a caller's `SCRIPT_DIR`.
- **ccfind showed nothing for an unnamed session** in an unmapped directory, since its label fell back to `project`. It now falls back to the directory the session ran in.
- **`schema_version` is `2.1`** on newly written notes, four properties having been added. Existing notes keep the version they were written with.
- **The regression suite gave false confidence.** It passed with the escaping made a no-op, with the fork detector's hardening removed, and with the terminal rename unscoped. Those three are now covered, along with the review's own findings, taking it from 74 assertions to 104. Two hygiene bugs fixed: one assertion was vacuous because `/tmp` is a symlink on macOS and `find` does not descend it, and the suite left per-session cache files in `/tmp` that could hand a stale path to the next run.

## [2.11.0] - 2026-09-14

### Changed
- **session-manager skill rewritten** against the skill-authoring guidance, 160 lines down to 93 plus a 50-line disclosed reference. The mandatory opening sequence now sits at the top rather than below all the reference material, where it had needed three separate emphatics to overcome its own placement. Its header also claimed "steps 1-4" while listing six, so which steps were mandatory was genuinely ambiguous.
- **Tag canonicalization disclosed** to `tag-canonicalization.md`. Only the tags branch reaches it, so setting a project or summary no longer carries it.
- **Description pruned** from 90 words to 36. It had one branch written five ways, which cost context on every turn without adding a trigger.
- **Leading words** replace restatement: *own* carries the boundary between the four properties the skill writes and the rest that the hooks manage, which had been stated in three places; *preflight* names the opening sequence; *canonical* replaces the prohibition against setting tags directly.
- **Prohibitions turned positive**, four down to zero, since naming a banned behaviour makes it more available rather than less.

### Added
- **A verifiable completion criterion for the terminal rename.** `rename_terminal_window` is best-effort and reports nothing, so a failed rename was silent and the skill could not tell done from not-done. It now reads the label back from Herdr or tmux and confirms it matches.

### Removed
- The Examples and Constraints sections, which restated the command form, the property table and the tag workflow already defined above them.

## [2.10.0] - 2026-09-14

### Fixed
- **Session folders are no longer deleted by a peer session.** `session_resume.sh` cleaned up "ghost" folders through a rendezvous file keyed by `md5(cwd)`. Because that key is shared by every session in a directory while the folder it removed belonged to a single session, any second session resuming or compacting in the same directory deleted a live session's folder. Confirmed collateral across the corpus was six real sessions, one of them 2709 lines and 442 turns, against one confirmed ghost caught. The rendezvous and the `rm -rf` are both gone; no hook deletes a session folder any more. See `docs/adr/0001-hooks-never-delete-session-folders.md`.
- **A lost note is now rebuilt mid-session, not only at session end.** `session_resume.sh` rebuilt only when the whole folder was missing, so a folder that survived as a shell (recreated by a later document write) kept a missing `session.md` for the rest of the session's life, which made the session-manager skill fail against it.
- **`session_end.sh` no longer files a recovered session under today's date with blank metadata.** It read the properties it wanted to preserve out of the very file that was missing, producing notes with empty `date`, `project`, `cwd` and `started_at`. It now reconstructs from the transcript and takes the date from the existing folder. Same fix in `pre_compact.sh`, which could record a compaction boundary into a freshly invented folder.
- **`/clear` no longer discards tags, summary and name.** `session_start.sh` also fires for `clear` with the same session id and rewrote the note unconditionally. It now writes only when the note is absent.
- **Hook timeouts were in the wrong units.** Values of `5000` and `30000` were written as milliseconds, but the field is seconds. Corrected to 5 and 10. Removed from `SessionEnd`, whose 1.5 second budget is fixed by the harness and cannot be raised by a plugin.

### Added
- **Forked sessions are registered.** New `fork` SessionStart matcher routed to `session_start.sh`. Previously a fork fired no matcher at all, so it got no folder at start and `session_end.sh` invented a bare one, which is what made forks look like empty duplicates of a real session.
- **`forked_from` frontmatter property**, derived from the parent's replayed folder marker in the fork's own transcript, and backfilled at session end because the transcript is written asynchronously and the fork-time scan can lose the race.
- **`resolve_session_folder`, `transcript_forked_from` and `rebuild_session_md`** in `skills/common/obsidian_helpers.sh`, shared by the resume, pre-compact and end hooks so all three agree on how a session folder is found and repaired. Timing comes from the transcript's birth time, which is the session's own start even for a fork, whose first records are its parent's replayed history.
- **kb-lint check 6, ghost session folders.** Collecting ghosts moved out of the hooks and into lint, on a signature no live session can match: a note nobody updated, no documents, no end time, older than a day, and a transcript that is absent or never grew. Reports by default and quarantines rather than deletes.

- **Regression suite** at `tests/hook-regression-suite.sh`, 25 cases against a scratch knowledge bank in a temp directory, never the real vault. Covers the failures above directly: a peer resuming in the same directory cannot delete another session's folder, a lost note is rebuilt without being refiled under today, `/clear` preserves tags and summary, a fork records its parent, and unknown frontmatter properties survive the end rewrite. Resolves the plugin from its own location, or from `PLUGIN=` to test an installed copy.

### Changed
- `session_end.sh` now preserves unknown frontmatter properties verbatim instead of rebuilding from a fixed list, so properties written by skills survive a rewrite.

## [2.9.0] - 2026-09-12

### Added
- **Herdr agent name**: Session names now also propagate to the Herdr *agent name* (`herdr agent rename`), not just the pane label. New `rename_herdr_agent()` helper in `skills/common/obsidian_helpers.sh`, called from `rename_terminal_window()`, so both session-manager step 4 and `session_resume.sh` pick it up. The name is sanitized to Herdr's `^[a-z][a-z0-9_-]{0,31}$` rule (lowercased, invalid runs collapsed to `-`, truncated to 32 chars); on `agent_name_taken` it retries once with a pane-id suffix (e.g. `-w2p5`). Best-effort: never fails the caller. Once named, other agents can address the session with `herdr agent prompt|wait|get <name>`.

## [2.8.0] - 2026-07-31

### Added
- **Herdr pane rename**: Session names now propagate to Herdr pane labels, not just tmux windows. New `rename_terminal_window()` helper in `skills/common/obsidian_helpers.sh` detects the environment (`$TMUX_PANE` / `$HERDR_PANE_ID`) and renames whichever container encloses the session — both when nested. Uses `herdr pane rename` over the socket API; resolves the binary via `command -v` with `~/.local/bin` fallback for minimal hook PATHs.

### Changed
- **session-manager step 4 + session_resume.sh**: Both now call the shared `rename_terminal_window()` helper instead of duplicating inline tmux commands.

## [2.7.0] - 2026-04-09

### Added
- **session-recap: Full Recap enforcement**: New "No Shortcuts" section — every recap executes all 5 phases completely. A daily log alone is not a recap.
- **session-recap: Batch Recap**: Guidance for processing multiple sessions chronologically — discover, triage, process per-session with full phases, parallelize independent projects, integrate once at end.
- **kb-lint: Fix step (Step 4)**: After reporting, offer resolution via AskUserQuestion — batch stub creation, alias resolution, template placeholder removal, index drift fix, or skip.
- **kb-lint: `references/fix-guide.md`**: Stub creation templates, classification heuristics, alias resolution, template cleanup details.
- **KB schema: Stub Documents section**: Explains lifecycle (stub → active/deleted), type inference, `> [!stub]` callout convention.

## [2.6.1] - 2026-04-09

### Fixed
- **kb-lint `set -e` incompatibility**: `extract_wikilinks()` uses `grep` which returns exit 1 on files with no WikiLinks, and `resolve_wikilink()` returns 1 for unresolvable links — both expected behaviors for lint but caused silent script exit under `set -e`. Added `|| true` guards in the pipeline and lint script calls.

## [2.6.0] - 2026-04-09

### Added
- **Session-manager AskUserQuestion**: All confirmations and prompts (tag suggestions, ambiguous requests, no-request invocations) use the `AskUserQuestion` tool for proper user input.

### Changed
- **Tmux window rename**: Now runs on every session-manager invocation regardless of user request (tags, summary, etc.), not just when customTitle changes. Disables tmux `automatic-rename` to prevent overwrite.

## [2.5.0] - 2026-04-08

### Changed
- **kb-ingest v1.1.0**: Refactored from single-mode to dual-mode skill (Quick + Study) based on real-world usage. Study mode adds theme-by-theme walkthrough with online research, three-layer KB output (source/digest/learning notes), and optional blog/slack synthesis. All decision points use AskUserQuestion tool. New `study` and `source` document types added to KB schema.

## [2.4.0] - 2026-04-08

### Added
- **Session-manager tag suggestions**: When setting tags, skill reads existing tags from ccfind cache and suggests reusing similar ones (e.g., `rule-forge` → `ruleforge`). Presents a confirmation table with usage counts before setting.
- **Session-manager customTitle auto-sync**: On every invocation, reads `/rename` customTitle from transcript via `read_custom_title()` and auto-sets `session_name` in session.md if missing or different.
- **Tmux window rename**: Session resume hook and session-manager skill rename the tmux window to `session_name`. Uses `$TMUX_PANE` for correct window targeting.
- **`read_custom_title()` helper**: New function in `obsidian_helpers.sh` — reads customTitle from transcript via reverse-scan. Uses cwd hash (not git repo root) matching Claude Code's project directory structure.

### Changed
- **Session folder lookup**: Replaced `find` (330ms on 500+ sessions) with temp file caching across hook lifecycle (<1ms). SessionStart writes path to `/tmp/second-brain-folder-$SESSION_ID`, other hooks read it back. Falls back to glob then mkdir.

### Fixed
- **SessionEnd hook timeout on large KBs**: `find` across 500+ session directories consumed 330ms (22% of 1.5s budget). Glob fallback takes 10ms; temp file takes <1ms.

## [2.3.0] - 2026-04-05

### Added
- **`_meta/index.md`**: Auto-generated content catalog covering all 188 KB documents, organized by project and type. Regenerated after every write operation via `generate_index.sh`.
- **`_meta/log.md`**: Chronological operation log tracking ingests, queries, lint passes, and index rebuilds via `append_kb_log()` in `obsidian_helpers.sh`.
- **`_meta/schema.md`**: Unified KB conventions file consolidating document types, frontmatter requirements, WikiLink standards, naming conventions, and operations reference.
- **kb-ingest skill**: Standalone source ingestion for articles, gists, docs, and URLs outside of Claude Code sessions. Interactive READ → DISCUSS → CREATE → INTEGRATE workflow following the LLM Wiki pattern.
- **kb-lint skill**: Knowledge bank health-check with 5 checks — broken WikiLinks, missing frontmatter, orphan documents, index drift, and stale content. Severity-graded reports at `_meta/lint-report-*.md`.
- **session-recap source detection**: Phase 1.4 scans session.md body sections (`## Generated Artifacts`, `## Plans`, `## Memory Snapshot`) and transcript for ingestible artifacts and references. Phase 2.4 plans which sources to ingest as KB docs.
- **ccfind `Ctrl-R`**: Refresh keybinding reloads session list without reopening fzf popup.

### Changed
- **knowledge-bank-lookup navigation**: "Index or MOC-First" strategy — `_meta/index.md` as fallback for projects without MOCs (CC, supply-opt).
- **knowledge-bank-lookup query write-back**: After high-value lookups, offer to file the synthesis as a KB document via kb-ingest workflow.
- **session-recap Phase 3 priority order**: Expanded from 5 to 7 levels — artifact-derived docs (5-8 WikiLinks) and reference-derived docs (5-8 WikiLinks) inserted at priorities 4-5.
- **session-recap Phase 5**: Added steps 5.2 (regenerate `_meta/index.md`) and 5.3 (append operation log).
- **Tiered WikiLink minimums**: Session-derived docs keep 10-15; ingested/artifact/reference docs require 5-8. `count_wikilinks.sh` accepts optional `min-links` parameter.

### Notes
- Inspired by [Karpathy's LLM Wiki gist](https://gist.github.com/karpathy/442a6bf555914893e9891c11519de94f)
- All changes are backward-compatible with existing KB documents

## [2.2.0] - 2026-03-22

### Changed
- **Reference-only session architecture**: Hooks no longer copy transcripts, agents, or plans into `segment-*` directories. `session.md` stores a `transcript_source` frontmatter property pointing to the original transcript at `~/.claude/projects/`. Eliminates ~99.8% of `_sessions/` storage overhead.
- **SessionEnd performance fix**: Removed 3 full-file grep operations (agents, plans, customTitle) that exceeded the 1.5s `CLAUDE_CODE_SESSIONEND_HOOKS_TIMEOUT_MS` cap. CustomTitle extraction now uses `tail -r` reverse-scan (14ms vs 322ms on 42MB transcripts).
- **PreCompact hook**: Replaced segment copying with a `compaction-points.txt` sidecar file that records line count + timestamp per compaction boundary.
- **session-recap Phase 1.1**: Reads `transcript_source` from session.md frontmatter first; falls back to `segment-*/transcript.jsonl` walking for old sessions.
- **SessionStart matchers**: Added `clear` and `compact` matchers for `/clear` and post-compaction events.

### Added
- **ccfind `--by-name` / `Ctrl-N`**: Browse only named sessions (sessions with `session_name` set via `/rename`). Replaces the old `--by-task-tag` mode.

### Removed
- **`task_tag` property**: Merged into `session_name` + `tags`. In practice, `task_tag` was identical to `session_name` in most sessions (one task = one session). Use `tags` for grouping related sessions.
- **ccfind `--by-task-tag` / `--task-tags`**: Replaced by `--by-name` / `Ctrl-N`.

### Fixed
- **SessionEnd hook cancelled**: Root-caused the "Hook cancelled" error — `CLAUDE_CODE_SESSIONEND_HOOKS_TIMEOUT_MS` (default 1.5s) silently caps per-hook `timeout` settings in hooks.json.

## [2.1.0] - 2026-03-06

### Added
- **Auto memory snapshot**: SessionEnd hook copies `~/.claude/projects/{hash}/memory/` to session folder, with `## Memory Snapshot` section in session.md body
- **Session-manager skill**: `project` is now a customizable property (was hook-only); skill shows current session info on every invocation
- **ccfind**: Shell + fzf tool for searching and resuming sessions by metadata (`--by-tag`, `--by-task-tag`, keybindings for resume and open docs)

### Changed
- **session-recap v3.1.0**: Reads session.md as hub for metadata and content discovery; adds `session-folder` back-reference to all recap-created KB docs

### Removed
- **`generated_artifacts` property**: Dead placeholder — initialized but never populated

## [2.0.0] - 2026-01-12

### Added
- **Centralized session management**: Hooks for SessionStart, SessionEnd, PreCompact, and Resume
- **session.md**: Obsidian hub note with YAML frontmatter replaces `session-info.json` as single source of truth
- **Obsidian CLI integration**: All session note creation and property updates via CLI
- **Session-manager skill**: Tag sessions with `task_tag`, `tags`, and `summary` via Obsidian CLI
- **Dataview MOC**: `_sessions/MOC-Sessions.md` for task-first session browsing
- **Ghost cleanup**: Resume hook detects and removes ghost folders created by startup matcher firing during resume
- **hookSpecificOutput schema**: SessionStart hooks inject docs path into system prompt

### Fixed
- Obsidian datetime format: removed `Z` suffix for compatibility
- Empty list placeholders: skip `type="list"` with empty value to avoid `[""]`
- Obsidian CLI stdout pollution: redirect writes, filter loading messages on reads
- Obsidian app launches on CLI use: hide window via osascript after create

## [1.0.0] - 2026-01-08

### Added
- **session-recap skill**: Distill Claude Code sessions into knowledge bank documents (concepts, components, best practices, reflections, daily logs)
- **knowledge-bank-lookup skill**: Retrieve relevant context from knowledge bank with reflections-first strategy and WikiLink DFS traversal
- **Plugin configuration**: `~/.claude/plugins/config/second-brain/config.json` for knowledge bank path
- **Knowledge bank structure**: Projects, daily logs, sessions, index with Obsidian vault support

---

## Skill Changelogs

| Skill | Changelog |
|-------|-----------|
| session-recap | `skills/session-recap/CHANGELOG.md` |
| knowledge-bank-lookup | `skills/knowledge-bank-lookup/CHANGELOG.md` |
