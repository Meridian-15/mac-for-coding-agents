#!/usr/bin/env bash
# Read-only health check for a Mac running coding agents:
# 1) Is the persistent session back after a restart?
# 2) Is the disk nearly full (DerivedData, old simulators)?
# 3) Is Xcode new enough for App Store Connect?

set -euo pipefail

SESSION_NAME="${AGENT_SESSION:-work}"
MIN_FREE_GB=30
ALLOW_NO_SESSION=0
PROBLEMS=0
WARNINGS=0

usage() {
  cat <<'EOF'
Usage: ./check.sh [options]

Checks session status, disk pressure (DerivedData and unavailable simulators),
Xcode App Store readiness, and sleep settings. Changes nothing on the Mac.

Options:
  --session <name>       tmux or screen session name to look for (default: work).
  --min-free-gb <gb>     Fail if free disk space is below this number (default: 30).
  --allow-no-session     Do not exit non-zero when no agent session is running yet.
  -h, --help             Show this help message.
EOF
}

while [ "$#" -gt 0 ]; do
  case "$1" in
    --session)
      if [ "$#" -lt 2 ]; then
        printf 'Error: --session requires a name.\n' >&2
        exit 2
      fi
      SESSION_NAME="$2"
      shift 2
      ;;
    --min-free-gb)
      if [ "$#" -lt 2 ]; then
        printf 'Error: --min-free-gb requires a number.\n' >&2
        exit 2
      fi
      MIN_FREE_GB="$2"
      shift 2
      ;;
    --allow-no-session)
      ALLOW_NO_SESSION=1
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      printf 'Unknown option: %s\n' "$1" >&2
      usage >&2
      exit 2
      ;;
  esac
done

case "$SESSION_NAME" in
  ""|-*|*[!A-Za-z0-9._-]*)
    printf 'Error: --session must start with a letter, number, dot, or underscore and use only letters, numbers, dots, hyphens, or underscores.\n' >&2
    exit 2
    ;;
esac

case "$MIN_FREE_GB" in
  ""|*[!0-9]*)
    printf 'Error: --min-free-gb must be a whole number.\n' >&2
    exit 2
    ;;
esac

for extra_bin in "$HOME/.local/bin" "/opt/homebrew/bin" "/usr/local/bin"; do
  if [ -d "$extra_bin" ]; then
    case ":$PATH:" in
      *":$extra_bin:"*) ;;
      *) PATH="$PATH:$extra_bin" ;;
    esac
  fi
done
export PATH

ok() {
  printf '  [ok]   %s\n' "$1"
}

warn() {
  printf '  [warn] %s\n' "$1"
  WARNINGS=$((WARNINGS + 1))
}

fail() {
  printf '  [fail] %s\n' "$1"
  PROBLEMS=$((PROBLEMS + 1))
}

dir_size_human() {
  local target="$1"
  local size=""
  if [ -d "$target" ]; then
    size="$(du -sh -- "$target" 2>/dev/null | awk '{ print $1 }' || true)"
    printf '%s' "${size:-unknown}"
  else
    printf '0B'
  fi
}

printf '=== Coding agent Mac check (read-only) ===\n'

# 1. Persistent session after restart
printf '\n1. Session (%s)\n' "$SESSION_NAME"
SESSION_FOUND=0

if command -v tmux >/dev/null 2>&1; then
  if tmux has-session -t "=$SESSION_NAME" 2>/dev/null; then
    SESSION_FOUND=1
    PANE_CMD="$(tmux list-panes -t "=$SESSION_NAME" -F '#{pane_current_command}' 2>/dev/null | tr '\n' ' ' | sed 's/[[:space:]]*$//' || true)"
    ok "tmux session '$SESSION_NAME' is running (active command: ${PANE_CMD:-unknown})."
  else
    OTHER_SESSIONS="$(tmux ls -F '#{session_name}' 2>/dev/null | tr '\n' ' ' | sed 's/[[:space:]]*$//' || true)"
    if [ -n "$OTHER_SESSIONS" ]; then
      warn "tmux session '$SESSION_NAME' is not running, though other tmux sessions exist: $OTHER_SESSIONS"
    fi
  fi
