# lps-statusline

[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)
[![Platform](https://img.shields.io/badge/platform-Linux%20%7C%20macOS%20%7C%20Windows-blue)](#requirements)
[![tests](https://github.com/pedrotspinola/lps-statusline/actions/workflows/tests.yml/badge.svg)](https://github.com/pedrotspinola/lps-statusline/actions/workflows/tests.yml)

A two-line status line for [Claude Code](https://github.com/anthropics/claude-code): model and reasoning effort, usage quota with reset countdown, burn-rate pace, git status, context window, and prompt-cache state — at a glance, in your terminal's own palette, so it reads on light and dark themes alike (Gruvbox Dark below).

![lps-statusline](screenshot.png)

> **Disclosure:** this project was written almost entirely by Claude Code itself — code, tests, and docs — with a human steering, vetoing, and using it daily. A statusline for Claude, by Claude.

It's one bash script. No Python, no network calls, no credentials — it just renders the JSON that Claude Code already pipes to statusline commands.

## Install

```bash
curl -sSL https://raw.githubusercontent.com/pedrotspinola/lps-statusline/main/install-remote.sh | bash
```

Or clone and run `./install.sh`. Restart Claude Code afterwards. On Windows, run it in Git Bash (jq: `winget install jqlang.jq`).
Uninstall anytime with `~/.local/share/lps-statusline/uninstall.sh`.

## What it shows

- **directory** — aqua when it's a Claude project (`CLAUDE.md`/`.claude/` present)
- **git** — `repo(branch)` plus changed-file count (✓ clean, △ few, ● many)
- **model + effort** — `fable5(xhigh)`: family-colored model, effort color-coded low→max
- 🧠 — context window used, green→red
- **cache** — prompt-cache state: warm until when, or how much a cold cache re-writes ([below](#prompt-cache))
- **quota** — 5-hour usage % and ⏱️ time until reset
- **pace** — 💤 🔵 🟢 🟡 🟠 🔴 🔥 — how fast you're burning the 5-hour window
- 💬 — the last message you typed, on the second line: one line, cut to fit the terminal (text written by skills, notifications or other sessions is skipped)

And only when it matters: **7d:N%** (weekly quota past 65%), **⚡** (fast mode), **🚨🚨🚨** (a quota window exhausted — opt-in via `LPS_STATUSLINE_EXTRA_USAGE=1`).

### Prompt cache

![prompt-cache states](screenshot-cache.png)

Claude Code caches your conversation between messages. Reading from a warm cache is far cheaper than writing to it, so a cold cache in a long session is worth seeing before you hit Enter.

- `cache until 08h54` — the cache is warm and expires at that time; each response pushes it forward.
- `cache cold 473k` — it expired, so your next message writes those ~473k tokens to the cache again instead of reading them.
- `✗1 idle 1h` — cache misses this session, with Claude Code's likely cause for the last one: `idle 5m` / `idle 1h` (idle past the cache's lifetime), `tools`, `model`, `system prompt`, `history` (earlier messages changed), `server`, …

It shows a clock time, not a countdown: while you're idle, Claude Code re-runs the status line only when the cache expires or a quota window resets (or every `statusLine.refreshInterval` seconds, if set), so a countdown would be stale exactly when you come back. The section is on by default — see below to hide it.

## Customize

Colors, separators, and every threshold live at the top of `statusline.sh` — edit them and the next render picks it up, no restart. Colors are palette indices (bright yellow, bright red, …, plus 256-color 208 for orange), so your terminal theme decides the exact shade and a light/dark switch recolors the line at once; put 24-bit codes there instead to pin exact colors. The installer can also add a small Claude Code **skill** so Claude itself can make those edits for you, from any directory.

A few switches are environment variables, so they survive updates:

| Variable | Effect |
|---|---|
| `LPS_STATUSLINE_CACHE=0` | hide the prompt-cache section |
| `LPS_STATUSLINE_TIME_FORMAT='%H:%M'` | cache time as `19:42` (default `19h42`; any strftime format) |
| `LPS_STATUSLINE_EXTRA_USAGE=1` | 🚨🚨🚨 when a quota window is exhausted |

Put them in front of the command in `~/.claude/settings.json`, or export them in the shell you start Claude Code from:

```json
"statusLine": {
  "type": "command",
  "command": "LPS_STATUSLINE_CACHE=0 bash ~/.local/share/lps-statusline/statusline.sh"
}
```

## Requirements

- bash 4.2+, `jq` 1.6+, `git` — Linux, macOS (Homebrew bash), or Windows (Git Bash, which Claude Code uses to run the status line, or WSL), on any 256-color terminal. The tests run on all three at every push.
- Claude Code ≥ 2.1.214 for the quota and effort sections, ≥ 2.1.251 for the cache section (≥ 2.1.260 for miss causes) — each hides gracefully on older versions
- quota is meaningful on Claude Pro/Max plans — API-key sessions have no rate limits to show

## Credits

Context-window logic inspired by [ccstatusline](https://github.com/sirmalloc/ccstatusline); the last-message line is adapted from [claude-code-tips](https://github.com/ykdojo/claude-code-tips). Earlier versions fetched quota from claude.ai with browser cookies — Claude Code now provides it natively, so all of that machinery is gone (it lives in git history).

MIT licensed. Independent community project — not affiliated with Anthropic; "Claude" and "Claude Code" are Anthropic trademarks.
