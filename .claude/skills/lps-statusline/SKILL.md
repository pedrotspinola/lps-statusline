---
name: lps-statusline
description: The user's Claude Code statusline (lps-statusline). Use when the user wants to customize, tweak, or troubleshoot their statusline — colors, thresholds, separators, indicators, effort display, quota section, or adding/removing segments. Triggers on "statusline", "status line", "statusline.sh", "lps-statusline".
---

# lps-statusline — customization guide

The statusline is ONE bash script: `~/.local/share/lps-statusline/statusline.sh`
(wired via `statusLine.command` in `~/.claude/settings.json`). No Python, no
network, no cache — Claude Code pipes a JSON payload to it on stdin per render.

## How it works

One jq call validates the JSON input and extracts everything from it (input
that is not one JSON object prints `invalid input`):
`model.id`/`display_name`, `effort.level`, `context_window.{context_window_size,used_percentage,current_usage}`,
`rate_limits.five_hour/.seven_day.{used_percentage,resets_at}` (epoch seconds),
`prompt_cache.{caching_observed,warm,expires_at,misses,recache_tokens_if_cold}`
and `prompt_cache.last_miss_cause.causes[0]`,
`fast_mode`, `transcript_path`, `cwd`. Each display section is built
independently and omitted when its data is absent, then assembled with `|`
separators:

```
workdir | repo(branch) | ✓ 0 | fable5(xhigh) | ⚡ | 🧠 25% | cache until 19h42 | 31% ⏱️ 2h40m | 7d:70% | 🚨🚨🚨 | 🟢
💬 last user message
```

The cache section reads `cache cold 90k` once expired (tokens the next message
re-caches) and gains `✗2 tools` after misses (session count + last cause).

## Common customizations (all in statusline.sh)

- **Colors**: definitions at the top (`GRV_*`, `FG`). They are terminal palette
  indices (`93` bright yellow, `90` gray, `38;5;208` orange, `39` default
  foreground), so the terminal's light/dark theme picks the shade — fixed
  24-bit codes were unreadable on light backgrounds, and a test fails if one
  comes back. To pin an exact color anyway, use `38;2;R;G;B`. Keep the ANSI-C
  quoting (`$'\033[...'`) — output is printed with `%s`; NEVER switch to `%b`
  (it escape-expands user data and corrupts the line).
- **Separator**: `SEP=` — alternative styles are in comments right above it.
- **Effort colors**: the `case "$effort_level"` block (low=gray … max=red).
- **Model colors**: the `case "$MODEL_FORMATTED"` block right after
  `parse_model()`, which matches the families. The version is read from
  `model.id` first; the display name is only the fallback.
- **Thresholds**: context 🧠 colors (40/70), 5h quota colors (50/75),
  7d visibility (`-gt 65`), pace emoji breakpoints (×100 integers).
- **Cache section**: on by default — hide with `SHOW_CACHE=0` at the top, or
  `LPS_STATUSLINE_CACHE=0` (exported, or prefixed to `statusLine.command` in
  settings.json — verified to reach the script). Clock format via `CACHE_TIME_FORMAT` at the top (default
  `%Hh%M`, or `export LPS_STATUSLINE_TIME_FORMAT='%H:%M'`); miss-cause labels in
  `cache_cause_label()`; token formatting in `format_tokens()` (both leave
  their result in `REPLY`; a new helper should too, instead of being called
  through `$(…)`, which starts a process on every render). Keep it a clock
  time, not a countdown — the script isn't re-run while idle (except at cache
  expiry or every `statusLine.refreshInterval` seconds), so a countdown goes stale.
- **🚨 extra-usage sirens**: opt-in — `SHOW_EXTRA_USAGE=1` at the top, or
  `export LPS_STATUSLINE_EXTRA_USAGE=1`.
- **Context 🧠**: tokens of the last response as a share of
  `context_window_size`. They come from `current_usage` on stdin; when that is
  empty, from the last usage entry in the transcript; then from
  `used_percentage`; then from a 20k estimate, shown as `~N%`.
- **Transcript reads**: the context fallback and the second line read the
  session transcript through `from_transcript <reader>`: the last
  `TRANSCRIPT_TAIL` bytes first (4 MB), the whole file only when those have no
  match. A reader gets transcript lines on stdin, drops the ones that cannot
  match with `grep -F` before jq parses anything, and parses with `fromjson?`
  (the tail can start in the middle of a line). Do not go back to parsing the
  whole file with jq: render time then grows by about 7 ms per MB, per reader.
- **Second line (💬)**: the last message the human typed, chosen and cleaned by
  the jq program in the "User's Last Message" section. Entries Claude Code
  wrote itself are skipped: by flag (`isMeta`, `isSidechain`,
  `isCompactSummary`), by `origin.kind`, then by how the text starts (the
  `startswith` list — a new kind of program-written entry goes there).
  Whitespace and control characters become one space, and the tags around a
  slash command or pasted text are left out. Keep the 2,000-character cut
  before `gsub` (a 1 MB paste otherwise takes over a minute). The width comes
  from `COLUMNS`, which Claude Code sets, and the line stays 4 columns narrower
  than the terminal. An empty `SECOND_LINE` suppresses the line.
- **New segment**: add the field to the single jq `@tsv` array (with the `"_"`
  empty-placeholder pattern) and its variable at the same position in the
  `read` list, build a `MY_SECTION` string, and add it to the `SECTIONS` list
  in the "Assemble the Status Line" section, at the place it should appear.

## Testing a change

```bash
echo '{"cwd":"/tmp","model":{"id":"claude-fable-5","display_name":"Fable 5"},"effort":{"level":"high"},"context_window":{"context_window_size":1000000}}' | bash ~/.local/share/lps-statusline/statusline.sh
```

Changes apply on the next render — no restart needed. If working from the
cloned repo, also run `bash tests/render-test.sh`. A test that sets `COLUMNS`
must send the script's stderr to `/dev/null`: with a terminal on stderr, bash
replaces `COLUMNS` with the real width.

## Requirements / gotchas

- Quota + effort sections need Claude Code ≥ 2.1.214 and a subscription
  (API-key sessions have no rate limits) — absent data hides the section.
- Cache section needs Claude Code ≥ 2.1.251 (miss causes ≥ 2.1.260); it
  appears after the first API response and hides when the provider reports no
  cache tokens (`caching_observed: false`).
- bash 4.2+, jq 1.6+, git. macOS needs Homebrew bash in the settings command.
- Windows: it runs in Git Bash, which Claude Code uses for status line
  commands. Paths arrive with backslashes (`C:\Users\me\project`) and a native
  `jq.exe` ends its lines with CRLF; the script handles both, and
  `.gitattributes` keeps the scripts on LF line endings.
- `bash tests/install-test.sh` installs into a temporary HOME, renders through
  the installed command and uninstalls; the workflow in `.github/workflows/`
  runs both suites on Linux, macOS and Windows.
