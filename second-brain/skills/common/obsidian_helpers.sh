#!/bin/bash
# obsidian_helpers.sh - Filesystem-based helper functions for session management
#
# All functions operate directly on the filesystem (no Obsidian CLI dependency).
# Obsidian's file watcher indexes changes automatically.

# project is derived in one place for every caller (ADR-0004); sourcing it here
# means a note rebuilt mid-session gets the same domain a fresh one would.
#
# BASH_SOURCE is unset under zsh, which sets $0 to the sourced file instead. This
# file is the one the session-manager skill tells the model to source from a
# shell that is zsh on macOS, so relying on BASH_SOURCE alone resolved the path
# against the caller's cwd and left the resolver undefined.
_SB_COMMON_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
source "$_SB_COMMON_DIR/resolve_project.sh"

# Escape a value for use inside a double-quoted YAML scalar. A session name is
# chosen by a person and can contain a quote, which would otherwise end the
# scalar early and leave the whole note unparseable.
# Args: $1=value
yaml_escape() { local v="${1//\\/\\\\}"; printf '%s' "${v//\"/\\\"}"; }

# The inverse. Every writer here escapes, so every reader has to unescape, or a
# value that survives one rewrite is escaped twice and the note stops parsing.
# Args: $1=value as stored
yaml_unescape() { local v="${1//\\\"/\"}"; printf '%s' "${v//\\\\/\\}"; }

# Read a YAML frontmatter property directly from a markdown file (no CLI).
# Args: $1=absolute_file_path, $2=property_name
# Returns: unquoted value on stdout (empty if not found)
read_frontmatter_prop() {
    local file="$1"
    local prop="$2"
    local raw
    [ -f "$file" ] || return 0
    raw=$(sed -n '/^---$/,/^---$/p' "$file" \
        | grep "^${prop}:" | head -1 \
        | sed "s/^${prop}: *//")
    # Unquoting is not enough: a double-quoted value was escaped on the way in, so
    # a caller that wrote it back would escape it again. A plain scalar is the
    # opposite case — YAML does no escape processing there, so its backslashes are
    # literal and unescaping one would corrupt it. Which form it is decides.
    #
    # Both forms are common here even though every writer in this plugin quotes.
    # Obsidian drops quotes it does not need when a person edits a note, which is
    # why 118 of 524 session notes hold an unquoted project and 94 an unquoted
    # session_name. A single-quoted scalar is deliberately not handled: there are
    # zero in this vault, and the one value that does contain a double quote is
    # still double-quoted, so that is the form the emitter reaches for.
    case "$raw" in
        '"'*'"')
            raw="${raw#\"}"
            yaml_unescape "${raw%\"}"
            ;;
        *)
            printf '%s' "$raw"
            ;;
    esac
}

# Read many scalar frontmatter properties in one pass, in the order asked for.
#
# read_frontmatter_prop costs three processes per call — sed, grep, sed — and the end
# hook made fourteen such calls, about 0.28 s of pure fork overhead on a hook that
# shares a 1.5-second budget with everything else it has to do. This reads the
# frontmatter once and prints one line per requested property, so the same fourteen
# values cost one process rather than forty-two.
#
# Unescaping is done here in the loop rather than in awk, and it is free: both
# yaml_unescape and printf are builtins, so no property costs a process. The framing is
# one value per line, which is safe because every writer strips newlines from a scalar
# before storing it, and unescaping only turns `\\` and `\"` back into `\` and `"`.
#
# Args: $1=absolute_file_path, then one or more property names
# Returns: one value per line, in the order requested, empty for any that is absent
read_frontmatter_props() {
    local file="$1"; shift
    local raw
    if [ ! -f "$file" ]; then
        for raw in "$@"; do printf '\n'; done
        return 0
    fi
    while IFS= read -r raw; do
        # The same branch read_frontmatter_prop makes, and for the same reason: a
        # double-quoted value was escaped on the way in, a plain one was not, and YAML
        # does no escape processing in a plain scalar.
        case "$raw" in
            '"'*'"')
                raw="${raw#\"}"
                yaml_unescape "${raw%\"}"
                printf '\n'
                ;;
            *) printf '%s\n' "$raw" ;;
        esac
    done < <(SB_PROPS="$*" awk '
        BEGIN { fm = 0; n = split(ENVIRON["SB_PROPS"], want, " ") }
        /^---$/ { fm++; if (fm == 2) exit; next }
        fm != 1 { next }
        {
            key = $0; sub(/:.*/, "", key)
            val = $0; sub(/^[^:]*:[ \t]*/, "", val)
            # First occurrence wins, matching the single readers `head -1`.
            if (!(key in seen)) seen[key] = val
        }
        END { for (i = 1; i <= n; i++) print (want[i] in seen) ? seen[want[i]] : "" }
    ' "$file")
    return 0
}

# Read a YAML list property directly from a markdown file (no CLI).
# Args: $1=absolute_file_path, $2=property_name
# Returns: comma-separated string (e.g., "item1, item2")
read_frontmatter_list() {
    local file="$1"
    local prop="$2"
    [ -f "$file" ] || return 0
    sed -n '/^---$/,/^---$/p' "$file" \
        | sed -n "/^${prop}:/,/^[^ -]/p" \
        | grep '^ *- ' | sed 's/^ *- //' \
        | paste -sd ',' - | sed 's/,/, /g'
}

# Set one scalar frontmatter property in place, leaving the rest of the note
# untouched. Replaces the property when present; otherwise inserts it above the
# tags block, which is a list and has to stay last, or above the closing
# delimiter when the note has no tags.
# Args: $1=absolute_file_path, $2=property_name, $3=value
set_frontmatter_prop() {
    local file="$1" prop="$2" value="$3" tmp
    [ -f "$file" ] || return 0
    tmp="${file}.setprop.$$"
    # The value travels through the environment, not through `awk -v`, which
    # processes escape sequences in its assignments: a `\"` would be turned back
    # into a bare quote, and a `\n` into a real newline that splits the scalar and
    # injects a second key. Newlines are stripped for the same reason, since a
    # YAML scalar written this way cannot hold one.
    SB_PROP="$prop" SB_VALUE="$(yaml_escape "$(printf '%s' "$value" | tr -d '\n\r')")" \
    awk '
        BEGIN { fm = 0; done = 0; p = ENVIRON["SB_PROP"]; v = ENVIRON["SB_VALUE"] }
        /^---$/ {
            fm++
            if (fm == 2 && !done) { print p ": \"" v "\""; done = 1 }
            print; next
        }
        fm == 1 && !done && index($0, p ":") == 1 { print p ": \"" v "\""; done = 1; next }
        fm == 1 && !done && $0 == "tags:" { print p ": \"" v "\""; done = 1 }
        { print }
    ' "$file" > "$tmp" && mv "$tmp" "$file"
    rm -f "$tmp"
    return 0
}

