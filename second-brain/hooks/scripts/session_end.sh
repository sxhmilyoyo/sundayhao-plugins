#!/bin/bash
# SessionEnd hook - updates session.md with final metadata (reference-only architecture)
# No segment copies — stores transcript_source path in frontmatter.
# Reads compaction-points.txt (written by pre_compact.sh) for segment boundaries.

shopt -s nullglob

INPUT=$(cat)
# One jq pass for all three fields, as session_start.sh does: three separate calls cost
# three processes, and this hook shares a 1.5-second budget with a memory copy, two
# transcript scans and a full rewrite of the note.
#
# `reason` says why the session ended. `clear` and `resume` are not endings: /clear keeps
# the same session id and resume switches away from a conversation that stays resumable,
# so neither may stamp a recap request (1.3 of the recap plan).
{
    IFS= read -r TRANSCRIPT_PATH
    IFS= read -r CWD_INPUT
    IFS= read -r REASON_INPUT
} < <(echo "$INPUT" | jq -r '.transcript_path // "", .cwd // "", .reason // ""')
SESSION_ID=$(basename "$TRANSCRIPT_PATH" .jsonl)

# Source common utilities
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../skills/common/get_kb_path.sh"
source "$SCRIPT_DIR/../../skills/common/obsidian_helpers.sh"

KB_PATH=$(get_kb_path 2>/dev/null)
if [ $? -ne 0 ] || [ -z "$KB_PATH" ]; then
    cat << 'EOF'
{
  "continue": true,
  "systemMessage": "Session ended. Knowledge bank not configured - session not saved."
}
EOF
    exit 0
fi

# Resolve the folder, and reconstruct the note when it is missing instead of
# writing a blank one under today's date. The rebuild takes the date from the
# existing folder and the timing, cwd, project and lineage from the transcript,
# so the properties read below survive a note that was lost mid-session.
SESSION_FOLDER=$(resolve_session_folder "$KB_PATH" "$SESSION_ID")
if [ -z "$SESSION_FOLDER" ] || [ ! -f "$SESSION_FOLDER/session.md" ]; then
    SESSION_FOLDER=$(rebuild_session_md "$KB_PATH" "$SESSION_ID" "$TRANSCRIPT_PATH" "$CWD_INPUT")
fi

