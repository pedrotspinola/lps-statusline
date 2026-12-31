#!/bin/bash
# ═══════════════════════════════════════════════════════════════════════════════
# LPS-STATUSLINE Render Tests
# ═══════════════════════════════════════════════════════════════════════════════
# Feeds fixture JSON inputs through statusline.sh and asserts on the
# ANSI-stripped output. Run: bash tests/render-test.sh
# ═══════════════════════════════════════════════════════════════════════════════
# JSON fixtures are assembled by string concatenation on purpose:
# shellcheck disable=SC2089,SC2090

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
STATUSLINE="$SCRIPT_DIR/../statusline.sh"

PASS=0
FAIL=0

# Render a JSON fixture through the statusline, ANSI codes stripped
render() {
    echo "$1" | bash "$STATUSLINE" | sed -e 's/\x1b\[[0-9;]*m//g'
}

assert_contains() {
    local label="$1" output="$2" needle="$3"
    if [[ "$output" == *"$needle"* ]]; then
        PASS=$((PASS + 1))
        echo "  ok: $label"
    else
        FAIL=$((FAIL + 1))
        echo "FAIL: $label"
        echo "      expected to contain: $needle"
        echo "      got: $output"
    fi
}

assert_not_contains() {
    local label="$1" output="$2" needle="$3"
    if [[ "$output" != *"$needle"* ]]; then
        PASS=$((PASS + 1))
        echo "  ok: $label"
    else
        FAIL=$((FAIL + 1))
        echo "FAIL: $label"
        echo "      expected NOT to contain: $needle"
        echo "      got: $output"
    fi
}

# Future epochs for reset countdowns
NOW=$(date +%s)
IN_2H=$((NOW + 7200))
IN_1D=$((NOW + 86400))

RL='"rate_limits":{"five_hour":{"used_percentage":42,"resets_at":'$IN_2H'},"seven_day":{"used_percentage":30,"resets_at":'$IN_1D'}}'

# ─── Model families and effort ────────────────────────────────────────────────

out=$(render '{"cwd":"/tmp","model":{"id":"claude-fable-5","display_name":"Fable 5"},"effort":{"level":"xhigh"},"context_window":{"context_window_size":1000000},'$RL'}')
assert_contains "fable5 + xhigh effort" "$out" "fable5(xhigh)"

out=$(render '{"cwd":"/tmp","model":{"id":"claude-fable-5","display_name":"Fable"},"effort":{"level":"high"},"context_window":{"context_window_size":1000000},'$RL'}')
assert_contains "versionless display name falls back to model id" "$out" "fable5(high)"

out=$(render '{"cwd":"/tmp","model":{"id":"claude-mythos-5","display_name":"Mythos"},"effort":{"level":"max"},"context_window":{"context_window_size":1000000},'$RL'}')
assert_contains "mythos5 + max effort" "$out" "mythos5(max)"

out=$(render '{"cwd":"/tmp","model":{"id":"claude-opus-4-8","display_name":"Opus"},"effort":{"level":"max"},"context_window":{"context_window_size":1000000},'$RL'}')
assert_contains "opus4.8 + max effort" "$out" "opus4.8(max)"

out=$(render '{"cwd":"/tmp","model":{"id":"claude-opus-4-6","display_name":"Claude Opus 4.6"},"effort":{"level":"high"},"context_window":{"context_window_size":200000},'$RL'}')
assert_contains "legacy dotted display name still works" "$out" "opus4.6(high)"

out=$(render '{"cwd":"/tmp","model":{"id":"claude-sonnet-5","display_name":"Sonnet"},"effort":{"level":"medium"},"context_window":{"context_window_size":1000000},'$RL'}')
assert_contains "sonnet5 + medium effort" "$out" "sonnet5(medium)"

out=$(render '{"cwd":"/tmp","model":{"id":"claude-sonnet-4-5-20250929","display_name":"Sonnet 4.5"},"context_window":{"context_window_size":200000},'$RL'}')
assert_contains "dated model id parses version" "$out" "sonnet4.5"
assert_not_contains "no effort field -> no parentheses" "$out" "("

out=$(render '{"cwd":"/tmp","model":{"id":"claude-haiku-4-5-20251001","display_name":"Haiku"},"context_window":{"context_window_size":200000},'$RL'}')
assert_contains "haiku4.5" "$out" "haiku4.5"

# id|display name|expected. The version comes from the id; the display name is
# only the fallback. A date or a context size (1M) is never a version.
while IFS='|' read -r id display want; do
    out=$(render '{"cwd":"/tmp","model":{"id":"'"$id"'","display_name":"'"$display"'"},"context_window":{"context_window_size":200000}}')
    assert_contains "model '$id' / '$display' -> $want" "$out" "tmp | $want |"
done <<'CASES'
claude-fable-5-2|Fable 5.2|fable5.2
claude-opus-4-8[1m]|Opus (1M context)|opus4.8
claude-opus-4-8[1m]|Opus 4.8 (1M context)|opus4.8
claude-opus-4-20250514|Opus|opus4
claude-opus-4-1-20250805|Opus|opus4.1
claude-3-5-sonnet-20241022|Sonnet|sonnet3.5
claude-3-opus-20240229|Opus|opus3
us.anthropic.claude-opus-4-8-v1:0|Opus|opus4.8
anthropic.claude-sonnet-4-20250514-v1:0|Sonnet|sonnet4
claude-sonnet-4-5@20250929|Sonnet|sonnet4.5
anthropic/claude-opus-4.8|Opus|opus4.8
claude-sonnet-4-1m|Sonnet|sonnet4
claude-opus-20260101|Opus|opus
|Opus 4.6|opus4.6
|Claude 3.5 Sonnet|sonnet3.5
|Opus (1M context)|opus
|Opus (beta 2)|opus
|(1M context) Opus 4.6|opus4.6
CASES