# Set one list frontmatter property in place: the list counterpart of
# set_frontmatter_prop, which writes a quoted scalar and must never be used for a
# list. Replaces the block when the property is present, otherwise inserts it above
# the tags block, or at the end of the frontmatter when the property IS tags.
# Keeping tags last is a convention every writer here depends on, including the
# replace below, which ends an existing block by scanning to the end of its items.
#
# Three rules the tags block really reaches in this vault:
#   - Empty input writes nothing at all. A recap that matched no canonical tag has
#     made no decision, and ADR-0006 authorises overwriting a value the recap
#     decided, not erasing the tags a fork inherited when it decided nothing.
#   - An item that is not a slug is refused and named on stderr, never quoted
#     around: a colon, a quote, a leading dash or a space breaks the block, and
#     yaml_escape is a scalar escaper. The caller records it as a proposal instead.
#   - Zero items is the common case, `tags:` with nothing under it being the shape
#     of every freshly registered note, so the replace has to cope with an empty run
#     of items rather than assuming there is one to consume.
# Args: $1=absolute_file_path, $2=property_name, $3=comma-separated items
# Returns: always 0; refused items are named on stderr for the caller to log
set_frontmatter_list() {
    local file="$1" prop="$2" raw="$3" item block="" tmp
    [ -f "$file" ] || return 0

    while IFS= read -r item; do
        item=$(printf '%s' "$item" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//')
        [ -n "$item" ] || continue
        # A canonical tag is a slug. Anything else is a proposal, not a value.
        case "$item" in
            -*|*[!A-Za-z0-9_/-]*)
                printf 'set_frontmatter_list: refused non-slug item: %s\n' "$item" >&2
                continue ;;
        esac
        if [ -z "$block" ]; then block="  - $item"; else block="$block
  - $item"; fi
    # printf '%s\n', not '%s': without the terminator the last field arrives as an
    # unterminated line, read returns non-zero on it, and the loop body never runs
    # for it. That silently dropped the last tag, which for a single-tag list meant
    # the write was skipped altogether and the note looked unchanged.
    done < <(printf '%s\n' "$raw" | tr ',' '\n')

    [ -n "$block" ] || return 0

    tmp="${file}.setlist.$$"
    # The block travels through the environment for the same reason the scalar
    # setter's value does: awk -v processes escape sequences in its assignments.
    SB_PROP="$prop" SB_BLOCK="$block" \
    awk '
        BEGIN { fm = 0; done = 0; skip = 0; p = ENVIRON["SB_PROP"]; b = ENVIRON["SB_BLOCK"] }
        /^---$/ {
            fm++
            if (fm == 2 && !done) { print p ":"; print b; done = 1 }
            print; next
        }
        fm == 1 && skip { if ($0 ~ /^[ \t]*-[ \t]/) next; skip = 0 }
        fm == 1 && !done && index($0, p ":") == 1 {
            print p ":"; print b; done = 1; skip = 1; next
        }
        fm == 1 && !done && $0 == "tags:" { print p ":"; print b; done = 1 }
        { print }
    ' "$file" > "$tmp" && mv "$tmp" "$file"
    rm -f "$tmp"
    return 0
}

# Write session.md atomically — YAML frontmatter + body in one filesystem write.
# Bypasses Obsidian CLI for reliability; Obsidian's file watcher indexes it.
# Args: $1=absolute_file_path, $2=frontmatter (no --- delimiters), $3=body
write_session_md() {
    local file_path="$1"
    local frontmatter="$2"
    local body="$3"
    local tmp
    mkdir -p "$(dirname "$file_path")"
    # Through a temp file and a rename, like every other writer here, because a plain
    # redirect truncates the target first and then fills it. The end hook reaches this
    # line at about 1.4 s against a 1.5-second budget, so a cancellation can land inside
    # the write, and what a half-written note loses is the `## Transcript` pointer, which
    # under the reference-only architecture is the only record of where the conversation
    # lives. rename is atomic, so a reader sees the old note or the new one and never a
    # truncated one.
    tmp="${file_path}.write.$$"
    if printf '%s\n' "---" "$frontmatter" "---" "" "$body" > "$tmp" 2>/dev/null; then
        mv "$tmp" "$file_path"
    else
        # Out of space, or an unwritable directory. Leaving the existing note alone is the
        # only safe answer: a partial note is worse than a stale one.
        rm -f "$tmp"
        return 1
    fi
    return 0
}

# Append an entry to the KB operation log (_meta/log.md).
# Creates the file with a table header if it does not exist.
# Args: $1=kb_path, $2=operation_type (ingest|query|lint|index-rebuild),
#       $3=operator (session-recap|kb-ingest|kb-lookup|kb-lint), $4=details
append_kb_log() {
    local kb_path="$1"
    local op_type="$2"
    local operator="$3"
    local details="$4"
    local log_file="$kb_path/_meta/log.md"
    local timestamp
    timestamp=$(date -u '+%Y-%m-%d %H:%M')

    mkdir -p "$kb_path/_meta"

    if [ ! -f "$log_file" ]; then
        cat > "$log_file" << 'HEADER'
---
title: Knowledge Bank Operation Log
type: log
---

# Operation Log

| Timestamp | Operation | Operator | Details |
|-----------|-----------|----------|---------|
HEADER
    fi

    echo "| ${timestamp} | ${op_type} | ${operator} | ${details} |" >> "$log_file"
}

