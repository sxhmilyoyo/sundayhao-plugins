#!/bin/bash
# recap_child.sh - the process that runs one recap, inside its own session.
#
#   SECOND_BRAIN_RECAP_OF=<subject> SECOND_BRAIN_RECAP_NAME=<name> \
#   SECOND_BRAIN_PLUGIN_ROOT=<root> bash recap_child.sh <subject_session_folder>
#
#   SECOND_BRAIN_RECAP_OF=group:<key> SECOND_BRAIN_RECAP_NAME=<name> \
#   SECOND_BRAIN_PLUGIN_ROOT=<root> bash recap_child.sh --group <key>
#
# Started by recap_launcher.sh, or for a recap group by recap_group.sh, never by hand: the
# markers above have to be on this command for the recap session's own hooks to register
# it (ADR-0003), and the launcher is what puts them there.
#
# Its job is to claim the subject, run the recap, and make sure the subject never sits
# in `running` after this process is gone. It marks `failed` on the way out if the
# recap did not reach `done`, so a closed pane or a crashed model surfaces in the
# start-of-session notice instead of looking like a recap still in flight. A done recap
# does not keep its session either: the exit watcher ends it (ADR-0010).
#
# A group recap has many subjects, the members its run claimed before it started this
# process (ADR-0013). The job is the same for each of them, less the claim: run the one
# recap, and fail every member that is not done when this process ends. The group's state
# folder stands where a subject's folder does, so its recap.log is this recap's log.

GROUP_KEY=""
if [ "${1:-}" = "--group" ]; then GROUP_KEY="${2:-}"; SUBJECT=""; else SUBJECT="${1:-}"; fi
if { [ -z "$SUBJECT" ] && [ -z "$GROUP_KEY" ]; } || [ -z "${SECOND_BRAIN_PLUGIN_ROOT:-}" ]; then
    echo "Usage: SECOND_BRAIN_RECAP_OF=... SECOND_BRAIN_PLUGIN_ROOT=... $0 <subject_folder> | --group <key>" >&2
    exit 2
fi
while [ "${SUBJECT%/}" != "$SUBJECT" ] && [ "$SUBJECT" != "/" ]; do SUBJECT="${SUBJECT%/}"; done

# Exported functions do not survive into this shell: it was started by a terminal
# multiplexer, not forked from the launcher. Checked rather than assumed, because the
# plugin cache holds several version directories and the one this command names may have
# been retired since the notice printed the command.
if [ ! -f "$SECOND_BRAIN_PLUGIN_ROOT/skills/common/obsidian_helpers.sh" ]; then
    echo "recap_child.sh: no plugin at $SECOND_BRAIN_PLUGIN_ROOT" >&2
    exit 2
fi
source "$SECOND_BRAIN_PLUGIN_ROOT/skills/common/obsidian_helpers.sh"
STATUS="$SECOND_BRAIN_PLUGIN_ROOT/skills/common/recap_status.sh"

# The members of a group recap are read once, here. A later run of the same group, for members
# that ended since, writes the list anew, and this process answers for its own run's members only.
MEMBERS=""
if [ -n "$GROUP_KEY" ]; then
    if ! recap_group_key_valid "$GROUP_KEY"; then
        echo "recap_child.sh: not a recap group key: $GROUP_KEY" >&2
        exit 2
    fi
    SUBJECT=$(recap_group_state_dir "$GROUP_KEY")
    MEMBERS=$(cut -f1 "$SUBJECT/members.tsv" 2>/dev/null)
    if [ -z "$MEMBERS" ]; then
        echo "recap_child.sh: no run has claimed members for recap group $GROUP_KEY" >&2
        exit 2
    fi
elif [ ! -f "$SUBJECT/session.md" ]; then
    echo "recap_child.sh: no session note at $SUBJECT/session.md" >&2
    exit 2
fi
LOG="$SUBJECT/recap.log"