# ─── Fast mode ────────────────────────────────────────────────────────────────

out=$(render '{"cwd":"/tmp","model":{"id":"claude-opus-4-8","display_name":"Opus"},"effort":{"level":"high"},"fast_mode":true,"context_window":{"context_window_size":1000000},'$RL'}')
assert_contains "fast mode shows electric ray" "$out" "⚡"

out=$(render '{"cwd":"/tmp","model":{"id":"claude-opus-4-8","display_name":"Opus"},"effort":{"level":"high"},"fast_mode":false,"context_window":{"context_window_size":1000000},'$RL'}')
assert_not_contains "fast mode off hides electric ray" "$out" "⚡"

# ─── Native quota (rate_limits) ───────────────────────────────────────────────

out=$(render '{"cwd":"/tmp","model":{"id":"claude-fable-5","display_name":"Fable 5"},"context_window":{"context_window_size":1000000},'$RL'}')
assert_contains "5h percentage shown" "$out" "42%"
assert_contains "reset countdown shown" "$out" "⏱️"
assert_not_contains "7d hidden at 30%" "$out" "7d:"

out=$(render '{"cwd":"/tmp","model":{"id":"claude-fable-5","display_name":"Fable 5"},"context_window":{"context_window_size":1000000},"rate_limits":{"five_hour":{"used_percentage":42,"resets_at":'$IN_2H'},"seven_day":{"used_percentage":80,"resets_at":'$IN_1D'}}}')
assert_contains "7d shown above 65%" "$out" "7d:80%"

out=$(render '{"cwd":"/tmp","model":{"id":"claude-fable-5","display_name":"Fable 5"},"context_window":{"context_window_size":1000000}}')
assert_not_contains "no rate_limits -> no quota section" "$out" "⏱️"

# ─── Extra-usage sirens (opt-in) ──────────────────────────────────────────────

OVER='{"cwd":"/tmp","model":{"id":"claude-fable-5","display_name":"Fable 5"},"context_window":{"context_window_size":1000000},"rate_limits":{"five_hour":{"used_percentage":110,"resets_at":'$IN_2H'},"seven_day":{"used_percentage":50,"resets_at":'$IN_1D'}}}'

out=$(echo "$OVER" | LPS_STATUSLINE_EXTRA_USAGE=1 bash "$STATUSLINE" | sed -e 's/\x1b\[[0-9;]*m//g')
assert_contains "sirens shown when opted in and >=100%" "$out" "🚨🚨🚨"

out=$(render "$OVER")
assert_not_contains "sirens hidden by default" "$out" "🚨"

out=$(echo '{"cwd":"/tmp","model":{"id":"claude-fable-5","display_name":"Fable 5"},"context_window":{"context_window_size":1000000},'$RL'}' | LPS_STATUSLINE_EXTRA_USAGE=1 bash "$STATUSLINE" | sed -e 's/\x1b\[[0-9;]*m//g')
assert_not_contains "sirens hidden when opted in but under 100%" "$out" "🚨"

# ─── Context window ───────────────────────────────────────────────────────────

out=$(render '{"cwd":"/tmp","model":{"id":"claude-fable-5","display_name":"Fable 5"},"context_window":{"context_window_size":1000000,"used_percentage":37},'$RL'}')
assert_contains "native used_percentage fallback (no transcript)" "$out" "🧠 37%"

out=$(render '{"cwd":"/tmp","model":{"id":"claude-fable-5","display_name":"Fable 5"},"context_window":{"context_window_size":1000000},'$RL'}')
assert_contains "baseline estimate when nothing available" "$out" "🧠 ~"

# ─── Reading the transcript ───────────────────────────────────────────────────

# T1: a 10% usage and a message that quotes JSON, then a sidechain usage, an
# API error and more than 4 MB of tool results (past TRANSCRIPT_TAIL), then a
# line cut in half, as when Claude Code is writing while the script reads.
tmp_transcript=$(mktemp)
usage_entry() { printf '{"type":"assistant",%s"message":{"usage":{"input_tokens":%s,"cache_read_input_tokens":0}}}\n' "$1" "$2"; }
{
    usage_entry '' 100000
    printf '%s\n' '{"type":"user","message":{"content":"why does \"type\":\"tool_result\" appear"}}'
    usage_entry '"isSidechain":true,' 900000
    usage_entry '"isApiErrorMessage":true,' 0
    printf '{"type":"user","message":{"content":[{"type":"tool_result","content":"%s"}]}}\n' "$(head -c 4500000 /dev/zero | tr '\0' x)"
    printf '%s' '{"type":"assistant","message":{"usage":{"input_tokens":7'
} > "$tmp_transcript"
TR='"cwd":"/tmp","transcript_path":"'"$tmp_transcript"'","model":{"id":"claude-fable-5","display_name":"Fable 5"}'

out=$(render '{'"$TR"',"context_window":{"context_window_size":1000000,"used_percentage":33,"current_usage":null}}')
assert_contains "no usage on stdin -> last main-thread usage in the transcript" "$out" "🧠 10%"
assert_contains "message further back than the tail is found; quoted JSON kept" "$out" '💬 why does "type":"tool_result" appear'

