#!/bin/bash
# ═══════════════════════════════════════════════════════════════════════════════
# LPS-STATUSLINE: Custom Status Line for Claude Code
# ═══════════════════════════════════════════════════════════════════════════════
# A rich, informative status line showing:
#   • Model name (fable/opus/sonnet/haiku + version) with color coding
#   • Reasoning effort level, color-coded by tier
#   • Git repo name, branch, and file change count
#   • Context window usage percentage
#   • Prompt cache: time it goes cold, or tokens to re-cache once cold
#   • Usage quota (5-hour and 7-day limits) from Claude Code's native data
#   • Consumption pace indicator
#   • Fast mode indicator (⚡)
#   • User's last message (second line)
#
# Colors: the terminal's own palette, so it follows a light or dark theme
#         (Gruvbox in the comments below; edit colors below to customize)
# Repository: https://github.com/pedrotspinola/lps-statusline
# ═══════════════════════════════════════════════════════════════════════════════

# ─────────────────────────────────────────────────────────────────────────────
# User config
# ─────────────────────────────────────────────────────────────────────────────
# Show 🚨🚨🚨 when a usage window is exhausted (>=100%). Off by default;
# set to 1 here or export LPS_STATUSLINE_EXTRA_USAGE=1 to enable.
SHOW_EXTRA_USAGE="${LPS_STATUSLINE_EXTRA_USAGE:-0}"

# Prompt-cache section ("cache until 19h42" / "cache cold 90k"). On by default;
# set to 0 here or export LPS_STATUSLINE_CACHE=0 to hide it.
SHOW_CACHE="${LPS_STATUSLINE_CACHE:-1}"

# Clock format for "cache until <time>" (strftime, rendered by bash's printf).
# Default 19h42; export LPS_STATUSLINE_TIME_FORMAT='%H:%M' for 19:42.
CACHE_TIME_FORMAT="${LPS_STATUSLINE_TIME_FORMAT:-%Hh%M}"

# ─────────────────────────────────────────────────────────────────────────────
# ANSI Color Codes - the terminal's own palette
# ─────────────────────────────────────────────────────────────────────────────
# Every color is a palette index, not a fixed RGB value, so the terminal's
# theme decides the actual color: a light theme gets its own darker accents,
# and switching theme recolors the status line at once, as it does Claude
# Code's "*-ansi" themes. Fixed 24-bit Gruvbox Dark colors (the previous
# default) were unreadable on a light background: cream text on cream.
#
# Index → what it is in Gruvbox Dark / Gruvbox Light:
#   Foreground   39 (default)  #ebdbb2 / #3c3836  primary text
#   Yellow       93 (color11)  #fabd2f / #b57614  highlights
#   Red          91 (color9)   #fb4934 / #9d0006  errors, critical states
#   Green        92 (color10)  #b8bb26 / #79740e  success, low usage
#   Aqua         96 (color14)  #8ec07c / #427b58  secondary accent, info
#   Blue         94 (color12)  #83a598 / #076678  muted accent
#   Purple       95 (color13)  #d3869b / #8f3f71  special elements
#   Orange  38;5;208 (color208) #fe8019 / #af3a03  warm accent — the 16-color
#                 palette has no orange; 208 is xterm's orange (#ff8700) unless
#                 the terminal theme sets color208
#   Gray         90 (color8)   #928374 / #928374  muted/secondary text
#
# To pin exact colors whatever the terminal theme, use 24-bit codes instead,
# e.g. GRV_YELLOW=$'\033[38;2;250;189;47m' for Gruvbox Dark yellow.
# ─────────────────────────────────────────────────────────────────────────────
# ANSI-C quoting ($'...') stores REAL escape bytes so the final output can be
# printed with %s — never %b, which would reinterpret backslashes inside data
# (e.g. a last message containing "C:\config" would truncate the whole line).
RESET=$'\033[0m'
BOLD=$'\033[1m'
DIM=$'\033[2m'

# Primary text - the terminal's default foreground
FG=$'\033[39m'

# Accent colors (bright palette entries)
GRV_YELLOW=$'\033[93m'
GRV_RED=$'\033[91m'
GRV_GREEN=$'\033[92m'
GRV_AQUA=$'\033[96m'
GRV_BLUE=$'\033[94m'
GRV_PURPLE=$'\033[95m'
GRV_ORANGE=$'\033[38;5;208m'
GRV_GRAY=$'\033[90m'

# ─────────────────────────────────────────────────────────────────────────────
# Separator Style (choose your favorite!)
# ─────────────────────────────────────────────────────────────────────────────
# Style 1: Classic pipes
# SEP="${DIM}${FG} │ ${RESET}"

# Style 2: Powerline-ish arrows
# SEP="${DIM}${GRV_AQUA} ❯ ${RESET}"

