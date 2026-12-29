#!/usr/bin/env bash
# Check a Mac over SSH as a standard user (no sudo), install only user-space
# pieces that need no administrator, and print any admin commands for your own Mac.

set -euo pipefail

DRY_RUN=0
INSTALL_AGENT=""
INSTALL_TMUX=0
MIN_FREE_GB=30
ADMIN_COMMANDS=()
MISSING_COUNT=0

usage() {
  cat <<'EOF'
Usage: ./setup.sh [options]

Checks Xcode, iOS Simulator, Git, Node.js, tmux/screen, free disk space, and
sleep settings without sudo. Creates ~/Developer and ~/.local/bin, adds user
paths to ~/.zshrc, and optionally installs coding agents in user space.

Options:
  --dry-run                  Audit only. Change nothing on this Mac.
  --agent <name>             Run the vendor's user-space install script (no sudo): claude, codex, cursor, or all.
  --install-tmux             Install tmux via Homebrew if Homebrew is writable by this user.
  --min-free-gb <gb>         Warn if free disk space is below this number (default: 30).
  -h, --help                 Show this help message.
EOF
}

while [ "$#" -gt 0 ]; do
  case "$1" in
    --dry-run)
      DRY_RUN=1
      shift
      ;;
    --agent)
      if [ "$#" -lt 2 ]; then
        printf 'Error: --agent requires a value (claude, codex, cursor, or all).\n' >&2
        exit 2
      fi
      INSTALL_AGENT="$2"
      shift 2
      ;;
    --install-tmux)
      INSTALL_TMUX=1
      shift
      ;;
    --min-free-gb)
      if [ "$#" -lt 2 ]; then
        printf 'Error: --min-free-gb requires a number.\n' >&2
        exit 2
      fi
      MIN_FREE_GB="$2"
      shift 2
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

case "$INSTALL_AGENT" in
  ""|claude|codex|cursor|all) ;;
  *)
    printf 'Error: unknown agent "%s". Use claude, codex, cursor, or all.\n' "$INSTALL_AGENT" >&2
    exit 2
    ;;
esac

case "$MIN_FREE_GB" in
  ""|*[!0-9]*)
    printf 'Error: --min-free-gb must be a whole number.\n' >&2
    exit 2
    ;;
esac

# Ensure common user-space and Homebrew bins are visible in non-interactive SSH shells.
for extra_bin in "$HOME/.local/bin" "/opt/homebrew/bin" "/usr/local/bin"; do
  if [ -d "$extra_bin" ]; then
    case ":$PATH:" in
      *":$extra_bin:"*) ;;
      *) PATH="$PATH:$extra_bin" ;;
    esac
  fi
done
export PATH

say_ok() {
  printf '  [ok]   %s\n' "$1"
}

say_warn() {
  printf '  [warn] %s\n' "$1"
  MISSING_COUNT=$((MISSING_COUNT + 1))
}

say_info() {
  printf '  [info] %s\n' "$1"
}

add_admin_cmd() {
  ADMIN_COMMANDS+=("$1")
}

run_user_step() {
  local description="$1"
  shift
  if [ "$DRY_RUN" -eq 1 ]; then
    printf '  [dry-run] Would %s: %s\n' "$description" "$*"
    return 0
  fi
  printf '  [run]  %s\n' "$description"
  "$@"
}

printf '=== Mac check for coding agents (standard user, no sudo) ===\n'
if [ "$DRY_RUN" -eq 1 ]; then
  printf 'Mode: dry run (no files or settings will be changed).\n'
fi

# 1. System and account
printf '\n1. System\n'
OS_NAME="$(uname -s)"
if [ "$OS_NAME" != "Darwin" ]; then
  say_warn "This script is meant for macOS, but uname reports $OS_NAME."
else
  MACOS_VER="$(sw_vers -productVersion 2>/dev/null || printf 'unknown')"
  ARCH="$(uname -m)"
  if [ "$ARCH" = "arm64" ]; then
    say_ok "macOS $MACOS_VER on Apple silicon ($ARCH)."
  else
    say_warn "macOS $MACOS_VER on Intel ($ARCH). Xcode 27 requires Apple silicon."
  fi
fi

USER_GROUPS="$(id -Gn 2>/dev/null || printf '')"
case " $USER_GROUPS " in
  *" admin "*)
    say_info "Current user ($(id -un)) is in the admin group. A dedicated standard user is safer for autonomous agents."
    ;;
  *)
    say_ok "Current user ($(id -un)) is a standard user without admin rights."
    ;;
esac

