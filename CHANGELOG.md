# Changelog

All notable changes to this project will be documented in this file.

## [2.31.4] - 2026-12-30

### Fixed
- **ChatGPT costs used outdated prices for recent models** — every model newer than GPT-5.2 was priced like GPT-5, and o4-mini and o3-mini like GPT-5 mini. The API-equivalent cost of Codex sessions now uses OpenAI's current price for each model, including the higher rate for requests over 272K input tokens on the models that have one. Costs shown for past days change too [#72](https://github.com/Lcharvol/Claude-God/pull/72)

## [2.31.3] - 2026-12-25

### Fixed
- **Text in the usage ring wrapped or was cut off** — between 95% and 99.4%, a number like "99.0%" took two lines and pushed the reset time onto the ring. At the L and XL text sizes, "100%" was cut to "100…" or "10…" and the reset time wrapped. The percentage, label and reset time now each stay on one line, for Claude, ChatGPT and Gemini [#71](https://github.com/Lcharvol/Claude-God/pull/71)

## [2.31.2] - 2026-12-25

### Fixed
- **Claude Code costs used outdated prices** — every model in a family shared one price from March, and Fable was priced as Sonnet. Each version now has its current API price, including Haiku 5.5's higher price for prompts over 100K tokens. Costs shown for past days change too: usually lower for Opus 5.5 and 5.6, Sonnet 5 and later and Haiku 5.5, higher for Fable, Opus 4.1 and Opus 4 [#70](https://github.com/Lcharvol/Claude-God/pull/70)
- **1-hour cache writes were priced as 5-minute ones** — they cost 2x the input price, not 1.25x, which makes them dearer on models whose prices did not otherwise change, such as Opus 4.5 to 5 [#70](https://github.com/Lcharvol/Claude-God/pull/70)

## [2.31.1] - 2026-12-16

### Fixed
- **The desktop widget showed "Please adopt containerBackground API" instead of its content** — since 2.31.0 its colours switched between light and dark in code, which WidgetKit can't carry to the process that draws widgets, so the widget's background was lost. The colours now come from the widget's asset catalog [#68](https://github.com/Lcharvol/Claude-God/pull/68)

## [2.31.0] - 2026-12-16

### Changed
- **New look for the popover and the widget** — the app now uses the landing page's visual language. It has a black canvas, warm off-white text, hairline groups instead of filled cards, light display numbers, mono uppercase section labels behind a short red rule, and pill buttons. Light mode uses a warm off-white canvas. Status colours keep their meaning: orange and red still mean "watch out", healthy uses violet, and the red accent is decoration only. The menu bar ring colours are unchanged [#66](https://github.com/Lcharvol/Claude-God/pull/66)
- **New logo** — three usage rings (session, weekly, model) with a red tick at twelve o'clock, replacing the violet swirl. It is used for the app icon, the rail and widget marks, the site favicon and the README [#67](https://github.com/Lcharvol/Claude-God/pull/67)
- **Redesigned website** — claudegod.app now tells the multi-provider story:
  - a hero that cycles through Claude, ChatGPT and Gemini;
  - a scroll-driven tour of the six tabs;
  - numbered chapters, with the changelog kept as one card per release.

  Everything stays still with reduced motion [#66](https://github.com/Lcharvol/Claude-God/pull/66)

## [2.30.1] - 2026-12-15

### Fixed
- **Codex usage through another vendor was counted as ChatGPT usage** — a Codex CLI set to run on Amazon Bedrock, Azure, OpenRouter or a local model (`model_provider` in `~/.codex/config.toml`) doesn't use the ChatGPT plan, but its calls showed up as the plan's "API-equivalent spend", next to a quota at 0%. Each Codex session now records which vendor it went through. The Usage tab totals only the plan's calls and lists the others under **Billed elsewhere** ("Via Amazon Bedrock"). Analytics says how much of its figures another vendor billed. Timeline and ROI still include those sessions [#65](https://github.com/Lcharvol/Claude-God/pull/65)

## [2.30.0] - 2026-12-15

### Added
- **ChatGPT and Gemini subscriptions alongside Claude** — the app only knew about claude.ai plans, so anyone also paying for ChatGPT (via the Codex CLI) or Gemini (via the Gemini CLI) had to check those limits elsewhere. Both are now read from the CLIs' own sign-ins (`~/.codex/auth.json`, `~/.gemini/oauth_creds.json`), read-only: the app never refreshes their tokens, so it can't sign the CLIs out. Each can be turned off under Settings → "Other subscriptions". If you only use ChatGPT or Gemini, the app now works without a Claude account [#64](https://github.com/Lcharvol/Claude-God/pull/64):
  - **Usage**: a provider switch shows each subscription's limits. ChatGPT has the 5-hour and weekly windows, extra limits and credits. Gemini has the lowest remaining quota per model. Their limits also feed notifications, custom alerts and the menu bar ring options, labeled "GPT · …" and "Gemini · …"
  - **Analytics** and **Timeline**: cost, tokens, sessions with topics, and the day strip, from the CLIs' local logs (`~/.codex/sessions`, `~/.gemini/tmp`), priced at API rates as an "API-equivalent" figure
  - **ROI**: cost per assisted commit for Codex and Gemini sessions, matched to repositories through each session's working directory
  - **API**: spend per **OpenAI** API key from the organization Costs API, with an OpenAI Admin key (`sk-admin-…`) under Settings → "API key spend · OpenAI". Keys are named after their project. Gemini API costs live in Google Cloud Billing, which has no comparable API, so the tab explains where to find them
  - **Desktop widget**: shows every tracked subscription, one row per provider when several are active

### Changed
- The widget's display name is now "AI Quotas"
- When Google refuses quota access for a Gemini plan (reported for personal, AI Pro and Ultra accounts), the app says so instead of showing a raw error

### Known limitations
- Codex logs older than 7 days are compressed by the CLI and are not read, so ChatGPT history covers the last week
- Gemini sessions are matched to repositories through an undocumented CLI file, so Gemini's ROI may stay empty

## [2.29.1] - 2026-12-15

### Fixed
- **Every plugin read "0 installs"** — when Claude Code hasn't cached install counts, the Extensions tab showed 0 for each plugin, which looked like nobody used them. The count is now left out when it is unknown ([#63](https://github.com/Lcharvol/Claude-God/pull/63))
- The ROI tab's **Lines changed** tile showed a raw number (`15587`) while the project rows below used grouped digits; it now groups digits too ([#63](https://github.com/Lcharvol/Claude-God/pull/63))

## [2.29.0] - 2026-12-15

### Changed
- **Redesigned popover** — six text tabs no longer fit 400pt ("Extensions" was cut off), and every metric used the same bordered card in a different color, so the number that actually blocks you didn't stand out. The tab bar and footer are replaced by a left **icon rail** (tabs, refresh, settings, quit; ⌘1–⌘6 and ⌘R unchanged), and each tab now leads with one big number ([#62](https://github.com/Lcharvol/Claude-God/pull/62)):
  - **Usage**: a ring for the 5-hour session with one hint under it (time to limit at the current pace, or a model suggestion), then the other limits as grouped rows sorted by utilization
  - **Analytics**: 30-day spend with a week-over-week pill and the sparkline; tiles for today, 7 days and the month forecast; a cost-share bar for models
  - **Timeline**: the day's spend plus a new 24-hour strip placing each session by its start and end time
  - **ROI**: cost per assisted commit with a trend pill
  - **API**: 30-day API spend, keys in one grouped list, and a new daily-average tile
  - **Extensions**: a Discover / Installed switch (remembered between openings), search with a clear button, filter chips, and plugins with in-app views in their own section
  - **Settings**: eleven cards regrouped into seven sections (Account, General, Menu bar, Notifications, API key spend, Integrations, About); the menu bar display mode is now a menu
- **Colors**: the popover uses the accent color while usage is healthy and orange/red only when it needs attention. The menu bar ring keeps green/orange/red. Haiku is shown in teal, and the Timeline's project palette no longer uses green, orange, red or yellow, so some projects change color
- The popover is 449pt wide (a 49pt rail beside the same 400pt content)
- In-tab refresh buttons are renamed **Rescan** (Analytics, ROI) and **Reload** (API) so they aren't confused with the rail's quota refresh
- The week-over-week message delta is no longer shown

### Fixed
- **Uninstalling a plugin happened on a single click** — it now asks for confirmation ([#62](https://github.com/Lcharvol/Claude-God/pull/62))
- The keyboard shortcut list in Settings was missing ⌘6; it is now generated from the rail ([#62](https://github.com/Lcharvol/Claude-God/pull/62))

## [2.28.1] - 2026-12-15

### Fixed
- **The "Update available" banner never appeared while the app kept running** — the release check only ran once at launch, and the app usually stays open for days, so a release published meanwhile went unnoticed until a relaunch. The app now re-checks every 6 hours and when the popover opens, at most once an hour to stay under GitHub's unauthenticated rate limit. Failed checks are logged instead of dropped silently ([#61](https://github.com/Lcharvol/Claude-God/pull/61))

## [2.28.0] - 2026-12-15

### Added
- **API tab: spend per Anthropic API key** — money spent through API keys (other apps, scripts, CI) belongs to the Console organization and didn't show up anywhere in the app. A new **API** tab (⌘5; Extensions moves to ⌘6) shows spend for today / 7 days / 30 days, a 30-day daily chart (UTC), and one row per key with its name, hint, inactive or archived badge, share of the total, and today's and 7-day spend; usage that didn't go through a key (Console workbench) gets its own row. The data comes from the Admin API's Usage and Cost endpoint, so it needs an **Admin API key** (`sk-ant-admin…`), pasted under Settings → "API key spend" and stored in the Keychain (this-device-only, never written to the URL cache). Individual Console accounts can't use the Admin API until the org is converted to a team organization; an in-app four-step guide covers that, and 401 / 403 / 404 errors each say which step is missing. Anthropic refreshes this data every few hours and it can lag up to 24h, so the tab refetches at most every 15 minutes and shows when the data was last refreshed ([#58](https://github.com/Lcharvol/Claude-God/pull/58))

### Fixed
- **The desktop widget never appeared in the widget gallery** — release builds without notarization secrets skipped code signing entirely, so the widget extension shipped with only a linker ad-hoc signature and no entitlements. WidgetKit only loads sandboxed extensions, so macOS never registered it. The widget is now sandboxed, with a read-only exception for the shared preferences the app writes, and ad-hoc builds sign it so the entitlements are embedded ([#59](https://github.com/Lcharvol/Claude-God/pull/59), fixes [#52](https://github.com/Lcharvol/Claude-God/issues/52))
- **The ROI tab was empty for sessions run in git worktrees** — sessions were mapped to repos by decoding the `~/.claude/projects` directory name, but `/` and `.` both encode to `-`, so `.claude/worktrees/…` paths never resolved; and even when they did, each worktree counted as its own repo and `git log` only read the main checkout's branch. Sessions now use the `cwd` recorded in their JSONL, every worktree maps to its main repository, commits are read with `--all` (rebased or cherry-picked copies are dropped), and the author filter matches both your git `user.email` and `user.name`, so commits made under another address (e.g. GitHub squash merges) count too. Matching also no longer skips an earlier, longer session that still covered a commit ([#60](https://github.com/Lcharvol/Claude-God/pull/60))

## [2.27.1] - 2026-11-17

### Fixed
- **OAuth tokens were written to disk in plaintext** — every request went through `URLSession.shared`, which stores each response together with its originating request in `~/Library/Caches/com.lcharvol.claude-god/Cache.db`. The usage call's `Authorization: Bearer` header therefore sat on disk (mode 0644), readable by any process without a Keychain prompt and included in backups. The usage fetch, the token refresh and the update check now use an ephemeral session with no URL cache, and the leftover `Cache.db*` / `fsCachedData` files are deleted at launch. Refreshed credentials are also written to the Keychain through `security -i` on stdin instead of in argv, so the access and refresh tokens no longer show up in `ps`; the item stays in the `apple-tool:` partition, so [#48](https://github.com/Lcharvol/Claude-God/issues/48) remains fixed ([#57](https://github.com/Lcharvol/Claude-God/pull/57), fixes [#55](https://github.com/Lcharvol/Claude-God/issues/55), thanks @RobinMobers97 for the report)
- **Local costs were roughly doubled** — Claude Code writes one JSONL line per content block, and each line repeats the full `usage` of the response, so every local cost figure (today, week, month, per-model, per-project, sessions, timeline, export) counted most responses two or more times (2.23x on one real log set). Lines are now counted once per `message.id` + `requestId`, across files too, since a resumed session copies earlier responses into its new file. **Costs shown after upgrading will be about half of what earlier versions showed: the new figures are the correct ones** ([#53](https://github.com/Lcharvol/Claude-God/pull/53), thanks @ecoffey)
- **The monthly forecast overshot** — it extrapolated the month-to-date average over the whole month, counting today as a full day and letting one heavy early week dominate. It now adds the trailing 7-day pace over the time actually left to the real month-to-date spend, and shows from the 1st of the month. The pace window never shrinks below one day, so a few dollars spent early on the first day of history can't project into the thousands ([#53](https://github.com/Lcharvol/Claude-God/pull/53))
- **Rate limiting hid data and never backed off** — a 429 only kept existing data when quotas were loaded, so accounts with only Extra Usage had their card replaced by the error after every Retry; errors now show above existing data instead of in its place. The 429 count was also reset whenever a cooldown expired and on every manual refresh, pinning retries without a `Retry-After` header at 15 seconds, and opening the popover bypassed the cooldown entirely. Only a successful response resets the backoff now, and opening the popover respects it ([#53](https://github.com/Lcharvol/Claude-God/pull/53))
- **The ROI tab showed "No data yet" for repos outside a `Projects` folder** — commits were matched to sessions by checking whether the commit path contained a derived project name, and for those repos the name (e.g. `Development-app`) never appeared in a slash-separated path. Sessions and commits are now matched on their exact git root, which also stops one project's cost being attributed to another whose path merely contains its name (`app` vs `myapp`). Project labels outside `Projects` now use the last folder name ([#56](https://github.com/Lcharvol/Claude-God/pull/56), fixes [#54](https://github.com/Lcharvol/Claude-God/issues/54), thanks @reconexplorer1974-max for the report)

## [2.27.0] - 2026-10-20

### Added
- **Burndown chart on the Extra Usage card** — when extra usage is enabled with a monthly limit, the card now plots month-to-date spend against an even pace toward the limit (dashed line from $0 on day 0 to the limit on the last day), green while under pace and red once over, with a marker for today. A "Pace today" row shows how far under or over the even-pace target you are, and its tooltip gives the target amount. The usage API only reports month-to-date spend, so the app keeps one snapshot per calendar day (about 62 days) and fills in the curve as it observes refreshes; days it didn't run are interpolated. The pace assumes the limit resets on the 1st of each calendar month. A value recorded above the live spend — last month's total caught on the 1st before the API reset — is ignored rather than drawn as a spike, and the chart text follows the popover's text-size setting ([#50](https://github.com/Lcharvol/Claude-God/pull/50), thanks @ecoffey)

## [2.26.0] - 2026-10-15

### Changed
- **New app icon** — the plain white "C" on a purple gradient is replaced by a spiral of concentric rings, echoing the usage rings the app draws in the menu bar. The icon follows the macOS grid (white rounded body with a margin and soft shadow), and the landing page favicons and header logo use the same artwork ([#51](https://github.com/Lcharvol/Claude-God/pull/51))

## [2.25.6] - 2026-09-21

### Fixed
- **Recurring "`security` wants to access key "Claude Code-credentials"" password dialogs** — the self-refresh restored in v2.25.4 wrote the rotated tokens back with `SecItemUpdate` from the app's own process. macOS re-stamps an item's partition list with the identity of whichever process last modified it, so after every autonomous refresh the item was readable only by Claude God's own cdhash — and the very next poll spawns `/usr/bin/security` to read it, which is not that identity. The dialog came back after each refresh, and with the expired-credential poller asking every 10 seconds, blocked `security` processes piled up behind it (64 observed on one machine). Widening the partition list by hand did not survive the next refresh: the reset happens even when the cdhash is already listed, and the widening quietly grants any Apple-signed binary silent access to the OAuth token. Refreshed tokens are now written with `security add-generic-password -U` — the tool Claude Code itself writes with — so the item never leaves the `apple-tool:` partition it was created in and neither our reads nor Claude Code's ever prompt. The v2.25.1 problem with that command (a duplicate, account-less item) came from hardcoding `-a ""`; the write now addresses the exact (service, account) pair the credentials were read from, and the account-less read path asks `security` which account its hit carries before recording it. A `-a ""` update on a NULL-account item is verified to update in place. Reads are also gated so at most one `security` process is ever pending — a process blocked on an authorization dialog never exits, and each extra spawn queued one more copy of the same dialog ([#48](https://github.com/Lcharvol/Claude-God/issues/48), thanks @RemiDev-cell for the precise diagnosis). A partition list already reset to `cdhash:…` needs a one-time restore: `security set-generic-password-partition-list -S apple-tool:,apple: -s "Claude Code-credentials"`. Note that the damage outlives the app: uninstalling Claude God instead of upgrading leaves the item pinned to a cdhash nothing on the machine carries any more, so the prompts continue — now against Claude Code itself, the item's legitimate owner. The reset above is needed either way

## [2.25.5] - 2026-09-01

### Fixed
- **The Accounts section toggled a green dot and nothing else** — every row resolved the same credentials. `switchAccount()` set the index and called `loadCredentials()`, which always went back to the same default sources: the un-suffixed `Claude Code-credentials` Keychain entry, else a prefix scan that adopted whichever `Claude Code-credentials*` item happened to hold the freshest token. The "Add" button registered one hardcoded path for every row, and the timeline and cost analytics were pinned to `~/.claude/projects`. With two logins on one machine, switching rows moved the dot while the quota, sessions and costs on screen stayed the same account's. Claude Code namespaces everything by config directory — `CLAUDE_CONFIG_DIR` unset means `~/.claude` plus service `Claude Code-credentials`, `CLAUDE_CONFIG_DIR=D` means `D` plus `Claude Code-credentials-<sha256(D)[0:8]>` — so a new `ActiveAccount` context derives the credentials file, Keychain service and `projects/` directory from the selected account's config dir, and `AuthManager` / `SessionAnalyzer` / `UsageManager` all route through it. A pinned account matches its exact service, so the freshest-token scan can no longer bleed one account's token into another's view. "Add" now opens a directory picker for the account's config dir (hidden files shown, since these are dotfolders), and adding the first account inserts a "Default" row for the `~/.claude` login. `configDir` is optional on `AccountInfo`, so account lists saved by earlier versions still decode, and with no accounts configured behavior is unchanged ([#47](https://github.com/Lcharvol/Claude-God/pull/47), thanks @ValeriiMedvezhonkov)
- **A switch that found no credentials silently kept the previous account signed in** — `resolveCredentials` deliberately keeps the last good token when a read comes back empty, so a transient failure never signs anyone out; on a deliberate account switch that guarantee is exactly backwards. A profile whose Keychain item could not be resolved left the previous account's token in place, and the quota then fetched under the newly selected row was still the old account's — the same symptom the rest of this release fixes, re-entering through the error path. The switch now clears token, expiry and the remembered Keychain coordinates up front (the last matters as much as the token: a refresh must not write the new account's credentials into the old account's item) and surfaces the miss instead of hiding it. A generation counter discards the result of a Keychain read that was already in flight when the selection changed
- **Timeline and costs lagged an account switch by up to two minutes** — `switchAccount()` refreshed the quota but not the JSONL scans, which sit behind a 120-second staleness window and only run when the popover opens, so the previous account's sessions stayed on screen well after the switch. Both scans are now forced on switch, and each is tagged with the account it read so a superseded scan cannot land on top of the new selection's numbers
- **Choosing `~/.claude` in the account picker created a row that could never authenticate** — it was stored as a `CLAUDE_CONFIG_DIR` profile and hashed into `Claude Code-credentials-<hash>`, while the default login's credentials live in the un-suffixed item; it also duplicated the "Default" row inserted alongside it. That path now resolves to the default account instead
- **Removing an account listed above the active one silently switched accounts** — `activeAccountIndex` was clamped to the new bounds but never decremented, so deleting a row shifted the selection onto a different account without reloading its credentials or analytics

## [2.25.4] - 2026-08-21

### Fixed
- **App permanently stuck on "Rate limited" / "Session expired" once you stop running `claude` in a terminal** — v2.25.1 made Claude God a pure credential *reader*, on the assumption that Claude Code would keep refreshing the shared `Claude Code-credentials` Keychain entry. That assumption silently fails for anyone who moved to the Claude desktop app: it keeps its own auth and never touches that entry, so the stored token expires and nothing ever revives it. Observed on a machine whose entry had not been written since three weeks earlier — the OAuth API answered `401 OAuth access token has expired` while the popover showed "Rate limited — retrying in 30s". A new `AuthManager.recoverSession()` now reloads disk/Keychain first (Claude Code may have refreshed since, and adopting its token costs nothing) and only spends the shared refresh token once the access token has been dead for **12 hours**. Claude Code rotates its credentials on any use, so an entry that stale belongs to no running CLI — which is what [#40](https://github.com/Lcharvol/Claude-God/issues/40) was really about: the deleted code refreshed *proactively* every 30 minutes and stomped on tokens the CLI still held in memory. Recovery is reactive only, `selfRefreshToken` is private behind that staleness gate, concurrent callers are coalesced onto a single grant, and a failure backs off for 5 minutes ([#46](https://github.com/Lcharvol/Claude-God/pull/46))
- **An expired session reported as a rate limit** — a 429 answered on a token the app already knows is expired is an authentication artifact, not a quota limit, but it started a cooldown of up to 2h and told the user to wait for a limit they had never hit. Such a 429 now triggers session recovery, and if the token is still dead the popover says "Session expired" with its Sign In button. Genuine rate limits (real `Retry-After`, valid token) keep their previous behavior untouched
- **Refreshed tokens could shadow Claude Code's own Keychain entry** — the write path deleted in v2.25.1 used `security add-generic-password -U -a ""`, and that CLI *requires* an account attribute while Claude Code's item carries none, so instead of updating the entry it created a second, account-less one next to it (as the v2.25.1 notes recorded). Any later read could then resolve to that shadow copy. The restored write goes through `SecItemUpdate` with the exact coordinates the credentials were read from, which updates in place or fails — it cannot create a duplicate. When it does fail (the item belongs to another app), the error is logged explicitly rather than swallowed

## [2.25.3] - 2026-08-21

### Fixed
- **Menu bar never turned green, and its text was never colored at all** — `menuBarIconColor` returned `.primary` for the `.good` level, so the green state advertised in the README simply didn't exist: under 50% usage the icon rendered in the system color (white on a dark menu bar) and only orange (≥ 50%) and red (≥ 80%) were ever tinted. Digging in surfaced a second, wider bug the reporter had suspected: `Text(menuBarTitle)` carried no `foregroundStyle`, so even at 85% a red icon sat next to a plain white `85% · 2h31m`. That affected every text mode — Session, Timer, All and Session+Week — not just Timer. Icon and text now share a single `menuBarTint` driven by the worst quota's level ([#44](https://github.com/Lcharvol/Claude-God/issues/44), thanks @egorovartem-alt)

### Added
- **"Color by usage level" toggle** in Settings → Menu bar (default on). The `.primary` fallback removed above was a deliberate contrast choice for light menu bars, so the monochrome look stays available for anyone who preferred it. The warning-state opacity hint (0.7) now applies only in monochrome mode — with color carrying that signal, dimming orange only cost legibility

## [2.25.2] - 2026-08-04

### Fixed
- **Usage tab blank for enterprise accounts with a dollar budget but no token quotas** — the tab gated its whole render on `!manager.quotas.isEmpty`, so accounts whose plan exposes extra usage (a monthly dollar limit) without any token quota fell through to the "Click Refresh to load data" empty state and never saw their Extra Usage card. The extra-usage-% work routed the menu bar, rings and alerts through `allNotifiableQuotas` (which merges in the synthesized extra-usage quota) but left this one gate keyed on the raw `quotas` array; such accounts likely only ever rendered because the API returned an incidental token quota that later went away. The gate now also admits `extraUsage != nil` ([#42](https://github.com/Lcharvol/Claude-God/pull/42), thanks @ecoffey for the diagnosis and fix)
- **Extra usage missing entirely from compact mode** — `compactUsageView` only ever rendered `manager.quotas`, so the fix above would have shown extra-usage-only accounts a panel containing nothing but "Next reset" and the peak-hours row. Compact mode now renders an Extra Usage line mirroring the full view: a percentage bar when a monthly limit is set, an On/Off badge otherwise

## [2.25.1] - 2026-07-28

### Fixed
- **Daily forced `claude /login` caused by Claude God consuming the CLI's refresh token** — Claude God ran a background token-health timer every 30 minutes that proactively called the OAuth `refresh_token` grant whenever the access token had under an hour left. Because Claude Code's refresh token is **single-use** and shared with the CLI, spending it here immediately invalidated the CLI's in-memory copy — the next `claude` command would 401 and force a re-login. On top of the timer, `refreshInternal` also fell back to the same self-refresh path when a reloaded token was still expired, and both write locations then created an account-less `Claude Code-credentials` Keychain entry next to Claude Code's own. Removed the proactive timer, removed the self-refresh fallback, and deleted `selfRefreshToken` + `persistRefreshedCredentials` from `AuthManager` so no future path can regress this. When our access token expires we now reload from disk/Keychain (which picks up any refresh Claude Code has done on its own), and otherwise surface "Session expired — run `claude auth login`" — exactly as the pre-existing comment at `AuthManager.swift:31-35` already prescribed ([#40](https://github.com/Lcharvol/Claude-God/issues/40), thanks @RobinMobers97 for the precise write-up)

## [2.25.0] - 2026-07-28

### Added
- **JSON usage export** (`~/.claude-god/usage.json`) — new opt-in toggle in Settings → Integrations writes a full snapshot (all quotas, extra usage, today/month costs, monthly forecast, active session, credential source) after every OAuth refresh and stats reload. Consumers can read a single well-known file instead of scraping the OAuth API themselves, enabling tmux / i3blocks / dashboard integrations without any special access. Includes a convenience `primary` object with the headline session/weekly percentage so simple scripts don't have to iterate the quotas array. Written atomically off the main queue.
- **Claude Code statusline integration** — Settings → Integrations now offers a one-click install for `~/.claude-god/statusline.sh`, a small Python script (dependency-free, only needs system `python3`) that reads the exported JSON and prints a colored one-line `session 39% · 4h 8m · weekly 60% · $0.03 today` suitable for Claude Code's `statusLine` setting. Installing also opts the user into JSON export automatically since the two go together. The Settings pane shows the exact snippet to paste into `~/.claude/settings.json` with a Copy button, and a Reveal-in-Finder shortcut for the JSON file.
- **Notarized release pipeline** — `.github/workflows/build.yml` now detects the presence of Apple Developer Program secrets and transparently upgrades from ad-hoc signing to full Developer ID signing + notarization + stapling of both the `.app` and the `.dmg`. When the secrets are absent the workflow falls back to the previous ad-hoc build exactly as before, so nothing regresses. See [docs/NOTARIZATION.md](docs/NOTARIZATION.md) for the six GitHub secrets to configure. Once wired, first-launch users no longer see the "Apple cannot check it for malicious software" dialog and the `xattr -cr` step disappears from the install instructions.

## [2.24.3] - 2026-07-27

### Fixed
- **Transparent phantom window when changing text size** — switching between S / M / L / XL left a visible transparent halo around the popover because `WindowTopAnchor` only resized the underlying `NSPanel`'s height, not its width. The SwiftUI content resized to match the new `textScale`, but the `NSPanel` kept its previous width, so shrinking left extra empty backing on one side and growing pushed content beyond the window edge. The anchor now tracks width too and keeps the top-right corner (`maxX`, `maxY`) fixed, so the popover stays anchored under its status item and expands leftward — matching macOS's natural popover behavior instead of drifting off the right edge of the display

## [2.24.2] - 2026-07-27

### Fixed
- **"Sign In" button did nothing, no error shown** — on a fresh install without the `claude` CLI on `PATH`, clicking Sign In in the Settings pane flashed "Signing in..." for ~200ms then reverted to "Sign In" with no visible feedback. `launchAutoReconnect` was setting the correct error message ("Claude CLI not found. Install it with `npm i -g @anthropic-ai/claude-code`…"), but the Settings Authentication card only rendered the button — it never displayed `errorMessage`. Only the Usage-tab error banner did, and fresh-install users are routed straight to Settings (`!isAuthenticated` forces `settingsView`), so they could never see it. The Authentication card now shows the error under the Sign In button whenever it's set and no embedded terminal is active

## [2.24.1] - 2026-07-27

### Fixed
- **Intel Mac support restored** — the release DMG is now a universal binary (arm64 + x86_64) that runs on both Apple Silicon and Intel Macs. The GitHub Actions runner is Apple Silicon (`macos-15`) and `xcodebuild` was building only the runner's active arch, so every release since the CI move produced an arm64-only binary that Intel users couldn't launch. Added `ARCHS="arm64 x86_64"` + `ONLY_ACTIVE_ARCH=NO` to the workflow; no source changes needed (pure SwiftUI + WidgetKit, zero native deps) ([#34](https://github.com/Lcharvol/Claude-God/issues/34), thanks @kelvincht for the diagnosis and the exact fix)

## [2.24.0] - 2026-07-27

### Added
- **Adjustable popover text size (S / M / L / XL)** — a new preset picker in Settings resizes every font in the popover (Usage, Analytics, Timeline, ROI, Extensions, Settings). Implemented as a `textScale` environment value plus a `.shFont(_:weight:design:)` view modifier that multiplies each requested point size by the user's preference, so text is laid out and rasterized at its real size (no `.scaleEffect` blur). Popover width scales with the multiplier so bigger type doesn't wrap. Menu bar rendering is untouched; default `M` (1.0) leaves existing users unchanged ([#33](https://github.com/Lcharvol/Claude-God/issues/33), [#39](https://github.com/Lcharvol/Claude-God/pull/39), thanks @nairdaleo)
- **Model-scoped weekly quotas surfaced in the usage list** — model-specific weekly limits (currently the **Fable** quota on Max plans and above) only appear in the OAuth response's `limits` array, not as a top-level bucket. Each `weekly_scoped` entry is now decoded and rendered as `"Weekly (<name>)"` (e.g. "Weekly (Fable)"), lining up with the existing "Weekly (all)" row. Scoped quotas are appended after the legacy buckets so the menu bar `W %` first-match lookup still resolves to "Weekly (all)"; downstream code (notifications, alert rules, rings, widget) picks them up generically. Accounts without scoped limits see no difference ([#36](https://github.com/Lcharvol/Claude-God/pull/36), thanks @pieropalevsky)

### Fixed
- **Permanent "Session expired" that no sign-in could clear** — two independent bugs combined into an unrecoverable state:
  - `loadCredentials()` / `reloadCredentials()` returned the contents of `~/.claude/.credentials.json` whenever it held a non-empty `accessToken`, without ever checking expiry. Newer Claude Code versions refresh into the Keychain and leave the file stale, so the app pinned itself to a dead token while a valid one sat in the Keychain unread — and the expired-credential poller re-read the same dead file every 10s. Both entry points now delegate to a single `resolveCredentials(completion:)`: the file is used only while its token is still valid (fast path, no Keychain round-trip in the common case), otherwise the best Keychain entry is compared against the file and whichever `expiresAt` is later wins, then the `CLAUDE_CODE_OAUTH_TOKEN` env var as a final fallback. A read that finds nothing no longer clears `isAuthenticated` when a token was already loaded, so a transient failure can't sign the user out.
  - The embedded sign-in terminal ran `claude auth login` in a PTY but had no stdin write path, so the "paste your authorization code" prompt was unanswerable and every in-app sign-in timed out. `TerminalSession.send(_:)` now performs a line-buffered write to the master FD (handling partial writes), and `EmbeddedTerminalView` shows a monospaced input row while the session is running.
  
  ([#37](https://github.com/Lcharvol/Claude-God/issues/37), [#38](https://github.com/Lcharvol/Claude-God/pull/38))

## [2.23.4] - 2026-06-15

### Fixed
- **Repeated "Claude God wants to use your confidential information stored in 'Claude Code-credentials-XXXXXXXX'" prompt** — newer Claude Code versions write credentials under a suffixed service name (e.g. `Claude Code-credentials-88d13be2`), and the per-entry data fetch in `loadBestKeychainEntryWithPrefix` was using `SecItemCopyMatching + kSecReturnData`. That call goes through the Security framework, which triggers the macOS keychain access dialog on every read — producing a dialog loop where "Allow" only suppresses one cycle. The fetch now reuses the existing `readKeychainViaSecurityCLI(service:account:)` helper (`/usr/bin/security find-generic-password` with the exact service name discovered from the non-prompting list query), which bypasses the Security-framework dialog entirely ([#30](https://github.com/Lcharvol/Claude-God/issues/30), [#31](https://github.com/Lcharvol/Claude-God/pull/31), thanks @nairdaleo)

## [2.23.3] - 2026-06-08

### Fixed
- **No more "Claude God wants to access the keychain" prompt for the common case** — v2.23.2's Keychain scan used the Security framework directly, which triggers macOS's keychain access dialog the first time an ad-hoc-signed app reads an item it didn't create. `loadFromKeychain` now tries `/usr/bin/security find-generic-password -s "Claude Code-credentials" -a $USER` as a second fast path before calling `SecItemCopyMatching` — the shelled-out binary has its own trusted keychain access, so single-user installs (the vast majority) resolve cleanly without any prompt. The Security-framework scan only runs as a last resort for unusual multi-account / suffixed-entry layouts

## [2.23.2] - 2026-06-08

### Fixed
- **PR #27 Keychain fallback actually works now** — the multi-entry scan in `loadBestKeychainEntryWithPrefix` called `SecItemCopyMatching` with `kSecReturnAttributes + kSecReturnData + kSecMatchLimitAll`. On the legacy file-based login keychain that combination returns `errSecParam (-50)`, so the function returned nil before reading any items, leaving users "Not connected" even when valid OAuth credentials existed in the Keychain. The scan now lists with refs+attributes, then fetches each item's data with a per-item query, so multi-entry keychains (Claude Code stores `account=unknown` and `account=<user>` side-by-side) resolve to the entry with a real `claudeAiOauth.accessToken`

## [2.23.1] - 2026-06-08

### Fixed
- **Embedded `claude auth login` no longer crashes the app** — the PTY slave file descriptor was being closed twice (once explicitly after fork, then again when the `FileHandle` was deallocated with `closeOnDealloc: true`). After the first `close()` recycled the FD number, the OS reused it for a guarded keychain/socket FD, so the handle's dealloc triggered `EXC_GUARD` on whatever now owned that slot. Switching the slave handle to `closeOnDealloc: false` removes the double-close ([#26](https://github.com/Lcharvol/Claude-God/issues/26), [#27](https://github.com/Lcharvol/Claude-God/pull/27), thanks @nairdaleo)
- **Credentials detected when only per-project keychain entries exist** — newer Claude Code versions write credentials to suffixed Keychain entries like `"Claude Code-credentials/path/to/project"` and may leave the base `"Claude Code-credentials"` entry stale or absent. `AuthManager.loadFromKeychain()` now falls back to a Security-framework scan that picks the best valid entry across all `"Claude Code-credentials*"` items when the base entry is missing or expired, so users who appeared "Not connected" right after signing in are picked up correctly
- **Popover only grows downward when resizing** — in Release/Homebrew builds SwiftUI was resizing the `MenuBarExtra` window from its center, causing the popover to expand from both top and bottom and detach visually from the status bar item. A new `WindowTopAnchor` pins `maxY` (the top edge) so the window stays anchored to the menu bar while the bottom edge follows the drag

## [2.23.0] - 2026-06-01

### Added
- **Extra Usage surfaced as a first-class quota across the app** — enterprise/work accounts with a dollar-only budget (no token quotas) previously saw "—" in every menu bar percentage mode. Extra Usage spend/limit is now rendered as a % everywhere token quotas are: the menu bar icon color reacts to high spend (warning/critical), the "All" mode appends `E X%` alongside token percentages, Extra Usage is a selectable ring in Icon+ Rings mode, and standard "Alert when usage is high" plus custom alert rules now fire for it too. The popover's Extra Usage card also gains a color-coded progress bar and percentage when a monthly limit is set; unlimited plans keep the On/Off badge ([#25](https://github.com/Lcharvol/Claude-God/pull/25), thanks @ecoffey)

## [2.22.2] - 2026-05-26

### Changed
- **Peak hours window updated to Anthropic's new 5am–11am PT band** — reflects the policy change announced 2026-03-26 where 5-hour session limits burn faster during weekdays 5am–11am Pacific (1pm–7pm GMT) due to overlapping US-morning, European-afternoon, and Asia-evening demand. The previous 7am–5pm PT window was Claude God's original guess at "US business hours" and no longer matched Anthropic's actual throttling band ([#24](https://github.com/Lcharvol/Claude-God/pull/24), thanks @pieropalevsky)

### Refactored
- **Peak-hours tooltip drift eliminated** — `MenuBarView` tooltips now derive from a single `UsageManager.peakHoursDescription` computed from `peakStartHour` / `peakEndHour` constants, so future window changes touch one place instead of three. Doc-comment also rewritten to explain *why* the window is what it is (Anthropic global throttling, not US business hours)

## [2.22.1] - 2026-05-26

### Fixed
- **OAuth token self-refresh returning HTTP 400** — `selfRefreshToken` now sends `application/x-www-form-urlencoded` with proper percent-encoding (RFC 6749 §6) instead of `application/json`, so the platform token endpoint accepts the refresh grant ([#21](https://github.com/Lcharvol/Claude-God/issues/21), [#22](https://github.com/Lcharvol/Claude-God/pull/22))
- **`claude` binary not found with nvm/fnm/volta/pnpm installs** — `launchAutoReconnect()` now falls back to `$SHELL -l -c "which claude"` when none of the hardcoded paths match, and adds the fnm default-alias path as an extra candidate. Error message also points users to `npm i -g @anthropic-ai/claude-code` when the CLI is genuinely missing
- **No recovery after manual `claude auth login`** — added a 10s background poller (`startExpiredCredentialPolling`) that reloads credentials from file *and* Keychain when the token is expired but no embedded reconnect flow is running. macOS Keychain-only credential writes are now picked up automatically without the user clicking Sign In

## [2.22.0] - 2026-05-04

### Added
- **Rings menu bar mode** — Apple Watch-style concentric activity rings showing up to 3 quotas at a glance, with a small "C" in the center. Configurable in Settings (pick which quotas to display) with a live legend preview. A virtual "Timer" ring option fills as the 5h session window progresses toward reset. Uses `NSImage` + `NSBezierPath` for full-color rendering in the menu bar (SwiftUI Canvas/Circle render as templates in `MenuBarExtra` labels), with appearance-aware background tinting for legibility on light menu bars ([#20](https://github.com/Lcharvol/Claude-God/pull/20))

## [2.21.1] - 2026-05-04

### Fixed
- **Energy consumption** — drastically reduced background CPU activity ([#14](https://github.com/Lcharvol/Claude-God/issues/14)): removed `disableAppNap()` (was blocking macOS's main background-app energy optimization), countdown timer is now adaptive (60s when remaining > 1h, 1s only in the final hour where seconds are visible), active-session check slowed from 15s to 60s, and the 30-day JSONL stats scan is deferred to popover-open instead of running on every auto-refresh tick
- **Widget never registered** — added the missing `NSExtensionPointIdentifier` in `ClaudeGodWidget.appex/Info.plist` so macOS now recognizes the bundle as a WidgetKit extension and lists it in the widget gallery ([#13](https://github.com/Lcharvol/Claude-God/issues/13))
- **Resizable popover actually works** — replaced the broken `WindowResizer` (its `view.window` guard exited silently before SwiftUI attached the host view, so `.resizable` was never inserted) with a SwiftUI `ResizeHandle`: visible grip just above the bottom toolbar, vertical-resize cursor on hover, drag to grow / shrink the popover

## [2.21.0] - 2026-05-04

### Added
- **Session+Week menu bar mode** — new display option shows session %, time-to-reset, and weekly % at a glance (`15% · 2h31m | W 31%`) ([#15](https://github.com/Lcharvol/Claude-God/issues/15))
- **Resizable window** — drag the bottom edge to set the panel height; persists across launches via `UserDefaults`
- **Extra usage balance card** — new card in the usage view shows extra credits used and monthly limit (API returns cents, displayed as dollars)
- **Claude Design quota row** — `seven_day_omelette` API field now parsed and rendered alongside Sonnet / Opus / Haiku
- **Sign In button + auto-reconnect** — when the OAuth token expires, the error view and Settings show a "Sign In" button that opens Terminal with `claude auth login`. New opt-in toggle "Auto-reconnect when session expires" in Settings
- **PTY-embedded `claude auth login`** — auth runs in a real PTY inside the popover for proper TTY behavior during the OAuth flow
- **Silent OAuth self-refresh** — keeps the app online without user interaction while the refresh token is valid
- **Debug: copy raw API response** — button in the About section copies the last raw OAuth usage JSON to the clipboard

### Fixed
- Usage tab no longer flickers when OAuth token is expired ([#7](https://github.com/Lcharvol/Claude-God/pull/7))
- Long reset times now displayed as days/hours instead of raw hours
- Window can shrink below content height for proper scrolling
- Keychain is polled every 5s after `claude auth login` instead of relying solely on the file watcher
- `claude auth login` opens Terminal instead of being spawned headless

## [2.20.4] - 2026-04-13

### Fixed
- Cancelled fetches now properly clear loading state (was stuck forever if cancelled at wrong time)
- All credential reload callbacks use `finishLoading()` consistently — no more manual `isLoading = false` that could desync
- Removed redundant nested `DispatchQueue.main.async` in 401/403 and 429 token refresh callbacks
- Rate limit backoff counter resets when cooldown expires naturally (was only on 200 or manual retry, causing stuck 10min backoff)
- Added 10s timeout safety on all credential reload callbacks — prevents permanent stuck state if callback never fires
- Removed unused `fetchID` variable in fetch setup

## [2.20.3] - 2026-04-13

### Fixed
- Respect server `Retry-After` header on 429 instead of capping to 60s — stops hammering the API during long rate limits
- Progressive backoff when no `Retry-After` header: 30s → 2min → 10min → 30min → 1h → 2h cap
- Pre-flight token expiry check avoids doomed API calls with expired tokens
- Credential reload now falls back to Keychain when `.credentials.json` is missing (macOS Claude Code stores credentials in Keychain only)
- Cap server-provided `Retry-After` at 2h to protect against malformed headers
- Updated all user-facing messages from `claude login` to `claude auth login`

## [2.20.2] - 2026-04-08

### Fixed
- App no longer gets stuck on "Rate limited" screen after `claude login` (fixes #5)
- Rate limit error now shows "Retry" button instead of incorrectly showing "Settings"
- Credential changes (e.g. after `claude login`) now trigger auto-refresh even when an error is displayed
- Auto-refresh retries after 60s instead of giving up permanently when rate limited with no cached data

## [2.20.1] - 2026-04-02

### Fixed
- Refresh no longer gets stuck or spins forever — fetch requests are now cancellable with stale response detection
- All retry paths use `[weak self]` to prevent retain cycles and parallel fetch races
- Centralized `finishLoading()` guarantees `isLoading` is always reset (no more missed code paths)
- Safety timeout reduced to 20s and now cancels the in-flight request
- Wake observer cancels stale fetches before refreshing

## [2.20.0] - 2026-04-02

### Added
- Peak / Off-peak indicator in usage view — shows whether you're in peak hours (Mon–Fri 7am–5pm PT) with countdown to next transition

### Fixed
- Menu bar timer now shows session reset instead of weekly reset when usage is at 0%
- Reset timer displays days/hours for long countdowns (e.g. `3d05h` instead of `77h05m`)

## [2.19.3] - 2026-03-31

### Fixed
- Auto-refresh was off by default for new users (UserDefaults returned 0 = "Off" on first launch instead of 2 min)

## [2.19.2] - 2026-03-31

### Fixed
- App no longer stops refreshing after Mac sleep/wake — timers are recreated on wake
- Disabled App Nap so refresh timers are never paused by macOS
- Auto-refresh when opening the popover if data is older than 2 minutes
- `isLoading` stuck state: safety timeout after 30s, reset on wake, and proper handling when access token is nil
- 401/403 token refresh no longer enters infinite retry loop

## [2.19.1] - 2026-03-21

### Fixed
- Manual refresh now always bypasses rate limit cooldown (no more stuck "Rate limited" requiring app restart)
- Rate limit cooldown capped to 60s max
- No error message shown when rate limited with cached data — displays existing quotas silently

## [2.19.0] - 2026-03-19

### Performance
- JSONL parsing: eliminate Data→String→Data roundtrip in 5 functions (saves memory on 100MB+ files)
- SQLite: combine 9 queries into 4 per refresh (stats as single subquery, projects derived from summaries)
- Widget: skip update when quotas unchanged (avoid JSON encode + WidgetCenter reload)
- Keychain: read credentials off main thread to prevent UI freezes on startup

### Added
- "brew upgrade claude-god" copy button in update banner

## [2.18.1] - 2026-03-18

### Fixed
- Delay first API call by 3s on startup to avoid racing with Claude Code
- `reloadCredentials` no longer reads Keychain — only reads file to avoid interfering with Claude Code's keychain access
- Reduces risk of invalidating Claude Code's OAuth session on app launch

## [2.18.0] - 2026-03-17

### Added
- GitHub plugin detail view — 26 MCP tools grouped by category (PRs, Issues, Search, Files, Repos), auth status indicator
- Generic plugin detail views for swift-lsp, code-review, code-simplifier, context7, playwright — features list with icons and descriptions
- Plugin update button — "Update to vX.Y.Z" on installed plugins with available updates (runs `claude plugin update`)
- 9 plugins now have custom detail views in the Extensions tab

### Fixed
- Menu bar icon uses system color (black/white) in normal state for better contrast — green/orange/red only for warnings
- Font sizes increased +1pt on small text (7→8, 8→9, 9→10, 10→11) for readability
- App window slightly wider (380→400px)

## [2.17.1] - 2026-03-16

### Fixed
- Stop refreshing OAuth tokens — reload credentials from disk instead. The single-use refresh token was invalidating Claude Code's copy, forcing repeated `claude login`.

## [2.17.0] - 2026-03-16

### Added
- Superpowers plugin detail view — browse all 14 skills with descriptions, categories, and line counts; view implementation plans with progress bars and design specs
- Frontend Design plugin detail view — design principles reference, aesthetic tones palette, anti-patterns checklist, and link to Anthropic's Frontend Aesthetics Cookbook
- Both plugins now appear as featured cards in the Installed tab with "Open" navigation

## [2.16.1] - 2026-03-16

### Fixed
- Landing page screenshots now display correctly (copied to `docs/images/`)
- Added Extensions tab screenshots to landing page gallery

## [2.16.0] - 2026-03-16

### Added
- Extensions tab — replaces Memory tab with a full plugin marketplace
- Discover sub-tab — browse all available Claude Code plugins sorted by popularity, with search and category filter
- Installed sub-tab — manage installed plugins with enable/disable toggle, uninstall, and update indicators
- Featured plugin cards — plugins with custom UI (claude-mem) shown prominently with icon, description, and clickable card to open detail view
- Plugin installation directly from the app via `claude` CLI (`Process()`)
- Category chips for filtering (Development, Productivity, Database, Design, etc.)
- Install count display (e.g. "324.0K") from marketplace data

### Changed
- Memory tab renamed to Extensions; Memory content now accessible via claude-mem's "Open" detail view in Installed
- Plugin data loaded from local `~/.claude/plugins/` files (no network required)

## [2.15.0] - 2026-03-16

### Fixed
- Memory tab now reads the correct `observations` table from claude-mem (was querying non-existent `memories` table)
- Fixed column mappings to match actual claude-mem schema (`memory_session_id`, `narrative`, `files_read`, `files_modified`)

### Added
- Memory activity timeline — bar chart of observations over the last 30 days with summary stats
- Project summaries view — aggregated facts, concepts, and files per project
- Export memories as Markdown — copy all or per-project to clipboard
- Copy/delete individual observations via context menu on each memory row
- Clickable file paths — open referenced files or project folders in Finder
- Type badge on each observation row
- Narrative display in memory rows

## [2.14.0] - 2026-03-16

### Added
- Memory tab — integrates claude-mem plugin data (SQLite read-only) to browse Claude's persistent memories
- Memory search and project filter
- Stats cards showing total memories, sessions, projects, and weekly count
- Install guide encart when claude-mem is not installed
- Changelog section on landing page and README
- Changelog nav link on landing page

### Changed
- Release checklist in CLAUDE.md now includes updating CHANGELOG.md, README, and landing page changelog

## [2.13.1] - 2026-03-16

### Fixed
- OAuth token refresh no longer persists tokens to `~/.claude/.credentials.json` — prevents daily 401 errors by keeping refreshed tokens in-memory only (Claude Code manages credentials)

## [2.13.0] - 2026-03-16

### Performance
- Single JSON decode per JSONL line via `JSONLContent` Decodable enum (eliminates JSONSerialization + JSONDecoder double-parse)
- Direct `Data` line splitting in `enumerateJSONLines` — avoids Data→String→Data roundtrip
- Single-pass file traversal with `analyzeWithSessions()` combining stats + recent sessions
- `resourceValues(forKeys:)` replaces `attributesOfItem(atPath:)` for file metadata (fewer syscalls)
- `.utility` QoS for background stat computation instead of `.userInitiated`
- Binary search + reverse scan for ROI assisted commit matching
- Dedicated `sessionCost(for:)` avoids re-scanning all files for active session cost

### Changed
- Updated README with 4 real screenshots (Usage, Analytics, Timeline, ROI)

## [2.12.0] - 2026-03-14

### Added
- Quality improvements to logging, error handling, forecasting, and exports

## [2.11.0] - 2026-03-13

### Added
- ROI tab — correlates git commits with Claude sessions to show cost per commit
- ROI sparkline with 30-day trend and cost/commit efficiency tracking
- Per-project and per-model ROI breakdown
- GitAnalyzer module for git log parsing and commit data extraction

## [2.10.0] - 2026-03-12

### Added
- Updated Opus and Haiku pricing to March 2026 rates
- Landing page SEO improvements: keywords, FAQ schema, sitemap.xml, robots.txt
- Live download counter and GoatCounter analytics on landing page
- GitHub stars badge promoted on landing page

### Fixed
- Project cost truncation in Analytics tab
- Setup section layout — 3-column grid and shorter brew command
- Mobile responsive layout for landing page
- 429 stale token handling

## [2.9.0] - 2026-03-11

### Fixed
- Token refresh race condition — prevent concurrent refresh requests
- Notification spam on oscillating quotas — added hysteresis (must drop 5-10% to re-arm)
- Reset timer stuck on "now" — auto-refreshes 3s after quota reset
- Multi-account switch flash — keep old data until new quotas arrive
- Menu bar timer overflow — compact format (2h31m instead of 2h 31m 45s)
- Session topic shows "test" — now picks first substantial message (>20 chars)
- Budget field shows $0 — now displays "Not set" placeholder
- CSV export silent failure — button shows "Saved!" or "Failed" feedback
- Duplicate custom alert rules — prevents adding same quota/threshold combo
- Models section layout — aggregate by short name, wider cost column, compact formatting

### Improved
- Active session polling reduced from 10s to 15s
- Stats refresh cancels previous in-flight work on rapid clicks
- Efficiency trend requires 10+ days of data (was 4, too noisy)
- Hotkey failure shown as warning in Settings
- Menu bar icon: warning (70% opacity) vs critical (full) visually distinct
- 429 rate limit auto-retries 3 times instead of showing error immediately
- Unknown model pricing logs a warning instead of silent fallback

## [2.8.0] - 2026-03-11

### Added
- macOS Desktop Widget (WidgetKit) — quota gauges on the desktop with auto-refresh
- Usage heatmap — GitHub-style calendar showing 8 weeks of daily usage intensity
- Live session cost — real-time cost counter and message count for active Claude Code session
- Week-over-week comparison — cost and message delta view (this week vs last week)
- Per-project monthly budget — set $/month per project with progress bars and alert notifications
- Efficiency metrics — cost/message, tokens/session, cache hit rate, and trend indicator
- Shortcuts.app integration — "Get Claude Usage", "Get Claude Cost", "Refresh Claude" actions
- Multi-account support — add/switch/remove Claude credential profiles in Settings
- Custom alert rules — per-quota threshold notifications (e.g. "Opus 7d > 60%")
- Session annotations — star and tag sessions for later reference

## [2.7.0] - 2026-03-11

### Added
- Global keyboard shortcut `⌥⌘C` to toggle the popover from anywhere (Carbon hotkey API)
- Homebrew cask distribution: `brew tap lcharvol/tap && brew install --cask claude-god`

## [2.6.0] - 2026-03-11

### Added
- Burn rate prediction: estimates when you'll hit quota limit based on current velocity
- Per-project cost breakdown: shows top projects with cost, messages, and session count
- Session history: recent conversations with topic, duration, cost, and model
- Model advisor: smart tips when quota imbalance is detected (e.g. switch to Sonnet)
- Reset notifications: alerts when a quota resets (detects drop from >50% to <10%)
- Active session detection: green pulsing dot when Claude Code is running (checks JSONL file modification)
- Daily budget tracking: set a $/day target with progress bar
- README screenshots: usage and analytics views illustrated at top of README

## [2.5.0] - 2026-03-11

### Added
- File watcher on `~/.claude/.credentials.json` — auto-detects `claude login` and connects without manual retry
- Keyboard shortcuts: `⌘1` Usage tab, `⌘2` Analytics tab
- Accessibility: VoiceOver labels on quota cards, stat cards, reset timer, progress bars
- Native tooltips on daily usage bars (cost, messages, tokens on hover)
- Total row in Models section (tokens + cost)
- Retry button directly in error cards
- Loading spinner on Analytics refresh button

### Changed
- Menu bar icon color now reflects the **worst** quota (highest utilization) instead of always the session quota
- Auto-refresh now also refreshes JSONL analytics stats
- Sparkline chart follows the daily period selector (7d/14d/30d) instead of being hardcoded to 7 days
- Quota cards show relative reset time ("Resets in 2h 31m") instead of absolute time
- High utilization precision: shows one decimal above 95% (e.g. "97.3%"), rounds to 100% above 99.5%
- Countdown hides seconds when timer is not displayed in menu bar (cleaner popover display)
- Notification threshold UX: shows "Alert at 80% used (20% left)" instead of "Remaining < 20%"
- Daily range selection (`dailyRange`) persisted via `@AppStorage` across app launches
- Sparkline fill opacity adapts to dark/light mode
- Stat card values animate with `.contentTransition(.numericText())`
- SparklineView uses `@ViewBuilder` instead of `AnyView` type erasure

### Removed
- Unused `Theme.radiusLg` design token

## [2.4.0] - 2026-03-10

### Added
- Menu bar display modes: Icon only, Session %, Timer, All quotas (configurable in Settings)
- About section with GitHub link and Report Issue button
- Independent refresh button for analytics stats
- Daily period selector: 7d / 14d / 30d segmented picker
- Interactive sparkline with hover tooltip (day label + cost)
- Session count displayed in 30-day stat card
- Empty state in analytics when no JSONL data found
- `⌘R` keyboard shortcut for refresh

### Changed
- Architecture split: extracted `AuthManager` and `UpdateChecker` from `UsageManager`
- Single-pass JSONL analysis with `filtered(since:)` for sub-period derivation (3x → 1x file scan)
- `enumerateLines` for memory-efficient JSONL processing
- Exponential backoff retry (3 attempts) for network errors and 5xx responses
- Multi-threshold notifications: user threshold + 95% emergency, persisted via UserDefaults
- Countdown timer interval adapts to menu bar display mode (1s vs 30s)
- Compact mode shows "Updated" with last refresh time
- `objectWillChange` forwarding from sub-managers via Combine

### Removed
- `KeychainHelper.swift` (unused dead code)

## [2.3.0] - 2025-07-15

### Added
- shadcn/ui-inspired design system with Theme design tokens
- Custom components: `SHCard`, `SHButton`, `SHBadge`, `SHTab`, `SHIconButton`, `SHStatCard`, `SHDivider`, `SHLabel`
- Hover effects on all interactive elements
- Sparkline chart for usage trend visualization

### Changed
- Complete UI redesign with flat, minimal, bordered aesthetic
- Consistent typography and spacing throughout

## [2.2.0] - 2025-06-20

### Added
- Dynamic menu bar icon color based on usage level (green/orange/red)
- Copy stats to clipboard
- Export to CSV
- Compact display mode toggle

### Changed
- Improved cost formatting (3 decimal places for small amounts)

## [2.1.0] - 2025-05-10

### Added
- Session analytics: daily costs, model breakdown, token usage from JSONL files
- Utilization percentage display (used %) matching claude.ai style

### Changed
- Graceful 429 handling: keeps existing data instead of showing error

## [2.0.0] - 2025-04-15

### Added
- App icon (purple gradient C)
- Auto-update checker via GitHub Releases API
- Auto-detect credentials from `~/.claude/.credentials.json`, Keychain, and environment variable

### Changed
- **Breaking**: Migrated from paid API key to OAuth usage endpoint (`/api/oauth/usage`)
- No longer requires manual API key entry — reads Claude Code's own credentials

## [1.1.0] - 2025-03-10

### Added
- Auto-refresh with configurable interval (1, 2, 5, 10 minutes or off)
- API key stored in macOS Keychain (encrypted) instead of UserDefaults
- Automatic migration from UserDefaults for users upgrading from v1.0
- Low usage notifications with configurable threshold
- Auto-refresh when rate limit reset timer expires
- Launch at login toggle (via SMAppService)
- Animated progress bars with gradient fills
- Organized settings UI with labeled sections
- Graceful handling of 429 rate limit responses
- Network entitlements for hardened runtime
- Keychain helper module

### Changed
- Improved popover layout with better spacing and typography
- Monospaced digits for all numeric displays
- Version indicator in bottom bar

## [1.0.0] - 2025-03-10

### Added
- Initial release
- macOS menu bar icon showing token usage percentage
- Token and request usage with color-coded progress bars (green/orange/red)
- Live countdown until rate limit reset
- Manual refresh button
- API key input with SecureField
- Xcodegen-based project generation
- GitHub Actions CI/CD pipeline (build + DMG on tag push)
- Landing page for claudegod.app