out=$(render '{'"$TR"',"context_window":{"context_window_size":1000000,"current_usage":{"input_tokens":50000,"output_tokens":9,"cache_creation_input_tokens":100000,"cache_read_input_tokens":100000}}}')
assert_contains "usage on stdin wins over the transcript" "$out" "🧠 25%"
rm -f "$tmp_transcript"

# ─── Prompt cache ─────────────────────────────────────────────────────────────

IN_45M=$((NOW + 2700))
BASE='"cwd":"/tmp","model":{"id":"claude-fable-5","display_name":"Fable 5"},"context_window":{"context_window_size":1000000},'$RL
pc() { render '{'"$BASE"',"prompt_cache":{'"$1"'}}'; }

printf -v until_default '%(%Hh%M)T' "$IN_45M"
out=$(pc '"warm":true,"caching_observed":true,"ttl":"1h","expires_at":'$IN_45M',"misses":0,"last_miss_cause":null,"recache_tokens_if_cold":89823')
assert_contains "warm cache shows the clock time it goes cold" "$out" "cache until $until_default |"
assert_not_contains "no misses -> no miss marker" "$out" "✗"

printf -v until_colon '%(%H:%M)T' "$IN_45M"
out=$(echo '{'"$BASE"',"prompt_cache":{"warm":true,"caching_observed":true,"expires_at":'$IN_45M',"misses":0}}' | LPS_STATUSLINE_TIME_FORMAT='%H:%M' bash "$STATUSLINE" | sed -e 's/\x1b\[[0-9;]*m//g')
assert_contains "time format is configurable" "$out" "cache until $until_colon |"

out=$(pc '"warm":true,"caching_observed":true,"expires_at":null,"misses":0')
assert_contains "warm without expires_at" "$out" "cache warm |"

out=$(pc '"warm":false,"caching_observed":true,"expires_at":null,"misses":0,"recache_tokens_if_cold":89823')
assert_contains "cold cache shows tokens to re-cache" "$out" "cache cold 90k |"

out=$(pc '"warm":false,"caching_observed":true,"expires_at":null,"misses":0,"recache_tokens_if_cold":null')
assert_contains "cold right after compaction (recache null)" "$out" "cache cold |"

out=$(pc '"warm":false,"caching_observed":true,"misses":0,"recache_tokens_if_cold":1234567')
assert_contains "millions formatted with one decimal" "$out" "cache cold 1.2M |"
out=$(pc '"warm":false,"caching_observed":true,"misses":0,"recache_tokens_if_cold":999600')
assert_contains "rounding up to a million switches unit" "$out" "cache cold 1.0M |"
out=$(pc '"warm":false,"caching_observed":true,"misses":0,"recache_tokens_if_cold":950')
assert_contains "under 1000 tokens shown as-is" "$out" "cache cold 950 |"

out=$(pc '"warm":true,"caching_observed":true,"expires_at":'$IN_45M',"misses":2,"last_miss_cause":{"causes":["tools_changed"],"tools_added":3,"tools_removed":0}')
assert_contains "misses with last cause" "$out" "cache until $until_default ✗2 tools |"

out=$(pc '"warm":false,"caching_observed":true,"misses":1,"last_miss_cause":{"causes":["ttl_expired_1h"]},"recache_tokens_if_cold":120000')
assert_contains "idle expiry cause" "$out" "cache cold 120k ✗1 idle 1h |"

out=$(pc '"warm":true,"caching_observed":true,"expires_at":'$IN_45M',"misses":1,"last_miss_cause":{"causes":["thinking_display_changed","model_changed"]}')
assert_contains "unlisted cause falls back to its words; first cause only" "$out" "✗1 thinking display |"

out=$(pc '"warm":true,"caching_observed":true,"expires_at":'$IN_45M',"misses":3,"last_miss_cause":null')
assert_contains "misses without a diagnosed cause" "$out" "✗3 unknown |"

out=$(pc '"warm":false,"caching_observed":false,"expires_at":null,"misses":0,"recache_tokens_if_cold":5000')
assert_not_contains "caching not observed -> section hidden" "$out" "cache"

out=$(render '{'"$BASE"'}')
assert_not_contains "no prompt_cache field -> section hidden" "$out" "cache"

WARM='{'"$BASE"',"prompt_cache":{"warm":true,"caching_observed":true,"expires_at":'$IN_45M',"misses":2,"last_miss_cause":{"causes":["tools_changed"]}}}'
for off in 0 false OFF no; do
    out=$(echo "$WARM" | LPS_STATUSLINE_CACHE=$off bash "$STATUSLINE" | sed -e 's/\x1b\[[0-9;]*m//g')
    assert_not_contains "LPS_STATUSLINE_CACHE=$off hides the section" "$out" "cache"
done
out=$(echo "$WARM" | LPS_STATUSLINE_CACHE=1 bash "$STATUSLINE" | sed -e 's/\x1b\[[0-9;]*m//g')
assert_contains "LPS_STATUSLINE_CACHE=1 keeps it" "$out" "cache until $until_default ✗2 tools |"
out=$(echo "$WARM" | LPS_STATUSLINE_CACHE='' bash "$STATUSLINE" | sed -e 's/\x1b\[[0-9;]*m//g')
assert_contains "empty LPS_STATUSLINE_CACHE means default (on)" "$out" "cache until $until_default ✗2 tools |"

# ─── Regressions ──────────────────────────────────────────────────────────────