# Print a file's lines last-first. `tail -r` is BSD-only: GNU tail rejects it, and
# every caller sends stderr to /dev/null, so on Linux each reverse scan came back empty.
# macOS has no tac, which is why the BSD form stays as the fallback.
reverse_lines() {
    if command -v tac >/dev/null 2>&1; then tac "$@"; else tail -r "$@"; fi
}

# Read customTitle from a Claude Code session transcript.
# Args: $1=cwd (working directory of the session)
#       $2=session_id
# Returns: customTitle on stdout (empty if not found or no /rename was used)
# Note: Claude Code uses cwd (not git repo root) for the project hash.
read_custom_title() {
    local cwd="$1"
    local session_id="$2"
    local hash=$(echo "$cwd" | sed 's|[/.]|-|g')
    local transcript="$HOME/.claude/projects/$hash/${session_id}.jsonl"
    [ -f "$transcript" ] || return 0
    reverse_lines "$transcript" 2>/dev/null \
        | grep -m1 '"type":"custom-title"' \
        | jq -r '.customTitle // empty' 2>/dev/null
}

# The per-folder recap lock, shared by recap_status.sh and session_end.sh so there is
# one implementation of the protocol rather than two that can drift apart.
#
# mkdir is atomic on every filesystem this runs on, and macOS has no flock. The lock
# serialises two writers that would otherwise lose each other's work: the end hook,
# which reads a note's properties and rewrites the whole file, and a recap marking its
# subject done in between those two steps.
#
# A holder must release before invoking recap_status.sh, which takes the lock itself.
# Nesting would deadlock the hook against its own stamp. That is safe to do because
# each part is atomic on its own and the transition table refuses anything a writer
# slipped into the gap.
#
# Every caller that acquires must release on exit through a trap, not only on the happy
# path: a process killed while holding this lock leaves a directory that blocks every
# writer until it ages past a minute.
# Args: $1=session_folder, $2=max attempts in 50 ms steps (default 40, so 2 s)
# Returns: 0 when held, 1 when it timed out (callers proceed unlocked rather than
#          abandon a write; the note matters more than the serialisation)
recap_lock_acquire() {
    local folder="$1" max="${2:-40}" lock="$1/.recap.lock" i=0 mtime now
    [ -d "$folder" ] || return 1

    # The overwhelmingly common case: nobody holds it, one syscall, no forks.
    mkdir "$lock" 2>/dev/null && return 0

    # Held. Decide once whether it is a corpse, before spending anything on waiting: a
    # lock older than a minute belongs to a writer that crashed, since no writer here
    # holds it for more than a few file writes. Checking this per iteration cost a stat
    # and a date fork each time round for an answer that cannot change in the 0.2 s a
    # caller on a clock is prepared to wait.
    #
    # Branch on the platform, the idiom this repo already uses in ccfind and kb-lint.
    # Chaining the two forms with `||` does not work: `-f` means --file-system on GNU, so
    # `stat -f %m` prints a filesystem block on *stdout* and exits 1, and the fallback then
    # appends the real epoch to that block. `[ -gt ]` on the result errors ("integer
    # expression expected") and reads false, so the staleness test could never be true and
    # one leaked lock would refuse every recap of that session forever.
    if [[ "$OSTYPE" == darwin* ]]; then
        mtime=$(stat -f %m "$lock" 2>/dev/null || echo 0)
    else
        mtime=$(stat -c %Y "$lock" 2>/dev/null || echo 0)
    fi
    now=$(date +%s)
    if [ "$mtime" -gt 0 ] && [ $(( now - mtime )) -gt 60 ]; then
        rm -rf "$lock" 2>/dev/null || true
        printf '%s broke stale lock pid=%s\n' \
            "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$$" >> "$folder/recap.log" 2>/dev/null || true
        mkdir "$lock" 2>/dev/null && return 0
    fi

    # Live, so wait for it. max counts attempts; each costs a `sleep` fork, which measures
    # nearer 70 ms than the 50 ms asked for, so the default 40 is about 2.8 s in practice.
    # A caller on a clock passes far less: SessionEnd has about 1.5 s for the whole hook,
    # and spending it here would get the hook killed before writing the note at all —
    # losing ended_at, the duration, the transcript pointer and the rebuilt body, which is
    # a far worse outcome than the lost update this lock exists to prevent.
    while [ "$i" -lt "$max" ]; do
        sleep 0.05
        mkdir "$lock" 2>/dev/null && return 0
        i=$(( i + 1 ))
    done
    return 1
}

# Args: $1=session_folder
# Returns: always 0; releasing a lock this process does not hold is a no-op worth
#          tolerating, because the alternative is a hook that exits holding one.
recap_lock_release() {
    rmdir "$1/.recap.lock" 2>/dev/null || rm -rf "$1/.recap.lock" 2>/dev/null || true
    return 0
}

