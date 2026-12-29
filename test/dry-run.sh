#!/usr/bin/env bash
# Safe, isolated dry-run tests for setup.sh and check.sh.
# Never installs packages or modifies real user settings on the host Mac.

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TMP_DIR="$(mktemp -d)"

cleanup() {
  rm -rf "$TMP_DIR"
}
trap cleanup EXIT

fail_test() {
  printf 'FAIL: %s\n' "$1" >&2
  exit 1
}

pass_test() {
  printf 'PASS: %s\n' "$1"
}

# 1. Syntax check
bash -n "$REPO_ROOT/setup.sh" "$REPO_ROOT/check.sh" "$REPO_ROOT/test/dry-run.sh"
pass_test "bash -n syntax check"

# 2. setup.sh --dry-run in an isolated HOME must change nothing
FAKE_HOME="$TMP_DIR/home1"
mkdir -p "$FAKE_HOME"
OUT1="$(HOME="$FAKE_HOME" "$REPO_ROOT/setup.sh" --dry-run --agent all --install-tmux)"
printf '%s\n' "$OUT1" | grep -Fq '[dry-run]' || fail_test "setup.sh --dry-run did not report dry-run actions"
if [ -e "$FAKE_HOME/.zshrc" ] || [ -d "$FAKE_HOME/Developer" ] || [ -d "$FAKE_HOME/.local/bin" ]; then
  fail_test "setup.sh --dry-run created files in FAKE_HOME"
fi
pass_test "setup.sh --dry-run leaves isolated HOME untouched"

# 3. setup.sh real user-space run inside isolated HOME (no --agent, no --install-tmux)
FAKE_HOME2="$TMP_DIR/home2"
mkdir -p "$FAKE_HOME2"
HOME="$FAKE_HOME2" "$REPO_ROOT/setup.sh" >/dev/null
[ -d "$FAKE_HOME2/Developer" ] || fail_test "setup.sh did not create Developer in FAKE_HOME2"
[ -d "$FAKE_HOME2/.local/bin" ] || fail_test "setup.sh did not create .local/bin in FAKE_HOME2"
grep -Fq '$HOME/.local/bin' "$FAKE_HOME2/.zshrc" || fail_test "setup.sh did not add PATH to .zshrc in FAKE_HOME2"
pass_test "setup.sh creates user-space directories and PATH inside isolated HOME"

# 4. check.sh with mocked tools (old Xcode 26, low disk, missing session, stale DerivedData)
FAKE_BIN="$TMP_DIR/bin"
FAKE_HOME3="$TMP_DIR/home3"
mkdir -p "$FAKE_BIN" "$FAKE_HOME3/Library/Developer/Xcode/DerivedData/OldApp-abc"
touch -t 202501010000 "$FAKE_HOME3/Library/Developer/Xcode/DerivedData/OldApp-abc"

cat > "$FAKE_BIN/xcodebuild" <<'EOF'
#!/usr/bin/env bash
if [ "${1:-}" = "-version" ]; then
  printf 'Xcode 26.6\nBuild version 17F113\n'
elif [ "${1:-}" = "-showsdks" ]; then
  printf '\tiOS 26.5\t-sdk iphoneos26.5\n'
