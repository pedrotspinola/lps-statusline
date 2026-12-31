#!/bin/bash
# ═══════════════════════════════════════════════════════════════════════════════
# LPS-STATUSLINE Install Test
# ═══════════════════════════════════════════════════════════════════════════════
# Installs into a temporary HOME that already has a settings.json, renders
# through the command the installer wrote there, then uninstalls.
# Run: bash tests/install-test.sh
# Nothing outside the temporary HOME is read or written.
#
# INSTALLER_BASH chooses the bash that runs install.sh and uninstall.sh. On
# macOS people start them with the system bash 3.2 (/bin/bash), so CI sets it.
# ═══════════════════════════════════════════════════════════════════════════════

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
RUN_BASH="${INSTALLER_BASH:-bash}"

PASS=0
FAIL=0
LOG=""

# check <label> <command...>: passes when the command succeeds
check() {
    local label="$1"
    shift
    if "$@" > /dev/null 2>&1; then
        PASS=$((PASS + 1))
        echo "  ok: $label"
    else
        FAIL=$((FAIL + 1))
        echo "FAIL: $label"
        [ -n "$LOG" ] && [ -f "$LOG" ] && sed 's/^/      | /' "$LOG"
    fi
}
is() { [ "$1" = "$2" ]; }
has() { [[ "$1" == *"$2"* ]]; }
# A native Windows jq.exe ends its lines with CRLF
setting() { jq -r "$1" "$HOME/.claude/settings.json" | tr -d '\r'; }

REAL_HOME="$HOME"
HOME=$(mktemp -d)
export HOME
INSTALL_DIR="$HOME/.local/share/lps-statusline"
SETTINGS="$HOME/.claude/settings.json"
LOG="$HOME/installer.log"

echo "installer bash: $("$RUN_BASH" --version | head -n 1)"

# ─── Install over an existing configuration ───────────────────────────────────

mkdir -p "$HOME/.claude"
echo '{"model":"opus","statusLine":{"type":"command","command":"echo old"}}' > "$SETTINGS"

# Answers: continue although a status line exists; default folder; write
# settings.json; install the skill
printf 'y\n\n\n\n' | "$RUN_BASH" "$REPO/install.sh" > "$LOG" 2>&1
check "install.sh exits 0" is "$?" 0
check "statusline.sh is installed" test -f "$INSTALL_DIR/statusline.sh"
check "uninstall.sh is installed" test -f "$INSTALL_DIR/uninstall.sh"
check "the skill is installed" test -f "$HOME/.claude/skills/lps-statusline/SKILL.md"
check "the old settings.json was backed up" bash -c 'ls "$1".backup.* ' _ "$SETTINGS"
check "other settings are kept" is "$(setting .model)" "opus"

command_line=$(setting .statusLine.command)
check "settings.json points at the installed script" has "$command_line" "$INSTALL_DIR/statusline.sh"
echo "      command: $command_line"

# ─── The installed command renders ────────────────────────────────────────────

LOG=""
input='{"cwd":"/tmp","model":{"id":"claude-opus-4-8","display_name":"Opus"},"effort":{"level":"high"},"context_window":{"context_window_size":1000000}}'
output=$(echo "$input" | bash -c "$command_line" 2>&1)
check "the installed command renders the status line" has "$output" "opus4.8"
echo "      output: $(printf '%s' "$output" | sed -e 's/\x1b\[[0-9;]*m//g')"

# ─── Uninstall ────────────────────────────────────────────────────────────────

# Answers: continue; do not restore a backup (only the statusLine key is removed)
LOG="$HOME/uninstaller.log"
printf 'y\nN\n' | "$RUN_BASH" "$INSTALL_DIR/uninstall.sh" > "$LOG" 2>&1
check "uninstall.sh exits 0" is "$?" 0
check "the install folder is removed" test ! -e "$INSTALL_DIR"
check "the skill is removed" test ! -e "$HOME/.claude/skills/lps-statusline"
check "the statusLine key is removed" is "$(setting '.statusLine // "none"')" "none"
check "other settings are still there" is "$(setting .model)" "opus"

# ─── Summary ──────────────────────────────────────────────────────────────────

rm -rf "$HOME"
HOME="$REAL_HOME"

echo
echo "$PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