# Start a command that has to outlive this process, including the case where this
# process is killed rather than exiting.
#
# Measured 2026-09-16, running a project-level SessionEnd hook that overran its timeout:
# when Claude Code cancels a hook it kills the hook's whole process tree. A child
# backgrounded with a plain `&` died. So did one that called `setsid` and then exec'd,
# because setsid changes the session but leaves the process a direct child, and a walk of
# the tree still finds it. Only the double fork survived: the intermediate exits at once,
# so the survivor is reparented to launchd and is no longer in the tree being walked.
# With the same hook exiting normally all three survived, so this matters exactly when a
# hook is under time pressure — which is when a SessionEnd hook usually is.
#
# The command inherits no stdio: a detached process writing to a terminal that is being
# torn down is how a pane ends up with output nobody asked for.
# Args: the command and its arguments
# Returns: 0 once handed off. The command's own success is unobservable by design, so
#          anything worth knowing must be logged by the command itself.
spawn_detached() {
    [ $# -gt 0 ] || return 0
    if command -v perl >/dev/null 2>&1; then
        perl -MPOSIX -e '
            fork and exit 0;                 # parent returns to the caller immediately
            POSIX::setsid() or die "setsid: $!";
            fork and exit 0;                 # session leader exits, orphaning the worker
            exec @ARGV or die "exec: $!";
        ' -- "$@" >/dev/null 2>&1 </dev/null &
    else
        # No perl, so no double fork available. A plain background child still survives a
        # hook that exits normally, which is the common case; it will not survive a
        # cancelled one. Better than declining to launch at all.
        ( "$@" >/dev/null 2>&1 </dev/null & ) &
    fi
    return 0
}

# Count prompt-shaped user records in a transcript, for the recap's statistics only.
# The SessionEnd predicate deliberately does not call this: measured over 245 vault
# sessions, a "fewer than five messages" test exempted 129 of them, several above a
# thousand lines, because sessions here are long autonomous runs driven by a slash
# command and a handful of prompts. The predicate tests transcript length instead,
# which also keeps a jq pass out of the hook's budget.
#
# A slash command the user typed arrives as a <command-name> record and counts as the
# human input it is; only the echo shapes <local-command-stdout> and
# <local-command-caveat> are excluded. The number also includes messages from other
# sessions and the compaction preamble, which is why callers label it "User prompts
# (approx.)" rather than claiming it counts human-typed messages. A malformed record
# ends the jq pass, so a truncated transcript undercounts rather than failing.
# Args: $1=transcript_path
# Returns: a count on stdout; 0 when the file is missing
count_user_messages() {
    local transcript="$1"
    [ -f "$transcript" ] || { echo 0; return 0; }
    jq -r 'select(.type == "user" and .isMeta != true)
           | (.message.content // empty) as $c
           | if ($c | type) == "string" then
                 (if ($c | startswith("<local-command")) then empty else 1 end)
             elif ($c | type) == "array" then
                 (if ([$c[] | select(.type == "text")] | length) > 0 then 1 else empty end)
             else empty end' "$transcript" 2>/dev/null \
        | wc -l | tr -d ' '
    return 0
}

# Rename the enclosing terminal container to the session name.
# Supports tmux (window) and Herdr (pane); no-op outside both.
# Args: $1=session_name (empty → no-op)
# Never returns non-zero (callers may run under set -e); output suppressed
# (hook stdout is reserved for the hook protocol JSON).
rename_terminal_window() {
    local name="$1"
    [ -n "$name" ] || return 0

    if [ -n "$TMUX_PANE" ]; then
        tmux set-window-option -t "$TMUX_PANE" automatic-rename off 2>/dev/null
        tmux rename-window -t "$TMUX_PANE" "$name" 2>/dev/null
    fi

    if [ -n "$HERDR_PANE_ID" ]; then
        # Hooks may run with a minimal PATH; herdr installs to ~/.local/bin
        local herdr_bin
        herdr_bin=$(command -v herdr 2>/dev/null || echo "$HOME/.local/bin/herdr")
        if [ -x "$herdr_bin" ]; then
            "$herdr_bin" pane rename "$HERDR_PANE_ID" "$name" >/dev/null 2>&1
            rename_herdr_agent "$name" "$herdr_bin"
        fi
    fi

    return 0
}

# Name the Herdr agent in the current pane after the session name, so other
# agents can target it by name (herdr agent prompt|wait|get <name>).
# Herdr requires ^[a-z][a-z0-9_-]{0,31}$ and uniqueness across live agents;
# on collision, retry with the pane id as a suffix (e.g. "...-w2p5").
# Re-applying the current name to the same agent is a no-op (exit 0).
# Args: $1=session_name, $2=path_to_herdr_binary
# Returns: always 0 (best-effort; callers may run under set -e)
rename_herdr_agent() {
    local name="$1"
    local herdr_bin="$2"
    local agent_name suffix err

    agent_name=$(printf '%s' "$name" | tr '[:upper:]' '[:lower:]' \
        | sed -E 's/[^a-z0-9_-]+/-/g; s/^[^a-z]+//' | cut -c1-32 | sed -E 's/-+$//')
    [ -n "$agent_name" ] || return 0

    err=$("$herdr_bin" agent rename "$HERDR_PANE_ID" "$agent_name" 2>&1 >/dev/null) && return 0
    case "$err" in
        *agent_name_taken*)
            suffix=$(printf '%s' "$HERDR_PANE_ID" | tr '[:upper:]' '[:lower:]' | tr -cd 'a-z0-9')
            agent_name=$(printf '%s' "$agent_name" | cut -c1-$((31 - ${#suffix})) | sed -E 's/-+$//')
            "$herdr_bin" agent rename "$HERDR_PANE_ID" "${agent_name}-${suffix}" >/dev/null 2>&1 || true
            ;;
    esac

    return 0
}

# Label the hc terminal hosting this session with its session folder, so whatever shows
# the terminal (the Herdr app's Files panel) can show the folder without guessing it
# from a working directory (ADR-0012). Declared, never detected: outside an hc terminal
# nothing is set. Idempotent, so every SessionStart re-sets the same value and a /clear
# changes nothing.
#
# The write runs in a background job that the hook does not wait for, and retries for about
# ten seconds. Made inside the start hook, it landed in one start of four on the clouddesk:
# a session start is that machine's busiest moment (Claude Code's first render, a dozen MCP
# servers spawning, every plugin's start hooks), and hc stalled or missed the half-second
# bound. The job leaves the hook's process group through spawn_detached's double fork,
# because Claude Code kills that group when it cancels a hook: measured on both machines, a
# plain `&` child and a `( … & )` child died at a 2 s hook timeout and the double fork lived,
# while a hook that exits normally leaves all three alone. Its stdin, stdout and stderr are
# /dev/null, so Claude Code is never left waiting on the hook's output pipe.
# Args: $1=absolute session folder (empty → no-op)
# Never returns non-zero and prints nothing: a hook's stdout is its JSON payload, and a
# label is never worth failing a hook for.
label_hc_terminal() {
    [ -n "${1:-}" ] && [ -n "${HC_TERMINAL_ID:-}" ] || return 0
    command -v hc >/dev/null 2>&1 || [ -x "$HOME/.local/bin/hc" ] || return 0
    spawn_detached "${BASH:-bash}" -c '. "$1" >/dev/null 2>&1; _hc_session_label_retry "$2"' \
        _ "$_SB_COMMON_DIR/obsidian_helpers.sh" "$1" || true
    return 0
}

# Remove that label at a real SessionEnd, in hc's documented `key=` form. Synchronous and
# bounded, unlike the write: the gate needs this claude alive and in the terminal's
# foreground, which it still is while its end hook runs and is not a moment later, so a
# removal left to a background job would be refused. Finishing first also means a session
# started next in the same terminal always labels after it. It landed in every test.
# Returns: always 0; output suppressed, as above
unlabel_hc_terminal() {
    [ -n "${HC_TERMINAL_ID:-}" ] || return 0
    ( _hc_session_label_once "" ) >/dev/null 2>&1 || true
    return 0
}

# The background half of label_hc_terminal: an attempt of up to about two seconds, then
# another a second later, until the label is written, claude is gone, or about ten seconds
# have passed
# (SECOND_BRAIN_LABEL_RETRY_S shortens that for tests). Each attempt runs the whole gate
# again, so a session that has exited is never labelled late, and a claude that is not in
# the foreground group is refused on every attempt rather than once: a nested one keeps
# being refused until it exits or the window closes, at the cost of a few quick `hc get`
# calls, and a view of the foreground that lags a moment cannot lose the label for good,
# as a single refusal would. One race remains: an attempt
# whose gate has just passed can land after claude exits and its end hook removes the
# label. That is harmless, because the panel trusts a label only while claude is the
# terminal's foreground program.
# Args: $1=value
_hc_session_label_retry() {
    local deadline=$(( $(date +%s) + ${SECOND_BRAIN_LABEL_RETRY_S:-10} ))
    while :; do
        _hc_session_label_once "$1" 70
        [ $? -eq 2 ] || return 0
        [ "$(date +%s)" -lt "$deadline" ] || return 0
        sleep 1
    done
}

# One attempt at the label, the one place that knows the key, so setting and removing
# cannot drift apart. hc is reached through hc_bin, because hooks may run with a minimal
# PATH; hc installs to ~/.local/bin, which the clouddesk's non-interactive PATH lacks.
#
# Only the session the terminal runs may touch its label. A nested claude, such as a
# `claude -p` run from a Bash tool, inherits $HC_TERMINAL_ID as well, and without this
# gate it would relabel the host with its own folder and then remove the host's label at
# its own end. So when $CLAUDE_PID is set, the label is written only if this claude is in
# the terminal's foreground process group. hc's `foreground.pid` is that group's id, the
# terminal's tcgetpgrp: checked against `ps -o tpgid=` on both machines. The group, not the
# pid, because claude is not always the group's leader. On the clouddesk, toolbox starts it
# as a shim that runs a wrapper that runs Claude Code, with no exec at any step, so hc
# reports the shim's pid while $CLAUDE_PID is Claude Code's, and a pid comparison refused
# every session there. A wrapper that stays in the foreground job keeps claude in its group,
# so a launch like that is labelled too. A nested claude is still refused: a Bash-tool
# command runs in a session of its own with no terminal, so nothing it starts can be in a
# terminal's foreground group. What claude starts outside a Bash tool, its MCP servers say,
# does share the group, and a claude started from there would pass; none is, today. A
# $CLAUDE_PID that names no live process is refused as well, and without $CLAUDE_PID there
# is nothing to compare, so the call goes ahead.
#
# The attempt, the check and the write together, is bounded: a core that is down or
# restarting keeps hc waiting for seconds while it tries to start one. About half a second
# for the end hook's removal, which the hook waits on; about two seconds for an attempt in
# the background job, which nothing waits on, and which a busy machine needs: there even a
# working hc can take longer than half a second, and a bound that cuts every attempt short
# would retry until the window closed without ever landing. The
# check runs as a plain pipeline, not inside $(...), so its hc and jq are direct children of
# the job and go with it when it is cut off; the ps before it is local and does not hang, so
# a capture is fine there. jq reads the answer with `-n` and `input`, so an empty answer is an
# error rather than a pass: jq 1.6, the clouddesk's, exits 0 under a plain `-e` when it reads
# nothing at all, and a hc that answered nothing would have let the write through.
# Args: $1=value (empty → remove), $2=bound in 20 ms polls (default 18, about half a second)
# Returns: 0 written; 1 refused for good (no hc, or claude is gone); 2 not this time (no
# answer in time, or claude not in the foreground group), so another attempt may land
_hc_session_label_once() {
    local hc_bin pid n=0 limit="${2:-18}"
    hc_bin=$(hc_bin)
    [ -x "$hc_bin" ] || return 1
    {
        if [ -n "${CLAUDE_PID:-}" ]; then
            pg=$(ps -o pgid= -p "$CLAUDE_PID" | tr -d ' ')
            [ -n "$pg" ] || exit 1
            "$hc_bin" get "$HC_TERMINAL_ID" --json \
                | jq -en --arg pg "$pg" 'input | (.foreground.pid | tostring) == $pg' >/dev/null
            [ $? -eq 0 ] || exit 2
        fi
        "$hc_bin" label "$HC_TERMINAL_ID" "second-brain.session=$1" || exit 2
    } &
    pid=$!
    while kill -0 "$pid" 2>/dev/null; do
        [ "$n" -lt "$limit" ] || { pkill -P "$pid"; kill "$pid"; wait "$pid"; return 2; }
        sleep 0.02; n=$((n + 1))
    done
    wait "$pid"
}

# ── Terminal hosts ───────────────────────────────────────────────────────────────
# Which terminal host owns this process's terminal (GLOSSARY.md), read from the variable
# each host sets and never from which binaries are installed: this machine has all of them.
#   herdr-tui   the Herdr TUI: HERDR_ENV=1, a pane id, and the herdr binary
#   herdr-app   the Herdr app: an hc terminal (HC_TERMINAL_ID) and the hc binary; the
#               window lives on another machine, so panes are never split from here
#   rex         Rex: a pane named by REX_BLOCK in its full form, and the rex binary
#   none        anything else: tmux, a bare terminal, a detached process
# The TUI is tested first. A TUI pane opened inside an hc terminal carries both sets of
# variables, and the host that owns the pane is the TUI. Rex comes after both Herdr hosts, the
# order in which the ticket dispatcher reads a caller's backend, and REX_BLOCK counts by its form
# alone, with no call to Rex to check it.
# Returns: one word on stdout; always 0
terminal_host() {
    if [ "${HERDR_ENV:-}" = "1" ] && [ -n "${HERDR_PANE_ID:-}" ] && [ -x "$(herdr_bin)" ]; then
        echo herdr-tui
    elif [ -n "${HC_TERMINAL_ID:-}" ] && [ -x "$(hc_bin)" ]; then
        echo herdr-app
    elif rex_block_valid "${REX_BLOCK:-}" && [ -x "$(rex_bin)" ]; then
        echo rex
    else
        echo none
    fi
    return 0
}

# Hooks may run with a minimal PATH; both binaries install to ~/.local/bin.
herdr_bin() { command -v herdr 2>/dev/null || echo "$HOME/.local/bin/herdr"; }
hc_bin() { command -v hc 2>/dev/null || echo "$HOME/.local/bin/hc"; }
# Rex installs there too, and names its folder in each of its panes as REX_BIN_DIR.
rex_bin() { command -v rex 2>/dev/null || echo "${REX_BIN_DIR:-$HOME/.local/bin}/rex"; }

# Is this a pane of Rex in the full form Rex gives REX_BLOCK, `block:` and a UUID? Nothing shorter
# counts, so a stray or hand-made value never makes Rex the host. Globs, not a regex, so the
# helpers keep loading under zsh.
# Args: $1=candidate
rex_block_valid() {
    case "$1" in
        block:*[!0-9a-f-]*) return 1 ;;
        block:????????-????-????-????-????????????) return 0 ;;
    esac
    return 1
}

# Is an hc terminal free, that is, sitting at its own shell prompt? `hc get` reports the
# terminal's root program as `pid` and whatever holds the foreground as `foreground.pid`.
# Measured: a shell at its prompt reports itself; a busy one reports the program running,
# claude while a session is up, sleep for a sleeping job. A finished or unknown terminal
# answers nothing live and reads `gone`.
# Args: $1=hc terminal address
# Returns: free | busy | gone on stdout; always 0
hc_terminal_state() {
    local pid fg state
    { IFS= read -r pid; IFS= read -r fg; IFS= read -r state; } \
        < <("$(hc_bin)" get "$1" --json 2>/dev/null \
            | jq -r '.pid // "", .foreground.pid // "", .state // ""' 2>/dev/null)
    if [ -z "$pid" ] || [ "$state" != "live" ]; then printf 'gone\n'
    elif [ "$fg" = "$pid" ]; then printf 'free\n'
    else printf 'busy\n'
    fi
    return 0
}

# ── Recap groups (ADR-0013) ──────────────────────────────────────────────────────
# Is this a recap group's key, as a launcher declares one in SECOND_BRAIN_RECAP_GROUP? Letters, digits,
# dot, underscore and hyphen, at most 64 characters. A key is compared for equality and never parsed;
# the rule is there because the key also names the group's state folder and its recap session. `.` and
# `..` pass the character rule and are refused all the same, since as a folder name each is another
# folder. The match runs in the C locale: elsewhere a range such as a-z takes in accented letters.
# Args: $1=candidate
# Returns: 0 when it is a key
recap_group_key_valid() {
    local LC_ALL=C
    case "${1:-}" in ''|.|..|*[!A-Za-z0-9._-]*) return 1 ;; esac
    [ "${#1}" -le 64 ]
}

# The folder where the group command keeps one group's state: its lock, the record of its run, the
# digests, the members a run claimed, and its log. Under $HOME and nowhere else. A tick in a crontab
# and a person at a shell must agree on it, and XDG_STATE_HOME is set for one and not for the other.
# Args: $1=key
recap_group_state_dir() { printf '%s/.local/state/second-brain/groups/%s' "$HOME" "$1"; }

# The name of a group's recap session and of the terminal it runs in: `recap-` and the key in lower
# case, cut to the terminal host's 32 characters by the rule the launcher applies to every name.
# Args: $1=key
recap_group_session_name() {
    printf 'recap-%s' "$1" | tr '[:upper:]' '[:lower:]' \
        | sed -E 's/[^a-z0-9_-]+/-/g' | cut -c1-32 | sed -E 's/-+$//'
}

# One value of a key=value state file, such as a group's manifest or the record of its run.
# Args: $1=file, $2=key
# Returns: the value on stdout; empty when the file or the key is missing
state_value() {
    local k v
    [ -f "$1" ] || return 0
    while IFS='=' read -r k v; do
        [ "$k" = "$2" ] && { printf '%s' "$v"; return 0; }
    done < "$1"
    return 0
}

# The recap status of each session folder named on stdin, one per line: `<status><TAB><folder>` in the
# order given, `-` for a note with no status or no note at all. One awk for the whole list, because a
# group has hundreds of members and a reader per member would cost three processes each.
recap_member_statuses() {
    awk '{
        f = $0 "/session.md"; st = ""; fm = 0
        while ((getline line < f) > 0) {
            if (line == "---") { if (++fm == 2) break; continue }
            if (fm == 1 && line ~ /^recap_status:/) {
                st = line; sub(/^recap_status:[ \t]*/, "", st); gsub(/^"|"$/, "", st)
            }
        }
        close(f)
        print (st == "" ? "-" : st) "\t" $0
    }'
}

# When a process started, as its stat line gives it: field 22, in clock ticks since boot. Claude Code's
# session registry records the same number as `procStart`, and the group command records it for its own
# run, since a pid alone names whatever process holds it now. Empty where there is no /proc, as on
# macOS, or no such process. SECOND_BRAIN_PROC names another folder to read, for the regression suite.
# Args: $1=pid
proc_start_time() {
    local stat
    { IFS= read -r stat < "${SECOND_BRAIN_PROC:-/proc}/$1/stat"; } 2>/dev/null || return 0
    # The command name sits in parentheses and may itself hold blanks and parentheses, so the fields
    # are counted from the last closing one: state, then eighteen more, then the start.
    set -- ${stat##*) }
    printf '%s' "${20:-}"
    return 0
}

# Does this process run, and is it the one that started then? A zombie does not run. With a start that
# is not a number there is nothing to compare, and where there is no /proc the start cannot be read, so
# in both cases a live pid is taken at its word: the mistake that leaves possible is to wait for a
# process that has gone, never to treat a live one as gone.
# Args: $1=pid, $2=start as proc_start_time gives it (optional)
# Returns: 0 when it runs
process_runs() {
    local proc="${SECOND_BRAIN_PROC:-/proc}" pid="${1:-}" want="${2:-}" stat
    case "$pid" in ''|*[!0-9]*) return 1 ;; esac
    if [ ! -d "$proc" ]; then
        kill -0 "$pid" 2>/dev/null
        return
    fi
    { IFS= read -r stat < "$proc/$pid/stat"; } 2>/dev/null || return 1
    set -- ${stat##*) }
    [ "${1:-}" != "Z" ] || return 1
    case "$want" in ''|*[!0-9]*) return 0 ;; esac
    [ "${20:-}" = "$want" ]
}

# Where Claude Code keeps a session's transcript, for a note that does not say. The end hook writes
# the pointer, so a session that ended without its end hook has none. Claude Code files a transcript
# under the session's cwd with every character that is not a letter or a digit turned into a hyphen
# (measured 2026-11-11: 32 of 32 live sessions). That rule is not documented, so when it finds nothing
# the id is looked for under every project folder: a session id names one transcript.
# Args: $1=cwd, $2=session id
# Returns: the path on stdout; empty when there is no transcript
session_transcript_path() {
    local cwd="${1:-}" id="${2:-}" root="$HOME/.claude/projects" f
    [ -n "$id" ] || return 0
    if [ -n "$cwd" ]; then
        f="$root/$(printf '%s' "$cwd" | sed 's|[^A-Za-z0-9]|-|g')/$id.jsonl"
        [ -f "$f" ] && { printf '%s' "$f"; return 0; }
    fi
    for f in "$root"/*/"$id.jsonl"; do
        [ -f "$f" ] && { printf '%s' "$f"; return 0; }
    done
    return 0
}

# Resolve an existing session folder. Never creates anything, never guesses a
# date: returns empty when the session has no folder yet, so callers decide.
# Args: $1=kb_path, $2=session_id
# Returns: absolute folder path on stdout (empty if none exists)
resolve_session_folder() {
    local kb_path="$1" session_id="$2" cached matches
    cached=$(cat "/tmp/second-brain-folder-$session_id" 2>/dev/null)
    if [ -n "$cached" ] && [ -d "$cached" ]; then
        echo "$cached"
        return 0
    fi
    matches=("$kb_path/_sessions"/*/"$session_id")
    [ -d "${matches[0]}" ] && echo "${matches[0]}"
    return 0
}

