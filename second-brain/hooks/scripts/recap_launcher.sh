#!/bin/bash
# recap_launcher.sh - start a recap in a session of its own.
#
#   recap_launcher.sh --manual <subject_session_folder>
#
# A recap must run in a dedicated recap session that carries SECOND_BRAIN_RECAP_OF
# from its very first process, so SessionStart registers it and SessionEnd exempts it
# whether or not the recap finishes (ADR-0003). Typing the slash command into a working
# session cannot give it that: either the working session stays unmarked and is itself
# recapped afterwards, or the skill marks the note it is running in and that session's
# real work is written off as exempt. Hence a launcher.
#
# Two ways in, one path per terminal host (GLOSSARY.md: Terminal host):
#
#   --manual <folder>   a person asking for a recap or a retry. Talks to the terminal:
#                       opens a pane under Herdr or a tab in Rex, prints a paste-able
#                       command elsewhere.
#   --auto <folder>     the SessionEnd hook, when auto_recap is `on`. Has no terminal to
#                       talk to, so everything it would say goes to the subject's
#                       recap.log, and without a terminal host it does nothing at all:
#                       the subject stays `requested` and the start-of-session notice
#                       covers it.
#
# Under the Herdr TUI the pane is driven with `herdr`; under the Herdr app, with `hc`
# (ADR-0011); in Rex, with `rex`. The rule is the same in all three: run where the shell is
# free, otherwise beside it, which under the app means a worker with no pane and in Rex a
# tab of its own.
#
# There is deliberately no project precondition. The recap is where the domain for
# work in an unmapped directory is decided, so refusing to launch without one would
# block the value on the only thing that can supply it (ADR-0006). A recap that still
# cannot place the work proposes a new domain in its own pane (ADR-0007), and failing
# that marks the subject failed so the notice asks a person.
#
# Exit: 0 launched, command printed, or deliberately did nothing; 2 usage or no subject.

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
PLUGIN_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
source "$PLUGIN_ROOT/skills/common/get_kb_path.sh"
source "$PLUGIN_ROOT/skills/common/obsidian_helpers.sh"

usage() {
    cat >&2 <<'USAGE'
Usage: recap_launcher.sh --manual <subject_session_folder>
       recap_launcher.sh --auto   <subject_session_folder>

Starts a recap of that session in a session of its own. Under the Herdr TUI, the
Herdr app or Rex it runs in the pane you left, or beside it; anywhere else --manual
prints the command to paste into a terminal and --auto does nothing, leaving the
start-of-session notice to ask.
USAGE
    exit 2
}

MODE=""
SUBJECT=""
while [ $# -gt 0 ]; do
    case "$1" in
        --manual) MODE="manual" ;;
        --auto)   MODE="auto" ;;
        -*)       printf 'recap_launcher.sh: unknown option: %s\n' "$1" >&2; usage ;;
        *)        [ -z "$SUBJECT" ] && SUBJECT="$1" || usage ;;
    esac
    shift
done

[ -n "$MODE" ] && [ -n "$SUBJECT" ] || usage

