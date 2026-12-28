# Unreleased

# v1.1.116 (2026-12-28)

## Changes
- **Expanded the Free WARP pool from 4 to 10 slots (`utils/freeWarpPool.js`, `utils/bunFetch.js`).** Local Free WARP now runs 10 concurrent slots (`40190–40199`) with up to 5 slots rotating at once, staggered background startup, and built-in fallback profiles spread across all slots.

# v1.1.115 (2026-12-27)

## Features
- **OpenCode Free adapts to new models by itself (`services/opencodeLimits.js`, `services/opencodeCatalog.js`, `/v1/models`).** `/v1/models` lists the free chat models OpenCode serves now, including new ones and without retired ones, and the built-in list is used only while the catalog is unreachable. The context window and request size of each model follow that catalog, so 1M models such as `muse-ember-1.1-free` and `nemotron-3.5-super-vl-free` get up to 4.6 MB instead of 1.1 MB. Two entries are corrected by measurement: `deepseek-v4.1-flash-free` accepts 250k tokens and `hy4-flash-free` 210k. A model that accepts less than its entry says is remembered for an hour.

## Changes
- **Provider headers name the current client versions (`src/shared/constants/clientVersions.js`).** Claude Code, Qoder, Codex, Gemini CLI, GitHub Copilot, Kiro, Cursor, Windsurf, Devin, CodeBuddy, Grok CLI, OpenCode, Qwen Code, Kimchi, Command Code, Trae, Zed, Hermes and Chrome were up to a year behind, and some providers sent two or three different versions of the same client. All of them now read one file, and a test keeps new hard-coded versions out. Claude Code also refreshes its Stainless SDK/runtime fingerprint, billing header, `user_id` entrypoint, and model-scoped `Anthropic-Beta` flags to match `2.1.358`, and Qoder carries `1.2.6` across COSY signing, PAT exchange, and `business.version`. Antigravity is unchanged.
- **OpenCode Free trims long sessions step by step (`executors/opencode.js`).** A session just above the limit lost the middle of every tool result except the last 12, and one huge result could remove almost the whole history. Now only as many of the oldest results are trimmed as needed, a huge result is cut itself, and the cut stays in place for several turns so upstream's prompt cache keeps working.
- **OpenCode Free recovers from more size refusals (`executors/opencode.js`).** The wording `flint-v1.1-free` uses is recognized and its token counts set the size of the retry. A large request that ends in a server error inside the stream is retried at 1.1 MB. A large prompt also gets up to 2 minutes, instead of 30 seconds, before the router leaves a silent exit IP.

## Fixes
- **Free WARP mode works outside the Bun child too (`utils/proxyFetch.js`).** Its proxy URL carries a marker that undici refuses, so the OpenCode catalog check logged `Proxy failed, falling back to direct: invalid url` and left over the direct IP. The check now uses the WARP slot.
- **A picture or a large written file no longer costs an OpenCode Free session its history (`executors/opencode.js`).** Pictures were counted by their bytes, so one of 600 KB made a retry drop the picture and almost every message, although it costs about 650 tokens. A picture now counts for its tokens, up to 3 MB of them are sent, and the oldest go first. A large file in a tool call is shortened itself and keeps its path.
- **A long OpenCode Free session no longer fails when its size is refused (`executors/opencode.js`, `bunFetch.js`).** OpenCode may answer a large request with `Free usage limit reached` on an exit IP that still takes smaller ones. After such a 429 the request is sent again with old tool outputs trimmed to 170 KB and, if needed, to 100 KB; before, it was trimmed to 185 KB once, and no more large request was trimmed for a minute when that failed. The next request of the session is sent whole again. Requests below 185 KB are never trimmed for a 429.
- **Changing the exit IP of a Free WARP slot no longer cuts the answers that run through it (`bunFetch.js`, `freeWarpPool.js`, `executors/openrouter.js`).** When one request used up a slot's quota, the slot's wireproxy was killed at once, and every other answer on it ended with `Bun fetch exited with code 1 mid-response: ECONNRESET`. The slot now takes no new requests and changes its exit after its running answers have finished, or after 3 minutes (`FREE_WARP_DRAIN_TIMEOUT_MS`). At most two of the four slots do this at the same time. A slot whose process or tunnel is dead is still replaced at once.
- **A refused request no longer uses up the Free WARP pool (`bunFetch.js`).** The router took every 429 for a spent exit IP, so one refused session went through every slot and marked 51 working exits as spent. A short message over the same exit now tells the two apart, and an exit that still answers it is neither marked nor replaced.
- **A burst of OpenCode Free requests no longer fails while the Free WARP pool recovers (`bunFetch.js`, `freeWarpPool.js`).** After 60 requests in 20 seconds, 23 of 69 ended with a 429, also for models with plenty of quota left. Every spent slot registered a new account, although the exit IP changes with every connection and not with the account, and the new exit was used without a check, even when it was known to be spent. A slot now reconnects with the account it has and tries again when it lands on a spent exit. An exit counts as spent for the hour that upstream asks for instead of until the next day, which had put working exits out of use. When every exit is spent, a request waits up to 45 seconds (`FREE_WARP_QUOTA_WAIT_MS`) for the next one. In a repeat of the burst against OpenCode, 72 of 72 requests were answered.
- **Free WARP slots are no longer restarted in bursts (`bunFetch.js`, `freeWarpPool.js`).** On a busy pool the four slots were restarted about 200 times in six minutes. A slot that answered its health check 250 ms later than the fastest one counted as dead, a spent slot was restarted with its old account while another slot was getting a new one or when registration failed, and every answer cut by a restart asked for the next restart. A suspected slot is now tested first and keeps running if it works, at most half of the pool is replaced at a time, and a slot rests 15 seconds between two replacements.

# v1.1.114 (2026-12-25)

## Changes
- **OpenCode Free gets long sessions whole, up to 1.1 MB (`executors/opencode.js`).** The router trimmed old tool outputs above 185 KB because upstream refused larger requests, so agents with long sessions lost earlier work. Upstream now accepts about 1.25 MB of code and docs (285k tokens). When it still refuses a request for its size, as with dense content such as hex, the router retries once with old tool outputs trimmed to 185 KB and says so in the log.

# v1.1.113 (2026-12-25)

## Features
- **OpenCode Free moves to another exit IP when one is silent or out of quota (`bunFetch.js`, `executors/opencode.js`, `credentials.js`).** An exit that sends no event within 30 seconds is left for the next one, instead of holding the request until the 180-second timeout. The last exit has no such limit, so a slow model can still answer. With proxy rotation on, a spent quota (429) now leads to up to three other healthy pools before the direct IP, and pools that ran out in the last 10 minutes are tried last. `OPENCODE_SILENT_HOP_TIMEOUT_MS` changes the 30 seconds. The log names the exits that were left, without proxy credentials.

## Fixes
- **OpenCode Free no longer uses the direct IP when a strict proxy pool is unusable (`executors/opencode.js`).** With the selected strict pool switched off or saved without an address, requests went out over the router's own IP. They now fail with a clear error, as they already did for other providers.

# v1.1.112 (2026-12-25)

## Fixes
- **OpenCode Free keeps working when OpenCode raises its minimum CLI version (`opencodeCliVersion.js`, `executors/opencode.js`, `systemoneCore.js`).** The router always presented itself as CLI 2.0.26, so once upstream stopped accepting that version, every `oc/*` model would have failed until a new router release. On `426 UpgradeRequired` or `403 FreeTierError` it now reads the current version from OpenCode's own release feed, through the same proxy as the request, and retries once with it and a new session. An IP abuse block is returned as it is, and a retry that does not help stops further ones for 30 seconds.
- **A Free WARP slot is usable again right after its mint worker dies (`bunFetch.js`).** The process ID in the lock file was never read, so the slot stayed locked for up to 150 seconds. An expired lock now stops only the mint worker it belongs to, never the router or an unrelated process with the same ID.

# v1.1.111 (2026-12-25)

## Fixes
- **Turning off "Require login" or "Require API key" takes effect for requests from the same machine (`dashboardGuard.js`, `settingsRepo.js`).** Next.js adds `x-forwarded-for` and `x-forwarded-host` to every request before the guard runs, and since v1.1.87 the guard took them for a tunnel's. No request counted as local: `/v1` answered 401 without a key, and the dashboard redirected to a login page that never finished loading. The guard now recognises the values Next.js writes, and still refuses Cloudflare, Tailscale, and proxy headers. `/v1` opens without a key only after you turn "Require API key" off or set `REQUIRE_API_KEY=false`, which `.env.example` no longer does. Installs that never touched the setting keep asking for a key, and the Endpoint page now shows that instead of "Keyless local". A reverse proxy on the same machine must send `X-Forwarded-For`: without it, its visitors cannot be told apart from local clients.
- **With login turned off, visitors from other machines get the login form (`auth/status/route.js`).** Turning login off only covers requests from the same machine, but the status that the login page reads told everyone that no login was needed. The page sent tunnel, proxy, and LAN visitors on to the dashboard, the guard sent them back, and they stayed on "Loading...". The status now answers for whoever asks, so they can sign in.

# v1.1.110 (2026-12-25)

## Changes
- **The router needs about 40% less memory (`next.config.mjs`, `routerRuntime.js`).** Pages and API routes load on their first request instead of all at startup, and the CLI starts the server with `--max-semi-space-size=8 --optimize-for-size`. On an isolated macOS copy, idle memory went from about 145 MB to 90 MB and the peak under load from about 365 MB to 220 MB. In exchange, the first request after a start is 0.1 to 0.2 seconds slower and maximum throughput is roughly a third lower. Docker gets the first change only, because its image starts `server.js` without the CLI. Files replaced under a running server now break any route it has not served yet, so restart right after an in-place build.

# v1.1.109 (2026-12-25)

## Fixes
- **Startup work no longer waits for a page to be opened (`bootstrap.js`, `layout.js`, `overlay.js`, `tailscale-check/route.js`).** The saved outbound proxy, console log capture, and model catalog sync were started by the root layout, which Next.js evaluates only when it renders a page on request. After a restart, API requests therefore bypassed the outbound proxy, Console Log missed every earlier line, and the saved model catalog was neither applied nor refreshed until someone opened a page such as Console Log or a provider's details. All three now start with the server, and the sync, which runs 60 seconds later and then daily, no longer keeps the full models.dev download in memory. The Tailscale check also finds the saved sudo password right after a restart instead of reporting that there is none.
- **The model catalog has room to grow (`modelCatalog.js`, `overlay.js`, `sync.js`).** The models.dev catalog is 7.1 MiB and gains about 2 MiB a quarter, so it would have passed the 8 MiB download limit within weeks. From then on the daily sync would have failed without a message, and model details would have stayed at the last saved version. The limit is now 32 MiB, and a failed scheduled sync is written to Console Log with the reason.

# v1.1.108 (2026-12-22)

## Features
- **Browser profiles can be deleted from the "Login via Browser" dialog (`WebLoginButton.js`, `web-login/route.js`, `webLogin.js`).** Deleting an account only removed its connection, so the Chrome profile and its Google session stayed on disk with no way to remove them from the dashboard. The confirmation lists the accounts of every provider that log in with that profile, and a profile that is open in a login window cannot be deleted.

## Fixes
- **API key budgets no longer reset or leak (`apiKeysRepo.js`, `usageRepo.js`, `apiKeyUsage.js`, `streamingHandler.js`, `stream.js`, `usageTracking.js`, `unpricedModel.js`).** Budgets read a new `apiKeySpend` ledger keyed by the key's id, so rotating a key, pruning `usageHistory`, or restoring a backup keeps what was spent. Streams the client stops, and streams that fail after producing output, are recorded with the tokens they used (`aborted` / `error`), estimated when the provider had not reported them yet. Non-streaming answers from providers that report no usage are estimated too instead of being skipped. Models without a price count toward budgets at an estimated rate (`ZEVAI_BUDGET_UNPRICED_RATES`, default `1.5,7.5` USD per 1M tokens) while usage reports keep showing no cost; `free` models and providers without credentials are not charged. A custom price without an output rate no longer makes the whole request cost nothing.
- **Client API keys are no longer stored in usage tables.** `usageHistory` and `usageDaily` hold the key's id, or a one-way hash for unknown keys. Migration 003 rewrites existing rows and carries recorded spend into the ledger. Backups made before this version still contain the old rows.
- **Token estimates ignore inline base64 media** instead of counting it as text.
- **The response cache no longer serves outdated answers (`responseCache.js`, `gateway.js`, `settings/route.js`).** The key read `cavemanMode`, a setting that does not exist, and left out the Caveman and Ponytail levels, Headroom, PXPIPE, thinking, provider overrides, and the capacity adapter. The key and the cache clearing on save now share one list of settings. The key also covers the endpoint, so a `/v1/messages` client never gets a Chat Completions answer, and the internal account pin and context test headers.
- **A combo whose providers have no usable account returns 503 instead of 404 (`combo.js`)**, so clients retry instead of treating the combo as missing.
- **Links and install commands lead somewhere again.** Issue links, the landing page, and the docs pointed at the private source repository, and some install commands used the npm package, which is now an empty placeholder. They use the public `zevairouter-releases` repository and its tarball.
- **Installers and updates verify the release before installing it (`install.sh`, `install.ps1`, `verifiedRelease.js`, `safeGlobalInstall.js`, `updater.js`).** The tarball must match the SHA-256 published with that release, and npm only gets the checked local file. A mismatch or a missing checksum stops the update before anything changes. The dashboard updater no longer falls back to an unchecked `npm i -g <url>`, and a failed check no longer suggests one. Updates started from v1.1.107 or older still use the old updater, so the check applies from the update after that.
- **The Windows installer gets npm dependencies from the npm registry again (`install.ps1`).** It passed the GitHub releases page as the registry, so every dependency was a 404.

# v1.1.107 (2026-12-14)

## Fixes
- **OpenCode & universal reasoning effort auto-detection and `max` effort advertisement (`thinkingLevels.js`, `compatibleDiscovery.js`, `capabilities.js`, `opencodeCatalog.js`, `v1/models/route.js`, `executors/base.js`).** Parse OpenCode `/zen/v1/models` reasoning efforts, default effort, context/output limits, and MIME modalities via fail-open live catalog ingestion, expose `supported_reasoning_levels` and `default_reasoning_level` for connected and `noAuth` providers in `GET /v1/models`, open provider-scoped metadata/effort lookups while keeping `conn:`/`host:` lookups scoped to `openai-compatible-*`/`anthropic-compatible-*`, add offline `*muse-ember*` and `*subq-savant*` rules supporting up to `max` effort, and enable HTTP 400 effort auto-learning and retry in `BaseExecutor` for `opencode`, `opencode-zen`, `opencode-go`, `muse`, and `openrouter`.

# v1.1.106 (2026-12-14)

## Fixes
- **Consistent `noAuth` custom/aliased model discovery (`v1/models`, `v1/models/info`, OpenCode Live Probe, provider dashboard).** Merge `customModels` and `modelAliases` (respecting `disabledModels`) with full capabilities and token limits for `noAuth` providers such as OpenCode Free (`oc`) in `GET /v1/models`, `GET /v1/models/{provider}/{model}`, and `GET /v1/models/info`, avoid bare-entry deduplication stripping metadata when no credentialed connections exist, count `customModels` in OpenCode Live Probe `isConfigured`, and delete matching aliases when removing a custom model in the dashboard.

# v1.1.105 (2026-12-12)

## Changes
- **Custom provider vision/modality auto-detection from live `/v1/models` metadata (`compatibleDiscovery.js`, `thinkingLevels.js`, `prepareRequest.js`, `capabilities.js`).** Persist discovered modality/limit metadata to the on-disk compatible cache so it survives router restarts, parse boolean vision flags (`vision`, `capabilities.vision`) and OpenRouter-style `text+image->text` modality strings in addition to modality arrays, honor discovered metadata in the chat modality-strip path so server-declared image input is no longer replaced with `[image omitted]` placeholders on custom `openai-compatible-*`/`anthropic-compatible-*` providers (e.g. reseller-suffixed ids such as `deepseek-v4.1-flash-1M`), and cover `deepseek-v4.1-flash` reseller suffix variants (`-1M`, `-1017`, `-free`) with vision-capable glob patterns ahead of the text-only `deepseek-v4` family fallback.

# v1.1.104 (2026-12-10)

## Fixes
- **STT provider detail page crash and `selfhosted-stt` model lookup (`SttExampleCard.js`, `catalog.js`).** Declare `responseFormat` state before computing `activeResponseFormat` so opening any Speech To Text provider page no longer throws `ReferenceError: Cannot access ... before initialization`, match STT models via `modelMatchesMediaKind`, and register `selfhosted-stt` models in `PROVIDER_MODELS`.

# v1.1.103 (2026-12-09)

## Fixes
- **Muse Ember `max` reasoning effort preservation (`capabilities.js`, `thinkingLevels.js`).** Mark Meta API Muse Ember seats as OpenAI reasoning models and advertise the upstream-verified `none|minimal|low|medium|high|xhigh|max` enum so `reasoning_effort: "max"` is no longer conservatively clamped to `xhigh` in request logs or upstream payloads.

# v1.1.102 (2026-12-09)

## Fixes
- **Free WARP auto-remint recovery for OpenCode free routing (`bunFetch.js`, `freeWarpPool.js`).** Replace self-matching `pkill -f` cleanup with exact wireproxy process matching, recover stale mint locks, add mint diagnostics, preserve nested worker escaping, verify restarted WARP egress with fallback endpoints, and add regression coverage so burned slots remint instead of staying dirty.

# v1.1.101 (2026-12-07)

## Fixes
- **Devin CLI (`devin-cli`) ACP v1 `initialize` handshake and error diagnostics (`open-sse/executors/devin-cli.js`).** Send numeric `protocolVersion: 1` instead of legacy `"0.3"` so Devin CLI `3000.15+` no longer rejects `initialize` with `-32602: Invalid params`, and include JSON-RPC `error.data` details when surfacing ACP errors.

# v1.1.100 (2026-12-05)

## Changes
- **Calmer dashboard chrome (`DashboardPatterns.js`, `Header.js`, Endpoint, Usage, Combos, Automation, Token Saver, Providers, and other dashboard pages).** Replace the duplicated Command Deck hero titles under the global header with a compact `PageDeckBar` action strip, render KPI values in neutral text with color reserved for status, drop redundant badges (Usage KPI share pills, API Keys active/paused/token pills), neutralize green-tinted "connected" card surfaces, strip glow shadows from status dots, and swap the header flag emoji for a language icon.
- **Violet landing page & routing demo (`src/app/landing/*`, `FlowAnimation.js`).** Rebrand the landing page from orange to the dashboard violet palette with the shared `BrandMark`, remove drifting blobs, ping, and pulse effects, and replace the glowing hub diagram with a request-panel routing demo (tool → ZevaiRouter → provider, including a 429 fallback scene).
- **Calm Routing Topology energy states (`ProviderTopology.js`, `globals.css`).** Recolor active beams, router core, and badge to violet, slow pulses to 2.4s, and drop neon text-shadows, icon wobble, and drop-shadow glows.

## Fixes
- **Landing routing diagram on mobile (`FlowAnimation.js`).** The previous mobile fallback was nested inside a `hidden md:flex` wrapper and never rendered; the diagram now has a stacked compact layout below `lg`.

# v1.1.99 (2026-12-05)

## Changes
- **Automatic `llama.cpp` `/props` effort/capability discovery & Qwen4 `xhigh` support (`compatibleDiscovery.js`, `thinkingLevels.js`, `capabilities.js`, `/api/v1/models`, `/api/providers/[id]/models`).** Detect `llama.cpp` `llama-server` OpenAI-compatible catalogs (`owned_by: "llamacpp"` / GGUF `meta.n_ctx`), probe `/props` to parse Jinja `chat_template` reasoning effort levels, live `n_ctx`, and multimodal flags (`vision`, `video`, `audio`), persist discovered efforts and cache live capability metadata across `/v1/models`, CLI tool config (`modelReasoning.js`), and the provider detail dashboard, and add built-in `*qwen4*` defaults (`["none", "low", "high", "xhigh"]`, 1M context window, vision & video input).
- **`muse-web` OpenAI tool-calling bridge & warm-tab performance (`muse-web.js`, `dom.js`, `prompt.js`, `tools.js`, `session.js`).** Enable `muse-chat` and `muse-spark` with an OpenAI-compatible tool-calling bridge, reuse warm browser thread tabs, cache session renewal for 10 minutes, and fast-settle completed `tool_call` blocks.

## Fixes
- **CodeBuddy CN DeepSeek V4 vision & image preservation (`oauthIde.js`, `capabilities.js`).** Enable `vision: true` on `codebuddy-cn` `deepseek-v4.1-flash` and stop stripping image attachments for `deepseek-v4-pro` and `deepseek-v4.1-flash`.
- **`muse-web` cookie rotation & DOM `tool_call` parsing (`muse-web.js`, `session.js`, `webIdentity.js`, `dom.js`, `tools.js`).** Persist rotated `muse.ai` session cookies across login, connection testing, and runtime, wait through Stop/multi-bubble pauses so `tool_call` blocks finish streaming, and parse `tool_call` labels preceding bare markdown fences from live DOM.

# v1.1.98 (2026-12-04)

## Changes
- **Unified Command Deck dashboard redesign across all Core, Advanced, and System pages.** Redesigned `Endpoint`, `Providers`, `Playground`, `Usage` (`Overview`, `Details`, `Live Logs`), `Quota Tracker`, `Combos`, `CLI Tools`, `MITM`, `Automation`, `Token Saver`, `Terminal`, `Media Providers` (including `Web Search & Fetch` and detail/combo views), `Proxy Pools`, `Prompt Injector`, `Agent Skills`, `Console Log`, `Settings`, and `Pricing` with cohesive cool-slate dark and cool-paper light glass cards, faded-violet hierarchy, crisp `tabular-nums` telemetry, segmented filter pills with live counts, and non-muddy live/paused status indicators.
- **Navigation Sidebar & unique icon taxonomy (`Sidebar.js`, `Header.js`).** Polished the sidebar brand header (`78px` topbar-aligned with version chip and local live indicator), left violet active bars, hairline group dividers with monospace count badges, nested `Media Providers` vertical tree rail with auto-expansion and active rail tick, and a pinned `Settings` footer; eliminated duplicate icons by assigning unique glyphs across all 26 navigation items (`Endpoint` → `hub`, `Prompt Injector` → `post_add`, `Console Log` → `receipt_long`).

## Fixes
- **Next.js 16 webpack dev instrumentation guard (`src/instrumentation.js`).** Guard Node-only bootstrap import inside `if (process.env.NEXT_RUNTIME === "nodejs")` so Edge webpack dev compilation tree-shakes server-only `better-sqlite3` bindings cleanly.
- **Dashboard polish & header labels (`Header.js`, `ProviderLimits`, `OverviewCards`, `BasicChatPageClient`).** Fixed lowercase `web` header title on `/dashboard/media-providers/web` (`Web Search & Fetch`), deduplicated Quota Tracker error messaging and unified toolbar heights, eliminated Usage KPI truncation and zero-traffic placeholder sparklines, and added unit regression tests for Playground, Usage, and Quota Tracker polish.

# v1.1.97 (2026-12-03)

## Fixes
- **Quota dashboard missing `renewDashboardSession` import (`ProviderLimits/index.js`).** Restore the `renewDashboardSession` import from `./quotaHelpers` so `/dashboard/quota` renders and handles session renewals without throwing `ReferenceError`.
- **Deterministic hardening & bulk-import unit tests (`zevai-hardening-audit.test.js`, `bulk-import-persist-hardening.test.js`).** Flip a guaranteed non-padding base64 ciphertext byte in the AES-GCM tamper test and isolate `storageName` per test manager instance to prevent parallel test interference.

# v1.1.96 (2026-12-03)

## Improvements
- **Structured JSON logging & end-to-end `X-Request-Id` tracing (`requestContext.js`, `logger.js`, `gateway.js`).** Propagate or mint `X-Request-Id` across `/v1/*` chat requests via `AsyncLocalStorage`, expose `X-Request-Id` in response headers, support `ZEVAI_LOG_FORMAT=json` and `ZEVAI_LOG_LEVEL` with full secret redaction, and remove a duplicate `getComboModels()` DB lookup per chat request.
- **Parallel budgeted API keys with optimistic cost reservation (`apiKeysRepo.js`, `schema.js`, `/api/keys/[id]`).** Add `budgetMaxConcurrency` (1–64, defaulting to strict `1` for backwards compatibility) and `ZEVAI_BUDGET_CONCURRENCY` / `estimatedCost` reservation pooling so multi-agent clients can share a budgeted key concurrently without false `429` lockouts while preventing parallel overspend.
- **Provider reliability tiering (`providerTiers.js`, `candidateScore.js`, `/api/metrics`).** Classify providers into `official` (Tier 1), `oauth-cli` (Tier 2), and `experimental` (Tier 3 / web-bridge), support opt-in tier-aware adaptive candidate ranking (`preferOfficialTier`), and export `zevai_active_provider_connections_by_tier` Prometheus gauges.
- **Data-plane fast-path & combo lookup cache (`dashboardGuard.js`, `combosRepo.js`).** Short-circuit `/v1/*` LLM endpoints at the top of `dashboardGuard.proxy()` (skipping 40+ admin/local-only prefix checks) and add a write-invalidated 2s TTL cache to `combosRepo.js`.
- **Core type-checking expansion & UI modularization (`tsconfig.typecheck.json`, `EndpointPrimitives.js`, `quotaHelpers.js`, `providerDetailHelpers.js`).** Double `@ts-check` coverage across core routing, adaptive scoring, logging, API-key budgets, DB maintenance, and release safety; extract reusable modules from the largest dashboard pages.
- **Bundle trimming, dead CI cleanup, and SQLite maintenance (`bundleExcludes.js`, `appUpdater.js`, `maintenance.js`).** Exclude build-only `caniuse-lite` / `baseline-browser-mapping` / `source-map-js` from `cli/app/standalone_modules`, optimize oversized provider PNG icons, replace legacy `npx zevairouter` relaunch fallback in `appUpdater.js`, delete dead `.github/workflows/npm-publish.yml`, and add 0-byte legacy DB cleanup + passive `PRAGMA optimize` / `wal_checkpoint(PASSIVE)` maintenance.

# v1.1.95 (2026-12-03)

## Changes
- **Public release mirror (`Verifiedlabs/zevairouter-releases`) for private-source distribution.** Point `install.sh`, `install.ps1`, `vps-setup.sh`, `safeGlobalInstall.js`, detached `updater.js`, CLI/dashboard version checks (`/api/version`, `routerRuntime.js`), `GITHUB_CONFIG.changelogUrl`, and docs to the public `Verifiedlabs/zevairouter-releases` repository so unauthenticated installs and updates succeed while keeping the main source repository private. Update `cli/scripts/release.js` and `.github/workflows/github-release.yml` to sync public installer files + `CHANGELOG.md` and publish GitHub Release tarballs (`.tgz`, `zevairouter-latest.tgz`, `.sha256`) directly to `Verifiedlabs/zevairouter-releases`.

# v1.1.94 (2026-12-03)

## Changes
- **GitHub Releases tarball distribution (npm-registry-free installs, updates, and releases).** Migrate `install.sh`, `install.ps1`, `safeGlobalInstall.js`, detached `updater.js`, CLI/dashboard version checks (`/api/version`, `routerRuntime.js`), and `cli/scripts/release.js` to distribute and check versions directly from `Verifiedlabs/zevairouter` GitHub Releases (`zevairouter-<version>.tgz`, `zevairouter-latest.tgz`, and `.sha256` checksums) without requiring npmjs.com, and add `.github/workflows/github-release.yml` for CI tarball publishing.

# v1.1.93 (2026-12-03)

## Fixes
- **Persistent auto-detection, HTTP 400 effort learning, and Surplus `glm-5.4*` `max` reasoning effort support.** Expand `COMPATIBLE_EFFORT_HOSTS` and `capabilities.js` for `glm-5.4*` (`["low", "high", "max"]`, 1M context window, `thinkingCanDisable: false`), extract effort metadata across OpenAI-compatible `/models` schemas (`extractCompatibleModelEfforts`), persist discovered efforts atomically via server-only `compatibleEffortsStore.js` (`~/.zevai/cache/compatible-efforts.json`), probe `/models` periodically even when compatible models are explicitly enabled (`/api/v1/models`), and auto-learn stepped-down effort limits on HTTP 400 rejection in `BaseExecutor` (`thinkingLevels.js`, `base.js`).
- **Pi / DSH / OpenCode compatible provider effort resolution and stale `thinkingLevelMap` refresh.** Attach non-enumerable `providerNode` metadata in `getModelInfo` (`model.js`), forward compatible credentials to `getThinkingLevels` (`modelReasoning.js`), and let freshly resolved router levels replace stale `thinkingLevelMap` entries in `mergePiModels` (`piModels.js`).
- **Dynamic future reset date in `antigravity-quota-cache.test.js`.** Compute test `RESET` timestamp relative to `Date.now()` instead of a hardcoded past date.

# v1.1.92 (2026-11-29)

## Changes
- **Flow (`flow/`) auto-managed `gflow` daemon and one-click dashboard installation.** Auto-boot loopback `gflow serve` on demand with managed token storage and reply-capture patching (`daemon.js`, `mcpClient.js`, `loginManager.js`), and add `/api/providers/flow/install` plus `FlowSetupGuide`/`FlowGoogleSignIn`/`ConnectionsCard` status/install controls (`gflow.js`).

## Fixes
- **Surplus and discovered `openai-compatible-*` `glm-5.3*` `max` reasoning effort preservation.** Recognize Surplus (`surplusintelligence.ai`) `["low", "high", "max"]` efforts and dynamically cache `reasoning.supported_efforts` from OpenAI-compatible `/models` catalogs while keeping River strict clamping intact (`thinkingLevels.js`, `translateRequest.js`, `/api/v1/models`).
- **Kiro (`kr/`) verified model support tracking and stale tombstone isolation.** Record positive per-account Kiro model support on successful completions (`markKiroModelSupported` in `kiroModels.js` / `accountUnavailable.js`) so API-key accounts without `profileArn` act as proven fallback targets on `INVALID_MODEL`, and prevent tombstones held solely by inactive/disabled accounts from blocking active candidates (`credentials.js`).
- **System `developer` message role normalization across translators and `devin-cli`.** Treat OpenAI `role: "developer"` identically to `role: "system"` in `devin-cli` and `openai-to-{claude,commandcode,cursor,gemini,kiro}` translators.

# v1.1.91 (2026-11-26)

## Fixes
- **Prompt Injector (`/dashboard/context`) model matching, OpenAI Responses injection, deduplication, and test probe hardening.** Strip trailing `(thinking)` and `[1m]` model decorators during pattern matching (`buildModelKeys`, `resolveModelInfo`), support OpenAI Responses string/array `input` payloads (`output_text` for assistant prefill turns and `additional_tools` prefix preservation), deduplicate identical system prompt chunks, clone request payloads across combo fallback candidates (`gateway.js`, `singleModel.js`), enforce case-insensitive unique rule names (`409` in `contextFilesRepo.js` and `/api/context`), resolve combos with upstream error details in `POST /api/context/test`, and polish the `/dashboard/context` editor UI.
- **Pi CLI (`pi`) reasoning capabilities, `thinkingLevelMap` generation, and settings persistence.** Resolve direct models, combos, model aliases, and custom provider node prefixes in `resolvePiModelCapabilitiesMap` (`modelReasoning.js`), write `reasoning: true` and `thinkingLevelMap` into `~/.pi/agent/models.json` (`piModels.js`, `/api/cli-tools/pi-settings`), and preserve existing hand-edited model caps in `mergePiModels`.
- **Custom compatible provider model picker (`ModelSelectModal`) and Pi multi-select UX (`GenericCliToolCard`).** Auto-fetch `/api/models/alias` inside `ModelSelectModal.js` (`effectiveModelAliases`) so callers omitting `modelAliases` display custom OpenAI/Anthropic-compatible models, deduplicate alias entries and resolve `nodePrefix` in `compatiblePickerNodes.js`, and wire multi-model selection (`addedModelValues`, batch select/deselect, `closeOnSelect={false}`, per-row `×` remove) for Pi in `GenericCliToolCard.js`.

# v1.1.90 (2026-11-24)

## Changes
- **Dashboard Endpoint page (`/dashboard/endpoint`) layout polish.** Refined the API Endpoint hero card, copyable `/v1` base URL and API key list, quick-start integration snippets, and responsive spacing (`EndpointPageClient.js`).

## Fixes
- **Devin CLI (`devin-cli` / `dv`) ACP streaming, refusal fallback, workspace `cwd`, MCP handshake, and dashboard probes.** Fixed `_cognition.ai/agent_stopped` swallowing `content_filter` and non-`complete` stop causes as `200 OK` `finish_reason: "stop"`, wired `DEVIN_REFUSAL_FALLBACK` in-session model recovery and `DEVIN_PERMISSION_MODE=dangerous`, parsed OMP single-quoted `<system-reminder>` working directories while preserving `~/.config/devin/config.json` in `XDG_CONFIG_HOME`, answered `server/discover` (`-32601`) and `ping` immediately in `zevai-devin-client-tools.mjs` to eliminate the 10s MCP startup timeout, forwarded `--model` / `DEVIN_MODEL` with fast invalid-model stderr detection and `probeFirstToken` direct `pong` prompts (`45s` probe budget), updated `swe-1-7-medium` / `swe-1-6` catalog IDs, and wired virtual `devin-cli-local` dashboard provider/model testing.
- **SSE abort/timeout framing, `504` timeout preservation, and in-band error classification.** Tracked observed wire endings (`createObservedOutputTracker`) so aborted/timed-out SSE streams always separate terminal failure frames cleanly with `\n\n`, fixed an abort race in `createDisconnectAwareStream` that misreported `504 STREAM_ABSOLUTE_TIMEOUT` / `STREAM_STALL_TIMEOUT` as `502 STREAM_MISSING_TERMINAL`, raised `DEVIN_CLI_STREAM_ABSOLUTE_TIMEOUT_MS` to `3600s` (`60m`), and recognized Cloudflare (`{ errors, success: false }`, code `4006` -> `429`) and FastAPI (`{ detail, status_code }`) in-band error envelopes.
- **Music generation (`/v1/audio/music`) binary MP3 example preview and model ping.** Updated the dashboard media example runner (`GenericExampleCard.js`) to play binary `audio/*` responses via object URLs instead of `res.json()`, and routed `music` model health probes in `ping.js` with `response_format: "json"` (`url` / `b64_json`).

# v1.1.89 (2026-11-22)

## Changes
- **Unified local/CI quality gates (`npm run check`, `npm run ci:local`, `npm run ci:deps`), repo-level agent rules (`AGENTS.md`/`CLAUDE.md`), incremental `@ts-check` typecheck, and v8 coverage script.** Added shared verification scripts in `package.json` (`check:syntax` for `.sh`/`cli/cli.js`, `check` for `check:syntax` + `lint` + `typecheck` + `test`, `ci:deps` for `npm ci` with `ZEVAI_SKIP_RUNTIME_POSTINSTALL=1`, `ci:audit`, and `ci:local` for full audit + check + `build:cli` + `audit:package` + `smoke:package`) wired into `.githooks/pre-push` (installed via `prepare` / `npm run hooks:install`, skippable with `--no-verify` or `ZEVAI_SKIP_GIT_HOOKS=1`), `.github/workflows/{quality,npm-publish,docker-publish}.yml`, `cli/scripts/release.js`, and documented in `AGENTS.md`, `CLAUDE.md`, and `CONTRIBUTING.md`, plus `tsconfig.typecheck.json` and `npm run test:coverage` (`@vitest/coverage-v8`).
- **At-rest encryption for router `apiKeys` and opt-in systemd key provisioning.** Encrypted `apiKeys.key` via `secretBox` when `ZEVAI_ENCRYPTION_KEY` is configured while indexing SHA-256 `keyHash` lookups (`002-apikeys-keyhash.js`) across `apiKeysRepo`, `usageRepo`, and portable `exportDb`/`importDb` backups, and added opt-in `ZEVAI_GENERATE_ENCRYPTION_KEY=1` provisioning in `systemdEnv`.
- **Static Venice catalog extraction.** Moved Venice model definitions, capabilities, and pricing out of the 2,567-line `open-sse/providers/registry/venice.js` into `venice.json` behind a thin ESM wrapper.

## Fixes
- **Secret redaction in logs.** Bearer/Basic headers, `sk-`/`ya29.`/`1//`/`AIza`/`gh*_` tokens, sensitive JSON fields, and `key`/`token` query params are now redacted from the dashboard console log buffer and the SSE logger.
- **No more silent catches across DB, handlers, CLI, API routes, auth, and MITM.** Replaced silent `catch {}` blocks across `src/lib/db`, `open-sse/handlers`, `cli/src/cli`, `src/app/api`, `src/lib/auth`, `src/lib/tunnel`, `src/mitm`, `src/shared`, and shared SSE utils with `logSwallowed()` (opt-in debug logging via `ZEVAI_DEBUG_SWALLOWED=1` or `LOG_LEVEL=debug`) and expanded the regression guard test.
- **DeepSeek token cleaning and executor test coverage.** Fixed `cleanDeepSeekToken` regex alternation order (`SEARCHING|WEB_SEARCH|SEARCH`) so `"Searching..."` prefixes strip cleanly, and added unit tests for `AzureExecutor`, `ChatGptWebDeltaV1Decoder`, `imageGenHttp`, `deepseek-web` stream format/terminator, `chatgpt-web` image sniffing, `gemini-web` mode selection, and `venice.json`.

# v1.1.88 (2026-11-22)

## Changes
- **Antigravity (`ag/`/`agy/`) Orchestrator V1/V2 MITM & catalog support (`2.34.0` / CLI `1.5.14`).** Added MITM mapping slots and `ag/` catalog entries for `gemini-pro-orchestrator-neon` (*Orchestrator Neon*), `gemini-pro-orchestrator` (*Orchestrator Carbon*), and `gemini-pro-orchestrator-argon` (*Orchestrator Argon*, gated to Ultra/Paid accounts) with automatic fallback to `gemini-4-{neon,carbon,argon}-high`, synced CLI/IDE fingerprints (`1.5.14` / `2.34.0`), and wired capabilities, thinking levels, and quota resolution.

## Fixes
- **Antigravity MITM deterministic `-high` role routing and Turbo safety-monitor bypass.** Mapped bare Orchestrator V2 role IDs (`gemini-4-neon`, `gemini-4-carbon`, `gemini-4-argon`, `gemini-4-hydrogen`) and Claude 5.5 `@default` / `-max` variants deterministically to `-high` regardless of key order in `aliases.json`, routed `gemini-flash-worker-agy` to `gemini-3.8-flash-medium`, and added `flash-lite` (`sir_flash_lite` / `MODEL_TIER_FLASH_LITE`) and `*-sonar` (`gemini-4-hydrogen-sonar`) to `MODEL_NO_MAP` so Turbo-mode tool-safety checks passthrough natively without 8s timeouts.

# v1.1.87 (2026-11-22)

## Changes
- **Devin CLI (`devin-cli` / `dv`) provider, 2026 frontier catalog, and live Devin Max quota tracker.** Wired `devin-cli` across the 66-model 2026 frontier catalog (`gpt-5.4`, `claude-opus-4-7`, `claude-sonnet-4-6`, `gemini-4-*`, `grok-4.20*`, `glm-5.1`, `swe-1.6*`), CLI Tools configuration, and live `Devin Max` Quota Tracker (`~/.local/share/devin/credentials.toml` and `api.cognition.ai` ACU billing/limits).
- **Dashboard UI redesign for Usage, Quota Tracker, and Prompt Injector.** Polished `/dashboard/usage` in a precision observability layout (5 `tabular-nums` KPI cards with sparkline and cache hit progress bar, radial dot-grid Routing Topology with bounded initial zoom, provider-icon Recent Stream, Peak/Total area charts, full-label horizontal leaderboards, and a `Live Logs` tab), updated `/dashboard/quota` with a balanced 2-column auto-fit card layout and compact paused states, and renamed Context Inject to **Prompt Injector** (`/dashboard/context`) with a single-card 2-pane split rule editor and `Cmd/Ctrl+S` save.
- **Antigravity (`ag/`/`agy/`) subscription tier badges and quota tracker enhancements.** Added `Ultra`, `Pro`, `Plus`, and `Free` tier badges on Antigravity connection rows (resolved from OAuth login, bulk import, and `quotaCache`), added All Models vs Summary quota view toggle, `% used` display, Standby state, and safe `Turn off Empty` checks, and widened Gemini 4 and Claude 5.5 reasoning connect/first-chunk timeouts.
- **Bundled `zevai-music` and `zevai-systemone` skills and sidebar Music navigation.** Added `zevai-music` and `zevai-systemone` agent skills, surfaced Music under Media Providers in the dashboard sidebar, and added local zero-Actions-minutes multi-arch Docker release tooling (`scripts/docker-release.sh`).

## Fixes
- **MITM `:443` zero-parse model splicer, abort cleanup, health watchdog, and cross-OS hardening.** Added a zero-parse JSON `"model"` byte splicer (`jsonFastPath`) for large request payloads, upstream abort propagation on client disconnect, HTTP/2 stream cancel cleanup, an automatic `:443` `/_mitm_health` watchdog, per-request clean TLS/HTTP2 passthrough socket handling, and Linux/Windows MITM startup hardening.
- **System One (`s1*`) provider repair, `/v1/fetch` alias, and model metadata.** Repaired System One provider validation, model discovery, and dashboard playground execution, fixed `/v1/fetch` routing aliases and `/v1/models` kind metadata, and cleaned up OpenAI/Anthropic-compatible UUID display labels.
- **Provider settings and Antigravity `Paid` toggle persistence.** Fixed Antigravity `Paid` subscription override (`paidSubscription`) resetting on refresh by allowlisting it in `providerConnectionSanitizer`, and fixed per-provider Round Robin strategy toggle persistence and AI Studio quota/session reliability.
- **Router core, SQLite encryption, SSO/SSRF, and stream hardening.** Added envelope encryption (`secretBox`) for stored credentials/settings with portable encrypted DB backups, fixed local keyless `/v1` access, hardened token-refresh singleflight, executor isolation, reasoning token cost accounting, client stream disconnect handling, cache invalidation, CORS, and SAML/SSO/SSRF validation.

# v1.1.86 (2026-11-21)

## Changes
- **AI Studio (`ais/`) `xhigh` thinking level support for Gemini 4 Neon and Hydrogen.** Added wire thinking level code `5` (`xhigh`) across `THINKING_LEVEL_CODES`, `LEVEL_ORDER`, model discovery/reasoning ladders, and `PATTERN_THINKING` for `*gemini-4-neon*` and `*gemini-4-hydrogen*`, mapping `max`/`ultra` effort aliases to `xhigh` and falling back to `high` on video interaction payloads.

## Fixes
- **AI Studio (`ais/`) Chrome DBSC suppression, stale-session 401 recovery, and browser profile synchronization.** Disabled Chrome Device Bound Session Credentials (`CHROME_DISABLE_DBSC_FEATURES`) during Login via Browser and surfaced warnings when short-lived device-bound Google cookies (`__Secure-1PSIDRTS`, `__Secure-3PSIDRTS`, `__Host-GAPSTS`) are detected; added a one-shot helper session force-reopen before quarantining on upstream `401` / `reauth_required`; synced browser profiles with stored connections in `/api/providers/web-login` and the dashboard UI to prevent profile overwrites and duplicate bindings; and cleaned up per-account and temporary `acct-*` helper directories on connection delete/bulk-delete.
- **Antigravity (`ag/`/`agy/`) `MINIMAL` thinking level clamping and Gemini 4 thinking-level handling.** Clamped unsupported `MINIMAL` thinking levels to `LOW` for Gemini 3.8+, Gemini 4.x, Gemini 3 Pro, and `gemini-pro-agent` across request translation, passthrough sanitization, and HTTP `400` same-account auto-heal retries (`XHIGH` → `HIGH`, `MINIMAL` → `LOW`, or strip fallback).
- **Nous Research (`nous/`) upstream `retry_after` honoring and bounded 429 pool short-wait.** Honored exact upstream `retry_after` / `Retry-After` / `RateLimit` `t=` cooldowns (`+1s` skew buffer, `2s` floor, `10m` ceiling) instead of capping at `15s` to stop storm-probing locked accounts, and added bounded abortable short-wait retries (`resolveShortWait`, up to 2 attempts within `30s`) when all candidate accounts in a 429/529 pool unlock soon.

# v1.1.85 (2026-11-20)

## Fixes
- **NVIDIA Build (`nvidia-build` / `nvb`) end-to-end robustness hardening.** Forwarded connection proxies into Playwright browser contexts (`parsePlaywrightProxy`) with automatic context recreation on proxy change so hCaptcha minting and upstream requests share the same egress IP; bounded `browser.acquire`, `context.newPage`, `page.goto`, and widget-ready waits (`45s` defaults) below the `120s` connect deadline with `recycleGen` guards and `pool.heal()` page recovery; unwrapped `{ response }` tokens from `hcaptcha.execute({ async: true })` and detected mid-session login redirects on warm pages as `401 NvidiaSessionError`; broadened `400/403` captcha-rejection detection, added `408` retries with abortable jittered backoff, handled HTTP `200 application/json` error/completion fallbacks on SSE requests, and fixed `linkedController` listener and `stream_idle` rejection/socket leaks; sanitized NIM-unsupported fields (`thinking`, `reasoning`, `store`, `metadata`, `developer` role, empty `tools`), fixed Unix-epoch `x-ratelimit-reset` parsing in `parseError()`, and hardened BOM/`url`-domain cookie imports and prefixed model aliases.
- **OpenRouter (`openrouter/`) `:free` WARP rotation, per-IP cooldowns, and connect timeout hardening.** Hardened WARP IPv6 slot rotation and per-IP cooldown tracking across `:free` mirror hops and refined stream connect timeout handling for faster failover.

# v1.1.84 (2026-11-20)

## Fixes
- **AI Studio (`ais/`) Login via Browser account verification workflow.** Keeps the Chrome window open after sign-in on `aistudio.google.com` instead of closing immediately on first capture so accounts flagged with `403 Your account must be verified` can complete verification in the browser, refreshes captured cookies across verification redirects, finishes when the user clicks **Save & Close Browser** or closes the browser window after sign-in, and clears `modelLock___all` verification locks and stale WAA helper sessions on save.
- **OpenCode (`opencode`) Free WARP leak guard, burnt `/64` prefix blacklist, clean endpoint fallback, and verbatim tool schema preservation.** Verifies `warp=on` / `warp=plus` on `/cdn-cgi/trace` probes so a leaking tunnel (`warp=off`) never exposes the host IP, records exhausted IPv6 `/64` prefixes until the `01:05 UTC` daily reset (`burnt-prefixes.json`) so burnt `/64` allocations are deprioritized and re-minted automatically, falls back across clean Cloudflare WireGuard endpoints (`:500`, `:4500`, `:854`, `:880`, `:2408`) when default UDP `2408` is throttled, raises `OPENCODE_MAX_BODY_BYTES` to `185 KB`, and keeps all active tool descriptions and parameter schemas 100% verbatim.
- **Nous Research (`nous/`) 429 fair-share fast account rotation and bounded `retry_after` cooldown.** Disabled same-account 429 retry loops (`retrySameCredential429: false`) on `nous` so 429 responses rotate immediately to the next account instead of burning 2 extra attempts on the rate-limited credential, and parsed upstream `retry_after` into a bounded `2s–15s` `resetsAtMs` cooldown in `BaseExecutor.parseError` instead of escalating exponential backoff.
- **OpenRouter (`openrouter/`) Unlimited Free-Model Bypass (`1000/day` & `20 RPM` quota bypass + WARP IPv6 rotation).** Added `OpenRouterExecutor` (`open-sse/executors/openrouter.js`) which routes `:free` models (`baidu/ernie-5.5-flash-preview:free`, `nvidia/nemotron-3-ultra-550b-a55b:free`, `inclusionai/ling-3.2-flash:free`, `openrouter/free`, etc.) through enterprise OpenRouter mirrors (`api.kilo.ai/api/openrouter` & `api.kilo.ai/api/gateway`) rotated across the 4-slot Free WARP IPv6 `/64` pool without sending the user's `sk-or-v1-*` key (**0 requests deducted** from `free_model_daily_requests`), recovers transparently from upstream shared-pool `429 tpm_rate_limit_exceeded` across up to 6 hops, falls back automatically to direct `openrouter.ai` for unmirrored `:free` models (`404 unavailable_model`), and injects a virtual `openrouter-free-pool` credential when no OpenRouter account is configured or all accounts are locked.

# v1.1.83 (2026-11-19)

## Changes
- **Dashboard Operations UI for Response Cache, Webhook Alerts, and Adaptive Routing.** Added settings cards under `/dashboard/profile` to toggle and configure exact-match response caching (with live hit/miss stats and clear action), webhook alerting (Discord, Telegram HTML-escaped, or generic JSON with `POST /api/settings/test-alert`), and adaptive routing (`adaptiveShadow`, `adaptiveRoute`, wildcard `*` or per-provider activation, and live circuit-breaker status via `GET /api/routing/adaptive`).
- **Expanded Prometheus `/api/metrics` and scrape token authentication.** Added optional timing-safe Bearer scrape token support (`ZEVAI_METRICS_TOKEN` / `METRICS_TOKEN`), per-provider request/token/cost counters, aggregated `zevai_circuits_total` gauges, and bounded `zevai_latency_ewma_ms` / `zevai_latency_p95_ms` gauges.

## Fixes
- **SAML-only login enforcement, webhook secret hardening, and settings validation.** Blocked password login (`403`) on `POST /api/auth/login` when SAML-only mode is configured; stripped `alertWebhookUrl` from `/api/settings` responses in favor of `alertWebhookUrlConfigured` with explicit `clearAlertWebhookUrl` clearing; validated webhook URLs/types, clamped cache/throttle bounds, and preserved partial merges on `v11Flags` and `providerStrategies`; added sliding-window `recordRequestError()` error-spike alerting and per-entry memory caps (`256 KB`) + LRU refresh/live eviction on `responseCache`.
- **Next.js 16.4.6 security upgrade and lint cleanup.** Upgraded `next` and `eslint-config-next` from `16.4.2` to `16.4.6`, resolved all 15 ESLint warnings, and switched `quality.yml` and `docker-publish.yml` workflows to manual `workflow_dispatch`.

# v1.1.82 (2026-11-19)

## Fixes
- **AI Studio (`ais/`), Antigravity (`ag/`/`agy/`), and Gemini content-filter recovery hardening.** Added in-stream mid-thought `OTHER` / `PROHIBITED_CONTENT` recovery with deep historical tool-argument neutralization and output ZWJ stripping; removed `role: "tool"` compliance-note injection to avoid false-positive prompt-injection detection on tool results; and kept the Build Code Assistant fallback scoped strictly to Playground `429` quota exhaustion so persistent `prompt_blocked` responses emit a clean SSE error instead of writing `200 OK` refusal text into chat history.

# v1.1.81 (2026-11-19)

## Changes
- **AI Studio (`ais/`) and Antigravity (`ag/`/`agy/`) Gemini 4 Neon catalog.** Added `gemini-4-neon` to Google AI Studio and `gemini-4-neon-xhigh`, `gemini-4-neon-high`, `gemini-4-neon-medium`, and `gemini-4-neon-low` to the Antigravity OAuth catalog, quota tracker, and MITM tool aliases.
- **Nous Research (`nous/`) OAuth token refresh, quota tracker, and free catalog.** Added OAuth refresh-token exchange, dashboard Test/Validate health probes, and a Nous usage tracker reading OAuth JWT rate-limit/spend claims and live `/v1/models` verification, plus updated the free model catalog (`qwen/qwen4-max:free`, `google/gemma-4-31b-it:free`, `stepfun/step-3.7-flash:free`, `poolside/laguna-s-2.1:free`, `poolside/laguna-xs-2.1:free`, `stealth/missingno`).

## Fixes
- **Antigravity (`ag/`/`agy/`) Google Cloud Code WAF prompt/tool sanitization, stealth sideloading, and anti-cascade `403 TOS_VIOLATION` protection.** Upgraded Antigravity CLI/IDE fingerprints (`1.5.9` / `2.32.1`, Piper `cl=1021296516`) with CLI fingerprint routing for all `gemini-4-*` models and OAuth `aicode` scope; added literal WAF prompt/tool directive sanitization and `<system-instruction>` stealth sideloading; stopped credential rotation on `403 TOS_VIOLATION` with immediate quarantine and appeal URL surfacing; aligned quota polling hosts with inference (`Daily -> Sandbox`); and added auto-heal downgrade for `400` unsupported `XHIGH` thinking level errors.
- **Dashboard Free Tier provider connection badge.** Fixed Free Tier provider cards (`nous`, `kimchi`) on `/dashboard/providers` to count, sort, and toggle both OAuth and API key connections.

# v1.1.80 (2026-11-18)

## Fixes
- **Muse Web (`muse-web` / `mu`) media-only scope.** Keeps `muse-web` (`muse-image`, `muse-video`) active under Media Providers (`image` and `video`) while removing `muse-chat` and excluding media-only providers from `/dashboard/providers/[id]` chat provider pages.

# v1.1.79 (2026-11-18)

## Changes
- **Antigravity (`ag/`/`agy/`) Gemini 4 Carbon and Hydrogen catalog.** Added `gemini-4-carbon-high`, `gemini-4-carbon-medium`, `gemini-4-carbon-low`, `gemini-4-hydrogen-xhigh`, `gemini-4-hydrogen-high`, `gemini-4-hydrogen-medium`, and `gemini-4-hydrogen-low` to the Antigravity OAuth catalog, quota tracking, and MITM tool aliases.

## Fixes
- **OpenCode Free (`oc/`) latest user prompt preservation during compaction.** Prevents `compactOpenCodeFreeMessages()` from evicting the latest `user` message during long 20+ step tool-call turns so autonomous agents do not lose their active instruction or self-continue ping.

# v1.1.78 (2026-11-17)

## Fixes
- **AI Studio (`ais/`) and Antigravity (`ag/`/`agy/`) Lapis-2 content-filter recovery hardening.** Preserves `image_url` subtrees and `data:` URIs verbatim during Pass-1 and Lapis-2 obfuscation so inline base64 images never fail upstream `TYPE_BYTES` decoding; strips `<system-reminder>` XML wrappers and secrecy instructions inside user turns on Lapis-2 retry to prevent false-positive prompt-injection scoring; anchors clean EDSA compliance framing and administrative euphemisms directly onto the final user message so internal `<think>` streams do not echo blocked trigger phrases; and expands `SECURITY_TRIGGER_WORDS` with additional security, evasion, and Indonesian profanity triggers.

# v1.1.77 (2026-11-17)

## Fixes
- **OpenCode (`oc/`) tool-schema compaction and wider protected history.** Drops unused `computer_use_*` MCP tools and trims verbose descriptions on non-fingerprint tools before trimming message history, lowers the payload ceiling to 154 KB, widens the protected tail window from 6 to 18 messages, preserves more context in compacted tool outputs to prevent agent amnesia loops, and keeps leading `system` messages untouched during sliding-window turn-group eviction.
- **Dashboard Custom Headers card on custom providers.** The provider page's Custom Headers card now always renders, so OpenAI/Anthropic-compatible custom providers (e.g. InferHub with `x-max-input-price` / `x-max-output-price` bid caps) can add their first header from the UI instead of the card staying hidden until an override already existed.

# v1.1.76 (2026-11-17)

## Fixes
- **OpenCode (`oc/` / `ocg/`) stream timeouts, compaction integrity, and WARP/proxy hardening.** Adds dedicated 180s connect/first-chunk/stall and 900s absolute stream timeouts for `opencode`, fixes mid-stream error propagation and `strictProxy` enforcement in `bunFetch`, fixes `global-mint.lock` and `mint.lock` ownership races in `freeWarpPool`/`bunFetch`, stops retry multiplication and global session-cache clearing on `429`, preserves key `path`/`command`/`query` fields and complete turn groups during 172 KB payload compaction (including array/multimodal blocks), handles array system prompts and Claude `tool_use` history in `opencodeFingerprint`, and adds fallback transport resolution for uncataloged `opencode-go` models.

# v1.1.75 (2026-11-17)

## Fixes
- **AI Studio (`ais/`) cross-session isolation, quota cooldown, and Build Code Assistant lane hardening.** Build Code Assistant applets are now keyed per client session instead of per account, so two concurrent terminals (e.g. two `omp` instances) no longer receive each other's output; `generate()` calls are serialized per account so overlapping requests on the shared helper page cannot cross responses; a per-model Playground 429 now applies a 10-minute cooldown instead of locking the account for the full multi-hour reset window (the Build Code Assistant lane has an independent quota bucket), while account-wide 429s keep the full reset; long applet-lane answers now keep reopening the same generation (up to 32 continuations) until the decoder reports completion, and a failed reopen surfaces a real error instead of a silent truncated `stop`; and an applet-lane 403 "account needs verification" is probed once with a fresh session before locking the account, mirroring the Playground false-positive guard.

# v1.1.74 (2026-11-17)

## Fixes
- **OpenCode Free (`oc/`) 6-pass payload compaction and fast WARP hop health probe.** Preserves all `system` messages (`AGENTS.md` + base prompt) while compacting historical assistant `reasoning_content`, oversized tool arguments, and older turn groups so 600+ KB multi-hour OpenBot agent conversations stay under 155 KB (avoiding `opencode.ai`'s ~199 KB HTTP 429 ceiling); and adds a parallel 1.8s WARP tunnel trace check with instant fallback profile recovery so dead `wireproxy` slots are skipped before sending the payload.

# v1.1.73 (2026-11-16)

## Changes
- **AI Studio (`ais/`) Dual-Lane Code Assistant fallback on 429 quota exhaustion.** When Playground `GenerateContent` returns HTTP 429 quota exhaustion, `aistudio` now automatically falls back to Google AI Studio's Build Code Assistant lane (`CreateCodeAssistantOffline` + `StreamCodeAssistantOfflineGeneration`), translating OpenAI messages and tool schemas into an Applet VFS + chat turn and streaming parsed text, reasoning, and tool calls back as SSE.

## Fixes
- **OpenCode Free (`oc/`) WAF bypass, payload compaction, and cross-platform WARP auto-minting.** Conceals non-OpenCode `edit` tool schemas (`old_string`/`new_string` from OMP and Claude Code) as `edit_client` and restores `edit` on streamed tool calls; deduplicates repeated 21 KB `<openbot-developer-instructions>` envelopes and compacts older tool outputs below `opencode.ai`'s ~199 KB body ceiling; replaces Unix-only shell minting with a cross-platform Bun worker that works across macOS, Ubuntu/Linux, and Windows (`tar.gz` extraction for `wireproxy.exe`); and preserves caller session IDs on hop 0 for KV-cache hits.

# v1.1.72 (2026-11-16)

## Changes
- **OpenCode Free (`oc/`) cross-platform Free WARP IPv6 Auto-Mint Mode toggle.** Added a dashboard toggle on the OpenCode Free provider page (`Free WARP IPv6 Auto-Mint Mode`) that keeps requests locked to a single model (zero model ping-pong) while bypassing `429 FreeUsageLimitError` with zero paid proxy cost across macOS, Ubuntu/Linux, and Windows by auto-provisioning `wgcf` + `wireproxy` and minting fresh `/128` Cloudflare WARP IPv6 exit addresses on demand.
- **OpenCode Free catalog.** Added `longcat-2.5-free` (1M context), `iceman-free`, `inkling-2-small-free` (1M context), and `minimax-m3.1-flash-free` (1M context) to the `oc/` free chat lane, plus automatic session cache eviction and `ses_` rotation on upstream `429` responses.

# v1.1.71 (2026-11-16)

## Fixes
- **AI Studio (`ais/`) and Antigravity (`ag/`/`agy/`) content-filter auto-recovery.** When an upstream security review or bug-verification prompt triggers a first-frame `PROHIBITED_CONTENT`, `SAFETY`, `BLOCKLIST`, `MODEL_ARMOR`, or HTTP 400 `Prohibited Use` block, `aistudio` and `antigravity` now automatically neutralize security trigger words across message prose and historical tool outputs (`functionResponse.response`), inject authorized defensive audit framing into `systemInstruction`, and retry once transparently while keeping tool-call arguments, binary blobs, and `thoughtSignature` values byte-identical.

# v1.1.70 (2026-11-15)

## Fixes
- **NVIDIA Build reliability and context dedup.** `nvidia-build` (`nvb/`) now stops outer retry storms on `429`/`5xx`, routes upstream calls through connection proxies (`proxyAwareFetch` with `singleTransportAttempt`), parses `Retry-After` cooldowns, fails fast on login redirects instead of waiting 120s, serializes `close()`/`getToken()` races, evicts crashed browser contexts, falls back to system Chrome / `ZEVAI_BROWSER_BIN` in `browserPool`, hardens SSE/JSON recovery and `max_completion_tokens` normalization, and deduplicates identical older tool results losslessly.
- **Muse Web `__Host-` cookies.** `muse-web` (`muse-chat`, `muse-image`, `muse-video`) and `browserPool` now format `__Host-` prefixed cookies (such as `__Host-hatch_one_tap`) with `url` instead of `domain`/`path` so Chromium `Storage.setCookies` no longer fails with `Invalid cookie fields`, and dashboard Test/Validate probes check `/api/session` instead of sending cookies as a Bearer header.

# v1.1.69 (2026-11-13)

## Changes
- **AI Studio model catalog.** The Google AI Studio provider page and pickers list every chat, image (Nano Banana 2, Nano Banana, Nano Banana Pro, Nano Banana 2 Lite, Nano Banana 2.1), video, TTS, and music (Lyria 3 Clip, Lyria 3 Pro, Lyria 3.5) model once, including before an account's catalog is loaded.
- **Per-model status on media pages.** The Image, Video, TTS, and Music provider pages show an account's status for that kind's models only, so an account rate-limited on one chat model (for example Gemini 4 Argon) reads as active on the Image page. Account-wide locks and locks on a model of that kind still show.

## Fixes
- **AI Studio unverified accounts.** A 403 "Your account must be verified" now locks the whole account for 30 minutes with a clear reason (verify it at aistudio.google.com while signed in as that account) instead of failing one model at a time. Account-wide quota and verification locks also survive streamed errors, which now carry the reset time and lock scope.

# v1.1.68 (2026-11-13)

## Changes
- **AI Studio images and video.** `ais/` image models (Gemini Flash Image, Pro Image, Nano Banana) answer `/v1/images/generations`, and the Omni Flash interaction models answer `/v1/videos/generations` with an MP4. Both come from each account's own catalog (Pro/Ultra accounts only, like the playground) and are listed under `/v1/models/image` and `/v1/models/video`.
- **AI Studio speech.** `ais/` TTS models answer `/v1/audio/speech` with WAV audio. Pick a voice with `ais/<model>/<Voice>` or `voice` (default Zephyr); `instructions` sets the speaking style.
- **AI Studio music.** New `POST /v1/audio/music` endpoint. Lyria (`ais/lyria-3-clip-preview`, paid accounts) turns a `prompt` into a 30-second MP3; `response_format: "json"` returns base64 audio plus the model's text (lyrics, or `<instrumental>`). `/v1/models/music` lists the music models.
- **Pinned media requests.** Speech, music, and embeddings requests honor `x-connection-id` like chat: a pinned request stays on that account and never rotates.

## Fixes
- **AI Studio 429 quota locks.** A 429 with "resets in …" locks only that model (or the whole account when Google says the limit is account-wide) until the reset time instead of a seconds-long backoff, is never resent to the same account, and a later short backoff can no longer shorten it. Re-enabling an account from the dashboard keeps these quota locks until they reset; other locks clear as before. An expired timed lock shows the account as active again.
- **AI Studio prompt blocks.** A blocked prompt or refused media request answers 400/422 for that request only, without rotating accounts or locking the connection, and a block mid-stream ends with an explicit error instead of a silent close.
- **AI Studio sign-in hygiene.** Adding a storage state without SID/HSID/SSID warns at add time, a 401 from Google explains that the session was signed out or rotated, and cookie imports save the email, sign-in method, locale, and timezone. Empty locale/timezone fall back to the host's, and the helper page reopens when they change.
- **AI Studio embeddings.** `gemini-embedding-001` is no longer advertised or routed for `ais/`: Google's Build proxy refuses embeddings for playground accounts.

# v1.1.67 (2026-11-12)

## Changes
- **Google AI Studio provider (`ais/`).** AI Studio playground accounts now run inside the router, ported from AIStudio2API v0.3.3. One connection holds one Google account's storage state (cookies + origins), and cookies Google rotates are saved back. Each account's own ListModels and tier (Free or Pro) decide its models and limits: Pro accounts get Gemini 4 Argon, 3.8/3.6 Flash, 3.5/3.1 Flash Lite, 3.1 Pro Preview, the `-latest` aliases, Robotics-ER, and Gemma 4. `/v1/models` lists the union of the active accounts with context and output limits and their reasoning levels. Long answers on output-continuation models (Argon) continue across rounds. `reasoning_effort` low/medium/high (also `reasoning.effort`, Claude thinking budgets, and `model(level)` suffixes) maps to the playground's Thinking level Low/Medium/High, `xhigh`/`max` clamp to High, and thinking-off uses the model's lowest level. Accounts are used fill-first so only one helper page stays open per active account. The WAA proof runs in a small helper built once from pinned public upstream sources: its build script ships in the npm package, so run `bash "$(npm root -g)/zevairouter/vendor/aistudio-waa/build.sh"` (needs Go, git, curl, and a C toolchain; the zevairouter repo is not needed). The prebuilt binary (about 58 MB per platform) is not shipped. Until it is built, `ais/` requests answer 503 with the exact build command, including the output path for a custom `DATA_DIR`. SpiderMonkey archives are checksum-pinned for macOS and Linux on x64 and arm64. `scripts/aistudio-import.mjs` imports AIStudio2API account folders.
- **AI Studio browser login.** "Login via Browser" opens your normal Chrome (visible, only when you click) on a dedicated profile. Sign in to Google; once AI Studio opens, the router saves the account (named by its email, or updates the existing one), shows its tier and model count, and closes Chrome. Cancel, closing the window, and the 5-minute timeout stop cleanly, and Google's "this browser may not be secure" refusal points to pasting the storage-state JSON instead.
- **AI Studio Add Connection.** Pasting a storage-state JSON validates it with a health and model-list check (no generation) and shows "<tier> tier · N models" before saving. Connection tests do the same check.
- **Dashboard model lists for AI Studio.** The provider page, the model picker, and CLI Tools show the models your AI Studio accounts actually have instead of a 3-model fallback, and refresh when accounts change.
- **AI Studio helper setup.** The Google AI Studio (Web) provider page shows an orange setup guide under the info box when the local WAA helper binary is missing: prerequisites, the exact build command for this install (including the output path for a custom `DATA_DIR`), that no router restart is needed, and then add a connection. When the helper is already built, a short green ready line is shown instead, with the same steps behind a toggle.
- **Flow.** The Flow provider card is back on the Image and Video pages.

## Fixes
- **Request log finish reason.** A long text answer whose body is cut from the request log keeps its `type` and `finish_reason`, so a reply that stopped at `max_tokens` shows `length` instead of a blank reason.
- **Kiro images in tool results.** An image returned inside a tool result (for example reading a `.png`) is sent to Kiro as an image instead of base64 text, so it no longer fails with "Input content length exceeds threshold".

# v1.1.66 (2026-11-12)

## Changes
- **Kiro reasoning levels.** `/v1/models` now advertises each Kiro model's real reasoning ladder instead of a fixed `none..high`. Claude 4.7+ offer `xhigh` and `max`, Claude 4.6 and earlier offer `max` (no `xhigh`), and MiniMax offers up to `xhigh`, so OMP and other discovery clients can pick the higher efforts the model actually supports.

## Fixes
- **Kiro client-version gate.** Kiro's upstream began rejecting older clients ("This version of Kiro is no longer supported") on every inference, catalog, and usage call. Streaming requests now present the same IDE fingerprint the native client sends — `KiroIDE-<version>-<machineId>` on `User-Agent` and `X-Amz-User-Agent`, with a stable per-account machine id — rather than the legacy `kiro-ide/<version>` string the gate no longer accepts. The pinned IDE version (`1.4.154`) can be overridden without a rebuild via `ZEVAI_KIRO_IDE_VERSION`.
- **Kiro empty and aborted streams.** An upstream response that closes with no event frames is now reported as `KIRO_STREAM_EMPTY_RESPONSE` with a clear "transient upstream blip — please retry" message instead of a generic "invalid event stream", and a stream that ends after bookkeeping frames with no model output is treated the same way. Both get one short same-account backoff retry (no account failover), so a brief upstream hiccup recovers on its own.
- **Kiro reasoning in the request log.** The `THINK:<level>` tag in the request log now resolves for Kiro requests, which carry the effort nested under `additionalModelRequestFields`, so `xhigh` and `max` show up instead of a blank tag.


# v1.1.65 (2026-11-11)

## Fixes
- **NVIDIA Build captcha browser.** The build.nvidia.com playground page kept a headless Chromium GPU process pegged near a full core (its hero canvas renders continuously under SwiftShader), and with several warm accounts the shared GPU process eventually starved until token mints stopped answering and every request timed out. The playground page is now quieted once the hCaptcha widget is ready (its animation loop is throttled and the canvas removed), so a warm page sits near idle. Every browser call has its own deadline, a wedged renderer or repeated mint failures recycle the whole browser (force-killing only the processes the pool launched), and a watchdog closes warm pages that stay busy while idle. A mint that hangs is caught in about 40 seconds and retried once on a fresh browser, so it returns an answer instead of a gateway timeout.

# v1.1.64 (2026-11-11)

## Changes
- **Antigravity catalog.** Retired Gemini 3.7, 3.6, 3.5, and 3.1 alias entries are gone. Requests send Google the catalog's upstream id (for example `gemini-3.8-flash-medium`) so a public alias no longer 404s. `/v1/models` lists only models that still appear in quota data, except paid-only models that at least one account can serve.
- **Paid Antigravity routing.** Argon, Claude Opus 5.5, and Claude Sonnet 5.5 go only to subscribed accounts, from quota data plus a manual Paid toggle on the account row.
- **Playground models.** The Playground picker uses the same live LLM list as `/v1/models`, including live provider catalogs, custom models, aliases, and combos. Live discovery can try the next connection when the first is empty.
- **Routing map.** Provider nodes with no request in the last hour are hidden and reappear when traffic arrives. Edges stay invisible unless a request is in flight or in error; a settled beam fades out in about 2.5 seconds.
- **MITM menus.** Antigravity slots and aliases point at live Gemini 3.8 Flash tiers. The Kiro menu lists the current live models, including Claude 5.5, GPT 5.6, Grok 4.7, Kimi K3, and the current Opus and Sonnet line.
- **DeepSeek Harness.** CLI Tools includes a DeepSeek Harness card with model sync.

## Fixes
- **Model not found.** A "model not found" response or a paid-model miss locks only that model on that account. The account stays available for other models.
- **Dashboard scrolling.** Cards use a static translucent fill instead of per-card backdrop blur, and collapsed provider sections stay collapsed on desktop. Connection lists longer than 50 accounts paginate and can be searched.
- **DeepSeek Web PoW.** The standalone package ships `deepseek-pow-worker.mjs` and `deepseek-pow-hash.js` next to the server, so a worker no longer 502s on a missing hasher. A failed worker also releases its slot instead of leaving the pool at capacity.

# v1.1.63 (2026-11-11)

## Changes
- **NVIDIA Build provider (`nvb/`).** Kimi K3.1 Pro, MiniMax M3.1 Flash, StepFun Step 5 Preview, and Nemotron 3 Ultra from the build.nvidia.com playground run inside the router, so the separate nv-kimi-bridge is no longer needed. One connection holds one NVIDIA account's cookies. The hCaptcha token for each call is minted on demand in the shared browser pool: nothing starts until the first request, one page stays open per active account, and Chromium shuts down after 5 idle minutes.
- **NVIDIA Build timeouts.** The connect and first-chunk deadlines are 120 seconds and the absolute deadline is 600 seconds, since a captcha mint plus a high-effort first token can take longer than 15 seconds. A deadline now fails over to the next account instead of ending as a 499.
- **NVIDIA Build reasoning.** `/v1/models` lists `supported_reasoning_levels` for `nvb/` models (low to max for Kimi, low to high for the others) with `default_reasoning_level: high`, so OMP and other discovery clients can pick an effort.
- **Kiro API-key accounts.** Accounts without a CodeWhisperer profile are offered the official Kiro lineup and no longer call the catalog endpoint that rejects them. Live Probe uses the same lineup as candidates. Enterprise-only models stay probe-only.
- **CLI Tools.** Detection also checks the usual install directories (Homebrew, bun, npm, curl installers), because a router started by launchd sees a narrow PATH. Version probes are cached until the binary changes. OpenCode variants follow the reasoning levels the router serves, and options a user added to a kept variant survive.

## Fixes
- **NVIDIA Build connections.** Check accepts a Cookie-Editor JSON export, a Playwright storageState, or a raw Cookie header, and makes no network call. Pasting new cookies on an existing connection replaces the open page.
- **Connection check.** When Check fails, the Add and Edit Connection dialogs show the reason under the Invalid badge. Keys, tokens, and cookie values are removed from that text.
- **Package.** Next keeps its runtime route cache in memory, and the publish audit rejects `route-cache` and `.next-cli-build/cache` files, so pages rendered by a local run cannot ship in the tarball.

# v1.1.62 (2026-11-07)

## Fixes
- **Live Probe.** A chat probe waits for a streamed content or reasoning token. A heartbeat, an empty delta, or a bare `[DONE]` stays a failure. Antigravity chat probes wait 30 seconds. Other chat probes stay at 15 seconds. Image, audio, embeddings, and System One keep their existing checks.
- **Live Probe.** `POST /api/providers/<connectionId>/test-models` accepts `{"models":["..."]}`. An empty body still tests that connection's catalog. An unknown id returns 400 and makes no call.
- **Live Probe.** Stopping after the first usable token saves the detail as `stopped`, with no finish reason and no usage. The console logs `PROBE STOP`. A half-open circuit probe is released as cancelled. The 45-second non-streaming connect deadline is unchanged.

# v1.1.61 (2026-11-07)


## Changes
- **Catalog reasoning.** `/v1/models` no longer advertises `default_reasoning_level: high` for Antigravity, CodeBuddy, or Kiro. `supported_reasoning_levels` stays. An explicit client effort and a native `thinkingConfig` still pass through.

## Fixes
- **CLI build.** The Next 16.4.2 font loader takes a missing filename extension from the URL path or the CSS `format()` before `cli/app` is removed. IBM Plex Sans and the downloaded font URL stay the same. The published package contains the compiled server from that build.

# v1.1.60 (2026-11-06)

## Changes
- **Published package size.** `npm install -g zevairouter` no longer downloads `next` or `@next/swc`. Those stay devDependencies for local `dev` and `build:cli`. The tarball still ships the Next standalone server under `cli/app` (`server.js` and `.next-cli-build`). npm drops every directory named `node_modules`, so the traced runtime is published as `cli/app/standalone_modules` and loaded through `NODE_PATH`. Published dependencies are `confbox`, `node-machine-id`, `react`, and `react-dom`. `sql.js` ships only its wasm runtime inside that trace. `yaml` and `@node-saml/node-saml` stay in the standalone build instead of a second install. `ZEVAI_MINIMAL_POSTINSTALL` behavior is unchanged.

# v1.1.59 (2026-11-06)

## Fixes
- **OpenRouter Live Probe.** A free chat model that also accepts audio was classified as speech-to-text and left off the provider probe. Chat models that accept text stay on the chat list. A transcription id, or audio-only input, still counts as speech-to-text.
- **OpenRouter Live Probe.** Each Media page names the media type it is filtering. Adding a verified model there saves an alias, the same way the provider page does, so the model is published.

## Changes
- **Data directory size.** Pre-migration SQLite copies are taken only when the schema changes, not on every app version bump. `$DATA_DIR/db/backups` keeps 3 copies and prunes on every boot. Startup also removes ad-hoc `db/data.sqlite.bak-*` files, stale top-level `$DATA_DIR/backups` upgrade/cli-app trees, and aged `*-bulk-import` job files. `USAGE_HISTORY_RETENTION_DAYS` now defaults to 30. Automation browser packages under `runtime/` stay installed.
- **Dashboard skin.** Light and dark share the faded violet accent. Login and the dashboard use one grid and radar; the dashboard layer stays quieter so cards remain readable.
- **Live Probe.** Cloudflare, OpenCode Free, Kiro, CodeBuddy, CodeBuddy CN, and OpenRouter use one violet probe. OpenRouter lists free models (zero price or an id ending in `:free`) on the provider page and on each Media OpenRouter page.
- **Runtime install.** Foreign-platform native binaries are removed after install. Decorative window dots are gone from the sidebar, dialogs, and landing terminal.

# v1.1.58 (2026-11-06)

## Changes
- **Architecture.** Split the remaining god files into focused modules with stable re-export facades: chat/chatCore, usage, SSE auth, OAuth provider registry, Media dashboard detail, CLI lifecycle, token refresh, provider model catalogs, and the large OAuth automation / bulk-import services. Behavior is unchanged; import paths stay the same.
- **CLI smoke.** Packaged startup binds app-data helpers after the lifecycle split, and smoke retries are hardened against transient cleanup races.

# v1.1.57 (2026-11-05)

## Features
- **Login via Browser.** Web-cookie providers (Grok Web, ChatGPT Web, DeepSeek Web, Gemini Web, Muse Web, UC Web) show a Login via Browser button on Media and Providers. The browser loads playwright-core through the CJS entry so `launchPersistentContext` is available. DeepSeek Web waits for a real sign-in instead of closing on a stale token saved in the browser profile.
- **Agent skills.** Added Xquik X search, TinyFish and Ollama Cloud web search, Ollama web fetch, and ElevenLabs Scribe speech-to-text.
- **Xiaomi MiMo.** A connect modal imports the Desktop session or signs in through the browser.
- **Media providers.** Grok Web image and video, web image adapters, and a System One example close the remaining media gaps.

## Fixes
- **Modals.** Dialogs render on `document.body` above card stacking contexts, so the Login via Browser modal is no longer covered.
- **Routing Strategy.** Settings shows Round Robin, Sticky, and Combo only.
- **Dual-auth providers.** Muse shows both OAuth and API Key buttons.
- **Quota Tracker.** Expired sessions renew instead of failing with 401, and refresh is faster. Antigravity quota rows are back.
- **Thinking.** Mode `on` no longer forces a 10k budget; River models log `THINK:high`. Strict OpenAI-compatible models keep effort `max`.
- **System One.** The model Test button, the Combos model picker kind, and the `/systemone` route alias work.
- **OAuth.** The GitHub Copilot device-code modal is stable, Qoder CN has OAuth and PAT with chat, usage, models, and test wired, and Qoder CN, Muse, and Kimi device flows work.
- **CodeBuddy Intl.** Migrated Global accounts are wired, the `cbai` alias is added, and `tool_choice` is coerced.
- **Cleanup.** Legacy env and key aliases are removed.

# v1.1.56 (2026-11-05)

## Fixes
- **Endpoint page.** Local, Tunnel, and Tailscale now share one lane layout with an icon, a live status dot, and aligned copy, power, and Enable controls. Idle lanes say what they do. Remote-access warnings and the dashboard-via-tunnel toggle sit together in one Remote access panel, with an Exposed or API only badge.
- **Provider cleanup.** Hidden cards removed in the previous change (CodeBuddy Global, Devin CLI, AutoClaw, Trae, Windsurf, BluesMinds, SambaNova) stay out of the catalog, `/v1/models`, and the registries. Google Flow stays. A saved CodeBuddy Global connection no longer crashes token refresh on the missing transport.
- **Copilot CLI guide.** The VS Code steps now use Copilot Chat's built-in OpenAI-compatible model provider instead of a third-party extension.
- **Release gate.** Unit tests follow the current Codex CLI fingerprint (0.159.0), the Qoder OAuth shelf, and the removed cards, so `npm test` and the package audit pass again.

# v1.1.55 (2026-11-05)

## Features
- **Restored lanes.** Trae, Windsurf, Zed, Devin CLI, CodeBuddy Intl, MiniMax Code, and MiniMax Code Global now have executors, transports, and dashboard cards. ChatGPT Web, DeepSeek Web, Gemini Web, Muse Web, and Veo AI Free Web use a plain browser session, not TLS impersonation. BluesMinds and Nous are API-key chat cards. Reset password stays localhost-only. Catalog sync, Xiaomi login, Zed import, and System One are routed. A combo can pick Smart without changing fallback or round-robin. Cartesia, PlayHT, Coqui, Tortoise, the self-hosted media lanes, search-only stubs, Qoder CN, and the free MiMo bootstrap stay unwired until their handlers exist. The Netlify relay and the unmetered web lane stay out.
- **Stability.** Generate requests now use the published multipart body. A dashboard size is sent only when it maps to a published aspect ratio. A style is sent only when it is a published preset. Stable Diffusion 3.5 Flash joins the existing suite. Upscale, edit, control, and audio stay off this generate host. Credit prices are not copied into the token table.
- **Recraft.** The image card now lists the published V4.1 and V4 generation seats, including Flash, Pro, Utility, and Vector. A dashboard size is sent only when that model publishes it, otherwise as a published ratio. `auto` is omitted so the provider can choose. Style-required seats and tool endpoints stay off. Per-image prices are not copied into the token table. Generations still use the existing host.
- **Runway.** The image card now lists the published text-to-image seats, including Grok Imagine Image 2, Nano Banana 2.1, GPT Image 2, Recraft V4.1, and Seedream 5 Pro. Ratios come from each model's published list. Recraft does not receive a reference image. Video, upscale, and audio stay off this image host. The version header stays `2024-11-06`.
- **fal.** The image card now lists the published FLUX.2 and Nano Banana queue endpoints. FLUX.2 sends exact width and height only when they fit the published limits. Nano Banana sends a known aspect ratio. Older seats still use the previous body. Edit and video endpoints stay off. No price is invented.
- **SiliconFlow.** The chat card now lists the models the release notes and text-generation guide still publish, including DeepSeek V4 and the Pro Kimi and GLM seats. Retired V3.1, Qwen3 235B, Qwen3 Coder 480B, and ERNIE seats are gone. Models scheduled to leave, video, and image stay off this chat lane. RMB rates are not copied into the USD price table. Chat still uses the `.cn` host.
- **Black Forest Labs.** The image card now lists the published FLUX 3 and FLUX.2 endpoints. FLUX 3 edits use `images`. FLUX.2 edits use `input_image`. Older seats still use `image_prompt`. Preview, video, and tool endpoints stay off. No credit price is copied because the pricing page did not publish the numbers.
- **Inworld.** The speak card now lists Realtime TTS-2 and TTS-2 Flash. A missing model falls back to `inworld-tts-2`. The 1.5 seats stay, without the old per-minute prices. Discontinued TTS-1 ids are not added. Speech still uses the existing host.
- **AssemblyAI.** The batch card now uses the published speech model ids, including Universal 3.5 Pro and the 3.6 preview. The old `universal-3-pro` id is gone. Streaming and text-to-speech stay off this transcript host. No hourly rate is copied onto the batch card.
- **ElevenLabs.** The speech card now lists the published text-to-speech ids, including Flash and v3. Dialogue, voice design, music, and sound effects stay off that host. Scribe v2 Medical joins the existing batch transcription card. Realtime Scribe stays off. No price is invented.
- **Deepgram.** The speak card now lists the published Aura-2 and Aura-1 voices. The existing handler already sends the selected id as the model query. No encoding or sample rate is invented. Speech-to-text stays on the existing listen host.
- **Voyage.** The embedding card now includes the published series 4 text seats. Default dimensions and per-million rates come from the text embeddings docs. Contextualized, multimodal, and rerank stay off because those hosts are different. The free-token allowance is not treated as a zero price. Embeddings still use the existing host.
- **Jina.** The embedding card now lists the published v5, v4, CLIP v2, and code seats, plus the existing v3 and v2 seats. Dimensions are set only where the embedding docs publish them. Rerank, OCR, and reader stay on their own lanes. No price is invented. Embeddings still use the existing host.
- **Fireworks.** The headline serverless models are on the card, using the published `accounts/fireworks/models` ids. The recommended page also adds Qwen 3.7 Plus, Step 3.7 Flash, Gemma 4 31B, and Qwen3 8B. Those four have no published per-model rate, so none is invented. The embedding card now lists the serverless Qwen3 8B embedder and the legacy seats that still serve, with their published dimensions and input rates. Dedicated Voyage seats and rerank stay off. Standard chat rates are stored for the priced seats. Priority, Fast, Ultra-fast, and US premiums are not applied. The System One decision model stays off this chat lane. Chat still uses the existing host.
- **Together.** The serverless chat list now follows the published catalog, including DeepSeek V4, Muse, MiniMax M3.1, Kimi K3, Nemotron 3.5, Qwen 3.6 through 3.8, Beam, and GLM 5.3. A missing window stays unset. Image, video, and per-character rates stay off this chat lane. The US-only surcharge is not applied. Chat still uses the existing host.
- **SambaNova.** The card is back, with the four models the public list actually serves. Windows and per-token rates come from that list. The old Llama 3.1 seats are gone. The signup-credit claim is not repeated. Chat still uses the existing host.
- **Cohere.** The live chat cards now include Command A+, Reasoning, Vision, Translate, R7B, North, Aya Expanse, Aya Vision, and Tiny Aya. Windows come from those cards. Embed, rerank, parse, and transcription stay off this chat lane because those hosts are not wired. No price is invented. Chat still uses the existing host.
- **Perplexity Agent.** The published Agent API seats are on the card, including the current Claude, GPT, Gemini, Grok, GLM, Kimi, DeepSeek, Nemotron, and Sonar ids. A tiered rate keeps the lower published band. A percent cache discount is not turned into a dollar rate. Responses still use the existing host. Fable stays off the official Claude card.
- **Mistral.** The current chat cards are listed: Large 4, Small 4, GLM 5.3 and Flash, DeepSeek V4.1 Flash, Ministral 3, and Codestral. Windows and token rates come from those cards. OCR, speech, and page rates stay off this chat lane. The host is unchanged.
- **Cerebras.** Qwen 3.8 27B is on the shared card. Its paid window and developer rate are the published numbers. The free-trial window is lower and is not collapsed into that paid figure. Chat still uses the existing host.
- **Groq.** The published model cards now include Llama 3.1 8B, GPT-OSS 20B, Safety GPT-OSS, Qwen 3.8 27B, MiniMax M2.7, Muse Spark Open, and Prompt Guard. Windows and token rates come from those cards. A contact-sales seat has no invented price. Chat still uses the existing Groq host.
- **Chutes.** The public model list is now on the card. Seats that publish a window and a base rate keep those numbers. A seat with no published limit is listed without a made-up Chutes price. Chat still uses the existing host.
- **Venice.** The public text catalog is now listed, including the published window and base rate. E2EE seats stay off because that lane is not implemented. Chat still uses the existing Venice host.
- **Ollama Cloud.** The chat list now follows the public cloud tags. Kimi K3.1, DeepSeek V4.1, GLM 5.3, MiMo V2.6, Mistral Large 4, Nemotron 3, and Gemma 4 are listed. Chat still uses ollama.com/api/chat. A decision-only tag is not listed as chat. Retired ids stay off the list.
- **NVIDIA NIM.** The public model list now includes DeepSeek V4.1 Flash, MiniMax M3.1 Flash, GLM 5.3 Flash, Kimi K2.6, Nemotron 3 Ultra and Super, Mistral Large 4, Gemma 4 31B, and GPT-OSS 20B. Chat still uses the existing NIM host. Retired ids stay off the list.
- **OpenCode Zen.** The live catalog seats that already fit the existing chat, messages, and responses hosts are now listed. Grok 4.7 on this lane keeps the published 500k output. Gemini 4 Argon stays off this card because Zen has no generateContent transport. The Go Haiku pin and the free DeepSeek 330k cap are unchanged.
- **Usage estimate.** A tool-only stream now counts the tool name and argument bytes that were actually sent. A turn with no text no longer records zero output when the provider omits usage. Published usage is still kept as-is.
- **Hugging Face.** Image models that already have a router mapping are now listed: FLUX.2, Qwen Image 2512 and the newer edit seats, Ideogram 4, HunyuanImage 3, Z-Image, Krea 2, HiDream, and Playground v2.5. An unmapped id is still refused. The host is unchanged.
- **OpenCode Free.** Pulse Alpha Free and Crouton Alpha Free are on the free chat lane. Both stay at the published window and a zero price. Paid Muse Spark models are not added to this lane. The DeepSeek free 330k cap is unchanged.
- **xAI.** The API catalog now includes the published Grok 4.7, 4.6, 4.5, 4.3, 4.20, and Build 0.1 text models, plus Imagine Image and Imagine Video 1.5. Chat still uses the existing completions host. The 1M models keep that published window. Output stays at the local 64000 pin because the docs do not publish a numeric cap. Grok CLI is unchanged.
- **OpenCode Go.** The live catalog now includes DeepSeek V4.1 Flash, MiMo V2.6, MiniMax M3.1 Flash, Step 5, Hunyuan 4, Grok 4.7, GPT-6 Luna, Gemini 4 Argon, and the two free contributor models. Each stays on the endpoint the catalog publishes. Gemini 4 Argon uses the Google generateContent host. Chat and Responses stay on the existing Go host.
- **Antigravity quota.** A 409 or 429 refreshes the live quota and skips that account until the published reset. Three optimistic failures inside a minute block the pair for 15 minutes instead of retrying upstream.
- **Model routing.** A compatible-node prefix cannot override a built-in provider id or alias. `cf/...` stays on Cloudflare even if a custom node also uses `cf`.
- **Outbound proxy.** A saved proxy URL is applied only when it is `http`, `https`, or `socks`. Newlines, backticks, and `$` are refused before they reach the process environment.
- **OAuth callback.** Codex and xAI result pages escape the error text before writing it into HTML.
- **Headroom.** The token saver page can set the proxy timeout. An empty or invalid value stays at 3000 ms.
- **Kiro token saver.** Caveman and ponytail now ride on the first Kiro user turn. The rejected `systemPrompt` field is not sent.
- **Cursor token saver.** A long tool diff is compressed before Cursor rewrites it into user text. Other providers still compress after translation.
- **Claude cloaking.** A streamed tool call now gets its original name back even when the rename map is missing. A Claude Code decoy name is left alone.
- **Kiro MITM.** An inline image on a Kiro turn is forwarded as an OpenAI image. Text-only turns stay text. An unknown format is still dropped.
- **Backup.** A schema backup now skips the request log, so a large history does not get copied. Settings and connections stay. If the small copy fails, the full file is still saved.
- **SearXNG.** `SEARXNG_URL` now points the no-auth search lane at a Docker or remote instance. An empty or non-HTTP value keeps `http://localhost:8888/search`. A caller still cannot override the host to a private address.
- **Ollama Cloud.** An existing API key can fetch a page through the published web fetch endpoint. The request stays on that host. System One is not added.
- **OpenCode Go.** A chat-only model stays on `/v1/chat/completions`, even when the client is Claude or Responses and the id has a thinking suffix. A model that declares `/messages` still uses it.
- **Command Code.** An HTTP 200 stream that opens with an error is now a real failure, so the next combo member can run. A stream that already produced text is unchanged. No extra inner retry is added.
- **Kiro.** A legal tool name such as `mcp__server__tool` keeps its underscores. Only illegal characters are replaced. The client still gets its original name back.
- **Kiro.** A Claude client now keeps the published cache read and cache write counts. The input count is not reduced. An OpenAI cache translation is unchanged.
- **Cursor.** A long AgentService replay that returns no text is retried once with only the latest turn. A short empty turn is unchanged. An unknown tool is still not acknowledged.
- **Grok Web.** A client that declares tools now gets those calls back. Native bash, file, search, and page cards map onto a declared tool. Markup counts only when the name was declared. A request with no tools is unchanged. TLS impersonation is not added.
- **OpenCode Go.** Chat requests now send a stable session header so one conversation stays on the same lane. A caller session is kept when it fits. A missing session is derived. The free OpenCode session format is unchanged.
- **Bedrock.** Static AWS keys can call the published runtime. Anthropic models keep the messages body. xAI models keep the chat body. A profile name does not start an SSO login. A bad region or the wrong model family is refused.
- **AWS Polly.** Speech requests are now signed. A missing voice, a bad region, or a non-published endpoint is refused. An empty region uses us-east-1. No sample rate is invented.
- **Models.** A local models.dev overlay can add a published input type or a changed window. Codex, Kiro, OpenCode Go, and Command Code keep their own windows. No catalog sync route is exposed.
- **GLM.** Coding-plan search uses the published web search endpoint. A broken payload stays empty. China GLM is unchanged.
- **GLM.** An OpenAI client now uses the published coding chat endpoint. A Claude client stays on the messages endpoint. Older model ids remain.
- **Xiaomi MiMo.** Weekly quota is read from the account session when a Desktop pass token is saved. A key-only connection still uses the published key endpoint and does not invent a bar.
- **GLM.** Z.ai accounts can sign in through the published ZCode poll flow. The saved credential is the coding-plan API key. Pasting a key still works. China GLM stays API-key only.
- **Models.** GPT-5.4, GPT-5.5, GPT-5.6, and GPT-6 now publish the 1,050,000-token API window from models.dev. Mini and nano stay at 400,000. Codex keeps its smaller gateway windows.
- **Codex.** GPT-6 Sol, Luna, and 6.1 Sol/Terra use the published Responses Lite shape and header. Hosted web search stays on the regular Responses transport. GPT-6 Astra and older Codex models are unchanged. Image generation still uses `gpt-5.3-codex`.
- **Languages.** Indonesian, Thai, Brazilian Portuguese, and Simplified Chinese now include the larger published phrase lists. Khmer and Persian are selectable. Existing Zevai wording is kept. Persian follows the right-to-left layout.
- **Xiaomi MiMo.** The TTS page lists the published preset voices. A language hint and style instruction are sent as a separate user turn. Voice clone stays a separate model.
- **Grok CLI.** Usage now shows the published weekly percent and included monthly count. A paid tier with no numeric quota is not drawn as exhausted. A zero on-demand cap is still not turned into a fake depleted bar.
- **Qoder.** A signed inference request is not sent again over the direct path when the proxy fails. The caller can retry with a fresh signature.
- **Qoder.** A usage frame that arrives after the finish frame is merged into one OpenAI chunk. Token counts are copied, not invented. Content frames stay verbatim.
- **Qoder.** A queued model now polls the published queue-status endpoint and replays when that endpoint says it is ready. The same request id is kept. A missing status endpoint still falls back to the timed replay, and the wait budget is unchanged.
- **Usage.** The request-details list no longer returns prompts or provider responses. A signed-in operator, or a login-off tray bound to loopback, can still open one record. An exposed host with login off cannot.
- **Grok CLI.** The provider page can import a JSON account dump. An expired access token is refreshed at the published token URL. The email/password job and the line-token import stay on their own paths. Tokens are not returned.
- **Tunnel.** An old cloudflared exit no longer deletes the successor's pid file or restarts the live tunnel. An explicit stop still clears the file.
- **Providers.** The provider list can show accounts whose connections are all paused. Connected, ready, and needs-setup filters stay as they were.
- **Providers.** Adding an API key with a name that already exists returns 409 instead of replacing the stored key. Pass `allowOverwrite: true`, or send the connection id, to replace it on purpose.
- **Grok CLI.** A follow-up that sends only the latest user message advances the turn. Retrying the same request does not. Assistant history no longer splits the fallback session.
- **Models.** `/api/models` now includes model capacity and a custom model that is not already in the catalog. A custom row that only shadows a listed model is dropped, so its thinner caps cannot overwrite the registry. Alias lookup stays `{ alias: "provider/model" }`.
- **Cursor.** An AgentService blob get or set is acknowledged, and the server metadata is echoed. An unknown blob request is left unanswered instead of inventing a reply.
- **Grok CLI.** A Codex custom tool and a non-native reasoning item are rewritten before the proxy sees them. A native Grok item id is kept. `grok-build` and Composer no longer receive `reasoning.effort`, which they reject. `max` becomes `xhigh`.
- **Grok CLI.** Live model discovery uses the published Grok CLI identity and refreshes a rejected token once. A missing list falls back to the static catalog. `grok-build` keeps its published 500k / 64k window when the upstream omits it.
- **Models.** A custom model whose id names a vision family, such as `vl` or `glm-4.6v`, keeps image input. Image, speech, and embedding ids stay text-only.
- **Models.** A thinking suffix is copied only onto a model that supports that level. A model without reasoning stays unsuffixed.
- **Responses.** A missing tool call id gets a unique fallback, and an overlong id is cut to 64 characters. Invalid tool arguments become `{}` instead of a rejected payload. Reasoning items are left in place.
- **Claude.** `max_tokens` is clamped to the model's published output ceiling. A thinking budget that would exceed it is lowered so the request stays valid.
- **Cursor.** AgentService request-context replies include the exec id. A known IDE probe is rejected so later text still arrives. An unknown probe still fails instead of inventing an acknowledgement.
- **Thinking.** `reasoning_effort` stays on a tool-result turn. The Claude `thinking` object is still removed when the last message is not from the user.
- **OpenCode Zen.** A free-tier model on the keyed lane uses `Bearer public` plus a session and request id. A paid model keeps its key.
- **Responses.** A custom tool is not announced until its name arrives. An id-only chunk no longer locks it into `function_call`. The grammar hint stays on the translated tool description.
- **Claude.** A `system` turn inside the conversation is folded into the neighbouring user turn. It is not hoisted ahead of the cached prefix, and the original user message is not mutated.
- **DeepSeek.** `deepseek-v4.1-flash`, the hyphenated `deepseek-v4-1-flash`, and the served id `deepseek-flash` keep image input. A provider-specific override still wins.
- **Proxy.** A strict pool that is inactive or has no URL no longer falls back to the direct IP. Cursor's HTTP/2 path refuses that case instead of opening a direct socket. A self-signed upstream certificate is retried once without verification. An expired certificate, a hostname mismatch, and `STRICT_SSL` stay failed.
- **Claude.** An OpenAI client that asks for reasoning gets summarized thinking, and the redact-thinking beta is left off that request. A Responses request needs `reasoning.summary`. Haiku does not receive the Opus and Sonnet beta flags.
- **Claude.** A screenshot inside a tool result is moved into the same user turn for non-Anthropic Claude endpoints. Official Claude and Anthropic-compatible routes keep it inside the tool result.
- **Images.** A remote image is kept only when its bytes match PNG, JPEG, GIF, WebP, or BMP. A payload that only claims `image/*` is dropped.
- **OpenCode.** Free-tier chat uses `/inference/v1` and the v2 CLI user agent. The v1 `x-opencode-request` header is not sent. TLS impersonation is not used.
- **Thinking.** A Claude thinking budget above 80384 becomes effort `max` instead of collapsing to `high`. OpenAI chat still clamps an unsupported `max` to `xhigh`.
- **Models.** The model picker hides a provider whose connections are all disabled. A provider with no connection, including a keyless local node, stays listed.
- **OpenCode.** A caller tool named `read` or `shell` with a different schema is renamed before the free-tier request, then restored in the client response. The official tool schemas are sent. `tool_choice: none` is not sent.
- **OAuth.** The `open` package stays outside the server bundle, so a macOS build can still refresh tokens on Windows. The tray bundle copies the real package.
- **OpenAI-compatible.** A saved `apiType` decides chat or responses. The node ID is only the fallback. An invalid saved type is ignored.
- **Jina Reader.** A fetch posts the page URL as JSON instead of putting it in the path. A `Title:` line is read as the page title. An upstream error keeps its status.
- **Claude.** A native Claude request to Haiku 3 or 4 no longer sends adaptive thinking. It uses a budget instead, and the effort field is removed. Haiku 5 and later keep adaptive thinking.
- **Qoder.** An error in the first stream frame returns that HTTP status instead of a successful completion. Billing blocks stay 403. An invalid status becomes 502. An error after content has started stays inside the stream.
- **Codex.** A native Codex request with a model suffix such as `(ultra)` sends that effort in `reasoning.effort` and strips the suffix from the model. Luna `ultra` becomes `max`. An existing reasoning summary stays. A request without a suffix is unchanged.
- **Usage.** OpenCode Go and OpenCode Zen read their own published usage endpoints. Vercel AI Gateway shows the reported credit balance and spend. A missing number stays empty instead of becoming a monthly cap.
- **Providers.** Cloudflare Workers AI receives plain text instead of a content-part array. VolcEngine Ark clamps GLM output to the advertised ceiling and Kimi output to 32768. Other providers keep the client's limit.
- **Kiro.** Every auth method tries Amazon Q before CodeWhisperer and the deprecated path gateway. A 401 or 403 can move to the next host. A 400 stays on the first host. The CodeWhisperer target header is not sent to Q.
- **Grok CLI.** A 402 spending-limit probe stays connected and shows the credit warning. A 401 still fails. Codex 400 stays a silent success.
- **Antigravity.** Gemini 3.6 and 3.7 seats use the published shared `flash-tiered` model. The selected tier stays in the thinking level. A tiered MITM URL maps back to that public seat. Gemini 3.8 keeps its own model id.
- **Gemini TTS.** A voice-only request uses the published `gemini-3.1-flash-tts-preview` model. An explicit 2.5 model and voice pair stays on that model.
- **Embeddings.** A successful embedding records the provider's exact prompt usage. A missing, zero, estimated, or mismatched count is not saved.
- **Codex.** Structured `text.format`, `tool_search`, and custom tools stay on the request. Unicode property escapes are stripped from nested namespace schemas too. A schema that needs no change keeps its identity.
- **Command Code.** Listed models keep the Command Code thinking wire and the 1M / 384k fallback. A text-only model stays without vision. Haiku 5.5 stays at 128k output.
- **Codex.** Spark session and weekly quota rows use readable labels. A missing Spark bucket is not invented.
- **MiniMax.** An OpenAI client stays on the published chat endpoint and bearer auth. A Claude client still uses the messages endpoint and `x-api-key`. A call without a transport stays on the Claude endpoint.
- **CodeBuddy.** GLM 5.3 and GLM 5.3 Flash advertise the published 1M context and 131k output. GLM 5.1 stays at 200k.
- **CodeBuddy.** A one-shot bonus pack says it expires. A refill pack still says it resets. A row without the flag stays a refill.
- **Groq.** The quota panel reads request and token limits from the models response. A missing header stays empty instead of showing zero remaining.
- **Vertex.** An API key with a project uses that project's location, defaulting to global. A key without a project stays on the publishers endpoint. Partner calls stay global.
- **GLM.** The quota panel keeps credit sessions and weekly rows, not only the token limit. A missing percentage stays empty instead of inventing a balance.
- **Claude.** The official catalog lists Opus 5.5 and Sonnet 5.5. Opus 5.5 cannot turn thinking off or force a tool, including the high, medium, and low seats. Opus 5 still accepts a forced tool.
- **Caveman.** Every level keeps the user's language, standard acronyms, and exact symbol names. It no longer asks for invented abbreviations, emoji, or arrow shorthand.
- **Ollama.** A malformed tool-call argument becomes an empty object instead of failing the request. Valid JSON is still parsed.
- **Antigravity.** A transient 500/503, including an agent-terminated or high-traffic body, retries the same URL. A 429 still rotates accounts. Duplicate tool names collapse after sanitizing.
- **Antigravity.** Claude 5.5 high, medium, low, and thinking seats use the published upstream ids. A dotted name maps to the same seat, and a `-thinking` id is not added.
- **Cline.** The live catalog includes free-tier models from the public recommended feed. A failed feed keeps the paid catalog. `cline-free/*` is billed at zero, and the Cline Pass list stays on its own provider.
- **Anthropic.** The API-key provider forwards the client's beta flags and keeps its own. Other Claude-format providers still do not copy that header.
- **Models.** The dashboard test probe uses 1024 tokens. A length-limited reasoning-only answer counts as connected. An empty choice list still fails.
- **DeepSeek.** The Claude transport keeps `web_search` and drops `type: "custom"`. The OpenAI transport still drops built-in tools.
- **Hermes.** An image sent beside the text, or as an attachment, counts as vision for combo routing. An earlier turn and a non-image attachment do not.
- **Quota.** Antigravity model rows group into Gemini and Claude families, and a published weekly summary stays its own row. Hidden rows are saved per provider and do not hide another provider.
- **Grok CLI.** An empty REST credit allotment falls back to the weekly SuperGrok pool. A bad credits frame stays empty instead of inventing a number.
- **Responses.** A non-streaming Chat upstream returns `custom_tool_call` for a tool the client declared as custom. Other tool calls stay `function_call`.
- **Claude.** A bare content object enters the four-marker cache budget, including on native passthrough. Its own marker does not survive as a fifth breakpoint.
- **CodeBuddy.** The channel check reuses the request id for the conversation request and message ids. The conversation id stays separate.
- **Sessions.** A Claude Code session header keeps the conversation id after metadata is dropped. A raw user id is still not a Kiro session.
- **GitHub.** A monthly additional-usage limit locks the whole account until the next UTC month. Any other GitHub 402 stays on that model.
- **Thinking.** An OpenAI chat request clamps `max` and `ultra` effort to `xhigh`. A model that advertises `max`, including Codex `gpt-5.6-sol` and TokenRouter, keeps it.
- **Combos.** `/v1/models` publishes a combo's context and output as the smallest seat, and unions vision only when a seat has it. A web combo still publishes no LLM limits. A dashboard status error reports `authenticated: false`.
- **Responses.** A reasoning item closes before the answer or a tool call starts. An empty `tool_calls` array still does not open a call.
- **Kiro.** A turn that only carries tool results uses a neutral placeholder. An empty turn with no tool results still uses `continue`.
- **Media.** A model that cannot read images, audio, or PDF gets a text placeholder instead of the block. Remote images are fetched only for providers that need inline data, and a failed fetch leaves the original URL.
- **Ollama.** A final NDJSON record without a trailing newline is still translated, including its finish reason and usage. The SSE `[DONE]` marker is still not treated as a chunk.
- **Responses.** An empty `tool_calls` array no longer closes the answer early. A real tool call still closes the text first.
- **Responses.** Parallel tool calls keep their own chat index when arguments arrive after every call has started. A finished call sends its arguments once. An explicit `prompt_cache_key` is forwarded to Responses and is not invented.
- **Usage.** A non-streaming Responses or Codex body keeps its cache-read count. Claude cache stays exclusive, and a finished Ollama body reports its own prompt and cache counts.
- **Usage.** A non-streaming Antigravity response reads token counts from the wrapped `response.usageMetadata`, including cached tokens. A top-level count still wins when both are present.
- **Claude.** A blank thinking block is dropped before a DeepSeek or OpenCode Go DeepSeek request. A thinking block with text stays unsigned.
- **DashScope.** `cache_control` stays on Alibaba Coding, Model Studio, and Token Plan requests. Other OpenAI providers still drop it. A signature is always removed.
- **Routing.** Alibaba Token Plan and TokenRouter use their published transports instead of failing closed.
- **Antigravity.** A non-streaming request drops `stream_options`. A streaming request keeps it.
- **Codex CLI.** The current endpoint comes from the active `model_provider`, not from an earlier provider in the same file.
- **Web fetch.** A successful fetch clears only the web-fetch lock. A fetch failure does not lock that connection for chat.
- **Antigravity.** A Claude Code billing-header line is removed from the system prompt. The rest of the prompt stays.
- **Files.** An OpenAI `file` data URI becomes a Gemini inline part. A PDF becomes a Claude document. A non-PDF file is not sent as a Claude document, and a remote file URL is not fetched.
- **Responses.** A reasoning continuity token is kept on the chat hop so a later Responses request can restore it. The token is removed before a chat provider sees the body.
- **Fusion.** A non-streaming panel call drops `stream_options`. The judge still receives the client's streaming options.
- **Claude.** A `server_tool_use` block whose id is not `srvtoolu_` is dropped, along with its tool result. A real Anthropic server tool and a normal `tool_use` stay. An empty text block in the same message is removed.
- **Codex.** A bare `codex-auto-review` request routes to the Codex provider and keeps that upstream id. It uses the review quota and does not become the default model.
- **Claude.** `context_management` is kept for Anthropic and Anthropic-compatible nodes. Every other Claude-format provider drops it, so a gateway does not reject the request as an extra field.
- **MiniMax.** A Claude tool with no type is sent as `custom`. A tool that already has a type is left alone. DeepSeek and other Claude-format lanes do not get this default.
- **Gemini.** A tool-call thought signature is stored and replayed for the same model family and session. A Claude signature is not sent to Gemini, and a Gemini signature is not sent to Claude. A call with no cached signature keeps its existing default.
- **OpenCode Zen.** `muse-spark-1.3-contributor-free` only accepts `tool_choice: auto`. A named, required, or none choice is demoted. Other Muse models and a missing choice stay unchanged.
- **OpenCode Go.** Muse Spark drops a prior reasoning item and its encrypted token. Grok and GPT keep theirs. A Responses tool schema without `properties` gets an empty map.
- **Responses.** A prior assistant turn keeps its reasoning summary and encrypted continuity token. Empty thinking is not resent, and a user turn does not get a reasoning item.
- **Usage.** Xiaomi MiMo reads the published weekly quota. `percent` is remaining, and a date-only reset is midnight UTC. An API key that cannot read the quota returns that message instead of a made-up number. Token Plan is unchanged.
- **CLI.** Creating a combo stores `provider/model` ids. A model object or a name without `/` is not written into the chain.
- **Codex.** A `fast` service tier is sent as `priority`. Any other tier is dropped. A capacity error inside a 200 SSE response rotates accounts instead of retrying the same one. Real output stops the peek.
- **Claude.** A tool sent as `{function:{...}}` without a parent type is converted like a normal function tool. A Claude-shaped tool and a built-in tool are left alone.
- **TTS.** Xiaomi MiMo keeps the spoken text in the assistant turn. A language or style hint is a separate user instruction, and the voice stays in `audio.voice`. A request without a hint is unchanged.
- **Token saver.** Windows `find` output is grouped by parent directory. A drive-letter path is recognized as a file list, and a Unix path is unchanged.
- **Claude.** `count_tokens` counts text, tool name, tool input, tool result, and thinking text. A tool id or JSON wrapper is not billed as input.
- **STT.** Gemini's live-only transcription model uses the Live WebSocket instead of `generateContent`. Audio is sent only after setup completes. A normal Gemini speech model still uses REST. A custom STT model can opt in with transport `gemini-live`; any other transport value is ignored.
- **Token saver.** `git log` output keeps the commit header, author, date, subject, and short stat, and drops the body and embedded diff. A diff or status listing is not treated as a log. The compressed text is never longer than the input.
- **Providers.** A saved custom model stays on its own provider page even when another provider uses the same id. A renamed alias is still listed, and a built-in or non-LLM model is not shown as a custom LLM.
- **CLI.** `zevai show` reads the local Claude, Codex, OpenCode, Droid, Crush, Kilo, Cline, Pi, and Oh My Pi configs. It does not contact a server, does not write those files, and prints only a masked key.
- **Combos.** The capacity adapter can be configured from the combo page. Image, PDF, audio, and video pools stay empty and off until a real model is added. No default model is inserted. The model picker shows those capabilities and can filter by them.
- **Claude.** A native thinking block keeps its signature when that signature is Claude's. A foreign or empty block is dropped instead of being stamped with the canned signature. Compatible endpoints still get the canned signature. DeepSeek thinking is unchanged.
- **Models.** `GET /v1/models/{provider}/{model}` returns one entry from the same LLM catalog as `GET /v1/models`, including ids that contain slashes. A model the key cannot see is a 404, not a list. Kind lists such as `/v1/models/video` are unchanged.
- **API keys.** Bulk add fills the first free `name N` against keys already saved and names used earlier in the same paste. Re-adding a list no longer replaces `Key 1`. Cloudflare lines can include the account id.
- **Codex.** The provider page can import many ChatGPT accounts in one paste. A refresh token is stored only when it is present. The response returns ids and errors, never the tokens.
- **Providers from the current published catalog.** Agnes, API.airforce, Atria Dawn, B.AI, Dahl, OpenCode Zen, Runcrate, SenseNova, and Token Harbor are OpenAI-compatible connections. OpenCode Zen sends Claude models to `/messages`, GPT and Grok models to `/responses`, and the rest to `/chat/completions`.
- **CLI tools.** Pi, Crush, ForgeCode, Smelt, and CodeWhale can be applied from the dashboard. OpenDesign is a guide card because it inherits the host agent's endpoint.
- **Antigravity and Kiro MITM slots.** Claude 5.5 effort levels and Kiro's Claude Sonnet 5 / GPT 5.6 slots can be mapped. Unmapped models still pass through.
- **Command Code.** Requests now send the official CLI 1.88.0 identity headers. The session id stays stable for the same conversation and matches the body `threadId`. The catalog includes Kimi K3.1 Pro and the other current Command Code models.
- **Combos.** The list can be searched by name or model id. Rows can be selected together, deleted together, or switched to fallback, round-robin, or fusion in one step. Select page follows the search and the current page, so off-screen rows are not added.
- **Combos.** A compatible node with saved models stays selectable even when it has no active connection. Media pickers still ignore those LLM-only nodes. A node with no saved models is not invented.
- **API keys.** The created-key notice no longer says the key can never be shown again. It can be viewed or copied later from the list.
- **Gemini tool schemas.** Array `items` and object `properties` now follow Gemini's type rules, so a non-array field no longer carries `items` and gets rejected.
- **NVIDIA NIM.** Assistant `reasoning` aliases are folded into `reasoning_content` before the request is sent, avoiding the duplicate-field 400.
- **Ollama local media.** Phonon TTS talks to the saved Ollama host at `/v1/audio/speech`, falls back to an installed tag and the `default` voice, and catalogs the preset voices. Local embeddings use `/v1/embeddings` and send a bearer token only when a key is saved.
- **OpenCode Go.** Kimi K3.1 Pro is on the chat lane, with its own price so it does not inherit the generic Kimi rate. Claude Haiku 5.5 uses the messages lane and sends adaptive thinking instead of a budget that the upstream rejects.
- **GitHub Copilot.** Claude 5.5 dotted ids use the same thinking rules as the dashed ids. Opus 5.5 no longer sends `thinking.type disabled`, Sonnet 5.5 turns thinking off with `between_tools`, and Haiku 5.5 stays adaptive. Older Haiku still gets a budget.
- **GitHub Copilot.** The static fallback catalog follows the current public model list, including GPT-5.6, GPT-6, Claude Fable, and Gemini 4 Argon. Retired ids such as `gpt-5-mini` and internal aliases are no longer offered when live discovery is down. Live `/models` still wins.
- **Qoder.** Sonus (`smodel`) and Cantus (`cmodel`) stay routable when the account catalog omits them. A live entry for the same key still wins. A `10605` queue signal is a retryable 503, not a fake completion and not a billing block.
- **ElevenLabs.** Scribe v1 and v2 transcribe through `/v1/audio/transcriptions`. The request uses `xi-api-key` and `model_id`. Subtitles are returned only when upstream rendered them. An existing TTS key is reused.
- **Qoder.** A redeemed free-credit add-on now appears in quota. The year-9999 plan sentinel reads as never expires, and the add-on row links to Qoder's own usage page instead of borrowing that plan date.
- **Cline and API.airforce.** A non-stream completion wrapped as `{"success":true,"data":...}` is unwrapped before usage and translation. An error envelope stays wrapped. Other providers are not rewritten.
- **Codex CLI.** Named profiles can be saved from the Codex card. Each profile writes only its model to `~/.codex/<name>.config.toml` and points `model_provider` at `zevai`. The main config, auth file, and other profile keys stay untouched. `config` and path-escaping names are rejected.
- **Codex.** `cx/transcribe` uses the existing Codex OAuth connection. Audio is converted locally to mono 24 kHz PCM16 WAV and sent to ChatGPT's transcription endpoint. An OpenAI API key is not accepted. Only json and text are returned.
- **Kiro.** Anthropic snapshot ids such as `claude-sonnet-4-5-20250929` are folded onto the dotted alias Kiro accepts. `MiniMax-M2.5` is lowercased. A newer live catalog id is not rewritten.
- **Kiro.** Claude 4.7 and newer keep `xhigh` on the wire. Claude 4.6 still rejects that tier, so it is sent as `high`. `max` is no longer folded down.
- **API keys.** A key can have a lifetime token cap. `0` stays unlimited. A paused key is rejected even when keys are optional. Reset clears the counter without changing the cap.
- **OpenCode Free.** `mimo-v2.6-flash-free` keeps the OpenAI effort enum, including `none`, and drops `auto` instead of forwarding a value that lane rejects. Thinking streamed as `reasoning` or `reasoning_details` is also exposed as `reasoning_content`.
- **OpenCode Free.** A client session that is not already `ses_` is translated once into an inverted-timestamp id and reused. The same connection no longer mints a new session on every request.
- **Kimi.** OpenAI chat clients go to `/coding/v1/chat/completions` and Responses clients go to `/coding/v1/responses`, both with bearer auth. Claude clients stay on `/messages` with `x-api-key`.
- **Codex.** Token refresh waits until the access token is within 10 minutes of expiry. A newer saved refresh token is used instead of replaying a rotated one.
- **Codex.** Image generation records the exact token counts from `response.completed`. A stream without those counts is not guessed.
- **Codex.** Image generation skips a ChatGPT Free account and tries the next connection. The skipped account stays available for chat. An unknown plan is still tried.
- **Claude.** Current Opus, Sonnet, Haiku, Fable, and Mythos ids advertise PDF input. Claude 3 stays vision-only.
- **Hermes.** The settings card can target a named profile under `~/.hermes/profiles`. A bare directory is ignored. Apply and Reset stay on the selected profile, and the default home is unchanged.
- **Hermes.** Apply endpoint to all profiles refreshes the router URL and API key on profiles that already use the custom provider, and keeps each profile's model. A profile on another provider is skipped. Speech-to-text stays per profile.
- **Usage.** The provider filter reads distinct provider ids instead of loading every request body. A hidden provider stays out of the list.
- **Combos.** Cursor and Claude preset buttons create missing combos from the local catalogs. Existing names are skipped. Claude aliases follow the local CLI defaults.
- **Claude.** OAuth quota now reads the `cedar_ember` limit-reset grants. Spending one grant uses the account organization and the published reset endpoint. A missing grant is not invented.
- **Claude.** A `weekly_scoped` limit is shown as that model's weekly row. A missing or non-numeric window is omitted.
- **CLI.** `zevai connect` can write Claude Code, Codex, OpenCode, Droid, Crush, Kilo, Cline, Pi, and Oh My Pi. `--tools` selects them, `--model` sets the non-Claude model, and `show` prints the saved status with the key masked. A tool with no model is skipped instead of writing a placeholder. Claude Code remains the default when `--tools` is omitted. An existing key is still read through the reveal endpoint, because the key list never returns the secret.
- **Cursor.** Quota comes from DashboardService period usage, with the auth usage buckets as fallback. An empty or rejected response is no longer shown as unlimited.
- **Cursor.** `default` and `auto` are resolved to the account's agent-capable `defaultOn` model before AgentService Run. A catalog without that flag is left unchanged.
- **Proxy.** A relay request keeps authorization and content-type when the caller passes a `Headers` object. Spreading that object used to drop every header.
- **Hugging Face.** Image generation uses the Inference Providers router and the published model map. An unmapped id is rejected. Speech-to-text uses `router.huggingface.co/hf-inference`. The hidden TTS lane is unchanged because no replacement URL was published.
- **DeepSeek.** Duplicate tool names are removed before dispatch. The first definition wins. Other providers still keep duplicate names.
- **Gemini.** Tool schemas drop non-standard annotation fields such as `x-errorMessage`, `x-intellij-html-description`, and `x-taplo` before they reach upstream.
- **OpenCode Go.** DeepSeek models on the messages lane get an unsigned thinking placeholder when a tool turn has none. Existing thinking blocks stay as sent. MiniMax and Qwen on that lane are left alone.
- **OpenCode Go.** The Responses lane sends nested `reasoning.effort` and drops Chat-shaped `reasoning_effort` and `thinking` objects. The chat lane still uses those Chat fields.
- **Codex.** An explicit tool `strict` flag survives request normalization. A tool that did not set it stays unrestricted.
- **Hermes.** Apply can fill the Hermes 0.21.5 delegation and auxiliary model slots. A blank slot is left unchanged. Web Extract is not offered because it no longer calls a model. Restore only reverts slots this router wrote.
- **API keys.** Model access accepts `oc/*` and `!opus`. A provider alias matches its id. A deny-only list stays open except for the denied names. An empty list still allows every model.
- **Providers.** A provider page can override chat headers. Only changed rows are stored, so an untouched registry header still follows the built-in value. Host, Authorization, Cookie, and Content-Type cannot be replaced.
- **GLM.** GLM-5.3 and GLM-5.3-Flash no longer send `thinking.type: disabled` or `enable_thinking: false`. z.ai rejects that parameter. CodeBuddy can still turn those models off. OpenCode Go's paid Flash lane keeps its OpenAI effort shape.
- **Claude.** A user turn whose only block is `container_upload` is kept. Dropping it used to forward an empty message list.
- **Responses.** A zero usage placeholder no longer freezes `response.completed`. The direct chat route waits for the real usage trailer, then reports those counts. If the upstream stalls with no trailer and no end, the terminal event is sent after 3 seconds without invented numbers.
- **Claude.** Cleanup no longer turns an emptied trailing user turn into assistant prefill. A real assistant or Gemini model prefill is left alone. Otherwise the request ends with a short user turn.
- **Gemini.** A request that starts on a model turn now starts with a user turn. An unanswered `functionCall` is closed with a matching `functionResponse` instead of a text turn that Gemini still rejects.
- **Claude.** An OAuth request that omitted `x-claude-code-session-id` now copies the session id from `metadata.user_id`. A client-sent session id is left alone, and an API key does not get one invented.
- **Streaming.** A tool-call fragment that opens a new index without an `id` gets one before it reaches the client, so strict OpenAI clients no longer abort the turn.
- **Claude tool results.** An `image_url` inside a tool message becomes a Claude image block. A plain string result is left alone.
- **Claude cache.** A tool loop's final tool results get the fourth cache breakpoint when a slot is free. A normal user turn does not take that slot. The four-marker limit stays in place.
- **Gemini image.** A data URI or raw base64 reference image is sent as `inlineData` ahead of the prompt. A remote URL is not fetched. A text-only request stays text-only.
- **Rate limits.** Chat responses keep upstream `retry-after`, `x-should-retry`, and `anthropic-ratelimit-*` headers. Cookies, auth, and other upstream headers stay local. When every account is cooled down, the local `Retry-After` still wins.
- **OpenCode Free.** `deepseek-v4.1-flash-free` publishes a 330k context window. The free lane rejects larger prompts. The same id on another provider keeps the family window.
- **OpenCode Free.** `glm-5.3-flash-free` sends `reasoning_effort` and drops the z.ai `thinking` object that lane rejects. `deepseek-v4.1-flash-free` keeps `low`, and maps `medium` to `high` and `xhigh` to `max`. The z.ai GLM line is unchanged.
- **Antigravity.** An unadorned model such as `gemini-3.8-flash` follows the client effort when that tier exists. An explicit suffix wins over the body. A model with no tiered sibling is left unchanged.
- **Combos.** A request-scoped 400, such as a validation error or an unsupported parameter, tries the next member instead of stopping. The account is not cooled down. Insufficient credit still cools the account and moves on.
- **OpenAI.** `max_tokens` is renamed to `max_completion_tokens` before the request is sent. Current models reject the old field with 400.
- **OpenCode Go.** DeepSeek models drop `response_format`. That relay answers a bare 400 when the field is present.
- **Groq, Mistral, and Cerebras.** Replayed reasoning fields are removed from assistant turns. Those providers reject them on the next turn. Claude requests also drop `temperature`, which current Claude models reject.
- **Combos.** A 200 stream that finishes without client-visible content tries the next member. A content-filter finish is returned as-is. A slow stream is committed after 45 seconds instead of being dropped.
- **DeepSeek.** `deepseek-v4.1-flash` stays the client id and is sent upstream as `deepseek-flash`. The API rejects the catalog id with 400. A thinking suffix such as `(high)` is kept on the lookup and still stripped before the request.
- **Database.** Bound strings have embedded NUL bytes removed before SQLite sees them. better-sqlite3 no longer throws, and node:sqlite no longer keeps only the prefix.
- **GitHub Copilot.** Embeddings go to `api.githubcopilot.com/embeddings` with the Copilot token. The retired `models.github.ai` inference URL is no longer used.
- **Ollama.** `prompt_eval_cached_count` is recorded as cached tokens. It is a subset of the prompt count, not an extra charge.
- **Pi.** Apply no longer resets a hand-edited context window or max output. Each model has its own selectors, and a corrupt cap is kept as the previous valid value.
- **Gemini.** Tool schemas drop `errorMessage` and other annotation fields the schema proto rejects. A repeated `tool_call_id` gets a unique function-call id, and each call keeps its own result instead of the later turn's answer.
- **Ollama Cloud.** Quota falls back to `/api/balance` when `/api/usage` has no windows. Free plans show the monthly window and its signup-day reset. Allowance and purchased credits stay in dollars.
- **CodeBuddy CN.** A 6004 frequency-limit body becomes HTTP 429, and the retry time in the message is kept as the cooldown.
- **Claude.** A `refusal` stop reason is `content_filter`, and Anthropic's explanation is shown instead of an empty reply.
- **Model picker.** Search accepts `!exclude`, `-exclude`, and `/regex/`. A global regex is reset between models so an earlier match cannot hide the next one. Filtered results can be selected or cleared together, and the whole set is saved once.
- **Token saver.** A custom system prompt can be appended to OpenAI, Responses, Claude, Gemini, and Kiro requests without turning on Caveman or Ponytail. Kiro does not get a top-level `systemPrompt` field.
- **Headroom.** Claude, Command Code, Gemini, and Responses tool text is compressed in place. PDF documents, signed thinking, images, and tool ids stay on the original request.
- **Command Code.** Quota recognizes the short `go` and `individual-go-v1` plan ids, shows the 10-credit cap, and colors the remaining share. An unused window says so instead of showing no reset. Connection checks use `/alpha/whoami`.
- **Gemini 4.** Sampling params are dropped, and a merged user turn ends on the tool answer. Older Gemini models keep both.
- **Gemini.** A `$ref` key inside a tool result is renamed before the request is sent. A tool parameter named `properties` no longer makes the properties map look like a schema node.
- **Gemini 4 Argon.** The model is available on Gemini, Vertex, and Antigravity, including the high, medium, and low tiers. Vertex uses `global` instead of a regional location. Thinking cannot be disabled.
- **Quota.** Claude and Codex can ping at fixed local times, with the timezone and a preview of the day's slots. A scheduled account does not also need the reset ping. A missed slot is sent only inside 30 minutes.
- **Dashboard.** The connection proxy menu and tooltips render outside the scrolling list, so a long list no longer cuts them off. The menu flips upward when there is no room below.
- **Usage.** Today and 24-hour stats fall back to the stored token columns when a history row has no `prompt_tokens` field. A padded API key still matches its saved name.
- **Hermes.** An Audio STT toggle points the profile at `/v1/audio/transcriptions` and keeps the existing API key reference. Restore puts the previous speech-to-text block back. A profile that already has its own STT key is left alone.
- **API keys.** A key can be limited to selected combos. An empty selection still allows every combo. Chat, search, fetch, and media routes honor the same list, and the model catalog hides the rest.
- **Quota.** `/dashboard/quota?provider=claude` opens that provider filter, and choosing a provider updates the address so the view can be bookmarked. Invalid values fall back to all providers.
- **API keys.** The endpoint page can limit a key to selected models. An empty selection still allows every model. A combo runs only when the combo itself is allowed and every model inside it is allowed.
- **Usage.** The overview has an All period. Stats use the existing full history, and the chart fills every stored day through today. `/dashboard/usage?period=all` opens that view. A corrupt early date cannot expand the chart past ten years.
- **Usage.** The trend chart can show request counts as well as tokens and cost. Each history row counts as one request, and daily buckets use the stored request total.
- **Usage.** The overview now has provider and top-model breakdown charts. They rank the stored request, token, and cost totals. A catalog name is used when one exists. Otherwise the stored id is shown.
- **CLI tools.** Apply no longer writes the `sk_zevai` placeholder. An empty or placeholder key is replaced with the first active dashboard key, and stays empty when none exists.
- **Translator.** Claude thinking blocks no longer open an empty `<think>` tag in OpenAI content. The text stays in `reasoning_content`.

# v1.1.54 (2026-11-04)

## Features
- **Cursor MITM.** Mapped Cursor models are decoded from the agent protobuf and sent through this router. Unmapped models stay on Cursor, so the IDE keeps working when nothing is mapped.
- **CodeBuddy CN quota cookie.** The China edition can save a web cookie after a real quota probe. The cookie is stored only on CodeBuddy CN connections.
- **ComfyUI image generation.** ComfyUI submits a checkpoint workflow, waits for history, and returns the image. It needs a local ComfyUI server with a checkpoint installed.
- **Key usage where a provider publishes it.** OpenRouter shows remaining credit. OpenAI and Anthropic show organization usage only with an admin key; Anthropic also needs an organization id. Groq, Mistral, Together, Gemini, Fireworks, Perplexity, Vertex, and Azure report that no key balance API exists instead of looking unimplemented.
- **v1.1 routing flags in Profile.** Adaptive shadow and Adaptive route change account scoring. The other flags are saved and can still be forced with `ZEVAI_V11_*` env vars, which override the stored value.
- **PXPIPE is visible in Token Saver.**

## Removed
- **Hidden providers are deleted.** Trae, Windsurf, Zed, Devin CLI, Cartesia, PlayHT, Coqui, and Tortoise are removed from the dashboard, executors, OAuth, and model catalog. Existing database rows are left in place.

# v1.1.53 (2026-11-03)

## Features
- **One Context Inject file holds both slots.** System text and prefill turns live on the same file. The System and Prefill buttons switch which box you edit; they do not create a second file. A filled slot shows as an orange chip. An empty slot is a plus, not a label. Prefill turns are inserted after the system prompt for OpenAI, Claude, Gemini, Kiro, and CommandCode requests. Older files that stored the turn list in the body still inject.

# v1.1.52 (2026-10-31)

## Fixes
- **Antigravity thinking works from OMP.** Claude models on `ag/`, including Opus 4.6, dropped `thinking` when the request was wrapped for Cloud Code, so a thinking level never reached Antigravity. Claude now sends `thinkingConfig` with `thinkingBudget` and `includeThoughts` when the client asks. Gemini chat models, including `gemini-pro-agent`, already accepted an effort and now receive one because `/v1/models` advertises reasoning levels `none`, `low`, `medium`, `high`, `xhigh`, and `max`. `gemini-3-flash` and the image model stay off that ladder. Thought text marked `thought: true` is returned as `reasoning_content` even without a `thoughtSignature`. `none` still turns thinking off.

# v1.1.51 (2026-10-31)

## Fixes
- **CodeBuddy and CodeBuddy CN thinking works from OMP.** Both `cb/` and `cb-cn/` were dropping `reasoning_effort` before the request reached CodeBuddy, so a thinking level never arrived. The effort is now forwarded, with `reasoning_summary: auto`, only when the client asks. `/v1/models` advertises reasoning levels `none`, `low`, `medium`, `high`, `xhigh`, and `max` for every CodeBuddy chat model, including Claude and Gemini ids that OMP otherwise treats as unable to send `reasoning_effort`. `none` still turns thinking off.

# v1.1.50 (2026-10-31)

## Fixes
- **Kiro Claude and MiniMax thinking works from OMP.** `/v1/models` now advertises reasoning levels `none`, `low`, `medium`, and `high` for those models. OMP was copying the bundled Claude catalog, which omits `reasoning_effort`, so a thinking level never reached the router and Kiro answered with no thinking block. Opus 4.6 and newer also get Kiro's native effort when the client sends adaptive thinking or a `-thinking` model with no explicit level. `none` still turns thinking off. Older Claude models keep the `<thinking_mode>` tag.

# v1.1.49 (2026-10-30)

## Features
- **Per-model context files.** Each Context Inject file has a **Models** field (comma-separated, `*` wildcard). Patterns match `provider/model`, `alias/model`, the bare model id, or the model/combo name the client sent. Empty means all models.
- **Test injection** panel on the Context Inject page. It sends one real request to the chosen model with a one-time check code appended to the injected context, and passes only if the model replies with that code. It also lists which files apply to that model.

## Fixes
- **Context no longer stacks on retries and fallbacks.** In native passthrough the injector edited the client's `messages`/`system` arrays in place, so each retry or fallback account added another copy. The injector now replaces the containers it touches.
- **Chat Completions system arrays get `{type:"text"}` parts.** They received the Responses-only `input_text` type before.
- **Kiro requests now receive context.** Context goes into the first user turn, which Kiro keeps byte-identical for its prompt cache. Before, nothing was injected, but the log still showed `CONTEXT:n`.
- **Claude OAuth billing header stays `system[0]`.** Context is inserted after the billing header and the Claude Code identity block.
- **`CONTEXT:n` is logged only when the body was actually changed.**

# v1.1.48 (2026-10-30)

## Changes
- **Translators load with plain ES imports.** `open-sse/translator/index.js` registered translators through `require()` on first use, which works only in the bundled app. It now imports each translator statically, and translators register through `open-sse/translator/registry.js`. `initTranslators()` and the per-route init code are gone, and tests no longer need the `registerAll.js` shim.
- **Releases create a git tag.** `npm run release` tags the release commit `vX.Y.Z` and pushes the tag after `main`.
- **Lint passes with no warnings.**
- **`npm audit` reports 0 vulnerabilities.** `node-forge` (used for the MITM root CA) moves to `^1.4.2` for GHSA-86w9-cpqp-85rv; dev-only `body-parser`, `qs`, `zod` and `vitest` (`4.1.12`) are updated too.

# v1.1.47 (2026-10-30)

## Fixes
- **Quota 429s are no longer replayed.** OpenCode Free answers `FreeUsageLimitError` per IP per day, and the router retried it on the same public connection, spending what was left of the quota. OpenCode now returns the 429 at once. Grok CLI had its own 429/5xx retry loop inside the router's retry loop, so one request could reach up to 9 upstream calls; that inner loop is off and the router's retry alone applies. OpenCode's inner 5xx loop is off for the same reason: with a dead proxy one request took ~30s before failing, now ~2.5s.
- **A connect timeout moves to the next account instead of retrying the same one.** The executor never recognized its own connect timeout (fetch rejects with the abort reason, not an `AbortError`), so it replayed the request against the 502 retry budget.
- **No-auth proxy rotation skips proxies whose last test failed**, and keeps rotating through all pools if every one failed. The pool's `strictProxy` setting now reaches the request, so a dead strict proxy errors instead of silently sending the request without a proxy.
- **HTTP 200 responses with an error body keep their real status.** They were all reported as 502, so quota or auth errors (`insufficient_quota`, `invalid_api_key`, `code: 429`) did not lock the account. They now map to 429, 401 or 402 when the body says so.
- **Model test errors are readable.** Errors like `HTTP 400: [400]: {"error":{...}}` now read `HTTP 400: Upstream request failed: Model is unavailable.`
- **Test All shows why a connection failed**, under the connection name, instead of only an ERROR tag.
- **Installs without Bun get it automatically.** Only `install.sh` installed Bun, so `npm i -g zevairouter`, `zevai update` and dashboard updates left OpenCode Free broken. On startup the router now installs Bun in the background into `~/.zevai/runtime` when none is found (set `ZEVAI_SKIP_BUN_INSTALL=1` to opt out).
- **A failed dashboard update brings the old version back up.** The app was stopped before installing and only relaunched on success, so installs without systemd stayed down after a failed update.
- **Stopping the router lets it save its data first.** On SIGINT/SIGTERM the CLI killed the server with SIGKILL, losing up to 5s of usage rows and skipping the database close. It now sends SIGTERM and waits up to 4s.
- **`/api/health/ready` returns 200 on a fresh install.** It returned 503 until a provider connection existed, though no-auth providers already work.
- **Old update rollback copies are cleaned up.** Copies left in the temp dir by an interrupted update are removed after a day.
- **Releases push to GitHub only after npm has the version**, so a failed publish no longer leaves a public version bump that npm does not have.

# v1.1.46 (2026-10-30)

## Features
- **OpenBot desktop app in CLI Tools.** A new OpenBot card lists every model the router serves, grouped by provider, and syncs the ones you tick into an OpenBot endpoint that already points at this router. OpenBot allows 64 models per endpoint, so the card caps the selection there; models an OpenBot agent is running on stay checked so no agent loses its model, and ids OpenBot refuses (such as `cf/@cf/...`) are shown but cannot be picked. Only that endpoint's `models` list in `openbot-custom-providers-v1.json` changes: its keychain-sealed API key and every other endpoint are copied unchanged, the file is backed up first, and the sync is refused while OpenBot is open because OpenBot reads endpoints only at start and would overwrite the change.
- **OMP and OpenBot show their official logos in CLI Tools.** OMP uses the π mark from omp.sh and OpenBot its desktop app icon, instead of generic Material icons.

# v1.1.45 (2026-10-30)

## Fixes
- **Grok CLI models work again.** `cli-chat-proxy.grok.com` now rejects `/v1/responses` from client version `0.2.93` with HTTP 426 ("outdated, update to 1.0.13 or later"), so every `gcli/*` request failed. The router now identifies as Grok Build `1.0.70`, and the version lives in one place (`src/shared/constants/grokCli.js`) instead of being copied across the executor, OAuth, bulk import, usage and connection test code.
- **CodeBuddy requests use the current CLI fingerprint `2.178.1`** (was `2.135.0`).
- **Grok CLI adds `grok-4.7`, `grok-4.7-build-fast` and `grok-4.6`**, each with `-low`/`-medium`/`-high`/`-xhigh` effort variants (500K context, as listed by `cli-chat-proxy` `/v1/models`). The `-xhigh` suffix is now recognized as a reasoning effort.
- **OpenCode Free (`oc/*`) works again.** For days every free model answered 429 `FreeUsageLimitError` and never reset, because OpenCode now accepts only requests that look like its own CLI. Tested against `opencode` 1.19.5 from the same IP, a request passes only when the system prompt carries the CLI's `<env>` block, the body has tools, and the request comes from the Bun runtime (the same body sent from Node gets 429). The router now adds a neutral `<env>` block and sends OpenCode requests through a `bun` child process (`open-sse/utils/bunFetch.js`), keeping connection and env proxies. Bun is found via `ZEVAI_BUN_BIN`, `~/.bun/bin`, next to `node`, `~/.local/bin`, Homebrew or `PATH`; `install.sh` installs it with npm and the Docker image ships it. Without Bun, `oc/*` requests fail with an "install Bun" error.
- **OpenCode Free live probe tells working, dead and untested models apart.** It used to report the free-quota 429 as a plain error on every model, so a used-up quota looked like every model was broken, and it kept spending quota on the rest. The probe now marks that answer `Free quota used up`, stops after it and lists the remaining models as `Not tested`. Saved `oc/*` models that `opencode.ai/zen/v1/models` no longer lists show `Retired upstream` and are left out of the probe; `Model is unavailable` reads as Unavailable and `ModelProtocolUnsupported` as Protocol unsupported. A 200 stream counts as working only if it carries a completion chunk and no error event. `minimax-m3.1-flash-free`, retired by OpenCode, is no longer in the built-in `oc` list.
- **Cloudflare Workers AI gets a Live Probe for chat and image models.** The provider page now has a `Live Probe Models` button. It reads the selected account's Workers AI catalog (no neurons used), lists its chat and text-to-image models next to the built-in and saved `cf/*` models, and probes the selected ones with one real request each: a short chat completion, or a small image generation through the router's own Cloudflare image adapter. Results tell `Works` apart from `Paid plan only` (5035), `No access` (5018), `Deprecated` (5028), `License agreement needed` (5016), `Not a chat model` (task-specific input) and `Unavailable`; a used-up daily allocation (4006) or rejected token stops the scan and marks the rest `Not tested`. Paid-plan models start unselected, and the probe asks for confirmation because image probes cost far more neurons than chat. Working chat models can be added to the router from the modal. `@cf/meta/llama-3.1-8b-instruct-awq`, deprecated by Cloudflare on 2026-05-30, is no longer in the built-in list.

## Removed
- **MiMo Code Free (`mmf/*`, provider `mimo-free`).** Xiaomi's `free-ai` chat endpoint still issues tokens but rejects every model id with `Unsupported model`, and the current MiMo Code CLI (0.1.16) no longer uses it. The free MiMo model is still available as `oc/mimo-v2.6-flash-free`.

# v1.1.44 (2026-10-28)

## Changes
- **OpenAI Compatible custom providers accept more than one API key.** Adding a second connection to an OpenAI Compatible node used to fail with "Only one connection is allowed for this OpenAI Compatible node". Each node now takes several keys, like Anthropic Compatible nodes already did, so the router can rotate and fall back between them. Custom Embedding nodes still allow one connection.

# v1.1.43 (2026-10-28)

## Changes
- **Google Flow shows its real logo and a single "Add" button.** The provider icon is now Google Flow's own mark instead of an "FL" initials badge. The duplicate top "Add account" button is gone: the Connections card has one **Add** button (and **Import local profiles**), and its dialog still leads with Google sign-in. The setup guide now points at that **Add** button.

## Fixes
- **A newly added Flow account is marked active, not "unknown".** An import validates one profile to avoid opening a browser probe per account; a freshly signed-in account that was not that probe stayed `unknown` even though it worked. The in-dashboard "Add" flow now validates the account you just signed in, so it shows active immediately.

# v1.1.42 (2026-10-28)

## Changes
- **Google Flow has one "Add account" button again.** The one-click Google sign-in now lives inside the existing Add-account dialog instead of a second button beside it: the dialog leads with **Sign in with Google** (opens the sign-in and imports automatically) and keeps the manual profile/token fields behind an "Add an already-signed-in profile by hand" toggle. Removes the duplicate button that shipped in v1.1.41.

## Fixes
- **Adding a Flow account no longer flips existing accounts to "unknown".** An import validates only one profile (to avoid opening a browser probe per account), and it was overwriting every other account's status with `unknown` — so adding a new Google account made already-working accounts look broken. Re-import now keeps each non-validated account's existing status and only sets the freshly validated one to active.
- **The video and image skills tell agents what to do when Flow has no credits or no account.** On HTTP 401/402 or no connected account, they now stop retrying and tell the user to add a Google account from the dashboard instead of failing silently.

# v1.1.41 (2026-10-28)

## Features
- **Add a Google Flow account from the dashboard with one click.** The Google Flow provider page now has an **Add account** button: it opens the Google sign-in for you, picks the next free profile name (so a new account never overwrites an earlier one), and imports the account automatically once you finish signing in — no profile name to invent and no daemon token to paste. On a desktop router (macOS / Windows) Chrome opens on screen; on a headless VPS it drives the installed `flow-login` helper and shows the VNC password and the exact SSH-tunnel command in the dialog. The daemon token and URL are reused from an existing connection. The **How to add a Google account** guide now leads with this button and frames the gflow/daemon steps as one-time setup.

# v1.1.40 (2026-10-24)

## Features
- **The Google Flow page shows how to add an account.** A **How to add a Google account** guide on the Google Flow provider page walks through installing gflow, signing in each Google account, starting the daemon and importing it, with copyable commands for a router on your own computer (Windows or macOS) and for a router on a VPS. Its **Import local profiles** button opens the import form directly.
- **One-command Google Flow setup for a headless VPS.** `sudo bash "$(npm root -g)/zevairouter/scripts/flow-vps-setup.sh"` installs real Google Chrome, Xvfb, ffmpeg and gflow-cli for a dedicated `flow` user, applies the gflow patch, runs the daemon on `127.0.0.1:8077` with a 6-hourly session renew, sets `GFLOW_BIN` for a root-run router, and prints the daemon token. It also installs `flow-login <profile>`, which signs one Google account in through a password-protected VNC reachable only over an SSH tunnel, from Windows or macOS. Re-running keeps the token and signed-in accounts.

# v1.1.39 (2026-10-23)

## Features
- **Agent skills are served by the router itself.** Every install now ships its skills and serves them at `/skills/<id>/SKILL.md`, readable without an API key. Dashboard → Agent Skills copies links on the address you opened it with, and links inside a served skill (plus its `ZEVAI_URL` example) point at that router, honouring `BASE_URL`. Skills now always match the installed router version, and they work while the GitHub repository is private, where the old `raw.githubusercontent.com` links returned 404. Only catalog skill ids are served.
- **The video skill defaults to Google Flow Omni.** Agents use the model the user names, otherwise `flow/omni-flash` (or `flow/omni-flash-long` beyond 10 seconds), always send an `Idempotency-Key`, and never resubmit a failed job with a new key. The image skill lists the Flow Nano Banana models and aspect sizes.

## Fixes
- **Re-importing Flow profiles no longer revokes I2V consent.** Import local profiles overwrote each existing connection&apos;s **I2V upload consent confirmed** with the import form&apos;s checkbox, so re-importing with the box unticked silently disabled long video on accounts that had it. Re-import now keeps a confirmed consent; turn it off by editing the connection. `.env.example` also shows the `GFLOW_BIN` wrapper needed when the router and gflow run as different OS users.

# v1.1.38 (2026-10-23)

## Fixes
- **OpenCode free models work with tool-using agents.** OpenCode's free endpoint rejects the optional OpenAI `name` field on messages with HTTP 400 ("\"name\" is not supported by this endpoint"). Agents such as Hermes send it on every tool result, so any turn after the first tool call failed on `oc/*` models. The field is now dropped before the request is sent.

# v1.1.37 (2026-10-23)

## Features
- **Google Flow is a first-class image and video provider.** Add or one-click import local `gflow-cli` browser profiles, then use `flow/nano2`, `flow/nano2-lite`, `flow/nano-pro`, Veo 3.1 Lite/Fast/Quality, Omni Flash, or `flow/omni-flash-long` through the existing OpenAI-style image/video routes. The router checks each account&apos;s authentication and credit floor before accepting billable work, rotates only on pre-creation auth/quota failures, persists asynchronous jobs, and serves completed MP4s with private tokens and HTTP Range support.
- **Flow long-video generation supports 10–60 seconds.** `flow/omni-flash-long` creates a 10-second T2V opening segment, continues later segments with last-frame I2V, then joins compatible MP4 streams without re-encoding. Durations are explicit 10-second steps; `ffmpeg` and Google&apos;s one-time image-rights confirmation are checked before credit spend.

## Security
- **Flow helper URLs are loopback-only by default.** Connection values cannot turn server-side Flow requests into arbitrary outbound fetches; trusted remote helpers require `FLOW_ALLOW_REMOTE_DAEMON=1`. Browser cookies never enter ZevaiRouter, and video files are served only from router-derived paths using per-job content tokens.

## Fixes
- **Executor-backed media errors retain their upstream status.** Image/video adapters can return 401/402/403/429 to the normal account fallback instead of collapsing every failure to 502. Binary image responses preserve the generated image&apos;s real MIME type, and Flow polling no longer requires clients to retain `x-connection-id`.
- **Finished Flow video URLs work behind a reverse proxy.** `video.url` is built from `BASE_URL`, else `X-Forwarded-Proto`/`X-Forwarded-Host`, instead of the internal listener, so a router behind nginx/Caddy no longer hands out `http://localhost:1997/...` links. A `BASE_URL` path prefix is kept.
- **Long video finds `ffmpeg` under launchd/systemd.** Services run with a minimal `PATH` that omits `/opt/homebrew/bin`; ffmpeg is now resolved from `FFMPEG_PATH`, `PATH`, then standard install locations.
- **The dashboard video playground waits up to 30 minutes** for a job instead of 10, so 60-second Flow videos (six sequential segments) are not reported as timed out while still rendering.
- **Flow long video now has the length it reports.** Omni segments are requested with an explicit 10-second duration; previously gflow fell back to Flow's 8-second default, so a 20-second `flow/omni-flash-long` job produced a 16-second file while `video.duration` said 20. Veo models get no duration, because flow.google.com offers no duration control for Veo and gflow refuses the run when one is passed.
- **Flow jobs no longer fail after Flow has already charged for them.** gflow-cli 0.88–0.89 reads Flow's replies through Chrome's DevTools buffer, which evicts bodies under load; on a 2 vCPU / 2 GB host 2 of 3 long videos failed with "submit reply arrived but its body was unreadable" after billing. The package now ships `scripts/gflow-reply-capture.py`, an idempotent patch that keeps the page's own copy of each Flow reply and falls back to it, and waits up to 90 seconds for the signed video URL. Verified on gflow 0.88.0 and 0.89.0, and live with every reply forced unreadable: an image and a 20-second long video both completed.
- **Long-video segments retry only when nothing was billed.** A segment that gflow fails before Flow's submit click (the editor did not load, or the composer cohort flapped) is retried up to three times; failures that may already be billed, including a failed download of a finished clip, fail the job instead of paying twice.
- **Flow uses one account until its credits run out, then the next.** An account whose live balance cannot pay even the cheapest request for that model is parked for one hour instead of two minutes, so five Pro accounts in priority order no longer re-probe an empty account (a Chrome launch each time) on every request. An account that is only short for a longer job, or whose balance is an estimate, is retried after two minutes.
- **Flow generations run one at a time.** Video jobs share a first-come, first-served queue across every Flow account, and image requests wait for a running render, so a small host never runs two Chrome renders side by side. A job's cost is debited from a per-account credit ledger when it is queued, so later requests rotate to the next account before the first one is overcommitted, without stalling on a live balance read while that account is rendering.
- **A Flow job moves to the next account when Flow refuses the one it started on.** Accounts Flow serves with its chat-style ("agent-only") composer could answer a request with "We noticed some unusual activity", and gflow 0.88–0.89 then waited the full 10-minute video budget before failing. The shipped gflow patch now recognises that refusal (and any agent turn that ends with no clip, no queue entry and no credit gate) within seconds, and ZevaiRouter hands the queued job to the next eligible account, which must have credits for every remaining segment and, for long video, I2V consent. The refused account is parked for three hours, because Flow's bot score decays over hours and retrying sooner only feeds it. Failures whose outcome is unknown, such as a timeout after a generation started, still fail the job instead of moving it, so a clip is never paid for twice.

# v1.1.36 (2026-10-23)

## Changed
- **Kiro lists only its real models.** `/v1/models`, OMP discovery and the dashboard now show the base models from Kiro's catalog (21 for a current account) instead of four entries per model. The router's `-thinking`, `-agentic` and `-thinking-agentic` variants are no longer listed, but an explicit `kr/<model>-thinking` (or `-agentic`) request still routes exactly as before, so existing configs and combos keep working.

# v1.1.35 (2026-10-23)

## Features
- **Kiro provider page has a Live Probe Models button.** It reads Kiro's `ListAvailableModels` for the selected connection (no credits) and lists each base model with its live context/output limits and credit multiplier, merged with saved and `kr/*` alias candidates. Selected models can then be probed with a real pinned completion (max 3 concurrent, stops if the credential is rejected); only an explicit invalid-model answer marks a model unavailable. API-key logins without a CodeWhisperer profile can save the verified models to the connection. CodeBuddy and Kiro discovery now share one probe scanner.

## Changed
- **Kiro no longer ships a hardcoded model list.** `kr/*` models come only from each account's live `ListAvailableModels` answer, and `/v1/models` advertises Kiro's own context/output limits (for example `kr/gpt-5.6-sol` is now 922K/128K instead of 272K) and image support. Text-only Kiro models are detected from the live catalog instead of a static strip list. The provider page, model picker, CLI tool mapping and `/v1/models/info` read the live list. **API-key Kiro accounts (no CodeWhisperer profile) advertise no models until you run Live Probe Models and save the verified ones**; they previously got the static list. Explicitly requested `kr/<model>` IDs still route as before.

# v1.1.34 (2026-10-23)

## Removed
- **Notion AI (Experimental) provider.** The `notion-ai` provider and its `na/` models, the "Experimental Web Providers" dashboard section, the Notion workspace fields in the connection dialogs, and the optional `tls-client-node` runtime that postinstall and every launch tried to install are gone. Existing Notion connections stay in the database but no longer route; delete them from the dashboard if you added one.

## Security
- **Requests for an unknown provider no longer go to OpenAI.** The default executor fell back to the OpenAI endpoint for any provider it did not recognize, so a stored connection for a removed provider (for example a Notion `token_v2` cookie) would be sent as a Bearer token to `api.openai.com`. Unknown providers now fail with `400 Unknown provider` and no outbound request; `openai-compatible-*` and `anthropic-compatible-*` are unaffected.
- **Grok Build config is owner-only and written atomically.** `~/.grok/config.toml` holds the API key, but `0600` was only applied when the file was created, so an existing `0644` file stayed world-readable, and a crash or two concurrent saves could truncate it.
- **`/codex/*` now requires an API key like `/v1/*`.** The path is rewritten to `/api/v1/responses` after the guard runs, and the guard did not list `/codex`, so a remote caller reached the Responses API with only the handler's own check. With **Require API key** off, that check passes without a key.
- **Root CA private key is owner-only.** `~/.zevai/mitm/rootCA.key` was written with default permissions (usually `0644`). That CA is installed as a trusted root, so any local user could mint certificates the machine trusts. New keys are written `0600` in a `0700` directory, and existing keys are repaired on startup.
- **Database and backups are owner-only.** `data.sqlite`, its `-wal`/`-shm` files, the sql.js temp file and every backup hold provider tokens and API keys but used default permissions. The `db` and `backups` directories are now `0700` and the files `0600`, repaired on startup.
- **Update and Shutdown only kill the router's own processes.** Process cleanup matched any `ps` line containing `zevai`, `next-server` or `cloudflared` and sent `kill -9`, which killed unrelated dev servers, the user's own tunnels, and editors with files open under the repo. It now kills the process tree of the CLI that launched the server, plus binaries the router installed under `~/.zevai/bin` and `~/.zevai/runtime`.
- **`/v1/models` no longer advertises hidden no-auth providers.** Devin CLI (`dv/`), Coqui and Tortoise are hidden from the Providers page but need no connection, so every client that discovers models from the list (Hermes, OMP) picked up all 35 `dv/` models. Picking one runs the local `devin acp` binary on the router host, which can execute shell commands. They are now left out of the list; an explicit `devin-cli/<model>` request still resolves.

## Fixes
- **Adaptive routing no longer freezes a circuit until restart.** A half-open circuit's recovery probe was released only by the attempt lease. A failed token refresh, a planner error, or an exhausted attempt budget skipped that, the probe stayed "in flight" forever, and every candidate behind that circuit was rejected until the process restarted. Those paths now hand the probe back.
- **Budgeted keys no longer get 429 for a minute after a failed embeddings, image, audio or video request.** When one of those handlers threw, the key's budget slot stayed held until the 60s idle reclaim. The slot is now released immediately, as chat already did.
- **Streamed Claude responses report real prompt tokens.** Anthropic sends input and cache tokens in `message_start` and only output tokens in `message_delta`, so OpenAI-format clients and usage/cost accounting saw `prompt_tokens: 0` on every streamed Claude request.
- **A revoked refresh token no longer turns embeddings and image requests into a 500.** The refresh error escaped the handler, so the account was never marked unavailable and the next request picked it again. The upstream 401 now reaches the normal account fallback.
- **Background token refresh resumes after re-authorization.** One permanent refresh failure parked the connection until restart, even after the user reconnected it. A new refresh token now makes it eligible again.
- **MITM hosts entries never delete the user's own lines.** Matching used substrings, so stopping MITM removed any line mentioning a target host (blocklists, comments), and `cloudcode-pa.googleapis.com` counted as active when only `daily-cloudcode-pa.googleapis.com` was present. Hosts are matched exactly, router lines are tagged `# zevairouter`, and only router lines are removed.
- **A corrupt legacy `db.json` no longer loses all accounts.** A file that failed to parse was treated as missing; the import committed without providers, keys or settings and was marked done, so a repaired file was never imported. The import is now skipped with an error and retried on the next start.
- **Grok Build settings no longer corrupt `config.toml`.** The editor only recognized double-quoted values and bare `[section]` headers, so `default = 'x'` gained a duplicate key and `[models] # comment` a second `[models]` table, and Grok could no longer read the file. It now parses and writes real TOML; comments other than ZevaiRouter's restore markers are not preserved.
- **sql.js startup no longer stays locked after a crash.** An empty lock file, or one holding the current PID after a restart (PID 1 in Docker), was treated as owned by a live process and the database refused to open. Stale locks are reclaimed; a lock held by another live process is still respected.
- **Linux re-trusts a regenerated MITM root CA.** The install check only tested that the anchor file existed, so after the CA was regenerated the old one stayed trusted and every intercepted connection failed. It now compares fingerprints.
- **A crash while saving tunnel state no longer changes the public tunnel URL.** `state.json` was written in place and a parse error read as "no state", so a new tunnel ID was generated. It is now written atomically with mode `0600`, and a corrupt file falls back to the last good copy.
- **Claude-format clients get the provider's real usage from OpenAI-style streams.** Providers that send usage in a separate final chunk after `finish_reason` (qwen and iflow request this) had that chunk dropped, so Claude Code saw estimated token counts. `message_delta` and `message_stop` now wait for the usage chunk or the end of the stream, and are still sent exactly once when no usage arrives.
- **A 401 from a provider that cannot refresh no longer waits 3s before failing over.** Cursor, Qoder, Trae, Windsurf, Zed and connections without a refresh token went through two retry delays for a refresh that could never succeed. The refresh is now skipped; providers that can refresh keep their retries.
- **Terminal UI works with `--host <address>`.** It always called `localhost`, so a server bound to a specific address answered every menu with "Failed to fetch".
- **IPv6 loopback is recognized.** `HOSTNAME=::1` and `Host: [::1]:port` were never treated as local, so local-only routes and the login-disabled shortcut were refused.
- **`PATCH /api/settings` answers 400 for a non-object body** instead of a 500 with the raw error.

## Internal
- **`npm run release` refuses to run outside `main`.** The release commit was made on the current branch but `main` was pushed, so a release from another branch published a tree whose commit never reached `origin/main`.

# v1.1.33 (2026-10-22)

## Features
- **Live Probe for OpenCode Free models.** Added a dedicated discovery modal and endpoint (`/api/providers/opencode/discover-models`) to probe upstream `opencode.ai/zen/v1/models` in real time. Shows candidate status, live ping latencies, and provides one-click model registration directly into the router.

## Fixes
- **Restore OpenCode Free provider functionality.** Fixed upstream `403 FreeTierError` by matching OpenCode CLI's session/request ID generator, injecting the required `read` tool with `tool_choice: "none"`, forcing upstream streaming with transparent SSE-to-JSON fallback, and updating the catalog with current active models (`big-pickle`, `beam-free`, `deepseek-v4.1-flash-free`, etc.).
- **OpenCode CLI settings path resolution.** Resolved both `opencode.json` and `opencode.jsonc` across all configuration endpoints.

# v1.1.32 (2026-10-22)

## Fixes
- **Isolate Kiro `conversationId` per session.** In OpenAI-to-Kiro translation, `conversationId` was derived after normalizing `system` messages into `user` messages, causing every OMP and OpenAI-format client session to hash the static system prompt and share the exact same `conversationId`. This caused upstream AWS Kiro to leak previous project context, memory, and command state into newly opened projects. The translator now extracts the genuine opening user message (and supports `prompt_cache_key`/`session_id` scoping), ensuring each project and topic has an isolated session ID.

# v1.1.31 (2026-10-22)

## Features
- **One-click OMP setup.** The CLI Tools page has an OMP card that writes a `zevai` provider (OpenAI-compatible, `openai-models-list` discovery) into `~/.omp/agent/models.yml`. Other providers and comments in the file are kept, the write is atomic with mode `0600` because the file holds the API key, an unparseable file is reported and never overwritten, and Reset removes only the `zevai` entry. The route is local-only.

## Fixes
- **Antigravity no longer rejects images with "Base64 decoding failed".** The prompt cloaker inserted a zero-width joiner into every match of words like `cursor` or `cline`, including matches inside image base64 (`AIDEr`, `CLinE` turn up in random bytes), so the upstream rejected the request on every retry. `inlineData`/`fileData` payloads and `thoughtSignature` values are now passed through byte-identical; prose is still cloaked.
- **`/v1/models` stops advertising models no account can serve.** When an upstream answers that the model itself is unavailable (404/410, CodeBuddy 11102/11158, Cloudflare "not available on the Workers Free plan"), the connection records a `modelUnsupported_<model>` mark. A model is hidden once every active connection of its provider carries a fresh mark; one success clears it, and marks expire after 24h so plan upgrades and relaunched models come back on their own. Rate limits, quota exhaustion and transient 5xx never hide a model. Kiro keeps its existing per-account catalog handling. Clients that discover models from the list, like OMP, no longer pick dead ones.

## Internal
- **Docker entrypoint tests no longer time out under the full suite.** Each one spawns the entrypoint shell script (~3s alone), which could pass vitest's 5s default while every test file runs in parallel; the limit for that group is now 30s. The FIFO hang check now allows the script 15s instead of 2s; a real hang still never finishes.

# v1.1.30 (2026-10-21)

## Security
- **Next.js 16.4.2, Sharp 0.35.5 and brace-expansion 5.0.12.** Clears the critical `next/og` ImageResponse RCE and the Sharp/librsvg advisory, plus `npm audit fix` updates for undici, vite, follow-redirects, proxy-addr, minimatch, source-map-js, dompurify and ip-address. The production dependency graph (`npm audit --omit=dev`) now reports no advisories.
- **Unused `http-proxy-middleware` removed.** Nothing in the source, tests, scripts or deploy files imported it; dropping it removes its `micromatch`/`braces` advisories.
- **The audit gate now checks what npm installs for users.** `npm run release` and the quality, npm-publish and docker-publish workflows run `npm audit --omit=dev --audit-level=high`. Remaining advisories are in lint tooling only (`eslint-config-next` → `fast-glob`), plus `node-forge`, which has no fixed release yet; the router uses it only to create and sign MITM certificates, not the RSA signature verification the advisory covers.

## Features
- **Claude Opus 5.5 on Kiro.** `claude-opus-5.5` and its `-thinking`, `-agentic` and `-thinking-agentic` variants are listed with their capabilities (1M context, 128K output, adaptive thinking).

## Fixes
- **A Kiro answer cut by AWS content filtering now ends as `content_filter`, not `stop`.** AWS reports the refusal as a `CONTENT_FILTERED` stop reason on a `metadataEvent`/`assistantResponseEvent`. The decoder now treats that event as terminal and the executor finishes the stream with `finish_reason: "content_filter"` (usage still reported), so clients can tell a filtered reply from a complete one instead of seeing a silently truncated answer.

## Internal
- **Stream-lifecycle test no longer fails on Node 26.** `reader.cancel()` resolves before the cancel reaches the upstream source through `pipeThrough`, so the "protocol terminal cancels upstream" assertion ran one step too early. The test now waits for the cancel to land; runtime code is unchanged.
- **macOS installer shutdown test no longer times out under the full suite.** Its bash script takes ~2s alone but could exceed the 5s limit while every test file runs in parallel; the limit is now 30s.

# v1.1.29 (2026-09-20)

## Fixes
- **Starting the MITM server works on an instance reached by address instead of `localhost`.** The local-only gate's CSRF check demanded a *loopback* `Origin`, but a dashboard served from `http://<host>:1997` sends its own public address as `Origin` on every state-changing request, so `POST`/`DELETE`/`PATCH` on `/api/cli-tools/antigravity-mitm` answered `403 Local only: CLI token required` before the session was ever examined — the gate never reached its own "exposed instance: proven session only" branch. Start/Stop/Trust Cert therefore did nothing while the card kept showing accurate Cert/Trusted state, because a same-origin `GET` carries no `Origin` header at all. The check is now same-origin rather than loopback-only, which is what CSRF protection actually requires: a cross-site page cannot forge `Origin`, nor match a `Host` it does not serve. Same root cause for every other `LOCAL_ONLY_PATHS` route (Tailscale, tunnel enable/disable, Headroom, PXPIPE, MCP, OAuth auto-import).
- **One unroutable request no longer takes the whole MITM proxy down.** Every branch of the request handler did `return passthrough(...)` inside a `try` block, which returns the promise and leaves the block before it settles, so the `catch` never saw an async failure. The rejection escaped as an unhandled rejection and Node terminated the process — and since that process owns port 443 for every tool on the machine, a single request whose Host the resolver could not answer (`queryA ENOTFOUND`) stopped interception for all of them. Observed on a VPS: `POST` reported `running: true` with a pid, and seconds later nothing was listening on 443. Those branches are now awaited and answer `502` with the offending method and host named in the log, and the process additionally survives a stray `unhandledRejection`/`uncaughtException` instead of exiting.

# v1.1.28 (2026-09-18)

## Internal
- **Streamed chunks are read through one shape-aware module instead of per-format guesses.** The router's internal shape is OpenAI's, and shared stream helpers read `choices[].delta.content` and `choices[].finish_reason` directly. A chunk in any other wire shape therefore read as *absent* rather than as an error, because a missing path yields `undefined` instead of throwing. That single root cause produced four separate defects fixed over v1.1.24–v1.1.26: a finished stream recorded as `STREAM_MISSING_TERMINAL` in the translate path, the same again in passthrough, answer text stored as `[Empty streaming response]`, and a `[DONE]` sentinel forwarded to a client that segfaults on it. `open-sse/utils/chunkShape.js` now owns every shape the router receives (OpenAI, Claude, bare Gemini, Cloud Code's `response` wrapper, Ollama), and the four read sites use it.
  This also closes a latent trap: the passthrough forwarding gate asked `hasValuableContent(parsed, FORMATS.OPENAI)` for every chunk regardless of what the provider speaks, so non-OpenAI chunks survived only via that helper's "unknown format, keep it" default. Tightening that default — an obvious cleanup — would have silently dropped every Antigravity chunk. The gate now asks about the payload rather than guessing the format, and an unrecognised shape is still forwarded deliberately rather than by accident.

# v1.1.27 (2026-09-18)

## Fixes
- **MITM log lines are no longer double-prefixed.** The MITM child formats its own output through the MITM logger, and the manager wrapped those already-formatted lines again, producing `[21:31:42] ❌ [MITM] [21:31:42] ❌ [MITM] …`. Lines carrying the child's tag now pass through verbatim; genuinely unformatted output such as a crash trace or a sudo complaint is still decorated.
- **A withheld stream error now names the model that produced it.** When the router reports that a provider stream ended without a terminal event, MITM withholds that chunk so Antigravity's language server cannot dereference a missing `response` and segfault. The log line said only how many chunks had been forwarded, which gave no way to tell which alias slot was at fault — the usual cause being a slot whose upstream model the provider retired.

# v1.1.26 (2026-09-18)

## Fixes
- **Streamed Antigravity answers are recorded in request history instead of `[Empty streaming response]`.** Same-format passthrough accumulated content only inside its `choices` branch, so a Cloud Code chunk (`{response: {candidates: [...]}}`) contributed nothing. On a live install 100 of 428 Antigravity rows had stored `[Empty streaming response]` for answers the user did receive. Token accounting was never affected — `extractUsage` already read the wrapped shape — so this was a history/observability defect, not a billing one. Thinking parts stay separated from the answer text.
- **`requireLogin=false` no longer authenticates remote callers.** `isAuthenticated()` returned true for any caller when that setting was false, and the deny-by-default `/api` branch consumes it, so on a listener bound to `0.0.0.0` or behind a tunnel every route not hand-listed in `LOCAL_ONLY_PATHS`/`ALWAYS_PROTECTED` was anonymous to the whole network. That included `GET /api/cli-tools/claude-settings` (returns `~/.claude/settings.json` with `ANTHROPIC_AUTH_TOKEN`), `GET /api/cli-tools/codex-settings`, and the provider-credential import routes. The bypass is now gated on a loopback-bound listener and a local request, so keeping those allow-lists exhaustive by hand is no longer a safety requirement.
- **`ag/gemini-3.6-flash-*` works again instead of returning 504 after ~45s.** Antigravity returns response headers far slower than other providers on some Flash tiers: measured time-to-first-byte on a healthy path is 12–21s for 3.6 (4 samples, 2 accounts) against 2–5s for 3.8, while the generic connect budget was 15s. A connect timeout rotates accounts, so each request burned its whole 3-attempt budget on a model that was working. The connect budget is now provider-scoped for Antigravity (45s, `ANTIGRAVITY_CONNECT_TIMEOUT_MS`); the thinking budgets stay model-scoped. Verified end to end: 3.6 now answers in ~24s with no error chunk.

# v1.1.25 (2026-09-18)

## Fixes
- **Antigravity CLI shows every model tier again while MITM is active.** MITM forced a single hardcoded `ideVersion`/User-Agent (`1.28.0`) on every forwarded request, and CLI 1.2.5 hides whole tiers when it believes it is an older IDE. Measured against a live account: 14 models with the override off, 8 with it on — the 3.8 and 3.7 tiers disappeared entirely, which is why they were visible without MITM but missing with it. The catalog response is byte-identical either way, so this was not a catalog problem: the same `tieredModelIds` payload is simply rendered differently by the client. The override is disabled; re-enabling it requires a per-client version the installed CLI actually reports, verified against the rendered model list rather than the catalog payload.
  This also corrects the reasoning recorded for v1.1.23 and v1.1.24: `gemini-3.8-flash-*` was never dropped by the account. It moved to the `tieredModelIds` scheme, which earlier catalog inspection did not check.

# v1.1.24 (2026-09-18)

## Fixes
- **Antigravity CLI no longer crashes mid-answer when a request is routed.** The router speaks OpenAI-style SSE, so it appends a `[DONE]` sentinel and may emit a bare `{"error":...}` chunk. Antigravity's language server dereferences `.response` on every chunk without a nil check, so either one segfaulted the CLI (`SIGSEGV` in `getStreamingTextCompletion`) right after the answer began streaming. MITM now forwards only chunks carrying a `response` object and ends the stream cleanly otherwise, which is how Google signals completion and failure on this endpoint. Forwarded chunks are passed through verbatim so opaque fields such as `thoughtSignature` are not perturbed.
- **A cleanly finished Antigravity stream is no longer accounted as a failure.** Same-format passthrough only recognised the OpenAI terminal marker `choices[].finish_reason`, but a Cloud Code stream carries it as `response.candidates[].finishReason`. Successful answers were therefore recorded as `STREAM_MISSING_TERMINAL` (`FAILED 502`) and fed provider cooldown. Both shapes are now recognised, including a `promptFeedback.blockReason` terminal; a stream that genuinely ends without any terminal still fails.
- **Reverted catalog injection for models the upstream account no longer offers.** v1.1.23 advertised every mapped model on `:fetchAvailableModels` so dropped tiers stayed selectable. Making an unavailable model selectable does not make it usable: the CLI sends the injected model's backend enum and Google answers `NOT_FOUND (404)` before any chat request is made, which is worse than the model being absent. The catalog is forwarded untouched again. Models the account cannot reach remain available through the router directly (for example `ag/gemini-3.8-flash-high`).

# v1.1.23 (2026-09-18)

## Fixes
- **Mapped MITM models now stay selectable even after the upstream catalog drops them.** The CLI/IDE model picker is built from the upstream catalog response rather than from `mitmAlias`, so a model the router could serve became unselectable — and was reported as "no longer available" — once Google stopped offering it to the account. MITM now rewrites `:fetchAvailableModels` and `:listModelConfigs` to advertise every mapped model. Upstream stays authoritative: existing entries are never modified, absent aliases are cloned from an upstream entry so required fields keep upstream's shape, and any non-JSON, non-catalog, or error response is forwarded untouched.
- **MITM model mappings are read from the same data directory the app writes them to.** `src/mitm/paths.js` resolved `DATA_DIR` under a stale product-named directory while the app writes `mitm/aliases.json` under `~/.zevai`, so `getMitmAlias()` always read `null` and every intercepted request silently fell through to passthrough. Left over from the earlier product renames, which only updated the app side.
- **Antigravity Gemini 3.6 Flash requests route to their own tier.** The router exposes `ag/gemini-3.6-flash-{high,medium,low}`, but without matching alias slots the generic Flash patterns silently resolved 3.6 requests onto 3.5 slots, so the served model differed from the one the CLI reported.

# v1.1.22 (2026-09-14)

## Fixes
- **The npm release workflow now waits for publish-time malware scanning before requesting maintainer approval.** It polls the exact staged UUID until npm reports `staged`, fails closed on blocked or unknown states, and allows up to 30 minutes for large-package scans.
- **Kiro tool streams now accept completed no-argument calls.** Empty streamed input is normalized to `{}` only after an authoritative tool, message-stop, or metering terminal, instead of being misclassified as a disconnected incomplete call; unterminated calls and partial JSON remain rejected.
- **Kiro thinking models now produce honest Codex reasoning events whenever upstream exposes reasoning.** OpenAI/Responses requests send native effort fields to supported GPT and Claude models, legacy `<think>`/`<thinking>` output is promoted across split stream boundaries without leaking tags, and selecting a `-thinking` model opts into reasoning output unless explicitly disabled. Models that return only a final answer are not given fabricated reasoning.

# v1.1.21 (2026-09-11)

## Fixes
- **npm publication now uses an explicit staged release with exact-version selection and maintainer approval.** The release aborts when its stage is missing or ambiguous, requires 2FA before promotion, and verifies the immutable package version after approval.

# v1.1.20 (2026-09-11)

## Fixes
- **npm releases now publish through a pinned stage-aware client and verify the exact immutable version.** Registry checks no longer confuse a stale `latest` tag with a missing release, and the workflow remains compatible with npm's staged-publishing registry semantics.

# v1.1.19 (2026-09-11)

## Video
- **`/v1/videos/*` now routes provider-neutral asynchronous jobs through dedicated xAI, OpenRouter, and Vertex adapters.** OpenRouter receives its native JSON create/poll shape, Vertex Veo jobs use regional long-running operations with canonical opaque IDs, malformed actions and operation IDs fail before credential refresh or outbound traffic, and every successful create returns a connection ID that strictly pins later polling to the creating account.

## Providers
- **Provider coverage now includes Codex Image 2.5, OpenCode Go multi-format models, CodeBuddy catalogs, Xiaomi MiMo desktop/API-key auth, and Qoder native attachments with context-tier selection.** Antigravity quota views also expose weekly limits without replacing the existing reset-window data.

## Protocol fixes
- **Cross-provider translation now preserves stricter client and tool contracts.** ClinePass selects the correct credential mode, Codex schema patterns are sanitized recursively, Claude content blocks and cache budgets remain valid, provider-scoped tool names round-trip safely, and Antigravity intermediate tool responses retain their required shape.

## CLI UX
- **Claude Code configuration now exposes supported auto-compact presets and an idempotent one-million-context toggle.** Apply and Manual Config share the same canonical settings builder, Reset removes only ZevaiRouter-owned fields, and the effective compact threshold is written as `CLAUDE_CODE_AUTO_COMPACT_WINDOW`.
- **The terminal model selector is grouped and searchable.** It fetches the catalog once per session, sorts provider categories deterministically, supports provider/search/custom states with Back and Cancel, and preserves exact custom IDs after trimming surrounding whitespace.
## Fixes
- **Antigravity account-verification failures no longer trigger futile token refreshes or repeated pool sweeps.** Google `VALIDATION_REQUIRED` responses are classified as account-wide terminal failures, affected credentials are quarantined with a safe dashboard explanation, stale cooldown metadata is removed, and replacement attempts continue through the remaining account pool without consuming the provider-transient retry budget.

# v1.1.18 (2026-09-10)

## Features
- **All Antigravity Gemini 3.8 Flash tiers are available as `ag/gemini-3.8-flash-{high,medium,low}`.** Each model is exposed through the provider catalog and MITM mappings, retained in quota discovery, sent upstream without aliasing to an older model, and uses the AGY CLI fingerprint required by the newer Gemini Flash transport.

## Fixes
- **Codex custom tools now round-trip through Kiro without being dropped or malformed.** Namespaced `additional_tools` declarations are flattened into Kiro-compatible schemas, fragmented freeform inputs are buffered and unwrapped only after completion, sanitized tool names are restored before custom/function classification, and follow-up tool results retain the original custom-tool identity.

## Security
- **Release dependencies now include fixed floors for current Next.js, Sharp, js-yaml, and Vitest advisories.** Next.js is pinned to 16.3.4, Sharp to 0.35.4, js-yaml to 4.3.2, and Vitest to 4.1.11 so the published dependency graph passes the repository's high-severity audit gate.

# v1.1.16 (2026-09-03)

## Fixes
- **Accounts with provider-rejected refresh tokens are quarantined immediately instead of retried every request.** The structured `reauth_required` classification is no longer dropped for non-Kiro providers, so a dead Codex/Antigravity/xAI credential stops being re-selected, stops sending expired tokens upstream, and the dashboard asks for a re-login. Provider wording like "token is expired" and a post-refresh 401 now count as terminal auth failures.
- **Dead OAuth credentials no longer flood quota sweeps.** Transient refresh failures back off exponentially per connection (5m–6h), doomed usage fetches are skipped when no usable access token exists, refresh-rejection quarantine covers all OAuth providers (previously Codex only), and user-initiated refreshes still bypass the backoff. This ends the thousands of daily `Kiro social refresh failed { status: 403 }` log lines on installs with revoked accounts.
- **Claude Code Kiro sessions reuse the upstream prompt cache again.** The Claude→Kiro translator derived a random conversation id per request, so Kiro treated every turn as a new conversation; the id is now stable per connection and opening message, matching the OpenAI route.
- **Cancelling a stream mid-flight no longer leaks routing state.** Client disconnects finish the attempt lease, release adaptive circuit probes, and a throwing SSE flush still reports the lifecycle, so the dashboard no longer accumulates permanently-pending rows.
- **Cloudflare tunnel restarts back off instead of storming.** Failed restart attempts now start the cooldown clock, consecutive failures back off exponentially (5s–5m), and the restart gate is taken synchronously so the watchdog, network monitor, and unexpected-exit handlers cannot spawn overlapping cloudflared processes that get the machine rate-limited by TryCloudflare.
- **MITM DNS bypass survives networks that block Google DNS.** When 8.8.8.8 is unreachable the system resolver is consulted as a fallback, loopback/private answers (the MITM redirect itself) are rejected, and misses are negatively cached for 30 seconds.
- **Usage statistics no longer load the whole history table into memory.** The raw-history overlay is bounded to a 48-hour window and the dashboard stats stream coalesces full aggregations to one per 3 seconds with a trailing refresh, removing the primary suspect for out-of-memory server restarts on busy installs.
- **API key limits apply to every /v1 endpoint.** Images, embeddings, text-to-speech, transcription, and video generation now enforce the same model allowlist, daily/monthly budget, and per-minute rate limit as chat.
- **Malformed request bodies return 400 instead of crashing to 500** for non-object JSON, non-string models, non-array messages, and null message entries.
- **Background token refresh no longer discards freshly rotated tokens.** The persistence staleness check compares only credential fields, so an unrelated concurrent row write (usage counters, lastError) cannot throw away a refresh token the provider already consumed.
- **Restoring a backup made before history exclusion no longer fails.** Legacy usage-history rows in old backup payloads are skipped instead of aborting the entire restore on a unique-key conflict.
- **Re-authenticating an account keeps its operator settings.** OAuth re-login merges providerSpecificData instead of replacing it, preserving proxy pool assignment and per-connection proxy configuration.
- **The dashboard password hash can no longer be set directly via settings PATCH;** only the verified change-password flow writes it.

# v1.1.15 (2026-08-28)

## Fixes
- **Claude Code requests use Kiro's schema-compatible conversation payload.** Kiro sessions keep canonical tool history, effort metadata, and profile routing while embedding system instructions in the current user turn and using a fresh conversation UUID. Rejected top-level agent/session fields are no longer sent, preventing `400 Improperly formed request` responses from both fresh and resumed Claude Code sessions.

# v1.1.14 (2026-08-28)

## Fixes
- **Long Claude Code sessions now send Kiro's complete native agent envelope.** Claude-to-Kiro requests preserve client-scoped conversation and continuation identities, isolate requests that have no client session, include native vibe-agent fields, top-level system instructions, model effort metadata, and the auth-appropriate default profile ARN. This closes the remaining gap where large `36 MSG / 30 TOOL` sessions could receive usage-only upstream streams even after their tool history was canonicalized.

# v1.1.13 (2026-08-28)

## Fixes
- **Claude Code Kiro requests now use the validated native conversation path.** Native Claude messages bypass the lossy OpenAI request pivot, while both Claude and OpenAI Kiro histories canonicalize alternating turns, tool schemas, tool names, unique tool-use IDs, partial parallel results, and compacted or orphaned tool interactions before reaching upstream. This prevents large `9 MSG / 30 TOOL` turns from degrading into usage-only streams that close without a terminal model event.

# v1.1.12 (2026-08-28)

## Fixes
- **Kiro non-semantic clean EOF failures now receive the bounded integrity replay used by other protocol failures.** A CRC-valid usage-only response without model output may be retried once through the shared attempt lease before reaching clients, while a second empty response still fails safely and no replay is allowed after semantic output commits.

# v1.1.11 (2026-08-28)

## Fixes
- **Kiro clean-EOF responses no longer surface as invalid event streams after usable verified output.** Text, reasoning, code, and complete tool calls may finish without a separate `messageStopEvent`, matching current upstream behavior while CRC failures, truncation, empty streams, exception frames, stale metering, and malformed tool calls remain strict protocol failures.

# v1.1.10 (2026-08-26)

## Fixes
- **Long Kiro/Claude streams now stay alive while verified output is validated.** Kiro routes use bounded `60s/200s/360s/600s` connect, first-event, progress-idle, and absolute floors; verified delivery sends transport-only SSE heartbeat comments without committing semantic output, and timeout progress comes only from CRC-valid AWS EventStream frames. Corrupt, truncated, transport-interrupted, or incomplete tool-call streams may replay once only through the shared request-attempt lease, while partial bytes remain hidden and client-specific failure terminals stay exactly once.

# v1.1.9 (2026-08-23)

## Fixes
- **Antigravity Gemini 3.7 retains its proven model-aware fingerprint while keeping validated thinking normalization.** A live post-release smoke test showed that Google's IDE profile returns `404` for Gemini 3.7 even though it works for Opus and other Antigravity models. Gemini 3.7 therefore uses the AGY CLI fingerprint that exposes it, quota discovery uses the same profile, and all other Antigravity chat models remain on the static official IDE fingerprint; unsupported `xhigh`, `max`, and `auto` thinking values are still normalized before reaching Google.

# v1.1.8 (2026-08-23)

## Fixes
- **Antigravity Gemini 3.7 now uses the validated IDE transport and thinking levels.** Chat and quota requests consistently use the static Antigravity IDE fingerprint instead of switching Gemini 3.7 to the CLI fingerprint, while Gemini 3 reasoning values are normalized to the supported `minimal`, `low`, `medium`, or `high` enum so `xhigh`, `max`, and `auto` can no longer reach Google as invalid values. The normalization remains scoped to Antigravity and leaves standalone Gemini CLI and every other provider unchanged.

# v1.1.7 (2026-08-22)

## Fixes
- **Published CLI bundles now exclude repository worktrees at every packaging boundary.** Next standalone tracing ignores `.worktrees`, the bundle copier drops any traced worktree directory, and the npm payload audit rejects one if it reappears, preventing unrelated checkout artifacts from entering a release.

# v1.1.6 (2026-08-22)

## Fixes
- **Antigravity Gemini 3.7 requests now use the fingerprint that exposes the model without regressing Opus.** Gemini 3.7 model IDs are routed through the validated AGY CLI user agent, while Opus and every other Antigravity model retain the official IDE fingerprint required by their working transport. The selector is deliberately model-scoped so prefixed lookalikes and future version numbers cannot silently switch clients.

# v1.1.5 (2026-08-22)

## Fixes
- **Antigravity Opus tool streams now match the working official IDE transport.** Chat requests use the validated daily Cloud Code host, one official envelope and header fingerprint, numeric client sessions, bounded official request identities, and the 64K output ceiling required by large thinking/tool workloads. Successful streams preserve a truthful `tool_calls` or `stop` terminal followed by `[DONE]` instead of closing early or surfacing an invalid event stream.
- **Rate-limited Antigravity accounts rotate immediately without wasting the request budget.** A 429 is returned untouched to the outer auth layer on the first upstream attempt, preserving quota-reset metadata while avoiding same-credential credit retries, `Retry-After` sleeps, and exponential backoff before a healthy account is selected.

# v1.1.4 (2026-08-22)

## Fixes
- **Slow Antigravity thinking requests no longer die on the generic 15-second response-acquisition deadline.** Thinking routes now use a 60-second connect floor that can widen from successful p95 latency without shrinking below the safety budget. A true pre-response timeout skips futile same-credential replay and spends the existing three-attempt cap on distinct eligible accounts without poisoning account health; aborting protected-host transports also closes sockets without leaking `uncaughtException: AbortError` into the server process.

# v1.1.3 (2026-08-22)

## Fixes
- **A sick Antigravity account can no longer exhaust failover before a healthy account is reached.** Attempts consumed by confirmed account auth, policy, quota, or rate-limit failures are replaced before credential rotation, while provider-wide, transport, and protocol failures retain the global three-attempt safety bound. Google's explicit organization-level Gemini Code Assist restriction is classified before refresh, skips a futile token replay, quarantines the affected account across Antigravity models, and immediately advances to the next connection; unrelated 403 responses keep the existing bounded refresh path.

# v1.1.2 (2026-08-22)

## Fixes
- **Claude-backed Antigravity tool declarations now satisfy the upstream custom-tool grammar.** Names containing dots, colons, slashes, spaces, or sanitization collisions are allocated deterministic unique identifiers from the shared Gemini/Claude-safe subset, while streamed calls and tool history continue to restore the exact client-declared names.
- **Antigravity now preserves every OpenAI tool-choice mode end to end.** `required` and `none` reach the upstream function-calling configuration instead of being overwritten with `VALIDATED`; named choices remain deterministic even though the Claude-backed endpoint ignores `allowedFunctionNames`, by exposing only the selected declaration for that request.

# v1.1.1 (2026-08-22)

## Fixes
- **Validated Kiro API-key streams may finish at their native metering terminal.** Kiro can emit semantic response events followed by `contextUsageEvent` and `meteringEvent`, then close cleanly without a separate `messageStopEvent`; the integrity decoder previously rejected that valid sequence as an invalid event stream. A metering terminal is now accepted only after semantic output and only as the final verified frame, while CRC corruption, truncation, metering-only responses, and semantic events after metering remain failures.
- **Adaptive latency learning can no longer shorten approved stream safety budgets.** Successful-stream percentiles previously reduced Antigravity thinking idle timeouts to roughly 63 seconds despite the 120-second static budget, while the slower timed-out requests never entered the learning set. Learned first-event and progress-idle deadlines now only widen their provider/model floors; explicit environment overrides remain authoritative and learned expansion stays capped at 900 seconds.
- **Local candidate snapshots now wait for the retiring runtime and preserve private filesystem modes.** The rollback installer waits for the captured LaunchAgent PID to exit before copying live data and reapplies internal file/directory permissions before integrity verification, preventing macOS copy races or `0700` directories becoming `0755` without weakening snapshot validation.

# v1.1.0 (2026-08-22)

## Compatibility
- **The v1.1 provider registry now validates canonical descriptors before exposing compatibility views.** Provider identity, aliases, auth modes, formats, endpoints, model IDs, quota sources, refresh/deadline/integrity profiles, media capabilities, and dashboard metadata are checked centrally; Antigravity, Kiro, Codex, Cursor, and GitHub retain their existing public aliases and model coverage.
- **Cross-format requests preserve the v1.1 fields their target APIs understand.** OpenAI Chat service tiers survive Responses conversion, Responses-only client metadata is stripped before Chat forwarding, and Claude adaptive thinking keeps its adaptive mode plus effort without fabricating a legacy token budget.
- **Codex model discovery now uses the installed ZevaiRouter version and a refresh-safe authenticated retry.** Catalog requests identify ZevaiRouter, include the active account when available, persist a rotated credential before one bounded retry, expand review models, and fall back to the static catalog with sanitized diagnostics on malformed or unavailable live data.
- **Cursor gains live model discovery and a capability-gated AgentService transport.** Plain non-streaming text turns may use the current HTTP/2 AgentService protocol, while streams, tools, images, prefill, explicit output limits, proxies, and any unsupported shape retain the proven legacy path; malformed or committed responses cannot be replayed unsafely.

## Security
- **Outbound URLs now pass one DNS-pinned trust policy.** Public fetches reject private, reserved, mixed-resolution, credential-bearing, and redirected targets; authenticated LAN providers require explicit host/CIDR and port trust, while unchanged legacy private nodes remain usable without authorizing new origins.
- **API-key restrictions now match admission and discovery.** OpenAI and Gemini model lists, model metadata, Gemini generation paths, chat admission, and connection selection consume the same immutable model/connection policy snapshot without leaking disallowed catalog entries.

## Reliability
- **Quota progress now comes from one generation-safe server coordinator.** Concurrent dashboard subscribers share one bounded refresh, receive cached snapshots plus ordered account updates/errors/completion, preserve stale successes, reject late writes from older generations, and reconnect without launching per-account browser request storms.
- **Dashboard data consumers now share a small stale-while-revalidate resource cache.** Provider, model, alias, CLI, combo, endpoint, and usage views deduplicate concurrent requests, abort only after the final subscriber leaves, protect newer generations from late responses, retry failures, and invalidate exact mutation keys.
- **The Usage routing topology now renders sanitized live lifecycle events.** A bounded replayable SSE ring drives admitted, attempting, streaming, failover, terminal, degraded, and probe states; bursts batch into animation frames, completed paths expire, and reduced-motion users receive equivalent static status instead of synthetic traffic.
- **Disabled optional services now stay absent from startup.** Core quota and token loops wait for database readiness, while Tunnel, Tailscale, MITM, Headroom, and auto-ping load only from enabled branches after an unref'd three-second delay; settings changes reconfigure only affected service state, and shutdown is idempotent. PXPIPE remains request-lazy and loads its transform only when explicitly enabled.
- **Provider token refreshes now run through isolated provider lanes.** Kiro refreshes serialize with a three-second minimum start interval, other providers retain bounded parallelism, queued caller aborts are removed without cancelling shared upstream work, and a slow provider cannot block unrelated refreshes.
- **Kiro streams now validate AWS EventStream integrity before trusting frames.** Message bounds, typed headers, prelude/message CRCs, exception frames, truncation, and required terminal metadata are checked incrementally; corrupt scopes enter a bounded verified-spool mode with one safe retry and five-probe recovery.
- **Every streamed request now has one truthful terminal and one lifecycle result.** Premature EOF, transport resets, timeouts, translator failures, and provider protocol errors emit a client-format failure terminal instead of fabricating `finish_reason: "stop"` or closing silently; success, usage, account consequences, and request logs finalize at most once.
- **Adaptive candidate admission is deterministic without weakening route constraints.** Immutable secret-free snapshots apply capability, API-key, connection-pin, quota, transport, and scoped-circuit exclusions before a weighted health/priority/quota/latency/stability score; stable legacy order and connection ID resolve ties.
- **Provider, egress, and protocol-integrity failures now open independent bounded circuits.** Cross-account/provider evidence is required for shared scopes, half-open probes admit one request, two successful probes recover the route, failed probes back off up to five minutes, and client aborts or policy rejection never count as provider evidence.
- **Every upstream executor call now belongs to one monotonic attempt lease under a shared three-attempt request budget.** Same-account retry, refreshed-credential replay, and account failover consume the same budget; semantic commit forbids replay, while usage, health, circuit, probe, timeout, abort, and terminal races finalize at most once.
- **Stream deadlines now adapt by phase instead of using one fixed stall window.** Generic routes use bounded `15s/60s/60s/300s` connect/first-event/progress-idle/absolute budgets and Antigravity thinking uses `15s/240s/120s/600s`; after twenty successful observations, first-event and idle budgets learn from p95/p99 while validated environment overrides remain authoritative.
- **Adaptive routing ships shadow-first with secret-safe telemetry.** Shadow mode compares the deterministic winner while executing the legacy account, active selection requires both the global flag and a persisted provider activation, explicit pins remain hard constraints, and a bounded lifecycle-event ring plus Prometheus counters expose decisions without credentials, prompts, responses, emails, cookies, or raw upstream errors. Active routing remains disabled by default pending local and canary acceptance.

## Improvements
- **Warm Precision stays visually intact while dashboard work mounts and decodes lazily.** Closed provider, connection, model-select, edit, and Kiro dialogs no longer keep forms, hooks, or catalogue fetches alive; non-critical provider imagery uses native lazy loading/async decoding, while modal focus, responsive sizing, and the approved routing-map language remain unchanged. This unreleased candidate still requires local owner acceptance before any version bump, push, publish, or VPS rollout.
- **Provider connection actions now use one consistent entry point.** Every connection-capable provider exposes one `Add Connection` action, while `Open Automation` remains adjacent for automation hubs. Multi-auth providers open a compact method chooser; CodeBuddy groups OAuth, API Key, and Quota Cookie there, while single-auth providers still open their form directly. Kiro retains its specialized picker. Empty and populated provider states now share the same action component, and narrow mobile rows stack cleanly.
- **Mobile dashboard scrolling now has a production touch regression.** The verifier exercises long Provider and Usage pages, compact dynamic viewport height, and chooser-to-OAuth handoff cleanup. Shell or modal behavior is changed only where the browser reproduction identifies a failing boundary.
- **Mobile navigation now scrolls to every dashboard destination.** The drawer is bounded to the dynamic viewport and its navigation owns overflow, so touch users can reach System and Settings on short screens. The desktop dashboard canvas also uses the approved Neutral Warm treatment: a faint coral atmosphere with neutral grid lines instead of an orange cast.

# v1.0.271 (2026-08-22)

## Fixes
- **Authenticated Kiro API keys without a CodeWhisperer profile no longer appear disconnected.** Headless Kiro keys can answer `ListAvailableProfiles` with HTTP 200 and `profiles: []`, then successfully run chat and quota requests without a `profileArn`; the provider Check and saved-connection Test paths incorrectly treated the missing optional profile as an invalid credential. Both paths now use successful completion of the authenticated profile-list probe as the validity signal while 401/403, network failures, and upstream errors remain failures. The Test path is covered through the real connection-testing flow rather than source-text assertions.

# v1.0.270 (2026-08-21)

## Fixes
- **Slow Antigravity thinking prefill no longer creates false 60-second stream failures or locks healthy accounts.** The raw upstream watchdog now distinguishes the wait for the first byte from a later inter-byte stall: Antigravity thinking models receive a bounded 240-second prefill window and a 120-second active-stream window, while other routes keep the 60-second defaults. Both phases emit precise timeout metadata, reset only on real raw bytes, remain configurable with validated environment variables, and are treated as transport-only failures after the response starts instead of triggering account cooldown or fallback. Responses clients receive the exact timeout phase in `response.failed`; conversely, a valid protocol terminal now stops the watchdog and cancels an upstream socket that incorrectly stays open, preventing a completed request from being relabelled as stalled.

# v1.0.269 (2026-08-21)

## Fixes
- **The Kiro Add Connection popup now fits its content.** The authentication picker and simple forms use a compact desktop width, while an active Bulk Account monitor still expands for its browser preview, account status, and event log; mobile keeps the existing full-width sheet.

# v1.0.268 (2026-08-21)

## Fixes
- **Provider creation no longer appears twice.** The redundant toolbar `Add Provider` menu was removed; the explicit OpenAI-compatible and Anthropic-compatible actions remain in the Custom Providers section.

# v1.0.267 (2026-08-21)

## Fixes
- **The Quota Tracker provider menu now stays above account cards.** The toolbar's backdrop blur and the cards' transforms created separate stacking contexts, so only the first dropdown row remained visible/clickable while lower provider options were covered by quota content. The toolbar now elevates only while the menu is open, preserving the existing layout and filtering behavior on desktop and mobile.

# v1.0.266 (2026-08-21)

## Improvements
- **The dashboard now feels consistent without changing ZevaiRouter's established design or routing behavior.** Shared controls, feedback, empty states, and layout-matched skeletons now give Endpoint, Providers, Usage, and Quota the same hierarchy and responsive rhythm. Endpoint copy/key actions are clearer, Providers gains unified search/filter/add controls and accessible mobile actions, Usage retains valid statistics during REST/SSE interruptions, and Quota keeps valid account data visible during refresh failures while switching dense comparisons to labelled mobile rows. Focus visibility, reduced-motion handling, toast semantics, modal sizing, and narrow-screen overflow were tightened across the shell; backend APIs, provider behavior, Usage calculations, and the Routing Map remain unchanged.

## Fixes
- **Reverse keyboard navigation can no longer escape the open mobile sidebar.** The drawer initially focuses its dialog surface for announcement, but `Shift+Tab` previously moved to the overlay behind it; focus now wraps to the drawer's last control and Escape still restores focus to the menu trigger.

# v1.0.265 (2026-08-21)

## Improvements
- **The Usage routing map now reacts as one coordinated live-traffic system instead of lighting only the cable.** Active requests energize the ZevaiRouter core, send a layered cyan/lime beam with directional particles toward the selected provider, and trigger a provider-colored lift/glow on arrival. Error routes use a slower red pulse, the last completed route settles into a quiet amber afterglow, idle nodes stay still, unusual provider IDs cannot collide in SVG filters, and reduced-motion mode suppresses turbulence, particles, transforms and repeating effects while preserving static status cues.
- **The Endpoint page no longer duplicates the Token Saver workspace.** Removed the obsolete Token Saver promotion card and its dead link/import because the workspace already has a dedicated dashboard navigation entry; the Endpoint layout now proceeds directly to API Keys.

# v1.0.264 (2026-08-21)

## Fixes
- **OpenAI chat completions now obey one terminal contract across every audited stream and non-stream path.** Successful passthrough streams that contain useful output but end at `[DONE]` or a clean EOF without `finish_reason` now receive exactly one synthetic terminal (`tool_calls` when tools were emitted, otherwise `stop`) before exactly one sentinel; empty, in-band-error, socket-failed and stalled streams are never disguised as success, and same-format Responses streams retain their structured `response.failed` lifecycle. Provider reasons are normalized to OpenAI's closed enum across Gemini/Antigravity, Claude, CommandCode, Ollama, native-compatible JSON and forced SSE-to-JSON bridges, so values such as `max_tokens`, `other`, `unknown`, `load` and `unload` cannot leak to strict clients. CommandCode also suppresses repeated finish/error terminals.
- **Blocked and non-streaming Antigravity responses now match the streaming contract.** Candidate-less prompt blocks, including `MODEL_ARMOR` and `IMAGE_SAFETY`, emit one `content_filter` terminal instead of closing with only `[DONE]`; non-stream `MAX_TOKENS` returns `length`, sanitized function names are restored exactly (for example `a_b` back to `a/b`), and Gemini thought/cache accounting now reports thoughts as completion reasoning tokens and cached input in `prompt_tokens_details`.

# v1.0.263 (2026-08-21)

## Fixes
- **Antigravity streams now always finish with a valid OpenAI terminal chunk.** Antigravity can end with a candidate-less `usageMetadata` wrapper or a clean EOF instead of putting `finishReason` on the last candidate. The translator discarded that usage-only wrapper and returned nothing during flush, while the shared finalizer still emitted `[DONE]`; strict clients then failed with `OpenAI completions stream closed before a finish_reason was received`. Candidate-less usage is now retained, a missing clean terminal emits exactly one `stop` (or `tool_calls`) before `[DONE]`, and explicit Gemini reasons map to OpenAI's enum (`MAX_TOKENS` → `length`, safety reasons → `content_filter`) instead of leaking invalid values such as `max_tokens`.
- **Antigravity streamed tool calls now preserve the exact client-declared name.** Tool names were sanitized to Gemini's identifier grammar without a reverse map or collision handling, so `a/b` and `a b` both became `a_b`; the model could call a different/ambiguous name that the client never declared. Antigravity request translation now allocates deterministic unique names across both Gemini- and Claude-backed models, rewrites call/response history consistently, leaves valid names untouched, and restores each original name on the streamed response.

# v1.0.262 (2026-08-19)

## Fixes
- **Closing the Codex or xAI login modal never shut down its callback proxy.** `OAuthModal` fires `POST /api/oauth/{codex,xai}/stop-proxy` with no body when the modal closes, but the route parsed the JSON body before it looked at the action, so an empty body answered `400` and the `stop-proxy` branch was never reached. `stopCodexProxy()` therefore never ran: the loopback listener on `127.0.0.1:1455` stayed up until its 5-minute timeout, and reopening the modal inside that window hit `EADDRINUSE` and silently fell back to the legacy redirect path. A bodyless POST is now valid for `stop-proxy` only; every other action still requires a body, and `stop-proxy` still rejects providers that have no fixed-port proxy. Trae/Windsurf/Zed were unaffected because they call the same action over GET.
- **Buttons stopped looking clickable.** Tailwind v4 drops the default `cursor: pointer` on `<button>`, and the rule that used to restore it was lost, so controls rendered with the plain arrow. Measured on a live dashboard: 13 of 26 enabled buttons on the providers page had `cursor: default`, including the theme toggle, the language switcher and the collapsed nav section headers — icon-only controls that have no label or button chrome to signal affordance on their own. Restored globally for `button`, `[role="button"]`, `label[for]`, `summary` and `select`, plus `cursor: not-allowed` for disabled controls, which was also missing. Verified across three pages: 141 enabled buttons now report `pointer` and 10 disabled ones report `not-allowed`.

# v1.0.261 (2026-08-19)

## Fixes
- **Two API routes were missing from the published package, so `/dashboard/pxpipe` answered 500.** `cli/scripts/build-cli.js` matched its exclude patterns against a bare entry name at every depth, and `"logs"` (meant for runtime log folders) also matched Next's compiled route directories: `api/pxpipe/logs` and `api/usage/logs` were dropped from the bundle. The build produced 216 route files and the package shipped 214, so v1.0.260 answered `500 MODULE_NOT_FOUND` on routes that had compiled correctly. On the PXPIPE page the damage went past the log panel: `PxpipeClient` fetches status, stats and logs in one `Promise.all`, so the failed `.json()` threw and the `/api/pxpipe/health` call after it never ran, leaving status and health blank too. `/api/usage/logs` fails the same way for the media-provider combo page. Exclusion is now scoped by location — junk files (`.env*`, `*.log`, `.DS_Store`) still match at any depth, dependency directories (`sharp`, `@img`, `detect-libc`) only inside `node_modules`, and runtime state (`logs`, `tmp`) only at the bundle root or inside `node_modules` — so a route segment that happens to share one of those names survives. The predicate moved to `cli/scripts/bundleExcludes.js` and is covered by tests.
- **The dashboard never told the browser which language it was showing.** `src/app/layout.js` renders a fixed `lang="en"` shell and translation happens client-side by rewriting text nodes, but nothing ever updated `<html>`: picking Arabic, Hebrew or Urdu produced translated text inside a left-to-right layout, with `lang` still reporting English to screen readers (WCAG 3.1.1). `initRuntimeI18n` and `reloadTranslations` now publish the active locale on `<html>` and set `dir` from the new `getLocaleDirection` helper, so RTL locales lay out right-to-left — verified in a browser, where the sidebar moves from 0–288px to 1152–1440px at a 1440px viewport.

# v1.0.260 (2026-08-19)

## Features
- **`/v1/models` now advertises capabilities and token limits.** The response was just `{id, object, owned_by}`, so any client that auto-discovers models had nothing to work with — OMP's `openai-models-list` discovery fell back to conservative defaults (small context window, tools assumed off) and then aborted large tool-using requests against models that handle them fine: `kr/claude-opus-5` chats normally when called directly, but OMP dropped the connection at 96 ms with `IN 0 / OUT 0`. Each LLM entry now carries pattern-matched `capabilities` plus `context_length` and `max_completion_tokens` under the snake_case names the OpenAI convention uses (a client matching `context_length` previously found nothing, guessed from the model name, guessed high, and so never compacted before hard-failing upstream). Verified live: 164/228 models expose metadata, up from 0; the rest are non-LLM kinds with no context window.

# v1.0.259 (2026-08-19)

## Features
- **Kiro's static model catalogue now matches what Kiro actually offers.** The `kr` list held 12 entries against the validated 44-model catalogue, so API-key accounts — which are served the static list because their live catalogue is unreadable without a CodeWhisperer profile — were missing most of the lineup. Added, tracking kiro.dev/changelog/models: Opus `claude-opus-5`, `4.8`, `4.7` and `4.5` (the last was commented out) each with thinking/agentic/thinking-agentic variants; `claude-sonnet-5` plus variants; and `gpt-5.6-sol` / `terra` / `luna` (272k context) plus variants. Verified on a live build: `kr/*` went from 12 to 44 models — 14 base and 30 variants.

# v1.0.258 (2026-08-19)

## Fixes
- **Kiro API-key accounts no longer vanish from `/v1/models`.** Kiro headless-auth (API key) accounts chat fine but have no CodeWhisperer profile: `ListAvailableProfiles` answers `200 {"profiles":[]}`, so `profileArn` can never be resolved and `ListAvailableModels` then rejects every catalog request with `400 "Invalid profileArn"`. Because Kiro's live per-account union was the only source, the entire `kr/*` namespace disappeared and the provider looked gone — even though `kr/claude-sonnet-4.5` answers a real chat request. `resolveKiroModelIds` now counts connections whose catalog is *structurally* unreadable (no `profileArn`) and falls back to the static catalog for that case only; accounts that do have a `profileArn` keep the verified-only union, so a transient failure still never invents models. Verified live: `kr/*` went from 0 to 12 models. This also settles a contradiction in the codebase — `kiroModels.js` documented that callers "can fall back to the static catalog" while `route.js` asserted they "must never".

# v1.0.257 (2026-08-19)

## Fixes
- **The Kiro connection Test button always failed with "Provider test not supported".** Kiro headless-auth keys are stored with `authType: "apikey"`, so a test lands in `testApiKeyConnection`'s switch — but Kiro's format is `kiro`, not `openai`, so it fell through to the default branch and no key could ever pass. That made a dead token indistinguishable from an unsupported provider. Added a `kiro` case using the existing `KiroService.validateApiKey` (a key is valid when its CodeWhisperer profile resolves — the same rule `/api/providers/validate` got in v1.0.255). Honours the connection's region, defaults to `us-east-1`, and surfaces the upstream message instead of a generic failure.

# v1.0.256 (2026-08-19)

## Fixes
- **The Kiro API-key form is inline in the auth modal again.** v1.0.255 collapsed the provider page to a single *Add Connection* button (correct) but also rerouted the modal's "Kiro API Key" card to the shared `AddApiKeyModal`, even though the modal already had its own inline key + region form. `KiroAuthModal` and `KiroOAuthWrapper` are restored to their pre-v1.0.255 shape: choosing the card shows the key/region form inside "Connect Kiro" and posts to `/api/oauth/kiro/api-key`. The single-button change and the `validate` route fix from v1.0.255 are kept.

# v1.0.255 (2026-08-19)

## Fixes
- **The Kiro API-key Check button could never succeed.** `/api/providers/validate` dispatches per provider, and its `default` branch only probes providers with `format: "openai"`. Kiro's format is `kiro`, so every request fell through and answered `400 "Provider validation not supported"` — the modal's Check button was impossible to satisfy even with a valid key. Added a `kiro` case that uses the existing `KiroService.validateApiKey` (a key is valid exactly when its CodeWhisperer profile resolves).

## Improvements
- **One "Add Connection" button on the Kiro provider page instead of three.** The page exposed *Open Automation*, *OAuth* and *API Key* side by side, where the auth modal already lists every method — including a "Kiro API Key" card. That card POSTed straight to `/api/oauth/kiro/api-key`, so choosing it silently gave up custom name, priority, proxy pool and Bulk Add. The card now defers to the shared `AddApiKeyModal`, and the standalone button is gone: one entry point, no lost capability. Collapsing is gated on `authModalCoversApiKey` (Kiro only) — the other dual-auth providers (`codebuddy`, `codebuddy-cn`, `qoder`, `trae`, `windsurf`) open the generic `OAuthModal`, which has no API-key path, so they keep both buttons. *Open Automation* is untouched.

# v1.0.254 (2026-08-19)

## Performance
- **Kiro requests can finally hit the upstream prompt cache.** Kiro/CodeWhisperer caches on an exact prefix match, and two things guaranteed a miss on every turn: `conversationId` was a fresh `uuidv4()` per request (so each turn looked like a brand-new conversation), and the volatile `[Context: Current time is …]` marker was prepended to the *first* user message (so msg0 changed every second and the prefix never matched again even within one conversation). Added `kiroSessionReplay`: the first user message is frozen per session and replayed byte-identically on later turns, while the timestamp is applied to the live turn only. Since no conversation id arrives from the client, one is derived deterministically from connection + opening message. The frozen msg0 also carries the tool specs, so the cache key includes a tool fingerprint — a changed toolset invalidates the entry instead of shipping stale specs. Verified across three turns: `conversationId` stable, msg0 byte-identical, timestamp present only on the current message.

# v1.0.253 (2026-08-19)

## Features
- **Translators can now register a direct `source:target` route, skipping the OpenAI pivot.** Native-to-native pairs (e.g. `claude:kiro`) previously round-tripped through OpenAI, which has to flatten provider-native blocks into OpenAI messages and rebuild them — the lossy step behind several recent tool-call fidelity bugs. When a translator is registered for the exact pair it is used in a single hop, on both the request and response side. Guarded to pairs where neither side is OpenAI, since a single registry hop already *is* the direct route and routing it here would skip the OpenAI-intermediate request log.

## Fixes
- **Claude extended-thinking requests no longer vanish in translation.** `claudeToOpenAIRequest` built its result from scratch and never copied `body.thinking`, so any provider reached through the `claude→openai→X` pivot lost the request entirely: Kiro never saw its `<thinking_mode>` trigger even when the client explicitly asked for thinking, and OpenAI-shaped providers got no `reasoning_effort`. Enabled thinking now maps to `reasoning_effort`, scaled by `budget_tokens` using the same thresholds `antigravity-to-openai.js` already applies. An explicit `type: "disabled"`, or no `thinking` field, still yields nothing.
- **Kiro tool calls no longer break on MCP tool names.** Kiro/CodeWhisperer only accepts names matching `[a-zA-Z0-9_-]{1,64}`, which MCP tools routinely violate (`tool with spaces`, `mcp__srv__do.thing`, names over 64 chars) — an invalid spec makes Kiro reject the entire request. Names are now sanitized (invalid characters collapsed to `_`, trimmed to 64, de-duplicated) across both the tool specs and the `toolUses` in history, so a history entry always refers to a tool Kiro was actually given. The reverse map travels as a non-enumerable `_toolNameMap` and `kiro-to-openai` restores the client's original name, so a renamed call still matches the client's declaration instead of being silently dropped.

# v1.0.252 (2026-08-19)

## Fixes
- **WebSearch no longer comes back empty on non-Anthropic providers.** Anthropic's built-in *server* tools (`web_search_20250305`, `code_execution`, …) carry a `type` and no `input_schema` because Anthropic executes them itself. `claudeToOpenAIRequest` converted every tool to an ordinary `type: "function"`, so on a `claude→antigravity` request `web_search` was forwarded to Google as a client function with a placeholder `{reason}` parameter. The model duly "called" it, nothing executed a search, and the tool returned nothing — surfacing as a WebSearch that runs but yields no results. Built-in server tools are now dropped when translating to a provider that cannot run them (matching the filter already applied on the target-Claude path in `prepareClaudeRequest`), while client tools translate as before and built-ins still pass through when the target is Anthropic itself.

# v1.0.251 (2026-08-19)

## Fixes
- **Antigravity anti-ban cloaking no longer corrupts tool names, enums, or tool-call data — the cause of degraded Claude Code output.** v1.0.250 stopped the obfuscator from mangling schema *property keys*, but it still walked every other string, so a zero-width joiner (U+200D) landed in three places that must stay byte-identical. (1) **Declared tool names**: `cursor_move` → `c<ZWJ>ursor_move`, and since nothing de-obfuscates the response, the model echoed the cloaked name back in `functionCall.name`, matched no client-side tool, and the call was dropped. (2) **`enum` / `const` values**, which the model must reproduce exactly. (3) **Tool-call payloads** — `functionCall.args`, `functionResponse.response`, Claude `tool_use.input` / `tool_result.content` — meaning file paths (`/Users/x/c<ZWJ>ursor/app.js`), shell commands (`cd /opt/c<ZWJ>ursor`), and file *contents* were altered, so the model read garbled source and wrote the ZWJ back to disk. Identifiers and tool-call data now pass through verbatim; prompts, message text, and tool descriptions are still cloaked, so anti-ban behavior is unchanged.

# v1.0.250 (2026-08-18)

## Fixes
- **Antigravity anti-ban obfuscation no longer corrupts tool schema property keys (the real cause of the `tools.N.custom.input_schema.properties` 400).** The obfuscator inserts a zero-width joiner (U+200D) into sensitive words (`cursor`, `windsurf`, `claude code`, …) so Google can't flag the account. It ran last in `AntigravityExecutor.execute` by round-tripping the *entire* body through a string replace — so a tool whose property was literally named `cursor` (e.g. OMP's `hub` tool) became `c<ZWJ>ursor`, which violates `^[a-zA-Z0-9_.-]{1,64}$` and 400'd on Anthropic-on-Vertex. This was independent of, and downstream from, the v1.0.249 property-key sanitizer, so that fix never caught it. `obfuscateRequestBody` now walks the structure and obfuscates only string *values*, preserving object keys and schema property-name references (`properties`, `patternProperties`, `$defs`, `required`, `propertyNames`, …). Free-text content (prompts, descriptions, string enums) is still obfuscated, so anti-ban behavior is unchanged.

# v1.0.249 (2026-08-18)

## Fixes
- **Claude tool calls no longer 400 on non-standard property keys when the client sends Claude-native format.** When a Claude-native client (e.g. Claude Code via `/v1/messages`) targets a Claude model, `sourceFormat === targetFormat`, so `translateRequest` skips the whole source→openai→claude translation — and with it the `openai-to-claude` property-key sanitizer. Tools with `input_schema` property keys violating `^[a-zA-Z0-9_.-]{1,64}$` (spaces, slashes, unicode, >64 chars — common in MCP tools) reached Anthropic-on-Vertex verbatim and 400'd with `tools.N.custom.input_schema.properties: Property keys should match pattern`. The same request from an OpenAI-format client was fine because it went through the sanitized path. `prepareClaudeRequest` now sanitizes `input_schema` property keys for every `target=claude` request regardless of source format.

# v1.0.248 (2026-08-18)

## Fixes
- **Antigravity streaming token usage no longer gets dropped.** Providers using `stream_options.include_usage` send token counts in a final separate chunk (`choices: []`) *after* the `finish_reason` chunk. `openaiToAntigravityResponse` stashed that usage into `state._usage` and returned `null` — but nothing downstream emitted after finish, so the Antigravity client received empty/zero `usageMetadata`. The trailing usage-only chunk now emits a proper `usageMetadata` response (empty candidates), and usage building is shared via a `buildUsageMetadata` helper.

## Chores
- **Removed dead Antigravity tool-cloaking code.** The `AntigravityExecutor.cloakTools` path was disabled in `translator/index.js` but its method, the `AG_DECOY_TOOLS` array, and the now-unused `AG_DEFAULT_TOOLS`/`AG_TOOL_SUFFIX` constants remained. Deleted them (Claude cloaking via `CLAUDE_TOOL_SUFFIX`/`CC_DEFAULT_TOOLS` is unaffected).

# v1.0.247 (2026-08-18)

## Fixes
- **The Antigravity tool property-key fix now actually ships.** v1.0.245/246 had the correct source fix, but Next's persistent webpack cache (`.next-cli-build/cache`) emitted a stale compiled chunk, so the published bundle kept the pre-fix code and OMP still hit `400 tools.N.custom.input_schema.properties: Property keys should match pattern`. `build-cli` now wipes the entire Next dist dir before building, forcing a clean recompile every release. Verified the shipped chunk contains the `^[a-zA-Z0-9_.-]{1,64}$` sanitizer.

# v1.0.246 (2026-08-18)

## Fixes
- **Antigravity Claude tool calls now sanitize property keys on the path OMP actually uses.** v1.0.245 added key sanitization to `cleanJSONSchemaForAntigravity`, but Claude models on Antigravity (opus/sonnet, served via `/v1/messages`) build tools in Anthropic-native form through `openaiToClaudeRequestForAntigravity` → `openaiToClaudeRequest`, which never called that cleaner — so `tools.N.custom.input_schema.properties: Property keys should match pattern '^[a-zA-Z0-9_.-]{1,64}$'` still 400'd. Property-key sanitization is now a shared helper (`translator/helpers/schemaPropertyKeys.js`) applied on both the Gemini `functionDeclarations` path and the Claude `input_schema` path. Verified live end-to-end through the VPS router: a tool with a `"bad key"` property returns 200 with a successful tool call.

# v1.0.245 (2026-08-18)

## Fixes
- **Antigravity Claude models no longer 400 on tool calls with non-standard property keys.** Claude served through Antigravity (`req_vrtx_*`) rejects tool `input_schema` property keys that violate `^[a-zA-Z0-9_.-]{1,64}$` with `400 tools.N.custom.input_schema.properties: Property keys should match pattern`. Clients such as MCP tools surfaced through OMP emit keys with spaces, slashes, colons, brackets, unicode, or more than 64 characters, which the router forwarded verbatim. `cleanJSONSchemaForAntigravity` now renames offending property keys (illegal chars → `_`, truncate to 64, collision suffix) and rewrites the sibling `required` list. Verified live against upstream: a bad key 400s, the sanitized key returns 200.

# v1.0.244 (2026-08-18)

## Fixes
- **Antigravity accounts no longer lock for ~13 minutes on a sub-second rate limit.** Google's RPM-burst 429s report a reset delay in milliseconds (`quotaResetDelay: "778.524243ms"`), but the parser's naive `.endsWith("s")` check treated the `ms` suffix as seconds and stripped only the trailing `s`, reading `778.524243` **seconds** — locking the account ~13 min for a limit that clears in under 1 s. With a pool sharing one licensed GSuite project (each account tolerating only ~2–3 concurrent requests), a brief burst locked every account in turn, surfacing as persistent `429 rate_limit_exceeded` while daily quota still showed 70–85% remaining. Durations are now parsed by unit (`ms` before `s`, plus compound `158h12m52.12s`), so the account is locked for the real reset (~0.8 s) and recovers immediately.

# v1.0.242 (2026-08-16)

## Fixes
- **Antigravity image generation now returns images.** The `ag/` image models were listed under Google-unknown names (`gemini-3.1-flash-image-preview`, `gemini-2.5-flash-image`) which 404'd. Renamed to `gemini-3.1-flash-image`, the id Antigravity's backend actually serves — text-to-image now works (transient upstream 500s are retried by the fallback loop).

# v1.0.241 (2026-08-16)

## Fixes
- **NVIDIA embeddings now work.** Two stacked bugs: the router stripped the `nvidia/` namespace from the model name (NVIDIA NIM needs the full `nvidia/nv-embedqa-e5-v5`, so the bare name 404'd), and it omitted the `input_type` parameter that NVIDIA's asymmetric embedding models require. The adapter now restores the namespace and defaults `input_type` to `query` (caller value respected when supplied).
- **Antigravity image generation is no longer rejected outright.** The router had no image path for Antigravity, so requests were refused with `400 "Provider 'antigravity' does not support image generation"`. Added the image adapter (delegating to the executor) plus the `image_gen` request envelope, so Antigravity image models (Nano Banana) now reach Google like the chat path does.

# v1.0.240 (2026-08-16)

## Fixes
- **Antigravity `ag/*` models no longer 400 on assistant prefill.** Gemini/Antigravity rejects a request whose contents end on a `model` turn with `Requests ending with a model turn are not supported` — which broke Claude Code's assistant-prefill (e.g. seeding `{`). The translator now merges consecutive same-role turns and appends a neutral user turn when contents would otherwise end on a model turn.

# v1.0.239 (2026-08-16)

## Improved
- **Routing-map active beam now matches upstream's palette** — cyan halo + bright-green plasma + soft-white core (the "electric" look), replacing the plain green edge.

# v1.0.238 (2026-08-16)

## Added
- **Antigravity and Vercel AI Gateway now appear on the Text-to-Image page.** Antigravity exposes its Nano Banana image models (`gemini-3.1-flash-image-preview`, `gemini-2.5-flash-image`) and Vercel AI Gateway gains image support — matching upstream's media-provider list.

# v1.0.237 (2026-08-16)

## Fixes
- **Trae and Windsurf are also hidden from the Providers page**, matching upstream (none of Trae/Windsurf/Zed/Devin are listed as chat providers there). Their executors stay wired so `trae/…` and `windsurf/…` still resolve if invoked directly.

# v1.0.236 (2026-08-16)

## Improved
- **Quota tracker cards now show auth-type / region / status badges** (e.g. `API Key · us-east-1 · active` for Kiro), matching the fuller layout of upstream.

## Fixes
- **Devin CLI and Zed are no longer listed on the Providers page.** Devin is a CLI tool that connects to the router (see CLI Tools), not a chat provider, and Zed is hidden upstream — both were mistakenly shown as providers.

# v1.0.235 (2026-08-16)

## Fixes
- **Kiro quota labels are now readable** ("Agentic Request", "Agentic Request (Free Trial)") instead of the raw `agentic_request` resource keys, tidying up the quota tracker.

# v1.0.234 (2026-08-16)

## Fixes
- **Antigravity `gemini-3.7-flash-*` no longer returns 404.** The previous release routed all Antigravity chat through the IDE fingerprint, but `gemini-3.7` is only served to the AGY CLI client and needs the CLI fingerprint — it now uses the CLI User-Agent again while every other model keeps the IDE fingerprint.

# v1.0.233 (2026-08-16)

## Fixes
- **Kiro quota now shows for API-key connections.** Kiro was recognized for usage tracking but missing from the API-key usage list, so a Kiro connection authenticated with an API key never rendered a quota card (only OAuth Kiro would). 
- **Provider logos on the routing map no longer go blank for newer providers** (Devin CLI, Trae, Windsurf, Zed, TokenRouter, Fish Audio): the routing-map node now uses the same icon fallback as the rest of the app (PNG → dynamic branded SVG → text initials).

# v1.0.232 (2026-08-16)

## Fixes
- **Antigravity chat now uses the IDE client fingerprint (`antigravity/ide/<version> <platform>/<arch>`) for every model.** Previously most models were sent an Electron/Chrome desktop User-Agent that Google flags as a third-party client, which broke Antigravity after updating. Quota requests keep their separate fingerprint.

# v1.0.231 (2026-08-16)

## Fixes
- **Provider logos no longer show a broken/garbled icon** when a `/providers/<id>.png` is missing — they now fall back to the dynamic icon route, which always renders a valid branded SVG.
- **The sidebar's Advanced section is expanded by default**, so its items are visible without a click.

## Improved
- **Animated routing map on the usage page**: active, last, and errored routes now render an animated "electric beam" edge (glowing halo → plasma → core, with particles traveling the path) instead of a flat dashed line.

# v1.0.230 (2026-08-16)

## Added
- **One-click browser sign-in for Trae, Windsurf, and Zed** alongside the existing paste-token connect. A local dynamic-port callback handles the login and exchanges the token server-side: Trae via its login-guidance flow, Windsurf via Firebase→Codeium key exchange, and Zed via a local RSA keypair that secures the callback. Zed is browser-only; Trae and Windsurf still accept a pasted token as a fallback.

# v1.0.229 (2026-08-16)

## Added
- **Windsurf, Zed, and Devin CLI providers** for chat. Windsurf (`ws`) runs over Codeium's gRPC-web backend — connect with a Codeium API key (`sk-ws-…`). Zed (`zd`) fronts Anthropic/OpenAI/Google/xAI via cloud.zed.dev — connect with `<user_id> <token>`. Devin CLI (`dv`) drives the locally installed `devin` binary over stdio and requires the Devin CLI logged in on the host. One-click browser login is not wired yet; connect via pasted token (or local binary for Devin).

# v1.0.228 (2026-08-16)

## Added
- **Trae (SOLO remote agent) provider** for chat, selectable as `trae/<model>` (alias `trae`/`marscode`). Connect by pasting your Trae Cloud-IDE-JWT token (grab it from the browser DevTools Authorization header on solo.trae.ai; the token lasts ~14 days). Browser one-click login is not wired yet — use the pasted token for now.

# v1.0.227 (2026-08-16)

## Added
- **Fish Audio and Xiaomi MiMo text-to-speech providers**. Fish Audio (`fish`) uses api.fish.audio with optional reference-voice cloning; Xiaomi MiMo TTS is exposed on the existing MiMo provider (`mimo`) with the `mimo-v2.5-tts` model. Both are configured with an API key on the media/TTS providers page.

# v1.0.226 (2026-08-16)

## Added
- **SAML SSO configuration UI** on the profile page: an SSO card with auth-mode selector, IdP entry-point/certificate/issuer/attribute fields, IdP metadata XML upload (auto-fills entry point + signing certificate), certificate file upload, and the ACS + SP-metadata URLs to register with the identity provider. A "Test configuration" action validates the settings without contacting the IdP.

# v1.0.225 (2026-08-16)

## Added
- **Native SAML 2.0 SSO** for dashboard login alongside existing OIDC/password: AuthnRequest initiation, an assertion-consumer (ACS) endpoint with signature verification and single-use replay protection, and an SP-metadata endpoint. Reuses the existing dashboard session; configured via settings (SSO type selector + `saml*` keys). Password login stays available as a recovery path.
- **TokenRouter and Alibaba Token Plan providers** (API-key, OpenAI-compatible), selectable as `tokenrouter/…` (alias `tr`) and `alitp-intl/…` (alias `alitp`).
- **Capacity Adapter for combo routing**: per-modality (vision/pdf/audio/video) global fallback pools that kick in when the target model can't handle a required input modality, with history trimmed to the fallback model's context window. Disabled by default (opt-in per modality; no traffic impact until configured).

# v1.0.224 (2026-08-16)

## Security
- **Web search now rejects client-supplied `baseUrl` overrides that point at non-public hosts** (loopback, RFC1918, link-local metadata `169.254.169.254`, IPv6 loopback, non-HTTP schemes), closing an SSRF path where a request body's `provider_options` could aim the server's own fetch at internal targets. Public overrides and defaults are unaffected.

# v1.0.223 (2026-08-16)

## Fixes
- **Kiro API key connections now show on the providers page** instead of a false "No connections" label: Kiro's provider definition now declares both `oauth` and `apikey` auth modes, so its API-key accounts are counted and the enable/disable toggle targets the right auth type.

# v1.0.222 (2026-08-16)

## Fixes
- **Anthropic-compatible providers now forward the client's `anthropic-beta` header**, so beta-gated request fields like Claude Code's `context_management` reach the upstream with their required flag instead of being rejected with `400 Extra inputs are not permitted`.

# v1.0.221 (2026-08-16)

## Fixes
- **Restored Claude and legacy Gemini access through Antigravity** by reserving the AGY CLI fingerprint for Gemini 3.7 chat while other chat models use the compatible desktop fingerprint; model-catalog and quota discovery remain on the CLI fingerprint.

# v1.0.220 (2026-08-15)

## Fixes
- **Fixed Antigravity Quota Tracker discovery for Gemini 3.7 Flash High, Medium, and Low** by using the official `agy 1.1.13` CLI fingerprint on model-catalog and quota requests.

# v1.0.219 (2026-08-15)

## Added
- **Antigravity now exposes Gemini 3.7 Flash High, Medium, and Low** across provider catalogs, MITM mappings, quota tracking, and the bundled CLI.

## Fixes
- **Antigravity chat requests now use the official `agy 1.1.13` CLI fingerprint** required for Gemini 3.7 access, while quota, OAuth, and project discovery retain their existing client identities.

# v1.0.218 (2026-08-14)

## Added
- **Qoder Personal Access Tokens now work across validation, model discovery, chat, connection tests, and quota tracking**: stored `pt-` credentials are exchanged for short-lived `jt-` runtime tokens, concurrent exchanges are coalesced, and job-token traffic uses Qoder's compatible API host without replacing the saved PAT.
- **Ollama Cloud, Kimi, and DeepSeek now expose authoritative live usage**: API-key connections participate in quota refresh, authentication and exhaustion remain distinct, and transient failures preserve the last successful snapshot as stale instead of fabricating zero balance.
- **Codex exposes model-aware `max` and `ultra` reasoning**: Sol and Terra accept `ultra`, Luna clamps it to `max`, unknown models clamp conservatively to `xhigh`, and explicit request effort keeps precedence over model suffixes and defaults.

## Fixes
- **Claude identity headers are isolated per request**: concurrent clients can no longer inherit another request's Claude Code session metadata, while authorization, cookies, and forwarding headers remain excluded.
- **OAuth credentials refresh independently of quota and chat traffic**: active expiring connections refresh with bounded concurrency, stale writes are discarded, permanent refresh rejection stops polling, and shutdown waits for an active sweep before database buffers close.

# v1.0.217 (2026-08-14)

## Fixes
- **CodeBuddy Global and CN quota balances now reconcile current-cycle and lifetime package data without inventing credits**: precise billing fields take precedence over rounded fallbacks, partially exhausted package sets stay usable without counting stale trial balances, and runtime `14018`/`11140` state remains authoritative.

# v1.0.216 (2026-08-13)

## Fixes
- **CodeBuddy CN routing now trusts confirmed chat failures over nominal billing balances**: the first upstream `11140` quarantines a rejected credential, `14018` marks the whole account exhausted for both editions, and stale successes or billing refreshes cannot silently reactivate it.
- **Quota Tracker now preserves the last successful snapshot without faking freshness**: failed refreshes keep usable quota rows with an explicit warning, while single-account and aggregate timestamps advance only when the server persisted newer data.
- **Manual CodeBuddy recovery is atomic**: explicitly re-enabling an account clears only runtime health markers and its stale quota snapshot while preserving credentials and provider metadata.

# v1.0.215 (2026-08-13)

## Fixes
- **CodeBuddy CN recurring quota usage is now internally consistent**: monthly credits derive usage from the provider's cycle total and remaining fields, so exhausted accounts report `500/500` used instead of mixing in unrelated lifetime package counters.

# v1.0.214 (2026-08-13)

## Fixes
- **CodeBuddy Global quota tracking now follows authoritative chat exhaustion**: upstream error `14018` creates a recoverable account-wide runtime marker, immediately reports effective zero credits despite a nominal billing balance, and clears only after a successful bounded chat probe. CodeBuddy CN behavior is unchanged.
- **Codex connections no longer retry rejected refresh tokens inside the expiry lead window**: a durable refresh-block marker now takes precedence over proactive refresh timing, preserving still-valid access tokens until the account genuinely needs reconnection.

# v1.0.213 (2026-08-13)

## Fixes
- **CodeBuddy Global quota tracking now discovers newly introduced billing packages from API keys**: runtime and quota-cookie requests no longer filter upstream results through a stale hard-coded package-code list, so current plans such as Pro Plan Trial Subscription remain visible in Quota Tracker.

# v1.0.212 (2026-08-13)

## Features
- **CodeBuddy Global can now discover live and hidden model routes from the provider page**: a new control beside `Add Model` refreshes Tencent's latest official manifests for free, then optionally scans selected hidden candidates against one explicitly chosen Global connection with bounded concurrency, credit-use confirmation, result classification, and one-click persistence. CodeBuddy CN remains unchanged.

# v1.0.211 (2026-08-13)

## Fixes
- **CodeBuddy catalog synchronization no longer hides verified live routes**: the current CLI manifest remains the baseline while Claude Opus/Sonnet/Haiku and other smoke-verified global routes stay available, and CodeBuddy CN exposes both `kimi-k3` and `kimi-k3-1`.

# v1.0.210 (2026-08-13)

## Fixes
- **Provider model tests now stay on the selected connection**: probes use authenticated internal account pinning, run with bounded concurrency, and stop scheduling CodeBuddy models when the selected credential is rejected with upstream error `11140`.
- **CodeBuddy model catalogs now match the official CLI `2.135.0` manifests**: global and CN chat routes expose the current model IDs and token limits without mixing in image or retired models.

# v1.0.209 (2026-08-13)

## Fixes
- **CodeBuddy global and CN requests now use the latest verified CLI fingerprint**: chat and OAuth refresh paths consistently identify as CodeBuddy CLI `2.135.0`.

# v1.0.208 (2026-08-09)

## Fixes
- **Remote Codex OAuth now uses device authorization**: dashboards opened through a VPS IP or domain no longer require copying a localhost callback URL; complete the one-time device code flow in the browser instead.

# v1.0.207 (2026-08-08)

## Fixes
- **Notion AI now repairs its native Chrome-TLS runtime on bounded installs and router startup**: minimal/VPS deployments no longer silently fall back to a transport that Notion rejects with an HTTP-200 in-band error.

# v1.0.206 (2026-08-08)

## Fixes
- **Notion AI streaming failures are no longer reported as successful assistant text**: HTTP-200 error frames now become structured stream errors, update observability and account lifecycle state correctly, and skip false usage records.

# v1.0.205 (2026-08-08)

## Fixes
- **Notion AI is now usable from the provider dashboard**: the experimental cookie provider is included in the published UI build, resolves workspace and model metadata from the authenticated session, uses a resilient TLS fallback, and keeps multi-turn threads stable.

# v1.0.204 (2026-08-08)

## Fixes
- **Codex refresh failures are now durable and actionable**: `invalid_refresh_token` is treated as a permanent rejection, retry loops stop, live quota can continue using a still-valid access token, and the rejected credential is blocked until the account is reconnected.

# v1.0.203 (2026-08-08)

## Fixes
- **Codex quota windows now use the upstream schedule**: a primary window with a seven-day duration is shown as weekly instead of being mislabeled as a session window, so quota reset dates and optional auto-ping behavior match the account's real limit.

# v1.0.202 (2026-08-08)

## Fixes
- **Codex OAuth refresh metadata now survives connection creation**: new OAuth connections retain the rotating refresh token's ID token and refresh timestamp, preventing the router from treating them as stale and forcing unnecessary reauthentication.

# v1.0.201 (2026-08-07)

## Fixes
- **Blackbox routing now follows the provider's current catalog and validates keys reliably**: stale model IDs are replaced with the live provider-qualified catalog, while credential checks use Blackbox's LiteLLM key-info endpoint instead of spending tokens on a chat probe.
- **Blackbox spend is visible in Quota Tracker and provider tests no longer block each other**: capped and uncapped key usage is normalized from upstream budget data, independent provider/model test buttons can run concurrently, and batch connection checks use bounded parallelism while preserving result order.

# v1.0.200 (2026-08-07)

## Fixes
- **Codex subagents now start without a rejected first attempt**: Quick Setup and its manual snippet keep the main model explicitly namespaced as `cx/...`, but write `agents.default_subagent_model` as the canonical bare picker ID required by Codex's local `spawn_agent` validator. Child requests are still safely namespaced to `cx/` by the Codex-client routing guard added in v1.0.199.

# v1.0.199 (2026-08-07)

## Fixes
- **Codex CLI `/model` selections can no longer be hijacked by stale aliases**: bare models sent by Codex are namespaced to the `cx/` OAuth provider before alias resolution, while other clients keep their existing routing. Startup maintenance removes aliases that reference deleted compatible providers, and deleting a provider now atomically removes its aliases and custom models so the failure cannot recur.

# v1.0.198 (2026-08-07)

## Fixes
- **Codex CLI setup now writes configuration that current Codex releases accept and can route through ZevaiRouter**: dashboard and terminal setup default to `cx/gpt-5.6-sol`, normalize the Responses endpoint without duplicate `/v1` suffixes, migrate the malformed legacy `[agents.subagent]` model field to `agents.default_subagent_model`, remove stale provider sections, and protect file-based API credentials with owner-only permissions.
- **Audited build dependencies no longer carry known vulnerabilities**: the lockfile now resolves patched JS-YAML, PostCSS, Nano ID, and Tailwind build packages without forcing a framework upgrade.

# v1.0.197 (2026-08-06)

## Fixes
- **Headroom's dashboard status now distinguishes active compression from a standby proxy**: disabling the integration shows `Disabled · Proxy ready` while the local process remains available, and only reports `Enabled` when routing compression is actually active and healthy.

# v1.0.196 (2026-08-06)

## Added
- **Headroom is now a one-toggle setup**: enabling context compression installs `headroom-ai` into a ZevaiRouter-managed Python directory, starts the local `/v1/compress` proxy, verifies its health before saving the setting, and automatically resumes it after router or system restarts without modifying global Python packages.

# v1.0.195 (2026-08-06)

## Fixes
- **Request logs now use one concise correlated lifecycle**: each request emits a stable session tag, request summary, active transforms, and final latency/token result without duplicate routing, pending, usage, or stream-complete noise; errors remain visible.
- **Headroom can be disabled reliably when its service is unavailable**: the dashboard toggle follows the persisted setting instead of proxy health, reports save failures, and no longer leaves a misleading enabled state after a failed update.

# v1.0.194 (2026-08-06)

## Fixes
- **Provider logos no longer render as broken images**: missing provider assets now fall back through a dynamic icon route with aliases or generated badges, while mislabeled Nebius and SiliconFlow images are shipped as valid PNG files.
- **CodeBuddy CN registration survives flaky proxy startup and reliably selects Hong Kong numbers**: proxy egress checks retry full warm-up rounds through one sticky agent with an additional IP fallback, common country-tagged usernames align the CloakBrowser profile without a second lookup, and the phone flow selects and verifies the exact `+852` row before restoring it if Keycloak resets the selector to `+86` after input. The job summary now reports actual successes instead of labeling every terminal account as completed.

# v1.0.193 (2026-08-05)

## Added
- **API-key connection assignments**: each client key can now be restricted to selected provider connection IDs from the Endpoint dashboard. Empty assignments remain unrestricted; non-empty assignments constrain chat, combos, fallback, search/fetch, embeddings, image, audio, and video routing to the selected subset while preserving budgets, RPM, and allowed-model policies.
- **Grok Build dashboard integration**: configure Grok Build's main model plus independent general-purpose, explore, and plan subagent models through ZevaiRouter. Existing TOML sections are preserved, owned slots are idempotent, and Reset restores the previous Grok Build mappings.
- **Agent Skills dashboard**: copy raw skill URLs directly from `/dashboard/skills`; bundled skills now cover chat, image, video, audio, embeddings, web search, and web fetch.
- **Unified provider and capability registry**: provider transport, model, media, and display metadata can now migrate incrementally into canonical registry modules without breaking existing consumers. The first canonical provider is xAI, including its LLM, image, search, OAuth/API-key, and video surfaces.
- **Seven canonical OpenAI-compatible providers**: Poolside, Kilo Gateway, LLM7, Bazaarlink, Morph, Tencent Hunyuan, and Baidu Qianfan now ship with shared transport, validation, dashboard, alias, model, and context metadata instead of disconnected or hidden config fragments.
- **Automatic model capability enrichment**: `/v1/models/info` resolves context/output limits, reasoning, tool calling, and input/output modalities from provider/live metadata first, then safely enriches missing values from the HTTPS-only `models.dev` catalog. Catalog downloads are bounded, cached for six hours, deduplicated, and never globally guess an ambiguous model ID.
- **xAI Grok Imagine video**: added async generation, edit, extension, and status endpoints under `/v1/videos`, plus `zevai xai video` for submit/poll/download. Billable creation requests are never replayed after ambiguous network/5xx failures; job polling stays pinned to the account returned by the create response. The media dashboard now polls, previews, and downloads completed videos automatically.
- **Translator golden gates**: request and streaming-response snapshots now cover OpenAI, Responses API, Claude, Gemini, Kiro, and Ollama translation shapes, including reasoning, usage, and tool calls.

## Fixes
- **Gemini CLI tool calling and reasoning settings are no longer dropped or malformed**: translated tool requests now set validated function calling, Gemini 3 uses `thinkingLevel` with camel-case `includeThoughts`, configured safety settings survive translation, and all supported OpenAI output-token fields feed the resolved model limit.
- **xAI video no longer disappears from the dashboard**: the old API-key-only xAI metadata duplicate could overwrite the canonical OAuth/API-key registry entry and remove its video service kind. xAI now has one metadata source.

# v1.0.192 (2026-08-03)

## Fixes
- **Tool calls are now visible in observability logs**: streaming and non-streaming responses preserve normalized function call IDs, names, and arguments across OpenAI, Claude, Gemini, Responses API, and translated provider formats. Console Log emits a safe `[TOOL]` summary without arguments, Request Details renders each call explicitly, and oversized records retain bounded tool metadata instead of dropping it with the response payload.

# v1.0.191 (2026-08-03)

## Fixes
- **CodeBuddy CN model limits now match the destination catalog**: Kimi K3 and GLM 5.2 advertise 1M-token input contexts, DeepSeek V3.2 uses 96k/32k input/output limits, and DeepSeek V4 Pro/Flash use 1M/50k instead of the stale 128k/8k values.
- **CodeBuddy token metadata updates automatically from the official CLI**: the router discovers installed `@tencent-ai/codebuddy-code` product manifests, overlays validated limits onto the smoke-tested model allowlist, exposes the detected metadata through model-list/info APIs, and falls back to safe static values without reintroducing internal or retired routes.

# v1.0.190 (2026-08-03)

## Fixes
- **A cancelled proxy tunnel no longer crashes the router**: the SOCKS-to-HTTP bridge holds a raw `CONNECT` socket while it dials the upstream, which can take up to 25s, and attached its socket handlers only *after* that dial succeeded. A raw socket has no default `error` handler, and Chromium aborts tunnels constantly during bulk import — a closed context, a cancelled navigation — so the resulting `ECONNRESET` arrived with nothing listening and surfaced as an `uncaughtException` that killed the whole process. Every proxied bulk import was one aborted request away from taking the router down.
- **A CodeBuddy account that already had a key no longer saves a keyless connection**: `finalizeCodeBuddySuccess()` skips key creation when `findExistingApiKey()` turns one up in the database, then dropped `generatedApiKey` from the payload because there was no creation to record — but nothing else carried the key, so `defaultSaveCodeBuddyConnection()` saw neither `generatedApiKey.key` nor `apiKey` and wrote a connection with no key at all. It was finalized as `success` with `testStatus: "active"` and could not serve a single request. The key found by the lookup now reaches the row.
- **A dead proxy on one account no longer takes the router process down**: the Qoder and Antigravity bulk importers created their token-capture promise (the device-token poll, the OAuth callback monitor) before the automation call that eventually reads it, and each rejects on its own 3-minute deadline. Anything that threw in between — a `page.goto` timing out after 60s, a dead proxy — reached the catch that finalizes the account and closes the context, leaving that promise pending with no reader; it then rejected unattended minutes later, and an unhandled rejection is fatal on current Node. The other three managers already parked theirs; these two now do the same.
- **A solved captcha now lets the CodeBuddy CN registration continue**: after the operator was handed the browser, `waitForSmsRequestSignal()` was resumed with `returnOnCaptcha: false` and required the captcha to be *gone* before it would accept the send-button's disabled/countdown state. `CAPTCHA_SELECTORS` include `[class*="captcha"]` and `[id*="captcha"]`, and Tencent's TCaptcha leaves its wrapper in the DOM after the slider is solved, so the check kept matching forever. The SMS had already been sent and the paid 5sim number was then cancelled as a failure. A genuine acknowledgement now wins on the resumed pass.
- **A manual-assist window is no longer closed out from under the operator**: `registerWithPhone()` mapped both post-handover outcomes — a form error raised after the browser was handed over, and the SMS-request captcha timeout — to `status: "failed"`. The manager's failure branch cancels the paid 5sim order, drops `account.manualSession` and closes the very context the operator is working in, so a login that was one click from finishing was destroyed mid-session. Both now return `needs_manual` and leave the session open; `waitForSmsRequestOutcome()` already flagged them with `needsManual`, which was being discarded.
- **Page chrome no longer counts as a Keycloak form error**: `checkIframeError()` substring-matched the bare words `Invalid` and `incorrect` against the whole document, and `getPhoneFrame()` falls back to `page.mainFrame()` when Keycloak renders top-level — so nav, footer and the 200-row country list were all in scope ("Invalid Bay Islands" is enough). A false hit there outranks a genuine SMS acknowledgement and fails the account. English markers must now appear as a real phrase about the code, the phone number or the credentials.
- **The right agreement checkbox is checked on CodeBuddy CN**: `ensureAgreementChecked()` took `page.locator(".t-checkbox").last()`, so a build rendering more than one checkbox (region opt-in, "remember me", marketing consent) had the wrong box toggled while the function still reported `ok`. The real agreement stayed unchecked, the OTP was never sent, and the paid number burned out as `sms_timeout`. The lookup now prefers the row carrying the agreement copy and falls back to the last *visible* checkbox rather than to whatever is last in the DOM.
- **A paid 5sim number is no longer left hanging by a manual follow-up**: the CodeBuddy CN `needs_manual` path handed the account to `runCnManualFollowup()` with the order still open — it can only finish the order when our own SMS poll already succeeded, and the captcha and `captcha_timeout` paths hand over before that. Nothing downstream settled it, so the number was abandoned until 5sim expired it: no refund on one that was never used, and no finish on one that was. The follow-up now owns the order when the caller could not settle it, finishing it when the operator completed the login and cancelling it (which is refundable) otherwise, and surfaces a `fivesim_settle_failed` step when 5sim will not confirm either call.
- **A full disk no longer kills a bulk-import run**: `persistJobSnapshot()` is invoked as `void this.persistJobSnapshot(...)` from ten callsites for the cheap non-preview writes, so the returned promise had no handler. The write underneath is a synchronous `fs.writeFileSync` with no guard of its own, and it throws on ENOSPC, EACCES and EROFS — a full disk therefore turned a snapshot write into an unhandled rejection, which is fatal on current Node. The whole run died mid-account and took the router process with it, over a write whose only job is to refresh the dashboard view. The failure is now recorded on the job instead.
- **Closing a context behind an authenticated SOCKS proxy no longer pins the worker forever**: the SOCKS-to-HTTP bridge's `close()` awaited `server.close()`, which stops accepting new connections and then waits for the open ones to end — but a CONNECT tunnel never ends on its own, and Chromium holds idle keep-alive tunnels open for the life of the context. That await therefore never returned, and it runs inside the patched `context.close()` *after* its bounded-close timeout, so the promise every caller awaits never settled: the worker was pinned for the life of the process rather than merely losing a proxy. Tunnel sockets are now tracked and destroyed before the close is awaited.
- **A Grok CLI manual assist no longer orphans a Chromium process**: `runManualFollowup()` closed the `context` it was called with and never touched `account.manualSession`. But `openManualSession()` relaunches a headless account headed, which replaces `manualSession.context`/`page` and parks the new browser on `manualSession.headedBrowser` — that browser belongs to the account, not to the shared one `runJob` cleans up. So the follow-up closed a context that had already been superseded and left a live Chromium holding its profile directory and memory until the router process itself exited. Every other manager already cleaned up through the `manualSession`-first shape; this one now does too.
- **A slow Cloudflare API no longer abandons live API tokens on the harvested account**: `createCloudflareHarvestPromise()` raced each attempt against a 12s budget, but `harvestCloudflareWorkersAiToken()`'s own request timeouts add up to 31s (8s accounts + 8s permission groups + 15s token POST). Through a residential proxy the budget routinely fired while that POST was in flight — and that POST creates a real API token. The token was created, discarded unrecorded, and the retry loop created another one, so a slow account accumulated live Workers AI tokens nobody could see or revoke. The per-attempt budget now clears the whole sequence (capped by the overall harvest deadline), and a creation that does land after the budget expired is revoked rather than left on the account.
- **A malformed 5sim purchase response no longer costs the balance**: `buyNumber()` threw on any payload missing `id` or `phone`, but a payload carrying an `id` with no usable `phone` means the purchase went through and the money is already spent. Callers only learn the order id from the return value, so throwing left nothing able to settle it and the number was abandoned until 5sim expired it, unrefunded. The order is now cancelled — which is refundable — before the bad shape is reported.
- **Antigravity manual assist no longer fails the moment the operator is handed the browser**: `openManualSession()` relaunches a headless account headed, replaces `manualSession.context`/`page`, then closes the old context — and calls `manualSession.rebind` so the OAuth callback monitor follows. The Antigravity manager never set that property, even though its monitor exposes `rebind` and the base manager already wires it for Kiro. The monitor therefore stayed bound to the context relaunch had just closed, so the operator's completed login was never observed and the account failed on the callback timeout, at the exact moment they were given a working window.
- **A Cloudflare manual assist can now actually finish**: `createCloudflareHarvestPromise()` polls a captured `page` rather than listening for events, so after `openManualSession()` relaunched the account headed and closed the original context, the harvest kept reading a dead target — `url()` returns empty and every `evaluate` throws — and could only ever end in its own timeout, right after the operator finished the login by hand. The harvest now exposes a `rebind` that the `needs_manual` branch hands to the manual session, the same way the event-driven monitors do.
- **A merely slow country dropdown no longer wastes a paid number**: `selectCountry()` raced its own work against `min(actionTimeout, 10_000)`, but the steps before the label search can spend 11s on their own (5s `waitFor` + 3s click + 3s options `waitFor`), so the race usually fired first and the caller treats a `false` as terminal — no retry, number cancelled. The budget now has a floor that fits the whole sequence, every step timeout is clamped to what is actually left, and the dropdown is reopened once when the option list was not ready on the first pass.

# v1.0.189 (2026-08-02)

## Fixes
- **A crashed server is now restarted on VPS and tray installs**: `startServer()` attached the child process's `error`/`close` listeners as its very last statement, but both tray mode and server-daemon mode (`ZEVAI_SERVER_MODE=1` or a non-TTY stdin — the systemd path every VPS install uses) `return` before reaching it. Those deployments therefore ran with no supervision at all: an OOM-killed or crashed server produced no restart and no crash log, and because the parent kept idling on its keep-alive interval, systemd's `Restart=always` saw a healthy main process and never intervened. The router simply stopped answering until someone noticed. Listeners are now attached immediately after the child is spawned, so every startup path is supervised.
- **`zevai update` no longer rolls back an install that actually succeeded**: every local health and version probe shelled out to `curl`, and a host without `curl` on `PATH` (minimal Debian/Alpine images, plain Windows) made all of them return `null`. That is indistinguishable from "the router is down", so a completed update was judged a failure and reverted. Probes now fall back to an out-of-process `node` HTTP request when `curl` is missing or unusable, while a `curl` that ran and genuinely failed to reach the endpoint is still treated as a failure.
- **Starting a second instance no longer kills the first one**: startup cleanup matched processes by looking for "zevai" in the command line, ignoring the port entirely, so `zevai --port 1998` terminated the instance already serving 1997. Cleanup now resolves ZevaiRouter CLI roots from the process table and keeps only those serving the target port, plus whatever actually holds the port (an orphaned child whose parent already died).
- **A failed update is no longer reported as success**: the in-menu update path exited with `r.status || 0`, and `spawnSync` reports `status: null` when the child is killed by a signal or fails to spawn. An updater OOM-killed mid-run therefore printed success and exited `0`. Signal deaths and spawn errors now exit non-zero with the cause.
- **`--port` and `--host` are validated instead of silently ignored**: `parseInt(args[i + 1], 10) || DEFAULT_PORT` fell back to 1997 for anything unparseable *and* still consumed the next argument, so `zevai --port --log` bound the default port and dropped `--log`; out-of-range values like `70000` were quietly replaced too. Both flags now go through the same normalizers the runtime-state parser uses, and a bad or missing value fails with a message rather than starting on a port you did not ask for.
- **The browser is no longer opened through a shell**: `openBrowser()` interpolated its URL into `open "…"` / `xdg-open "…"`, and that URL embeds `host`, which arrives from `--host`, `HOSTNAME`, or a systemd unit. A value containing a quote or `;` would have been executed as a shell command. The URL is now passed as an argv entry and must be `http`/`https` first.
- **Update checks no longer skip prerelease versions**: `compareVersions()` split on `.` and mapped to `Number`, so `1.0.188-rc.1` parsed as `[1, 0, NaN]`. Every comparison against `NaN` is false, making the version compare equal to whatever it was checked against, so the update was not offered. Versions are now parsed with the same leading-`v`/suffix-tolerant pattern the `/api/version` route uses, and an unparseable version compares equal rather than producing garbage.
- **A missing Xvfb during `zevai update` now says so**: the systemd unit rewrite looked up `Xvfb` and `xdpyinfo` on `PATH` and passed the result straight to the unit-escaping check, which reports `null` as "Xvfb path cannot be represented safely in the systemd unit: " — an escaping complaint for what is actually an uninstalled package, on a path that then rolls the whole update back. Both binaries are now checked for presence first, with the `apt-get` package that provides them.
- **Stopping the MITM proxy actually stops it**: `killProcess()` issued `kill -SIGTERM <pid>` through a shell, and the shell's `kill` builtin rejects the `SIG`-prefixed spelling — bash-as-`/bin/sh` answers "SIGTERM: invalid signal specification", dash answers "Illegal option -S". Only the `pkill -P` half (the server's children) ever landed, so the privileged proxy itself survived both the signal and `stopServer`'s escalation to force, which re-ran the same no-op. Signals now use the bare names both `kill` and `pkill` accept.
- **A wrong sudo password no longer disables MITM auto-restart for good**: the handler that detects a rejected password parked `mitmIsRestarting = true` to stop the retry loop, but that flag doubles as the "a restart is in flight" latch and nothing except an explicit stop ever cleared it. From then on every crash was ignored and the proxy stayed down until the router process was restarted. The block is now a separate flag that stops the retry loop and is lifted by the next successful start or stop. `scheduleMitmRestart()`'s four early returns and its throw path also each cleared the latch by hand; a single `finally` now covers them.
- **A MITM start that fails before spawning no longer retries forever**: the restart budget was forgiven based on `mitmLastStartTime`, which only moves when a child actually spawned. A start that threw earlier — port 443 held by another process, certificate trust failure — left it untouched, so the reset window always looked expired, the counter reset on every cycle and the five-attempt cap was never reached. Forgiveness now requires a spawn that happened since the last attempt *and* survived the reset window.
- **A failed privileged spawn no longer takes the whole router down with it**: the MITM child had no `error` listener, so an asynchronous spawn failure (`ENOENT` for a missing `sudo` or `node`, `EACCES`, `EAGAIN` under fork pressure) surfaced as an unhandled `error` event and killed the router process — not just the MITM start. The same path wrote the sudo password to the child's stdin with no guard, so a `sudo` that exited first raised an unhandled `EPIPE`. Both are handled now, and the spawn failure reason reaches the error the caller sees. The rejected-password branch also left `clearEncryptedPassword()` as a floating promise, whose rejection is fatal on current Node.
- **The MITM health check now honours its own timeout**: `pollMitmHealth()` had no wall-clock deadline and no per-request timeout, so a socket that connected and then went quiet left the caller awaiting a start that would never resolve or reject. It also treated the first `ok: false` body as terminal, failing starts that were merely still binding port 443. The poll now has a real deadline, per-request timeouts, and retries a transient not-ok body until that deadline.
- **Leftover-MITM cleanup matches paths with spaces again**: the `pkill -f` pattern was single-quote-escaped and then placed inside double quotes, so the escaping produced a string the shell re-split — an install path containing a space (`/Users/me/My Apps/…`) never matched, and the stale privileged process survived into the next start. The pattern is now passed as one properly quoted argument.
- **"Port 443 already in use by Google"**: `getProcessUsingPort443()` ran `lsof -i :443`, which lists outbound HTTPS connections as well as listeners, so the first row was usually whichever browser happened to be talking to the internet. The lookup is now scoped to listening sockets.
- **Manual assist no longer fails the Kiro login the moment it hands you the browser**: when a headless bulk-import account needs help, the flow relaunches headed, rebinds the OAuth callback monitor onto the new context, then closes the old one. The superseded context's `close` listener stayed armed and rejected the callback promise both readers were still awaiting, so the account was finalized as `failed_exchange` at the exact moment the operator was given a working window — collapsing the 15-minute manual window to zero and making manual assist impossible to complete. The monitor now tracks which context is current and ignores `close` events from contexts a rebind has replaced, while a close on the newest context still fails the wait as before.
- **Gemini function calling now works in the response direction**: incoming requests already translated Gemini `functionCall`/`functionResponse` parts into OpenAI `tool_calls`, but nothing translated back, so a model that called a tool reached the client as an empty message — the request half of function calling worked and the response half silently dropped it. Streamed calls are accumulated by `index` (OpenAI splits one call across many deltas, and only the finish chunk proves its arguments are whole) and emitted as a single `functionCall` part with `args` decoded from OpenAI's JSON string into the object Gemini expects. A stream that ends without a `finish_reason` still flushes what it accumulated, malformed arguments fall back to `{}` rather than failing the response, and the empty text part that made SDKs render a blank model turn alongside a tool call is no longer emitted.

# v1.0.188 (2026-08-02)

## Fixes
- **Restoring a backup no longer rewinds this install's schema version**: `importDb()` cleared and repopulated `_meta` from the payload, so restoring a backup taken under an older schema reset `schemaVersion` and replayed migrations on the next boot — harmless only while every migration happens to be idempotent. The same path overwrote `totalRequestsLifetime`, which counts the `usageHistory` a restore deliberately preserves, leaving the counter disagreeing with the history still on disk. `_meta` records install identity rather than config, so a restore now leaves it untouched.
- **`INSERT ... RETURNING` no longer silently applies to one row on the sql.js fallback driver**: `run()` stepped each statement once, which is enough for a plain `INSERT`/`UPDATE` but leaves a `RETURNING` statement partly unapplied, since it yields one row per affected record. The remaining rows were dropped and `changes` undercounted, with no error raised. Statements are now drained.
- **A failed first write no longer leaves the sql.js driver running without its schema**: recovery rewinds memory to the last image that reached disk, but when no file exists yet that image is an empty database — consistent with disk, and stripped of the schema the migration had just created. Every later query then failed with a bare "no such table". The adapter now refuses further work and reports the original write failure.
- **An abandoned stream no longer locks a budgeted API key out**: the slot that serializes budgeted requests was freed only by SSE stream completion, so a client that neither drained nor cancelled its stream pinned it until the process restarted. Slots now carry a short idle deadline that each streamed chunk refreshes, so long-running completions keep their slot while abandoned ones release it.
- **Failed web-shell unlocks no longer lock you out of the dashboard**: dashboard login and terminal unlock are separate credentials but shared one lockout bucket, so wrong terminal-unlock attempts counted toward the dashboard lockout — locking an operator out over a password they never typed. Buckets are now scoped per surface. This affected the default configuration most, where every caller already shares a single bucket.
- **The MITM proxy no longer restarts itself after a deliberate stop or a failed start**: a killed child reports exit code `null` rather than `0`, which read as a crash. A start that had already failed its health check would begin a restart loop behind the error it was raising, and a deliberate stop could bring the proxy straight back up. Exits from a child that a restart had already replaced also cleared the live server's handle and deleted its pid file. Intentional kills are now tracked, and each exit handler only acts for the child it belongs to.

# v1.0.187 (2026-08-02)

## Fixes
- **Provider limits auto-refresh actually refreshes again**: the interval on `/dashboard/usage` was armed by an effect that depended on `refreshAll`, which is rebuilt on every refresh because it closes over `refreshingAll`. Each refresh therefore tore down and recreated the 60-second timer, so the countdown restarted from 60 without ever reaching zero and quota data only updated when refreshed by hand. The callback is now held in a ref so the timers keep a stable identity.
- **Auto-refresh timers no longer leak when the tab is hidden**: the same effect returned early on `document.hidden` without registering a cleanup, while the `visibilitychange` listener wrote new intervals into the same refs. Those intervals outlived the effect and kept polling after unmount. Arming and clearing are now shared helpers, and cleanup is registered on every path.
- **Copy buttons no longer claim success when the copy failed**: `useCopyToClipboard` never awaited the clipboard write, so a rejected `writeText` (denied permission, insecure context such as plain HTTP on a LAN address) still rendered a "copied" tick. `copy()` now resolves to whether the text reached the clipboard, falls back to `execCommand` once, and clears its pending timeout on unmount.
- **A failed copy no longer shuts the server down**: the sidebar's **Copy & Shutdown** update flow trusted that success flag, so when the copy silently failed it still stopped the server — leaving no running dashboard and no install command on the clipboard to bring it back. The shutdown countdown now starts only once the command is actually copied.

# v1.0.186 (2026-08-02)

## Fixes
- **PID files can no longer make the app kill an unrelated process**: stopping the MITM proxy, the tunnel, or the app during an update read a PID from a file and signalled it after only checking that *some* process held that PID. A crash leaves the PID file behind (the cleanup paths only run on a graceful stop) and operating systems recycle PIDs, so once the counter wrapped, those paths signalled whatever process had inherited the number — with `sudo kill -9` in the MITM and updater paths, which could reach a root-owned process. Every PID is now persisted together with a start-time token (`/proc/<pid>/stat` field 22 on Linux, `ps -o lstart=` on macOS, `Process.StartTime` on Windows), and nothing is signalled unless that token still matches the live process. PID files written by earlier versions carry no token and are accepted only when the live process's command line still matches the expected program. Force-kill escalation re-proves identity immediately before each signal, since the wait after `SIGTERM` is itself long enough for a PID to be recycled.
- **MITM status no longer reports a stranger's process as the running proxy**: `startServer()` adopted any live PID found in `.mitm.pid` as "our" server and returned `running: true`, so after a crash and PID reuse the dashboard showed the proxy as up while nothing listened on port 443 — and the next stop signalled that unrelated process. Adoption now requires the same identity proof.

# v1.0.185 (2026-08-02)

## Fixes
- **Restoring a backup no longer deletes all usage history**: `importDb()` cleared every table in the schema, including the three that `exportDb()` deliberately omits to keep backups small (`usageHistory`, `requestDetails`, `quotaCache`). Since the payload carries no rows for them, restoring a config backup permanently wiped all usage and request history. Those tables are now left untouched during a restore.
- **API key budgets are enforced regardless of `requireApiKey`**: the daily/monthly budget check sat inside the `requireApiKey` branch while rate limits and model policy applied to any recognized key, so turning `requireApiKey` off silently disabled spend caps. Budget enforcement is now keyed on the request carrying an API key, matching the other per-key limits.
- **A dropped stream no longer locks a budgeted API key out permanently**: the single-in-flight slot that serializes budgeted requests was released only by SSE stream completion, so a client that neither drained nor cancelled its stream pinned the slot until the process restarted and every later request for that key returned 429. Slots now expire, and a late release cannot free a slot a newer request has since claimed.
- **Web-shell tokens are no longer accepted as dashboard sessions**: `terminal_token` and `auth_token` are signed with the same secret, so a bare signature check let a 4-hour terminal token act as a 24-hour dashboard session. Both readers now require the `authenticated` claim that only dashboard login issues.
- **Dashboard logins survive a browser restart**: the `auth_token` cookie had no `maxAge`, so a still-valid 24-hour session was discarded when the browser closed. The cookie lifetime now matches the token's.
- **The MITM proxy is no longer orphaned on port 443**: the proxy runs as root via `sudo`, so liveness checks from the unprivileged dashboard get `EPERM`, which was treated as "not running". Status checks deleted the PID file of a live process, and stop reported success without the process exiting. `EPERM` now correctly means "alive".
- **MITM runtime server picks up new releases**: the copy was skipped whenever the bundled and installed `server.js` had the same byte size, so a new release of identical length kept running the old bundle. Modification time is now compared as well.

## Improvements
- **Faster writes on the sql.js fallback driver**: every standalone write serialized the entire database twice — once for a rollback copy, once to persist. Recovery now reads back the last persisted file instead, since it already matches memory whenever no write is in flight, halving the per-write cost.

# v1.0.184 (2026-08-01)

## Fixes
- **Reliable Grok CLI device authorization**: the xAI bulk-login state machine now confirms the device code again after Google sign-in, submits xAI authorization exactly once, stops cookie and generic consent handlers on the terminal `Device Authorized` page, and reports a cookie dismissal only after a successful click and confirmed disappearance. Device-token polling now uses xAI's canonical minimal scopes, distinguishes OAuth rejection from a genuine timeout, safely retries transient network/5xx responses, and surfaces redacted upstream diagnostics instead of masking `invalid_grant` and other terminal errors as timeouts.

# v1.0.183 (2026-07-31)

## Fixes
- **Qoder bulk auto-login updated for the new Qoder sign-in shell**: Qoder replaced their device login UI with a React SPA (`/users/sign-in` → `/sso/login/google` → post-auth "Approve Sign in" page on `/device/selectAccounts` with a primary **Continue** button that triggers `GET /device/redirect` to release the device token). The bulk Google automation now recognizes `qoder.com` as a provider page, clicks the SPA's anchor-style "Sign in with Google", and — after Google auth completes — clicks the Approve-Sign-in **Continue** button (3s cooldown, guarded so it never fires before Google login). Verified end-to-end with fresh browser sessions: `selecting_google_login` at ~4.7s → `/sso/callback/google` at 12.6s → `/device/redirect` 200 at 13.5s → `qoder_token_received` at 14.4s. The device-token poll protocol itself is unchanged and still compatible.

# v1.0.182 (2026-07-31)

## Features
- **Grok CLI automation hub**: Grok CLI (`grok-cli`) now has a dedicated panel on `/dashboard/automation` alongside the other account-harvest providers. The panel offers three flows:
  - **Auto Login Bulk** — paste `gmail|password` / `gmail:password` lines; headed CloakBrowser workers run Google SSO on the xAI device login (the automation already fast-paths xAI/Grok pages), confirm the device code, and save the harvested `grok-cli` tokens (access + refresh + subscription tier from `cli-chat-proxy.grok.com`) as connections. Supports the shared worker progress UI, proxy pools, manual assist, resume, and cancel — same engine as Qoder/Antigravity/CodeBuddy. Measured end-to-end: ~21s per account when xAI releases the device grant promptly.
  - **Bulk Token Import** — paste xAI refresh tokens, `access:refresh` pairs, or `access:refresh:email` lines; bare/expired tokens are refreshed immediately against `auth.x.ai` before saving.
  - **Device OAuth Login** — the standard xAI device-code login card.

  The provider detail page's "Open Automation" button now deep-links to the Grok CLI panel.

## Improvements
- **Faster token capture after authorize**: the grok-cli device-grant poll tightens from 5s to 2s once the browser reports the xAI authorize click (distinguished from Google OAuth consent clicks by page URL), cutting authorize→token latency to ~0.2s when xAI releases the grant immediately.
- **Visible xAI token-release wait**: bulk jobs now surface an explicit "waiting for xAI to release the token" step after the browser authorize, instead of an opaque stall. Note: some xAI device grants are held ~60s server-side before the token can be polled — this is upstream behavior and cannot be shortened client-side.
- **Hardier device-code requests**: the bulk flow retries transient network errors and 5xx/429 up to 3 times with backoff, reports the real network failure cause instead of a bare "fetch failed", and hints to lower concurrency when xAI rate-limits the device flow.

# v1.0.181 (2026-07-31)

## Fixes
- **Fixed non-streaming requests to Grok CLI (and Perplexity Agent)**: every non-streaming call to `gcli/grok-4.5*` failed with `502 "Invalid SSE response for non-streaming request"` (or a 30s timeout / `ResponseAborted`) while streaming worked. Root cause: the chat core resolves the provider as the short OAuth alias (`gcli`), but `getProviderConfig`/`getTargetFormat` looked up `PROVIDERS[provider]` without resolving the alias — and there is no `gcli` key in `PROVIDERS` (only `grok-cli`), so the format fell back to `openai`. The forced-SSE→JSON bridge then took the Chat Completions path and fed grok's Responses-API event stream (`response.created` … `response.completed`) to the Chat parser, which found no `choices[]`/`[DONE]` and returned null → 502. The fix resolves the OAuth alias to the canonical provider id inside `getProviderConfig` and adds `gcli`/`pa` to the alias map, so all Responses-API providers route to the correct SSE→JSON converter. Streaming was unaffected because it bypasses this bridge.

# v1.0.180 (2026-07-31)

## Fixes
- **Sanitized invalid `finish_reason` values from upstream providers**: some providers (notably CodeBuddy CN routes) send `"finish_reason": ""` on every streaming content chunk, which is outside the OpenAI enum (`null`, `stop`, `length`, `tool_calls`, `content_filter`, `function_call`) and crashes strict clients (grok CLI, xAI CLI) at deserialization. The passthrough stream now normalizes empty-string `finish_reason` to `null` right after parsing, and the raw-forward fallback string path applies the same sanitization so verbatim-emitted lines are covered too.
- **Completed `response.completed` payloads for the Responses API**: the terminal `response.completed` event previously carried only `id`/`status`/`error`, omitting `model`, `output`, and `usage` — strict Responses API clients rejected it with `missing field 'model'`. The OpenAI→Responses translator now reconstructs the final `output` array (reasoning, message, and function_call items, in emission order) from accumulated stream state, includes the request `model`, and converts usage to the Responses shape (`input_tokens`/`output_tokens` with cached/reasoning details).

# v1.0.179 (2026-07-30)

## Fixes
- **Completed the dashboard frontend hardening sweep**: the remaining verified medium and low-severity findings across every dashboard page are resolved. Async flows now sequence-guard period/filter switches and stop polling in hidden tabs; destructive actions guard against double-submit and report per-row failures; optimistic mutations roll back and surface errors instead of failing silently; OAuth and status polling clean up timers on close so no setState fires after unmount; and stale per-context form, validation, and test state resets across providers, connections, and modal opens. Includes smaller correctness fixes (per-model test errors, TTS blob revocation, combo round-robin strategy migration on rename, debounced session persistence, a working Stop for background tunnel polls) and accessibility/UX polish (associated labels, keyboard-operable sortable headers, guarded date and quota rendering).

# v1.0.178 (2026-07-30)

## Fixes
- **Hardened dashboard frontend against silent failures and state leaks**: the changelog modal now sanitizes rendered markdown with DOMPurify (closing a stored-XSS path); the media-combo test button no longer sticks on "Running..." forever after a failed test (its loading flag resets in a `finally`); optimistic priority swaps, provider toggles, and combo reorders now check `res.ok` and roll back when the server rejects them, so the UI never shows an order or state that was never persisted; OAuth device-code polling uses a per-session id instead of a shared abort flag, so a quick close-and-reopen can no longer leave a zombie poll that fires `onSuccess` for an abandoned flow.
- **Reliable settings and form state**: a shared `fetchJson` helper (throws on `!res.ok` and on non-JSON error pages) is now adopted across dashboard mutations; the provider detail page shows a load-error banner with Retry instead of a false "No connections yet" empty state that invited re-adding existing accounts; sticky-limit and round-robin saves are debounced and read the latest value, ending a per-keystroke GET→PATCH read-modify-write race; Azure/Cloudflare connection fields, validation badges, and auth-modal form state now reset on context change and open, so values no longer leak between connections or providers.

# v1.0.177 (2026-07-30)

## Fixes
- **Accurate default-password login hint**: installers materialize the default `123456` as `INITIAL_PASSWORD`, so the login page now distinguishes that default from a genuinely custom installer password instead of sending fresh installs to the protected environment file unnecessarily.

# v1.0.176 (2026-07-29)

## Fixes
- **Accepted Kiro's mislabeled binary streams**: successful chat responses currently carry `Content-Type: application/json` even though their body is a valid AWS EventStream. The decoder now admits that live media type and relies on structural frame validation, while literal JSON, HTML, empty, and truncated HTTP-200 bodies still fail closed.

# v1.0.175 (2026-07-29)

## Fixes
- **Resilient multi-account Kiro routing**: model discovery now unions cached catalogs and warms a bounded rotating batch instead of trusting the first account. Requests still prefer verified supporters, but when those supporters are locked or have failed they can recover through at most three uncataloged accounts; fresh omissions and `INVALID_MODEL` tombstones remain authoritative negatives so unsupported models are never sprayed across a large pool.

# v1.0.174 (2026-07-29)

## Fixes
- **Self-healing macOS router startup**: `zevai` now identifies and reaps only exact orphaned ZevaiRouter `next-server` listeners when HTTP health/version probes hang, while mixed or unrelated port owners still fail closed. LaunchAgent-owned children stay attached to launchd, and hidden server errors go to a durable private log instead of a parent-owned pipe that can break and spin after an abrupt CLI exit.

# v1.0.173 (2026-07-29)

## Fixes
- **Reliable Kiro routing and account recovery**: policy or credential suspensions now quarantine the affected account without refreshing on 403, rate limits rotate to another eligible account, and transient retries are bounded to one transport owner. Live per-account model catalogs and `INVALID_MODEL` tombstones prevent unsupported-account probing, while malformed or interrupted HTTP-200 streams fail closed and finalize lifecycle bookkeeping exactly once. Rotating refresh tokens are persisted before reuse, protected from cache/invalidation races, deduplicated across concurrent waiters, and never replayed through proxy-to-direct fallback.

# v1.0.172 (2026-07-29)

## Chores
- **Green CI again**: the Quality workflow had been failing on every push for many releases. The database benchmark imported `lowdb`, which is declared only in `tests/package.json` and so is absent from a root `npm ci`; the import error took the whole suite down along with the build, package-inspection, and smoke steps behind it. It now skips when `lowdb` is unavailable, since it is a benchmark rather than a correctness gate. With the suite running to completion again, a latent race in the installer rollback test surfaced and is fixed: it read the restarted server's argument file before the detached process had written it.

# v1.0.171 (2026-07-29)

## Fixes
- **No leaked upstream connections on retry**: every executor retry path now releases the response body it abandons instead of holding its pooled socket until garbage collection. This covered the shared retry loop and fallback-URL advance (affecting all providers), Antigravity's five retry paths, Kiro's own retry loop, twelve token-refresh error paths across seven providers, MiMo's re-bootstrap, and Grok Web's synthesized error responses. A provider flapping 502/503, or a permanently invalid refresh token, previously stranded one connection per attempt.
- **Correct Codex retry cleanup**: the SSE-overloaded retry cancelled a stream that had already been re-locked for buffering, so the cancel silently failed and the socket stayed checked out. It now releases the stream that actually holds the connection.
- **Accurate Antigravity quota locks**: a long quota exhaustion returned through a generic error that discarded the upstream response, losing the reset timestamp it carried. The account was then locked for a short generic backoff and re-picked while still exhausted; it is now locked until the provider-reported reset time.
- **Explicitly declared runtime dependencies**: the chat sanitizer (`dompurify`), CLI colour output (`chalk`), and dashboard prop validation (`prop-types`) were resolved only as incidental sub-dependencies of development tools, so nothing pinned their versions and a dependency prune could remove them. They are now declared directly, with a test that fails on any undeclared import.

## Changes
- **Pricing settings inside the dashboard shell**: `/dashboard/settings/pricing` sat outside the dashboard route group and rendered without the sidebar and navigation. The URL is unchanged.
- **Removed a superseded provider page**: a 1726-line duplicate of the provider detail page that Next never routed to, whose components already exist as individual files, is deleted.

# v1.0.170 (2026-07-29)

## Fixes
- **Respected `ZEVAI_HOST` for service installs**: the generated systemd unit hardcoded `--host 0.0.0.0`, so an explicit or persisted bind host was silently ignored even though the installer validated it and reported it in the summary. Root Linux service installs still default to every interface (remote access is the point of a server install), while desktop, unprivileged, and service-less installs stay on loopback; the install summary now reflects the bind that was actually applied.

# v1.0.169 (2026-07-29)

## Security
- **Authenticated web-shell provisioning**: setting the terminal password now requires a proven dashboard session (or local CLI token), closing a path where an anonymous caller on an instance with login disabled could set the unset first-run password, obtain the unlock cookie, and spawn a shell.
- **Non-forgeable lockout identity**: dashboard and terminal login lockout no longer trust `x-forwarded-for` by default, so rotating that header can no longer allocate a fresh attempt bucket per request and bypass progressive lockout entirely. Deployments behind a reverse proxy that overwrites the header opt in with `TRUST_PROXY_HEADERS=true` (plus `TRUSTED_PROXY_HOPS`) to restore per-client scoping.
- **Verified request locality**: spawn-capable and host-secret routes stop inferring locality from the client-supplied `Host` header. A loopback host is only honoured when the listener is actually bound to loopback; instances reachable off-box require a real dashboard session.
- **Bounded auth and rate-limit state**: the login-attempt, API-key rate-window, and Grok CLI turn-index maps are now capped with expiry-aware eviction, so client-varied identities cannot grow them for the lifetime of the process. Active lockouts are never evicted ahead of idle entries.

## Fixes
- **Preserved Gemini image attachments**: a Gemini message carrying an image alongside a tool call no longer collapses to an undefined text field, so the image reaches the provider instead of being dropped silently.

# v1.0.168 (2026-07-29)

## Fixes
- **Fresh CodeBuddy CN account routing**: zero-quota cache entries expire after bounded background-refresh lag, so newly credited or recovered accounts are probed instead of incorrectly reporting the entire pool unavailable until an old reset timestamp.

# v1.0.167 (2026-07-29)

## Fixes
- **Live-verified CodeBuddy CN phone flow**: automation now selects the visible Keycloak phone iframe instead of hidden bootstrap/logout frames, handles both consent timings, verifies configured proxy exits are in CN/HK, and reliably switches the live country dropdown from `+86` to Hong Kong `+852` before purchasing a number.
- **Safe CodeBuddy CN SMS lifecycle**: real 5sim terminal statuses stop polling immediately, local timeouts cancel refundable orders instead of banning numbers, pre-SMS captchas preserve the browser for manual completion, and OTP values are no longer written to progress logs.
- **Recoverable CodeBuddy CN jobs**: fresh dashboards restore the active server-side singleton job, concurrency is fixed at one to prevent shared-browser cascades, unsupported China inventory is removed, manual follow-ups block worker reuse, and API-key creation requires a recognized authenticated account response.

# v1.0.166 (2026-07-29)

## Fixes
- **Consistent default dashboard password**: local, systemd/VPS, and fresh Docker installs now use `123456` when `INITIAL_PASSWORD` is unset, restoring the original first-login flow while preserving explicit or previously stored values.

# v1.0.165 (2026-07-29)

## Fixes
- **Reliable systemd dashboard login recovery**: first-login auth accepts either the initial password value or its quoted/full `INITIAL_PASSWORD=...` EnvironmentFile form, new installers write copy-safe hexadecimal entries, and the CLI reset now clears the active SQLite password hash before reporting the actual configured fallback.

# v1.0.164 (2026-07-28)

## Fixes
- **CodeBuddy CN full-page phone login**: consent handling now recognizes Tencent's proxy-dependent top-level Keycloak redirect as a valid phone form instead of incorrectly retrying a vanished `手机号` tab and reporting a proxy failure.

# v1.0.163 (2026-07-28)

## Fixes
- **CodeBuddy CN consent re-render recovery**: after accepting Tencent's service agreement, phone login now resolves a fresh `手机号` locator before reopening the iframe, avoiding stale-element stalls on proxy-dependent page variants.

# v1.0.162 (2026-07-28)

## Fixes
- **Live-verified CodeBuddy CN Hong Kong selection**: phone login now handles Tencent's consent dialog after its first tab click, verifies the agreement state, reopens the gated iframe, and then selects and confirms `+852` against the live dropdown.

# v1.0.161 (2026-07-28)

## Fixes
- **Safe CodeBuddy CN phone registration**: automation now uses the verified login route, preserves checked consent state, acknowledges the SMS request before polling, submits OTP once, validates browser-context proxy stability, and gates a single API-key creation request behind confirmed authentication.

# v1.0.160 (2026-07-28)

## Fixes
- **Self-excluding Unix process scans**: installer shutdown now matches only Node processes whose script argument is the selected ZevaiRouter CLI or shim, preventing its short-lived `awk` scanner from perpetually rediscovering itself.

# v1.0.159 (2026-07-28)

## Fixes
- **Bounded macOS process reaping**: after a forced desktop cutover, the installer now allows a verified exiting runtime up to 30 seconds to be reaped before declaring rollback failure.

# v1.0.158 (2026-07-28)

## Fixes
- **Orphan-safe macOS updates**: installer cutover now follows detached Next.js children through graceful and forced shutdown using their process identity and exact package working directory, including npm's temporary rename; rollback also preserves tray/server mode when only the child remains.

# v1.0.157 (2026-07-28)

## Fixes
- **Reliable macOS installer cutover**: desktop updates allow slow Next.js shutdowns to finish, wait after a forced stop, and report an explicit error instead of silently aborting between runtime preparation and LaunchAgent restart.

# v1.0.156 (2026-07-28)

## Fixes
- **Reliable npm release completion**: release verification now tolerates bounded registry propagation delays, and package metadata uses npm's canonical bin and repository forms without publish-time rewrites.
- **Persistent desktop bind address**: tray autostart now records the selected host alongside its port, and the Unix installer accepts an explicit `ZEVAI_HOST=0.0.0.0` for LAN-accessible Mac or desktop installs without weakening the localhost default.

# v1.0.155 (2026-07-28)

## Fixes
- **Transactional one-command installers**: macOS, Linux, VPS, and Windows installs now validate Node, package identity, health, database readiness, and the exact running build, while preserving a verified rollback until the new runtime passes.
- **Complete-download public bootstrap**: Unix and Windows one-paste commands stage the entire installer in a temporary file, require a successful transfer, validate its syntax, and clean it up before returning instead of executing a live network stream.
- **Safer VPS preparation**: piped setup never trusts an `install.sh` from the caller's directory, optional swap creation degrades cleanly on unsupported or low-disk hosts, and the complete Xvfb/Chromium runtime dependency set is verified.
- **Fast side-effect-free CLI commands**: `zevai --help`, `--version`, and other informational commands no longer initialize optional runtimes or touch the network; normal startup prefers built-in `node:sqlite`, and tray repair runs only for tray launches.
- **Published runtime completeness**: packaged `npm start` now selects the generated standalone app correctly, custom tray ports persist across desktop autostart, and local server defaults consistently bind to loopback.

## Security
- **Hardened deployment credentials**: VPS and Docker installs generate persistent first-login secrets and protect them from symlinks, special files, and permissive modes; Docker also runs the application and browser as a non-root user.
- **Strict publish boundary**: npm releases now use an explicit runtime allowlist, reject secret-like files and machine-local build paths, require critical server assets and executable modes, and run the package audit before any publish or release push.
- **Dependency advisory gate**: the remaining development-tool advisory is resolved, the lockfile pins the safe transitive release, and full high-severity npm audits now gate CI and both publish paths.
- **Safer Docker build context**: local agent state, package-manager credentials, runtime data, databases, keys, logs, and generated build trees are excluded from Docker build contexts.

## Improvements
- **Smaller reproducible npm install**: the published package now has five exact-pinned production dependencies instead of shipping build-only UI dependencies, while CloakBrowser, native SQLite, PTY, and tray components remain bounded optional runtimes.
- **Isolated production builds**: normal app builds keep home, data, database, backup, credential, and machine-identity writes inside the disposable CLI build workspace.
- **Single guarded release path**: the nested CLI package is private, release automation rolls Unreleased notes into the versioned changelog, and maintainers cannot bypass the root package audit through nested publish scripts.
- **Production-ready container runtime**: Docker now uses a glibc Debian base with `tini`, Xvfb, Python, Chromium libraries, persistent user home/cache paths, multi-architecture QEMU builds, and documented shared-memory sizing.
- **Verified Docker publishing**: release tags must match a stable package version, manual publishes are main-only, credentials stay step-scoped, and an amd64 candidate must pass health and exact-version checks before multi-architecture images are pushed.
- **Isolated quality gates**: CI runs locked installs, lint, the full test suite, publish-bundle construction, package auditing, and a Docker build; tests use a temporary `DATA_DIR` instead of real user data.

## Documentation
- **Public-repository onboarding**: install, update, Docker, VPS, credential, port, and Node requirements are aligned across all locales, Docker examples include Chromium-safe shared memory, and `CONTRIBUTING.md` documents safe development and validation practices.
- **Sanitized product screenshots**: all README dashboard captures now use fresh synthetic state and contain no real accounts, API keys, tunnel URLs, activity history, or stale release identifiers.

# v1.0.154 (2026-07-27)

## Fixes
- **Protocol-safe cross-provider routing**: Chat, Responses, Claude, and Gemini requests now preserve streaming mode, token limits, reasoning controls, response formats, tool selection, usage, terminal status, and provider-native non-stream envelopes across translation boundaries.
- **Reliable stream failure recovery**: malformed or failed payloads become structured errors, retry responses release superseded bodies, abort and terminal events settle once, and HTTP-200 in-band failures now mark requests failed and put unhealthy accounts into the correct cooldown.
- **Durable quota and database lifecycle**: quota refresh is single-flight and shutdown-aware, pending request timers are isolated, buffered usage writes flush safely, SQL.js rolls back failed persistence, and database retries no longer leave stale maintenance or signal handlers attached.
- **Robust VPS automation**: CodeBuddy CN, Kiro, CloakBrowser, and 5sim flows now use bounded launch, navigation, polling, cleanup, and cancellation paths while preserving pasted-proxy sessions and preventing duplicate purchases or indefinite workers.
- **Correct CLI API-key setup**: Terminal UI, API Keys, MITM, and Quick Setup retrieve raw keys only through an authenticated no-store endpoint instead of writing masked or undefined values into local tool configuration.
- **Strict dashboard APIs**: API key, provider, proxy pool, usage, metrics, and media routes reject malformed input, preserve valid scalar types, handle update races, and return browser-safe response shapes without raw secrets.
- **Safe remote image handling**: Codex and Kiro image prefetching now blocks SSRF and oversized bodies without deadlocking the DNS-pinned dispatcher, leaking sockets, or dropping supported 1 MB image payloads.

## Security
- **Credential-safe diagnostics**: provider errors, automation snapshots, proxy URLs, usage breakdowns, Bearer/Basic headers, query secrets, and plain-text token/password fields are redacted before persistence or browser responses.
- **Patched production dependency floors**: vulnerable transitive `body-parser` and `sharp` releases are overridden with fixed runtime versions; the production dependency audit is clean.

## Improvements
- **Responsive live dashboard behavior**: usage streaming is coalesced and cancellation-safe, async pollers cannot overlap after unmount, media cards use authenticated proxy routes, and cooldown displays stop updating once their deadline expires.

# v1.0.153 (2026-07-27)

## Fixes
- **Legacy Codex lock recovery**: accounts whose health checks already cleared `lastErrorAt` can now use a newer positive quota snapshot to bypass a stale model lock once, restoring accounts that still have usable quota.
- **Durable lock evidence**: new model locks retain their own `lockedAt` timestamp, while successful authentication tests preserve active-lock error metadata instead of silently breaking future recovery decisions.

# v1.0.152 (2026-07-27)

## Fixes
- **Accurate Codex quota recovery**: a newer quota snapshot that explicitly reports capacity can now supersede a stale per-model lock instead of returning a false long-lived 429 while quota remains available.
- **Bounded recovery probes**: recovered accounts are retried once only when the quota snapshot is newer than the locking error; a fresh upstream failure immediately restores the lock and prevents retry loops.

# v1.0.151 (2026-07-27)

## Fixes
- **Deterministic DataImpulse sticky sessions**: CodeBuddy CN now initializes pasted proxies with sequential CN-accessible exit checks, preventing parallel first requests from racing sticky-port assignment and falsely reporting an immediate rotation.
- **Exit-aligned CloakBrowser identity**: the verified residential exit is applied directly to WebRTC, timezone, and locale flags instead of allowing failed foreign echo services to substitute the proxy gateway address.
- **Safe pre-purchase verification**: browser-context checks use the same sequential fallback order and compare the initial exit with the exit immediately before the 5sim purchase, without modifying pasted credentials or Proxy Pool data.

# v1.0.150 (2026-07-27)

## Fixes
- **Coherent pasted-proxy browser identity**: CodeBuddy CN manual-proxy jobs now preserve CloakBrowser's binary-level exit IP, WebRTC, timezone, locale, and native viewport instead of overwriting them from the SMS number region.
- **Safe sticky-egress preflight**: manual proxies are verified against multiple exit-IP services at launch and immediately before the 5sim purchase, so unverifiable, rotating, or changed exits fail before a phone number is ordered.
- **Isolated manual registrations**: pasted-proxy jobs enforce one worker and recycle the complete CloakBrowser process between accounts, including cleanup after unexpected worker failures, without changing Proxy Pool selection or data.

# v1.0.149 (2026-07-27)

## Fixes
- **Accurate CodeBuddy CN restriction detection**: post-OTP sessions that retain Tencent's `login_risk_state` and repeatedly resolve to Keycloak login are now reported as `failed_restricted` instead of a generic API-key capture failure.
- **CORS-independent console probing**: account-session checks prefer the browser context request API, preserving cookies, redirect URLs, response status, and login HTML even when in-page fetch is blocked or collapses to HTTP 0.
- **Safe restricted-account termination**: confirmed restrictions stop OTP resubmission and skip API-key/manual fallback, while summaries count the terminal result correctly and browser resources close immediately.

# v1.0.148 (2026-07-27)

## Fixes
- **Bounded CodeBuddy CN automation**: browser launch, context creation, console navigation, session probes, API-key requests, manual fallback, resource cleanup, and 5sim settlement can no longer hold a VPS worker indefinitely.
- **Safe console-session recovery**: login HTML returned with HTTP 200 is rejected as an unauthenticated session, destructive `/login` re-entry is avoided, and OIDC/API retry budgets are shorter and explicit.
- **Duplicate-key protection**: timed-out or response-less API-key creation is treated as an unknown outcome, stops automatic POST retries, and asks the operator to check existing keys first.
- **CloakBrowser runtime compatibility**: stale runtime installs are detected by semantic version and upgraded to the supported `0.5.2` series before automation starts.

## Improvements
- **Lower VPS browser pressure**: low-memory hosts use bounded viewport/DPR fingerprints and skip trackers, media, and non-captcha imagery while preserving challenge resources.
- **Visible long-request progress**: API-key creation emits a five-second heartbeat so slow CodeBuddy responses remain distinguishable from a frozen job.

# v1.0.147 (2026-07-27)

## Fixes
- **Reliable Playground hydration**: persisted chats, drafts, and settings now restore after deterministic hydration, eliminating direct-load React mismatches and failed model-discovery requests.

## Improvements
- **Focused mobile quota controls**: primary filters stay visible, secondary actions move into a readable disclosure, long quota cards surface the three most urgent limits first, and touch targets meet mobile sizing.
- **Adaptive routing and provider navigation**: mobile Routing Map becomes a readable route-status list, while provider status filters and collapsible sections shorten catalog navigation without changing the desktop workflow.
- **Consistent responsive controls**: Endpoint actions, Tailscale styling, dashboard header controls, and provider toggles now share precise geometry and established visual language.

# v1.0.146 (2026-07-27)

## Improvements
- **Calmer provider scanning**: provider cards now use uniform compact geometry, one clear connection-status line, quieter borders, and less repeated authentication metadata while keeping connection controls and provider capabilities intact.
- **Cleaner usage hierarchy**: overview metrics, Routing Map, and Recent Requests use shorter aligned panels, sentence-case labels, clearer provider names, and restrained semantic color instead of decorative accents.
- **Responsive theme polish**: the provider summary is balanced on mobile, icon containers stay precisely centered, secondary actions respect light and dark themes, and provider/usage layouts remain overflow-free across desktop and mobile.

# v1.0.145 (2026-07-27)

## Documentation
- **Complete recent release history**: backfilled the missing v1.0.139-v1.0.144 notes so the dashboard changelog accurately reflects the Codex compatibility, connection-ordering, UI polish, and usage-accounting changes already shipped.

# v1.0.144 (2026-07-27)

## Fixes
- **Accurate streaming usage accounting**: streaming completions with the richer completion callback are now persisted exactly once instead of writing duplicate request, token, and cost metrics. Legacy stream callers without that callback keep their original persistence path.
- **Safe recent-request deduplication**: legacy double-writes are collapsed only when the full timestamp, provider, model, and token counts match. Distinct requests with identical tokens in the same minute are no longer hidden.

## Improvements
- **More informative Recent Requests table**: each row now shows its provider, accessible success/failure status, exact timestamp tooltip, and live SSE connection state. The desktop panel is wider while retaining a no-overflow mobile layout.

# v1.0.143 (2026-07-27)

## Improvements
- **Dashboard visual polish**: refined the mobile header and navigation, desktop sidebar, overview cards, routing map, usage chart, Endpoint page, and Providers page for clearer hierarchy and denser but more readable layouts.
- **Consistent component geometry**: centered Material Symbols inside their icon boxes, replaced the tilted Endpoint glyph, aligned provider health indicators, and normalized provider-card heights and spacing across responsive grids.

# v1.0.142 (2026-07-26)

## Fixes
- **Deterministic provider connection ordering**: explicit priority moves now land at the requested position, ties use stable IDs instead of update timestamps, and create/update responses return the normalized stored priority.
- **Stricter Codex hosted-tool validation**: malformed hosted-tool shapes are rejected before forwarding while supported custom and hosted tools retain the schema Codex expects.

# v1.0.141 (2026-07-26)

## Fixes
- **Codex named hosted-tool rejection**: built-in hosted tools are accepted only when the `name` property is absent, preventing ambiguous payloads from reaching the Codex upstream API.

# v1.0.140 (2026-07-26)

## Fixes
- **Codex hosted-tool schema validation**: only supported hosted-tool types are forwarded, and custom tools must provide a non-empty name.

# v1.0.139 (2026-07-26)

## Fixes
- **Codex CLI tool preservation**: Codex clients are detected before the generic CLI fallback, including Codex originator headers, and valid named custom tools are no longer stripped during normalization.

# v1.0.138 (2026-07-26)

## Security
- **Next.js 16.2.12**: bump `next` (root + gitbook) to clear Dependabot advisories for Middleware bypass, DoS, SSRF, XSS, and related App Router issues below 16.2.6.

# v1.0.137 (2026-07-26)

## Improvements
- **Smarter one-liner install**: `install.sh` / `vps-setup.sh` auto-detect and install missing Node (when possible), curl/ca-certificates, Xvfb, CloakBrowser runtime (not stock Chromium/Camoufox), and start the service — paste-and-enter friendly.

# v1.0.136 (2026-07-26)

## Improvements
- **Lighter Automation runtime cleanup**: removed the unused `playwrightRuntime` helper and full `playwright` package wiring from postinstall/build/standalone. Only CloakBrowser + `playwright-core` peer remain.

# v1.0.135 (2026-07-26)

## Breaking
- **CloakBrowser-only Automation**: stock Playwright Chromium is removed as a bulk-import engine. All providers (Kiro, CodeBuddy, CodeBuddy CN, Antigravity, Qoder, Cloudflare AI) launch headed CloakBrowser. Postinstall warms CloakBrowser + playwright-core peer (no stock Chromium browser download).

# v1.0.134 (2026-07-26)

## Improvements
- **Cloudflare AI Turnstile via CloakBrowser**: Cloudflare Workers AI bulk import defaults to headed CloakBrowser again (auto-install into `~/.zevai/runtime`) so Cloudflare Turnstile / bot checks that block plain Playwright Chromium can pass. (Full Cloak-only for all providers landed in **1.0.135**.)

# v1.0.133 (2026-07-26)

## Improvements
- **CodeBuddy CN per-account Chromium fingerprint**: each bulk-import account now gets a seeded fingerprint (real desktop viewport sizes, deviceScaleFactor, hardwareConcurrency, deviceMemory, and screen metrics) so sticky residential IPs no longer share the same 900×700 + identical navigator.* cluster that Tencent risk scoring can ban after OTP.

# v1.0.128 (2026-07-25)

## Improvements
- **Single Chromium runtime**: removed the obsolete Camoufox and CloakBrowser launchers, runtime installers, engine request fields, and persisted engine state so all supported Automation providers use Playwright Chromium only.
- **Smaller package**: removed the retired Grok CLI and AutoClaw Automation API routes, managers, and tests from the published package.

# v1.0.127 (2026-07-25)

## Fixes
- **Chromium-only Automation**: CodeBuddy CN now uses Chromium exclusively and no longer exposes or defaults to the removed Camoufox browser engine.

# v1.0.126 (2026-07-25)

## Fixes
- **Automation provider menu**: removed Grok CLI and AutoClaw from the Automation dashboard as originally requested, leaving the six supported Automation providers with clearer mode labels and provider descriptions.

# v1.0.125 (2026-07-25)

## Improvements
- **Antigravity Gemini 3.6 Flash**: added Low, Medium, and High reasoning variants to model selection and quota visibility.
- **Accurate Antigravity tiers and resets**: subscription metadata is refreshed even when a project ID is saved, while provider-supplied reset timestamps remain authoritative for free and paid accounts.

## Fixes
- **Automation completion flow**: Done & Refresh now clears completed state, closes the modal, refreshes connections, and no longer restores terminal jobs. Removed a stale browser-engine state setter that crashed the click handler.

# v1.0.124 (2026-07-25)

## Improvements
- **Smaller Automation installation**: npm postinstall now prepares only Playwright Chromium and no longer downloads unused Camoufox or CloakBrowser runtimes, reducing installation time and disk usage.
- **Chromium-only build graph**: Automation loads the Playwright runtime directly so legacy browser hooks and packages are excluded from production bundles.

# v1.0.123 (2026-07-25)

## Improvements
- **Lighter Automation browser runtime**: all Automation providers now use Chromium consistently, with browser-engine selectors removed to prevent unsupported or stale engine choices.
- **Focused Automation menu**: Grok CLI and AutoClaw are hidden from the Automation dashboard while their backend integrations remain available.

## Fixes
- **Authenticated SOCKS5 Automation**: Chromium browser and context proxy paths now use a local HTTP CONNECT bridge for SOCKS5 proxies with credentials, including safe concurrent reuse, credential-isolated caching, fail-closed startup, and cleanup on partial browser/context failures.

# v1.0.120 (2026-07-24)

## Improvements
- **Dashboard UX and accessibility**: improved responsive layouts, loading/error/retry feedback, keyboard and screen-reader semantics, modal focus management, and light/dark consistency across Playground, Endpoint, Console Log, and Terminal workflows.
- **Refined ZevaiRouter identity**: polished the existing Z mark across the dashboard, favicon, PWA icons, and desktop tray assets.

## Security
- **Safe Playground Markdown**: assistant-rendered Markdown is sanitized before insertion into the page.

# v1.0.119 (2026-07-24)

## Security
- **API-key hardening**: stored secrets are masked in dashboard/API responses, trusted server consumers must explicitly request them, and newly created or rotated secrets are shown only once.
- **Per-key policy enforcement**: API keys can restrict allowed models, requests per minute, and daily/monthly budgets. Budget accounting fails closed and concurrent budgeted requests are serialized to prevent limit bypasses.

## Fixes
- **Request lifecycle safety**: client disconnects now cancel upstream provider work, discarded retry bodies are closed, SSE admission slots release on completion/error/cancellation, and combo routing keeps the final error paired with its actual HTTP status.
- **Durable shutdown and sql.js ownership**: signal shutdown flushes pending request details, stops quota timers, and serializes database closure. sql.js now prevents concurrent process ownership and safely reclaims stale PID locks.
- **Provider alerts**: provider-down and quota alerts now fire on the canonical account cooldown transition instead of once per failed request, avoiding notification spam.

## Features
- **Operational probes**: added `/api/health/ready` for database/provider readiness and authenticated `/api/metrics` Prometheus output for traffic, tokens, cost, active work, provider connections, and cache statistics.

# v1.0.118 (2026-07-24)

## Fixes
- **Automation job serialization**: bulk-import providers now reject overlapping active jobs, including interrupted jobs restored from persisted state, with a structured `BULK_IMPORT_ACTIVE` response.

# v1.0.117 (2026-07-24)

## Fixes
- **Streaming and fallback robustness**: SSE parsing now handles arbitrary chunk boundaries, split UTF-8 characters, and final unterminated events. Provider/account fallback uses accurate retry timestamps and immediately fails over on gateway/service failures.
- **Upstream lifecycle**: streaming inactivity timeouts cancel stalled upstream work, token counting uses structured events, and request validation rejects malformed input before provider execution.
- **Dashboard reliability**: CLI-tool status detection now reports installed and running tools consistently.

# v1.0.116 (2026-07-24)

## Security
- **Outbound request hardening**: URL validation blocks private and special-address targets, pins resolved DNS addresses to prevent rebinding, rejects redirects, and enforces response-size limits.

## Fixes
- **Data directory migration safety**: explicit `DATA_DIR` configurations no longer trigger ambiguous or unsafe automatic migration behavior.

# v1.0.115 (2026-07-23)

## Chores
- **Release flow**: added a safe ordered release command so verification, packaging, version synchronization, commit, push, and publish happen in a predictable sequence.

# v1.0.114 (2026-07-23)

## Fixes
- **Grok automation cancellation cleanup**: cancelling an account during manual assistance now force-closes its independently owned browser before clearing the session, preventing orphaned browser processes when graceful shutdown hangs.

# v1.0.113 (2026-07-23)

## Fixes
- **Full-code audit — security, durability, cancellation, and streaming fixes**: closes verified auth bypasses and credential leaks, hardens OIDC against SSRF and DNS rebinding, isolates terminal sessions per owner, makes SQLite backups/imports and sql.js writes durable and transactional, stops retries and MITM requests after cancellation, and rejects malformed or truncated SSE responses.

# v1.0.112 (2026-07-21)

## Features
- **CodeBuddy CN bulk import — manual proxy URL**: the automation previously only accepted proxies from DB proxy pools (`proxyPoolMode` + `proxyPoolId`). The register modal now has a "Manual Proxy URL" field — paste any `http(s)://` or `socks4/5://` proxy (e.g. a sticky residential URL you haven't added to a pool) and it takes precedence over pool selection (dropdown auto-disables). The manager validates the scheme, marks the job `proxyPoolMode: "manual"`, and every account in the job runs through that proxy.

# v1.0.111 (2026-07-21)

## Fixes
- **CodeBuddy CN bulk import — SPA "did not boot" + API key 401** (re-release): v1.0.110 was published before these changes were committed, so the live build never contained them. This release ships them. (1) Tencent's privacy-consent dialog (a `同意` button) gates the login UI depending on the egress IP — the automation now waits up to 6s for the consent button and dismisses it (logs `cn_consent_dismissed`) before the normal SPA-ready wait, instead of timing out with `html=2670`. (2) API key creation now retries up to 3 rounds on 401/403 (openresty edge rejecting half-synced Keycloak cookies), nudging the OIDC re-handoff and waiting for a strong Keycloak session with 8s/16s/24s backoff.

# v1.0.110 (2026-07-21)

## Fixes
- **CLI Tools: OpenCode page crash ("This page couldn't load")**: `OpenCodeToolCard` line 72 had a broken optional chain — `status?.config?.agent?.explorer?.model?.startsWith("zevai/") || status.config?.agent...` — when `status` was `null` (tool not installed), the second operand `status.config` threw `TypeError: Cannot read properties of null (reading 'config')` during render, crashing the entire page. Fixed by extracting `explorerModel` with a full optional chain and using it for both the condition and the value. Also added `isOpen` guard to `ModelSelectModal.groupedModels` useMemo to skip heavy per-provider computation when the modal is closed (prevents hydration lag with many connections). Verified with headless-Chrome repro: page renders clean, zero pageerror.
- **CodeBuddy CN bulk import — SPA "did not boot" + API key 401**: two compounding fixes in the phone-automation flow. (1) Tencent's privacy-consent dialog (a `同意` button) gates the login UI depending on the egress IP — the automation waited for the SPA to be "ready" while the consent modal blocked it, so it timed out with `html=2670`. The flow now waits up to 6s for the consent button, dismisses it (logs `cn_consent_dismissed`), then proceeds with the normal SPA-ready wait. (2) When API key creation returned 401/403 (openresty edge rejecting half-synced Keycloak cookies, common on slow proxies), the flow now retries up to 3 rounds — nudging the OIDC re-handoff and waiting for a strong Keycloak session with 8s/16s/24s backoff — instead of failing on the first attempt. Error messages now surface the edge-proxy-blocked case explicitly.

# v1.0.109 (2026-07-21)

## Fixes
- **`zevai update` OOM on small VPS (≤2GB)**: service-manager detection now runs **before** install, and supervised non-root setups (cron watchdog / pm2) stop the old server first — freeing ~600MB so `npm install` completes instead of getting OOM-killed (previously exit 137 with an empty output). Root+systemd and desktop/tray are unchanged. Verified live on a 2GB cron VPS: install completed in 21s after the pre-stop, watchdog relaunched the new build, version consistent.

# v1.0.108 (2026-07-21)

## Fixes
- **Antigravity: stop re-picking quota-dead accounts** — three compounding bugs caused ~30s stalls then a 429 whenever the router picked an account with exhausted individual quota, even with 100+ healthy accounts idle:
  1. `parseRetryFromErrorMessage` only matched `"reset after XhYmZs"` — Google actually sends `"Resets in 158h12m52s"`, so `retryMs` was null and the executor ran its full 3x exponential retry loop (twice) against an account that had stated a 6-day recovery.
  2. `parseError` never extracted the reset time from `google.rpc` `ErrorInfo.quotaResetTimeStamp` / `RetryInfo.retryDelay`, so the auth layer fell back to a generic short backoff.
  3. `MAX_RATE_LIMIT_COOLDOWN_MS` capped provider-reported locks at 30min, so 6-day exhaustions re-picked the dead account every half hour.
  
  Now: the parser matches all Google phrasings, the executor extracts `resetsAtMs` from the RPC details (account locks until the **real** reset, same as Codex), futile retries on long quota errors are skipped in favor of immediate failover, and the cooldown cap is 7 days (it only applies to provider-reported timestamps, never guessed backoffs). Includes 10 regression tests built from a production 429 body.

# v1.0.107 (2026-07-20)

## Fixes
- **Full-code audit — 6 verified bugs fixed** (multi-zone static scan + adversarial verification; every finding traced to a concrete failure path, guesses discarded):
  - **Usage recent-logs always empty**: `getRecentLogs` called the async `getAdapter()` without `await`, so `db.all()` threw on a Promise and the try/catch silently returned `[]`. Both `/api/usage/logs` and `/api/usage/request-logs` now return rows (verified E2E).
  - **Cloudflare Tunnel dies silently with no auto-recovery**: `killCloudflared` set `intentionalKill = true` even when no live child existed (fresh start / dead stale PID). The flag leaked across the respawn, so the next child's unexpected exit was swallowed and the watchdog respawn never fired. Flag is now armed only when a child/PID was actually killed (reproduced deterministically).
  - **MITM sudo password corruption (non-ASCII)**: `decryptPassword` concatenated a `decipher.update()` Buffer with a `final("utf8")` string, mangling multi-byte UTF-8 at the chunk boundary. Now decodes once via `Buffer.concat`.
  - **Model alias direction inverted in `/api/models`**: both the GET reader and PUT writer treated the KV map as `{model: alias}` when it's actually `{alias: "provider/model"}` (confirmed against the live DB). Fixed both directions.
  - **Kiro MITM dropped reasoning**: `extractThinking` returned only the first `<think>` block per chunk, silently losing every block after the first. Now merges all blocks.
  - **OpenCode settings showed `zevai/x` instead of `x`**: `activeModel` stripped a `^zevairouter/` prefix that is never written (the actual prefix is `zevai/`), so the replace was a no-op.

# v1.0.106 (2026-07-20)

## Fixes
- **Usage page crash ("This page couldn't load")**: the v1.0.105 lint refactor renamed the `fitOpts` object to a module-level `FIT_OPTS` constant in `ProviderTopology.js` but missed the `fitViewOptions={fitOpts}` JSX prop, throwing `ReferenceError: fitOpts is not defined` on the usage dashboard. Fixed the remaining reference. Verified with a headless-browser repro of the crash.

# v1.0.105 (2026-07-20)

## Security
- **Zero `npm audit` vulnerabilities**: force `dompurify@^3.4.12` (monaco-editor@0.55.1 pinned vulnerable 3.2.7 — 16 mutation-XSS advisories, all fixed in 3.4.x) and `postcss@^8.5.10`→8.5.20 (next nested 8.4.31 had the unescaped `</style>` XSS) via `overrides`. Both are transitive-only deps we don't call directly; build verified clean. Remove the overrides once monaco ships a stable with the fix (currently only in 0.56.0-dev) and next bundles postcss ≥8.5.10.

## Fixes
- **Real bugs from a full ESLint pass** (223 → 0 messages):
  - OAuthModal stale closure: `exchangeTokens` useCallback was missing `oauthMeta` dep, so token exchange could send a stale/absent `meta`.
  - Providers page: an effect reset a user-customized `baseUrl` back to the default on every `apiType` change — now bails out when the URL was customized.
  - `Date.now()` called during render (provider cooldown) moved into state; ProviderIcon prop-sync effect replaced with the render-time prev-prop comparison pattern; basic-chat empty-messages array stabilized (was churning the scroll effect every render).
  - `import/no-anonymous-default-export` across 23 provider handler/util modules now use named exports.

## Chores
- **React Compiler strict-mode pass**: triaged all `set-state-in-effect`, `immutability`, `purity`, `refs`, and `exhaustive-deps` reports. Genuine anti-patterns refactored (above); intentional patterns (sync-from-props hybrids, fetch-on-mount, mount-init from localStorage/window, pagination resets, TDZ false-positives on deferred fetch helpers) carry per-line justified `eslint-disable` comments explaining the pattern. No behavior changes; 88 files touched, `node --check` + full production build pass.

# v1.0.104 (2026-07-20)

## Fixes
- **CLI build hang / 100% CPU on publish**: stale `cli/app` and `.next/standalone` from previous builds were being traced into new standalone output, producing recursive `cli/app/cli/app/...` nesting (package grew 88M→155M, `npm pack` hung for 20+ min). `build-cli.js` now cleans both before every build. Package back to ~82M, publish in seconds.
- **Changelog modal 404**: repo is private so `raw.githubusercontent.com` 404s. Changelog is now served from the bundled `CHANGELOG.md` via `/api/changelog` (works offline), with GitHub raw as fallback only.

# v1.0.103 (2026-07-20)

## Features
- **Lowest-latency routing**: new `lowest-latency` account selection strategy. Router tracks per-connection latency (rolling 5-min window, min 2 samples) and picks the fastest healthy account; unknown-latency accounts rank after known ones.
- **Response cache**: opt-out exact-match in-memory LRU (500 entries, 10-min TTL) keyed by SHA-256 of canonical request JSON. Skips streaming, tool calls, and `x-zevai-no-cache` requests. Cached responses return `X-ZevAI-Cache: HIT`. Stats/clear at `GET|DELETE /api/cache/stats`; toggle in Profile.
- **Per-key budget limits**: set Daily/Monthly spend budgets per API key (Endpoint page). Requests over budget are rejected with HTTP 402 before hitting providers. Fail-open on usage-store errors.
- **Retry with exponential backoff**: failed upstream requests (408/429/5xx, network errors — never AbortError) retry up to 2× with 800ms base backoff, configurable per executor.
- **Webhook alerts**: Discord (embeds), Telegram (Bot API), and generic JSON webhooks for provider-down, quota-exhausted, and error-spike events. Per-key throttled, fire-and-forget with 8s timeout. Configure in Profile.

# v1.0.102 (2026-07-20)

## Features
- **Cached tokens in Usage dashboard**: new "Cached Tokens" overview card (with cache hit-rate subtitle) and a "Cached" column in the tokens table. Tracks OpenAI `cached_tokens` / `prompt_tokens_details.cached_tokens` and Anthropic `cache_read_input_tokens` / `cache_creation_input_tokens`, aggregated into daily summaries and per-provider stats.

## Fixes
- **`zevai update` across environments**: cron-watchdog (non-root) installs now kill old processes via a pgrep loop that excludes the CLI's own PID (previously `pkill -f` matched the SSH command string and killed the session). pm2 detection uses strict `^zevai(router)?$` name matching on parsed `pm2 jlist` (was substring-matching unrelated processes like `zevadlmm` on macOS); removed dangerous `pm2 restart all` fallback. Fallback spawn now frees port 1997 first.
- **Cached token fields dropped**: usage normalization was silently discarding `cache_read_input_tokens` etc. before storage — cache stats would always show 0. Cache fields are now preserved end-to-end, and request latency (TTFT + total) is stored in usage meta for the latency router.

# v1.0.90 (2026-07-19)

## Fixes
- **Cloudflare bulk no fixed sleeps**: harvest loop was `wait(1200)` every tick; now wait-for-dashboard URL + short error backoff only. Google path treats Cloudflare like Grok (fast bulk timings).

# v1.0.89 (2026-07-19)

## Features
- **Cloudflare Workers AI bulk automation**: Automation → Cloudflare Workers AI (and **Open Automation** on provider page). Paste `email:password` / `email|password` → Google login on dash.cloudflare.com → create Workers AI API token → save `cloudflare-ai` connection (`apiKey` + `accountId`). Same bulk job UI as Kiro/AG (workers, proxy pool, manual assist).

# v1.0.88 (2026-07-19)

## Fixes
- **Grok CLI quota false 0%**: billing API returns `onDemandCap: 0` when on-demand spend is *disabled*, not exhausted. Parser used to invent On-demand used=1/total=1 (red 0%) while chat still worked. Now skip zero caps; show **Included** (unlimited/100%) when `hasGrokCodeAccess` / unified billing. Unit + live re-fetch verified.

# v1.0.87 (2026-07-19)

## Fixes
- **Provider detail "Open Automation"**: only Kiro/CodeBuddy showed the button under connections pagination. Now all bulk automation providers (Kiro, CodeBuddy, CodeBuddy CN, Qoder, Antigravity, AutoClaw, Grok CLI) get **Open Automation** → `/dashboard/automation?provider=…`. Dual-auth providers keep OAuth/API key alongside.

# v1.0.86 (2026-07-19)

## Fixes
- **Grok bulk `i.split is not a function`**: after device-code Continue, code called `.split()` on `GOOGLE_LOGIN_BUTTON_SELECTORS` (a string array). Use `.slice().join()` instead. Covered by unit regression + smoke.

# v1.0.85 (2026-07-19)

## Fixes
- **Grok/Google bulk no more blind sleeps**: replace multi-second `waitForTimeout` with event-driven waits (URL change, email/password field, Login with Google, success poll). Token poll starts at 800ms. Fast networks no longer sit idle 1–2s after every click.

# v1.0.84 (2026-07-19)

## Features
- **Grok CLI bulk Google OAuth (default)**: paste `email:password` / `email|password` (Gmail/GSuite) → device code → xAI **Continue** (user code) → **Login with Google** → authorize → save connection. Prefer this over tempmail+Turnstile. Prefixes: `google:` / `gmail:` (same), `email-login:` (legacy xAI email+OTP), `auto` / `auto:N` / bare `N` (tempmail register). Faster fill, device-code confirm, no credential typing on provider shells.

## Fixes
- **xAI OTP**: extract SpaceXAI / confirmation-code subjects; tempmail direct fetch improvements for Grok email path.

# v1.0.83 (2026-07-19)

## Fixes
- **Interactive `zevai` Killed while systemd already running**: bare `zevai` used to kill the healthy service and spawn a second next-server; on small VPS that OOM-kills the CLI. Now if `:1997/api/health` is OK, **attach** (print URL / open dashboard / menu) instead of restart. Use `zevai --force-restart` (stops systemd first) when you really want a new process.

# v1.0.82 (2026-07-19)

## Fixes
- **VPS/CLI "Killed" after install**: systemd unit used `MemoryMax=1400M` while the server spawned with `--max-old-space-size=6144` (6GB), so cgroup/kernel OOM-killed the process immediately. Default heap is now **1536MB** (`ZEVAI_MAX_OLD_SPACE_SIZE` to override); install.sh unit uses `MemoryMax=2G` + matching env. Public install gist updated.

# v1.0.81 (2026-07-17)

## Fixes
- **Antigravity bulk CAPTCHA / Google block**: AG bulk launcher used **headless Chromium by default** (Kiro was already headed). Google OAuth rejects headless → CAPTCHA / “browser may not be secure”. Now default **headed** (Xvfb on Linux), same as Kiro. Override: `ZEVAI_ANTIGRAVITY_HEADLESS=1`.

# v1.0.80 (2026-07-17)

## Fixes
- **Kiro bulk Google CAPTCHA regression**: stop aborting Google tracker domains (reCAPTCHA/login beacons); fix Chromium stealth so WebGL/UA match OS (Linux VPS no longer spoofs Mac Intel Iris). Clearer CAPTCHA `needs_manual` message. High concurrency alone was not the issue — fingerprint mismatch was.

# v1.0.79 (2026-07-17)

## Features
- **Install auto-restart**: `install.sh` / `install.ps1` (and public gist) stop the old `zevairouter` process after upgrade and relaunch tray/server (or systemd on Linux root), then health-check `:1997`. `zevai --fix-install` also relaunches detached. Skip with `ZEVAI_SKIP_RESTART=1`.

# v1.0.78 (2026-07-17)

## Features
- **Kiro client fingerprint bump**: present current IDE/CLI versions to Kiro APIs — `KiroIDE-1.0.138`, `kiro-cli/2.12.2` (token refresh, ListAvailableModels UA, generate headers, usage GET). Shared constants in `kiroConstants.js`.

# v1.0.77 (2026-07-17)

## Fixes
- **Antigravity quota UI spam**: revert catalog/quota list to the stable **9 models**. Extra cloudcode ids (`gemini-2.5-flash-*`, `gemini-3.1-flash-lite/image`) map to the same display name / pool and duplicated rows (e.g. multiple "Gemini 3.1 Flash Lite"). Fingerprint bump from 1.0.76 kept.

# v1.0.76 (2026-07-17)

## Features
- **Antigravity fingerprint**: desktop UA bumped to Antigravity/1.125.0 (Electron 39.2.7); MITM IDE version 1.28.0. (Extra model catalog entries reverted in 1.0.77 — quota UI duplicates.)

# v1.0.75 (2026-07-17)

## Fixes
- **Antigravity bulk automation crash/hang**: OAuth `postExchange` used a fragile relative dynamic import of `open-sse` (can fail under Next webpack) and could stall bulk on project resolve. Import via `open-sse/services/projectId.js`, 20s resolve timeout, bulk save still bootstraps projectId without hard-fail.

# v1.0.74 (2026-07-17)

## Fixes
- **Antigravity GSuite/Workspace models + bulk**: bulk/OAuth left `projectId` empty for DASHER accounts, then chat invented random project ids → HTTP 403. Now resolve free-tier managed project when available; GSuite bulk saves top-level `projectId` via peer/bootstrap managed Cloud Code id (no GCP console required); chat reuses peer project before generating; stop treating empty GSuite project as hard unavailable.

# v1.0.73 (2026-07-17)

## Features
- **Cross-device install auto-detect**: `install.sh` (macOS/Linux) + `install.ps1` (Windows) pick the active Node, install with ENOTEMPTY recovery, and on Linux write systemd with absolute Node+zevai paths (no nvm/`/usr` desync). CLI: `zevai --doctor`, `zevai --fix-install`, in-app update uses the same safe installer.

# v1.0.72 (2026-07-17)

## Fixes
- **Kiro bulk Google OAuth (`connection_saved`)**: after password Google parks on empty SetSID while network completes consent → Cognito idpresponse → `kiro://`. Capture callback via CDP Network + page/context listeners (custom-protocol Location never becomes a page nav). Password/email resubmit cooldown; tracker-only `page.route` (no `**/*` continue — that broke the OAuth chain). No aggressive force-goto of idpresponse/consent.

# v1.0.70 (2026-07-17)

## Fixes
- **Kiro needs_manual root cause**: Google rejects **headless Chromium** after email submit (`/v3/signin/rejected` — "This browser or app may not be secure"). Default Kiro bulk now launches **headed Chromium** (Xvfb on Linux). Fail-fast on rejected/not-secure pages instead of 90s of `waiting_for_next_screen` then opaque needs_manual. Richer stuck-state logs (url/body).

# v1.0.69 (2026-07-17)

## Fixes
- **Kiro Cancel stuck on needs_manual**: Cancel only closed the browser and left `needs_manual` accounts waiting on a dead callback (UI never left "running"). Now Cancel immediately finalizes queued/running/needs_manual accounts, closes per-account contexts, force-kills the browser, and marks the job cancelled. Callback monitor rejects on page/context close so followups do not hang 15 minutes.

# v1.0.68 (2026-07-17)

## Fixes
- **Kiro bulk mass-fail on VPS**: Playwright was present under `~/.zevai/runtime` but webpack-bundled `require("playwright")` still threw → every account failed with "playwright installed but cannot be required". Resolve via `createRequire` / `__non_webpack_require__` (same pattern as Camoufox). Prefer runtime module on Chromium launch; never force Google Chrome channel (`/opt/google/chrome`).

# v1.0.67 (2026-07-16)

## Fixes
- **Dashboard false “update available” after npm upgrade**: `/api/version` now reads the installed package version from disk at request time (not only build-time), forces `Cache-Control: no-store`, and clears the sidebar banner when `hasUpdate` is false. Fixes CLI showing 1.0.x while the UI still nags to update after `npm i -g zevairouter@latest` + restart.

# v1.0.66 (2026-07-16)

## Fixes
- **CodeBuddy CN clearer form-load errors**: instead of opaque `proxy/SPA`, report whether it was empty proxy page, nav timeout, SPA timeout, or missing phone iframe — plus a short fix tip (CN proxy / concurrency 1 / 5sim not charged yet).

# v1.0.65 (2026-07-16)

## Fixes
- **Camoufox binary auto-sync (Mac + Linux/Ubuntu + Windows)**: on first use, if the cached browser is missing/stale or `camoufox-js` was upgraded, Zevai runs `camoufox-js fetch` automatically (no manual step). Stamp file tracks package/policy so users do not keep a broken `beta.24` cache forever.
- **Fingerprint config sanitization**: strip unsupported keys (`audio:seed` / `audio:*`) from `CAMOU_CONFIG` before launch; on `Unknown property … in config`, strip that key and retry; if still broken, force-refresh the binary once and relaunch.
- **Offline-safe**: if fetch fails but an old binary exists, launch still proceeds with sanitization instead of hard-failing.

# v1.0.64 (2026-07-16)

## Fixes
- **CodeBuddy CN cancel left Camoufox running**: CN `cancelJob` only aborted 5sim polls and never closed the browser — stuck nav pinned CPU until reboot. Now force-closes browser (graceful close raced with process SIGKILL).
- **Hard account timeout**: per-account wall-clock (~12 min, `ZEVAI_CN_ACCOUNT_TIMEOUT_MS`) force-kills browser if Playwright timeouts do not fire.
- **Low-mem VPS**: CN concurrency hard-capped at 1 when host RAM &lt; 3GB; default concurrency is 1.
- **Faster fail on dead nav**: 2 attempts, 30s goto / 25s SPA, cancel checks between steps.
- **Country dropdown hang**: selectCountry no longer scans 200+ Keycloak options (was ~80s+ on retry); uses `:has-text` + 10s budget.
- **账号访问受限**: fail faster with clear “use residential CN proxy” message instead of thrashing 3 full re-enters.

# v1.0.63 (2026-07-16)

## Fixes
- **CodeBuddy CN / Camoufox on VPS**: auto-start Xvfb for headed Camoufox/Chromium (not only CloakBrowser).
- **Camoufox newContext**: always use `viewport: null` for firefox so Playwright does not send `isMobile` (fixes headed bulk crash).

# v1.0.62 (2026-07-15)

## Fixes
- **CloakBrowser geoip**: auto-install `mmdb-lib` into `~/.zevai/runtime` with cloakbrowser (required for `geoip: true` proxy timezone/locale matching). No manual `npm install mmdb-lib` needed.

# v1.0.61 (2026-07-15)

## Fixes
- **Grok bulk ignored proxy selection**: API did not forward `proxyPoolMode` / `proxyPoolId` from the Automation UI, so traffic still left the VPS IP. Now proxies are applied; CloakBrowser launches with `proxy` + `geoip: true` (timezone/locale match) and per-account browsers when pool URLs differ.

# v1.0.60 (2026-07-15)

## Fixes
- **Grok bulk device authorize**: more aggressive Allow/Authorize UI loop (full poll window), re-login on device page, Turnstile on consent, better logging. Verified end-to-end: tempmail signup → OTP → Turnstile → device OAuth → connection saved.

# v1.0.59 (2026-07-15)

## Fixes
- **Grok bulk on macOS**: headed CloakBrowser no longer blocked when `$DISPLAY` is empty (common for tray/daemon). Desktop OS (darwin/win32) always treated as having a UI; Xvfb only on Linux VPS.

# v1.0.58 (2026-07-15)

## Fixes
- **Grok/CloakBrowser on headless VPS**: auto-start **Xvfb** when headed browser is required but `$DISPLAY` is missing. Clear error if `xvfb` is not installed (`apt-get install -y xvfb`). VPS one-click setup now installs `xvfb` when missing.

# v1.0.57 (2026-07-15)

## Changes
- **Full-feature postinstall warm-up**: after 
added 30 packages, removed 89 packages, and changed 242 packages in 12s

88 packages are looking for funding
  run `npm fund` for details, postinstall quietly installs SQLite, Playwright/Chromium, Camoufox, CloakBrowser, and node-pty into `~/.zevai/runtime` so one install command prepares all features — without re-adding heavy packages as optionalDependencies (keeps install free of scary deprecated warnings). Escape hatch: `ZEVAI_MINIMAL_POSTINSTALL=1` for light VPS/CI.

# v1.0.56 (2026-07-15)

## Changes
- **Cleaner global install**: drop heavy optional packages (`better-sqlite3`, `camoufox-js`, `cloakbrowser`, `node-pty`, `playwright`) from the published package so `npm i -g zevairouter` no longer prints scary `deprecated` warnings from transitive deps. Those packages still install on demand into `~/.zevai/runtime`. Nested npm installs use `--loglevel=error` for quieter postinstall.

# v1.0.55 (2026-07-15)

## Security
- **Terminal password reset is CLI-only**: removed browser reset API/UI. Forgot password → on the host: `zevai` → Settings → **Clear Terminal Password**, then set a new one in the Terminal page.

# v1.0.54 (2026-07-15)

## Fixes
- **Terminal first-run**: clearer setup vs unlock; **Forgot password** resets terminal password using dashboard password (so a leftover test hash is recoverable).

# v1.0.53 (2026-07-15)

## Changes
- **Terminal over tunnel**: remove localhost-only gate. Protection is dashboard auth + secondary terminal password (usable via tunnel when dashboard access is allowed).

# v1.0.52 (2026-07-15)

## Features
- **Terminal second password**: web shell requires a password different from the dashboard login (bcrypt, ~4h unlock cookie). First open forces setup; Lock button re-locks. Shell APIs return 423 until unlocked.

# v1.0.51 (2026-07-15)

## Fixes
- **CloakBrowser lazy install**: Grok bulk toast `Failed to install cloakbrowser … is not iterable` — `cloakbrowserRuntime` called `runNpmInstall` with the wrong argument shape (array first). Matches camoufox/playwright install path; package remains optional and installs into `~/.zevai/runtime` on first use.

# v1.0.50 (2026-07-15)

## Changes
- **Web terminal**: localhost-only shell in the dashboard (xterm + Python PTY bridge).
- **Playground scale**: static models first, capped live model fetches (no hang on 800+ connections); model search; temperature + system prompt.
- **Providers UX**: faster stats with 800+ connections, total/active banner, connection search on provider detail.
- **Sidebar**: Core / Advanced (collapsed by default) / System grouping.
- **Cleanup**: removed stale HTML redesign previews.

# v1.0.49 (2026-07-14)

## Changes
- **Remove Grok automation access key**: bulk register/login is open again for any logged-in dashboard user (same as before the key gate).

# v1.0.48 (2026-07-14)

## Security
- **Grok automation access key**: *(reverted in 1.0.49)* temporary shared-secret gate for Grok bulk APIs.

# v1.0.47 (2026-07-14)

## Fixes
- **Grok CLI bulk signup names**: use a random first/last name per account instead of hardcoding "Zevai Bulk".

# v1.0.46 (2026-07-14)

## Features
- **Grok CLI tempmail + CloakBrowser bulk**: Automation → Grok CLI can register accounts via `tempmail.zevai.web.id` (`@zevai.web.id`), solve Cloudflare Turnstile with **CloakBrowser** (headed + humanize), complete xAI email signup (OTP poll), then authorize Grok Build device code and save the connection. Input: `auto` / `auto:5` / `email:password`. New bulk engine option `cloakbrowser` (lazy install).

# v1.0.45 (2026-07-14)

## Features
- **Grok CLI bulk login**: Automation tab can bulk-login Grok CLI / Grok Build accounts via xAI device-code flow (Continue → Login with Google → GSuite credentials), with cookie dismiss, poll loop, and manual-assist fallback. Prefer **Camoufox** — headless Chromium is often rejected by Google.

# v1.0.44 (2026-07-14)

## Features
- **Quota Tracker expansion**: Cline, ClinePass, Kimchi, xAI, and Cursor now appear with usage/health probes (credits when the provider returns them; otherwise connected/session status).
- **Cline live models**: provider models API fetches the live Cline catalog when a connection is available.

# v1.0.43 (2026-07-14)

## Changes
- **Name cleanup**: MITM default key is now `sk_zevai`, UI/docs/i18n use ZevaiRouter only, and leftover upstream product-name strings are removed from the tree. Legacy tool configs and data dirs still migrate/read for compatibility.

# v1.0.42 (2026-07-14)

## Fixes
- **Quota Tracker**: include Grok CLI (and other usage-capable providers like qwen/iflow) in `USAGE_SUPPORTED_PROVIDERS` so connections show up beyond CodeBuddy/Kiro; improve Grok Build quota bar parsing.

# v1.0.41 (2026-07-14)

## Fixes
- **Endpoint Token Saver UI**: remove duplicate RTK/Caveman/Ponytail controls from Endpoint; settings live only on `/dashboard/token-saver` (link card remains for navigation).

# v1.0.40 (2026-07-14)

Wave-3 ports from upstream zevairouter: live catalogs + Headroom/PXPIPE token savers.

## Features
- **Live model catalogs**: ClinePass and GitHub Copilot fetch account-aware model lists (with Copilot token refresh) instead of lagging static lists.
- **Headroom**: optional external compress proxy (`headroom-ai`) for Claude/OpenAI/Responses/Kiro bodies; fail-open; dashboard Token Saver controls + start/stop API.
- **PXPIPE**: optional Claude-context image compression via `pxpipe-proxy` library install; settings + install/start/status APIs; wired into chat pipeline after Headroom.
- **Token Saver page**: new `/dashboard/token-saver` (sidebar) for RTK, Caveman, Ponytail, Headroom, and PXPIPE management.

# v1.0.39 (2026-07-14)

## Fixes
- **Grok CLI executor**: port missing `resolveSessionId` from session manager (build warned import was undefined; multi-turn session headers now resolve correctly).

# v1.0.38 (2026-07-14)

Wave-2 ports from upstream zevairouter: new OAuth/API providers + no-auth proxy rotation.

## Features
- **Kimchi (`kimchi`)**: browser-token OAuth gateway (`llm.kimchi.dev`) with specialized executor, live model catalog, and token paste in OAuth modal.
- **Grok CLI / Grok Build (`grok-cli` / `gcli`)**: device-code OAuth to `cli-chat-proxy.grok.com` (Responses API), dedicated executor, usage/billing quotas, and xAI token refresh.
- **ClinePass (`clinepass`)**: OAuth + API-key dual auth with ClinePass model catalog (shares Cline auth endpoints).
- **Perplexity Agent (`pa`)**: API-key multi-model Responses gateway (`api.perplexity.ai/v1/responses`).
- **No-auth proxy rotation**: round-robin / random strategies across active proxy pools (in-memory), with UI on the no-auth provider card.

# v1.0.37 (2026-07-14)

Wave-1 ports from upstream zevairouter + CodeBuddy CN polish.

## Features
- **MiMo Code Free (`mimo-free` / `mmf`)**: no-auth Xiaomi free endpoint with bootstrap JWT + anti-abuse marker (executor).
- **Venice AI** and **Featherless**: OpenAI-compatible API-key providers with seed model catalogs + passthrough.
- **Thinking level picker**: re-enabled on provider page; model chips copy as `alias/model(level)`; router strips suffix and applies `reasoning_effort`.

## Fixes
- **CodeBuddy CN stream**: strip empty `tool_calls: []` deltas that break AI SDK reasoning tracking.
- **CodeBuddy CN quota labels**: monthly refill vs one-shot gifts shown as **Monthly Credits** / **Bonus Credits** (all gift packs summed into one row).
- **CodeBuddy CN executor**: force stream + only send `reasoning_summary` when client requests reasoning.

# v1.0.36 (2026-07-14)

CodeBuddy CN phone bulk registration (5sim + Camoufox) + quota fix.

## Features
- **CodeBuddy CN phone bulk import**: dashboard modal + API to register accounts with 5sim virtual numbers (Hong Kong default), Camoufox headed browser, China proxy, SMS OTP, and auto API-key capture.
- **5sim settings**: store `fiveSimApiKey` in dashboard settings for automation.
- **Live preview + single-order safety**: one 5sim buy per account (no prefix re-order loop, no auto fallback to expensive `other` product); order only after the login form is ready; SMS poll timer starts after send-code click.

## Fixes
- **CodeBuddy CN quota "Usage not available"**: bulk-import saved `authType: "api-key"` but quota eligibility only accepted `"apikey"`. Normalized auth types and save path so CN connections show Monthly/Activity credits like other providers.
- **False SMS timeout after slow proxy nav**: 90s OTP window no longer starts at number purchase time (navigation could burn the whole window before "获取验证码").
- **Incomplete Keycloak session / API key capture**: longer OIDC handoff, functional console probes instead of hard-requiring only `KEYCLOAK_IDENTITY`, and needs_manual assist without re-ordering numbers.

# v1.0.35 (2026-07-06)

Ponytail token saver + proxy fix for Node 22.

## Features
- **Ponytail (lazy code style)**: new toggle in the Token Saver section alongside RTK and Caveman. Injects a "lazy senior dev" system prompt that enforces a YAGNI ladder — stdlib first, shortest diff, minimal code. Three levels: Lite (suggest lazier alternative), Full (enforce the ladder), Ultra (YAGNI extremist). Based on [ponytail](https://github.com/DietrichGebert/ponytail).

## Fixes
- **Proxy always failing on Node 22 (`fetch failed`)**: `globalThis.fetch` (Node 22's built-in undici ~6.x) is incompatible with `ProxyAgent` from the package's undici 8.7.0 — the dispatcher interface changed between versions, causing `invalid onRequestStart method` on every proxied request. All proxied requests now use `fetch` from the same undici package as `ProxyAgent`, so the dispatcher version always matches. Direct (non-proxied) requests still use the faster built-in fetch.

# v1.0.34 (2026-07-05)

Fix Antigravity automation broken since v1.0.30 stealth update — password field was being filled with the email address.

## Fixes
- **Password field filled with email**: after submitting the email, the polling loop would re-detect the transitioning email input before the password page fully loaded. With the v1.0.30 human-like typing delay (~12s per field), keystrokes typed into the disappearing email field landed in the password input instead. Fixed by checking the password field before the email field in the polling loop and adding a transition wait after the initial email submission.
- **User-Agent OS mismatch**: the stealth wrapper hardcoded a macOS User-Agent (`Macintosh; Intel Mac OS X`) regardless of the actual OS. On the Linux VPS, this mismatch between the UA string and `navigator.platform` could trigger Google's bot detection. Now auto-detects the OS and uses the matching platform string (Linux/macOS/Windows).

# v1.0.33 (2026-07-04)

Fix bulk delete button UX — buttons now follow standard styling and only appear when connections are selected.

## Fixes
- **Delete GSuite / Delete Gmail buttons** only appear after checking connection checkboxes (same behavior as Delete Selected). Previously they were always visible, breaking the selection-first workflow.
- **Button styling** now matches the default `Button` component (`variant="secondary"`) instead of custom orange/rose colors that looked out of place.

# v1.0.32 (2026-07-04)

Bulk delete by email domain + full quota aggregate + CodeBuddy API key support.

## Features
- **Bulk delete by email type**: new Delete GSuite and Delete Gmail buttons on the provider detail page. GSuite deletes all non-Gmail accounts (`@domain.com`), Gmail deletes all `@gmail.com` accounts. Useful for cleaning up large account pools by domain type.
- **CodeBuddy manual API key**: the CodeBuddy (non-CN) provider now supports adding connections via API key in addition to OAuth. Go to your [CodeBuddy profile](https://www.codebuddy.ai/profile) to grab your key.

## Fixes
- **Quota aggregate now reads ALL accounts**: the bulk usage view was only aggregating quotas from the ~20 connections visible on the current page. It now reads from the server-side quota cache (populated by the background sweep), so all 100+ accounts are counted in the totals.

# v1.0.31 (2026-07-04)

Server-side quota aggregate endpoint.

## Fixes
- **New `/api/usage/aggregate` endpoint**: reads all cached quota snapshots from SQLite instead of relying on client-side page data. Returns aggregated used/total across every active connection for the provider.

# v1.0.30 (2026-07-04)

Stealth Chromium for Antigravity bulk import.

## Fixes
- **Antigravity bulk import no longer gets blocked by Google bot detection.** The automation browser now launches with stealth flags (disable `AutomationControlled`, remove `webdriver` navigator property, spoof plugins/languages/webGL, realistic viewport). Previously Google detected the headless Chromium and blocked the login flow.

# v1.0.29 (2026-07-01)

Real fix: runtime optional packages no longer pruned (Camoufox stays installed).

## Fixes
- **Camoufox (and other lazy runtime packages) now persist across restarts.** Root cause: npm v11 prunes any package not listed in the runtime `package.json` on every `npm install`, so `--no-save` (from 1.0.28) actually made each install wipe the others — installing systray2/better-sqlite3 on startup deleted camoufox-js. Runtime installs now use `--save`, recording each optional package as a real dependency so npm keeps them. Verified live: installing systray2 after camoufox no longer removes camoufox.

# v1.0.28 (2026-07-01)

Fix Camoufox/optional runtime packages vanishing on restart.

## Fixes
- **Lazily-installed runtime packages no longer prune each other.** The runtime installer ran `npm install <pkg>` without `--no-save`, so installing one optional package (e.g. better-sqlite3 on startup) pruned the others (camoufox-js, playwright) — which is why Camoufox worked once then broke after a restart. All runtime installs are now `--no-save` (additive).
- **Runtime npm install uses the running Node.** On hosts where the default `npm`/`node` is an old version (e.g. Node 12 via `/usr/bin/node`), the installer re-exec'd under it and crashed. It now runs npm-cli.js with the same Node that's executing the app.

# v1.0.27 (2026-07-01)

Fix Camoufox engine "installed but cannot be required".

## Fixes
- **Camoufox bulk-import engine now loads reliably.** The lazily-installed `camoufox-js` package lives in `~/.zevai/runtime/node_modules`, but the standalone server's bundled require couldn't resolve it (MODULE_NOT_FOUND from a non-project cwd), even though the package and its browser binary were present. We now load it with a runtime-anchored `createRequire`, which uses real Node resolution and works from any working directory.

# v1.0.26 (2026-07-01)

Removed the Skills page.

## Changes
- Removed the "Skills" sidebar entry and page (the copy-a-URL agent-skills feature). Context Injection (soul.md/agent.md upload + inject) covers custom agent behavior now.

# v1.0.25 (2026-07-01)

Automation: typed accounts no longer lost when switching tabs.

## Fixes
- **Bulk automation keeps your typed accounts.** Switching between automation provider tabs (or anything that remounts the modal) used to wipe the accounts textarea, forcing you to paste them again. The accounts draft is now saved per-provider and restored automatically; it's cleared once the job actually starts.

# v1.0.24 (2026-07-01)

Fix Antigravity "Invalid JSON response" (all accounts erroring).

## Fixes
- **Antigravity chat now works again.** The anti-ban header scrub set `Accept-Encoding: gzip, deflate, br` manually. Under Node's fetch (undici), a manually-set Accept-Encoding disables automatic response decompression, so the upstream reply came back as raw gzip/brotli bytes and failed to parse ("Invalid JSON response from antigravity"). We no longer set Accept-Encoding — undici negotiates it and decompresses automatically. Verified with live chats across multiple accounts.
- Note: accounts whose Google tier requires a user-defined GCP project (`userDefinedCloudaicompanionProject`) still can't auto-onboard a project id — that's a Google account-type requirement, not a router bug. Free/auto-onboard accounts work.

# v1.0.23 (2026-07-01)

AutoClaw balance display + name cleanup.

## Fixes
- **AutoClaw balance now shows real consumption**: the wallet API only returns the current balance (not spend), so points appeared static. It now tracks a baseline (peak balance seen) and shows `used = baseline − remaining`, so the Usage bar reflects points actually consumed. Note: balance refreshes on the ~5-minute quota sweep, not instantly after each chat.
- **UI names**: replaced remaining visible product-name leftovers in the CLI Tools cards (MITM server, Antigravity, Droid, jcode, OpenCode) and MITM UI with ZevaiRouter. Functional identifiers (config profile keys, model ids like `custom:Zevai-*`, cert names, data-dir name) are intentionally left unchanged to avoid breaking existing user setups.

# v1.0.22 (2026-07-01)

Bulk upload for Context Injection.

## Features
- **Upload .md** button on the Context Inject page: multi-select many markdown files at once (e.g. a whole agent framework like SUPERAGENT). Each file becomes a context entry — the file name is the entry name, its content the injected text.
- Uploaded files are **disabled by default** so importing dozens of files doesn't inflate token cost on every request. Enable only the core files (SOUL, AGENTS, USER, registry) you actually want injected.

# v1.0.21 (2026-07-01)

Fix AutoClaw balance / "Unable to read balance".

## Fixes
- **AutoClaw balance & test connection** now authenticate the wallet endpoint with `authorization: Bearer <token>`. The wallet/asset API rejects the raw token (returns "user not logged in"), even though chat works with the raw `X-Authorization` token. Points now display and test connection passes for healthy accounts.

# v1.0.20 (2026-07-01)

New feature: Context Injection — inject your own system-prompt files into every request.

## Features
- **Context Injection** (Sidebar → Context Inject): create your own context files (soul.md, agent.md, rules…) that get prepended to the system prompt of every chat request routed through ZevaiRouter, across all providers and formats (OpenAI / Claude / Gemini / Antigravity).
  - Multi-file: add unlimited files, each with an enable toggle and injection order.
  - Global on/off switch; shows how much text is added per request.
  - Injection happens at one central point after format translation (mirrors the Caveman injector), so it works for every provider uniformly.

# v1.0.19 (2026-07-01)

AutoClaw connection fixes + name cleanup.

## Fixes
- **AutoClaw test connection**: the connection test now probes AutoClaw's wallet endpoint with its signed headers instead of the generic Bearer flow, fixing the misleading `[500] parse response failed` error on healthy accounts.
- **AutoClaw token handling**: access tokens are now stored and sent without a leading `Bearer ` prefix, so chat (`X-Authorization`) always receives the raw JWT.
- **UI names**: replaced remaining product-name leftovers in the OIDC settings (issuer/client ID placeholders), login, sidebar, MITM, skills, and endpoint UI with ZevaiRouter / the `zevai` CLI command.

# v1.0.18 (2026-07-01)

Automation page now shows real provider logos.

## Fixes
- The Automation page provider tabs and header used generic Material Symbols icons. They now render each provider's actual logo (Kiro, CodeBuddy, Qoder, Antigravity, AutoClaw), falling back to the icon only if the logo is missing.

# v1.0.17 (2026-07-01)

AutoClaw provider logo.

## Fixes
- Added the official AutoClaw logo so the provider no longer shows a plain text placeholder in provider lists and topology.

# v1.0.16 (2026-07-01)

New provider: AutoClaw (autoclaw.z.ai) — bulk auto-register + chat + points balance.

## Features
- **AutoClaw provider** (OpenAI-compatible GLM/DeepSeek proxy by Z.ai). Adds an Automation panel with bulk Google-OAuth auto-registration, chat routing, and per-account points balance.
  - Bulk register: paste `gmail:password` lines and the worker automates Google login, intercepts AutoClaw's tokens from the auth response (localStorage fallback), fetches the account's points, and saves the connection. Reuses the shared Google automation + auto-detect concurrency.
  - Chat: models `openrouter_glm-5.2` (GLM-5.2), `zai_glm-5-turbo` (GLM-5-Turbo), `zai_auto` (DeepSeek-V4-Pro), routed via `autoclaw/<model>`. Uses AutoClaw's signed headers (`X-Authorization`, `X-Request-Model`, MD5 `X-Auth-Sign`) and its own token refresh.
  - Usage: remaining points shown on the Usage/quota page.

# v1.0.15 (2026-07-01)

Bulk import now auto-tunes worker count to the host — no more CPU pegged at 100% on small VPS.

## Improvements
- **Bulk import "Auto-detect" concurrency is now ON by default**: worker count is derived from the server's CPU/RAM (clamped to 1–8) instead of always starting at 4. On a small VPS (e.g. 2 vCPU / 2 GB) this settles at 1–2 workers, avoiding the CPU spike to 100% that happened when 4 headless browsers launched at once. You can still uncheck it and set the worker count manually.

# v1.0.14 (2026-07-01)

Name cleanup — replaced leftover product-name references in user-facing surfaces with ZevaiRouter.

## Fixes
- Usage → Provider Topology: the center node now reads **ZevaiRouter** instead of "ZevaiRouter".
- Changelog content cleaned of stale upstream product names and old Docker image names.

# v1.0.13 (2026-07-01)

Smart routing by remaining quota — requests now prefer accounts with the most quota left.

## Features
- **Smart routing by remaining quota**: the executor can route each request to the account with the highest remaining quota, spreading load and reducing the chance of hitting per-account limits.
- Server-side quota cache: remaining-quota reads are cached server-side to avoid repeated upstream lookups on every request, cutting latency and upstream call volume.

# v1.0.12 (2026-07-01)

Antigravity anti-ban hardening, quota reading fix, and proxy rotation.

## Improvements
- **Anti-ban hardening** for the Antigravity provider to reduce the risk of account flags.
- **Quota reading fix**: remaining-quota values now parse correctly from upstream responses.
- **Proxy rotation**: outbound requests can rotate through configured proxies to distribute traffic.