# Nearest ancestor session id for a forked session, read from the folder markers
# the fork replays from its parent's history. Empty for a session that is not a
# fork. The last marker is the nearest ancestor; the first is the lineage root.
# Args: $1=transcript_path, $2=own_session_id
# Returns: session id on stdout (empty if none)
transcript_forked_from() {
    local transcript="$1" self="$2"
    [ -f "$transcript" ] || return 0
    # Only a hook-injected marker replayed as an attachment counts. The text
    # alone is not enough: a conversation that reads a hook script, or quotes
    # another session's registration line inside a tool result, puts the same
    # words in the transcript and would be misread as a parent.
    # And only the marker's own path names a session. The hook's whole stdout is
    # stored as one record, so the record carrying this session's marker also
    # carries the recap notice, which lists other sessions by folder path; read
    # whole, the record made the notice's last entry the parent of every session
    # started while it was listed. The path ends at the JSON-escaped newline or
    # the closing quote, so the match stops at the first backslash or quote.
    head -200 "$transcript" 2>/dev/null \
        | grep '"type":"attachment"' \
        | grep -o 'Session folder created: [^"\\]*' \
        | grep -o '_sessions/[0-9][0-9-]*/[0-9a-f-]\{36\}' \
        | sed 's|.*/||' \
        | grep -v "^${self}$" \
        | tail -1
    return 0
}