# Style 3: Dots
# SEP="${DIM}${FG} • ${RESET}"

# Style 4: Diamond separators
# SEP="${DIM}${GRV_PURPLE} ◆ ${RESET}"

# Style 5: Double angle
# SEP="${DIM}${GRV_AQUA} » ${RESET}"

# Style 6: Simple pipe (current) - Gruvbox gray
SEP="${GRV_GRAY} | ${RESET}"

# ─────────────────────────────────────────────────────────────────────────────
# Extract Data from JSON (a single jq process validates stdin and extracts)
# ─────────────────────────────────────────────────────────────────────────────
# jq prints a row only if all of stdin parses (-s reads it whole first) and is a
# JSON object. No row → "invalid input". That includes valid JSON that is not an
# object ([], "x", 42, null): Claude Code always sends an object. If a field has
# an unexpected type, the row is empty, and so are all the fields.
# The row is read whole first: a native Windows jq.exe ends its lines with CRLF,
# and the CR would stay glued to the last field.
# Use IFS=$'\t' to split only on tabs (display_name may contain spaces)
# IMPORTANT: Use "_" placeholder for empty strings to prevent bash read from
# collapsing consecutive tabs (empty fields get skipped otherwise)
if ! IFS= read -r row < <(
    jq -rs '
        .[0] | select(type == "object") |
        try ([
            ((.workspace.current_dir // .cwd // "") | if . == "" then "_" else . end),
            ((.model.id // "") | if . == "" then "_" else . end),
            ((.model.display_name // "") | if . == "" then "_" else . end),
            (.context_window.context_window_size // 200000),
            ((.effort.level // "") | if . == "" then "_" else . end),
            ((.rate_limits.five_hour.used_percentage // "") | if . == "" then "_" else . end),
            ((.rate_limits.five_hour.resets_at // "") | if . == "" then "_" else . end),
            ((.rate_limits.seven_day.used_percentage // "") | if . == "" then "_" else . end),
            ((.rate_limits.seven_day.resets_at // "") | if . == "" then "_" else . end),
            (.fast_mode // false),
            ((.context_window.used_percentage // "") | if . == "" then "_" else . end),
            (.prompt_cache.caching_observed // false),
            (.prompt_cache.warm // false),
            ((.prompt_cache.expires_at // "") | if . == "" then "_" else . end),
            (.prompt_cache.misses // 0),
            ((.prompt_cache.last_miss_cause.causes[0] // "") | if . == "" then "_" else . end),
            ((.prompt_cache.recache_tokens_if_cold // "") | if . == "" then "_" else . end),
            ((.transcript_path // "") | if . == "" then "_" else . end),
            ((.context_window.current_usage // {}) | (.input_tokens // 0) + (.cache_read_input_tokens // 0) + (.cache_creation_input_tokens // 0))
        ] | @tsv) catch ""' 2>/dev/null
)
then
    printf 'invalid input'
    exit 0
fi
row=${row%$'\r'}
IFS=$'\t' read -r cwd model_id model_display ctx_size effort_level five_used five_reset seven_used seven_reset fast_mode ctx_used_pct pc_observed pc_warm pc_expires pc_misses pc_cause pc_recache transcript_path ctx_tokens <<< "$row"
# Convert placeholders back to empty strings
[ "$cwd" = "_" ] && cwd=""
[ "$model_id" = "_" ] && model_id=""
[ "$model_display" = "_" ] && model_display=""
[ "$effort_level" = "_" ] && effort_level=""
[ "$five_used" = "_" ] && five_used=""
[ "$five_reset" = "_" ] && five_reset=""
[ "$seven_used" = "_" ] && seven_used=""
[ "$seven_reset" = "_" ] && seven_reset=""
[ "$ctx_used_pct" = "_" ] && ctx_used_pct=""
[ "$pc_expires" = "_" ] && pc_expires=""
[ "$pc_cause" = "_" ] && pc_cause=""
[ "$pc_recache" = "_" ] && pc_recache=""
[ "$transcript_path" = "_" ] && transcript_path=""
# @tsv doubles every backslash. These two are paths that get opened, and on
# Windows every path has backslashes (C:\Users\me\project).
cwd=${cwd//\\\\/\\}
transcript_path=${transcript_path//\\\\/\\}
ctx_used_pct=${ctx_used_pct%.*}   # truncate decimals

# ─────────────────────────────────────────────────────────────────────────────
# Parse Model Name (fable/mythos/opus/sonnet/haiku + version)
# ─────────────────────────────────────────────────────────────────────────────
# This script runs on every update, so its functions set a variable instead of
# printing: $(function) would start a process each time. Below, "→ REPLY" marks
# a function that leaves its result in REPLY.

# Model id, display name → MODEL_FORMATTED, e.g. "opus4.6"
parse_model() {
    local model_str="$1"
    local display="$2"
    local model_name=""
    local version=""

    # Convert to lowercase for matching
    local lower_model="${model_str,,}"
    local lower_display="${display,,}"

    # Determine model family
    if [[ "$lower_model" == *"fable"* ]] || [[ "$lower_display" == *"fable"* ]]; then
        model_name="fable"
    elif [[ "$lower_model" == *"mythos"* ]] || [[ "$lower_display" == *"mythos"* ]]; then
        model_name="mythos"
    elif [[ "$lower_model" == *"opus"* ]] || [[ "$lower_display" == *"opus"* ]]; then
        model_name="opus"
    elif [[ "$lower_model" == *"haiku"* ]] || [[ "$lower_display" == *"haiku"* ]]; then
        model_name="haiku"
    elif [[ "$lower_model" == *"sonnet"* ]] || [[ "$lower_display" == *"sonnet"* ]]; then
        model_name="sonnet"
    else
        # Unknown family: use the display name as-is (it may already contain
        # its own version — appending an extracted one would double it)
        MODEL_FORMATTED="${display:-unknown}"
        return
    fi

    # Version: from the model id first, because it is structured. A part of the
    # version is 1-2 digits and ends at a character that is not a letter or a
    # digit, so a date (20250514) or a context size (1m) is never taken for one.
    local part='([0-9]{1,2})' end='($|[^0-9a-z])'
    # After the family name: opus-4-8 → 4.8, sonnet-4-20250514 → 4
    local after_family="${model_name}-${part}([-.]${part})?${end}"
    # Before it, in older ids: 3-5-sonnet → 3.5, 3-opus → 3
    local before_family="(^|[^0-9a-z])${part}([-.]${part})?-${model_name}"
    # In a display name: Opus 4.6 → 4.6
    local in_display="(^|[^0-9.])${part}([.]${part})?${end}"
    local parenthesised='^([^(]*)[(][^)]*[)](.*)$'

    if [[ "$lower_model" =~ $after_family ]]; then
        version="${BASH_REMATCH[1]}${BASH_REMATCH[3]:+.${BASH_REMATCH[3]}}"
    elif [[ "$lower_model" =~ $before_family ]]; then
        version="${BASH_REMATCH[2]}${BASH_REMATCH[4]:+.${BASH_REMATCH[4]}}"
    else
        # No version in the id: first number in the display name, without its
        # parenthesised parts ("Opus (1M context)" has no version)
        while [[ "$lower_display" =~ $parenthesised ]]; do
            lower_display="${BASH_REMATCH[1]}${BASH_REMATCH[2]}"
        done
        if [[ "$lower_display" =~ $in_display ]]; then
            version="${BASH_REMATCH[2]}${BASH_REMATCH[4]:+.${BASH_REMATCH[4]}}"
        fi
    fi

    # Combine: e.g., "opus4.6", "sonnet4.5" (no version: just the family)
    MODEL_FORMATTED="${model_name}${version}"
}

parse_model "$model_id" "$model_display"

# Model color based on type (Gruvbox palette)
case "$MODEL_FORMATTED" in
    fable*|mythos*) MODEL_COLOR="$GRV_PURPLE" ;;  # Purple for Mythos-class tier
    opus*)          MODEL_COLOR="$GRV_ORANGE" ;;  # Warm orange for premium model
    sonnet*)        MODEL_COLOR="$GRV_BLUE" ;;    # Muted blue for mid-tier
    haiku*)         MODEL_COLOR="$GRV_AQUA" ;;    # Aqua for fast model
    *)              MODEL_COLOR="$FG" ;;          # Default foreground
esac

# Effort level suffix: (low|medium|high|xhigh|max), lightly color-coded by tier
# Omitted entirely when the model doesn't support effort (field absent)
EFFORT_SECTION=""
if [ -n "$effort_level" ]; then
    case "$effort_level" in
        low)    EFFORT_COLOR="$GRV_GRAY" ;;
        medium) EFFORT_COLOR="$GRV_AQUA" ;;
        high)   EFFORT_COLOR="$GRV_YELLOW" ;;
        xhigh)  EFFORT_COLOR="$GRV_ORANGE" ;;
        max)    EFFORT_COLOR="$GRV_RED" ;;
        *)      EFFORT_COLOR="$GRV_GRAY" ;;
    esac
    EFFORT_SECTION="${DIM}${GRV_GRAY}(${RESET}${EFFORT_COLOR}${effort_level}${RESET}${DIM}${GRV_GRAY})${RESET}"
fi

# Fast mode indicator: ⚡ only when fast mode is active
FAST_SECTION=""
if [ "$fast_mode" = "true" ]; then
    FAST_SECTION="⚡"
fi

# ─────────────────────────────────────────────────────────────────────────────
# Git Information (repo name, branch, file count)
# ─────────────────────────────────────────────────────────────────────────────
# Last component of a path or URL → REPLY, as basename does: trailing slashes
# are ignored and "/" stays "/"
base_name() {
    local path="$1" windows_path='^([A-Za-z]:[\\/]|\\\\)'
    # C:\Users\me\project or \\server\share\dir: the separators are backslashes.
    # Elsewhere a backslash is an ordinary character of a name and is kept.
    if [[ "$path" =~ $windows_path ]]; then
        path="${path//\\//}"
    fi
    REPLY="${path%"${path##*[!/]}"}"
    REPLY="${REPLY##*/}"
    if [ -z "$REPLY" ] && [ -n "$path" ]; then
        REPLY="/"
    fi
}

# Prints "<changed files>\t<branch>\t<repo>" for directory $1, or nothing if it is
# not in a git repo. Runs in a subshell (it changes directory and shell options).
# The repo name goes last because it can be empty (a bare repo without a remote)
# and read would skip an empty field in any other place.
git_info() {
    local remote_url root branch status

    cd "$1" > /dev/null 2>&1 || return
    git rev-parse --git-dir > /dev/null 2>&1 || return

    # Repo name from the remote URL, or from the root folder without one
    REPLY=""
    remote_url=$(git config --get remote.origin.url 2>/dev/null)
    if [ -n "$remote_url" ]; then
        base_name "$remote_url"
        [ "$REPLY" = ".git" ] || REPLY="${REPLY%.git}"
    fi
    if [ -z "$REPLY" ]; then
        root=$(git rev-parse --show-toplevel 2>/dev/null)
        base_name "$root"
    fi

    # Current branch, or @<short hash> when HEAD is detached
    branch=$(git branch --show-current 2>/dev/null)
    if [ -z "$branch" ]; then
        branch="@$(git rev-parse --short HEAD 2>/dev/null)"
    fi

    # Count all files in git status (tracked changes + untracked files), one per
    # line: split on newlines only, with globbing off, and count the pieces
    status=$(git status --porcelain 2>/dev/null)
    set -f
    local IFS=$'\n'
    # shellcheck disable=SC2086  # splitting is the point
    set -- $status

    printf '%s\t%s\t%s\n' "$#" "$branch" "$REPLY"
}

GIT_SECTION=""

# Check for Claude project markers (CLAUDE.md OR .claude/) - fast stat calls
HAS_CLAUDE_PROJECT=false
if [ -f "$cwd/CLAUDE.md" ] || [ -d "$cwd/.claude" ]; then
    HAS_CLAUDE_PROJECT=true
fi

# No output from git_info (not a repo) makes read fail, and the section is skipped
if [ -n "$cwd" ] && [ -d "$cwd" ] &&
    IFS=$'\t' read -r GIT_STATUS_COUNT BRANCH REPO_NAME < <(git_info "$cwd"); then
    # Color for file count: green if 0, yellow if 1-5, red if more (Gruvbox)
    if [ "$GIT_STATUS_COUNT" -eq 0 ]; then
        FILE_COUNT_COLOR="${GRV_GREEN}"
        FILE_ICON="✓"
    elif [ "$GIT_STATUS_COUNT" -le 5 ]; then
        FILE_COUNT_COLOR="${GRV_YELLOW}"
        FILE_ICON="△"
    else
        FILE_COUNT_COLOR="${GRV_RED}"
        FILE_ICON="●"
    fi

    # Build git section: repo(branch) | files - repo name uses accent yellow
    GIT_SECTION="${BOLD}${GRV_YELLOW}${REPO_NAME}${RESET}"
    GIT_SECTION="${GIT_SECTION}${GRV_GRAY}(${RESET}${FG}${BRANCH}${RESET}${GRV_GRAY})${RESET}"
    GIT_SECTION="${GIT_SECTION}${SEP}${FILE_COUNT_COLOR}${FILE_ICON} ${GIT_STATUS_COUNT}${RESET}"
fi

# ─────────────────────────────────────────────────────────────────────────────
# Working Directory (ALWAYS shown first)
# Color: Gruvbox red if missing both CLAUDE.md and .claude/, aqua otherwise
# ─────────────────────────────────────────────────────────────────────────────
WORKDIR_SECTION=""
if [ -n "$cwd" ]; then
    base_name "$cwd"
    WORKDIR_NAME="$REPLY"
    # Color based on Claude project markers: aqua if valid, muted red if missing
    if [ "$HAS_CLAUDE_PROJECT" = true ]; then
        WORKDIR_SECTION="${GRV_AQUA}${WORKDIR_NAME}${RESET}"
    else
        WORKDIR_SECTION="${DIM}${GRV_RED}${WORKDIR_NAME}${RESET}"
    fi
fi

# ─────────────────────────────────────────────────────────────────────────────
# Reading the transcript
# Both readers want the LAST matching entry of a file that can pass 100 MB, and
# jq needs about 7 ms per MB. So grep drops the lines that cannot match before
# jq parses anything, and only the end of the file is read; the whole file is
# the fallback when the end has no match (a long turn with large tool results).
# The grep patterns cannot match words quoted inside a message: within a JSON
# string the quotes are escaped (\"type\":\"user\").
# ─────────────────────────────────────────────────────────────────────────────
TRANSCRIPT_TAIL=4000000   # bytes read from the end of the transcript first

# $1: a reader function (transcript lines on stdin, prints its last match)
# → REPLY. The tail can start in the middle of a line, so readers parse each
# line with "fromjson?", which skips a broken one.
from_transcript() {
    REPLY=$(tail -c "$TRANSCRIPT_TAIL" "$transcript_path" 2>/dev/null | "$1")
    [ -n "$REPLY" ] || REPLY=$("$1" < "$transcript_path" 2>/dev/null)
    REPLY=${REPLY%$'\r'}   # CRLF from a native Windows jq.exe
}

# Reader: context tokens of the last main-thread response
last_context_tokens() {
    LC_ALL=C grep -aF '"usage"' | jq -rR '
        fromjson? | objects |
        select(.message.usage? and .isSidechain != true and .isApiErrorMessage != true) |
        .message.usage |
        (.input_tokens // 0) + (.cache_read_input_tokens // 0) + (.cache_creation_input_tokens // 0)
    ' 2>/dev/null | tail -n 1
}

# ─────────────────────────────────────────────────────────────────────────────
# Context Window Usage
# Tokens of the last response, as a share of the whole context window. They
# come from context_window.current_usage on stdin; when that is empty (no
# response yet in this process, or right after /compact), from the last usage
# entry in the transcript; then from Claude Code's own used_percentage; then
# from a 20k estimate (conversation start, shown with "~").
# ─────────────────────────────────────────────────────────────────────────────
CONTEXT_SECTION=""

# Check if we have valid context window data (ctx_size > 0)
if [ -n "$ctx_size" ] && [ "$ctx_size" -gt 0 ] 2>/dev/null; then
    # 20k baseline: system prompt (~3k), tools (~15k), memory (~300), env/framing (~2k)
    baseline=20000
    pct_prefix=""

    if ! [[ "$ctx_tokens" =~ ^[0-9]+$ ]] || [ "$ctx_tokens" -eq 0 ]; then
        ctx_tokens=0
        if [[ -n "$transcript_path" && -f "$transcript_path" ]]; then
            from_transcript last_context_tokens
            [[ "$REPLY" =~ ^[0-9]+$ ]] && ctx_tokens=$REPLY
        fi
    fi

    if [ "$ctx_tokens" -gt 0 ]; then
        pct=$((ctx_tokens * 100 / ctx_size))
    elif [[ "$ctx_used_pct" =~ ^[0-9]+$ ]]; then
        # Fall back to Claude Code's own pre-computed percentage
        pct=$ctx_used_pct
    else
        # At conversation start, use baseline estimate
        pct=$((baseline * 100 / ctx_size))
        pct_prefix="~"
    fi

    # Cap at 100%
    [ "$pct" -gt 100 ] && pct=100

    # Color based on percentage (Gruvbox palette)
    if [ "$pct" -lt 40 ]; then
        PCT_COLOR="${GRV_GREEN}"
    elif [ "$pct" -lt 70 ]; then
        PCT_COLOR="${GRV_YELLOW}"
    else
        PCT_COLOR="${GRV_RED}"
    fi
    CONTEXT_SECTION="${PCT_COLOR}🧠 ${pct_prefix}${pct}%${RESET}"
fi

# ─────────────────────────────────────────────────────────────────────────────
# Prompt Cache (native prompt_cache from Claude Code's JSON input, ≥ 2.1.251)
#   warm:    cache until 19h42   clock time the cached prefix expires
#   cold:    cache cold 90k      tokens the next message writes to the cache again
#   misses:  ✗2 tools            misses this session + likely cause of the last one
# A clock time, not a countdown: between events Claude Code only re-runs this
# script when the cache expires (or every statusLine.refreshInterval seconds),
# so a countdown would show a stale value exactly while you are away.
# Hidden when the field is absent, the provider reports no cache tokens, or
# SHOW_CACHE is 0/false/off/no (see User config).
# ─────────────────────────────────────────────────────────────────────────────
CACHE_SECTION=""

# 89823 -> 90k, 1234567 -> 1.2M (→ REPLY)
format_tokens() {
    local n="$1" k tenths
    k=$(( (n + 500) / 1000 ))
    if [ "$k" -ge 1000 ]; then
        tenths=$(( (n + 50000) / 100000 ))
        REPLY="$((tenths / 10)).$((tenths % 10))M"
    elif [ "$n" -ge 1000 ]; then
        REPLY="${k}k"
    else
        REPLY="$n"
    fi
}

# Short label for a miss cause (→ REPLY). Names come from Claude Code's closed set
# (PROMPT_CACHE_MISS_CAUSES); unlisted ones fall back to "x_y_changed" -> "x y".
cache_cause_label() {
    case "$1" in
        ttl_expired_5m)             REPLY="idle 5m" ;;
        ttl_expired_1h)             REPLY="idle 1h" ;;
        likely_server_side)         REPLY="server" ;;
        messages_rewritten)         REPLY="history" ;;
        tools_changed)              REPLY="tools" ;;
        cache_scope_or_ttl_changed) REPLY="ttl" ;;
        "")                         REPLY="unknown" ;;
        *)                          REPLY="${1%_changed}"; REPLY="${REPLY//_/ }" ;;
    esac
}

case "${SHOW_CACHE,,}" in
    0|false|off|no) pc_observed=false ;;
esac

if [ "$pc_observed" = "true" ]; then
    if [ "$pc_warm" = "true" ]; then
        if [[ "$pc_expires" =~ ^[0-9]+$ ]]; then
            printf -v cache_until "%(${CACHE_TIME_FORMAT})T" "$pc_expires"
            CACHE_SECTION="${GRV_GRAY}cache${RESET} ${GRV_GREEN}until ${cache_until}${RESET}"
        else
            CACHE_SECTION="${GRV_GRAY}cache${RESET} ${GRV_GREEN}warm${RESET}"
        fi
    else
        CACHE_SECTION="${GRV_GRAY}cache${RESET} ${GRV_BLUE}cold${RESET}"
        if [[ "$pc_recache" =~ ^[0-9]+$ ]] && [ "$pc_recache" -gt 0 ]; then
            format_tokens "$pc_recache"
            CACHE_SECTION="${CACHE_SECTION} ${GRV_ORANGE}${REPLY}${RESET}"
        fi
    fi

    if [[ "$pc_misses" =~ ^[0-9]+$ ]] && [ "$pc_misses" -gt 0 ]; then
        cache_cause_label "$pc_cause"
        CACHE_SECTION="${CACHE_SECTION} ${GRV_YELLOW}✗${pc_misses} ${REPLY}${RESET}"
    fi
fi

# ─────────────────────────────────────────────────────────────────────────────
# User's Last Message (extracted from transcript)
# The last message the human typed, on one line, without control characters
# ─────────────────────────────────────────────────────────────────────────────
# Reader: the last message the human typed.
# jq prints one line per such message; tail keeps the last one.
# - grep keeps only "user" entries and drops those that carry a tool result,
#   which hold most of the bytes and never hold typed text.
# - Each transcript line is parsed by itself (-R, fromjson?), so the result
#   is the same for the whole file or only its end, and a line cut in half
#   is ignored.
# - Content is a string, or an array whose first text element is used.
# - "user" entries the human did not type are skipped: by flag or origin,
#   then by how the text starts, because several kinds carry no flag and
#   older transcripts have no origin.
# - Whitespace and control characters (\p{Cc}: U+0000-1F, U+007F-9F) become
#   one space, so an escape sequence in the message never reaches the
#   terminal. The text is cut first: gsub takes over a minute on 1 MB.
# - The tags Claude Code wraps around what was typed are left out, after
#   the skips, so they decide nothing about which entry is shown:
#     <command-name>/model</command-name>…<command-args>opus</command-args>
#       → /model opus   (the three tags come in either order; args optional)
#     <pasted_content id="a1">text</pasted_content id="a1">  → text
# Tested with jq 1.6, 1.7.1 and 1.8.2.
last_user_message() {
    LC_ALL=C grep -aF '"type":"user"' | LC_ALL=C grep -avF '"type":"tool_result"' | jq -Rr '
        fromjson? | objects |
        select(.type == "user") |
        select((.isMeta or .isSidechain or .isCompactSummary) | not) |
        select((.origin.kind? // "") != "task-notification") |
        .message.content? |
        if type == "array" then
            [.[] | objects | select(.type == "text") | .text][0]
        else
            .
        end |
        strings | .[0:2000] |
        gsub("[\\s\\p{Cc}]+"; " ") | ltrimstr(" ") | rtrimstr(" ") |
        select(. != "") |
        select([startswith(
            "[Request interrupted",
            "<local-command",
            "<bash-stdout>",
            "<task-notification>",
            "<teammate-message ",
            "Another Claude session sent a message: <teammate-message "
        )] | any | not) |
        if startswith("<command-") then
            (
                (capture("<command-name>(?<n>[^<]*)</command-name>").n) as $name |
                ((capture("<command-args>(?<a>.*?)(</command-args>|$)").a) // "") as $args |
                ($name + " " + $args) | ltrimstr(" ") | rtrimstr(" ") | select(. != "")
            ) // .
        else
            .
        end |
        gsub("</?pasted_content[^>]*>"; " ") |
        gsub("  +"; " ") | ltrimstr(" ") | rtrimstr(" ") |
        select(. != "")
    ' 2>/dev/null | tail -n 1
}

USER_MESSAGE=""
if [[ -n "$transcript_path" && -f "$transcript_path" ]]; then
    from_transcript last_user_message
    USER_MESSAGE="$REPLY"
fi

# ─────────────────────────────────────────────────────────────────────────────
# Usage Quota + Reset Time (native rate_limits from Claude Code's JSON input)
# Format: 31% ⏱️ 2h40m (5h limit with colored percentage and aqua countdown)
# 7d section shown separately only if > 65%
# 🚨 extra-usage sirens are opt-in via SHOW_EXTRA_USAGE (see User config)
# ─────────────────────────────────────────────────────────────────────────────
USAGE_SECTION=""
SEVEN_DAY_SECTION=""
EXTRA_SECTION=""
PACE_SECTION=""

# Truncate decimals (used_percentage may be fractional) and validate.
# 5h and 7d are computed independently — one may be present without the other.
five_pct=""
seven_pct=""
if [ -n "$five_used" ]; then
    five_pct=${five_used%.*}
    [[ "$five_pct" =~ ^[0-9]+$ ]] || five_pct=0
fi
if [ -n "$seven_used" ]; then
    seven_pct=${seven_used%.*}
    [[ "$seven_pct" =~ ^[0-9]+$ ]] || seven_pct=0
fi

if [ -n "$five_pct" ]; then
    # Color based on 5h percentage only (Gruvbox palette)
    if [ "$five_pct" -lt 50 ]; then
        USAGE_COLOR="${GRV_GREEN}"
    elif [ "$five_pct" -lt 75 ]; then
        USAGE_COLOR="${GRV_YELLOW}"
    else
        USAGE_COLOR="${GRV_RED}"
    fi

    # Reset countdown from resets_at (epoch seconds)
    reset_formatted=""
    hours_part=0
    mins_part=0
    if [[ "$five_reset" =~ ^[0-9]+$ ]]; then
        printf -v now_epoch '%(%s)T' -1
        rem_secs=$((five_reset - now_epoch))
        [ "$rem_secs" -lt 0 ] && rem_secs=0
        hours_part=$((rem_secs / 3600))
        mins_part=$(( (rem_secs % 3600) / 60 ))
        if [ "$hours_part" -gt 0 ]; then
            reset_formatted="${hours_part}h${mins_part}m"
        else
            reset_formatted="${mins_part}m"
        fi
    fi

    # Build 5h section: 31% ⏱️ 2h40m
    if [ -n "$reset_formatted" ]; then
        USAGE_SECTION="${USAGE_COLOR}${five_pct}%${RESET} ⏱️ ${GRV_AQUA}${reset_formatted}${RESET}"
    else
        USAGE_SECTION="⏱️ ${USAGE_COLOR}${five_pct}%${RESET}"
    fi

    # ─────────────────────────────────────────────────────────────────────────
    # Pace Indicator: shows if consuming quota at sustainable rate
    # pace = quota_used_pct / time_elapsed_pct
    # where time_elapsed_pct = (5 - hours_remaining) / 5
    # ─────────────────────────────────────────────────────────────────────────
    if [ -n "$reset_formatted" ]; then
        # Hours remaining as x100 integer (e.g., 3h24m = 340)
        hours_remaining_x100=$((hours_part * 100 + mins_part * 100 / 60))

        # time_elapsed_pct = (5 - hours_remaining) / 5
        # In x100 terms: (500 - hours_remaining_x100) / 5
        time_elapsed_x100=$(( (500 - hours_remaining_x100) * 100 / 500 ))

        # Edge case: if time_elapsed is 0 or negative (just started), show green
        if [ "$time_elapsed_x100" -le 5 ]; then
            PACE_SECTION="🟢"
        else
            # pace = quota_used_pct / time_elapsed_pct
            # Both five_pct and time_elapsed_x100 are percentages (0-100)
            # pace_x100 = pace * 100 for integer comparison
            pace_x100=$((five_pct * 100 / time_elapsed_x100))

            # Cap at 500 to prevent overflow with extreme values
            [ "$pace_x100" -gt 500 ] && pace_x100=500

            # Determine emoji based on pace (x100 scale: 100 = pace 1.0)
            if [ "$pace_x100" -lt 50 ]; then
                PACE_SECTION="💤"
            elif [ "$pace_x100" -lt 90 ]; then
                PACE_SECTION="🔵"
            elif [ "$pace_x100" -lt 105 ]; then
                PACE_SECTION="🟢"
            elif [ "$pace_x100" -lt 120 ]; then
                PACE_SECTION="🟡"
            elif [ "$pace_x100" -lt 140 ]; then
                PACE_SECTION="🟠"
            elif [ "$pace_x100" -lt 170 ]; then
                PACE_SECTION="🔴"
            else
                PACE_SECTION="🔥"
            fi
        fi
    fi
fi

# Build 7d section (independent of 5h): only show if > 65%
if [ -n "$seven_pct" ] && [ "$seven_pct" -gt 65 ]; then
    if [ "$seven_pct" -lt 75 ]; then
        SEVEN_DAY_COLOR="${GRV_YELLOW}"
    else
        SEVEN_DAY_COLOR="${GRV_RED}"
    fi
    SEVEN_DAY_SECTION="${SEVEN_DAY_COLOR}7d:${seven_pct}%${RESET}"
fi

# Extra usage section (opt-in): 🚨🚨🚨 when a usage window is exhausted
if [ "$SHOW_EXTRA_USAGE" = "1" ]; then
    if [ "${five_pct:-0}" -ge 100 ] || [ "${seven_pct:-0}" -ge 100 ]; then
        EXTRA_SECTION="🚨🚨🚨"
    fi
fi

# ─────────────────────────────────────────────────────────────────────────────
# Assemble the Status Line
# Sections in display order; an empty one is skipped, with its separator
# ─────────────────────────────────────────────────────────────────────────────
MODEL_SECTION=""
if [ -n "$MODEL_FORMATTED" ]; then
    MODEL_SECTION="${MODEL_COLOR}${MODEL_FORMATTED}${RESET}${EFFORT_SECTION}"
fi

SECTIONS=(
    "$WORKDIR_SECTION"      # colored by Claude project markers
    "$GIT_SECTION"          # repo(branch) | files, only in a git repo
    "$MODEL_SECTION"        # model(effort)
    "$FAST_SECTION"         # ⚡ only when fast mode is active
    "$CONTEXT_SECTION"      # 🧠 context window percentage
    "$CACHE_SECTION"        # cache until 19h42 | cache cold 90k (+ ✗N cause)
    "$USAGE_SECTION"        # 5h limit + reset time
    "$SEVEN_DAY_SECTION"    # 7d:N%, only above 65%
    "$EXTRA_SECTION"        # 🚨🚨🚨 opt-in, only when a window is exhausted
    "$PACE_SECTION"         # 💤🔵🟢🟡🟠🔴🔥 consumption rate (far right)
)

OUTPUT=""
for section in "${SECTIONS[@]}"; do
    if [ -n "$section" ]; then
        OUTPUT="${OUTPUT}${OUTPUT:+$SEP}${section}"
    fi
done

# ─────────────────────────────────────────────────────────────────────────────
# Build Second Line: User's Last Message
# ─────────────────────────────────────────────────────────────────────────────
SECOND_LINE=""

if [ -n "$USER_MESSAGE" ]; then
    # Terminal width: Claude Code sets COLUMNS; 80 if it is absent or invalid
    term_width=80
    [[ "$COLUMNS" =~ ^[1-9][0-9]*$ ]] && term_width=$COLUMNS

    # Claude Code can cut a line that is not at least 4 columns narrower than
    # the terminal, and "💬 " takes 3 columns. The rest is for the message,
    # "..." included; at least 20 characters are kept whatever the width.
    # This counts characters, not columns: emoji or CJK inside the message take
    # 2 columns each and can still make the line wider.
    max_msg_len=$((term_width - 7))
    [ "$max_msg_len" -lt 23 ] && max_msg_len=23

    # Truncate message if needed
    if [ "${#USER_MESSAGE}" -gt "$max_msg_len" ]; then
        USER_MESSAGE="${USER_MESSAGE:0:$((max_msg_len - 3))}..."
    fi

    SECOND_LINE="${GRV_GRAY}💬 ${USER_MESSAGE}${RESET}"
fi

# Print the final status line(s) — %s so data is never escape-expanded
printf '%s' "$OUTPUT"

# Print second line if we have a user message
if [ -n "$SECOND_LINE" ]; then
    printf '\n%s' "$SECOND_LINE"
fi