# ── 1. Request a recap, or record that this session never needs one ────
# This runs FIRST, before the lock and before the rewrite, and that ordering is the
# whole point. Measured, this hook costs about 1.58 s against a default SessionEnd
# budget of 1.5 s, so on a machine where the budget has not been raised it is cancelled.
# With the stamp last, a cancelled hook rewrote the note and never stamped: the note then
# looked complete, the status stayed empty, and the start-of-session notice skips an empty
# status, so the session dropped out of the recap pipeline permanently with nothing
# visible to say so. That is the one failure mode where knowledge is lost silently.
#
# Stamping first inverts the failure into the better one. A hook cancelled after this
# point leaves a note missing `ended_at` and `duration_seconds`, which is visible and
# which the recap can work around, but the session is still going to be recapped.
#
# Two reads happen outside the lock, deliberately. `recap_of`, `recap_exempt` and `recap_group` are
# written once at registration and never change, so they cannot be read stale. A stale `recap_status` only
# means the compare-and-set writer refuses a transition, which is the safe direction. The
# rewrite below picks the new status up through the unknown-property preserve loop,
# because that loop reads the note after this block has written to it.
#
# Every stamp goes through recap_status.sh, so each is compare-and-set: this hook can
# only move a note from no status, or from `exempt`, and can never disturb a recap in
# flight (ADR-0002). Output is discarded because a hook's stdout carries the protocol.
SESSION_MD="$SESSION_FOLDER/session.md"
MODE=$(get_plugin_config_value auto_recap off)
case "$REASON_INPUT" in clear|resume) ENDING="" ;; *) ENDING=1 ;; esac
if [ "$MODE" != "off" ] && [ -n "$ENDING" ]; then
    STATUS="$SCRIPT_DIR/../../skills/common/recap_status.sh"
    # The stamp takes the per-folder lock itself, briefly. Two attempts, so the ordinary
    # case succeeds on the first mkdir with no wait at all, and a contended one gives up
    # in 0.1 s rather than queueing behind a recap mid-write for a stamp the transition
    # table would refuse anyway.
    export SECOND_BRAIN_LOCK_ATTEMPTS=2
    { IFS= read -r CURRENT; IFS= read -r RECAP_OF; IFS= read -r RECAPPED; IFS= read -r EXEMPT_BY; IFS= read -r GROUP; } \
        < <(read_frontmatter_props "$SESSION_MD" recap_status recap_of recap_assistant_records recap_exempt recap_group)
    if [ -z "$CURRENT" ] || [ "$CURRENT" = "exempt" ]; then
        # RECAP_OF is what decides whether this is a recap session, never
        # SECOND_BRAIN_RECAP_OF. The marker's job ends at registration; at exit the
        # note is the record. If registration ever failed to write it, one redundant
        # recap is wasted, whereas trusting a marker here would let any process that
        # inherited one stamp a working session `exempt` and lose its knowledge. The
        # cheaper failure wins.
        if [ -n "$RECAP_OF" ]; then
            # A recap session: exempt for good, so a recap never recaps itself.
            [ -z "$CURRENT" ] && "$STATUS" "$SESSION_FOLDER" exempt >/dev/null 2>&1
        elif [ -n "$GROUP" ]; then
            # Declared at launch to belong to a recap group (ADR-0013), and read off the note like
            # recap_of. The session is recapped with its group, once whatever launched it says the
            # group is complete, so this exit stamps `deferred` and starts nothing, under `on` too.
            # Before recap_exempt on purpose: a launcher sends both markers while an older plugin
            # may still be installed, and a note that carries both is deferred. Size still counts,
            # by the measure and for the reasons given in the last branch below: a member too small
            # to hold knowledge is exempt like any session, and is deferred at a later exit once it
            # has grown. The reason goes to recap.log, once, when the stamp lands.
            if [ ! -f "$TRANSCRIPT_PATH" ]; then
                [ -z "$CURRENT" ] && "$STATUS" "$SESSION_FOLDER" exempt >/dev/null 2>&1
            else
                TURNS=$(grep -c -m5 '"type":"assistant"' "$TRANSCRIPT_PATH" 2>/dev/null)
                case "$TURNS" in
                    ''|*[!0-9]*) : ;;
                    *) if [ "$TURNS" -ge 5 ]; then
                           if "$STATUS" "$SESSION_FOLDER" deferred >/dev/null 2>&1; then
                               printf '%s deferred: declared at launch to belong to recap group %s (recap_group)\n' \
                                   "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$GROUP" >> "$SESSION_FOLDER/recap.log"
                           fi
                       elif [ -z "$CURRENT" ]; then
                           "$STATUS" "$SESSION_FOLDER" exempt >/dev/null 2>&1
                       fi ;;
                esac
            fi
        elif [ -n "$EXEMPT_BY" ]; then
            # Declared exempt by its launcher at registration (ADR-0009), and like recap_of
            # read off the note, never the environment. Exempt for good as well: this branch
            # sits before the record count, so the session is never promoted to `requested`
            # however much it did, which is the point for a dispatcher that ends its own
            # sessions and keeps its own record of them. The reason goes to recap.log,
            # because the status alone cannot say whether a session was exempt for being
            # small or for being declared so.
            if [ -z "$CURRENT" ] && "$STATUS" "$SESSION_FOLDER" exempt >/dev/null 2>&1; then
                printf '%s exempt: declared by its %s at launch (recap_exempt)\n' \
                    "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$EXEMPT_BY" >> "$SESSION_FOLDER/recap.log"
            fi
        elif [ ! -f "$TRANSCRIPT_PATH" ]; then
            # Nothing to recap, ever. A permanent `requested` would nag forever.
            [ -z "$CURRENT" ] && "$STATUS" "$SESSION_FOLDER" exempt >/dev/null 2>&1
        else
            # Assistant records, not messages typed and not lines. Measured over every
            # vault session with a live transcript, they separate trivial from real with
            # an empty band from five to nine, while a prompt count exempted a third of
            # real sessions here (long autonomous runs driven by one slash command) and a
            # line count loses a 35-line session with fourteen model turns while being
            # fooled by a 15-line launch carrying 34 KB of injected context and no reply
            # at all. The bounded grep stops at the fifth match, so it reads the head of
            # the file and stays robust to the documented transcript lag. An unreadable
            # transcript yields no number and stamps nothing, which is the safe answer
            # whenever the evidence is missing.
            #
            # Two things to know before anyone makes this precise. It counts matching
            # lines, so a session that reads or quotes a transcript can match on content
            # rather than on its own model turns; that biases towards recapping, which is
            # the safe direction, and a recap session is already excluded by recap_of
            # above. And no match is an answer of zero, not a failure: grep exits 1
            # there, so this must never be wrapped in `|| echo 0` (which appends a second
            # line and breaks the numeric test) nor guarded by `|| exit`, which would
            # abort on exactly the sessions that need `exempt`.
            TURNS=$(grep -c -m5 '"type":"assistant"' "$TRANSCRIPT_PATH" 2>/dev/null)
            case "$TURNS" in
                ''|*[!0-9]*) : ;;
                *) if [ "$TURNS" -ge 5 ]; then
                       # empty→requested, or exempt→requested for a session that was
                       # resumed after a small start and then did real work.
                       "$STATUS" "$SESSION_FOLDER" requested >/dev/null 2>&1
                       # `on` also starts the recap, in a session of its own. After the
                       # stamp, never before: the recap claims its subject by moving
                       # `requested` to `running`, and a child that won that race would
                       # find an empty status, be refused by the transition table, and
                       # exit having done nothing.
                       #
                       # Detached rather than backgrounded. Measured: when Claude Code
                       # cancels a hook it kills the hook's whole process tree, so a
                       # plain `&` child can die mid-launch and leave an orphaned pane.
                       if [ "$MODE" = "on" ]; then
                           spawn_detached "$SCRIPT_DIR/recap_launcher.sh" \
                               --auto "$SESSION_FOLDER"
                       fi
                   elif [ -z "$CURRENT" ]; then
                       "$STATUS" "$SESSION_FOLDER" exempt >/dev/null 2>&1
                   fi ;;
            esac
        fi
    elif [ "$CURRENT" = "done" ] && [ -z "$RECAP_OF" ] && { [ -n "$GROUP" ] || [ -z "$EXEMPT_BY" ]; } && [ -f "$TRANSCRIPT_PATH" ]; then
        # A recapped subject that kept working. The recap stamped the transcript's assistant
        # records when it marked the note done (recap_status.sh); a live count higher by the
        # same band that separates a trivial session from a real one is knowledge the recap
        # never saw, so the note goes back to requested, forced past the table because done
        # is otherwise final. Measured before this branch existed: fe3c98d2 was recapped on
        # 2026-10-13 and ran to 2026-10-18 with every exit reading done and stamping nothing.
        # A note without the stamp was recapped before it existed and is left alone: no
        # evidence, no stamp. The count here is unbounded, one grep over the whole file,
        # about 20 ms on an 18 MB transcript. The recap skill's Phase 3.0 then updates the
        # subject's existing documents in place rather than writing a second daily log.
        # A subject its launcher declared exempt is left alone here too, whoever recapped
        # it: a hand recap is final, and nothing automatic requests one of it (ADR-0009).
        # A member of a recap group, exempt as well or not, goes back to `deferred` instead and
        # waits for its group's next run: nothing starts at a member's exit (ADR-0013).
        case "$RECAPPED" in ''|*[!0-9]*) RECAPPED="" ;; esac
        NOW=$(grep -c '"type":"assistant"' "$TRANSCRIPT_PATH" 2>/dev/null)
        case "$NOW" in ''|*[!0-9]*) NOW="" ;; esac
        if [ -n "$RECAPPED" ] && [ -n "$NOW" ] && [ "$((NOW - RECAPPED))" -ge 5 ]; then
            if [ -n "$GROUP" ]; then
                printf '%s grew by %d assistant records since the recap (%d -> %d), deferred again for recap group %s\n' \
                    "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$((NOW - RECAPPED))" "$RECAPPED" "$NOW" "$GROUP" >> "$SESSION_FOLDER/recap.log"
                "$STATUS" "$SESSION_FOLDER" deferred --force >/dev/null 2>&1
            else
                printf '%s grew by %d assistant records since the recap (%d -> %d), re-requesting\n' \
                    "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$((NOW - RECAPPED))" "$RECAPPED" "$NOW" >> "$SESSION_FOLDER/recap.log"
                "$STATUS" "$SESSION_FOLDER" requested --force >/dev/null 2>&1
                if [ "$MODE" = "on" ]; then
                    spawn_detached "$SCRIPT_DIR/recap_launcher.sh" \
                        --auto "$SESSION_FOLDER"
                fi
            fi
        fi
    fi