fi

if [ "$SESSION_FOUND" -eq 0 ] && command -v screen >/dev/null 2>&1; then
  SCREEN_OUT="$(screen -ls 2>/dev/null || true)"
  if printf '%s\n' "$SCREEN_OUT" | awk -v s="$SESSION_NAME" '
    {
      if (match($1, /^[0-9]+\./)) {
        name = substr($1, RLENGTH + 1)
        if (name == s) { found = 1 }
      }
    }
    END { exit(found ? 0 : 1) }
  '; then
    SESSION_FOUND=1
    ok "screen session '$SESSION_NAME' is running."
  fi
fi

if [ "$SESSION_FOUND" -eq 0 ]; then
  if [ "$ALLOW_NO_SESSION" -eq 1 ]; then
    warn "No tmux or screen session named '$SESSION_NAME' is running."
  else
    fail "No tmux or screen session named '$SESSION_NAME' is running."
  fi
  printf '         Resume Claude Code: tmux new -s %s -c ~/Developer/your-app '\''claude --continue'\''\n' "$SESSION_NAME"
  printf '         Resume Codex CLI:   tmux new -s %s -c ~/Developer/your-app '\''codex resume --last'\''\n' "$SESSION_NAME"
  printf '         Resume Cursor/Grok: tmux new -s %s -c ~/Developer/your-app '\''grok -c'\''\n' "$SESSION_NAME"
fi

PLIST_PATH="$HOME/Library/LaunchAgents/com.agent.session.plist"
if [ -f "$PLIST_PATH" ]; then
  ok "Login LaunchAgent is installed at $PLIST_PATH."
else
  printf '  [info] No login LaunchAgent at %s (optional; copy templates/com.agent.session.plist to restore after login).\n' "$PLIST_PATH"
fi

# 2. Disk space, DerivedData, and old simulators
printf '\n2. Disk space\n'
FREE_KB="$(df -Pk -- "$HOME" 2>/dev/null | awk 'NR==2 { print $4 }' || true)"
case "$FREE_KB" in
  ""|*[!0-9]*)
    warn "Could not determine free disk space for $HOME."
    ;;
  *)
    FREE_GB=$((FREE_KB / 1024 / 1024))
    if [ "$FREE_GB" -ge "$MIN_FREE_GB" ]; then
      ok "${FREE_GB} GB free on the volume holding $HOME (minimum target: ${MIN_FREE_GB} GB)."
    else
      fail "Only ${FREE_GB} GB free (below ${MIN_FREE_GB} GB). Xcode builds and xcrun simctl can hang when the disk fills up."
    fi
    ;;
esac

DERIVED_DIR="$HOME/Library/Developer/Xcode/DerivedData"
if [ -d "$DERIVED_DIR" ]; then
  DERIVED_SIZE="$(dir_size_human "$DERIVED_DIR")"
  OLD_DERIVED_COUNT="$(find -- "$DERIVED_DIR" -mindepth 1 -maxdepth 1 -type d -mtime +3 2>/dev/null | wc -l | tr -d ' ' || true)"
  OLD_DERIVED_COUNT="${OLD_DERIVED_COUNT:-0}"
  printf '  [info] DerivedData: %s (%s folder(s) older than 3 days).\n' "$DERIVED_SIZE" "$OLD_DERIVED_COUNT"
  if [ "$OLD_DERIVED_COUNT" -gt 0 ]; then
    printf '         Safe cleanup (Xcode rebuilds these): rm -rf ~/Library/Developer/Xcode/DerivedData/*\n'
  fi
else
  ok "No Xcode DerivedData folder yet."
fi