# The notice prints folder paths with a trailing slash and a person may paste one.
while [ "${SUBJECT%/}" != "$SUBJECT" ] && [ "$SUBJECT" != "/" ]; do SUBJECT="${SUBJECT%/}"; done
# Absolute from here on, because this string outlives the directory it was typed in. The
# child changes into the vault before it uses it, and every path built from it afterwards —
# recap.log, the note it reads, the folder it hands the status writer — would then resolve
# against the vault instead. A relative path that happens to exist under the vault too is
# the bad case: no error, just a different session's note being written.
case "$SUBJECT" in /*) ;; *) SUBJECT="$PWD/$SUBJECT" ;; esac

if [ ! -f "$SUBJECT/session.md" ]; then
    printf 'recap_launcher.sh: no session note at %s/session.md\n' "$SUBJECT" >&2
    exit 2
fi

# Under --auto there is no terminal to talk to. The hook that started this is already
# gone, and this process is detached with its stdio closed, so anything printed would
# vanish. The subject's recap.log is the record instead, and it is the same file the
# child and the status writer append to, so one file tells the whole story of a recap.
LOG="$SUBJECT/recap.log"
say() {
    if [ "$MODE" = "auto" ]; then
        printf '%s launcher %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$*" >> "$LOG" 2>/dev/null || true
    else
        printf '%s\n' "$*"
    fi
}
# A failure a person needs to see. Under --manual it goes to stderr with the paste-able
# command; under --auto it is logged and the subject simply stays `requested`, which the
# notice already lists, so a failed automatic launch degrades to the manual flow.
fail() {
    if [ "$MODE" = "auto" ]; then
        printf '%s launcher failed: %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$*" >> "$LOG" 2>/dev/null || true
        exit 0
    fi
    printf 'recap_launcher.sh: %s\n' "$*" >&2
    exit 2
}

# Only --auto has a parent worth waiting for: it runs from the ending session's own hook,
# where CLAUDE_PID is that session's process (verified present in the hook environment).
# Under --manual the invoking shell is not the subject, so there is nothing to wait for.
PARENT_PID=""
[ "$MODE" = "auto" ] && PARENT_PID="${CLAUDE_PID:-}"

# One name for the pane, the Herdr agent, the session and its note, computed here so
# every one of them agrees. An unnamed subject still yields something identifiable.
SUBJECT_NAME=$(read_frontmatter_prop "$SUBJECT/session.md" "session_name")
if [ -n "$SUBJECT_NAME" ]; then
    NAME="recap-$SUBJECT_NAME"
else
    NAME="recap-$(basename "$SUBJECT" | cut -c1-8)"
fi
# Herdr's agent rule: lowercase, invalid runs collapsed, 32 characters. Applied here
# too so the -n name, the pane label and the agent name are the same string.
NAME=$(printf '%s' "$NAME" | tr '[:upper:]' '[:lower:]' \
    | sed -E 's/[^a-z0-9_-]+/-/g; s/^[^a-z]+//' | cut -c1-32 | sed -E 's/-+$//')
[ -n "$NAME" ] || NAME="recap-session"

CHILD="$PLUGIN_ROOT/hooks/scripts/recap_child.sh"

# The markers travel inline on the command, never through the pane's environment.
# Herdr's --env "adds or replaces that variable in the new root shell", so a marker
# passed that way outlives this recap: every later claude started in that pane would
# register as a recap session and be stamped exempt at its own exit, losing its work.
# %q throughout, because a vault path may contain a space or a quote.
# SECOND_BRAIN_PARENT_PID travels too, and is empty under --manual because there is no
# dying session to wait for. It is what the child's parent-exit wait reads, and Stage 2's
# --auto is where that matters: launched from the end hook, the subject's process is
# still flushing its transcript, and without this the child would start reading a file
# that is still being written.
CMD=$(printf 'SECOND_BRAIN_RECAP_OF=%q SECOND_BRAIN_RECAP_NAME=%q SECOND_BRAIN_PARENT_PID=%q SECOND_BRAIN_PLUGIN_ROOT=%q bash %q %q' \
    "$SUBJECT" "$NAME" "${PARENT_PID:-}" "$PLUGIN_ROOT" "$CHILD" "$SUBJECT")

HERDR_BIN=$(herdr_bin)
HOST=$(terminal_host)

# Without a terminal host there is no pane to open. A person gets the command to run; the
# hook gets nothing at all, deliberately, because `on` degrading to `notify` is the
# documented behaviour and a half-started recap would be worse than none. The subject is
# already stamped `requested` by this point, so the notice covers it either way.
if [ "$HOST" = "none" ]; then
    if [ "$MODE" = "auto" ]; then
        say "no terminal host to open a session in, leaving the subject requested for the notice"
        exit 0
    fi
    KB_PATH=$(get_kb_path 2>/dev/null) || KB_PATH=""
    echo "Not running under the Herdr TUI, the Herdr app or Rex. Run this in a new terminal:"
    echo ""
    [ -n "$KB_PATH" ] && echo "  cd $(printf '%q' "$KB_PATH") && $CMD" || echo "  $CMD"
    exit 0
fi

KB_PATH=$(get_kb_path 2>/dev/null)
[ -n "$KB_PATH" ] || fail "knowledge bank not configured"

# ── The Herdr app: the same rule, through hc (ADR-0011) ──────────────────────────
# An app pane is an hc terminal, and the app's window lives on another machine: nothing
# here can split a pane, and nothing needs to. The pane you left is $HC_TERMINAL_ID and
# comes back to its shell prompt when the session exits, so a recap is typed into it with
# `hc send`, which hands a shell its text raw. When that pane is busy the recap runs as a
# worker of its own: an hc terminal with no pane, listed in the app's agents sidebar and
# opened in peek from there.
#
# "Free" is `hc get`'s own fact, the foreground process being the pane's root shell, read
# by hc_terminal_state. Under --manual from inside a Claude session the foreground is that
# claude, so the pane reads busy and the recap becomes a worker, which is right.
if [ "$HOST" = "herdr-app" ]; then
    HC_BIN=$(hc_bin)
    STATE=$(hc_terminal_state "$HC_TERMINAL_ID")
    if [ "$MODE" = "auto" ]; then
        # The same bounded wait as the TUI path below, for the same reason: this process
        # descends from the ending session's claude, which still holds the pane's foreground
        # on the first read. Validated, like the TUI's.
        ATTEMPTS="${SECOND_BRAIN_PANE_WAIT_ATTEMPTS:-20}"
        case "$ATTEMPTS" in ''|*[!0-9]*) ATTEMPTS=20 ;; esac
        i=0
        while [ "$STATE" = "busy" ] && [ "$i" -lt "$ATTEMPTS" ]; do
            sleep 0.5
            i=$(( i + 1 ))
            STATE=$(hc_terminal_state "$HC_TERMINAL_ID")
        done
    fi
    if [ "$STATE" = "free" ]; then
        if [ "$MODE" = "auto" ]; then
            # `hc send` pastes the text and presses Enter once nobody has typed for about
            # three seconds. A shell gets it as typed: the <hc> tag hc wraps around a
            # message is added only for a program that reports status, and a shell reports
            # none, which is also why a slash command can never be sent this way (the exit
            # watcher types with `hc keys`). What reads as free here is what reads as free
            # under the TUI, a line typed but not entered included, and it is left alone for
            # the same reason: the shell reports a command it cannot find, the subject stays
            # `requested`, the notice offers it.
            if ! "$HC_BIN" send "$HC_TERMINAL_ID" "$CMD" >/dev/null 2>&1; then
                fail "could not start the recap in terminal $HC_TERMINAL_ID"
            fi
            say "reusing terminal $HC_TERMINAL_ID for $NAME"
            exit 0
        fi
        # --manual at a prompt: become the recap, exactly as under the TUI.
        echo "Recapping $(basename "$SUBJECT") as $NAME in this pane"
        export SECOND_BRAIN_RECAP_OF="$SUBJECT"
        export SECOND_BRAIN_RECAP_NAME="$NAME"
        export SECOND_BRAIN_PARENT_PID="$PARENT_PID"
        export SECOND_BRAIN_PLUGIN_ROOT="$PLUGIN_ROOT"
        exec bash "$CHILD" "$SUBJECT"
    fi
    # Busy or gone: a worker. --no-notify, because hc otherwise types a note about the
    # worker into its parent, and the parent here is a shell prompt, where a note runs as a
    # command, or a session that did not ask. --outlive-parent, because the parent's program
    # is the pane's shell: without it, closing the pane you left would end the recap
    # mid-write. --cwd is the vault, for the reason the TUI split gives it. $CMD travels as
    # one string, which hc runs under the shell, so the markers stay inline and the worker
    # gets the core's environment and nothing of ours. A name is unique among live
    # terminals; a taken one is retried once with a suffix, since the session is named by
    # -n either way.
    #
    # Nothing of ours but the PATH, which travels inline ahead of the markers. The core's
    # PATH may hold no claude: measured on one host on 2026-11-11, a worker printed
    # "claude: NOT FOUND", since the core had been restarted from a login whose PATH
    # lacked claude's folder. The child starts claude by name, so with this launcher's PATH
    # it finds the claude this launcher would. Only the worker needs it: a command typed
    # into a pane, or printed for a person, runs in a shell that has a PATH of its own.
    WORKER_CMD=$(printf 'PATH=%q %s' "$PATH" "$CMD")
    WORKER=""
    RUN_JSON=""
    RUN_ERR="${TMPDIR:-/tmp}/recap-launcher-$$.err"
    for TRY in "$NAME" "$(printf '%s' "$NAME" | cut -c1-30)-2"; do
        RUN_JSON=$("$HC_BIN" run --json --bg --no-notify --outlive-parent --name "$TRY" \
            --cwd "$KB_PATH" -- "$WORKER_CMD" 2>"$RUN_ERR")
        WORKER=$(printf '%s' "$RUN_JSON" | jq -r '.address // empty' 2>/dev/null)
        [ -n "$WORKER" ] && break
        printf '%s %s' "$RUN_JSON" "$(cat "$RUN_ERR" 2>/dev/null)" | grep -q name_taken || break
    done
    if [ -z "$WORKER" ]; then
        RUN_STDERR=$(cat "$RUN_ERR" 2>/dev/null)
        rm -f "$RUN_ERR"
        if [ "$MODE" = "auto" ]; then
            fail "could not start a worker; hc said: $RUN_JSON $RUN_STDERR"
        fi
        printf 'recap_launcher.sh: could not start a worker; hc said: %s %s\n' \
            "$RUN_JSON" "$RUN_STDERR" >&2
        echo "Run this in a new terminal instead:" >&2
        echo "  cd $(printf '%q' "$KB_PATH") && $CMD" >&2
        exit 2
    fi
    rm -f "$RUN_ERR"
    if [ "$MODE" = "auto" ]; then
        say "started $NAME in hc terminal $WORKER (no pane; it is in the agents sidebar)"
    else
        echo "Recapping $(basename "$SUBJECT") as $NAME in hc terminal $WORKER"
        echo "  it has no pane: open it from the Herdr app's agents sidebar, or hc attach $WORKER"
    fi
    exit 0
fi

# ── Rex: the same rule, through rex ──────────────────────────────────────────────
# A pane of Rex is $REX_BLOCK, and Rex answers the app's question the same way: `rex block
# call process` names the pane's root program `child` and whatever holds the terminal
# `foreground`, and a shell at its prompt is both (measured on Rex 1.0.2: a zsh at its prompt
# reports itself twice; a running job, or claude, holds the foreground). Two answers are Rex's
# own. A tab can start its program with no shell, as the tab below does, and then a claude is
# the root and the foreground at once. And on macOS a login shell runs under login, which Rex
# reports as the root, with the shell in the foreground and login its one ancestor. So free is a
# shell in the foreground with nothing but login between it and the pane's root.
#
# Free, the recap is typed into that shell with `rex send --submit`, which pastes the text and
# presses Enter as one input. Busy or gone, it opens in a tab of its own in the same Rex
# session: unfocused, so the tab in front stays in front; with no shell, so nothing a login
# shell's startup does runs first, and the tab closes itself when the recap types /exit; in
# the vault, for the reason the TUI split gives it. The markers and this launcher's PATH travel
# inline on its command, as for the app's worker: the tab gets the Rex server's environment and
# nothing of ours.
#
# Every call takes --autostart=false, so a Rex server that is down is an error here (exit 4),
# never a server that a hook started; a pane or a Rex session that is gone exits 3. And each
# call names its Rex session, because without -s Rex looks for a pane only in the caller's.
if [ "$HOST" = "rex" ]; then
    REX_BIN=$(rex_bin)
    rexq() { "$REX_BIN" --autostart=false "$@"; }
    # A failure under --manual hands the person the command, as the other two hosts do.
    rex_fail() {
        [ "$MODE" = "auto" ] && fail "$1"
        printf 'recap_launcher.sh: %s\n' "$1" >&2
        echo "Run this in a new terminal instead:" >&2
        echo "  cd $(printf '%q' "$KB_PATH") && $CMD" >&2
        exit 2
    }
    # Read first, while the pane is sure to be there: under --auto this process descends from
    # the ending session's claude, which still holds it. The tab below needs it once the pane
    # has gone, which is when a person closed the tab they left.
    REX_SESSION_ID=$(rexq block inspect "$REX_BLOCK" --json 2>/dev/null \
        | jq -r '.session_id // empty' 2>/dev/null)
    rex_pane_state() {   # free | busy | gone
        local out child cname fg fname nanc anc0 want
        out=$(rexq block call ${REX_SESSION_ID:+-s "$REX_SESSION_ID"} -b "$REX_BLOCK" process 2>/dev/null) \
            || { printf 'gone\n'; return; }
        { IFS= read -r child; IFS= read -r cname; IFS= read -r fg; IFS= read -r fname
          IFS= read -r nanc; IFS= read -r anc0; } < <(printf '%s' "$out" | jq -r '
            .child.pid // "", .child.name // "", .foreground.pid // "", .foreground.name // "",
            ((.ancestors // []) | length), ((.ancestors // [])[0].pid // "")' 2>/dev/null)
        [ -n "$child" ] || { printf 'gone\n'; return; }
        # --manual runs IN that pane, so free is our own group holding it, as under the TUI.
        if [ "$MODE" = "manual" ]; then
            want=$(ps -o pgid= -p $$ 2>/dev/null | tr -d ' ')
            if [ -n "$want" ] && [ "$fg" = "$want" ]; then printf 'free\n'; else printf 'busy\n'; fi
            return
        fi
        case "$fname" in
            bash|zsh|sh|dash|fish|ksh|mksh|tcsh|csh) ;;
            *) printf 'busy\n'; return ;;
        esac
        if [ "$fg" = "$child" ] || { [ "$cname" = login ] && [ "$nanc" = 1 ] && [ "$anc0" = "$child" ]; }; then
            printf 'free\n'
        else
            printf 'busy\n'
        fi
    }
    STATE=$(rex_pane_state)
    if [ "$MODE" = "auto" ]; then
        # The other hosts' bounded wait, for their reason: the ending session's claude still
        # holds the pane on the first read. Validated, like theirs.
        ATTEMPTS="${SECOND_BRAIN_PANE_WAIT_ATTEMPTS:-20}"
        case "$ATTEMPTS" in ''|*[!0-9]*) ATTEMPTS=20 ;; esac
        i=0
        while [ "$STATE" = "busy" ] && [ "$i" -lt "$ATTEMPTS" ]; do
            sleep 0.5
            i=$(( i + 1 ))
            STATE=$(rex_pane_state)
        done
    fi
    if [ "$STATE" = "free" ]; then
        if [ "$MODE" = "auto" ]; then
            # A line typed but not entered reads as free here as on the other hosts, and is left
            # alone for their reason: the shell reports a command it cannot find, the subject
            # stays `requested` and the notice offers it.
            if ! rexq send ${REX_SESSION_ID:+-s "$REX_SESSION_ID"} -b "$REX_BLOCK" --submit "$CMD" >/dev/null 2>&1; then
                fail "could not start the recap in pane $REX_BLOCK"
            fi
            say "reusing pane $REX_BLOCK for $NAME"
            exit 0
        fi
        # --manual at a prompt: become the recap, exactly as under the TUI.
        echo "Recapping $(basename "$SUBJECT") as $NAME in this pane"
        export SECOND_BRAIN_RECAP_OF="$SUBJECT"
        export SECOND_BRAIN_RECAP_NAME="$NAME"
        export SECOND_BRAIN_PARENT_PID="$PARENT_PID"
        export SECOND_BRAIN_PLUGIN_ROOT="$PLUGIN_ROOT"
        exec bash "$CHILD" "$SUBJECT"
    fi
    [ -n "$REX_SESSION_ID" ] \
        || rex_fail "pane $REX_BLOCK is gone, and with it the Rex session to open a tab in"
    # Started by this bash's own path: with no shell there is no PATH lookup to rely on.
    TAB_CMD=$(printf 'PATH=%q %s' "$PATH" "$CMD")
    TAB_ERR="${TMPDIR:-/tmp}/recap-launcher-$$.err"
    TAB_JSON=$(rexq window new -s "$REX_SESSION_ID" "$NAME" --focus=false --shell none \
        --cwd "$KB_PATH" --json -- "$BASH" -c "$TAB_CMD" 2>"$TAB_ERR")
    TAB_RC=$?
    NEW_PANE=$(printf '%s' "$TAB_JSON" | jq -r '.block_ids[0] // empty' 2>/dev/null)
    if [ -z "$NEW_PANE" ]; then
        case "$TAB_RC" in
            3) WHY="the Rex session is gone (exit 3)" ;;
            4) WHY="Rex's server did not answer (exit 4)" ;;
            *) WHY="rex said: $TAB_JSON $(cat "$TAB_ERR" 2>/dev/null) (exit $TAB_RC)" ;;
        esac
        rm -f "$TAB_ERR"
        rex_fail "could not open a tab in Rex session $REX_SESSION_ID: $WHY"
    fi
    rm -f "$TAB_ERR"
    if [ "$MODE" = "auto" ]; then
        say "started $NAME in a new tab of Rex session $REX_SESSION_ID (pane $NEW_PANE)"
    else
        echo "Recapping $(basename "$SUBJECT") as $NAME in a new tab of this Rex session (pane $NEW_PANE)"
    fi
    exit 0
fi

# ── The Herdr TUI, through herdr ──────────────────────────────────────────────────

# ── Where to run it: in this pane, or beside it ──────────────────────────────────
# One rule for both modes: run where the shell is free, otherwise beside it. A person
# leaves a pane sitting at its prompt after exiting a session, so that pane is the natural
# home for that session's recap, and a new pane per recap is clutter reuse removes.
#
# "Free" is Herdr's own definition of an available shell pane, read from `pane
# process-info` rather than guessed from a prompt pattern: `foreground_process_group_id` is
# the process group that currently owns the pane's terminal, `shell_pid` its root shell.
# `agent start` decides availability from the same fact, but cannot be used here because it
# has no way to carry the child's inline markers, so reuse is a `pane run` after the check.
#
# What that group is compared against differs by mode, because our own position differs:
#
#   --auto   is detached in a session of its own, so nothing of ours is in that pane. Free
#            means the foreground group is the pane's own shell: nothing running, at a
#            prompt. Measured: an idle pane reports fg group == shell_pid and exactly one
#            foreground process, zsh.
#   --manual is running IN that pane, so the shell's own group is exactly what a free pane
#            does NOT report — we are holding the foreground ourselves. Free means the
#            foreground group is ours. Measured: a script typed at a zsh prompt is the
#            tty's foreground group leader (pgid == tpgid), while the same script run
#            through a Claude session's Bash tool sits in its own group beneath claude, and
#            claude's group holds the foreground. Comparing against shell_pid here would
#            call every manual launch busy and leave the inline path unreachable.
pane_state() {   # free | busy | gone
    local pane="$1" fg shell nproc want
    { IFS= read -r fg; IFS= read -r shell; IFS= read -r nproc; } \
        < <("$HERDR_BIN" pane process-info --pane "$pane" 2>/dev/null \
        | jq -r '.result.process_info.foreground_process_group_id // "",
                 .result.process_info.shell_pid // "",
                 (.result.process_info.foreground_processes | length)' 2>/dev/null)
    # A closed pane answers nothing. Distinguished from busy because there is no point
    # waiting for a pane that no longer exists, and because the split below will fail
    # against it too, which is what leaves the subject `requested` for the notice.
    [ -n "$fg" ] || { printf 'gone\n'; return; }
    # Whose group has to hold the pane for it to count as free: the pane's own shell when
    # we are outside it, our own group when we are the thing standing in it.
    if [ "$MODE" = "auto" ]; then
        want="$shell"
        # Second half of the rule, and it only means anything on this side. A shell hands
        # each job its own process group, so a shell that owns the foreground normally owns
        # it alone; a second process in there is something running without a group of its
        # own, and the pane is busy however the group ids compare. Under --manual the group
        # is ours and holds us, so counting would only be counting ourselves.
        # `-le 1` rather than `-eq 1`: a build that does not report the list at all answers
        # zero, and a missing field should not quietly switch reuse off.
        case "$nproc" in
            ''|*[!0-9]*) : ;;
            *) [ "$nproc" -le 1 ] || { printf 'busy\n'; return; } ;;
        esac
    else
        want=$(ps -o pgid= -p $$ 2>/dev/null | tr -d ' ')
    fi
    if [ -n "$want" ] && [ "$fg" = "$want" ]; then printf 'free\n'; else printf 'busy\n'; fi
}

# Under --auto the pane is certain to be busy at this instant, and waiting is not
# optional. This process was spawned by the ending session's own SessionEnd hook, so it is
# a descendant of that session's claude, so claude is still alive, so claude's process
# group still owns the pane's terminal. Measured directly: CLAUDE_PID in the hook
# environment is the very number `pane process-info` reports as
# foreground_process_group_id, and shell_pid is its parent. A single check here would
# therefore read `busy` every time and reuse would never once engage — the plan's
# assumption that this process already waits for the parent was wrong, the child is what
# waits. So wait for the pane itself to come free, which is the condition the decision
# actually needs and is true only once claude has released the terminal.
#
# Bounded, because a person who exits a session and immediately starts something else in
# that pane must not hold the recap up: when the window closes on a still-busy pane the
# split below runs, exactly as before reuse existed. Off the hook's clock either way —
# this process is detached and nothing is waiting on it.
#
# The child keeps its own parent-exit wait, and it is still load-bearing: that timeout is
# reached precisely when the pane never came free, which is when claude may still be alive
# and the transcript still being written.
STATE=$(pane_state "$HERDR_PANE_ID")
if [ "$MODE" = "auto" ]; then
    # Validated, not trusted, and for a specific reason: an unusable value makes `-lt` fail
    # with "integer expression expected", the body never runs, and the wait silently
    # collapses to the single check this whole passage exists to avoid — with the complaint
    # going to the /dev/null this process was detached onto, so nothing would record it.
    ATTEMPTS="${SECOND_BRAIN_PANE_WAIT_ATTEMPTS:-20}"
    case "$ATTEMPTS" in ''|*[!0-9]*) ATTEMPTS=20 ;; esac
    i=0
    while [ "$STATE" = "busy" ] && [ "$i" -lt "$ATTEMPTS" ]; do
        sleep 0.5
        i=$(( i + 1 ))
        STATE=$(pane_state "$HERDR_PANE_ID")
    done
fi

if [ "$STATE" = "free" ]; then
    if [ "$MODE" = "auto" ]; then
        # Nothing is renamed here. The pane still carries the subject's name, and the recap
        # session's own SessionStart renames pane and agent to the recap name just as it
        # does in a split; claiming the label before anything ran would tell a watcher the
        # wrong thing if the hand-off failed.
        #
        # One risk reuse adds that a fresh pane did not have: `pane run` submits text to
        # that shell, and several things a person would call busy read as free here, because
        # `process-info` reads processes and not the line editor or the job table. A prompt
        # with something typed at it but not yet entered looks exactly like an empty one. So
        # does a suspended job: Ctrl-Z hands the terminal back, so the foreground group is
        # the shell again and holds only the shell. So does anything the shell runs inside
        # its own group rather than a job of its own — a shell function, a compound command,
        # a `read` prompt. In each case the text lands somewhere it does nothing.
        # Left alone deliberately: the shell reports a command it cannot find, the subject
        # stays `requested` and the next notice offers it, so the failure is visible and
        # costs a recap rather than any data. Clearing the line first would start the recap
        # by throwing away what they were typing, which is worse than the notice.
        if ! "$HERDR_BIN" pane run "$HERDR_PANE_ID" "$CMD" >/dev/null 2>&1; then
            fail "could not start the recap in pane $HERDR_PANE_ID"
        fi
        say "reusing pane $HERDR_PANE_ID for $NAME"
        exit 0
    fi
    # --manual at a prompt: become the recap. No Herdr call at all, so there is no pane
    # hand-off left to fail, and the pane returns to its prompt when the recap ends.
    # Exported rather than quoted onto a command line: there is no shell in between to
    # quote for, which removes the only place a vault path with a space could break.
    echo "Recapping $(basename "$SUBJECT") as $NAME in this pane"
    export SECOND_BRAIN_RECAP_OF="$SUBJECT"
    export SECOND_BRAIN_RECAP_NAME="$NAME"
    export SECOND_BRAIN_PARENT_PID="$PARENT_PID"
    export SECOND_BRAIN_PLUGIN_ROOT="$PLUGIN_ROOT"
    exec bash "$CHILD" "$SUBJECT"
fi

# stdout and stderr are kept apart: the response is parsed as JSON, and one deprecation
# notice or auth warning on stderr would otherwise prefix the document, make jq fail, and
# send this down the error path below — after the pane had already been created, leaving
# an orphan behind.
PANE_ERR="${TMPDIR:-/tmp}/recap-launcher-$$.err"
PANE_JSON=$("$HERDR_BIN" pane split --pane "$HERDR_PANE_ID" --direction right \
    --no-focus --cwd "$KB_PATH" 2>"$PANE_ERR")
NEW_PANE=$(printf '%s' "$PANE_JSON" \
    | jq -r '.result.pane.pane_id // .result.pane_id // empty' 2>/dev/null)

if [ -z "$NEW_PANE" ]; then
    PANE_STDERR=$(cat "$PANE_ERR" 2>/dev/null)
    rm -f "$PANE_ERR"
    if [ "$MODE" = "auto" ]; then
        fail "could not open a pane; herdr said: $PANE_JSON $PANE_STDERR"
    fi
    printf 'recap_launcher.sh: could not open a pane; herdr said: %s %s\n' \
        "$PANE_JSON" "$PANE_STDERR" >&2
    echo "Run this in a new terminal instead:" >&2
    echo "  cd $(printf '%q' "$KB_PATH") && $CMD" >&2
    exit 2
fi
rm -f "$PANE_ERR"

# The split returns as soon as the pane exists, which is before its shell can accept
# text: `pane run` submits text plus Enter to that shell, and text sent too early is
# simply lost, leaving a correctly labelled pane sitting at an empty prompt. Under --auto
# nobody is watching to notice. `pane process-info` reports a shell_pid once the shell is
# up, which is a fact about the pane rather than a guess at what a prompt looks like, so
# it works whatever shell and theme the user has.
#
# This is off the hook's clock: the launcher is detached by now, so waiting costs nothing
# that anyone is waiting on.
READY=""
i=0
while [ "$i" -lt 60 ]; do
    if [ -n "$("$HERDR_BIN" pane process-info --pane "$NEW_PANE" 2>/dev/null \
                | jq -r '.result.process_info.shell_pid // empty' 2>/dev/null)" ]; then
        READY=1
        break
    fi
    sleep 0.1
    i=$(( i + 1 ))
done
[ -n "$READY" ] || say "pane $NEW_PANE never reported a shell after 6 s, sending anyway"

# Label the pane before anything runs in it, so a person watching sees what it is.
# Never rename_terminal_window: under --auto this runs in the dying parent's
# environment, where that helper would rename the parent's own pane.
"$HERDR_BIN" pane rename "$NEW_PANE" "$NAME" >/dev/null 2>&1 || true

# Checked, like the split above. Reporting a recap as started when the hand-off failed
# leaves an empty pane open and the subject sitting at `requested`, with the notice
# repeating the same row every session and nothing saying why.
if ! "$HERDR_BIN" pane run "$NEW_PANE" "$CMD" >/dev/null 2>&1; then
    if [ "$MODE" = "auto" ]; then
        fail "opened pane $NEW_PANE but could not start the recap in it"
    fi
    printf 'recap_launcher.sh: opened pane %s but could not start the recap in it\n' "$NEW_PANE" >&2
    echo "Run this in that pane, or in a new terminal:" >&2
    echo "  cd $(printf '%q' "$KB_PATH") && $CMD" >&2
    exit 2
fi

if [ "$MODE" = "auto" ]; then
    say "started $NAME in pane $NEW_PANE"
else
    echo "Recapping $(basename "$SUBJECT") as $NAME in pane $NEW_PANE"
fi
exit 0