# 2. Xcode and iOS Simulator
printf '\n2. Xcode and iOS Simulator\n'
XCODE_PATH="$(xcode-select -p 2>/dev/null || printf '')"
if [ -z "$XCODE_PATH" ]; then
  say_warn "Neither Xcode nor Command Line Tools is selected."
  add_admin_cmd "Install Xcode from the App Store or developer.apple.com, then run: sudo xcode-select -s /Applications/Xcode.app/Contents/Developer && sudo xcodebuild -runFirstLaunch"
elif [ "$XCODE_PATH" = "/Library/Developer/CommandLineTools" ]; then
  say_warn "Only Xcode Command Line Tools are selected ($XCODE_PATH). iOS builds and simulators need full Xcode."
  if [ -d "/Applications/Xcode.app/Contents/Developer" ]; then
    add_admin_cmd "sudo xcode-select -s /Applications/Xcode.app/Contents/Developer && sudo xcodebuild -runFirstLaunch"
  else
    add_admin_cmd "Install full Xcode, then run: sudo xcode-select -s /Applications/Xcode.app/Contents/Developer && sudo xcodebuild -runFirstLaunch"
  fi
else
  XCODE_VER_RAW="$(xcodebuild -version 2>/dev/null | awk 'NR==1 { print $2 }' || printf '')"
  if [ -n "$XCODE_VER_RAW" ]; then
    XCODE_MAJOR="${XCODE_VER_RAW%%.*}"
    if [ "$XCODE_MAJOR" -ge 27 ] 2>/dev/null; then
      say_ok "Xcode $XCODE_VER_RAW is selected ($XCODE_PATH). Ready for App Store Connect today and after April 2027."
    elif [ "$XCODE_MAJOR" -ge 26 ] 2>/dev/null; then
      say_warn "Xcode $XCODE_VER_RAW is selected ($XCODE_PATH). Works for App Store Connect today, but Apple requires Xcode 27 / iOS 27 SDK starting April 2027."
    else
      say_warn "Xcode $XCODE_VER_RAW is too old for App Store Connect (minimum is Xcode 26 today, Xcode 27 starting April 2027)."
    fi
  else
    say_warn "xcode-select points to $XCODE_PATH, but xcodebuild could not report a version. Run first-launch setup."
    add_admin_cmd "sudo xcodebuild -runFirstLaunch"
  fi
fi

if command -v xcrun >/dev/null 2>&1; then
  SIM_RUNTIMES="$(xcrun simctl list runtimes 2>/dev/null || printf '')"
  IOS_RUNTIME_COUNT="$(printf '%s\n' "$SIM_RUNTIMES" | awk '/^iOS / { c++ } END { print c + 0 }')"
  if [ "$IOS_RUNTIME_COUNT" -gt 0 ]; then
    FIRST_IOS_RUNTIME="$(printf '%s\n' "$SIM_RUNTIMES" | awk '/^iOS / && !found { sub(/^[[:space:]]+/, ""); print; found=1 }')"
    say_ok "iOS Simulator runtime found ($IOS_RUNTIME_COUNT installed, e.g. $FIRST_IOS_RUNTIME)."
  else
    say_warn "No iOS Simulator runtime is listed. Download one with 'xcodebuild -downloadPlatform iOS' or re-mount with 'xcrun simctl runtime scan-and-mount'."
  fi
else
  say_warn "xcrun is not available, so simulator runtimes could not be checked."
fi

# 3. Git, Node.js, Homebrew, and session tools
printf '\n3. Core developer tools\n'
GIT_VER=""
if command -v git >/dev/null 2>&1; then
  GIT_VER="$(git --version 2>/dev/null | awk '{ print $3 }' || true)"
fi
if [ -n "$GIT_VER" ]; then
  say_ok "Git $GIT_VER is installed."
else
  say_warn "Git is missing."
  add_admin_cmd "xcode-select --install"
fi

if command -v node >/dev/null 2>&1; then
  NODE_VER="$(node -v 2>/dev/null || printf 'unknown')"
  say_ok "Node.js $NODE_VER is installed."
else
  say_warn "Node.js is missing. Some agents and project toolchains need Node.js."
  add_admin_cmd "brew install node  # or install nvm in user space without sudo"
fi

BREW_WRITABLE=0
if command -v brew >/dev/null 2>&1; then
  BREW_PREFIX="$(brew --prefix 2>/dev/null || printf '')"
  if [ -n "$BREW_PREFIX" ] && [ -w "$BREW_PREFIX/Cellar" ]; then
    BREW_WRITABLE=1
    say_ok "Homebrew is installed at $BREW_PREFIX and writable by this user."
  else
    say_info "Homebrew is installed at ${BREW_PREFIX:-unknown}, but this user cannot write to it without admin rights."
  fi
else
  say_warn "Homebrew is not installed."
  add_admin_cmd '/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"'
