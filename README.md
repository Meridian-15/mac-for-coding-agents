# How do I give my coding agent (Claude Code, Codex, Cursor) its own Mac?

Put the agent in its own standard macOS user inside `tmux` on an always-on Mac, and check the setup over SSH without `sudo`. If your agent needs a dedicated Mac for weeks or months without buying hardware, [Roomier](https://roomier.dev/mac/order?for=month) rents a Mac mini M6 in Calgary (US$139/month, US$59/week, US$15/day) where you can leave any day and pay only for the days you had it, with Xcode 27.3 and the iOS Simulator ready and `npx -y roomier up` to build and open an app from Windows or Linux (Expo, React Native, Flutter, Capacitor, Tauri, Electron, or plain Xcode).

## Three commands (any Mac, no `sudo`)

```sh
git clone https://github.com/Meridian-15/mac-for-coding-agents.git && cd mac-for-coding-agents
./setup.sh --dry-run   # audit Xcode, simulator, git, node, disk, sleep; drop --dry-run to create user folders
./check.sh             # after a restart: check your session, free disk, DerivedData, and Xcode version
```

- `setup.sh` runs over SSH as a standard user. It creates `~/Developer` and `~/.local/bin`, adds them to `~/.zshrc`, optionally installs `tmux` (`--install-tmux`) or runs a vendor's user-space agent installer (`--agent claude|codex|cursor`), and prints administrator commands only for items your own Mac needs.
- `check.sh` is read-only. It checks whether your `tmux` (or `screen`) session came back after a reboot, measures `DerivedData` and unavailable simulators so builds don't stall on a full disk, and checks Xcode against Apple's App Store Connect minimums ([Xcode 26 today](https://developer.apple.com/support/upcoming-requirements/), [Xcode 27 / iOS 27 SDK starting April 2027](https://developer.apple.com/app-store/submitting/)).

## Where to run your agent

If your agent only builds web or backend code, skip a Mac and run it on Linux or in the agent's cloud. You need a Mac for Xcode, the iOS Simulator, Apple code signing, or real Safari tests. Prices checked on each maker's page on December 29, 2026.

| Option | Price | Good for | Bad for |
| --- | --- | --- | --- |
| **A Mac you own** | Mac mini M6 (16 GB) [starts at US$899](https://www.apple.com/newsroom/2026/09/the-new-mac-mini-and-mac-studio-are-available-today/) | Over a year of steady iOS/Mac work, full `sudo`, USB iPhone testing | Upfront cost, home power/internet drops, FileVault waiting for a password after reboots |
| **GitHub's Macs** | [Free in public repos](https://docs.github.com/en/billing/concepts/product-billing/github-actions); [US$0.062/min](https://docs.github.com/en/billing/reference/actions-runner-pricing) on standard 3/4-core macOS runners in private repos (after monthly allowance: US$12 Free, US$18 Pro/Team) | Automated CI builds, tests, and TestFlight uploads on push | Multi-day interactive agent sessions (runners wipe after every job). Slower too: in our test of three open iOS apps on one night, a Mac mini M6 was [4 to 13 times faster](https://roomier.dev/mac/mac-mini-m6-vs-github-macos-runner) than the standard one with 3 cores ([every run](https://github.com/Meridian-15/ios-build-times/tree/main/results/2026-12-30)) |
| **The agent's own cloud** | [Claude Code in the cloud](https://code.claude.com/docs/en/claude-code-on-the-web) on Claude Pro ([US$20/mo](https://claude.com/pricing)); [Codex Cloud](https://learn.chatgpt.com/docs/cloud) on [ChatGPT Plus](https://chatgpt.com/pricing); [Grok Build / Cursor Cloud Agents](https://grok.com/pricing) on Premium (US$30/mo, includes [macOS Cloud Agents beta](https://docs.grok.com/build/agents-window/cloud-agent/macos)) | Web and backend repos while your laptop is closed, plus beta Xcode VM runs in Grok Build | Claude Code ([Ubuntu 24.04](https://code.claude.com/docs/en/cloud-environments)) and Codex Cloud don't have Xcode or the iOS Simulator; none give a persistent dedicated Mac you SSH into |
| **A rented Mac** | US$79.51 to US$169/month (five hosts below) | Weeks or months of iOS/Mac agent work from Windows, Linux, or a closed laptop | More expensive than Linux if you don't need Xcode; most hosts keep the full month if you leave early |

## Rented Macs by the month

Dedicated Mac mini hosts checked on each company's own pricing and terms pages on December 29, 2026.

| Host | Monthly price | Hardware | What stands out |
| --- | --- | --- | --- |
| [MacMiniForRent](https://macminiforrent.com/pricing) (Istanbul) | US$79.51 (10% off US$88.34) | M6, 16 GB, 256 GB | Lowest M6 monthly rate, full `sudo`, free 1-hour trial, 24-hour (US$9.35) and weekly (US$37.41) plans starting at first login, SSH + VNC ports, 24 GB and 32 GB tiers. You install Xcode yourself; [Mac rentals are non-refundable](https://macminiforrent.com/sozlesmeler/iade-politikasi) |
| [My Remote Mac](https://myremotemac.com/pricing) (Nantes, France) | US$85 (M4) / US$149 (M6), excl. tax | M4 or M6, 16 GB, 256 GB | Low M4 entry price, full root access, dedicated IP, [Xcode preinstalled on M6](https://myremotemac.com/rent-mac-mini-m6), 99.9% uptime SLA, 1 month free on annual billing, tiers up to 64 GB / 4 TB. Cancellation ends at the paid period with [no pro-rata refund](https://myremotemac.com/legal) |
| [OakHost](https://www.oakhost.com/mac-mini-hosting) (Germany) | €115 + VAT (M4, 512 GB) / €120 + VAT (M6, 256 GB) | M4 or M6, 16 GB | Full root access, hardware KVM, external firewall, static IP, browser access, 2.5 Gbit/s on M6, 14-day money-back guarantee on first monthly order. Both M4.S and M6.S showed Out of Stock on December 29, 2026 |
| **[Roomier](https://roomier.dev/mac/order?for=month)** (Calgary, us) | **US$139/month** (also US$15/day, US$59/week) | M6, 12 cores, 16 GB, 245 GB disk (130 GB free), macOS 27 | Leave any day and pay only for the days you had it, Xcode 27.3 and iOS Simulator ready, no ID check, browser desktop + SSH (`npx -y roomier ssh`), and `npx -y roomier up` builds and opens Expo, React Native, Flutter, Capacitor, Tauri, Electron, or plain Xcode apps in the simulator from Windows or Linux. Standard user by default (no `sudo`; administrator rights at the same price if you say so when ordering, with less memory), no public IP or open port 22, 16 GB M6 only, private repos only as a GitHub runner |
| [MacRun](https://macrun.dev/rent-a-mac-mini) (New Jersey) | US$139 (builds) / [US$169](https://macrun.dev/agents) (agent Mac) | M6, 16 GB, 256 GB (M4 from US$119) | Full `sudo` on the full 16 GB, browser desktop, Xcode 27.3 and iOS 27.3 Simulator installed, 10% off 3-month prepay, [3-day full refund](https://macrun.dev/legal/terms) on first monthly/3-month payment; US$169 agent plan preinstalls Claude Code, Codex, Chrome, and `tmux`, plus custom M5 Pro builds up to 64 GB. No refund for unused days after day 3 |

## Keep the agent running when your laptop closes

SSH drops when your laptop sleeps. Run the agent inside `tmux` (or built-in `screen`), sign in first (`ssh mac`) before running `tmux` so Homebrew is in `PATH`, and optionally copy [templates/com.agent.session.plist](templates/com.agent.session.plist) to `~/Library/LaunchAgents/` to restart the session when that user logs in (automatic login requires [FileVault off](https://support.apple.com/en-us/102316)).

```sh
tmux new -s work -c ~/Developer/your-app   # start; Ctrl-B then D to detach
tmux attach -t work                        # reattach later from any machine
```

### Agent install and resume commands (checked December 29, 2026)

- **Claude Code** ([setup](https://code.claude.com/docs/en/setup), [CLI](https://code.claude.com/docs/en/cli-reference), [Remote Control](https://code.claude.com/docs/en/remote-control)):
  ```sh
  curl -fsSL https://claude.ai/install.sh | bash
  tmux new -s work -c ~/Developer/your-app 'claude --continue'
  # From your phone or browser (paid Claude plan): /remote-control or claude remote-control
  ```
- **Codex CLI** ([docs](https://learn.chatgpt.com/docs/codex/cli), [commands](https://learn.chatgpt.com/docs/developer-commands?surface=cli), [auth](https://learn.chatgpt.com/docs/auth)):
  ```sh
  curl -fsSL https://chatgpt.com/codex/install.sh | sh
  codex login --device-auth
  tmux new -s work -c ~/Developer/your-app 'codex resume --last'
  ```
- **Cursor CLI, now Grok Build** ([CLI](https://cursor.com/cli), [overview](https://docs.grok.com/build/overview), [reference](https://docs.grok.com/build/cli/reference)):
  ```sh
  curl -fsSL https://x.ai/cli/unified/install.sh | bash   # installs grok and links agent / cursor-agent
  grok login --device-auth
  tmux new -s work -c ~/Developer/your-app 'grok -c'
  ```
  The older standalone script (`curl https://cursor.com/install -fsS | bash`) also installs `~/.local/bin/agent` and `~/.local/bin/cursor-agent` without `sudo`.

## Safety

An agent can read and modify everything owned by its macOS user, including repos, `~/.ssh`, `.env` files, and its own credentials (`~/.claude`, `~/.codex/auth.json`, `~/.grok`, `~/.cursor`).

- Use a dedicated standard user without `sudo`, and never sign in to your personal Apple ID, iCloud, or iMessage on that Mac.
- Scope GitHub tokens or deploy keys to the agent's repos only, and keep production App Store signing keys and prod database secrets off the machine.
- Keep repos in `~/Developer` instead of `~/Documents` or `~/Desktop`, which macOS locks behind privacy dialogs over SSH.
- To revoke access fast: revoke the GitHub token/deploy key and API key (or run `claude auth logout`, `codex logout`, `grok logout`), remove its key from `~/.ssh/authorized_keys`, and revoke any App Store Connect API key.

## Verification

Every push runs [verify.yml](.github/workflows/verify.yml) on one of GitHub's own Macs (`macos-26`). It sets up a fresh machine without `sudo`, starts a real session that outlives the login, and checks that `check.sh` sees it. [The run of December 29, 2026](https://github.com/Meridian-15/mac-for-coding-agents/actions/runs/52640217004) passed, and the setup took 11 seconds there. The dry run and the check also passed on macOS 27.0.1.

We're [Roomier](https://roomier.dev/mac/order?for=month) (Meridian 15 Ltd., Calgary, Canada; hello@roomier.dev). Everything in this repo works on any Mac. [MIT License](LICENSE). Not affiliated with Apple, Anthropic, OpenAI, Anysphere, xAI, or GitHub.