# R1: backslashes in the user's message must never be escape-expanded
# (printf %b would truncate at \c, expand \n into extra lines, emit raw \033)
tmp_transcript=$(mktemp)
printf '%s\n' '{"type":"user","message":{"content":"check C:\\config and \\now"}}' > "$tmp_transcript"
out=$(render '{"cwd":"/tmp","transcript_path":"'"$tmp_transcript"'","model":{"id":"claude-fable-5","display_name":"Fable 5"},"context_window":{"context_window_size":1000000}}')
assert_contains "backslash content survives intact" "$out" 'C:\config and \now'
line_count=$(printf '%s\n' "$out" | wc -l)
if [ "$line_count" -eq 2 ]; then
    PASS=$((PASS + 1)); echo "  ok: output stays exactly two lines"
else
    FAIL=$((FAIL + 1)); echo "FAIL: output stays exactly two lines (got $line_count)"
fi
rm -f "$tmp_transcript"

# ─── Second line: the last message the human typed ────────────────────────────

msg_transcript=$(mktemp)
msg_input='{"cwd":"/tmp","transcript_path":"'"$msg_transcript"'","model":{"id":"claude-fable-5","display_name":"Fable 5"},"context_window":{"context_window_size":1000000}}'

# Everything after the first output line, bytes untouched.
# Usage: line2_raw <COLUMNS value, or "unset"> <transcript line>...
# stderr goes to /dev/null because bash replaces COLUMNS with the real width
# when stderr is a terminal, as it is when this suite is run by hand.
line2_raw() {
    local width="$1"
    shift
    printf '%s\n' "$@" > "$msg_transcript"
    (
        if [ "$width" = "unset" ]; then unset COLUMNS; else export COLUMNS="$width"; fi
        echo "$msg_input" | bash "$STATUSLINE" 2>/dev/null | sed 1d
    )
}

