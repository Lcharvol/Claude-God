<p align="center">
  <img src="https://img.shields.io/github/v/release/Lcharvol/Claude-God?style=flat-square&color=8b6cf6&label=latest" alt="Release">
  <img src="https://img.shields.io/badge/macOS-13%2B-black?style=flat-square" alt="macOS 13+">
  <img src="https://img.shields.io/badge/Swift-5.9-F05138?style=flat-square" alt="Swift 5.9">
  <img src="https://img.shields.io/github/license/Lcharvol/Claude-God?style=flat-square&color=34d399" alt="MIT License">
  <a href="https://github.com/Lcharvol/Claude-God/actions/workflows/ci.yml"><img src="https://img.shields.io/github/actions/workflow/status/Lcharvol/Claude-God/ci.yml?style=flat-square&label=CI" alt="CI"></a>
</p>

<p align="center">
  <img src="assets/logo.png" width="128" height="128" alt="Claude God logo — three usage rings">
</p>

<h1 align="center">
  Claude God
</h1>

<p align="center">
  <strong>Monitor your Claude AI usage from the macOS menu bar.</strong><br>
  Real-time quotas, cost analytics, burn rate prediction, project breakdown.<br>
  Free, open source, zero dependencies.
</p>

<p align="center">
  <img src="assets/screenshot-usage.png" width="320" alt="Usage — session ring, burn-rate hint and per-model limits">
  &nbsp;&nbsp;
  <img src="assets/screenshot-analytics.png" width="320" alt="Analytics — 30-day spend, trend, models and projects">
</p>
<p align="center">
  <img src="assets/screenshot-timeline.png" width="320" alt="Timeline — the day's sessions on a 24-hour strip with topics and costs">
  &nbsp;&nbsp;
  <img src="assets/screenshot-roi.png" width="320" alt="ROI — cost per assisted commit, commits per day and projects">
</p>
<p align="center">
  <img src="assets/screenshot-extensions-discover.png" width="320" alt="Extensions — discover and install plugins">
  &nbsp;&nbsp;
  <img src="assets/screenshot-extensions-installed.png" width="320" alt="Extensions — manage installed plugins">
</p>

<p align="center">
  <a href="https://github.com/Lcharvol/Claude-God/releases/latest/download/ClaudeGod.dmg"><strong>Download .dmg</strong></a> &nbsp;&middot;&nbsp;
  <a href="https://claudegod.app">Website</a> &nbsp;&middot;&nbsp;
  <a href="https://github.com/Lcharvol/Claude-God/releases">Changelog</a>
</p>

---

## Features

| | Feature | Description |
|---|---|---|
| **Quotas** | Session ring | The 5-hour session as a big ring, weekly, Opus & Sonnet limits as grouped rows |
| | Dynamic icon | Menu bar icon and text turn green/orange/red based on worst quota (toggle in Settings) |
| | Live countdown | Real-time timer showing when quotas reset |
| | Burn rate | Predicts when you'll hit the limit based on current velocity |
| | Model advisor | Smart tips when quota imbalance is detected |
| **Analytics** | Cost tracking | Daily, weekly, monthly cost breakdown from JSONL session files |
| | Project breakdown | Per-project cost and session count |
| | Session history | Recent conversations with topic, duration, cost, model |
| | Sparkline chart | Interactive usage trend (7/14/30 days) with hover tooltips |
| | Model breakdown | Per-model cost and token usage with totals |
| | Daily budget | Set a $/day target with progress tracking |
| | Day timeline | Each day's sessions on a 24-hour strip, with topic, duration, cost and model |
| | ROI | Cost per assisted commit and per changed line, per project and per model |
| | Export CSV | Save daily cost & token data as CSV |
| | Copy stats | One-click copy of formatted stats to clipboard |
| **Live** | Active session | Detects when Claude Code is running (green dot) |
| | Auto-credentials | File watcher auto-detects `claude login` |
| | Reset notification | Get notified when quotas reset |
| **Settings** | Auto-refresh | Configurable interval (1, 2, 5, 10 min) |
| | Menu bar modes | Icon, Rings, Session %, Timer, All quotas, Session + Week |
| | Compact mode | Minimal UI showing just percentages |
| | Notifications | Alert when usage exceeds configurable threshold |
| | Launch at login | Start automatically with macOS |
| **Providers** | ChatGPT & Gemini | Limits, analytics, timeline and ROI for the Codex and Gemini CLIs, next to Claude |
| **API** | Spend per API key | Today / 7d / 30d spend, daily chart and per-key breakdown for Anthropic and OpenAI, via an Admin key |
| **Extensions** | Plugin marketplace | Browse, search, and install Claude Code plugins directly from the app |
| | Category filter | Filter plugins by category (Development, Productivity, Database, etc.) |
| | Install counts | See plugin popularity with download stats |
| | Manage plugins | Toggle enabled/disabled, uninstall, check for updates |
| | Plugin UI | Installed plugins with custom UI (e.g. claude-mem) open inline detail views |
| **Design** | Icon rail | Tabs, refresh, settings and quit in a left rail (⌘1–⌘6, ⌘R) |
| | One number per tab | Each tab leads with the figure that matters, details grouped below |
| | Dark & Light | Adapts to system appearance automatically |
| | Accessibility | VoiceOver labels on all interactive elements |