fi

# The hosting terminal's session label comes off here, straight after the stamp and before
# the slow work below, at every real ending; ENDING already leaves /clear and resume out,
# and the SessionStart that follows each of those re-sets the label (ADR-0012). After the
# stamp, never before it: the removal costs milliseconds, and the only slow case is a core
# that is down or restarting, when hc waits up to the helper's half-second bound. A stale
# label then costs nothing, because the Herdr app, a client of that same core, shows
# nothing either, whereas a lost recap request is the one silent failure this hook exists
# to prevent.
if [ -n "$ENDING" ]; then unlabel_hc_terminal; fi

# Everything from the property reads to the rewrite below is one transaction, because
# a recap marking this subject `done` in between would have its write read, discarded
# and overwritten. Two deliberate limits on that.
#
# It is best-effort: if the lock cannot be taken the note is still written, since losing
# one concurrent property is a smaller failure than losing the whole note. And it spins
# briefly rather than for the helper's default, because this hook's entire budget is
# about 1.5 s: waiting the default would let a contended lock consume the budget and get
# the hook killed here, before ended_at, the duration, the transcript pointer or the
# rebuilt body were written.
#
# The trap matters as much as the acquire. Without it a hook killed mid-rewrite — the
# budget, a slow git call, a large memory directory to copy — would leave .recap.lock
# behind and every recap of this session would be refused until the lock aged past a
# minute.
LOCKED=""
if recap_lock_acquire "$SESSION_FOLDER" 3; then
    LOCKED=1
    # Four traps, not one on four conditions. Bash runs a signal handler and then
    # *resumes* the script, so a bare handler on TERM released the lock and carried
    # straight on through the read-rebuild-write with nothing held — which is exactly
    # the lost-update window the lock exists to close, since a `done` written by a recap
    # in that gap would be read, discarded and overwritten by the rewrite. It also made
    # the hook ignore TERM outright.
    #
    # Only EXIT wants a handler that returns. The signals have to exit, with the
    # conventional 128 plus signal number. The EXIT trap then fires and releases again,
    # which is a harmless no-op because releasing a lock this process no longer holds is
    # one already-failed rmdir.
    #
    # What these traps do and do not cover. They are installed here, after the recap
    # stamp above has already landed, so they govern the locked rewrite and nothing else.
    # The stretch from the top of the script to this line runs with no trap at all, which
    # means a signal there takes the default action and terminates with nothing stamped.
    # That was equally true before these traps were split, because the previous version
    # cleared its traps before the predicate ran. Nothing here opened that window and
    # nothing here can close it: what made it small was moving the stamp to the top, so it
    # is now one batched property read and one bounded grep wide.
    #
    # Open question, deliberately not answered here: which signal Claude Code uses to
    # cancel a hook. If it is SIGKILL then no trap of ours ever takes part in a
    # cancellation, the lock is simply leaked and broken later by the sixty-second
    # staleness rule, and everything below only matters for other senders — a closing
    # terminal, a manual kill, a supervisor. The double-fork measurement points that way,
    # since what defeated a bare setsid was a kill that walks the process tree. Worth
    # settling before anyone builds on the TERM path.
    trap 'recap_lock_release "$SESSION_FOLDER"' EXIT
    trap 'recap_lock_release "$SESSION_FOLDER"; exit 143' TERM
    trap 'recap_lock_release "$SESSION_FOLDER"; exit 130' INT
    trap 'recap_lock_release "$SESSION_FOLDER"; exit 129' HUP