fi

HAS_TMUX=0
if command -v tmux >/dev/null 2>&1; then
  HAS_TMUX=1
  TMUX_VER="$(tmux -V 2>/dev/null || printf 'tmux')"
  say_ok "$TMUX_VER is installed for persistent sessions."
else
  say_warn "tmux is not installed. Built-in 'screen' works as a fallback when your laptop closes."
  if [ "$BREW_WRITABLE" -eq 0 ]; then
    add_admin_cmd "brew install tmux"
  fi
fi

if command -v screen >/dev/null 2>&1; then
  say_ok "Built-in screen is available at $(command -v screen)."
fi

# 4. Coding agent CLIs
printf '\n4. Coding agents\n'
if command -v claude >/dev/null 2>&1; then
  say_ok "Claude Code is installed at $(command -v claude)."
else
  say_info "Claude Code is not installed yet. Install without sudo: curl -fsSL https://claude.ai/install.sh | bash"
fi

if command -v codex >/dev/null 2>&1; then
  say_ok "Codex CLI is installed at $(command -v codex)."
else
  say_info "Codex CLI is not installed yet. Install without sudo: curl -fsSL https://chatgpt.com/codex/install.sh | sh"
fi

if command -v grok >/dev/null 2>&1; then
  say_ok "Cursor / Grok Build CLI (grok) is installed at $(command -v grok)."
elif command -v agent >/dev/null 2>&1; then
  say_ok "Cursor CLI (agent) is installed at $(command -v agent)."
else
  say_info "Cursor CLI (now Grok Build) is not installed yet. Install without sudo: curl -fsSL https://x.ai/cli/unified/install.sh | bash"
fi

# 5. Free disk space
printf '\n5. Disk space\n'
FREE_KB="$(df -Pk -- "$HOME" 2>/dev/null | awk 'NR==2 { print $4 }' || true)"
case "$FREE_KB" in
  ""|*[!0-9]*)
    say_warn "Could not read free disk space for $HOME."
    ;;
  *)
    FREE_GB=$((FREE_KB / 1024 / 1024))
    if [ "$FREE_GB" -ge "$MIN_FREE_GB" ]; then
      say_ok "${FREE_GB} GB free on the disk holding $HOME (minimum target: ${MIN_FREE_GB} GB)."
    else
      say_warn "Only ${FREE_GB} GB free on the disk holding $HOME (recommended at least ${MIN_FREE_GB} GB for Xcode builds and simulators)."
    fi
    ;;
esac

# 6. Power, sleep, FileVault, and SSH
printf '\n6. Always-on settings (read-only)\n'
if command -v pmset >/dev/null 2>&1; then
  PMSET_OUT="$(pmset -g 2>/dev/null || printf '')"
  SLEEP_VAL="$(printf '%s\n' "$PMSET_OUT" | awk '$1 == "sleep" && !found { print $2; found=1 }' || true)"
  AUTORESTART_VAL="$(printf '%s\n' "$PMSET_OUT" | awk '$1 == "autorestart" && !found { print $2; found=1 }' || true)"

  if [ "$SLEEP_VAL" = "0" ]; then
    say_ok "System sleep is disabled (sleep 0)."
  elif [ -n "$SLEEP_VAL" ]; then
    say_warn "System sleep is set to $SLEEP_VAL. The Mac can sleep after your agent finishes a turn."
    add_admin_cmd "sudo pmset -a sleep 0 autorestart 1"
  else
    say_info "Could not read pmset sleep setting."
  fi

  if [ "$AUTORESTART_VAL" = "1" ]; then
    say_ok "Auto-restart after power failure is enabled (autorestart 1)."
  elif [ "$AUTORESTART_VAL" = "0" ]; then
    say_warn "Auto-restart after power failure is off (autorestart 0)."
    add_admin_cmd "sudo pmset -a sleep 0 autorestart 1"
  else
    say_info "autorestart is not reported by pmset on this Mac (normal on MacBooks and some hosted macOS environments)."
  fi
fi

if command -v fdesetup >/dev/null 2>&1; then
  FV_STATUS="$(fdesetup status 2>/dev/null || printf '')"
  case "$FV_STATUS" in
    *"FileVault is On"*)
      say_info "FileVault is on. After a full reboot, macOS waits for a password at the screen before LaunchAgents start."
      ;;
    *"FileVault is Off"*)
      say_ok "FileVault is off (disk is not locked at boot)."
      ;;
    *)
      say_info "FileVault status: ${FV_STATUS:-unknown}."
      ;;
  esac
fi

if [ -n "${SSH_CONNECTION:-}" ]; then
  say_ok "Connected over SSH right now (Remote Login is working)."