> **No API key needed.** Uses your existing `claude login` credentials. Works with Pro & Max plans. Completely free.

---

## Quick Start

### Homebrew (recommended)

```bash
brew tap lcharvol/tap
brew install --cask claude-god
```

### Manual

```bash
# 1. Download & install
open https://github.com/Lcharvol/Claude-God/releases/latest/download/ClaudeGod.dmg

# 2. Allow unsigned app (required once)
xattr -cr /Applications/Claude\ God.app
```

### Then

```bash
# Make sure you're logged in
claude login

# Launch — a "C" icon appears in the menu bar, press ⌥⌘C to toggle
open /Applications/Claude\ God.app
```

---

## How It Works

**Quotas** — The app reads your OAuth credentials from `claude login` (Keychain or `~/.claude/.credentials.json`) and calls:

```
GET https://api.anthropic.com/api/oauth/usage
Authorization: Bearer <oauth_token>
anthropic-beta: oauth-2025-04-20
```

Returns utilization for each quota window (`five_hour`, `seven_day`, `seven_day_sonnet`, `seven_day_opus`). Tokens are refreshed automatically.

**Cost Analytics** — Parses all `~/.claude/projects/**/*.jsonl` session files to calculate costs per model using Anthropic's published pricing.

---

## Build from Source

```bash
git clone https://github.com/Lcharvol/Claude-God.git
cd Claude-God
brew install xcodegen    # one time
make build               # or: make open (Xcode)
```

See [`Makefile`](Makefile) for all commands: `build`, `run`, `dmg`, `clean`.

## Project Structure

```
Sources/
├── ClaudeUsageApp.swift     # Entry point, MenuBarExtra
├── UsageManager.swift       # OAuth, auto-refresh, notifications, budget, active session
├── AuthManager.swift        # Credential loading, token refresh, file watcher
├── UpdateChecker.swift      # GitHub releases auto-update
├── HotkeyManager.swift      # Global ⌥⌘C hotkey (Carbon API)
├── AppShortcuts.swift       # Shortcuts.app intents (Get Usage, Get Cost, Refresh)
├── MenuBarView.swift        # UI: cards, stats, settings, heatmap, shadcn components
├── SessionAnalyzer.swift    # JSONL parser, cost calculator, efficiency metrics
└── Assets.xcassets/         # App icon
Widget/
└── ClaudeGodWidget.swift    # WidgetKit — desktop quota gauges
```

**Zero external dependencies.** Foundation + SwiftUI + Combine + Security + UserNotifications + ServiceManagement.

## Releasing

```bash
git tag v2.8.0 && git push origin v2.8.0
# GitHub Actions builds the .dmg automatically
```

## Changelog

### v2.31.4
- **Fixed**: ChatGPT costs now use OpenAI's current price for each model, including the higher rate for requests over 272K input tokens — costs shown for past days change too [#72](https://github.com/Lcharvol/Claude-God/pull/72)