# Vault-relative folder path for a session that already has one.
# Args: $1=kb_path, $2=session_id
# Returns: "_sessions/<date>/<id>" on stdout (empty when the session has none)
session_folder_relpath() {
    local kb_path="$1" session_id="$2" folder
    [ -n "$session_id" ] || return 0
    folder=$(resolve_session_folder "$kb_path" "$session_id")
    [ -n "$folder" ] || return 0
    printf '_sessions/%s/%s' "$(basename "$(dirname "$folder")")" "$(basename "$folder")"
}

# The Lineage body section, regenerated from the note's own properties by both
# the start and the end hook. Every note is called session.md, so a bare
# [[session]] link is ambiguous across the whole vault; the link carries the
# full dated folder path and shows the name as its alias. A session whose
# counterpart has no folder is recorded by id, which is still followable.
# Args: $1=kb_path, $2=forked_from, $3=forked_from_name,
#       $4=delegated_by, $5=delegated_by_name
# Returns: the section on stdout, or nothing when there is no lineage
session_lineage_body() {
    local kb_path="$1" fid="$2" fname="$3" did="$4" dname="$5" rel lines=""
    if [ -n "$fid" ]; then
        rel=$(session_folder_relpath "$kb_path" "$fid")
        if [ -n "$rel" ]; then
            lines="${lines}- Forked from: [[${rel}/session|${fname:-$fid}]]
"
        else
            lines="${lines}- Forked from: ${fid}
"
        fi
    fi
    if [ -n "$did" ]; then
        rel=$(session_folder_relpath "$kb_path" "$did")
        if [ -n "$rel" ]; then
            lines="${lines}- Delegated by: [[${rel}/session|${dname:-$did}]]
"
        else
            lines="${lines}- Delegated by: ${did}
"
        fi
    fi
    [ -n "$lines" ] || return 0
    printf '## Lineage\n%s' "$lines"
}