fi

# One pass for all thirteen scalars, in the order listed. Read one at a time this cost
# three processes each, about 0.28 s of fork overhead, on a hook that shares a
# 1.5-second budget with a memory copy, two transcript scans and a rewrite — enough on a
# real session to have the whole hook cancelled after doing its work.
#
# recap_status, recap_of, recap_exempt and recap_group are deliberately absent: the predicate above read them
# and has since written the status, so re-reading here would either waste a pass or, worse,
# invite someone to use a value that is now stale. The rewrite carries the new status
# through the unknown-property preserve loop instead.
{
    IFS= read -r SCHEMA_VERSION
    IFS= read -r STARTED_AT
    IFS= read -r PROJECT
    IFS= read -r CWD
    IFS= read -r GIT_BRANCH
    IFS= read -r DOCS_PATH_PROP
    IFS= read -r DATE_PROP
    # Set mid-session by the user through the session-manager skill, and after the
    # session ends by the recap, so they are preserved rather than recomputed.
    IFS= read -r SUMMARY
    IFS= read -r SESSION_NAME
    IFS= read -r FORKED_FROM
    IFS= read -r FORKED_FROM_NAME
    IFS= read -r DELEGATED_BY
    IFS= read -r DELEGATED_BY_NAME
} < <(read_frontmatter_props "$SESSION_MD" \
        schema_version started_at project cwd git_branch docs_path date \
        summary session_name forked_from forked_from_name delegated_by delegated_by_name)