fi
EOF
cat > "$FAKE_BIN/tmux" <<'EOF'
#!/usr/bin/env bash
exit 1
EOF
cat > "$FAKE_BIN/screen" <<'EOF'
#!/usr/bin/env bash
printf 'No Sockets found.\n'
exit 1
EOF
cat > "$FAKE_BIN/xcrun" <<'EOF'
#!/usr/bin/env bash
printf '== Devices ==\n-- Unavailable: com.apple.CoreSimulator.SimRuntime.iOS-25-0 --\n    iPhone 16 (ABC-123) (Shutdown) (unavailable)\n'
EOF
cat > "$FAKE_BIN/df" <<'EOF'
#!/usr/bin/env bash
printf 'Filesystem 1024-blocks Used Available Capacity Mounted on\n/dev/disk3s5 250000000 240000000 10485760 96%% /System/Volumes/Data\n'
EOF
cat > "$FAKE_BIN/pmset" <<'EOF'
#!/usr/bin/env bash
printf 'System-wide power settings:\n sleep 1\n autorestart 0\n'
EOF
chmod +x "$FAKE_BIN"/*

set +e
OUT_FAIL="$(HOME="$FAKE_HOME3" PATH="$FAKE_BIN:/usr/bin:/bin" "$REPO_ROOT/check.sh" --session work)"
RC_FAIL=$?
set -e
[ "$RC_FAIL" -eq 1 ] || fail_test "check.sh should exit 1 on missing session and low disk (got $RC_FAIL)"
printf '%s\n' "$OUT_FAIL" | grep -Fq 'Only 10 GB free' || fail_test "check.sh missed low disk report"
printf '%s\n' "$OUT_FAIL" | grep -Fq 'April 2027' || fail_test "check.sh missed April 2027 Xcode 27 warning"
printf '%s\n' "$OUT_FAIL" | grep -Fq '1 unavailable simulator(s)' || fail_test "check.sh missed unavailable simulator warning"
pass_test "check.sh detects missing session, low disk, old simulators, and Xcode 26 warning"

# 5. check.sh green path with mocked Xcode 27.3, live tmux session, plenty of disk
cat > "$FAKE_BIN/xcodebuild" <<'EOF'
#!/usr/bin/env bash
if [ "${1:-}" = "-version" ]; then
  printf 'Xcode 27.3\nBuild version 27C47\n'
elif [ "${1:-}" = "-showsdks" ]; then
  printf '\tiOS 27.3\t-sdk iphoneos27.3\n'
fi
EOF
cat > "$FAKE_BIN/tmux" <<'EOF'
#!/usr/bin/env bash
if [ "${1:-}" = "has-session" ]; then
  exit 0
elif [ "${1:-}" = "list-panes" ]; then
  printf 'claude\n'
fi
EOF
cat > "$FAKE_BIN/xcrun" <<'EOF'
#!/usr/bin/env bash
printf '== Devices ==\n'
EOF
cat > "$FAKE_BIN/df" <<'EOF'
#!/usr/bin/env bash
printf 'Filesystem 1024-blocks Used Available Capacity Mounted on\n/dev/disk3s5 250000000 100000000 136314880 42%% /System/Volumes/Data\n'
EOF
cat > "$FAKE_BIN/pmset" <<'EOF'
#!/usr/bin/env bash
printf 'System-wide power settings:\n sleep 0\n autorestart 1\n'
EOF
chmod +x "$FAKE_BIN"/*

OUT_OK="$(HOME="$FAKE_HOME3" PATH="$FAKE_BIN:/usr/bin:/bin" "$REPO_ROOT/check.sh" --session work)"
printf '%s\n' "$OUT_OK" | grep -Fq "tmux session 'work' is running" || fail_test "check.sh missed running tmux session"
printf '%s\n' "$OUT_OK" | grep -Fq 'Xcode 27.3' || fail_test "check.sh missed Xcode 27.3 ok"
pass_test "check.sh passes cleanly when session, disk, Xcode 27.3, and sleep are healthy"

# 6. Space in HOME under /bin/bash (Bash 3.2 on macOS)
SPACE_HOME="$TMP_DIR/Jane Doe Home"
mkdir -p "$SPACE_HOME"
HOME="$SPACE_HOME" /bin/bash "$REPO_ROOT/setup.sh" --dry-run --agent all --install-tmux >/dev/null
[ ! -e "$SPACE_HOME/.zshrc" ] || fail_test "setup.sh --dry-run wrote .zshrc in space HOME"
HOME="$SPACE_HOME" /bin/bash "$REPO_ROOT/setup.sh" >/dev/null
[ -d "$SPACE_HOME/Developer" ] || fail_test "setup.sh failed to create Developer in space HOME"
[ -f "$SPACE_HOME/.zshrc" ] || fail_test "setup.sh failed to create .zshrc in space HOME"
pass_test "setup.sh works with spaces in HOME under /bin/bash"

# 7. Failing pipes/commands (broken git stub, failing df/du/find) must not crash under set -euo pipefail
BROKEN_BIN="$TMP_DIR/broken-bin"
mkdir -p "$BROKEN_BIN" "$SPACE_HOME/Library/Developer/Xcode/DerivedData"
cat > "$BROKEN_BIN/git" <<'EOF'
#!/usr/bin/env bash
exit 1
EOF
cat > "$BROKEN_BIN/df" <<'EOF'
#!/usr/bin/env bash
exit 1
EOF
cat > "$BROKEN_BIN/du" <<'EOF'
#!/usr/bin/env bash
printf '12M\t/tmp\n'
exit 1
EOF
cat > "$BROKEN_BIN/find" <<'EOF'
#!/usr/bin/env bash
exit 1
EOF
chmod +x "$BROKEN_BIN"/*
OUT_BROKEN_SETUP="$(HOME="$SPACE_HOME" PATH="$BROKEN_BIN:/usr/bin:/bin" /bin/bash "$REPO_ROOT/setup.sh" --dry-run)"
printf '%s\n' "$OUT_BROKEN_SETUP" | grep -Fq 'Git is missing.' || fail_test "setup.sh did not warn on failing git stub"
printf '%s\n' "$OUT_BROKEN_SETUP" | grep -Fq 'Could not read free disk space' || fail_test "setup.sh did not handle failing df"
set +e
OUT_BROKEN_CHECK="$(HOME="$SPACE_HOME" PATH="$BROKEN_BIN:/usr/bin:/bin" /bin/bash "$REPO_ROOT/check.sh" --allow-no-session)"
RC_BROKEN_CHECK=$?
set -e
printf '%s\n' "$OUT_BROKEN_CHECK" | grep -Fq 'Could not determine free disk space' || fail_test "check.sh did not handle failing df"
printf '%s\n' "$OUT_BROKEN_CHECK" | grep -Fq 'DerivedData:' || fail_test "check.sh crashed on failing du/find (rc=$RC_BROKEN_CHECK)"
pass_test "setup.sh and check.sh survive failing git/df/du/find under set -euo pipefail"

# 8. Reject leading-dash and regex-metacharacter session names, and avoid prefix/regex false positives
set +e
HOME="$SPACE_HOME" "$REPO_ROOT/check.sh" --session '-v' --allow-no-session >/dev/null 2>&1
RC_DASH=$?
HOME="$SPACE_HOME" "$REPO_ROOT/check.sh" --session '.*' --allow-no-session >/dev/null 2>&1
RC_REGEX=$?
set -e
[ "$RC_DASH" -eq 2 ] || fail_test "check.sh should reject leading-dash --session (got $RC_DASH)"
[ "$RC_REGEX" -eq 2 ] || fail_test "check.sh should reject regex metacharacters in --session (got $RC_REGEX)"

cat > "$FAKE_BIN/tmux" <<'EOF'
#!/usr/bin/env bash
exit 1
EOF
cat > "$FAKE_BIN/screen" <<'EOF'
#!/usr/bin/env bash
printf 'There is a screen on:\n\t12345.workspace\t(Detached)\n'
EOF
chmod +x "$FAKE_BIN/tmux" "$FAKE_BIN/screen"
OUT_EXACT="$(HOME="$FAKE_HOME3" PATH="$FAKE_BIN:/usr/bin:/bin" "$REPO_ROOT/check.sh" --session work --allow-no-session)"
printf '%s\n' "$OUT_EXACT" | grep -Fq "No tmux or screen session named 'work'" || fail_test "check.sh matched screen session prefix instead of exact name"
pass_test "check.sh validates --session and matches screen names exactly"

# 9. Empty ADMIN_COMMANDS array under Bash 3.2 set -u (all tools healthy, inside SSH)
cat > "$FAKE_BIN/xcode-select" <<'EOF'
#!/usr/bin/env bash
printf '/Applications/Xcode.app/Contents/Developer\n'
EOF
cat > "$FAKE_BIN/git" <<'EOF'
#!/usr/bin/env bash
printf 'git version 2.50.0\n'
EOF
cat > "$FAKE_BIN/node" <<'EOF'
#!/usr/bin/env bash
printf 'v24.0.0\n'
EOF
cat > "$FAKE_BIN/brew" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$FAKE_BREW_PREFIX"
EOF
cat > "$FAKE_BIN/tmux" <<'EOF'
#!/usr/bin/env bash
printf 'tmux 3.6\n'
EOF
cat > "$FAKE_BIN/xcrun" <<'EOF'
#!/usr/bin/env bash
printf '== Runtimes ==\niOS 27.3 (27.3 - 24C100) - com.apple.CoreSimulator.SimRuntime.iOS-27-3\n'
EOF
chmod +x "$FAKE_BIN"/*
mkdir -p "$TMP_DIR/brew/Cellar"
OUT_EMPTY_ARR="$(HOME="$FAKE_HOME3" SSH_CONNECTION="1 2 3 4" FAKE_BREW_PREFIX="$TMP_DIR/brew" PATH="$FAKE_BIN:/usr/bin:/bin" /bin/bash "$REPO_ROOT/setup.sh" --dry-run)"
printf '%s\n' "$OUT_EMPTY_ARR" | grep -Fq 'None. Nothing checked above needs administrator rights.' || fail_test "setup.sh failed with empty ADMIN_COMMANDS under Bash 3.2"
pass_test "setup.sh handles empty ADMIN_COMMANDS array under Bash 3.2 set -u"

if command -v plutil >/dev/null 2>&1; then
  plutil -lint "$REPO_ROOT/templates/com.agent.session.plist" >/dev/null
  pass_test "plutil -lint templates/com.agent.session.plist"
fi

printf '\nAll dry-run tests passed.\n'