# Rebuild a missing session note from what the transcript still knows.
# Never overwrites an existing note, and never refiles a session under today
# when its folder already says which day it belongs to. Timing comes from the
# transcript's birth time, which is the session's own start even for a fork,
# whose first records are its parent's replayed history.
# tags and summary are deliberately left empty: nothing outside the note holds them.
# Args: $1=kb_path, $2=session_id, $3=transcript_path, $4=cwd (optional hint)
# Returns: the session folder path on stdout
rebuild_session_md() {
    local kb_path="$1" session_id="$2" transcript="$3" cwd="$4"
    local folder date_dir started project branch forked title birth
    local forked_name forked_folder body lineage

    folder=$(resolve_session_folder "$kb_path" "$session_id")
    [ -n "$cwd" ] || cwd=$(head -200 "$transcript" 2>/dev/null \
        | grep -o '"cwd":"[^"]*"' | head -1 | sed 's/"cwd":"//; s/"$//')

    # Birth time, branched on the platform rather than chained. `%B` is BSD-only, and on
    # GNU `stat -f '%B'` is a filesystem query: it prints a block on stdout and exits 1,
    # which is *non-empty*, so the guard below passed and `date -u -r` was handed that
    # block — leaving started_at blank and date_dir empty, which files a rebuilt session
    # under today rather than its real date.
    #
    # There is no portable birth time. GNU's is `%W`, which arrived in coreutils 8.31 and
    # reads 0 wherever the filesystem has none, so off darwin this degrades to mtime. That
    # is the session's last write rather than its start, which is minutes late and can
    # cross midnight; it is chosen over the transcript's own first timestamp because that
    # timestamp belongs to the *parent* for a forked session (see the note above this
    # function), and mtime is always at least this session's own file. If fork replay is
    # ever confirmed not to carry the parent's timestamps, the first record is the better
    # source on both platforms and this branch can go away entirely.
    if [[ "$OSTYPE" == darwin* ]]; then
        birth=$(stat -f '%B' "$transcript" 2>/dev/null || echo "")
    else
        birth=$(stat -c %W "$transcript" 2>/dev/null || echo "")
        [ "${birth:-0}" -gt 0 ] 2>/dev/null || birth=$(stat -c %Y "$transcript" 2>/dev/null || echo "")
    fi
    if [ -n "$birth" ]; then
        # `date -r` also differs: BSD reads an epoch, GNU reads a reference *file* and
        # errors on a number. GNU spells the epoch `-d @<seconds>`.
        if [[ "$OSTYPE" == darwin* ]]; then
            started=$(date -u -r "$birth" +%Y-%m-%dT%H:%M:%S)
            date_dir=$(date -r "$birth" +%Y-%m-%d)
        else
            started=$(date -u -d "@$birth" +%Y-%m-%dT%H:%M:%S)
            date_dir=$(date -d "@$birth" +%Y-%m-%d)
        fi
    fi

    # An existing folder is authoritative about the date; only fall back to the
    # transcript's birth day, and to today only when even that is unavailable.
    if [ -n "$folder" ]; then
        date_dir=$(basename "$(dirname "$folder")")
    else
        [ -n "$date_dir" ] || date_dir=$(date +%Y-%m-%d)
        folder="$kb_path/_sessions/$date_dir/$session_id"
    fi

    mkdir -p "$folder/docs"
    echo "$folder" > "/tmp/second-brain-folder-$session_id"

    if [ ! -f "$folder/session.md" ]; then
        # The domain comes from the shared resolver, never the directory name:
        # a rebuild that invented a basename here would undo ADR-0004 for every
        # note recovered at resume, pre-compact or exit.
        [ -n "$cwd" ] && project=$(resolve_project "$cwd" "$kb_path")
        [ -n "$cwd" ] && branch=$(git -C "$cwd" branch --show-current 2>/dev/null)
        forked=$(transcript_forked_from "$transcript" "$session_id")
        title=$(reverse_lines "$transcript" 2>/dev/null \
            | grep -m1 '"type":"custom-title"' \
            | jq -r '.customTitle // empty' 2>/dev/null)
        forked_name=""
        if [ -n "$forked" ]; then
            forked_folder=$(resolve_session_folder "$kb_path" "$forked")
            [ -n "$forked_folder" ] && forked_name=$(read_frontmatter_prop \
                "$forked_folder/session.md" "session_name")
        fi
        body="# Session: $session_id"
        lineage=$(session_lineage_body "$kb_path" "$forked" "$forked_name" "" "")
        [ -n "$lineage" ] && body="$body

$lineage"
        # Every value a person can influence is escaped. This is the one writer
        # nothing rewrites afterwards, so an unescaped quote here leaves the note
        # unparseable for the rest of the session rather than for one hop.
        write_session_md "$folder/session.md" "schema_version: \"2.1\"
session_id: \"$session_id\"
date: $date_dir
project: \"$(yaml_escape "$project")\"
cwd: \"$(yaml_escape "$cwd")\"
git_branch: \"$(yaml_escape "$branch")\"
started_at: $started
docs_path: \"_sessions/$date_dir/$session_id/docs\"
forked_from: \"$(yaml_escape "$forked")\"
forked_from_name: \"$(yaml_escape "$forked_name")\"
delegated_by: \"\"
delegated_by_name: \"\"
transcript_source: \"$(yaml_escape "$transcript")\"
session_name: \"$(yaml_escape "$title")\"
ended_at:
duration_seconds:
summary:
tags:" "$body"
    fi

    echo "$folder"
}

if [ -n "${BASH_VERSION:-}" ]; then  # zsh has no `export -f`
export -f yaml_escape
export -f yaml_unescape
export -f read_frontmatter_prop
export -f read_frontmatter_props
export -f read_frontmatter_list
export -f set_frontmatter_prop
export -f write_session_md
export -f session_folder_relpath
export -f session_lineage_body
export -f append_kb_log
export -f reverse_lines
export -f read_custom_title
export -f rename_terminal_window
export -f rename_herdr_agent
export -f label_hc_terminal
export -f unlabel_hc_terminal
export -f _hc_session_label_retry
export -f _hc_session_label_once
export -f terminal_host
export -f herdr_bin
export -f hc_bin
export -f rex_bin
export -f rex_block_valid
export -f hc_terminal_state
export -f recap_group_key_valid
export -f recap_group_state_dir
export -f recap_group_session_name
export -f state_value
export -f recap_member_statuses
export -f proc_start_time
export -f process_runs
export -f session_transcript_path
export -f resolve_session_folder
export -f transcript_forked_from
export -f rebuild_session_md
export -f set_frontmatter_list
export -f count_user_messages
export -f recap_lock_acquire
export -f recap_lock_release
export -f spawn_detached
fi