SIM_DEVICES_DIR="$HOME/Library/Developer/CoreSimulator/Devices"
if [ -d "$SIM_DEVICES_DIR" ]; then
  SIM_SIZE="$(dir_size_human "$SIM_DEVICES_DIR")"
  printf '  [info] CoreSimulator Devices: %s.\n' "$SIM_SIZE"
fi

if command -v xcrun >/dev/null 2>&1; then
  UNAVAIL_OUT="$(xcrun simctl list devices unavailable 2>/dev/null || true)"
  UNAVAIL_SIMS="$(printf '%s\n' "$UNAVAIL_OUT" | awk '/\(/ { c++ } END { print c + 0 }')"
  if [ "$UNAVAIL_SIMS" -gt 0 ]; then
    warn "$UNAVAIL_SIMS unavailable simulator(s) are taking up space."
    printf '         Remove them safely: xcrun simctl delete unavailable\n'
  else
    ok "No unavailable simulators left behind."
  fi
fi

ARCHIVES_DIR="$HOME/Library/Developer/Xcode/Archives"
if [ -d "$ARCHIVES_DIR" ]; then
  ARCHIVES_SIZE="$(dir_size_human "$ARCHIVES_DIR")"
  printf '  [info] Xcode Archives: %s (leave these alone if you need dSYMs for crash reports).\n' "$ARCHIVES_SIZE"
fi

# 3. Xcode and App Store Connect readiness
printf '\n3. Xcode and App Store Connect\n'
XCODE_VER_RAW="$(xcodebuild -version 2>/dev/null | awk 'NR==1 { print $2 }' || printf '')"
if [ -z "$XCODE_VER_RAW" ]; then
  fail "Full Xcode is not active (xcodebuild -version failed). You cannot archive or submit iOS apps."
else
  XCODE_MAJOR="${XCODE_VER_RAW%%.*}"
  IOS_SDK="$(xcodebuild -showsdks 2>/dev/null | awk '/iphoneos[0-9]/ { print $NF }' | tail -n 1 || printf '')"
  if [ "$XCODE_MAJOR" -ge 27 ] 2>/dev/null; then
    ok "Xcode $XCODE_VER_RAW (${IOS_SDK:-iOS SDK detected}) meets Apple's App Store Connect requirement today and starting April 2027 (Xcode 27 / iOS 27 SDK)."
  elif [ "$XCODE_MAJOR" -ge 26 ] 2>/dev/null; then
    warn "Xcode $XCODE_VER_RAW (${IOS_SDK:-iOS SDK detected}) meets App Store Connect today (Xcode 26+), but must be upgraded to Xcode 27 / iOS 27 SDK before April 2027."
  else
    fail "Xcode $XCODE_VER_RAW is below Apple's current App Store Connect minimum (Xcode 26 today, Xcode 27 starting April 2027)."
  fi
fi

# 4. Power settings sanity check
printf '\n4. Sleep settings\n'
if command -v pmset >/dev/null 2>&1; then
  PMSET_OUT="$(pmset -g 2>/dev/null || printf '')"
  SLEEP_VAL="$(printf '%s\n' "$PMSET_OUT" | awk '$1 == "sleep" && !found { print $2; found=1 }' || true)"
  AUTORESTART_VAL="$(printf '%s\n' "$PMSET_OUT" | awk '$1 == "autorestart" && !found { print $2; found=1 }' || true)"
  if [ "$SLEEP_VAL" = "0" ]; then
    ok "System sleep is off (sleep 0)."
  elif [ -n "$SLEEP_VAL" ]; then
    warn "System sleep is $SLEEP_VAL. On your own Mac, run: sudo pmset -a sleep 0 autorestart 1"
  fi
  if [ "$AUTORESTART_VAL" = "0" ]; then
    warn "autorestart is 0. On your own Mac, run: sudo pmset -a autorestart 1"
  fi
fi

printf '\nSummary: %d failure(s), %d warning(s).\n' "$PROBLEMS" "$WARNINGS"
if [ "$PROBLEMS" -gt 0 ]; then
  exit 1
fi
exit 0