### v2.31.3
- **Fixed**: The percentage and reset time in the usage ring no longer wrap or get cut off near the limit or at large text sizes [#71](https://github.com/Lcharvol/Claude-God/pull/71)

### v2.31.2
- **Fixed**: Claude Code costs now use each model version's current API price, and 1-hour cache writes their own rate — costs shown for past days change too [#70](https://github.com/Lcharvol/Claude-God/pull/70)

### v2.31.1
- **Fixed**: The desktop widget showed "Please adopt containerBackground API" instead of its content [#68](https://github.com/Lcharvol/Claude-God/pull/68)

### v2.31.0
- **Changed**: New look for the popover and the widget — black canvas, warm ink, hairlines and light numbers, matching the redesigned website [#66](https://github.com/Lcharvol/Claude-God/pull/66)
- **Changed**: New three-ring logo for the app icon, widget and site [#67](https://github.com/Lcharvol/Claude-God/pull/67)

### v2.30.1
- **Fixed**: Codex calls run through Amazon Bedrock, Azure or another vendor are no longer counted as ChatGPT plan usage; they're listed under "Billed elsewhere" [#65](https://github.com/Lcharvol/Claude-God/pull/65)

### v2.30.0
- **Added**: ChatGPT (Codex CLI) and Gemini (Gemini CLI) subscriptions next to Claude — limits, analytics, timeline, ROI and the widget all switch between providers, and the app works without a Claude account [#64](https://github.com/Lcharvol/Claude-God/pull/64)
- **Added**: API spend per OpenAI API key, with an OpenAI Admin key [#64](https://github.com/Lcharvol/Claude-God/pull/64)

### v2.29.1
- **Fixed**: Plugins no longer read "0 installs" when Claude Code hasn't cached install counts, and the ROI "Lines changed" tile groups digits ([#63](https://github.com/Lcharvol/Claude-God/pull/63))

### v2.29.0
- **Changed**: Redesigned popover — a left icon rail replaces the text tabs, and each tab leads with one big number (session ring, 30-day spend, day spend, cost per commit, API spend) above grouped rows. Settings are regrouped into seven sections ([#62](https://github.com/Lcharvol/Claude-God/pull/62))
- **Changed**: The popover uses the accent color while usage is healthy and orange/red only when it needs attention; the menu bar ring keeps green/orange/red ([#62](https://github.com/Lcharvol/Claude-God/pull/62))
- **Fixed**: Uninstalling a plugin now asks for confirmation ([#62](https://github.com/Lcharvol/Claude-God/pull/62))

### v2.28.1
- **Fixed**: The "Update available" banner now shows up without relaunching — the app re-checks for releases every 6 hours and when the popover opens ([#61](https://github.com/Lcharvol/Claude-God/pull/61))

### v2.28.0
- **Added**: API tab — spend per Anthropic API key (today / 7 days / 30 days, daily chart, per-key breakdown) from the Admin API, with an Admin key stored in the Keychain and an in-app setup guide ([#58](https://github.com/Lcharvol/Claude-God/pull/58))
- **Fixed**: The desktop widget never showed up in the widget gallery; it is now sandboxed and signed so macOS registers it ([#59](https://github.com/Lcharvol/Claude-God/pull/59), fixes [#52](https://github.com/Lcharvol/Claude-God/issues/52))
- **Fixed**: The ROI tab was empty for sessions run in git worktrees; sessions now map to their main repository and commits on worktree branches are counted ([#60](https://github.com/Lcharvol/Claude-God/pull/60))

### v2.27.1
- **Fixed**: OAuth tokens were stored in plaintext in the app's on-disk URL cache, and refreshed credentials were visible in `ps`. Requests now skip the URL cache, leftover cache files are purged at launch, and Keychain writes go through stdin ([#57](https://github.com/Lcharvol/Claude-God/pull/57), fixes [#55](https://github.com/Lcharvol/Claude-God/issues/55))
- **Fixed**: Local costs were roughly doubled, because Claude Code repeats a response's `usage` on every content-block line. Each response is now counted once, so costs after upgrading are about half of what earlier versions showed ([#53](https://github.com/Lcharvol/Claude-God/pull/53), thanks @ecoffey)
- **Fixed**: The monthly forecast now adds the trailing 7-day pace over the remaining time to actual month-to-date spend, instead of extrapolating the month-to-date average ([#53](https://github.com/Lcharvol/Claude-God/pull/53))
- **Fixed**: While rate limited, existing data stays visible (including Extra Usage–only accounts) and the retry backoff actually grows ([#53](https://github.com/Lcharvol/Claude-God/pull/53))
- **Fixed**: The ROI tab showed "No data yet" for repos outside a `Projects` folder; sessions and commits are now matched by git root ([#56](https://github.com/Lcharvol/Claude-God/pull/56), fixes [#54](https://github.com/Lcharvol/Claude-God/issues/54))

### v2.27.0
- **Added**: Burndown chart on the Extra Usage card — month-to-date spend against an even pace toward the monthly limit, green under pace and red over, with a "Pace today" delta. History is built from one local snapshot per day ([#50](https://github.com/Lcharvol/Claude-God/pull/50), thanks @ecoffey)

### v2.26.0
- **Changed**: New app icon — a spiral of concentric rings replaces the "C", echoing the menu bar usage rings; the landing page favicons and header logo use the same artwork ([#51](https://github.com/Lcharvol/Claude-God/pull/51))

### v2.25.6
- **Fixed**: Recurring "`security` wants to access key" password dialogs after every self-refresh — writing the rotated tokens back with `SecItemUpdate` re-stamped the Keychain item's partition list with the app's own cdhash, locking out the `/usr/bin/security` reads that follow (ours and Claude Code's), and blocked `security` processes piled up behind the dialog. Tokens are now written with `security add-generic-password -U` on the exact (service, account) the credentials were read from, so the item stays in the `apple-tool:` partition, and at most one `security` read is ever pending ([#48](https://github.com/Lcharvol/Claude-God/issues/48), thanks @RemiDev-cell)

### v2.25.5
- **Fixed**: The Accounts section toggled a green dot and nothing else — every row resolved the same credentials, because `switchAccount()` always fell back to the default Keychain entry (or a prefix scan that picked whichever token was freshest), "Add" registered one hardcoded path for every row, and analytics were pinned to `~/.claude/projects`. A new `ActiveAccount` context derives the credentials file, Keychain service and `projects/` dir from the selected account's `CLAUDE_CONFIG_DIR`, and "Add" now asks for that directory ([#47](https://github.com/Lcharvol/Claude-God/pull/47), thanks @ValeriiMedvezhonkov)
- **Fixed**: A switch that found no credentials kept the previous account signed in, so the new row showed the old account's quota. The switch now clears the token and the remembered Keychain coordinates first — a refresh could otherwise write one account's token into another's item — and says so when nothing resolves
- **Fixed**: Timeline and costs lagged a switch by up to two minutes, sitting behind the 120-second staleness window that only lifts on popover open. Both scans are forced on switch and tagged with the account they read
- **Fixed**: Choosing `~/.claude` in the picker created a row that could never authenticate — it was hashed into a suffixed Keychain service while the default login lives in the un-suffixed one. It now resolves to the default account
- **Fixed**: Removing an account above the active one shifted the selection onto a different account without reloading it

### v2.25.4
- **Fixed**: The app got permanently stuck once you stopped running `claude` in a terminal — v2.25.1 made it a pure credential reader, counting on the CLI to keep refreshing the shared Keychain entry, which the Claude desktop app never touches. The token expired, nothing revived it, and the popover showed "Rate limited" over a `401 token has expired`. `recoverSession()` now reloads disk/Keychain first and only spends the shared refresh token once the access token has been dead 12h — long enough that no running CLI can still hold it, so [#40](https://github.com/Lcharvol/Claude-God/issues/40) stays fixed ([#46](https://github.com/Lcharvol/Claude-God/pull/46))
- **Fixed**: An expired session was reported as "Rate limited — retrying in 30s", sending users to wait out a limit they never hit. A 429 on a known-expired token now triggers recovery, then says "Session expired" with the Sign In button
- **Fixed**: Refreshed tokens are written back with `SecItemUpdate` on the exact entry they were read from. The old `security add-generic-password -U -a ""` write could not target Claude Code's account-less item and created a shadow entry beside it

### v2.25.3
- **Fixed**: Menu bar never turned green — `menuBarIconColor` returned `.primary` under 50% usage, so only orange (≥ 50%) and red (≥ 80%) were ever tinted and the green state the README advertised didn't exist. The menu bar *text* was also never colored in any mode, so even at 85% a red icon sat next to a plain white `85% · 2h31m`. Icon and text now share one tint driven by the worst quota ([#44](https://github.com/Lcharvol/Claude-God/issues/44), thanks @egorovartem-alt)
- **Added**: "Color by usage level" toggle in Settings → Menu bar (default on) — the removed `.primary` fallback was a deliberate contrast choice for light menu bars, so monochrome stays available

### v2.25.2
- **Fixed**: Usage tab was blank for enterprise accounts with a dollar budget but no token quotas — the tab gated rendering solely on `!quotas.isEmpty`, so these accounts hit the "Click Refresh" empty state instead of their Extra Usage card. The menu bar, rings and alerts already handled this via `allNotifiableQuotas`; the tab was the last surface still keyed on raw `quotas` ([#42](https://github.com/Lcharvol/Claude-God/pull/42), thanks @ecoffey)
- **Fixed**: Compact mode never rendered extra usage at all, so the same accounts would have seen an almost-empty panel. It now shows an Extra Usage line — percentage bar when a monthly limit exists, On/Off badge otherwise

### v2.25.1
- **Fixed**: Daily forced `claude /login` — Claude God's background token-health timer + a `refreshInternal` fallback were consuming Claude Code's single-use OAuth refresh token, invalidating the CLI's in-memory copy every ~24h. Removed both paths and deleted `selfRefreshToken`/`persistRefreshedCredentials` from `AuthManager` so no future path can regress this. Claude God now only reads credentials; when its token expires it reloads from disk/Keychain (picking up any refresh Claude Code did itself) and otherwise surfaces "Session expired — run `claude auth login`" ([#40](https://github.com/Lcharvol/Claude-God/issues/40), thanks @RobinMobers97)

### v2.25.0
- **Added**: JSON usage export — opt-in toggle writes a full snapshot to `~/.claude-god/usage.json` after every refresh, so tmux/i3blocks/dashboards can read live Claude usage without hitting the OAuth API themselves
- **Added**: Claude Code statusline integration — one-click install a helper script that prints `session · weekly · today` colored inside every Claude Code prompt via the `statusLine` setting
- **Added**: Notarized release pipeline — the CI transparently upgrades from ad-hoc to Developer ID signing + Apple notarization + stapling as soon as the six Apple secrets are configured on the repo; users then no longer need to run `xattr -cr` after install ([setup guide](docs/NOTARIZATION.md))

### v2.24.3
- **Fixed**: Transparent phantom window when changing text size — `WindowTopAnchor` only resized the `NSPanel`'s height, so SwiftUI's content resize on textScale change left an empty backing halo (or overflowed the window). Anchor now resizes width too and keeps the top-right corner fixed so the popover stays anchored under its status item

### v2.24.2
- **Fixed**: "Sign In" button in Settings appeared to do nothing on a fresh install — clicking it flashed "Signing in..." briefly then silently reverted. The error message ("Claude CLI not found — install with `npm i -g @anthropic-ai/claude-code`") was set correctly but was only rendered in the Usage-tab error banner, which fresh-install users never see (they're routed straight to Settings by the `!isAuthenticated` gate). The Authentication card now displays the error under the Sign In button

### v2.24.1
- **Fixed**: Intel Mac support restored — the release DMG is now a universal binary (arm64 + x86_64). The GitHub Actions Apple Silicon runner was producing arm64-only builds that Intel users couldn't launch; added `ARCHS="arm64 x86_64"` + `ONLY_ACTIVE_ARCH=NO` to the workflow, no source changes needed ([#34](https://github.com/Lcharvol/Claude-God/issues/34), thanks @kelvincht)

### v2.24.0
- **Added**: Adjustable popover text size (S / M / L / XL) — new preset picker in Settings resizes every font in the popover via a `textScale` environment value + `.shFont(...)` view modifier (no `.scaleEffect` blur). Popover width scales with the multiplier so bigger type doesn't wrap. Menu bar untouched; default `M` (1.0) leaves existing users unchanged ([#33](https://github.com/Lcharvol/Claude-God/issues/33), [#39](https://github.com/Lcharvol/Claude-God/pull/39), thanks @nairdaleo)
- **Added**: Model-scoped weekly quotas surfaced in the usage list — `weekly_scoped` entries from the OAuth `limits` array (currently the **Fable** weekly quota on Max+) now render as `"Weekly (<name>)"` alongside the existing "Weekly (all)" row, and downstream code (notifications, alert rules, rings, widget) picks them up generically ([#36](https://github.com/Lcharvol/Claude-God/pull/36), thanks @pieropalevsky)
- **Fixed**: Permanent "Session expired" that no sign-in could clear — two combined bugs: credential loaders returned `~/.claude/.credentials.json` without checking expiry (pinning the app to a dead token while a valid one sat in the Keychain), and the embedded `claude auth login` PTY had no stdin write path so the "paste your authorization code" prompt was unanswerable. Both entry points now delegate to a single `resolveCredentials` that picks whichever source has the latest `expiresAt`, and `TerminalSession.send(_:)` adds a line-buffered write to the PTY master with a monospaced input row in the sign-in view ([#37](https://github.com/Lcharvol/Claude-God/issues/37), [#38](https://github.com/Lcharvol/Claude-God/pull/38))

### v2.23.4
- **Fixed**: Repeated "Claude God wants to use your confidential information stored in `Claude Code-credentials-XXXXXXXX`" prompt — newer Claude Code versions write credentials under suffixed service names, and the per-entry data fetch in `loadBestKeychainEntryWithPrefix` used `SecItemCopyMatching + kSecReturnData`, which prompts on every read. The fetch now reuses the existing `security find-generic-password` helper with the exact service name discovered from the non-prompting list query, so the dialog loop disappears ([#30](https://github.com/Lcharvol/Claude-God/issues/30), [#31](https://github.com/Lcharvol/Claude-God/pull/31), thanks @nairdaleo)

### v2.23.3
- **Fixed**: No more "Claude God wants to access the keychain" prompt for the common case — v2.23.2's fallback hit the Security framework API directly (which prompts the first time an ad-hoc-signed app reads an item it didn't create). Now tries `security find-generic-password -a $USER` as a second non-prompting fast path before the API; the scan only runs for unusual multi-account layouts

### v2.23.2
- **Fixed**: PR #27 Keychain fallback actually works now — the scan called `SecItemCopyMatching` with an attribute combination (`kSecReturnAttributes + kSecReturnData + kSecMatchLimitAll`) that returns `errSecParam (-50)` on the legacy login keychain, so it bailed out before reading anything. Now lists refs+attributes first, then fetches each item's data with a per-item query, so users with multiple `Claude Code-credentials` entries (Claude Code stores `account=unknown` next to `account=<user>`) finally connect

### v2.23.1
- **Fixed**: Embedded `claude auth login` no longer crashes the app — PTY slave FD was being closed twice (after the first close, the OS reused that FD slot for a guarded keychain socket, then the handle's dealloc triggered `EXC_GUARD`); slave handle now uses `closeOnDealloc: false` ([#26](https://github.com/Lcharvol/Claude-God/issues/26), [#27](https://github.com/Lcharvol/Claude-God/pull/27), thanks @nairdaleo)
- **Fixed**: Credentials detected when only per-project Keychain entries exist — newer Claude Code writes suffixed entries (`Claude Code-credentials/path/...`) and may leave the base entry stale, so signed-in users appeared "Not connected"; `AuthManager` now scans all `Claude Code-credentials*` items as a fallback
- **Fixed**: Popover only grows downward when resizing — new `WindowTopAnchor` pins the top edge to the status bar item in Release/Homebrew builds (was resizing from the center)

### v2.23.0
- **New**: Extra Usage (dollar budget) is now a first-class quota across the app — surfaced as a % in every menu bar mode (including `E X%` in "All" mode), selectable as a ring in Icon+ Rings, drives icon warning/critical colors, and fires standard + custom usage alerts. The popover's Extra Usage card gains a color-coded progress bar when a monthly limit is set ([#25](https://github.com/Lcharvol/Claude-God/pull/25), thanks @ecoffey)

### v2.22.2
- **Changed**: Peak hours window updated to Mon–Fri 5am–11am PT to match Anthropic's actual throttling band for 5-hour session limits (was 7am–5pm PT) ([#24](https://github.com/Lcharvol/Claude-God/pull/24), thanks @pieropalevsky)
- **Refactored**: Tooltips derive from a single `peakHoursDescription` source-of-truth so future policy changes touch one constant instead of three sites

### v2.22.1
- **Fixed**: OAuth token self-refresh — now sends `application/x-www-form-urlencoded` per RFC 6749, ending the HTTP 400 loop on silent refresh ([#21](https://github.com/Lcharvol/Claude-God/issues/21), [#22](https://github.com/Lcharvol/Claude-God/pull/22))
- **Fixed**: `claude` binary resolution — falls back to `$SHELL -l -c "which claude"` so nvm / fnm / volta / pnpm installs are found
- **Fixed**: Auto-recovery after manual `claude auth login` — 10s background poller picks up Keychain-only credential writes without needing Sign In

### v2.22.0
- **New**: Rings menu bar mode — Apple Watch-style concentric activity rings for up to 3 quotas, configurable picker + live preview, optional Timer ring ([#20](https://github.com/Lcharvol/Claude-God/pull/20))

### v2.21.1
- **Fixed**: Drastic energy savings — App Nap re-enabled, adaptive countdown, slower active-session polling, JSONL scan deferred to popover open ([#14](https://github.com/Lcharvol/Claude-God/issues/14))
- **Fixed**: Widget extension now registers — added missing `NSExtensionPointIdentifier` ([#13](https://github.com/Lcharvol/Claude-God/issues/13))
- **Fixed**: Resizable popover actually responds to drag — visible grip handle replaces the broken NSWindow wiring

### v2.21.0
- **New**: Session+Week menu bar mode — session %, reset countdown, and weekly % at a glance ([#15](https://github.com/Lcharvol/Claude-God/issues/15))
- **New**: Resizable window with persisted height
- **New**: Extra usage balance card + Claude Design quota row
- **New**: Sign In button + opt-in auto-reconnect when OAuth token expires
- **Fixed**: Usage tab flicker on expired token, long reset times shown as days/hours

### v2.20.4
- **Fixed**: Hardened refresh pipeline — every exit path clears loading state, credential reload timeouts, backoff counter auto-resets

### v2.20.3
- **Fixed**: Respect `Retry-After` header on 429, progressive backoff, token expiry pre-flight, Keychain fallback for credentials

### v2.20.2
- **Fixed**: App no longer gets stuck on "Rate limited" screen after `claude login` ([#5](https://github.com/Lcharvol/Claude-God/issues/5))
- **Fixed**: Credential changes now trigger auto-refresh even when an error is displayed

### v2.20.1
- **Fixed**: Refresh no longer gets stuck — cancellable fetches, stale response detection, centralized state reset
- **New**: Peak / off-peak indicator with countdown to transition

### v2.19.0
- **Perf**: JSONL parsing without Data→String roundtrip, SQLite 9→4 queries, widget skip unchanged, keychain off main thread

### v2.18.0
- **New**: GitHub, swift-lsp, code-review, code-simplifier, context7, playwright plugin detail views (9 total)
- **Fixed**: Menu bar icon contrast, font sizes +1pt, wider window

### v2.17.0
- **New**: Superpowers plugin UI — browse skills, view plans with progress, design specs
- **New**: Frontend Design plugin UI — design principles, aesthetic tones, anti-patterns, cookbook link

### v2.16.0
- **New**: Extensions tab with plugin marketplace — browse, install, and manage Claude Code plugins directly from the app
- **New**: Featured plugin cards for plugins with custom UI (claude-mem opens inline Memory panel)

### v2.15.0
- **Fixed**: Memory tab now reads correct claude-mem schema (`observations` table)
- **New**: Activity timeline, project summaries, Markdown export, delete observations, open files in Finder

### v2.14.0
- **New**: Memory tab — browse claude-mem persistent memories with search, project filter, and install guide

### v2.13.1
- **Fix**: OAuth token refresh no longer persists tokens — prevents daily 401 errors

### v2.13.0
- **Perf**: Single JSON decode per JSONL line, direct Data line splitting, single-pass file traversal, binary search for ROI matching

### v2.12.0
- **Improved**: Logging, error handling, forecasting, and exports

### v2.11.0
- **New**: ROI tab — correlates git commits with Claude sessions (cost/commit, per-project, per-model, 30-day trend)

### v2.10.0
- **New**: Updated model pricing, landing page SEO, download counter
- **Fix**: Project cost truncation, mobile layout, 429 handling

### v2.9.0
- **Fix**: Token refresh race condition, notification spam, reset timer, CSV export, duplicate alert rules

### v2.8.0
- **New**: Desktop widget, usage heatmap, live session cost, per-project budgets, Shortcuts.app, multi-account, custom alerts

[Full changelog →](CHANGELOG.md)

## License

[MIT](LICENSE)