# tags is a list, so it needs the list reader rather than the scalar batch.
TAGS=$(read_frontmatter_list "$SESSION_MD" "tags")

# Lineage: the transcript is complete by now, so backfill what the fork-time scan
# may have missed while the file was still being written asynchronously.
[ -n "$FORKED_FROM" ] || FORKED_FROM=$(transcript_forked_from "$TRANSCRIPT_PATH" "$SESSION_ID")

# A fork detected only now has an id but no name, so resolve the name here too.
# Tags are deliberately not backfilled: inheritance belongs at registration,
# where the fork had not yet done any work of its own to describe.
if [ -n "$FORKED_FROM" ] && [ -z "$FORKED_FROM_NAME" ]; then
    PARENT_FOLDER=$(resolve_session_folder "$KB_PATH" "$FORKED_FROM")
    [ -n "$PARENT_FOLDER" ] && FORKED_FROM_NAME=$(read_frontmatter_prop \
        "$PARENT_FOLDER/session.md" "session_name")
fi

# Preserve every property this hook does not manage, verbatim, so properties
# written by skills (recap_* and anything added later) survive the rewrite.
KNOWN_PROPS="schema_version session_id date project cwd git_branch started_at docs_path forked_from forked_from_name delegated_by delegated_by_name transcript_source session_name ended_at duration_seconds summary tags"
# Continuation lines are carried with the key above them. Filtering to key lines
# alone kept an unknown list property as a bare null key and silently deleted
# every one of its items, which is exactly the preservation ADR-0002 promises.
EXTRA_YAML=""
if [ -f "$SESSION_MD" ]; then
    EXTRA_YAML=$(SB_KNOWN=" $KNOWN_PROPS " awk '
        BEGIN { fm = 0; keep = 0; known = ENVIRON["SB_KNOWN"] }
        /^---$/ { fm++; if (fm == 2) exit; next }
        fm != 1 { next }
        /^[a-z_][a-z0-9_]*:/ {
            key = $0; sub(/:.*/, "", key)
            keep = (index(known, " " key " ") == 0)
            if (keep) print
            next
        }
        keep { print }
    ' "$SESSION_MD")
    [ -n "$EXTRA_YAML" ] && EXTRA_YAML="$EXTRA_YAML
"
fi

# ── 2. Compute end-time metadata ─────────────────────────────────────
ENDED_AT=$(date -u +%Y-%m-%dT%H:%M:%S)

DURATION=""
if [ -n "$STARTED_AT" ]; then
    # Both stamps are UTC. `date -j -f` is BSD-only: GNU date rejects -j, and with
    # stderr discarded every note's duration was left empty on Linux.
    if [[ "$OSTYPE" == darwin* ]]; then
        to_epoch() { date -j -f "%Y-%m-%dT%H:%M:%S" "$1" +%s 2>/dev/null; }
    else
        to_epoch() { date -u -d "$1" +%s 2>/dev/null; }
    fi
    START_EPOCH=$(to_epoch "$STARTED_AT")
    END_EPOCH=$(to_epoch "$ENDED_AT")
    if [ -n "$START_EPOCH" ] && [ -n "$END_EPOCH" ]; then
        DURATION=$(( END_EPOCH - START_EPOCH ))
    fi
fi

# Read customTitle from transcript (reverse-scan — fast on large files)
if [ -f "$TRANSCRIPT_PATH" ]; then
    CUSTOM_TITLE=$(reverse_lines "$TRANSCRIPT_PATH" 2>/dev/null \
        | grep -m1 '"type":"custom-title"' \
        | jq -r '.customTitle // empty' 2>/dev/null)
    [ -n "$CUSTOM_TITLE" ] && SESSION_NAME="$CUSTOM_TITLE"
fi

# ── 3. Copy auto memory snapshot ─────────────────────────────────────
if [ -n "$CWD" ]; then
    REPO_ROOT=$(git -C "$CWD" rev-parse --show-toplevel 2>/dev/null)
    MEMORY_ROOT="${REPO_ROOT:-$CWD}"
    MEMORY_HASH=$(echo "$MEMORY_ROOT" | sed 's|[/.]|-|g')
    MEMORY_SRC="$HOME/.claude/projects/$MEMORY_HASH/memory"
    if [ -d "$MEMORY_SRC" ]; then
        # Copy the contents, not the directory: on every exit after the first, memory/
        # already exists, and cp -r would nest the fresh snapshot inside it.
        mkdir -p "$SESSION_FOLDER/memory"
        cp -r "$MEMORY_SRC/." "$SESSION_FOLDER/memory/"
    fi
fi

# ── 4. Build hub body ────────────────────────────────────────────────
BODY=""

# Lineage is regenerated from the properties rather than preserved, because this
# hook rebuilds the whole body: a link written at registration would otherwise be
# deleted here, and a fork whose parent was detected late would never get one.
# It is kept out of BODY because BODY is expanded with printf %b below, and a
# person-chosen name carrying a backslash escape would be interpreted there: a
# `\c` truncates the body and takes the ## Transcript pointer with it, which under
# the reference-only architecture is the only pointer to the conversation.
LINEAGE=$(session_lineage_body "$KB_PATH" "$FORKED_FROM" "$FORKED_FROM_NAME" \
    "$DELEGATED_BY" "$DELEGATED_BY_NAME")

# Generated Artifacts (docs/*.md)
DOCS_DIR="$SESSION_FOLDER/docs"
if [ -d "$DOCS_DIR" ]; then
    ARTIFACTS=""
    while IFS= read -r doc_file; do
        doc_name=${doc_file##*/}; doc_name=${doc_name%.md}
        ARTIFACTS="${ARTIFACTS}\n- [[${doc_name}]]"
    done < <(find "$DOCS_DIR" -name "*.md" -type f 2>/dev/null | sort)
    [ -n "$ARTIFACTS" ] && BODY="$BODY\n\n## Generated Artifacts${ARTIFACTS}"
fi

# Transcript source reference
BODY="$BODY\n\n## Transcript\n- Source: \`$TRANSCRIPT_PATH\`"

# Compaction Points (from pre_compact.sh sidecar)
CP_FILE="$SESSION_FOLDER/compaction-points.txt"
if [ -f "$CP_FILE" ]; then
    CP_LINES=""
    SEG_NUM=0
    while IFS=' ' read -r line_count timestamp; do
        CP_LINES="${CP_LINES}\n- Segment $SEG_NUM: $line_count lines ($timestamp)"
        SEG_NUM=$((SEG_NUM + 1))
    done < "$CP_FILE"
    [ -n "$CP_LINES" ] && BODY="$BODY\n\n## Compaction Points${CP_LINES}"
fi

# Memory Snapshot (memory/*.md)
MEMORY_DIR="$SESSION_FOLDER/memory"
if [ -d "$MEMORY_DIR" ]; then
    MEMORY_FILES=""
    for mem_file in "$MEMORY_DIR"/*.md; do
        [ -f "$mem_file" ] || continue
        mem_name=${mem_file##*/}; mem_name=${mem_name%.md}
        MEMORY_FILES="${MEMORY_FILES}\n- [[${mem_name}]]"
    done
    [ -n "$MEMORY_FILES" ] && BODY="$BODY\n\n## Memory Snapshot${MEMORY_FILES}"
fi

# ── 5. Write session.md atomically (frontmatter + body) ───────────────
TAGS_YAML=""
if [ -n "$TAGS" ]; then
    TAGS_YAML=$(echo "$TAGS" | tr ',' '\n' | sed 's/^ *//;s/ *$//' | while read -r tag; do
        [ -n "$tag" ] && echo "  - $tag"
    done)
fi

FRONTMATTER="schema_version: \"${SCHEMA_VERSION:-2.0}\"
session_id: \"$SESSION_ID\"
date: ${DATE_PROP:-}
project: \"$(yaml_escape "${PROJECT:-}")\"
cwd: \"$(yaml_escape "${CWD:-}")\"
git_branch: \"$(yaml_escape "${GIT_BRANCH:-}")\"
started_at: ${STARTED_AT:-}
docs_path: \"$(yaml_escape "${DOCS_PATH_PROP:-}")\"
forked_from: \"$(yaml_escape "${FORKED_FROM:-}")\"
forked_from_name: \"$(yaml_escape "${FORKED_FROM_NAME:-}")\"
delegated_by: \"$(yaml_escape "${DELEGATED_BY:-}")\"
delegated_by_name: \"$(yaml_escape "${DELEGATED_BY_NAME:-}")\"
transcript_source: \"$(yaml_escape "$TRANSCRIPT_PATH")\"
session_name: \"$(yaml_escape "${SESSION_NAME:-}")\"
ended_at: $ENDED_AT
duration_seconds: ${DURATION:-}
summary: \"$(yaml_escape "${SUMMARY:-}")\"
${EXTRA_YAML}tags:
${TAGS_YAML}"

RESOLVED_BODY="# Session: $SESSION_ID"
[ -n "$LINEAGE" ] && RESOLVED_BODY="$RESOLVED_BODY

$LINEAGE"
RESOLVED_BODY="$RESOLVED_BODY$(printf '%b' "$BODY")"
write_session_md "$SESSION_FOLDER/session.md" "$FRONTMATTER" "$RESOLVED_BODY"

# Released before the predicate runs: recap_status.sh takes this same lock, so
# stamping while holding it would deadlock the hook against itself. Each half is
# atomic on its own, and the transition table refuses whatever a writer slipped into
# the gap, which is why splitting the transaction here is safe.
if [ -n "$LOCKED" ]; then
    recap_lock_release "$SESSION_FOLDER"
    trap - EXIT HUP INT TERM
    LOCKED=""
fi

# ── Output ──────────────────────────────────────────────────────────────

cat << EOF
{
  "continue": true,
  "systemMessage": "Session complete: $SESSION_FOLDER"
}
EOF