# Same, minus the one color code the script puts at each end. Codes that came
# from the message stay in, so a comparison sees them.
line2() {
    local line
    line=$(line2_raw "$@")
    line=${line#$'\033[90m'}
    printf '%s' "${line%$'\033[0m'}"
}

assert_equals() {
    local label="$1" output="$2" expected="$3"
    if [ "$output" = "$expected" ]; then
        PASS=$((PASS + 1))
        echo "  ok: $label"
    else
        FAIL=$((FAIL + 1))
        echo "FAIL: $label"
        printf '      expected: %q\n' "$expected"
        printf '      got:      %q\n' "$output"
    fi
}

HUMAN='{"type":"user","origin":{"kind":"human"},"message":{"content":"typed by hand"}}'

# M1: the whole message on one line, not its last line
out=$(line2 200 '{"type":"user","message":{"content":"fix the login bug\nhere is the log:\nERROR at line 42"}}')
assert_equals "multi-line message is flattened, not cut to its last line" "$out" "💬 fix the login bug here is the log: ERROR at line 42"

out=$(line2 200 '{"type":"user","message":{"content":"\n\t two\t\ttabs,\r\n\r\n  spaces  \n"}}')
assert_equals "whitespace runs become one space, ends trimmed" "$out" "💬 two tabs, spaces"

out=$(line2 200 '{"type":"user","message":{"content":"older"}}' "$HUMAN" '{"type":"assistant","message":{"content":[{"type":"text","text":"reply"}]}}' '{"type":"user","message":{"content":[{"type":"tool_result","content":"tool output"}]}}')
assert_equals "last human message wins over replies and tool results" "$out" "💬 typed by hand"

# M2: "user" entries the human did not type, each one after a human message
not_typed=(
    'isMeta caveat|{"type":"user","isMeta":true,"message":{"content":"Caveat: generated while running local commands."}}'
    'isMeta skill text|{"type":"user","isMeta":true,"sourceToolUseID":"toolu_1","message":{"content":[{"type":"text","text":"Skill\ninstructions"}]}}'
    'isSidechain|{"type":"user","isSidechain":true,"message":{"content":"prompt for a subagent"}}'
    'isCompactSummary|{"type":"user","isCompactSummary":true,"message":{"content":"summary of the conversation"}}'
    'task notification|{"type":"user","origin":{"kind":"task-notification"},"message":{"content":"<task-notification>\n<task-id>x</task-id>"}}'
    'task notification without origin|{"type":"user","message":{"content":"<task-notification>\n<task-id>x</task-id>"}}'
    'task notification without tag|{"type":"user","origin":{"kind":"task-notification"},"message":{"content":"agents were stopped"}}'
    'teammate message|{"type":"user","message":{"content":"<teammate-message teammate_id=\"lead\">\nhi\n</teammate-message>"}}'
    'message from another session|{"type":"user","message":{"content":"Another Claude session sent a message:\n<teammate-message teammate_id=\"x\">\nhi\n</teammate-message>"}}'
    'output of a ! command|{"type":"user","message":{"content":"<bash-stdout>files</bash-stdout><bash-stderr></bash-stderr>"}}'
    'output of a slash command|{"type":"user","message":{"content":"<local-command-stdout>Set model</local-command-stdout>"}}'
    'interrupted request|{"type":"user","message":{"content":[{"type":"text","text":"[Request interrupted by user]"}]}}'
    'blank text|{"type":"user","message":{"content":" \n\t "}}'
)
for entry in "${not_typed[@]}"; do
    out=$(line2 200 "$HUMAN" "${entry#*|}")
    assert_equals "not shown: ${entry%%|*}" "$out" "💬 typed by hand"
done

# The same rules must not hide what the human did type
out=$(line2 200 "$HUMAN" '{"type":"user","isMeta":false,"isSidechain":false,"isCompactSummary":false,"message":{"content":"flags are false"}}')
assert_equals "false flags do not hide a message" "$out" "💬 flags are false"
out=$(line2 200 "$HUMAN" '{"type":"user","message":{"content":"why does <task-notification> show up?"}}')
assert_equals "a tag in the middle of the text does not hide it" "$out" "💬 why does <task-notification> show up?"
out=$(line2 200 "$HUMAN" '{"type":"user","message":{"content":"<bash-input>ls</bash-input>"}}')
assert_equals "a ! command stays shown" "$out" "💬 <bash-input>ls</bash-input>"
out=$(line2 200 "$HUMAN" '{"type":"user","message":{"content":[{"type":"image","source":{}},{"type":"text","text":"look at this"}]}}')
assert_equals "text next to an image is shown" "$out" "💬 look at this"

# M2b: the tags Claude Code wraps around what the human typed are left out.
# The three shapes of a slash command found in real transcripts, then a cut one.
out=$(line2 200 "$HUMAN" '{"type":"user","message":{"content":"<command-name>/model</command-name>\n            <command-message>model</command-message>\n            <command-args>opus</command-args>"}}')
assert_equals "slash command with arguments" "$out" "💬 /model opus"
out=$(line2 200 "$HUMAN" '{"type":"user","message":{"content":"<command-message>review is running…</command-message>\n<command-name>/review</command-name>\n<command-args>the last  two commits</command-args>"}}')
assert_equals "slash command, message tag first" "$out" "💬 /review the last two commits"
out=$(line2 200 "$HUMAN" '{"type":"user","message":{"content":"<command-message>clear</command-message>\n<command-name>/clear</command-name>"}}')
assert_equals "slash command without arguments" "$out" "💬 /clear"
out=$(line2 200 "$HUMAN" '{"type":"user","message":{"content":"<command-name>/compact</command-name>\n<command-message>compact</command-message>\n<command-args></command-args>"}}')
assert_equals "slash command with empty arguments" "$out" "💬 /compact"
out=$(line2 200 "$HUMAN" '{"type":"user","message":{"content":"<command-message>plan</command-message>\n<command-name>/plan</command-name>\n<command-args>arguments cut before the closing tag"}}')
assert_equals "slash command whose arguments were cut" "$out" "💬 /plan arguments cut before the closing tag"
out=$(line2 200 "$HUMAN" '{"type":"user","message":{"content":"<command-message>no name tag here</command-message>"}}')
assert_equals "command tags without a name stay as they are" "$out" "💬 <command-message>no name tag here</command-message>"
out=$(line2 200 "$HUMAN" '{"type":"user","message":{"content":"what does <command-name>/model</command-name> mean?"}}')
assert_equals "a command tag in the middle of the text is not rewritten" "$out" "💬 what does <command-name>/model</command-name> mean?"

out=$(line2 200 "$HUMAN" '{"type":"user","message":{"content":"<pasted_content id=\"a1\">\n1. first point\n2. second point\n</pasted_content id=\"a1\">"}}')
assert_equals "pasted text is shown without its tags" "$out" "💬 1. first point 2. second point"
out=$(line2 200 "$HUMAN" '{"type":"user","message":{"content":"see this:\n<pasted_content id=\"b2\">\nERROR 42\n</pasted_content id=\"b2\">\nwhat now?"}}')
assert_equals "pasted text in the middle of a message" "$out" "💬 see this: ERROR 42 what now?"
out=$(line2 200 "$HUMAN" '{"type":"user","message":{"content":"<pasted_content id=\"c3\">\na paste longer than the part that is read, so no closing tag"}}')
assert_equals "pasted text whose closing tag was cut" "$out" "💬 a paste longer than the part that is read, so no closing tag"
out=$(line2 200 "$HUMAN" '{"type":"user","message":{"content":"<pasted_content id=\"d4\">\n\n</pasted_content id=\"d4\">"}}')
assert_equals "an empty paste shows nothing, so the earlier message stays" "$out" "💬 typed by hand"
# The skips are decided before the tags are removed
out=$(line2 200 "$HUMAN" '{"type":"user","message":{"content":"<pasted_content id=\"e5\">\n[Request interrupted by user]\n</pasted_content id=\"e5\">"}}')
assert_equals "a pasted line that looks like a skipped entry is still shown" "$out" "💬 [Request interrupted by user]"

# M3: a transcript line cut in half (end of the file only, or mid-write)
out=$(line2 200 'er","message":{"content":"first half missing"}}' "$HUMAN" '{"type":"user","message":{"content":"second half mis')
assert_equals "half lines at either end are ignored" "$out" "💬 typed by hand"

# M4: no control character from the message reaches the terminal. Checked on
# the bytes: C0 and DEL are one byte, C1 (U+0080-U+009F) is c2 80 to c2 9f.
to_hex() { od -An -v -tx1 | tr -s ' \n' ' ' | sed 's/^ //; s/ $//'; }
has_control() { [[ " $1" =~ \ ([01][0-9a-f]|7f|c2\ [89][0-9a-f]) ]]; }

for sample in 'a\033[31mb' 'a\000b' 'a\177b' 'a\302\233b' 'a\nb'; do
    # shellcheck disable=SC2059  # the escapes are meant to be expanded
    if has_control "$(printf "$sample" | to_hex)"; then
        PASS=$((PASS + 1)); echo "  ok: control: the byte check sees $sample"
    else
        FAIL=$((FAIL + 1)); echo "FAIL: control: the byte check misses $sample"
    fi
done

hex=$(line2_raw 200 '{"type":"user","message":{"content":"pasted \u001b[31mred log\u001b[2J \u0000nul \u0007bel \u007fdel \u0085nel \u009b31mcsi end"}}' | to_hex)
hex=${hex% 0a}                    # BSD sed ends its output with a newline
hex=${hex#1b 5b 39 30 6d }        # the script's own gray ...
hex=${hex% 1b 5b 30 6d}           # ... and reset
if [ -n "$hex" ] && ! has_control "$hex"; then
    PASS=$((PASS + 1)); echo "  ok: no control character from the message in the output"
else
    FAIL=$((FAIL + 1)); echo "FAIL: no control character from the message in the output"; echo "      got: $hex"
fi
out=$(line2 200 '{"type":"user","message":{"content":"pasted \u001b[31mred log\u001b[2J end\u0007\u009b"}}')
assert_equals "control characters collapse like whitespace" "$out" "💬 pasted [31mred log [2J end"

out=$(line2 200 '{"type":"user","message":{"content":"a ação não é só às 18h… 🎉 «olá» ñ ü 日本"}}')
assert_equals "accents, emoji and other printable text unchanged" "$out" "💬 a ação não é só às 18h… 🎉 «olá» ñ ü 日本"

# M5: a very long paste must not hold up the render
printf -v long_paste 'word\\n%.0s' {1..60000}
SECONDS=0
out=$(line2 60 '{"type":"user","message":{"content":"'"$long_paste"'"}}')
took=$SECONDS
assert_contains "long paste is shown" "$out" "💬 word word word"
if [ "$took" -le 3 ]; then
    PASS=$((PASS + 1)); echo "  ok: long paste renders within 3 s"
else
    FAIL=$((FAIL + 1)); echo "FAIL: long paste renders within 3 s (took $took)"
fi

# M6: width. 💬 and its space take 3 columns; the text here is ASCII, so its
# length is its width.
printf -v msg_200 'x%.0s' {1..200}
msg_of() { printf '{"type":"user","message":{"content":"%s"}}' "${msg_200:0:$1}"; }
columns_of() { local text="${1#💬 }"; echo $((${#text} + 3)); }

while read -r width expected; do
    out=$(line2 "$width" "$(msg_of 200)")
    assert_equals "COLUMNS=$width: truncated line takes $expected columns" "$(columns_of "$out")" "$expected"
    assert_contains "COLUMNS=$width: truncated line ends with the marker" "$out" "x..."
done <<'WIDTHS'
60 56
158 154
unset 76
abc 76
0 76
-5 76
10 26
WIDTHS

out=$(line2 60 "$(msg_of 53)")
assert_equals "longest message that fits is not cut" "$out" "💬 ${msg_200:0:53}"
out=$(line2 60 "$(msg_of 54)")
assert_equals "one character more is cut" "$out" "💬 ${msg_200:0:50}..."

rm -f "$msg_transcript"

# R3: unknown model family must not get its version appended twice
out=$(render '{"cwd":"/tmp","model":{"id":"claude-neo-2","display_name":"Neo 2"},"context_window":{"context_window_size":200000}}')
assert_contains "unknown family keeps display name as-is" "$out" "Neo 2"
assert_not_contains "unknown family version not doubled" "$out" "Neo 22"

# D2: 7d warning renders even when five_hour is absent
out=$(render '{"cwd":"/tmp","model":{"id":"claude-fable-5","display_name":"Fable 5"},"context_window":{"context_window_size":1000000},"rate_limits":{"seven_day":{"used_percentage":90,"resets_at":'$IN_1D'}}}')
assert_contains "7d shown without five_hour" "$out" "7d:90%"
assert_not_contains "no 5h section without five_hour" "$out" "⏱️"

# ─── Git section ──────────────────────────────────────────────────────────────

# Temporary repositories. The identity goes on each command, so no git config
# outside them is read for it or changed.
GIT_TMP=$(mktemp -d)
tgit() { git -c user.name=t -c user.email=t@t -c commit.gpgsign=false "$@"; }
new_repo() { # $1: folder name; one commit on branch main, no remote
    tgit init -q "$GIT_TMP/$1"
    tgit -C "$GIT_TMP/$1" symbolic-ref HEAD refs/heads/main
    echo a > "$GIT_TMP/$1/a"
    tgit -C "$GIT_TMP/$1" add a
    tgit -C "$GIT_TMP/$1" commit -q -m a
}
add_files() { # $1: folder name, $2: how many untracked files
    local i
    for ((i = 1; i <= $2; i++)); do echo x > "$GIT_TMP/$1/new $i"; done
}
in_dir() { render '{"cwd":"'"$1"'","model":{"id":"claude-fable-5","display_name":"Fable 5"}}'; }

new_repo no-remote
mkdir -p "$GIT_TMP/no-remote/in/side"
out=$(in_dir "$GIT_TMP/no-remote/in/side")
assert_contains "no remote -> name of the root folder; clean -> ✓ 0" "$out" "side | no-remote(main) | ✓ 0 | fable5 |"
out=$(in_dir "$GIT_TMP/no-remote/")
assert_contains "trailing slash in cwd" "$out" "no-remote | no-remote(main) | ✓ 0 | fable5 |"

new_repo folder
tgit -C "$GIT_TMP/folder" remote add origin git@github.com:user/from-url.git
out=$(in_dir "$GIT_TMP/folder")
assert_contains "remote -> name from the URL, without .git" "$out" "folder | from-url(main) | ✓ 0 | fable5 |"
tgit -C "$GIT_TMP/folder" remote set-url origin https://example.com/user/from-url.git/
out=$(in_dir "$GIT_TMP/folder")
assert_contains "trailing slash in the URL" "$out" "folder | from-url(main) | ✓ 0 | fable5 |"

new_repo changes
for want in "1 △" "5 △" "6 ●"; do
    add_files changes "${want% *}"
    out=$(in_dir "$GIT_TMP/changes")
    assert_contains "${want% *} changed file(s) -> ${want#* } ${want% *}" "$out" "changes | changes(main) | ${want#* } ${want% *} | fable5 |"
done

# The status line "?? aa" is also a pattern that matches the two other files:
# it must be counted as text, not expanded into their names
new_repo globs
touch "$GIT_TMP/globs/aa" "$GIT_TMP/globs/xx aa" "$GIT_TMP/globs/yy aa"
out=$(in_dir "$GIT_TMP/globs")
assert_contains "status lines are not expanded as patterns" "$out" "globs | globs(main) | △ 3 | fable5 |"

new_repo branches
tgit -C "$GIT_TMP/branches" checkout -q -b feat/deep/name
out=$(in_dir "$GIT_TMP/branches")
assert_contains "branch name with slashes" "$out" "branches | branches(feat/deep/name) | ✓ 0 | fable5 |"
tgit -C "$GIT_TMP/branches" checkout -q --detach
short_hash=$(tgit -C "$GIT_TMP/branches" rev-parse --short HEAD)
out=$(in_dir "$GIT_TMP/branches")
assert_contains "detached HEAD -> @<short hash>" "$out" "branches | branches(@$short_hash) | ✓ 0 | fable5 |"

new_repo "my repo"
out=$(in_dir "$GIT_TMP/my repo")
assert_contains "folder name with a space" "$out" "my repo | my repo(main) | ✓ 0 | fable5 |"

# A bare repo without a remote has no name: the other fields must not move
tgit init -q --bare "$GIT_TMP/bare"
tgit -C "$GIT_TMP/bare" symbolic-ref HEAD refs/heads/main
out=$(in_dir "$GIT_TMP/bare")
assert_contains "empty repo name does not shift branch and count" "$out" "bare | (main) | ✓ 0 | fable5 |"

mkdir "$GIT_TMP/plain"
out=$(in_dir "$GIT_TMP/plain")
assert_contains "not a repo -> no git section" "$out" "plain | fable5 |"
out=$(in_dir "$GIT_TMP/gone")
assert_contains "cwd that does not exist -> no git section" "$out" "gone | fable5 |"
out=$(in_dir /)
assert_contains "root directory is shown as /" "$out" "/ | fable5 |"

# Paths with backslashes. jq's @tsv doubles each one, so the script has to undo
# that before it shows or opens the path. On Windows every path has them.
IS_WINDOWS=false
case "$(uname -s)" in MINGW* | MSYS* | CYGWIN*) IS_WINDOWS=true ;; esac
json_path() { printf '%s' "${1//\\/\\\\}"; }   # a path as it is written inside JSON

# A Windows path as Claude Code sends it there; the folder need not exist
out=$(in_dir "$(json_path 'C:\Users\me\my project')")
assert_contains "Windows path -> the last folder is the name" "$out" "my project | fable5 |"
assert_not_contains "Windows path -> no doubled backslash, no parent folders" "$out" "Users"
out=$(in_dir "$(json_path 'C:\Users\me\trailing\')")
assert_contains "Windows path with a trailing backslash" "$out" "trailing | fable5 |"
out=$(in_dir 'C:/Users/me/forward')
assert_contains "Windows path with forward slashes" "$out" "forward | fable5 |"

if $IS_WINDOWS; then
    # A real repository, reached through its Windows path
    new_repo winrepo
    out=$(in_dir "$(json_path "$(cygpath -w "$GIT_TMP/winrepo")")")
    assert_contains "Windows path of a real repo gets its git section" "$out" "winrepo | winrepo(main) | ✓ 0 | fable5 |"
else
    # A network path would make Windows look for the server, so only here
    out=$(in_dir "$(json_path '\\server\share\team dir')")
    assert_contains "Windows network path" "$out" "team dir | fable5 |"
    # Elsewhere a backslash can be part of a folder name, and stays in it
    new_repo 'back\slash'
    out=$(in_dir "$(json_path "$GIT_TMP/back\\slash")")
    assert_contains "backslash in a folder name: shown once, git section kept" "$out" 'back\slash | back\slash(main) | ✓ 0 | fable5 |'
fi

rm -rf "$GIT_TMP"

# ─── Colors ───────────────────────────────────────────────────────────────────

# C1: every color is a palette index, so the terminal's light/dark theme picks
# the actual color. A fixed 24-bit color (38;2;R;G;B) made cream text invisible
# on a light background. Renders each model family and effort tier, a git repo
# (this one), a workdir without Claude markers, cache warm and cold, and usage.
REPO_DIR="$SCRIPT_DIR/.."
color_fixtures=(
    '{"cwd":"'"$REPO_DIR"'","model":{"id":"claude-opus-5-5","display_name":"Opus 5.5"},"effort":{"level":"xhigh"},"context_window":{"context_window_size":1000000,"used_percentage":85},"prompt_cache":{"warm":true,"caching_observed":true,"expires_at":'"$IN_2H"',"misses":2,"last_miss_cause":{"causes":["tools"]}},'"$RL"'}'
    '{"cwd":"/tmp","model":{"id":"claude-fable-5","display_name":"Fable 5"},"effort":{"level":"max"},"context_window":{"context_window_size":1000000,"used_percentage":50},"prompt_cache":{"warm":false,"caching_observed":true,"recache_tokens_if_cold":90000},"rate_limits":{"five_hour":{"used_percentage":95,"resets_at":'"$IN_2H"'},"seven_day":{"used_percentage":90,"resets_at":'"$IN_1D"'}}}'
    '{"cwd":"/tmp","model":{"id":"claude-sonnet-5","display_name":"Sonnet"},"effort":{"level":"medium"},"context_window":{"context_window_size":1000000},'"$RL"'}'
    '{"cwd":"/tmp","model":{"id":"claude-haiku-5","display_name":"Haiku"},"effort":{"level":"low"},"context_window":{"context_window_size":200000},'"$RL"'}'
    '{"cwd":"/tmp","model":{"id":"claude-neo-2","display_name":"Neo 2"},"effort":{"level":"high"},"context_window":{"context_window_size":200000}}'
)
raw_all=""
for fx in "${color_fixtures[@]}"; do
    raw_all+=$(echo "$fx" | bash "$STATUSLINE")$'\n'
done
assert_not_contains "no fixed 24-bit foreground colors" "$raw_all" $'\033[38;2;'
assert_not_contains "no fixed 24-bit background colors" "$raw_all" $'\033[48;2;'
# Positive control: the renders do carry palette colors (gray separator,
# default-foreground branch name), so the two checks above are not passing
# on uncolored output.
assert_contains "palette gray present" "$raw_all" $'\033[90m'
assert_contains "default foreground present (git branch)" "$raw_all" $'\033[39m'

# ─── Robustness ───────────────────────────────────────────────────────────────

out=$(echo 'not json at all' | bash "$STATUSLINE" | sed -e 's/\x1b\[[0-9;]*m//g')
assert_contains "invalid input handled" "$out" "invalid input"

out=$(render '{}')
assert_contains "empty object renders something" "$out" "unknown"

# Exactly "invalid input" (hence the brackets): nothing rendered before or after
for json in '[]' '"x"' '42' 'null' '' '{"cwd":"/tmp"' '{} garbage'; do
    out=$(render "$json")
    assert_contains "not one JSON object: '$json'" "[$out]" "[invalid input]"
done
echo '[]' | bash "$STATUSLINE" > /dev/null
assert_contains "invalid input still exits 0" "[$?]" "[0]"

# The path reaches the script with its backslashes doubled (jq's @tsv)
tmp_dir=$(mktemp -d)
if $IS_WINDOWS; then
    slash_path=$(cygpath -w "$tmp_dir/t.jsonl")   # C:\...\t.jsonl
else
    mkdir "$tmp_dir/back\\slash"                   # a backslash inside a name
    slash_path="$tmp_dir/back\\slash/t.jsonl"
fi
printf '%s\n' '{"type":"user","message":{"content":"found it"}}' > "$slash_path"
out=$(render '{"cwd":"/tmp","transcript_path":"'"$(json_path "$slash_path")"'"}')
assert_contains "transcript path with a backslash is opened" "$out" "💬 found it"

# A native Windows jq.exe ends every line with CRLF. A jq wrapper placed first
# in PATH does the same, so this is checked on every system.
fake_bin="$tmp_dir/bin"
mkdir "$fake_bin"
printf '#!/bin/sh\n"%s" "$@" | tr -d "\\r" | awk %s\n' "$(command -v jq)" "'{ printf \"%s\\r\\n\", \$0 }'" > "$fake_bin/jq"
chmod +x "$fake_bin/jq"
if [[ " $(echo '{}' | "$fake_bin/jq" -c . | to_hex) " == *" 0d 0a "* ]]; then
    PASS=$((PASS + 1)); echo "  ok: control: the jq wrapper writes CRLF"
else
    FAIL=$((FAIL + 1)); echo "FAIL: control: the jq wrapper writes CRLF"
fi
crlf_transcript="$tmp_dir/crlf.jsonl"
printf '%s\n' '{"type":"user","message":{"content":"typed with a CRLF jq"}}' '{"type":"assistant","message":{"usage":{"input_tokens":100000}}}' > "$crlf_transcript"
crlf_input() { printf '{"cwd":"/tmp","transcript_path":"%s","model":{"id":"claude-fable-5","display_name":"Fable 5"},"context_window":{"context_window_size":1000000,%s}}' "$(json_path "$crlf_transcript")" "$1"; }
crlf_raw() { crlf_input "$1" | PATH="$fake_bin:$PATH" bash "$STATUSLINE" 2>/dev/null; }

out=$(crlf_raw '"current_usage":{"input_tokens":250000}' | sed -e 's/\x1b\[[0-9;]*m//g')
assert_contains "CRLF from jq: the last stdin field is still read" "$out" "🧠 25%"
out=$(crlf_raw '"used_percentage":33,"current_usage":null' | sed -e 's/\x1b\[[0-9;]*m//g')
assert_contains "CRLF from jq: tokens from the transcript are still read" "$out" "🧠 10%"
assert_contains "CRLF from jq: the last message is still read" "$out" "💬 typed with a CRLF jq"
hex=$(crlf_raw '"current_usage":{"input_tokens":250000}' | to_hex)
assert_not_contains "CRLF from jq: no carriage return reaches the output" " $hex " " 0d "
rm -rf "$tmp_dir"

# ─── Summary ──────────────────────────────────────────────────────────────────

echo
echo "$PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