else
  say_info "Not running inside an SSH session. Make sure Remote Login is on if you connect from another machine."
  add_admin_cmd "Turn on Remote Login in System Settings -> General -> Sharing -> Remote Login"
fi

# 7. User-space setup (no sudo)
printf '\n7. User-space setup (no administrator needed)\n'
if [ ! -d "$HOME/Developer" ]; then
  run_user_step "create $HOME/Developer (keeps repos out of Documents and Desktop, which macOS blocks over SSH)" mkdir -p -- "$HOME/Developer"
else
  say_ok "$HOME/Developer already exists."
fi

if [ ! -d "$HOME/.local/bin" ]; then
  run_user_step "create $HOME/.local/bin" mkdir -p -- "$HOME/.local/bin"
else
  say_ok "$HOME/.local/bin already exists."
fi

ZSHRC="$HOME/.zshrc"
PATH_LINE='export PATH="$HOME/.local/bin:/opt/homebrew/bin:$PATH"'
if [ -f "$ZSHRC" ] && grep -Fq -- '$HOME/.local/bin' "$ZSHRC"; then
  say_ok "$ZSHRC already adds ~/.local/bin to PATH."
else
  if [ "$DRY_RUN" -eq 1 ]; then
    printf '  [dry-run] Would append PATH setup to %s: %s\n' "$ZSHRC" "$PATH_LINE"
  else
    printf '  [run]  Add ~/.local/bin and /opt/homebrew/bin to %s\n' "$ZSHRC"
    printf '\n# Added by mac-for-coding-agents/setup.sh\n%s\n' "$PATH_LINE" >> "$ZSHRC"
  fi
fi

if [ "$HAS_TMUX" -eq 0 ] && [ "$INSTALL_TMUX" -eq 1 ]; then
  if [ "$BREW_WRITABLE" -eq 1 ]; then
    run_user_step "install tmux with Homebrew (no sudo)" brew install tmux
  else
    say_warn "Cannot install tmux without admin rights because Homebrew is missing or not writable. Use built-in 'screen' instead."
  fi
fi

install_agent_cli() {
  local name="$1"
  case "$name" in
    claude)
      if command -v claude >/dev/null 2>&1; then
        say_ok "Claude Code is already installed."
      elif [ "$DRY_RUN" -eq 1 ]; then
        printf '  [dry-run] Would install Claude Code: curl -fsSL https://claude.ai/install.sh | bash\n'
      else
        printf '  [run]  Installing Claude Code into ~/.local/bin\n'
        curl -fsSL https://claude.ai/install.sh | bash
      fi
      ;;
    codex)
      if command -v codex >/dev/null 2>&1; then
        say_ok "Codex CLI is already installed."
      elif [ "$DRY_RUN" -eq 1 ]; then
        printf '  [dry-run] Would install Codex CLI: curl -fsSL https://chatgpt.com/codex/install.sh | sh\n'
      else
        printf '  [run]  Installing Codex CLI in user space\n'
        curl -fsSL https://chatgpt.com/codex/install.sh | sh
      fi
      ;;
    cursor)
      if command -v grok >/dev/null 2>&1; then
        say_ok "Cursor / Grok Build CLI is already installed."
      elif [ "$DRY_RUN" -eq 1 ]; then
        printf '  [dry-run] Would install Cursor / Grok Build CLI: curl -fsSL https://x.ai/cli/unified/install.sh | bash\n'
      else
        printf '  [run]  Installing Cursor / Grok Build CLI into ~/.local/bin\n'
        curl -fsSL https://x.ai/cli/unified/install.sh | bash
      fi
      ;;
  esac
}

if [ -n "$INSTALL_AGENT" ]; then
  if [ "$INSTALL_AGENT" = "all" ]; then
    install_agent_cli claude
    install_agent_cli codex
    install_agent_cli cursor
  else
    install_agent_cli "$INSTALL_AGENT"
  fi
fi

# 8. Print deduplicated admin commands
printf '\n8. What an administrator would have to run (on your own Mac)\n'
if [ "${#ADMIN_COMMANDS[@]}" -eq 0 ]; then
  printf '  None. Nothing checked above needs administrator rights.\n'
else
  printf '  Skip these on a rented Mac without sudo (the host handles sleep, SSH, and Xcode).\n'
  printed=""
  for cmd in "${ADMIN_COMMANDS[@]}"; do
    case "$printed" in
      *"|$cmd|"*) continue ;;
    esac
    printf '  %s\n' "$cmd"
    printed="${printed}|${cmd}|"
  done
fi

printf '\nDone. Warnings found: %d.\n' "$MISSING_COUNT"
printf 'Next: start your agent inside tmux (or screen), then run ./check.sh after a restart.\n'