# Anything other than `done` when this process ends is a failure a person should see.
# An exit 3 here is harmless: it means the subject already reached a terminal state,
# which is exactly the case that needs no correction.
post_check() {
    # The exit watcher has nothing left to watch once the recap's session is gone. Only a watcher
    # still running is stopped: one that left the session open was reaped long before, and on a
    # busy host the PID cursor wraps in minutes, so its PID may name another process by then (a
    # thread's id signals its whole process). The job table lists the watcher only while it runs.
    [ -n "${WATCH_PID:-}" ] && jobs -rp | grep -qx "$WATCH_PID" && kill "$WATCH_PID" 2>/dev/null
    if [ -n "$GROUP_KEY" ]; then
        # Every member this run claimed that still reads running is failed, with the reason the
        # notice shows. Only running: a member the recap marked done is done, and one that reads
        # anything else was moved by somebody with the right to.
        local st folder done_n=0 total=0
        while IFS="$(printf '\t')" read -r st folder; do
            [ -n "$folder" ] || continue
            total=$((total + 1))
            case "$st" in
                done) done_n=$((done_n + 1)) ;;
                running)
                    printf '%s failed reason=%s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
                        "its group recap ($GROUP_KEY) ended before it was marked done" >> "$folder/recap.log" 2>/dev/null
                    "$STATUS" "$folder" failed >/dev/null 2>&1 ;;
            esac
        done < <(printf '%s\n' "$MEMBERS" | recap_member_statuses)
        printf '%s exit status=%s of %s members done\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
            "$done_n" "$total" >> "$LOG" 2>/dev/null || true
        echo "Group recap of $GROUP_KEY ended: $done_n of $total members done. Log: $LOG"
        return
    fi
    if [ "$(read_frontmatter_prop "$SUBJECT/session.md" recap_status)" != "done" ]; then
        "$STATUS" "$SUBJECT" failed >/dev/null 2>&1
    fi
    printf '%s exit status=%s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
        "$(read_frontmatter_prop "$SUBJECT/session.md" recap_status)" >> "$LOG" 2>/dev/null || true
    # The session may have ended itself, so the pane says what happened instead of leaving a
    # person at a bare prompt.
    echo "Recap of $(basename "$SUBJECT") ended: recap_status $(read_frontmatter_prop "$SUBJECT/session.md" recap_status). Log: $LOG"
}
# EXIT alone. Adding HUP, TERM or INT runs post_check twice when a pane is closed,
# because the signal handler returns and the shell then exits.
trap 'post_check' EXIT

# What follows down to the claim is for a recap of one subject. A group's members ended
# before their group was declared complete, with no process left to wait for, and the run
# that started this process has claimed them already.
if [ -z "$GROUP_KEY" ]; then

# The transcript is written asynchronously, so a recap that starts the moment the
# subject exits can read a file the subject is still finishing. Wait for the parent to
# be gone (empty under a hand-run launch), then require the file itself to be quiet:
# a PID that has exited is not proof that its last write landed.
i=0
while [ -n "${SECOND_BRAIN_PARENT_PID:-}" ] \
      && kill -0 "$SECOND_BRAIN_PARENT_PID" 2>/dev/null && [ "$i" -lt 240 ]; do
    sleep 0.5
    i=$(( i + 1 ))
done

T=$(read_frontmatter_prop "$SUBJECT/session.md" transcript_source)
if [ -n "$T" ] && [ -f "$T" ]; then
    # Size, branched on the platform: `-f %z` is BSD, `-c %s` is GNU. There was no GNU
    # form here at all, so on Linux every read returned the same filesystem block, the
    # string comparison below matched on the second pass, and the loop fell out after six
    # iterations — waiting six seconds instead of until the transcript stopped growing.
    if [[ "$OSTYPE" == darwin* ]]; then
        stat_size() { stat -f %z "$1" 2>/dev/null || echo 0; }
    else
        stat_size() { stat -c %s "$1" 2>/dev/null || echo 0; }
    fi
    last=-1; same=0; j=0
    while [ "$j" -lt 120 ] && [ "$same" -lt 5 ]; do
        sz=$(stat_size "$T")
        if [ "$sz" = "$last" ]; then same=$(( same + 1 )); else same=0; fi
        last="$sz"
        sleep 1
        j=$(( j + 1 ))
    done
fi

# Compare-and-set, so a second child for the same subject, or a hand-run recap that
# already holds the claim, is refused here and leaves without marking anything failed.
#
# Only exit 3 means that, though. The writer also exits 2 for a missing note or bad
# usage, and the shell exits 127 when the script is not where this process was told it
# would be — realistic, since the plugin cache holds several version directories and an
# orphaned one can still be referenced. Reporting those as "another recap holds the
# claim" would send someone looking for a process that never existed, and clearing the
# trap on them would leave the subject `requested` with nothing recording why.
"$STATUS" "$SUBJECT" running >/dev/null 2>&1
CLAIM=$?
if [ "$CLAIM" -eq 3 ]; then
    printf '%s claim refused status=%s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
        "$(read_frontmatter_prop "$SUBJECT/session.md" recap_status)" >> "$LOG" 2>/dev/null || true
    # This process changed nothing and owns no outcome, so it must not mark failed.
    trap - EXIT
    echo "Another recap holds the claim on $(basename "$SUBJECT"); nothing to do."
    echo "  why: $LOG"
    exit 0
