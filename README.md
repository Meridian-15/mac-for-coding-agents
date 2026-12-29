# How do I give my coding agent (Claude Code, Codex, Cursor) its own Mac?

Give it a dedicated Mac that never sleeps, put the agent in its own standard macOS user inside `tmux`, and verify the machine over SSH without `sudo`. If you don't own a spare Mac (or want to work from Windows or Linux for a few weeks or months), rent a dedicated Mac mini month-to-month, or rent one you can leave any day and pay only for the days you had it.

**If your agent only needs Linux, you don't need a Mac.** Web apps, APIs, and most backend repos run cheaper in the agent's own cloud or on a US$5 to US$20/month Linux server. You only need a Mac when your agent builds with Xcode, boots the iOS Simulator, signs iPhone or Mac apps, or tests in real Safari.

## Three commands (works on any Mac, no `sudo`)

```sh
git clone https://github.com/Meridian-15/mac-for-coding-agents.git && cd mac-for-coding-agents
./setup.sh --dry-run   # check Xcode, simulator, git, node, disk, sleep; drop --dry-run to set up user folders
./check.sh             # after a restart: checks your session, free disk, DerivedData, and Xcode version
```

- `setup.sh` runs over SSH as a standard user without `sudo`. It reports what is present or missing in plain sentences, creates `~/Developer` and `~/.local/bin`, optionally installs `tmux` (`--install-tmux`) or your agent CLI (`--agent claude|codex|cursor`), and prints the exact administrator commands only if your own Mac needs them.
- `check.sh` is read-only. It checks whether your `tmux` (or `screen`) session came back after a reboot, measures `DerivedData` and unavailable simulators so builds don't hang on a full disk, and checks whether Xcode meets Apple's App Store Connect requirement ([Xcode 26 today, Xcode 27 / iOS 27 SDK starting April 2027](https://developer.apple.com/app-store/submitting/)).

## Where to run your agent

Prices checked on December 29, 2026 from each maker's own page.

| Option | Price | Good for | Bad for |
| --- | --- | --- | --- |
| **A Mac you own** | Mac mini M6 (16 GB) [starts at US$899](https://www.apple.com/newsroom/2026/09/the-new-mac-mini-and-mac-studio-are-available-today/) | More than a year of steady iOS/Mac work, full `sudo`, USB iPhone testing | Upfront cost, home power/internet drops, FileVault waiting for a password after reboots |
| **A rented Mac** | From US$79.51 to US$169/month (five hosts below) | Weeks or months of iOS/Mac agent work from Windows, Linux, or a closed laptop; always on in a data center | Costs more than Linux if you don't need Xcode; most hosts keep the full month if you leave early |
| **GitHub's Macs** | [Free in public repos](https://docs.github.com/en/billing/concepts/product-billing/github-actions); [US$0.062/min](https://docs.github.com/en/billing/reference/actions-runner-pricing) on standard `macos-26` / `xcode-27` runners in private repos (after monthly allowance: US$12 Free, US$18 Pro/Team) | Automated CI builds, tests, and TestFlight uploads on push | Interactive multi-day agent sessions (runners reset every job, no persistent workspace or live desktop) |
| **The agent's own cloud** | [Claude Code in the cloud](https://code.claude.com/docs/en/claude-code-on-the-web) included with Claude Pro ([US$20/mo](https://claude.com/pricing)); [Codex Cloud](https://learn.chatgpt.com/docs/cloud) with ChatGPT Plus (US$20/mo); [Grok Build / Cursor Cloud agents](https://cursor.com/pricing) on Premium (US$30/mo) | Linux, web, and backend repos that keep running after you close your laptop | iOS or Mac apps (runs on Linux; no Xcode, no iOS Simulator) |

## Keep the agent running when your laptop is closed

SSH sessions die the second your laptop sleeps or changes Wi-Fi. Start your agent inside `tmux` (or macOS's built-in `screen` if you don't have Homebrew):

```sh
tmux new -s work -c ~/Developer/your-app   # start a named session
# Press Ctrl-B, then D to detach and close your laptop.
tmux attach -t work                        # come back later from any machine
```

Two macOS details that trip people up over SSH:
- **Homebrew PATH on one-shot SSH:** `ssh mac tmux attach` skips your login profile and fails with `command not found: tmux`. Sign in first (`ssh mac`), then run `tmux attach -t work`.
- **Restore after a reboot:** copy [templates/com.agent.session.plist](templates/com.agent.session.plist) to `~/Library/LaunchAgents/` (no `sudo`) to start a detached `tmux` session automatically when that user signs in. Note that macOS automatic login only works with [FileVault off](https://support.apple.com/en-us/102316); with FileVault on, a reboot waits for a password at the screen first.

### Exact agent commands (from each maker's docs, December 29, 2026)

**Claude Code** ([setup](https://code.claude.com/docs/en/setup), [CLI reference](https://code.claude.com/docs/en/cli-reference), [Remote Control](https://code.claude.com/docs/en/remote-control))

```sh
curl -fsSL https://claude.ai/install.sh | bash
tmux new -s work -c ~/Developer/your-app claude
# After a restart, pick up the last session in that folder:
tmux new -s work -c ~/Developer/your-app 'claude --continue'
# Check on the session from your phone or browser (paid Claude plan):
# type /remote-control inside Claude Code, or run: claude remote-control
```

**Codex CLI** ([Codex CLI docs](https://learn.chatgpt.com/docs/codex/cli), [commands](https://learn.chatgpt.com/docs/developer-commands?surface=cli), [headless auth](https://learn.chatgpt.com/docs/auth))

```sh
curl -fsSL https://chatgpt.com/codex/install.sh | sh
codex login --device-auth                  # sign in over SSH without a browser
tmux new -s work -c ~/Developer/your-app codex
# After a restart, resume the most recent session in that folder:
tmux new -s work -c ~/Developer/your-app 'codex resume --last'
```

**Cursor CLI (now Grok Build)** ([Cursor CLI page](https://cursor.com/cli), [Terminal UI docs](https://docs.grok.com/build/overview), [CLI reference](https://docs.grok.com/build/cli/reference))

```sh
curl -fsSL https://x.ai/cli/unified/install.sh | bash   # installs grok and links agent / cursor-agent
grok login --device-auth                                # sign in over SSH without a browser
tmux new -s work -c ~/Developer/your-app grok
# After a restart, continue the most recent session in that folder:
tmux new -s work -c ~/Developer/your-app 'grok -c'
```

Cursor's older standalone script (`curl https://cursor.com/install -fsS | bash`) also still installs `~/.local/bin/agent` and `~/.local/bin/cursor-agent` without `sudo`.

## Safety on a dedicated agent Mac

An agent running on a Mac can read and change everything owned by its macOS user: repositories, `~/.ssh`, `.env` files, and its own credential files (`~/.claude`, `~/.codex/auth.json`, `~/.cursor`). Keep the blast radius small:

- **Own standard user, no `sudo`.** Don't put an autonomous agent on your personal Mac account, and don't sign in to your personal Apple ID, iCloud, or iMessage on that Mac.
- **No production keys on disk.** Use a dedicated fine-grained GitHub token or deploy key scoped to the repos the agent works on, and keep production App Store signing keys and prod database secrets off the box.
- **Keep repos in `~/Developer`.** Avoid `~/Documents` and `~/Desktop`, which trigger macOS privacy dialogs that block headless SSH and LaunchAgent runs.
- **How to take access away fast:** revoke the agent's GitHub token or deploy key, revoke its API key (or run `claude auth logout` / `codex logout` / `grok logout`), remove its SSH public key from `~/.ssh/authorized_keys`, and revoke any App Store Connect API key in App Store Connect if you used one.

## Rented Macs by the month

If you don't have a spare Mac to leave on, here are five dedicated Mac mini hosts with their published monthly prices checked on their own pages on December 29, 2026.

| Host | Monthly price | Hardware | What stands out |
| --- | --- | --- | --- |
| [MacMiniForRent](https://macminiforrent.com/pricing) (Istanbul) | US$79.51 (10% off US$88.34) | M6, 16 GB, 256 GB | Lowest published M6 monthly rate, public IP, SSH + VNC; you install Xcode yourself, no refund if you leave early |
| [My Remote Mac](https://myremotemac.com/pricing) (France) | US$85 (M4) / US$149 (M6) | M4 or M6, 16 GB | Full root/admin access, low M4 entry price, 1 month free on annual plans; no refund on early monthly cancellation |
| [OakHost](https://www.oakhost.com/mac-mini-hosting) (Germany) | €115 + VAT (M4, 512 GB) / €120 + VAT (M6, 256 GB) | M4 or M6, 16 GB | Hardware KVM remote management, external firewall, 14-day money-back guarantee on first monthly order; often out of stock |
| **[Roomier](https://roomier.dev/mac/order?for=month)** (Calgary, us) | **US$139/month** (also US$15/day, US$59/week) | M6, 12 cores, 16 GB, 245 GB disk (130 GB free), macOS 27 | Leave any day and pay only for the days you had it, Xcode 27.3 and iOS Simulator already on it, no ID check, browser desktop + SSH, and `npx -y roomier up` builds and opens your app in the iPhone simulator from Windows or Linux. Standard user by default (no `sudo`); administrator rights available at the same price if you say so when ordering, with less memory |
| [MacRun](https://macrun.dev/rent-a-mac-mini) (New Jersey) | US$139 (builds) / [US$169](https://macrun.dev/agents) (agent Mac) | M6, 16 GB | Full `sudo` on the full 16 GB, browser desktop, Xcode installed, 3-day refund window; the US$169 agent plan comes with Claude Code and Codex preinstalled |

We're [Roomier](https://roomier.dev/mac/order?for=month), and we rent out Macs (Meridian 15 Ltd., Calgary, Canada; hello@roomier.dev). Everything in this repository runs on any Mac, whether you own it or rent it elsewhere.

## Verification

Every push runs [.github/workflows/verify.yml](.github/workflows/verify.yml) on a standard `macos-26` GitHub Actions runner (free in public repositories) and lints all scripts with `shellcheck -S warning` on `ubuntu-latest`.

- **Tested locally (December 29, 2026):** `bash -n`, `./test/dry-run.sh`, `./setup.sh --dry-run`, and `./check.sh --allow-no-session` on macOS 27.0.1 (Apple silicon, Xcode 27.3).
- **Not yet run on GitHub Actions:** waiting for the first push to verify the live `macos-26` and `shellcheck` logs.

---

[MIT License](LICENSE). Not affiliated with Apple, Anthropic, OpenAI, Anysphere, xAI, or GitHub. Mac, macOS, Xcode, and iPhone are trademarks of Apple Inc.