elif [ "$CLAIM" -ne 0 ]; then
    printf '%s claim error exit=%s status=%s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$CLAIM" \
        "$(read_frontmatter_prop "$SUBJECT/session.md" recap_status)" >> "$LOG" 2>/dev/null || true
    trap - EXIT
    echo "Could not claim $(basename "$SUBJECT"): $STATUS exited $CLAIM." >&2
    echo "Check that SECOND_BRAIN_PLUGIN_ROOT points at a plugin copy that still exists." >&2
    exit 1
fi

fi  # a recap of one subject

printf '%s start pane=%s name=%s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
    "${HERDR_PANE_ID:-${HC_TERMINAL_ID:-${REX_BLOCK:-none}}}" "${SECOND_BRAIN_RECAP_NAME:-unnamed}" >> "$LOG" 2>/dev/null || true

# A group's run waits for this process and then settles what it left, and the group command asks
# whether the run's session is alive. Both go by this record: the pid, and when it started, since a
# pid alone names whatever process holds it now.
if [ -n "$GROUP_KEY" ]; then
    printf 'pid=%s\nstart=%s\n' "$$" "$(proc_start_time $$)" > "$SUBJECT/child.$$" 2>/dev/null \
        && mv -f "$SUBJECT/child.$$" "$SUBJECT/child"
fi

# A reused pane brings no `--cwd`. The split passed the vault, and that is what keeps the
# work repo's own project settings and instructions out of the recap's context — the reason
# the split used the vault in the first place. Doing it here instead makes it hold however
# this process was started: reused pane, fresh split, or a command pasted into some other
# terminal. get_kb_path is already in scope through obsidian_helpers -> resolve_project.
KB_PATH=$(get_kb_path 2>/dev/null)
if [ -z "$KB_PATH" ] || ! cd "$KB_PATH" 2>/dev/null; then
    printf '%s no vault to run in, staying in %s\n' \
        "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$PWD" >> "$LOG" 2>/dev/null || true
fi

# A recap session ends itself once the recap is done, unless a person has stepped in
# (ADR-0010). The exit watcher types /exit through the terminal host that owns this
# terminal, the Herdr TUI by pane id, the Herdr app by hc terminal id (ADR-0011) or Rex by
# its pane's full id, so it starts only where there is one; anywhere else the session stays
# open as it always has.
# Its stdio stays off the pane's TTY, where it would draw over the recap or take its keys.
RECAP_HOST=$(terminal_host)
case "$RECAP_HOST" in
    herdr-tui) WATCH_TERMINAL="$HERDR_PANE_ID" ;;
    herdr-app) WATCH_TERMINAL="$HC_TERMINAL_ID" ;;
    rex)       WATCH_TERMINAL="$REX_BLOCK" ;;
    *)         WATCH_TERMINAL="" ;;
esac
if [ -n "$WATCH_TERMINAL" ]; then
    # For a group the watcher is told so, and ends the session once every member is done.
    bash "$SECOND_BRAIN_PLUGIN_ROOT/hooks/scripts/recap_exit_watch.sh" ${GROUP_KEY:+--group} \
        "$SUBJECT" "$WATCH_TERMINAL" "$$" < /dev/null > /dev/null 2>&1 &
    WATCH_PID=$!
fi

# Interactive and in the foreground, on this pane's TTY, so a person can watch it and
# step in. The trap runs when it exits, or when the pane is closed under it.
# Under the Herdr app (ADR-0011) and in Rex the exit watcher reads the prompt box as plain text,
# so Claude Code's own ghost suggestions would read as typed text there and keep a finished
# recap open.
# The variable rather than the promptSuggestionEnabled key: the variable wins over the key, on
# a third-party provider it is the only switch that turns suggestions on at all, and set here it
# holds for this process whatever the shell exported.
# The debrief plugin's go-ahead draft is ghost text as well, and that variable does not reach a
# plugin's offer: measured 2026-11-04, a draft offered after the recap's first turn was still in
# the box after its last turn and held the done recap open. So a recap read as plain text also
# runs with debrief off, for this session only. The override names that one plugin:
# second-brain's hooks stay on (ADR-0003), which is what registers this session.
SETTINGS=()
case "$RECAP_HOST" in
    herdr-app|rex)
        export CLAUDE_CODE_ENABLE_PROMPT_SUGGESTION=false
        SETTINGS=(--settings '{"enabledPlugins":{"debrief@sundayhao-plugins":false}}')
        ;;
esac
PROMPT="/second-brain:session-recap $SUBJECT"
[ -z "$GROUP_KEY" ] || PROMPT="/second-brain:session-recap --group $GROUP_KEY"
if [ -n "${SECOND_BRAIN_RECAP_NAME:-}" ]; then
    claude "${SETTINGS[@]}" -n "$SECOND_BRAIN_RECAP_NAME" "$PROMPT"
else
    claude "${SETTINGS[@]}" "$PROMPT"
fi
