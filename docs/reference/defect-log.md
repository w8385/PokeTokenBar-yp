---
summary: "결함 대응 프로토콜로 축적된 구체 규칙 — 한 번 겪은 부류의 실수를 다시 겪지 않기 위한 원장."
read_when:
  - 결함·회귀·공백을 고치는 중 (프로토콜 4단계의 '부류 스윕'·'영구 캡처' 근거)
  - 동시성/await·옵셔널 판정·캐시 무효화·외부 로그 포맷을 건드릴 때
  - 크기 상한이 없는 사용자 파일을 읽는 코드(사용량 로그 파서)의 메모리를 손볼 때
  - 메뉴바·플로팅 펫 등 상시 표시 애니메이션의 성능을 손볼 때
  - 스프라이트·이미지를 고정 크기 프레임에 그릴 때(비율 왜곡 부류)
  - 세이브 이전/병합·외부 파일 입력 경로를 만들 때
  - 스크린샷·렌더링 테스트를 쓰거나 창·활성화(`NSWindow`, `NSApp.activate`)를 다루는 테스트를 만들 때
  - 테스트 픽스처·스크린샷 provider 가 종(species) 데이터(타입·종족값·성비·이름)를 돌려줄 때
  - 렌더 결과의 픽셀을 세거나 비교하는 테스트를 쓸 때(화면 배율에 따라 결과가 갈리는 부류)
---

# 결함 대응 축적 규칙

`CLAUDE.md` §결함 대응 프로토콜의 4단계(근본원인 → 부류 스윕 → 회귀 테스트 → 영구 캡처)를 거쳐
남은 규칙들이다. 각 항목은 실제로 확인한 결함·회귀·표시 공백에 묶여 있다.

## 스프라이트 전환

- **Tests that need an unsupported species use an id past `PokemonAssets.supportedSpeciesIDs`.**
  Raising the range from #649 to #1025 turned the old stand-ins (#979, #982, #1000) into supported
  species. `testUnsupportedSpeciesLoadsStaticOnceWithoutRetry` then entered the recovery loop, its
  `XCTFail` retry hook never threw, and `swift test` hung. The stand-in is now #1026; a species
  that is supported but has no GIF uses #1025 (`PokemonAssets.missingShowdownIDs`).

- **A transient GIF request failure must not become a permanent static state.** `SpriteView` used
  one `.task(id:)` request, showed its PNG fallback, then returned; neither a later cache fill nor
  network recovery changed the task ID. The menu had the same class of defect: nonempty bob
  frames satisfied its loaded-key gate after a failed GIF request. This is a confirmed recovery
  gap, not proof of the cause of the reported floating-pet freeze. Both surfaces now await the
  same cancellable recovery loader, apply a static fallback once, and retry at 2/4/8/16/30-second
  intervals. The 30-second ceiling limits request frequency during long outages, not the number
  of attempts; unsupported species remain static without retrying. The menu owns one load task
  so a late PNG cannot replace a successful GIF, cancels it on subject change/display sleep, and
  retries unfinished loads on wake. Sleep clears unfinished fallback frames rather than resetting
  only the key: graduation can select the nil-key egg while asleep, which would otherwise match
  the invalidated key and reuse the previous Pokémon's nonempty fallback. Successful GIFs stay cached.
  Existing preview tests sampled only the cached first frame
  and helper tests checked identities, so neither exercised a failed first request. Permanent
  guards: `SpriteAnimationRecoveryTests` drive the production recovery/URLSession/cache/decoder
  path with isolated fixtures, including fail-once recovery, another surface's later cache fill,
  bounded backoff, cancellation during sleep/shiny download, unsupported species, and warm form
  caches. These tests are headless; they do not establish ongoing on-screen SwiftUI rendering.

- **움직이는 상세 화면은 첫 렌더부터 캐시된 GIF 프레임을 사용한다.** 정적 PNG는 96px 투명
  캔버스이고 GIF는 본체에 맞춘 작은 캔버스라, PNG를 먼저 보여준 뒤 같은 슬롯에 GIF를 맞추면
  정지한 작은 포켓몬이 뒤늦게 커진다. 디코드 프레임을 캐시해 시드와 재생에서 공유하고 GIF 요청을
  정적 PNG 다운로드 뒤에 직렬화하지 않는다. (옛 처리 — 미캐시 정적 폴백만 콘텐츠 크롭하고 원본 PNG를
  보존 — 는 아래 "렌더 기하"의 `SpriteFrame` 규칙으로 대체됐다. 이제 정적·GIF 모두 로드 때 크롭한다.)
  `SpriteAnimationPreviewTests`는 실제 SwiftUI 첫 렌더의 GIF 픽셀·크기, 캐시 재사용, 프레임 지연을 검사한다.

- **A display contract must be stated in the copy exactly as far as the code draws it.** A report said "I equipped the
  Mega Stone and the sprite did not change". The Mega form was drawn everywhere the contract says, but the holder was a
  graduated Pokémon that was not raised, not a friend and not the representative, and the shop text promised "the home
  screen". Home and the floating pet draw the raised Pokémon, the friend slots and the representative; only the Battle
  tab draws any holder. `MegaScreenshotTests` equipped the stone on the raised Pokémon right before capturing Home, and
  `testAMegaFormWithoutASpriteKeepsTheBaseSprite` only covered Zygardite (10301), so no test held the stone on a Pokémon
  that was not drawn and none read the copy. Two real gaps surfaced in the sweep: friend slots ignored the stone, and
  the 56 Megas with a Showdown GIF never animated because `hasAnimatedSprite` only knows species 1...1025 and fell to
  the static PNG (the Z-A Megas also had no GIF, so they were correct as static). Class sweep of Mega sprite ids: 92 stones,
  91 with a PNG (front, shiny, back), 56 with a GIF (`MegaStone.animatedSpriteIDs`), 36 without (35 Legends Z-A Megas
  10287–10325 plus 10301, which has no sprite at all). For species 650–1025, 14 ids lack a GIF and they equal
  `missingShowdownIDs`. A Mega without a GIF loads its own static sprite; it never falls back to the base species.
  Tests: `MegaSpriteSurfaceTests` (holder not raised, friend joins before and after equip, hint copy in 8 languages,
  every Mega id has its own file, GIF-backed vs static Megas on the animated surfaces). Injecting a broken
  `animatedSpriteIDs` clause fails them (the GIF 404 path made the first run hang, so the test throws from the
  retry hook instead).
- **A form the bot picks from moves must be drawn from the same moves the bot gets.** A report asked why Rayquaza
  never Mega Evolves. The bot Mega Evolves it when its uploaded moves include Dragon Ascent (620) and it holds no
  Mega Stone of any species (`move_mega_form_id`), but the app drew every Mega from a held stone
  (`megaStone(of:)`), so Rayquaza stayed plain on Home, in the Box and in the Battle tab. **Why the tests missed
  it:** every app Mega test equipped a stone, and the move rule lived only in the bot's tests. The same sweep found
  the Battle tab drawing a second Mega in a lineup in its Mega form with only an orange note, while the bot gives a
  side one Mega: the first fighter in send-in order whose form is ready. Fix: one resolver,
  `CompanionStore.megaForm(of:speciesID:)` (stone, else `MegaStone.rayquaza` through `MegaStone.form`), which reads
  `BattleEntry.battleMoves`, the same TM-filtered list the upload sends. `BattleEntryStore.bind(to:)` pushes the
  choices into `CompanionStore.battleMoveChoices`, whose change refreshes the cached Home and friend subjects.
  `BattleStatPreview.megaSlotHolder` draws later slot-takers in their base form. Class sweep: in
  `data/battle/moves.json` only Dragon Ascent carries a form, and the bot's ability forms (`abilities.FORMS`)
  change mid-battle from a base start, which is what the app draws. With no saved move choice the bot uses its own
  defaults, which the app does not know offline, so it draws the base form. Tests: `MegaRayquazaTests` (the bot's
  life-orb, gengarite and no-620 cases, the first holder of a side, a holder further back, a benched holder, a
  Primal orb or Stellar Crystal taking the slot, a mask keeping its form behind a Mega, the raised and friend
  subjects flipping both ways, hint copy).
- **Resolute Keldeo is the second form picked from moves.** The Rayquaza sweep read only `moves.json` forms; Keldeo
  (647) is Resolute (10024) while it knows Secret Sword (548), which the data does not mark. The audit listed
  Resolute as unreachable. `ResoluteKeldeo.pokemonID(speciesID:moves:)` is the rule: `BattleEntry.uploaded` sends
  10024 and `megaSpriteID` draws it from the same `battleMoves`, so the save never changes and forgetting the move
  turns it back. Slack names an individual by its uploaded id, so `RemoteTrain` compares ids through
  `ResoluteKeldeo.ordinary`; comparing raw ids refused every Slack op on a Resolute Keldeo as `evolved` (found by
  the Slack test, not by the upload tests). A choice set from Slack on 10024 is read for 647
  (`MoveChoice.formSignatureMoves` identity row). A hatch-rolled saved `resolute` form still uploads 10024 without
  the move. Tests: `FormKeyItemsTests` (no choice, 548 on upload and sprite, forget, Slack on 10024, another
  species still `evolved`).

## 판정·데이터

- **A fixture must give a species its own facts, never another species' or invented ones.**
  `BoxDexProvider.pokemonDetails` answered every id with name "synthetic", type Normal and Pikachu-ish
  stats, so the raise-pick screenshots showed Onix as a Normal-type Lv41. Eighteen fixture providers did
  the same in different ways: one hard-coded block for every id (Lucario's stats under Charizard,
  Parasect's under every egg), a `?? ["normal"]` fallback, `types: []` and `baseStats: [:]`, and
  index entries with capture rate 255 for Gyarados. **Why the tests never noticed:** a render test asserts
  that something appears, not that it is true, and a screenshot is only looked at when it is made. The
  wrong facts were invisible to every assertion and landed in PR images.
  **Rule: absent data is allowed, wrong data is not.** Types, stats, gender ratio, size, names and capture
  rate come from `SpeciesFacts` (`SpeciesFactsData.swift`, generated from PokéAPI by
  `scripts/generate-species-facts.py`, offline at test time). Moves and abilities are not in the table and
  default to none; a test that needs them passes them in. An id outside the table records a failure and
  throws, so it never falls back to made-up data and never shows "unavailable" under a green test.
  A test that needs a value no species has (a corrupt save, a gender ratio the test controls, an orphan
  evolution link) says so with `SpeciesFacts.counterfactual(because:…)` /
  `counterfactualIndexEntry(because:…)`; first look for a real species that already has the property
  (always-male Nidorino, genderless Magnemite) instead of handing Slowpoke a different ratio.
  **Class sweep:** every `PokemonDetails(` (18 provider fixtures, 5 in `PokemonProfileTests`) and
  `SpeciesIndexEntry(` (6 fixtures) in `Tests/`. **Guard:** `SpeciesFactsGuardTests` fails on any
  hand-built `PokemonDetails(`/`SpeciesIndexEntry(` outside `SpeciesFacts.swift` (listed in
  `scripts/invariant-tests.sh`); its own tests check the scanner against sample sources, that an unknown
  id fails, and the table against facts typed from the games. Adding a hand-built `PokemonDetails(` to any
  test turns the scanner red.
  **Still open, not covered by the guard:** 27 fixture providers return one fixed `EvoLine` for any
  `line(baseSpeciesID:)` (mostly Charmander's), and fixtures write ko/en names into `EvoLine.names` and
  `DexEntry.names` by hand. They are correct only while the test asks for its own base.

- **Provider opt-out must also cover independently added official limits.** The provider toggle
  and the OpenCode Go/Grok limit integrations passed separately, but their combined refresh
  pipeline still fetched both disabled providers and retained their previous limits and expired-login
  notices. The toggle tests covered only the previously existing limit providers, while the new
  limit tests exercised enabled providers only. Guard every provider-specific limit refresh with
  `isProviderEnabled` and clear its status and auth notice, matching Cursor and Antigravity.
  The class sweep covered Claude (primary/additional), Codex, Cursor, Antigravity, OpenCode Go and
  Grok. Four regression cases cover disabled-at-start with zero fetches and disabling after a
  loaded status followed by HTTP 401. All four fail without the new guards (10 assertions), so the
  tests detect both unwanted external fetches and state left behind by a disabled provider.

- **Legacy save imports must initialize completion history before tracking new catches.**
  Generation-dex completion seeding originally ran only after `load()` in the initializer.
  `applySave` replaced that seeded state with an older save whose missing tracking fields
  decoded to `dexCompletionsSeeded = false`; every later completion check then returned early.
  Restarting silently seeded completions earned in that session, so their notifications were
  lost permanently. Seed immediately after importing and migrating profiles, before saving:
  existing badges become history without notifications and later catches can announce new
  badges. The class sweep covered all state replacements: startup loads already seed, while
  snapshot restoration delegates to `applySave` and needs the same repair. Earlier tests only
  loaded legacy files at startup and missed the import boundary. Permanent guards
  `testLegacyImportSeedsExistingCompletionsBeforeANewHatch` and
  `testLegacyImportWithoutEarnedBadgesStillEnablesFutureCompletions` decode actual old-format
  save envelopes, import them, verify persisted seeding (including no earned badges), then
  hatch the final Johto species and require the new notification key in the same session.
  Both tests failed before the fix with seven assertions and pass after adding import seeding.

- **Cursor usage and limits must share the refreshed login, with cookie and Bearer forms kept
  distinct.** Usage reread the expired SQLite access token on every poll while limits refreshed
  only its private local variable. This left limits working beside frozen/cached usage. A browser
  `CURSOR_SESSION_TOKEN` cookie also became an invalid `Bearer user::jwt` in the limits request.
  The old HTTP test copied the request into `TestCursorLimitsProvider`, bypassing the production
  credential selection and refresh branches. `CursorAuthentication` now pairs access/refresh from
  one selected database root, shares refreshed credentials in memory, and normalizes raw or
  percent-encoded browser cookies for Bearer requests. Explicit overrides never refresh a local
  account. Root/access/refresh/override/logout changes discard refreshed state; a rotated refresh
  token survives transient grants in memory without rewriting Cursor's database. Both fetchers
  retry only 401/403 once, retaining existing non-auth failure/cache semantics. The class sweep
  covered both Cursor callers, Stable/Nightly/custom roots, grant ownership and the live-network
  gate. Two production-path synthetic reproducers failed before the fix (usage remained on the
  old token after a successful limits refresh; limits sent the entire cookie as Bearer).
  The initial 13 production regression tests passed; the final 15 `CursorAuthenticationTests`
  cover recovery in both call orders, cookie encodings, account/root
  invalidation, local-root pairing, override isolation, grant failure/retry/rotation, bounded
  retries and the live grant gate. `CursorLimitsTests` now calls the real provider.

- **A model-price test needs an independent bucket-level oracle.** Sonnet 5.5 copied Sonnet 5's
  cache-read rate ($0.20/MTok) although its official rate is $0.10; source-unpriced Claude logs
  therefore doubled that bucket's estimate. The standard-row test repeated the wrong literal,
  and model coverage only required a positive estimate. Check each newly introduced model row
  and long-context rule against primary pricing, then exercise real-format JSONL through
  `LocalUsageCache` and aggregation. `testSonnet55ClaudeLogPricesColdWarmAndPersistedTokenCaches`
  independently prices input/output/cache-write/cache-read = 100/10/40/1000 as 1,150 tokens and
  $0.0005; old code returns $0.0006000000000000001 and fails all five cold aggregation assertions.
  Fixed cold, warm and persisted-cache paths pass; `ModelPricingTests` has 12 tests and
  `UsageCostTests` 13 (one skipped), zero failures. The class sweep confirmed Claude disk blobs
  persist raw token/model entries, not estimated money: do not bump the parser version or discard
  caches for this price-only change. Keep explicit source cost, including zero, authoritative.

- **Snapshot summaries must carry the current individual's species-resolved form.** Saved Sky
  Shaymin restored correctly but Settings listed its thumbnail as Land: `SaveSnapshot` retained
  species/shiny metadata without a form, and the row omitted `SpriteView.form`. Correct payload
  and restore checks did not cover this derived-summary-to-view boundary. Derive `currentForm`
  for the active current species in create, envelope listing and raw legacy listing, then forward
  it to the sprite; do not copy a future evolution's carried form. The list model is non-Codable,
  so no schema bump, payload rewrite or restore change is needed. Sweep all three constructors
  and preserve `displaysShiny` for disguised Ditto. Guards:
  `testSnapshotKeepsNonDefaultFormInSummaryAndRestoredState` and
  `testSnapshotSummariesResolveCurrentAppearanceAcrossLegacyAndEnvelopeFiles`, including missing/
  invalid forms, legacy Unown, precursor/single-appearance species and eggs. Restoring old summary
  behavior fails both tests with 16 assertions; the fixed `SaveSnapshotTests` passes all 11 tests.
  Non-A Unown already had this display gap; generic forms widened it, without corrupting saves.

- **Temporary refresh failure must retain the credential needed for the next automatic retry.**
  An expired Keychain-only Antigravity credential fell back to its expired access token after a
  grant timeout/429/5xx. Quota401 invalidation then deleted the only cached refresh token, and
  automatic polls could not reopen Keychain. This recovery gap already existed in v2.5.5; it is
  not a newly broken working path. Tests covered successful grants and permanent invalid_grant,
  not transient failure followed by another automatic poll. Cache the acquired credential before
  awaiting the grant; throw temporary errors before sending expired access, classify 429/5xx,
  and preserve valid-token fallback and permanent-error behavior. Sweep provider-specific grant
  ownership rather than copying this policy to Claude/Cursor. Four new recovery tests (timeout,
  503, 429 and initial manual timeout) all fail against old behavior; all 21 fixed
  `CredentialSwitchCacheTests` pass, including valid-token manual fallback, with no automatic
  Keychain reread. These use production token/cache transport with synthetic credentials; the
  quota401-to-invalidate transition is modeled, not a live provider or Keychain verification.

- **Appearance-only forms need an explicit default-data note at both metadata presentations.**
  Home and Pokédex showed an alternate-form name/sprite beside default-form metadata without
  explaining the difference. Existing appearance/collection checks did not test that disclosure;
  the intended species-based API/cache/profile contract itself was not a failed form lookup.
  Keep that contract: do not expand this fix into per-form API data or profile regeneration.
  Show `L.defaultFormDataNote` only for loaded details and a non-default displayed form, using
  Home's current species and the Pokédex's displayed selection/representative, not its aggregate
  input. Sweep both call sites, normalized nil/invalid/foreign forms, eggs, unavailable details
  and all eight localization columns. The two production-view native tests
  `testHomeExplainsLoadedAlternateMetadataOnly` and
  `testDexExplainsTheDisplayedFormRatherThanTheOriginalSelection` pass and cover initial Home
  and Pokédex presentations. Keep mounted picker transitions and localized layout checks
  separate from these initial-render guards.

- **An idle day must not erase historical usage.** The store admitted enrichment-only snapshots
  only for a positive active block, so providers with no usage today lost their week/month totals
  and chart. Earlier tests deliberately rejected even positive historical totals to hide unused
  provider tabs; that conflated "unused today" with "no recorded usage". Keep snapshots when a
  block, period, or daily series has positive tokens, while excluding non-nil all-zero summaries.
  `UsageStoreTests` covers each history source independently, nil today/nil block, repeated
  refresh, enrichment failure, successful empty replacement, and ledger recording. The source
  sweep found this carrier gate was the shared loss point; today-based burn/limit eligibility
  remains intentionally scoped to current activity. Preserve carriers during phase 1 to avoid
  hiding the chart between refresh phases. Removing the history predicates makes the historical
  carrier regression fail; restoring them passes all three history regression tests.
- **Calendar totals are not a "recently used" signal.** Week and month totals reset at their
  boundaries, so a provider used Friday had week = month = 0 on Monday (or after the 1st) and lost
  its tab — and with it the official limits, which the popover can only reach through a snapshot,
  although the limits had been fetched successfully (#336). Why it was missed: every carrier test
  used positive week/month fixtures, so none crossed a boundary. Snapshots now also stay when the
  newest positive-token entry (`lastUsage`, from the shared `ProviderEnrichment.local`) is within
  `LocalUsageReader.recentUseWindow` (7 days, the weekly quota window); zero-token synthetic
  records do not count (#56 boundary). `enrichmentScanStart` covers that window, and snapshots
  keep provider registration order because carriers arrive in task-completion order. Guards:
  `testCarrierForProviderUsedWithinRecentWindowAcrossCalendarBoundaries`,
  `testNoCarrierForProviderIdleBeyondRecentWindow`, `testSnapshotOrderFollowsProviderRegistrationOrder`,
  `testEnrichmentLastUsageIgnoresZeroTokenEntries`, extended `testEnrichmentScanStartCoversAllWindows`.

- **Species ownership is not an individual's appearance.** A species-level shiny flag means
  at least one shiny was collected; using it for the selected individual's badge mislabeled
  normal catches, and earlier evolution pages offered no way to choose their normal appearance.
  Track normal and shiny ownership separately, let detail pages select an owned appearance,
  and keep the selected profile, sprite, and badge consistent. Catch-log rows must always use
  their own persisted color. Existing tests checked aggregate ownership and reload predicates,
  while the catch-log rendering fixture contained only normal individuals; they did not exercise
  mixed-color records together. Cover both acquisition orders and native rendering with distinct
  synthetic sprite colors, without modifying user saves or bundling third-party artwork.
  Native appearance tests must wait for the expected rendered sprite with a bounded deadline,
  then assert both expected pixels and absence of the previous color. A fixed 100ms sleep passed
  locally but sampled the previous sprite in macOS 15 CI: the header had updated while the
  sprite's independent SwiftUI `.task(id:)` had not finished rendering. Keep transition-index
  diagnostics and prove a permanently stale sprite still fails after the readiness deadline.
  Similarly, Pokédex grid cells previously gated shiny sprite rendering on `isSelected` (from
  an older design where tapping toggled selection in place); once tapping opened the detail
  sheet, cells were never selected in place and shiny species always rendered with normal sprites.
  `DexSpeciesCell` must render shiny sprites directly for collected shiny species, verified
  by `DexColorRenderingTests.testPokedexGridRendersShinySpeciesColor`.

- **Bundled CLI discovery must cover the shipped app layout.** ChatGPT moved Codex from
  `Contents/Resources/codex` into `Contents/Resources/codex-cli/CodexCLI.app/Contents/MacOS/codex`.
  After an update removed the cached executable, GUI discovery returned nil and hid the limits.
  Fake-response tests bypassed the production candidate list. `CodexRateLimitsProviderTests`
  now checks both bundle layouts in the default candidates and preserves dedicated-install
  precedence; removing the new candidate must fail the regression. The source sweep found
  this provider is the only owner of ChatGPT CLI bundle paths.

- **Localized metadata names must not replace persistent API identifiers.** The dex rendered
  ability, move, and type slugs directly, while existing tests covered species names and profile
  metadata rather than these visible labels. All five detail-view name sites now use a shared
  selected-language → English resolver, with a formatted identifier only after a completed response or failed request.
  Pending metadata must show a neutral placeholder, not an English identifier that flashes before
  translation. Keep a synchronous presentation snapshot for the first frame on detail reentry;
  the API client remains responsible for freshness. Test pending, loaded, partial, and failed
  states separately—the old test incorrectly asserted English during loading.
  Preserve every API language in the cache, normalize legacy language-code casing, and derive
  supported API codes from `AppLanguage` so future languages need no second allowlist.
  Fetch names from mounted detail rows rather than profile preparation. `PokemonNameLocalizationTests`
  covers locale selection, missing translations, future languages, native text rendering, request
  reuse, disk restoration, and offline retry without changing profile identifiers.
  Existing saves need a name-cache version as well: nonempty dictionaries from the old allowlist
  are not complete multilingual responses. `DexNameMigrationTests` covers legacy JSON, duplicate
  catches, offline/partial recovery, progress preservation, and an unavailable language that must
  not trigger repeated fetches. Restoring the old nil-only backfill filter makes the regression fail.
  Catch-log rows must resolve legacy entries even when old names exist, and prefer persisted
  multilingual names over previously rendered strings after a language change.

- **Translate at display time, including errors and accessibility labels.** Storing translated
  error strings left session-key and quota-refresh failures in the previous language. Store the
  failure and resolve it through the shared language selector. `LocalizationErrorsTests` switches
  languages while a real store error remains visible and checks diagnostic preservation.
  English UI literals bypassed the Hangul-only source guard; `LanguageSurfaceRegressionTests`
  now covers usage labels, hidden control labels, selected-language backup dates, and Gen-V
  `light-ball-egg`/`form-change` methods alongside native rendering in all supported languages.

- **Balance numbers in copy come from the runtime value, never a literal.** The shiny hatch
  notification said "(1/64)" in every language after the Shiny Charm made the real odds 1/48, and
  the first-run egg hint kept "~5M tokens" (now ~1M) after the growth slider could move the hatch point
  (fixed separately).
  The copy was written before the modifiers existed, and `LocalizationInterpolationTests` only
  checks that placeholders survive, so a number with no placeholder was never compared with the
  value the game uses. Pass the value the logic uses (`CompanionStore.shinyDenominator`, the
  difficulty-scaled threshold) into the string. When a message describes an earlier roll whose
  inputs are not saved, such as a Ditto reveal after hatch, leave the number out rather than guess.
  When adding a modifier (charm, difficulty, boost), grep `Localization.swift` for the constants
  it changes. `ShinyCharmTests` checks the notification odds with and without the charm.

- **Cost availability is not a numeric zero.** Codex providers overwrote priced totals with zero
  while leaving cost UI enabled; earlier tests asserted that subscription policy instead of
  comparing the public provider result with priced log entries. Preserve explicit source zero,
  unknown model/token breakdown, and source/estimate provenance separately through daily, period,
  block, and merged chart totals. An unknown portion must mark a total partial, never complete.
  `UsageCostTests` exercises Codex JSONL through cold/warm cache and the provider, source-zero vs
  missing, mixed totals, menu/chart projections, legacy decoding, and native localized rendering.
  The Codex regression must fail if its provider again overwrites the returned cost with zero.
  Session/turn aggregates (Hermes/Aside), Cursor bubbles without cache buckets, and Kiro text
  estimates cannot be passed to request-size-dependent pricing as if they were single requests.
  Parser semantic changes require the corresponding disk-cache version bump.

- **Incremental transcript parsing must retain cumulative ledgers, not add their totals.** Claude's
  latest `cost-state` reprices the entire session, including entries cached before the appended tail.
  Keep raw entries and the latest ledger together in the blob, then attribute costs after merging.
  Retain that ledger when the next tail has none; discard it on a full reparse. Assistant-only append
  tests miss this semantic conflict with source-cost attribution. `ClaudeReportedCostTests` covers
  changed totals, unchanged cache hits, disk reload without a new ledger, truncation, and partial ledgers.

- **프로필 레벨은 난이도와 반복 부화 보정을 반영한 단계 진행에서 계산한다.** #244/#254의 임계값을
  낮춰도 #264가 원시 토큰을 기본 졸업 비용으로 나누면 졸업한 개체가 레벨 5 또는 52에 남는다.
  완료 단계의 기본 비용과 현재 단계의 실제 임계 대비 진행률을 합산해 표준 성장량을 영속한다.
  난이도 증가·가져오기는 이미 얻은 성장량과 레벨을 낮추지 않으며, 졸업 기록을 만들기 전에 100을
  확정한다. 메타몽 공개는 희귀도 간 성장 단위를 환산하고 개체 정보만 재설정한다.
  `ProfileGrowthIntegrationTests`는 난이도 양 끝·반복 부화·설정 변경·재시작·가져오기·사탕·오프라인을 검증한다.

- **옵셔널 tautology.** 옵셔널 필드라도 *생산자가 항상 채우면* `x != nil` 은 항상 참이다. "값이 있나"는
  의미값으로 검사한다(예: `totalTokens > 0`, 또는 진짜 nil 가능한 필드 `activeBlock`). — weekTotal 회귀(#56).
- **사용량 엔트리의 존재는 실제 사용의 증거가 아니다.** Claude 는 로컬 세션 시작 과정에서 토큰 필드가
  전부 0인 `<synthetic>` assistant 엔트리를 기록할 수 있다. `activeBlock` 이 최근 엔트리 존재만 검사하고,
  store 가 non-nil 블록만 검사하면 오늘 사용량 0인 Claude Code 탭이 생긴다. 블록 집계와 캐리어 스냅샷
  경계 모두 `totalTokens > 0`을 요구한다. 회귀는 비어 있는 배열이 아니라 **non-empty zero-token 입력**으로
  `LocalUsageReaderTests.testActiveBlockIgnoresZeroTokenSyntheticEntries`와
  `UsageStoreTests.testNoCarrierForZeroTokenActiveBlock`에서 고정한다.
- **JSON `null` 은 "값 있음"이 아니다.** `obj["x"] != nil` 은 `NSNull` 에도 참이라 `intValue` 가 0 을 돌려주고,
  그 0 으로 캐시분을 빼면 토큰이 통째로 사라진다. 숫자 필드는 `NSNull`·문자열·부재를 모두 nil 로 만드는
  추출기(`intOrNil`/`doubleOrNil`)로 읽고, 대체 스펠링 폴백은 그 nil 로 판단한다.
  **숫자만의 문제가 아니다** — 존재 판정에도 같은 함정이 있다. `json["claudeAiOauth"] == nil` 로 계정 OAuth
  유무를 보면 `"claudeAiOauth": null`(로그아웃 상태)이 "있음"으로 판정돼 재로그인 안내 대신 엉뚱한 메시지가
  나간다. 기대 타입으로 캐스팅되는지로 판단한다(`(json["x"] as? [String: Any]) == nil`). 회귀 가드는
  부재·`null`·정상 셋을 모두 넣어야 한다 — 부재와 정상만 넣으면 통과하면서 `null` 을 못 잡는다.
- **관대 디코딩(`lenient`/`Lossy`)을 유지하려면 신뢰경계의 값 범위 검증이 짝으로 와야 한다.** 관대 디코딩은
  "한 필드가 깨져도 도감을 안 날린다"를 얻는 대신 "말이 안 되는 값도 통과시킨다"를 떠안는다. 자기 앱이 쓴
  파일만 읽을 땐 무해하지만, **외부 파일을 읽는 경로가 생기는 순간 그 트레이드오프가 라이브가 된다** —
  `Int.max` 같은 값이 그대로 저장되면 이후 산술이 Swift 오버플로 트랩으로 프로세스를 죽이고, 재기동해도
  같은 파일을 읽어 다시 죽는다(`load()` 의 `.corrupt` 복구는 디코드가 *성공*하므로 발동 안 함 → 파일을
  손으로 지우기 전까지 앱 사용 불가). 방어는 다운스트림 산술 지점마다가 아니라 **값이 들어오는 경계 한
  곳**에서(`SaveTransfer.sanitized`). 자르는 대상은 산술에 쓰이는 수치뿐 — 도감·인벤토리 *항목*은 잘라내면
  데이터 손실이다. (딥리뷰 2026-08-03: SIGTRAP 재현.)
- **부화 시 확정되는 개체별 성장 보정은 활성 개체에 영속하고 임계값 소비 경로를 하나로 모은다.** 반복 base의
  가중치는 `chooseBase` 에서만 낮췄고 성장 비용은 희귀도·형태·단계만 읽어서, 이미 졸업한 선형 라인을 다시
  부화해도 새 라인과 같은 총비용을 냈다(#253). 기존 테스트도 전역 밸런스 합계와 첫 부화만 검증해
  `졸업 → 같은 base 재부화` 트리거를 밟지 않았다. 할인 자격은 planned final이 아니라
  `collectedFinals` 의 **base predicate**로 hatch 순간 결정한다 — final 기준이면 아직 공개하지 않은 분기 선택이
  남은 토큰으로 샌다. 결과는 `MonState.hasGrowthBoost` 에 저장하고 Home 표시·일반 성장·메타몽 리빌이 모두
  `stageThreshold(for:)` 에서 `MonState.phaseThreshold` 에 난이도를 곱한 값을 읽는다.
  #244/#254 통합 시 한쪽 임계값만 선택하면 다른 배율이 사라진다. 기존 테스트는 두 기능을 따로 검증했다.
  `testRepeatBoostComposesWithDifficultyAndLiveChanges` 는 실제 졸업·재부화 후 두 배율을 합성하고,
  표시 임계 직전/도달·설정 즉시 변경·최종 졸업까지 검증한다.
  가드: `testRepeatGrowthIsDecidedFromTheCollectedBaseNotThePlannedFinal`·
  `testRepeatGrowthPersistsAcrossRestartWhileLegacyActiveDefaultsToStandardGrowth`·
  `testRoundTripPreservesActiveRepeatGrowthBoost`·`testBoostedDisguiseRevealsAtTheHalvedThresholdAndANewDittoDropsTheBoost`.
  메타몽 리빌은 hatch 뒤에 개체의 base 가 바뀌는 유일한 지점이라 base predicate 를 **리빌 때 메타몽 base 로
  다시 판정**한다. 위장체의 할인은 위장 라인 기준(정체를 숨긴다)이고, 리빌이 그 값을 그대로 넘겨서 이미
  졸업한 메타몽을 다시 얻어도 x2 가 없고 새 메타몽이 위장 라인의 x2 를 가져갔다. 리빌 테스트가 모두
  `collectedFinals: []` 로 시드해 `메타몽 졸업 → 위장 메타몽 재부화` 트리거를 밟지 않았다.
  가드: `testRevealingAnAlreadyGraduatedDittoGrantsTheRepeatBoost`.
- **같은 규칙이 세이브 파일이 아니라 *외부에서 오는 모든 수치*에 적용된다 — 파싱 경계도 포함.** 위 규칙을
  "세이브 파일"로 좁게 읽은 탓에 사용량 로그 파서(`LocalUsageReader`)의 `intValue` 가 무방비로 남았고,
  같은 SIGTRAP 이 Codex·Claude·Gemini 세 경로에서 재현됐다(딥리뷰 2026-08-04). 사용량 로그도 앱이 쓴 게
  아니라 **CLI 가 쓴 외부 파일**이다 — 손편집·전송 손상·업스트림 버그가 그대로 들어온다.
  방어 지점은 추출기 하나(`LocalUsageReader.intValue`/`intOrNil`)이고, **상한을 `Int.max` 로 잡으면 안 된다**:
  클램프 자체는 통과해도 `output + thoughts` 처럼 파싱 직후 더하는 곳에서 다시 트랩난다. 합산 여유가 있는
  상한(`maxParsedTokenValue`)을 쓴다. 회귀 가드는 프로바이더별로 **테스트를 쪼개라** — 트랩은 프로세스를
  끝내므로 한 테스트에 몰면 뒤 케이스가 아예 실행되지 않는다.
  **추출기가 `LocalUsageReader` 밖에 있으면 같은 함정이 그대로 남는다.** OpenCode·Cursor의
  `LocalAdditionalUsageProvider.intValue` 와 Hermes의 `columnInt` 는 `Int.max` 로 포화시킨 뒤
  `input + output` 에서 다시 SIGTRAP 했다(`testCursorHugeTokenCountsDoNotTrapOnTheAdd`·
  `testHermesHugeSessionTokensDoNotTrapOnTheReasoningAdd`). 대시보드 JSON 을 읽는
  `CursorUsageAPI.intValue` 도 같은 포화 후 `makeEntry` 합에서 트랩한다
  (`testParseCursorUsageEventClampsHugeTokenCounts`). Kiro 타임스탬프의 `Int64(Double)` 도
  `Int64.max` 를 넘는 유한값에서 트랩한다. 상한은 더하는 추출기마다 같이 건다.

- **기간 비교의 "데이터가 있는가"는 그 구간의 *가장 오래된* 날로 판정한다.** 사용량 요약이 지난주
  대비를 낼지 말지를 지난 구간의 **첫 날(=가장 최근 날)** 로 판정했더니, 원장이 구간 중간부터 시작해도
  비교가 성립했다 — 빠진 날들은 0 으로 합산돼 실측 delta 가 +200% 로 부풀었다(가드의 목적이던 "신규
  설치가 없던 주 대비 급등을 주장하는" 바로 그 증상). 누락분을 0 으로 세는 합계 위에 커버리지 게이트를
  올릴 땐, 게이트 기준점이 **합계의 모든 날을 덮는지** 확인한다(`testAHalfCoveredPreviousPeriodIsNotAComparison`).
  같은 맥락에서 손편집 가능한 `UserDefaults` 를 원장으로 쓰면 키 검증도 **길이가 아니라 파싱**으로
  한다 — `"0000-00-00"` 처럼 날짜가 아니면서 모든 실제 날짜보다 작게 정렬되는 키는 커버리지를 위조한다.
  그리고 "0 인가, 모르는가"는 행의 유무로 추론하지 말고 **커버리지 시작일을 따로 저장**한다
  (`UsageLedger.coveredSince`) — 행은 사용량이 있는 날에만 생기므로, 첫 행 날짜로 커버리지를 추정하면
  조용했던 기간과 기록 이전 기간이 구별되지 않는다. 오래된 행을 잘라낼 땐 커버리지도 함께 올린다
  (`testPruningForgetsTheCoverageItDrops`).
- **본가 공식의 종 예외 — 껍질몬(#292) HP 는 항상 1.** `PokemonStatCalculator` 는 HP 를 일반 공식
  `((2·base + iv)·level)/100 + level + 10` 으로만 계산해 껍질몬이 Lv50 에 67 HP 로 표시됐다. 토쿠닌
  (#290) 분기에서 선택될 수 있고 Gen V 상한 안이라 실제로 부화 경로에 있다.
  **왜 못 걸렀나:** 스탯 테스트는 일반 종(야돈) 하나로 공식만 확인했다. 공식의 종 예외는 그 종을 넣어야만 보인다.
  **수정:** 종 id 로 HP 1 고정(`shedinjaSpeciesID`). base HP 1 이라는 이유로 판정하지 않는다 — 공식 데이터에
  base HP 1 인 종은 껍질몬뿐이지만 규칙은 "종" 에 걸린 것이다.
  **회귀 가드:** `PokemonProfileLogicTests.testShedinjaAlwaysHasOneHP` — Lv1/50/100 모두 1, 다른 스탯은 일반 공식,
  base HP 1 인 다른 종은 일반 공식. 수정 전 3건 실패 확인.
- **"Done growing" is one rule: no growth option left and full stage XP.** A Box line holding an Exp. Share
  evolved there but never graduated, so a final form with full XP sat in the Box. The idle-holder rule judged the
  same final form by level 100 instead, so it could pass its copy on while still short of graduation XP, and it
  checked the Everstone before the "no option left" branch, so a level-100 final graduate with an Everstone kept a
  copy it could not use. The raised line graduates on `options.isEmpty` before it reads the Everstone.
  **Why it slipped:** the stored-line tests only used lines with a step left; no test held a final form.
  **Fix:** the Box graduates through the raised path's `graduateRecord`; a stored final form is never idle; the
  idle rule reads the Everstone only when an option is left. A full final form whose copy the old idle rule
  already passed on is checked too, so a save from before this graduates it.
  **Guards:** `BoxGraduationTests` (graduation, copy hand-off, short of XP at level 100, Everstone on both sides,
  one notice for two, the copyless old-save line). Disabling the Box graduation fails 6 tests; dropping the
  hand-off fails 6; checking holders only fails the old-save test.
  **Now:** the Exp. Share is gone and every party Pokémon grows, so the rule covers stored lines in the party, and
  a full final form outside it. `BoxGraduationTests` keeps the graduation, short-of-XP, Everstone, one-notice and
  outside-the-party cases; the copy hand-off cases left with the item.
- **An Exp. Share in the Bag waited on an event that might never come.** Only a stuck move-on put a bag copy on a
  candidate, so a bought copy, one bagged when no candidate existed, or one a graduated holder gave back stayed in
  the Bag. A stored final form short of graduation XP was not a candidate either (`storedXPLeft` needed a next
  planned step), so once its copy left it could never get one back and never graduate in the Box.
  **Why it slipped:** the periodic check only starts when `hasExpShareWork` sees a holder or a full copyless final
  form, and the tests called `checkExpShareEvolution()` directly, which skips that gate. A new kind of work added
  inside a gated pass also needs the gate to see it.
  **Fix:** the periodic pass gives each bag copy to the closest candidate (gate: auto move-on on and a copy in the
  Bag); a stored final form counts with the XP left to graduation. A Pokémon the player took a copy off by hand
  (`expShareTakenOff`) is skipped by every automatic move until the player attaches one again. A copy on the
  Pokémon move-on raises passes to the next closest instead of idling. An Everstone keeps a stored line out unless
  its loaded line shows no step left; an old save's plan can end mid-line, so the last planned form alone isn't
  proof.
  **Guards:** `BagExpSharePassTests`. The gate test runs through `checkEvolutionGate()`; dropping the new gate term
  fails it while the direct-call tests pass.
  **Now:** the item and `BagExpSharePassTests` are gone. The gate lesson stays: the periodic pass starts on
  `hasPartyGrowthWork`, and `BoxGraduationTests` runs its two first-check cases through `checkEvolutionGate()`.
- **An evolution spends what the new form names, not only what the open path asked for.** Milotic opens by 60 pets
  in the app but names a held Prism Scale for its trade step. A Feebas holding a Prism Scale evolved by pets and kept
  the scale, so the player saw "I gave it the item, it evolved, the item wasn't used". Slowking had the same split
  (Galarica Wreath path, King's Rock trade). The graduate path also cleared the held item by `profile.instanceID`
  while `heldItems` is keyed by the dex id.
  **Why it slipped:** the spend walked the requirements of the path that opened, and every held-item test evolved
  through a `.holds` path, where the path and the item agree.
  An old save that planned through a held-item trade step (Onix → Steelix) also grows there with an empty path.
  **Fix:** `EvolutionRule.heldItemsUsed` (every `.holds` item plus the trade item) is spent on every way in: raised,
  graduate, Box, stone. The trade item is skipped for a forme the trade is not open to (`heldItemsUsed(by:)`): a
  Galarian Slowpoke using the Wreath keeps its King's Rock. A one-time load pass (`leftoverEvolutionItemsReturned`) returns an evolution item with no
  battle use from a Pokémon past the step that names it.
  **Guards:** `EvolutionItemSpendTests`; its sweep tests pin the rules whose path differs from their item to {199, 350}
  and the trade-only item steps to the 14 held-item trades, so a new one has to be looked at.
- **Hard-coded balance numbers in tests hide which scale they assume.** Removing the difficulty slider moved every
  threshold and price ÷10. Some 80 assertions across 31 tests still held the old ×10 literals (25M stages, 100M candy
  prices, 1M egg). Some tests passed only because of the old ratio between two numbers: "one candy advances at most
  one stage" held only while a 20M candy was smaller than the 25M smallest stage. At the new scale a candy graduates
  a whole common line, and nothing tested it.
  **Sweep:** build test fixtures from `PokemonBalance` (`phaseThreshold`, `graduationTotal`, `Price.*`,
  `RareCandy.xp`), not from literals. When a test's claim depends on a ratio (candy vs stage), pin the ratio's case
  for each rarity, or name the rarity the test relies on.
- **An official value is not a balance guarantee.** The draw weight was PokéAPI's `capture_rate`, on the assumption
  that legendary lines have low ones. Necrozma, Eternatus and Terapagos have 255, so they hatched as often as
  Caterpie. **Why the tests never noticed:** every draw test used rates it chose itself; none read the real value of
  a single line. **Fix:** `SpeciesGrades` is our own table of all 540 base lines, the grade alone sets the weight, and
  `capture_rate` is no longer fetched. **Rule:** a rule we assume about upstream data is checked against every row,
  or the data is ours. Guard: `SpeciesGradeTests` (each line once, flagged legendaries are legendary, the plain-egg
  shares). A saved Pokémon keeps its stored grade for growth; screens read `shownRarity`, so one species never
  shows two grades.

## 외부 로그·사용량 소스

- **토큰 파일 파서는 외부 도구의 실제 직렬화 구조체(중첩 객체)를 반영해야 한다.** `jetski-standalone-oauth-token`
  파일에서 `json["token"]`은 단순 문자열이 아니라 `{"access_token": "...", "refresh_token": "...", "expiry": "..."}`
  형태의 중첩 객체다. 기존 `readTokenFile`이 `json["token"] as? String`만 처리하여 유효한 토큰 파일이 있어도
  항상 파싱에 실패했다. 백그라운드 자동 폴은 키체인 상호작용을 차단(`allowKeychainPrompt: false`)하므로
  파일 파싱이 실패하면 갱신이 중단되었고, 수동 갱신 시에는 키체인 암호 프롬프트가 발생했다(macOS 키체인은
  Antigravity CLI가 새 토큰을 쓸 때 `security add-generic-password -U`로 ACL을 초기화해 "항상 허용"이 지워짐).
  해결: `readTokenFileCredential`에서 `parseCredential`을 재활용하여 중첩 객체(`access_token`),
  문자열 토큰(`token`), 최상위 `access_token`을 모두 수용하고 `refresh_token`을 통한 자동 갱신을 지원한다.
  Google의 네이티브 앱 OAuth 가이드에서는 `client_secret`이 선택 사항으로 기술되어 있으나, Antigravity
  클라이언트는 갱신 시 `client_secret`을 요구하는 클라이언트 고유 제약(`client-specific requirement`)이 있어
  함께 전송한다. 또한 만료 직전(near-expiry) 계정 전환 시 이전 계정 캐시로 잘못 폴백하지 않도록 동일 출처
  검증(`isSameSourceCredential`)을 통해 같은 계정의 갱신 캐시만 디스크의 만료 토큰보다 우선 유지한다.
  가드: `testAntigravityAutoPollReadsNestedTokenObject`·`testAntigravityAutoPollPicksUpNestedTokenSwitch`·`testNearExpiryAccountSwitchDoesNotFallBackToPreviousCachedAccount`·`testExpiredFileRefreshesAndSubsequentPollRetainsRefreshedToken`.

- **토큰 파일 검색 경로는 지원하는 외부 에디션의 실제 저장 위치를 전수 포함해야 한다.** `LocalAntigravityUsageReader`는
  `antigravity`, `antigravity-cli`, `antigravity-ide` 세 경로를 모두 지원하지만, `AntigravityTokenCache.defaultTokenFileURLs`는
  `jetski-standalone-oauth-token`과 `antigravity/` 하위 경로만 탐색하여 공식 CLI(`agy`)가 기본 저장하는
  `~/.gemini/antigravity-cli/antigravity-oauth-token`을 누락했다. 유효한 토큰 파일이 디스크에 있어도 탐색되지 않아
  백그라운드 자동 폴이 `keychainInteractionNotAllowed`로 매 분 실패했고, 한도가 stale 상태가 되어 사용자가
  "Actualiser(갱신)"를 누를 때마다 macOS 키체인 암호 프롬프트가 강제되었다. 또한 `disableKeychainAccess` 토글 시
  토큰 파일 존재 여부와 무관하게 한도 조회를 중단하던 문제가 있었다.
  해결: `defaultTokenFileURLs`에 `antigravity-cli`, `antigravity-ide`, `antigravity-oauth-token`,
  `ANTIGRAVITY_TOKEN_FILE` 환경변수 및 앱 상태 경로를 전수 등록하고, `hasTokenFile`을 제공하여 키체인이
  비활성화된 상태에서도 토큰 파일 기반 무프롬프트 자동 갱신을 보장한다.
  가드: `testDefaultTokenFileURLsIncludeCLIAndIDEPaths`·`testHasTokenFileReflectsDiskPresence`·`testRegisteredNamesCoverEveryProviderOverride`.

- **append-only SQLite watermark 루프를 프로바이더마다 복사하지 마라.** Cursor 와 Copilot 이
  같은 `didReset` / `highWater == 0` 규칙을 두 벌로 들고 있으면 한쪽만 고친 수정이 다른 쪽에 남는다
  (#157). 루프는 `scanIncrementalStores` 한 곳, 포맷만 콜백. 회귀는 공유 헬퍼 테스트 **그리고**
  Copilot-only / Cursor-only 각 경로(A\|\|B 의 B 단독)를 모두 밟아야 한다.
- **리뷰 라운드가 끝나지 않는 건 리뷰어 탓이 아니라 형제 인프라를 우회한 탓이다.** Aside 프로바이더는
  `LocalAdditionalUsageCache` 를 안 타고 리더를 직접 완결해서 독립 리뷰가 3라운드 이어졌다(2026-09-10):
  1라운드 파서·루트 스냅샷, 2라운드 0토큰 턴·실패를 `[]` 로 접기, 3라운드 세션 삭제 감소·영구 실패
  throw. 뒤의 두 라운드 지적은 앞 라운드 *수정*이 만든 것이고(아래 항목), 캐시를 탔으면 부류 자체가
  없었다. 규칙: 새 소스는 캐시 위에서 시작(`provider-extension.md`), 리뷰가 두 번째 라운드에서도
  medium 을 내면 개별 fix 를 멈추고 "형제와 다른 경로가 어디냐"를 먼저 묻는다.
- **실패 처리를 고칠 때는 소비자(`UsageStore.refresh`)의 세 가지 결과 처리를 먼저 읽는다.** throw →
  `failedIDs`/`lastErrorDescription` + `lastUpdated` 정지(앱 전체), nil → 스냅샷 제거("안 썼음"),
  enrichment OK=false → 이전 값 유지. Aside 에서 스킵을 `[]` 로 접어 BUSY 한 번에 탭이 사라지고
  주/월이 0 으로 덮였고(2라운드), "전부 실패면 throw" 로 고치자 `no such table` 같은 영구 조건이
  매 리프레시 throw 해서 다른 프로바이더 숫자는 갱신되는데 "Updated 5 hours ago" 가 굳었다(3라운드).
  최종 결정: 캐시 위의 로컬 소스 리더는 **throw 하지 않는다** — 못 여는/못 읽는 DB 는 스킵하고,
  전부 실패면 `[]` 를 돌려 `dedupKeepMax(existing + loaded)` 가 이전 값을 유지한다(캐시가 무효화될
  때까지 — Settings 저장·월 경계·재시작). 회귀 테스트는 **소스 텍스트가 아니라 캐시를 실제로
  통과**시킨다: `LocalAdditionalUsageCache(asideRootsOverride:clock:)` + `LocalAsideProvider(cache:)` 로
  30초 엔트리를 clock 으로 넘겨 두 번째 스캔이 정말 `existing` 과 병합하는지 본다(`AsideUsageTests`).
  소스 텍스트 검사로 병합을 "고정"했던 첫 버전은 리뷰에서 걸렸고, 행동 테스트로 바꾸자마자
  세션 삭제를 "DB 재생성"으로 오판하는 `MAX(id)` 리셋 감지 버그를 첫 실행에서 잡았다(2026-09-10).
- **이전 코드의 opt-in 플래그를 옮길 때 형제가 왜 안 켰는지 먼저 본다.** Aside 를 캐시로 옮기며
  원본의 `includeModels: true` 를 그대로 가져갔는데, `sessions.model` 은 세션의 *현재* 모델이라
  캐시가 다시 채워질 때마다(무효화·월 경계·재시작) 이전 턴 전부가 새 모델로 재분류된다. 이 옵션은
  per-turn 모델이 기록되는 Pi 만 켠다. 회귀: provider 경유 `fetchDaily()?.models == nil`.
- **파싱 뒤에 걸린 필터는 출력을 줄이지 일을 줄이지 않는다.** `modifiedSince` 가 호출부에선
  스캔 창처럼 보이지만, 행 watermark 가 있는 리더에서만 창이다. 통문서 저장(Kiro 가 대화 JSON 을
  제자리 재기록)은 창을 파싱 *뒤에* 적용해서 읽기·`jsonObject` 비용이 그대로다(실측 30×80턴:
  리턴 0건도 37ms). watermark 를 못 쓰면 싼 게이트는 파일 자신의 signature 다 — 이미 있는
  `LocalAntigravityUsageReader.signature` 를 재사용한다(`.db`/`.sqlite3` + `-wal`, `-shm` 제외).
  첫 스캔은 기록된 signature 가 없어 건너뛰지 않고, 실패한 open 은 슬롯을 차지하지 않는다.
  `.kiro` 캐시는 `existing + loaded` 를 병합하므로 빈 스캔은 캐시를 지우지 않는다.
  signature 는 process-lifetime 맵이 아니라 `Cached` 의 `kiroSignatures` 로 entries 옆에 둔다 —
  month-key 가 바뀌면 `previous` 가 nil 이라 skip 도 같이 죽는다. skip 이 `existing` 없이
  남으면 `[] + []` 로 주/블록 합계가 0 이 된다(#179). (#178)
- **외부 로그 포맷은 *상위 소스의 writer* 로 검증한다 — 내 픽스처는 증거가 아니다.** 새 프로바이더 파서를
  쓸 때 "이렇게 생겼을 것"으로 픽스처를 만들면 파서와 픽스처가 같은 오해를 공유해 테스트가 전부 통과하면서
  실사용은 0 을 표시한다(#133: 봉투 래퍼 키를 `update` 로 봤으나 실제는 `params`, `timestamp` 는 ISO 문자열이
  아니라 Unix `u64` 초 — 실제 라인은 한 건도 안 잡혔다). 순서: ① 업스트림에서 *쓰는* 코드(직렬화 구조체·serde
  계약 테스트)를 열어 키·타입·의미를 확정 ② 그 계약으로 픽스처 작성 ③ 가능하면 실파일 1건 캡처. 특히
   **같은 스펠링이 표면마다 의미가 다를 수 있다**(Grok `inputTokens`=캐시 포함 durable wire vs `input_tokens`=캐시
   제외 헤드리스 투영) — 별칭으로 합치면 캐시분을 두 번 빼거나 두 번 더한다.
- **외부 도구의 새 저장 테이블은 기존 테이블과 공존할 수 있다 — V2 writer 를 확인한다.** OpenCode V2 는
  assistant 사용량을 `session_message` 에 쓰고, 이전 `message` projection 만 읽던 PokeTokenBar 는 업데이트 뒤
  새 세션 사용량을 놓쳤다. 예전 테스트는 `message` 만 만든 fixture 였기 때문에 파서 회귀로 보이지 않았다.
  V2 에선 indexed `time_created` 로 최근 assistant 행을 읽고, nested `model` 과 분리된 `reasoning` 을 매핑하며,
  두 세대 테이블을 합쳐도 message ID 로 dedup 한다. 외부 도구의 저장 형식이 바뀌면 예전 projection 이 남아
  있다는 이유로 새 writer 도 계속 그 테이블을 채운다고 가정하지 않는다. 가드:
  `testOpenCodeReadsV2SessionMessagesAndMergesLegacyUsage` — 두 테이블 동시 존재, 새 V2 assistant 형식,
  비사용자 데이터 행 제외, reasoning 합산, V1 이력 병합을 함께 고정한다.
- **스토리지 컷오버는 옛 파일명만 보면 커스텀 루트도 0이다.** 업스트림이 `data.sqlite3` 에 쓰기를
  멈추고 `~/.kiro/sessions` JSONL 로 옮겼는데, 리더가 루트마다 sqlite 만 열면 Settings 의
  `~/.kiro` 추가 폴더가 no-op 가 되고 최근 사용량이 0 으로 보인다(#236). 규칙: ① 기본 루트 목록에
  *새* 레이아웃 경로를 넣는다 ② 커스텀 루트는 레이아웃으로 분류해 스캔한다(`data.sqlite3` 존재 여부로
  폴더를 버리지 마라) ③ 옛 스토어는 폴백으로 남긴다 ④ 픽스처는 writer 계약(실파일에서 뽑은
  envelope — tokscale/codeburn 의 Kiro 파서 테스트). 같은 파일에 크레딧 필드가 있어도 달러가 아니면
  `reportsCost` 를 켜지 마라. 가드: `testExtraRootFindsJsonlSessionsWithoutSqlite`·
  `testCliJsonlSessionIsReadFromWriterShapedEvents`·`testV3MessagesJsonlSessionIsRead` —
  JSONL 스캔을 끄면 이 셋이 빨개져야 한다(헬퍼 복사본이 아니라 프로덕션 `kiroEntries`).
- **A valid event envelope does not guarantee complete content-block coverage.** Kiro CLI
  2.25.0 JSONL contains `toolUse.data.input`, `toolResult.data.content` (nested `text`/`json`),
  and `thinking.data.text`, but the reader accepted only `kind=text`. Tool-heavy sessions
  therefore lost both current content and the history resent in later turns. Existing CLI
  fixtures contained only text; the separate v3 tool-call test did not exercise this path.
  Dispatch known block kinds, reusing the existing JSON-value byte estimate for arguments
  and JSON results. Do not traverse the entire event: IDs, thinking signatures/redacted data,
  images, and the duplicate `ToolResults.data.results` bookkeeping are not additional text.
  `KiroContentBlockTests` uses synthetic writer-shaped blocks to cover input/output routing,
  tool-only responses, UTF-8/nested JSON, cross-day history, Clear, late-result rescans and
  keep-max deduplication. Kiro's entries/signatures are memory-only, so no disk-cache version
  changes are needed. This fixes missing content, not the estimator's existing limitations:
  bytes/4 and per-prompt history are not authoritative per-request/billed token counts.

- **Antigravity의 생성 시각은 `gen_metadata` 한 곳에 고정돼 있지 않다.** 구 포맷은
  `chat_start_metadata.created_at`에 시각을 넣지만, 현재 포맷은 그 필드를 비우고 `steps.metadata`에
  타임스탬프를 둔다(`8 finished_at`, 없으면 `1 created_at`). 토큰 필드는 유지되므로 `gen_metadata`만
  읽으면 오늘 사용량이 통째로 `nil`이 된다. 연결은 네 단계다: 구 포맷의 직접 시각 → `response_id`
  1:1(`steps.metadata` 의 `9.11`) → 같은 `execution_id`(`12`) 안에서의 등장 순서 → 스토어 mtime.
  **행 순서(`idx`)로 잇지 마라** — `gen_metadata.idx` 는 자기만의 조밀한 수열이라 같은 대화 안에서도
  `steps.idx` 와 분 단위로 어긋난다. mtime 이 최후수단인 이유는 스토어 하나에 값이 하나뿐이라
  대화의 앞선 날들을 마지막 기록일로 끌어오기 때문이다(실측: 신포맷 스토어 10개에서 11,523,909 토큰이
  하루 뒤로 이동하고 원래 날짜는 0이 됐다).
  **`steps` 는 종류를 가리지 않고 전부 읽는다** — 쿼리에 `step_type` 조건이 없다. `execution_id` 를 가진
  행은 generation 이 아니어도 순서 대응 후보 목록에 들어가므로, 3단계는 그 실행의 다른 step 시각을
  집어갈 수 있다(합성 스토어로 확인). 실제 스토어에서 이 혼입이 얼마나 되는지는 **아직 측정되지 않았다** —
  근거는 `created_at` 이 남아 있는 스토어와 대조해 ~2분 이내라는 것뿐이다. 좁히려면 `step_type` 값을
  실데이터로 먼저 확정하라: 테스트 픽스처의 `steps` 에는 그 컬럼 자체가 없어, 실측 없이 조건만 넣으면
  스토어를 통째로 못 읽는 쪽으로 무너진다. 회귀 가드는
  `testCurrentGenerationFormatUsesStepMetadataTimestamp`·`testTheJoinIsTheExecutionIdAndNotTheRowIndex`·
  `testStepTimesAreHandedOutInOrderWithinAnExecution`·`testStoreMtimeRemainsTheLastResort`.
- **usage 필드 이름만 보고 버킷을 합치지 마라 — 상위 writer/type 계약의 포함 관계를 확인한다.** Pi의
  `reasoning` 은 별도 output이 아니라 `output`의 부분집합인데 Gemini 원본의 별도 `thoughts` 처리와 같은
  방식으로 더하면 실사용량이 두 번 집계된다. 반대로 provider가 `thoughts`를 아직 output에 접지 않았다면
  빼면 안 된다. 회귀 픽스처는 `input + output + cacheRead + cacheWrite == totalTokens` 같은 **writer의
  불변식**을 함께 고정하고, 매핑을 고치면 해당 provider cache parser version을 올려 기존 blob도 재파싱한다.
- **breakdown 이 비고 `total` 만 남은 이벤트는 "무조건 total 신뢰"도 "무조건 0"도 틀리다.** Codex
  `last_token_usage` 가 성분 전부 0 이면서 `total_tokens` 만 채운 턴이 있다(#278, ~2.5%). 그 total 이
  세션 전체와 같거나 cumulative 도 total-only 이거나(또는 직전 대비 cumulative.total 이 증가)하면
  실사용이라 Entry 에 넣어야 하고, fork post-replay 의 zero-context 턴
  (`Fixtures/CodexFork/child.jsonl` L11: cumulative 성분은 채워져 있고 last.total 만 고아)은
  cumulative 성장에 안 들어가므로 0 으로 남겨야 한다. 가드:
  `testCodexTotalOnlyLastUsageCountsWhenItMatchesSessionTotal`·
  `…WhenCumulativeIsAbsent`·`…WhenCumulativeGrew`·
  `testCodexUnchangedCumulativeWithDifferentLastVectorIsPreserved`·
  `testCodexManualForkFixtureKeepsOnlyPostReplayUsage`. 매핑 변경 시 `codexParserVersion` 을 올린다.
- **패밀리 단가 폴백은 "같은 패밀리 = 같은 네 단가"가 깨지는 순간 틀린다.** Fable 5.1 은
  input/output/cache-write 는 Fable 5 와 같고 cache-read 만 $1.00 → $0.25 로 바뀌었는데,
  `contains("fable")` 폴백이 Fable 5 단가를 적용해 캐시 위주 세션 비용을 4× 로 부풀렸다(#277).
  패치·마이너가 단가 한 칸만 바꿀 수 있으면 **정확 매칭 행을 표에 추가**하고, 폴백이 우연히 맞는
  모델(예: `claude-opus-5` → opus 폴백)은 건드리지 않는다. 가드: `testPricingExactAndFallbackAndZero`
  의 `claude-fable-5-1` cache-read $0.25 단언.
- **폴백을 제거하는 것은 그 폴백이 덮던 *모든 입력*에 대한 동작 변경이다 — 지우기 전에 그 입력을 열거하라.**
  #289 가 `contains("opus")` 류 패밀리 폴백을 없앨 때(그 자체는 #277 때문에 옳다) 폴백으로만
  가격이 매겨지던 `claude-opus-5`·`claude-sonnet-5` 의 정확 매칭 행을 넣지 않아, 현행 세대 Claude
  사용량 전체가 `estimatedCost == nil` → `CostCoverage.unavailable` → 비용란이 "계산 불가" 로
  비었다(#303, v2.5.4 로 출시됨). 바로 위 항목이 "폴백이 우연히 맞는 모델은 건드리지 말라" 고
  경고해 뒀는데도 폴백만 지워졌다. 규칙: 폴백 삭제 PR 은 **삭제 전 그 폴백에 걸리던 모델 식별자를
  실제 로그에서 grep 해 열거하고**, 각각에 정확 매칭 행을 같은 커밋에 추가한다.
- **"미지 입력 → nil" 을 단언하는 테스트는 신규 현행 모델이 미지로 떨어지는 순간 결함을 *정답으로
  고정한다*.** #289 는 `XCTAssertEqual(ModelPricing.rate(for: "claude-opus-5"), .zero)` 를 남겼고
  (`testPricingExactAndFallbackAndZero`), 그래서 스위트는 #303 을 잡기는커녕 초록으로 보증했다.
  line coverage 도 무력하다 — `.unavailable` 분기는 기존 테스트가 이미 실행하므로 게이트를 통과한다.
  대칭 가드가 필요하다: 미지 이름이 값을 빌리지 않는지(`testUnknownNamesNeverBorrowFamilyPrices`)
  **와** 실제로 로그에서 읽히는 현행 식별자가 전부 가격을 갖는지
  (`testModelsReadFromProviderLogsAreAllPriced`) 를 둘 다 단언한다. 미지로 남겨 두는 단언에는
  **아직 출시되지 않은** 이름만 쓴다(`claude-opus-6`), 현행 세대 이름은 절대 쓰지 않는다.
- **새 provider를 추가할 때 reader/cache만 연결하면 Settings의 custom-root contract가 조용히 빠진다.** `CustomScanRoots`는
  provider별 `curatedRoots(for:)`와 실제 reader의 `CustomScanRoots.storedValue(for:)` 조회를 모두 registry로
  취급한다. Pi 추가 때 reader/cache/provider는 등록했지만 이 두 지점을 빠뜨려 CI의
  `testEveryRegisteredProviderConsultsItsOwnCustomScanRootsKey`가 `pi`만 잡았다. 회귀는 provider id 전체를
  소스 스캔하는 테스트를 유지하고, 새 provider마다 curated default와 runtime union을 함께 추가한다.
- **사용량 소스의 "복사·재기록" 경로를 먼저 찾아라 (이중집계·재날짜화).** 세션 fork·재생·서브에이전트는 같은
  지출을 여러 파일에 남기거나 시각을 다시 찍는다. 규칙: ① dedup 키는 *턴 자체* 의 전역 유일 id(파일·세션 경로를
  섞지 마라 — 복사본이 별건이 된다) ② 시각은 *기록* 시각이 아니라 *턴* 시각(fork 는 봉투 timestamp 를 새로
  찍는다 → 주/월 합계가 포크 시점으로 몰린다) ③ 부모에 접혀 들어오는 자식(서브에이전트) 세션은 제외.
  다중 계정 귀속에서는 dedup 된 턴이 발견된 **모든 세션 id를 보존**하고, 턴 시각 이전의 프롬프트가 있는
  원본 세션을 우선한다. 분기 세션의 미래 프롬프트로 과거 턴을 귀속하지 않는다. 회귀 가드는 같은 턴의
  원본·분기 복사본을 양쪽 입력 순서로 넣어 합계 1회와 동일한 원본 계정 귀속을 함께 단언한다.
- **로그 루트는 한 곳이 아니다.** Claude 사용 로그는 CLI 기본 위치 말고도 `CLAUDE_CONFIG_DIR`(콤마 다중),
  XDG 스타일 `~/.config/claude/projects`, 그리고 Claude Desktop 임베디드 세션(`local-agent-mode-sessions`/
  `claude-code-sessions` 아래 세션마다 자체 `.claude/projects`)에 남는다. 루트 추가는
  `LocalUsageReader.claudeProjectRoots` 한 곳에서만 한다. 임베디드 루트 탐색은 `.claude` 가 **hidden** 이라
  `skipsHiddenFiles` 를 켜면 조용히 0건이 된다 — 회귀 가드
  `testEmbeddedRootsFindHiddenClaudeProjectsDirs` 가 그 브랜치를 밟는다.
- **커스텀 스캔 루트는 기본 루트에 더하기만 한다.** 사용자가 지정한 조상 경로(`~`, 홈 폴더)를
  `normalizedRoots` 에 넣으면 짧은 쪽이 이기고 기본 `~/.claude/projects` 가 접혀 사라진다.
  `jsonlFiles` 는 `skipsHiddenFiles` 를 쓰므로 살아남은 `~` 은 `.claude` 아래로 내려가지 않고
  합계가 조용히 0 이 된다(#162-B). 가드: `testAncestorCustomRootDoesNotEvictCuratedDefault`.
  `skipsHiddenFiles` 자체는 건드리지 않는다. 저장 키는 `customScanRoots.<providerID>` —
  공용 키에 Claude 전용 값을 넣으면 일반화할 때 마이그레이션이 생긴다(#162-C, #177).
  조상 판정은 `extra + "/"` 접두사만으로 부족하다 — 커스텀이 `/` 이면 접두사가 `"//"` 가 되어
  기본 루트를 안 접는 대신 **디스크 전체를 스캔**한다. `/` 는 모든 경로의 조상으로 취급하고 버린다.
  Codex 세션-id 인덱스는 **모든 루트를 모은 뒤에** 한 번만 prune 하고, parent-closure 도
  루트 합집합 위에서 한 번만 확장한다. 루트마다 확장하면 커스텀 폴더의 fork 가
  `~/.codex/sessions` 의 부모를 못 보고 replay 를 이중 집계한다.
  OpenCode/Hermes/Cursor/Copilot/Kiro 의 30초 엔트리 캐시는 저장 시 `invalidateScanCache` 로
  비운다 — Claude 의 300초 루트 캐시만 비우면 추가 폴더가 TTL 동안 안 보인다.
- **GUI 앱은 셸 환경을 상속하지 않는다 — 환경변수로 설정되는 경로는 셸에 물어봐야 한다.** Finder/launchd 로
  뜬 `.app` 의 `ProcessInfo.processInfo.environment` 에는 `~/.zshrc` 의 export 가 없다. 그래서
  `CLAUDE_CONFIG_DIR` 같은 값을 프로세스 환경에서만 읽으면 **CLI·`swift test` 에서는 통과하고 배포된 앱에서만
  0 을 표시**해 재현이 안 된다. 레포에 이미 같은 부류의 해법이 있다(`BinaryLocator.shellResolve` 가 PATH 때문에
  `zsh -ilc` 를 띄운다) — 새 환경변수도 `BinaryLocator.shellEnvironmentValue` 로 조회한다. 단 셸 spawn 은
  실측 ~0.44s 라 **프로세스 생애 1회만**(`static let` lazy) 캐시하고, 주기적으로 갱신되는 캐시(TTL)에 묶지 마라 —
  그 값을 안 쓰는 대다수 사용자까지 갱신마다 비용을 문다.
- **위 규칙이 문서에만 있으면 다음 프로바이더가 그대로 어긴다 — 조회 지점을 하나로 모으고 테스트로 막아라.**
  실제로 그렇게 됐다: 규칙을 적어 둔 뒤 추가된 `OPENCODE_DATA_DIR`·`HERMES_HOME`·`COPILOT_HOME`·`GROK_HOME`
  네 개가 전부 `ProcessInfo.processInfo.environment` 직독으로 들어왔고, 해당 사용자는 배포된 앱에서만 조용히
  적은 숫자를 봤다. 원인은 구현이 아니라 **강제 수단의 부재**다 — 산문 규칙은 새 파일을 리뷰할 때만 작동한다.
  이제 조회는 `UsageEnvironment` 한 곳이고(이름은 `UsageEnvironment.names` 에 추가),
  `testNoProviderReadsUsageLocationEnvDirectly` 가 `Sources/` 를 스캔해 직독 지점을 실패시킨다(허용 목록은
  사용자 override 가 아닌 것만 — `SHELL`·`PTB_STATE_DIR` 등). 조회는 **이름 수와 무관하게 spawn 1회**로 묶는다
  (`shellEnvironmentValues`) — 이름마다 띄우면 프로바이더가 늘수록 기동이 그만큼 느려진다.
  프로세스 환경에 전부 있으면 셸을 아예 안 띄우는 분기도 함께 가드한다(`…SkipsShellLookup`).
  `export FOO=` 처럼 **빈 값은 미설정으로** 취급한다 — 값으로 받으면 없는 경로를 스캔하고 조용히 0 이 된다.
  **`UsageEnvironment.value("X")` 만 있고 `names` 에 `X` 가 없으면 영원히 nil 이다.** Kiro 는
  `environmentPaths("KIRO_CLI_HOME")` 로 읽고 있었는데 이름이 레지스트리에 없어, 셸에 export 해 둔
  값이 GUI 앱은 물론 프로세스 환경에서도 안 보였다. 같은 스윕에서 `CURSOR_DATA_DIR` 도 같은 구멍.
  가드: `testSourceLiteralEnvKeysAreAllRegistered` 가 Sources 의 `environmentPaths("X")` /
  `UsageEnvironment.value("X")` 리터럴을 `names` 와 대조한다(#236).
- **디렉터리 탐색은 깊이만 막으면 폭이 안 막히지만, 이름 기반 가지치기는 더 위험하다.** 깊이 가지치기는
  `> maxDepth` 가 아니라 `>= maxDepth` 에서 걸어야 한 단계 더 내려가지 않는다(전자는 상한+1 까지 방문).
  깊이 상한은 **실제 레이아웃 깊이를 테스트로 고정**하고 여유를 둔다 — 경계에 붙여 두면 상위 소스가 한 단계
  중첩하는 순간 조용히 0건이 된다(`testEmbeddedRootsDepthBoundaryMatchesRealLayoutWithHeadroom`).
  **이름으로 가지치는 목록에는 사용자 작업 트리가 될 수 있는 이름을 절대 넣지 마라** — 이름 하나가 *조상*
  으로 걸리면 그 아래 전부가 사라진다. 실측 회귀: 폭을 줄이려고 `uploads`·`outputs`·`build`·`target` 을
  넣었는데, `uploads`·`outputs` 는 실제 세션 레이아웃에 존재하는 디렉터리고 그 안에서 돌린 Claude 세션은
  정당한 루트다 → 원래 고치려던 "조용한 0건"을 그대로 재생산했다. 목록은 패키지·VCS 내부처럼 사용자 코드가
  아닌 것만(`node_modules`·`.git`·`venv`·`.venv`) 두고, 폭 제어의 주 수단은 깊이 상한으로 둔다.
- **가지치기·필터 테스트는 양방향으로 단언하라.** "제외돼야 할 것이 제외됐나"만 보면 "포함돼야 할 것이 함께
  잘렸나"를 못 잡는다. 위 회귀가 정확히 그렇게 통과했다 — `testEmbeddedRootsDoNotDescendIntoBulkDirectories`
  는 `node_modules` 가 잘리는 것만 확인했고, 같은 목록이 정당한 루트를 자르는 건 아무도 안 봤다. 짝이 되는
  가드가 `testEmbeddedRootsFindRootsUnderWorkDirectoryNames` 다.
- **락을 쥔 채 외부 프로세스를 기다리지 마라.** 캐시 갱신 락 안에서 로그인 셸 spawn(최대 8초 대기)이나
  파일시스템 전체 탐색을 하면, `UsageStore` 가 taskGroup 으로 병렬 fetch 하는 다른 프로바이더까지 그 뒤에
  줄 선다. 결과가 idempotent 하면 **계산은 락 밖에서** 하고 락은 필드 대입에만 쥔다(경합 시 중복 계산이
  블로킹보다 낫다).
- **자식 프로세스 출력은 드레인하되, 드레인에 별도의 짧은 상한을 두지 마라.** 파이프 버퍼(64KB) 데드락을
  막으려 백그라운드 드레인으로 바꾸면서 세마포어에 2초 상한을 걸었더니, **종료를 무한정 기다리던 이전 동작에서
  값을 얻던 경우가 nil 이 됐다**(실측 회귀). 셸이 exit 해도 rc 가 띄운 백그라운드 잡(zsh-async·zinit turbo 등)이
  stdout write end 를 쥐고 있으면 EOF 가 늦게 온다 — 드레인은 **전체 타임아웃의 남은 예산**을 줘야 한다
  (실측: 고정 2초 → nil / 남은 예산 → 4.03초에 값). 그리고 포기할 땐 `handle.close()` 로 리더를 깨워라 —
  안 닫으면 `readDataToEndOfFile` 에 박힌 워커 스레드가 호출마다 하나씩 영구히 쌓인다(재시도가 타이머로
  반복되는 상주 앱에서는 하루 수백 개).
- **두 개의 완화책을 동시에 바꾸면 각각은 옳아도 조합이 회귀가 된다.** 이름 가지치기 목록을 줄이면서(정확성)
  깊이 상한을 함께 올렸더니(여유) 열거량이 수백 배로 뛰었다 — 각 변경은 단독으로는 무해했고, 폭을 잡던 것이
  이름 목록이었는데 그걸 줄이는 순간 깊이가 유일한 제어가 됐기 때문이다. 완화책을 조정할 땐 **어느 쪽이 실제로
  비용을 잡고 있었는지 측정**하고 한 번에 하나씩 바꾼다. 최종값은 측정으로 정한다(실측: 깊이 6=놓침,
  7=전부 찾음·방문 100, 8·9=방문 그대로 → 7 이 "놓치지 않는 최소값이면서 비용이 안 느는 지점").
- **`precondition` 은 릴리스 빌드에서도 앱을 죽인다 — 테스트 전용 시임을 지키는 데 쓰지 마라.** 잘못 써도
  결과가 "테스트가 엉뚱한 대상을 본다"에 그치는 실수를 SIGTRAP 으로 키운다(`-Ounchecked` 아니면 안 사라짐).
  도달 불가한 곳이면 더더욱 값이 없다. 우선순위를 주석으로 적거나, 애초에 잘못 쓸 수 없는 시그니처로 바꿔라.
- **하위 레이어 호출이 비싼 초기화를 트리거하지 않는지 보라.** 안내 문구 하나를 고르려고 부른 함수가
  `static let` 첫 접근 → 로그인 셸 spawn 을 유발해, 자동 폴링 경로의 actor 를 수백 ms~수 초 막을 수 있다.
  값이 필요한 쪽(그 값을 실제로 쓰는 경로)에서 초기화를 트리거하고, 부수적 분기에서는 싼 소스
  (`ProcessInfo.environment`)만 본다.
- **유닛 테스트가 로그인 셸을 띄우면 hermetic 하지 않다.** 프로덕션 진입점(`claudeProjectRoots`)을 테스트에서
  직접 부르면 개발자의 `.zshrc` 가 실행되고, 그 기기에 `CLAUDE_CONFIG_DIR` 이 export 돼 있으면 결과가 달라진다.
  주입 시임(`computeClaudeProjectRoots(configDirValue:home:)`)으로 판정하고, 실환경 확인은 일회성 프로브로
  분리한다.
- **경로 dedup 은 심볼릭 링크를 풀고 대소문자를 무시해야 한다.** `standardizedFileURL` 은 `..`·`.` 만 정리하고
  링크는 그대로 둔다. `~/.config/claude` → `~/.claude` 링크 같은 구성에서 같은 트리를 두 번 열거·파싱하게 된다
  (합계는 전역 dedup 이 지키지만 스캔 비용과 캐시 blob 은 두 배). `resolvingSymlinksInPath()` 로 풀고
  비교 키는 소문자로 — macOS 기본 APFS 는 대소문자를 구분하지 않는다.
- **테스트 시임이 프로덕션 브랜치를 단락시키지 않는지 확인하라.** 다중 루트 순회를 넣고 시임은 단일 루트만
  받게 두면(`claudeRoot.map { [$0] }`) 기존 테스트 전부가 루프를 1회로 단락시켜, 실제로 도는 코드는 무테스트로
  남는다. 새 브랜치를 만들면 **그 브랜치를 밟는 시임**을 같이 만든다(`LocalUsageCache(claudeRoots:)` +
  `testMultipleRootsAreScannedAndDedupedAcrossRoots`, 단일 루트 대조군 포함).
- **파일 밖 상태에 의존하는 판정을 파싱 캐시 안에서 하지 마라.** `LocalUsageCache` blob 은 그 파일의
  `(path, mtime, size)` 로만 무효화된다. 옆 파일(예: Grok `summary.json` 의 `session_kind`)로 결정되는
  포함·제외를 파서 안에서 하면, 근거가 나중에 바뀌어도 파일이 안 바뀌어 판정이 영구히 굳는다. 그런 판정은
  파일 선택 단계(`collect(include:)`)에 둬 매 새로고침 재평가되게 한다.
- **캐시를 붙이는 순간 "다음 새로고침이 다시 읽는다"가 공짜가 아니다.** 부분 읽기(SQLITE_BUSY·손상 페이지)를
  버리는 가드는 **재시도가 실제로 오는 경우에만** 가드다. TTL 시절엔 만료가 재시도를 보장했지만
  `(path, mtime, size)` 키로 바꾸는 순간 그 보장이 사라진다 — 실패 결과를 *현재* signature 아래 blob 으로
  넣으면 파일이 가만히 있는 한 그 소스는 영구히 "사용량 없음"으로 읽힌다. 규칙: ① 읽기 결과를 `[]`·`nil` 로
  접지 말고 **실패와 빈 값을 구분하는 값**으로 돌려라(`LocalAntigravityUsageReader.ConversationRead`)
  ② 일시적 실패는 캐시에 **쓰지 말고** 이전 blob 을 *옛 signature 그대로* 이어받아 다음 스캔이 다시 읽게
  하라 ③ 영구적 사실(기대 테이블이 아예 없는 파일)만 빈 값으로 캐시한다 — 안 그러면 대화가 아닌 DB 를 매
  새로고침 재오픈한다. 같은 이유로 **창(window) 필터를 캐시 단위 안에 굽지 마라**: blob 은 그 창보다 오래
  살아서 다음 날 조용히 행이 빈다. 캐시는 무필터로 담고 조립 시점에 좁힌다(`assemble(_:since:)`).
  회귀 가드: `testIncompleteScanKeepsThePreviousRowsUnderTheirOldSignature`·
  `testUnreadableStoreIsNotCachedAsAnEmptyConversation`·`testDatabaseWithoutTheExpectedTableIsCachedAsEmpty`.
- **캐시 무효화 키에 *내 읽기가 건드리는 파일*을 넣지 마라.** WAL 의 `-shm` 은 읽기 전용 커넥션도 read mark 를
  쓴다. 키에 넣으면 스캔이 방금 쓴 blob 을 그 스캔 자신이 무효화해 **히트율이 영구히 0** 이 된다 — 교체하려던
  TTL 보다 나쁘다. 커밋은 `.db`(체크포인트)나 `-wal`(append) 에 반드시 남으므로 키는 그 둘의 최신 mtime +
  크기 합이면 충분하고, 같은 이유로 창 판정에도 `-shm` 은 무의미하다(그것만 새롭다 = 누가 *읽었다*).
  그리고 **stat 은 읽기 앞에서** 한다 — 뒤에서 하면 읽는 중에 들어온 커밋이 이미 최신처럼 보이는 signature 에
  굳어 영영 안 읽힌다. 회귀 가드: `testShmChurnDoesNotInvalidateTheBlob`·`testWalCommitInvalidatesTheBlob`.
- **실패가 흔적을 안 남기면 "안 썼음"과 구분되지 않는다.** 외부 소스 리더가 실패를 `[]`/`nil` 로 접으면 사용량
  0 과 같은 값이 된다. 프로바이더별 탭이 붙은 뒤엔 숫자가 조금 낮은 정도가 아니라 **탭이 통째로 사라진다**
  (`UsageStore` 는 `today != nil` 이거나 활성 블록이 있을 때만 스냅샷을 만든다). 로그를 남기되 세 가지를 지켜라:
  ① **판정은 순수 함수로 분리** — `AppLog.write` 는 `AppEnv.isBundledApp` 가드로 xctest 에서 조기 return 하므로
  로그 파일을 보는 테스트는 아무것도 커버하지 못한다(§알림의 같은 규칙). ② **양을 묶어라** — 읽을 수 없는
  소스는 매 새로고침 다시 읽히므로(기본 2분 = 720회/일) 대상마다 한 줄이면 2MB 로그가 하루에도 여러 번
  회전해 크래시 이력을 밀어낸다. 스캔당 상위 N개만 이름을 남기고 나머지는 개수로 접는다. ③ **영구적 사실은
  로그하지 마라** — "이 파일엔 그 테이블이 없다"는 바뀌지 않으므로 영원히 반복된다.
  회귀 가드: `testIncompleteScanDropsTheConversationAndNamesTheReason`·`testLossLogNamesAFewStoresAndCountsTheRest`·
  `testDatabaseWithoutTheExpectedTableIsNotReportedAsALoss`.
- **크기 상한이 없는 사용자 파일을 통째로 읽지 마라.** `String(contentsOf:)` 가 파일 크기만큼, 뒤따르는
  `split` 이 다시 그만큼 저장소를 만든다. 라인 단위 `autoreleasepool`(#94)은 `JSONSerialization` 객체는
  배출해도 **원본 문자열과 split 저장소는 못 놓는다** — 실사용에서 21 GiB Codex rollout 하나가 앱 풋프린트를
  20 GiB 까지 밀어올렸다. 전환은 `FileHandle` 청크 스트림(`forEachCodexLine`)이고 두 가지가 핵심이다:
  ① **개행 분할은 바이트 `0x0A` 로** — UTF-8 연속 바이트는 모두 ≥`0x80` 이라 개행이 멀티바이트 시퀀스
  안에 들어갈 수 없어 청크 경계에서 문자가 깨지지 않는다. ② **청크마다 `autoreleasepool` 경계를 둔다** —
  `FileHandle` 이 bridge 한 `Data` backing 이 바깥 풀까지 살아남아, 청크가 작아도 파일 전체를 읽을 때까지
  RSS 가 누적된다. #94 에서 "스트리밍이 오히려 메모리를 악화시켰다"고 판정한 원인이 이 경계 부재였다 —
  **그 판정을 근거로 스트리밍 자체를 배제하지 마라.** 실측(실기기 rollout 59개·201MB·최대 103MB, release):
  peak RSS 416→66 MiB, 파싱 14.25→2.16s, 엔트리 출력은 바이트 동일. **prefilter 는 표현에 달렸다** —
  `String.contains` 는 grapheme 스캔이라 넣으면 느려지고, 같은 판정을 `Data.range` 바이트 탐색으로 하면
  이득이다("파싱 줄 수를 줄이면 빨라진다"가 표현에 따라 참·거짓이 갈리는 자리). 아직 통째로 읽는 곳:
  `parseClaudeFile`·`parseGrokFile`(`String(contentsOf:)`), `parseGeminiFile`(`Data(contentsOf:)`).
  **의도적 보류다** — 근거 없는 일괄 전환은 #94 를 반복하므로 프로바이더별 실측 뒤에 바꾼다. 도달 가능한
  부류이긴 하다(실기기 Claude jsonl 863개, 최대 90MB). 회귀 가드: `CodexLargeRolloutPerformanceTests` —
  **opt-in(`POKETOKENBAR_RUN_LARGE_PERF=1` / `scripts/perf-codex-large-rollout.sh`)이라 CI 는 돌리지 않는다.**
  자동으로 막히지 않으므로 이 부류를 건드리면 직접 돌린다. (#184)

- **2단계 갱신에서 파생 상태는 그 값을 *채우는* 단계 뒤에 기록한다.** 사용량 요약의 일별 원장을
  `snapshots = newSnapshots`(phase 1) 직후에 저장했더니, `monthDaily` 는 `fetchEnrichment`(phase 2)
  에서만 채워져 **설치 후 첫 갱신이 통째로 빈 요약**을 만들었다. 두 번째 갱신부터는 phase 1 이 이전
  스냅샷의 `prevMonthDaily` 를 이어받아 우연히 채워지므로, 단위 테스트도 손으로 앱을 열어보는 확인도
  통과한다 — 틀리는 건 첫 갱신 한 번뿐이라 눈에 띄지 않는다(개발 앱 defaults 에 키가 안 생긴 걸 보고
  발견). refresh 파이프라인에 새 파생 상태를 붙일 땐 그 입력이 phase 1/2 중 어디서 채워지는지 먼저
  확인하고, 회귀 가드는 **첫 refresh 한 번**으로 검증한다(`testTheFirstRefreshAlreadyFillsTheLedger`).
- **"없음"을 0 으로 접는 파서는 옵셔널 폴백을 죽인다 — Cursor 페이지네이션.** `hasNextPage(totalCount: Int?)`
  는 총계가 없으면 "꽉 찬 페이지면 계속" 으로 폴백하도록 짜였지만, 호출부가 `intValue(object["totalUsageEventsCount"])`
  를 넘겨 키가 없을 때 `nil` 이 아니라 `0` 이 들어갔다 → `page * 100 < 0` 이 거짓이라 1페이지(100건)에서
  멈추고 나머지 이벤트를 조용히 버렸다. 응답 키 자체를 세 가지(`usageEventsDisplay`/`usageEvents`/`events`)로
  받는 코드라 메타데이터 부재는 설계상 가정된 입력이다.
  **왜 못 걸렀나:** 폴백 테스트(`testHasNextPageWithoutMetadataKeepsPaginatingWhileFull`)가 `hasNextPage` 를
  직접 `totalCount` 생략으로 불러 통과했다 — 실제 루프는 그 인자를 항상 채워 넘기므로 *다른 경로*로 통과한
  false confidence.
  **수정:** `optionalIntValue` — 키 부재·NSNull·파싱 불가면 `nil`.
  **회귀 가드:** `testFetchFilteredEventsWithoutAnyPaginationMetadataKeepsPaginatingWhileFull` 가
  `fetchFilteredEventsForTesting` 으로 루프 전체를 돈다(총계 없음/있음 둘 다). 수정 전 `[1]`·100건으로 실패 확인.
  **스윕:** 이 파일의 다른 `intValue` 호출은 토큰 수라 0 이 올바른 기본값이다.

- **한도 창 구성은 플랜마다 다르다. 특정 창이 항상 온다고 가정하지 않는다.** Ultra 플랜은 5시간 세션 한도를
  없앴고, `oauth/usage` 는 `five_hour: null` 과 주간 창(`seven_day`, `limits[].weekly_all`)만 보낸다
  (2026-10-31 관측). 메뉴바는 Claude 대표 %를 `status.fiveHour` 로 고정해, 주간 66%가 있는데도 Claude 항목이
  통째로 사라졌다. Codex 는 창 길이와 무관하게 `primary` 를 써서 주간 창 하나뿐인 Pro 계정도 정상 표시됐다.
  **왜 못 걸렀나:** 메뉴바 테스트 픽스처가 전부 5h 창을 넣었고, #327 의 다중 계정 테스트는 "주간만 있으면 메뉴바에
  Claude 없음"을 오히려 기대값으로 고정했다. → 좁은 표면의 대표 창 선택은 `LimitStatus.headlineWindow`
  (5h 우선, 없으면 주간) 한 곳에서 하고 메뉴바는 그것만 읽는다. 팝오버 행·알림·캔디·경고는 이미 창별로
  nil 을 견딘다(스윕 완료). 회귀 가드: `UsageStoreTests.testMenuShowsTheWeeklyLimitWhenThePlanHasNoSessionLimit`·
  `testMenuPrefersTheSessionLimitOverTheWeeklyOne`·`testHeadlineWindowPicksTheSessionThenTheWeeklyWindow`,
  `AdditionalClaudeAccountsTests.testTheMenuToolTipOnlyNamesAnAccountBehindAShownPercentage`.

- **Cache that re-encodes the whole store on every refresh: write only what changed (append journal with checksum
  framing, compact at a size cap); an unchanged refresh must write 0 bytes.** Guard:
  `UsageCacheJournalTests/testRefreshWithoutChangesWritesNothing`.

## 빌드·도구체인

- **새 SDK에서 통과해도 CI의 AppKit Sendable 선언을 가정하지 마라.** 동시 캐시 로드 테스트가
  `Task { await SpriteLoader.image(...) }` 로 `NSImage?` 를 반환해 로컬 Swift 6.3.3에서는 통과했지만,
  CI의 Xcode 16.4/Swift 6.1.2에서는 `NSImage: Sendable` 이 unavailable이라 테스트 컴파일이 실패했다.
  **왜 못 걸렀나:** 로컬 최신 도구체인으로 전체 테스트와 경고 검증을 해도 CI SDK 호환성을 검증한 것은 아니다.
  → 포켓몬·아이템 두 동시 로드 테스트 모두 `Task<Void, Never>` 를 사용하고 이미지 결과는 `@MainActor`
  안에 보관한다. 객체 동일성 검증과 동시 요청은 유지하며, Sendable 우회 선언을 추가하지 않는다.
  회귀 가드: `SpriteImageCacheTests` 의 두 동시 로드 테스트와 `macos-15` CI의 테스트 컴파일.
  (CI 실패: 2026-09-10.)
- **SwiftUI `View`/`App` 경계는 `@MainActor` 를 명시한다.** Swift 6.3 은 `body` 밖의 `@ViewBuilder` helper·
  동기 클로저를 nonisolated 로 검사해, `@MainActor` `@Observable` store 접근이 수십 개의 오류로 연쇄된다.
  개별 프로퍼티에 `MainActor.assumeIsolated` 를 흩뿌리지 말고 UI 타입 선언 한 곳에 격리를 둔다.
  `SwiftUIIsolationTests.testEverySwiftUIViewAndAppIsMainActorIsolated` 가 새 View/App 선언 누락을 소스 스캔으로 막는다.
- **coverage profile producer와 consumer는 같은 LLVM toolchain이어야 한다.** Homebrew Swift 6.3 이 만든
  `default.profdata` 를 구형 Xcode의 `xcrun llvm-cov` 로 읽으면 `unsupported instrumentation profile format
  version` 으로 테스트 성공 뒤 게이트만 실패한다. `test-gate.sh` 는 현재 `swift` 실경로 옆의 `llvm-cov` 를
  우선하고, sibling이 없는 Apple toolchain에서만 `xcrun --find llvm-cov` 로 폴백한다.
- **배포 바이너리는 빌드 호스트 아키텍처를 따라가지 않게 명시적으로 universal 로 만든다.** v2.5.4 는
  `build-app.sh` 의 아키텍처 미지정 `swift build -c release` 가 Apple Silicon 호스트의 arm64 만 패키징해,
  README 가 지원한다고 적은 Intel Mac 에서 `bad CPU type in executable` 로 실행조차 안 됐다(#358).
  **왜 못 걸렀나:** CI·로컬 테스트·release.sh 게이트 모두 arm64 호스트에서만 돌아 결과 바이너리의 아키텍처를
  확인하는 단계가 없었다. `swift build --arch arm64 --arch x86_64` 는 xcbuild(Xcode)가 필요해 CLT 환경에서
  실패하므로, 아키텍처별 빌드 + `lipo -create` 로 합친다. 회귀 가드: `build-app.sh` 의 `lipo -verify_arch`
  와 release.sh 4/8 의 `lipo -verify_arch arm64 x86_64` 하드 게이트(릴리스는 `PTB_NATIVE_ARCH_ONLY` 금지).
- **CI 컴파일러는 배포 컴파일러와 같은 Xcode 메이저여야 한다.** 배포는 이 맥의 Xcode 27 로 하는데 CI 는
  `macos-15` 기본 Xcode 16.4 로 돌아, 로컬 컴파일러가 받아들이는 strict-concurrency 코드를 CI 만 거절했다(#107).
  핀은 `.xcode-version` 하나다. `scripts/xcode-pin.sh check` 가 self-hosted CI·`release.sh`·`fork-release.sh`
  에서 메이저가 다르면 멈추고, GitHub 호스트(포크 PR)는 `select` 로 같은 메이저 Xcode 를 고른다.
- **집계 체크(`ci-ok`·`bot-ok`)는 허용 목록으로 판정한다.** `failure`/`cancelled` 만 거르는 거부 목록은 러너가
  끝내 잡지 않은 잡을 통과시켜, 테스트 안 된 PR 이 보호 규칙을 넘을 수 있었다(#107 run 43912431651).
  **왜 못 걸렀나:** 집계 잡은 실패 결과로만 시험했다. → 모든 결과가 `success`·`skipped` 일 때만 통과.
  회귀 가드: `WorkflowInvariantTests` 가 두 집계 잡의 스크립트를 결과 조합으로 직접 돌리고, self-hosted 로 가는
  `runs-on` 이 같은 repo 의 push·PR 조건식 하나뿐인지 본다(거부 목록·무조건 `runs-on` 주입 시 실패 확인).

## 자격증명·Keychain

- **앱 소유 keychain 항목 금지.** 앱이 만든 keychain 항목은 코드서명(cdhash)이 바뀔 때마다(로컬 재빌드·
  실사용자 매 업그레이드) 항목 ACL 이 안 맞아 접근 허용 프롬프트를 유발한다 — **no-UI 쿼리로도 이 ACL
  프롬프트는 억제 안 됨**(#58). 토큰류는 인메모리 캐시 + 파일(`~/.claude/.credentials.json`) 재취득으로
  처리하고, 앱 전용 keychain 캐시 항목을 새로 만들지 말 것.
- **자동 폴링은 Claude 키체인을 절대 읽지 마라(키체인 읽기는 사용자 동작 전용).** no-UI 쿼리
  (`kSecUseAuthenticationUIFail`/`LAContext`)는 '인증' 프롬프트만 억제할 뿐 **잠긴·미승인 login 키체인의
  '암호 입력' 다이얼로그는 못 막는다** — 실측: 캐시 만료 폴 도중 `SecItemCopyMatching` 이 13초간 블록하며
  팝업(토큰 만료 시점마다 하루 몇 회, 아침 등). self-signed 앱은 '항상 허용' 승인도 불안정. → 타이머 경로
  `fetch(allowKeychainPrompt: false)` 는 캐시+파일만 쓰고 키체인은 건드리지 않는다(`OAuthLimitsProvider`
  의 `guard allowKeychainPrompt` 가 키체인 읽기 앞에 위치). 키체인 읽기는 명시적 사용자 버튼
  (설정 갱신·팝오버 `claudeLimitsRefreshRow`, `refreshLimitTokenFromKeychain`)에서만. 파일이 유효
  토큰을 들고 있으면 매 자동 폴이 그걸 다시 읽고, 파일이 없을 때만 캐시가 버티다가 만료 후 stale.
  회귀 가드: `testAutoRefreshUsesNoPromptPathManualUsesPromptPath`. (완전 근절은 Developer ID
  notarization 으로 '항상 허용' 승인을 안정화하는 것뿐 — 신뢰된 서명 신원이라야 ACL 승인이 지속된다.
  미도입.)
- **Claude Keychain '항상 허용'은 ACL 리셋으로 유지되지 않는다 — 비간섭 상시 `(?)` 도움말로 세션 키 등록을 유도.**
  macOS 의 `security add-generic-password -U` 동작상 Claude CLI 가 토큰을 갱신할 때마다 기존 항목의 ACL(항상 허용)이
  날아간다. 사용자가 시스템 창에서 '항상 허용'을 눌렀음에도 다음 번에 또 암호를 묻는 것은 앱 버그가 아닌 macOS+CLI 한계이므로,
  시끄러운 팝업 배너 대신 `한도 (공식)` 헤더 옆의 은은한 `(?)` 팝오버 및 설정 세션 키 입력란으로의 원클릭 바운스(#275)를 통해
  키체인 사용자에게는 0% 노이즈를 유지하면서도 세션 키 우회로를 친절히 안내한다.
- **Claude 의 `refreshToken` 은 보이지만 우리가 쓰면 안 된다 — 갱신 시 회전되어 Claude Code 를 깨뜨린다.**
  키체인 항목(`claudeAiOauth`)에는 `accessToken`(수명 ~5h) 옆에 `refreshToken`·`refreshTokenExpiresAt`
  (~15일)이 함께 들어 있다. "그걸로 갱신하면 키체인 접근이 5시간마다 → 15일마다로 줄겠다"는 발상이
  자연스럽게 나오는데, **하면 안 된다.** Claude Code 바이너리 확인: 갱신은
  `POST {baseURL}/v1/oauth/token`(`grant_type=refresh_token`, `client_id`)이고 응답 처리 함수가
  `ltu(e,t) → { refreshToken: t.refreshToken, … }` 로 **저장된 refreshToken 을 응답의 새 값으로 교체**한다.
  즉 회전한다. 외부 앱이 대신 갱신하면 Claude Code 의 키체인 사본이 죽은 토큰이 되어 **재로그인**을 요구한다.
  피하려면 남의 자격증명 저장소에 write 해야 하는데 그건 위 '앱 소유 keychain 항목 금지' 가 막는 영역이다.
  **Antigravity 와 다른 이유가 여기 있다** — Google 은 회전하지 않아서 `AntigravityTokenCache` 가
  `refreshToken: refreshToken` 으로 기존 값을 그대로 재사용한다(`refreshGoogleToken`). 두 프로바이더의
  토큰 규약이 다른 것이지 Claude 쪽 구현 누락이 아니다.
  반대로 Antigravity 는 이 갱신을 **자동 경로에서도** 써야 한다 — 토큰 파일 없이 수동 갱신으로 키체인에서
  받은 자격증명은 메모리에 refresh token 을 들고 있는데, 자동 폴이 만료만 보고 `keychainInteractionNotAllowed`
  를 던져 한도가 ~1시간 뒤부터 수동 클릭 전까지 stale 이었다(#415). 회귀:
  `testAutoPollRefreshesAnExpiredKeychainCredentialWithoutKeychain`.
  **확실도:** 회전은 "Claude Code 가 응답의 토큰으로 교체 저장한다"에서 추론한 것이고 실제로 갱신을
  걸어 확인하지는 않았다 — 틀렸을 때의 대가가 사용자의 주 도구 로그인 파손이라 시험 자체를 하지 않았다.
  판단 근거는 확률이 아니라 비대칭이다: **잘 돼야 #241 세션 키가 이미 더 완전하게 주는 것(간격 축소 vs
  프롬프트 제거)의 열화판이고, 잘못되면 Claude Code 가 깨진다.**
  같은 맥락에서 기각된 것: **사용자 경로에 무프롬프트 선시도를 덧대는 것**(Antigravity 방식). ACL 이
  승인돼 있으면 프롬프트 쿼리도 조용히 통과하고, 미승인이면 무프롬프트는 실패해 결국 프롬프트를 띄운다 —
  두 경로의 결과가 같아 얻는 게 없다. 패턴이 다른 프로바이더에 있다는 것만으로 이식하지 마라.
- **인메모리 토큰 캐시는 만료만 보면 안 된다 — 원본 파일이 다른 유효 토큰으로 바뀌었는지도 본다.**
  `/login` 으로 계정을 갈아타면 `~/.claude/.credentials.json` 이 새 토큰으로 덮이지만, 캐시가 옛
  토큰의 `expiresAt` 까지 그걸 무시하면 공식 5h/주 바가 이전 계정에 붙고 컴패니언 EXP 만 로컬
  jsonl 로 계속 오른다(#227). 자동 폴은 키체인을 안 읽으므로 **파일 peek 를 캐시 히트보다 앞에**
  둔다. 파일이 없거나 `"claudeAiOauth": null` 이면 캐시를 유지(로그아웃·`CLAUDE_CONFIG_DIR` 잔여
  파일 — 기존 `credentialsFileIsAccountOAuthMissing` 과 같은 이유). 같은 부류: Antigravity
  `jetski-standalone-oauth-token` 은 파일 로드 시 `expiresAt=nil` 이라 캐시가 만료로 풀리지 않는다.
  회귀: `testClaudeAutoPollPicksUpInPlaceAccountSwitch`·`testAntigravityAutoPollPicksUpTokenFileSwitch`.
  캐시-우선 early return 을 되돌리면 이 두 테스트가 실패해야 한다.
- **파일이 없는 Keychain-only 설치는 사용자 갱신도 만료만 보면 이전 계정에 붙는다.** #227 은
  파일이 새 유효 토큰으로 덮이는 경우를 고쳤다. 파일이 없으면 같은 메모리 캐시가 남고, 같은 Team 의
  다른 메일은 401 을 안 주므로 invalidate 경로에 안 들어간다. Refresh 를 눌러도 Keychain 을 안 읽고
  로그는 "keychain"이라고 남긴다(#300). 사용자 동작(`allowKeychainPrompt: true`)만
  `bypassCache: true`. 자동 폴은 그대로 캐시 — 키체인 다이얼로그를 되살리면 #210 이 돌아온다.
  같은 한 줄: `AntigravityRateLimitsProvider.fetch`. 회귀:
  `testManualRefreshRereadsKeychainWhenCachedTokenIsStillValid`. `bypassCache` 를 빼면
  Authorization 이 `token-account-a` 로 남고 Keychain 조회가 0 이다.
- **`kSecMatchLimitAll` 과 `kSecReturnData` 는 같이 못 쓴다 — macOS 가 errSecParam(-50) 으로 거절한다.**
  "서비스에 항목이 여럿일 수 있으니 전부 받아서 유효한 걸 고르자"는 발상 자체는 옳지만(#229), 한 번의
  `SecItemCopyMatching` 으로 *모든 항목의 데이터*를 받는 쿼리는 **파라미터 단계에서** 거절된다. 항목이
  없어서가 아니라 조합이 무효라서라, ACL 승인·항목 존재·재로그인 어느 것으로도 우회되지 않는다.
  결과는 조용한 전면 실패였다 — Keychain 에만 자격증명이 있는 사용자(파일 `~/.claude/.credentials.json`
  없음)는 수동 갱신을 눌러도 `keychainUnavailable(-50)` 만 나고 공식 한도가 **영구히** 안 떴다.
  → 두 단계로 나눈다: ① `kSecMatchLimitAll` + `kSecReturnAttributes` 로 `acct` 목록만 열거
  ② 계정마다 `kSecMatchLimitOne` + `kSecReturnData` 로 단건 조회. 계정 속성을 못 얻으면 스코프 없는
  단건 읽기로 폴백한다(항목이 하나뿐인 흔한 경우).
  **5-whys(왜 못 걸렀나):** 테스트가 `extractDataItems(from:)` 라는 순수 파서만 합성 배열로 검증했다.
  결함은 그 함수가 아니라 **그 함수에 값을 넘겨주는 쿼리**에 있었고, `SecItemCopyMatching` 은 테스트
  경로에 아예 없었다 — 결함 트리거와 다른 경로로 통과하는 전형이다. 딕셔너리 모양만 단정하는 테스트도
  같은 이유로 부족하다: 어떤 키 조합이 무효인지는 **Security 프레임워크만 안다.**
  가드: `testKeychainQueriesAreAcceptedBySecurityFramework` — 존재하지 않는 서비스명(매칭 0건이라
  ACL·프롬프트에 안 닿음)으로 프로덕션 쿼리를 실제 API 에 던져 `errSecParam` 이 아님을 단정한다.
  기대값이 "성공"이 아니라 **"파라미터가 유효하다"(`errSecItemNotFound`)** 인 게 요점이다.
  `kSecMatchLimitAll` 을 데이터 쿼리에 되돌리면 이 테스트가 빨개진다(주입 확인 완료).
- **자격증명 "없음"과 "계정 로그인 없음"은 다른 안내다.** Claude Code 2.1.x 의 `Claude Code-credentials`
  항목이 MCP 서버 OAuth(`mcpOAuth`) 상태만 담고 계정 토큰(`claudeAiOauth`)은 안 담는 경우가 있다. 이때
  파싱 실패를 형식 오류로 뭉뚱그리면 "재로그인하면 된다"를 안내 못 해 한도 섹션이 원인 불명으로 사라진다.
  → `LimitsError.credentialMissingAccountOAuth` 로 구분해 재로그인 안내를 띄운다
  (`OAuthCredentialData.isAccountOAuthMissing`).
- **다중 Keychain 항목 순회 시 사용자 계정을 최우선으로 정렬하라 — 안 그러면 항목마다 시스템 암호 프롬프트가 연쇄된다.**
  #243 에서 `errSecParam(-50)` 회피를 위해 속성 열거 후 단건 데이터 조회 루프로 바꿨는데,
  Claude Code 가 MCP OAuth 를 쓰면 `acct="unknown"` 항목이 생겨 서비스 내 항목이 2개 이상이 된다.
  macOS 의 ACL 승인은 항목(Item) 단위라 `unknown` 에 암호를 입력해도 `justinjeong` 에서 또 암호를 묻는다.
  속성 목록에서 `NSUserName()` 을 1순위, 이메일(`@`)을 2순위, 일반 계정을 3순위, `unknown` 을 최하위로 정렬해
  진짜 계정을 먼저 찌르면, 첫 조회에서 바로 유효 토큰(`claudeAiOauth`)을 찾아 루프를 끝내므로 2회차 암호 창이 원천 소멸한다.
  가드: `testPrioritizedAccountNamesPlacesCurrentUserNameFirstAndUnknownLast`·`testPrioritizedAccountNamesFullHierarchy`.

## 동시성

- **비동기 완료가 "그 사이 교체된 대상"에 착지하지 않게 하라 — 상태를 통째로 바꾸는 경로를 새로 만들면
  진행 중인 await 를 전수 점검한다.** 이 레포가 세 번 겪은 부류다(#136·#138 스프라이트, 그리고 세이브
  불러오기 중 부화). `isHatching` 같은 중복 실행 락은 *같은 작업의 재진입*만 막을 뿐, await 창에서 상태가
  **다른 주체로 교체되는 것**은 못 막는다. 방어는 두 형태 중 하나로 통일한다: ① `activeGeneration` 을
  진입 시 캡처하고 mutation 직전 재검사(`hatchCore`·`revealDitto`·`loadCurrentLine`) ② 대상을 id 로 다시
  찾아 없으면 무시(`dexChainNames` 의 `firstIndex(where: id)`). 회귀 가드는 sleep 이 아니라 신호(actor +
  continuation)로 await 지점을 정확히 잡아 재현한다 — `testImportDuringHatchDiscardsTheHatch`.
  **세대는 호출 체인에서 *가장 이른* await 앞에서 캡처하라 — 안쪽 함수에서 캡처하면 가드가 자동 통과한다.**
  딥리뷰 실측: `hatchCore` 에만 가드를 넣었더니 `hatchIfNeeded` 의 `chooseBase()` 창에 들어온 교체를 못
  막았다. `hatchCore` 는 *교체 이후*의 세대를 캡처하므로 `activeGeneration == generation` 이 항상 참이 된다
  (출발할 때 봐야 할 시계를 도착해서 보는 격). 가드를 넣을 땐 그 함수 위의 await 까지 거슬러 확인하고,
  회귀 테스트도 **그 await 를 실제로 지나는 진입점**으로 써라 — `hatch(baseID:)` 경로 테스트는
  `chooseBase()` 를 안 지나 통과하면서 아무것도 지키지 않았다(`testImportDuringSpeciesRollDiscardsTheHatch`).

## 프로세스·인스턴스

- **LaunchAgent의 등록 성공과 실행 성공은 별개다.** macOS 26.5에서 PokeTokenBar 2.5.7 자체 서명
  배포본은 `SMAppService.agent.status == .enabled`였지만, launchd가 직접 실행하면 AMFI가
  `Launch Constraint Violation`으로 프로세스를 종료했다. 수동 실행과 기존 E2E의 `open`은
  LaunchServices 경로여서 이 실패를 검증하지 못했다. 설정은 `SMAppService.mainApp`으로 등록하고
  승인이 필요할 때 로그인 항목 설정을 연다. 기존 에이전트는 새 항목이 활성화된 뒤 제거한다.
  기존 에이전트가 현재 앱을 실행했다면 앱이 갑자기 종료되지 않도록 다음 일반 실행까지 제거를 미룬다.
  새 로그인 항목은 기존 KeepAlive의 크래시 후 자동 재실행을 제공하지 않는다.
  업데이트 후에는 `open`으로 재실행한다. 기존 `kickstart`의 성공은 작업 제출 성공만 뜻해서 앱이
  뜨지 않아도 재실행 루프를 끝냈다. `LoginItemTests`와 `UpdateCheckerTests`에서 각각 마이그레이션과
  기존 작업 제출이 성공하더라도 앱 번들을 여는 경로를 검증한다.

- **로그인 실행을 LaunchAgent 로 등록하면 "등록하는 순간" 앱이 한 번 더 뜬다.** plist 의 `RunAtLoad` 는
  로그인 때만이 아니라 **에이전트가 로드되는 시점**의 실행을 뜻하고, `SMAppService.agent.register()` 가
  곧 그 로드다. 이전 구현에서는 설정 토글과 구 로그인아이템 사용자의 업데이트 첫 기동이 모두
  에이전트를 등록했다. 후자는 **사용자가 아무것도 누르지 않아도** 일어났다.
  **LaunchServices 의 중복 실행 방지를 믿지 마라** — GUI 로 여는 경로(Finder·`open`)에만 걸리고
  launchd 는 `Contents/MacOS/…` 를 직접 exec 한다. **피해는 아이콘이 아니라 상태다**: 두 인스턴스가
  `CompanionStore`·`UsageStore` 를 같은 파일에 각자 써서 저장이 last-writer-wins 가 되고, 진화·사용량이
  조용히 덮인다. 방어는 기동 지점 한 곳에서 판정하고
  (`SingleInstance` — 나중에 뜬 쪽이 물러난다) **메뉴바 항목을 만들기 전**에 둔다. 위치는
  `CrashReporter.install` **앞**이어야 한다: 뒤면 물러나는 인스턴스가 running 마커를 덮어쓰고 종료 시
  `markClean()` 이 발화해, 살아남은 쪽이 나중에 크래시해도 다음 실행이 정상 종료로 읽는다.
  물러나기 직전 로그는 `AppLog.writeAndFlush` 로 밀어낸다 — `write` 가 async 라 `terminate` 이 `exit(0)` 에
  닿으면 사라지고(실측 100회 중 42회), 그 줄이 없으면 가드 오작동("앱이 안 뜬다")과 크래시를 구별할
  단서가 없다. **대가를 함께 적어둔다: 물러나는 쪽이 launchd 소유라 살아남는 인스턴스는 워치독 밖이고,
  크래시 자동 재실행은 다음 로그인까지 꺼진다** — 메뉴바 앱은 로그아웃 없이 몇 주를 돌아 공백이 길다.
  반대 방향(먼저 뜬 쪽이 물러남)은 워치독을 즉시 지키지만 토글 직후 창이 사라져 크래시처럼 읽힌다.
- **프로세스 나이를 `NSRunningApplication.launchDate` 로 재지 마라 — launchd 가 exec 한 프로세스에선 nil 이다.**
  그 값은 LaunchServices 가 띄운 프로세스에만 기록된다. 하필 물러나야 할 쪽이 launchd 가 띄운
  인스턴스라, launchDate 로 판정하면 **가드가 통째로 무효인데 테스트는 전부 통과한다**(실측: 로그인
  에이전트가 띄운 인스턴스는 `launchDate == nil`, 같은 pid 의 `p_starttime` 은 정상). 커널
  `p_starttime`(`sysctl` `KERN_PROC_PID`)은 두 경로 모두에 남고 프로세스 간 비교도 성립한다.
  일반화: **판정을 순수 함수로 뺐어도 그 함수에 들어가는 입력이 무테스트면 결함은 입력 쪽에 산다** —
  입력을 읽어내는 층에도 가드를 따로 둔다. 회귀 가드: `SingleInstanceTests` 의 판정 8건 + 입력 3건
  (`testProcessStartTimeIsReadableForTheCurrentProcess`·`…IsPlausible`·`…IsNilForAnUnknownProcess`).
  시작 시각을 못 읽거나 같으면 아무도 물러나지 않는다 — 아이콘 하나 더 뜨는 것보다 둘 다 사라지는 쪽이 나쁘다.
- **async logger 는 exit 경로의 로거가 아니다.** `AppLog.write` 는 백그라운드 큐에 넣고 바로 돌아온다.
  같은 턴에 호출자가 `exit()` 에 닿으면 그 줄은 자주 사라진다(실측 100회 중 42회). 마커 파일처럼
  동기인 반쪽만 남으면 로그는 세션이 항상 비정상 종료된 것처럼 읽히고, **줄이 없다고 분기가 안 돈
  증거로 쓰면 안 된다**. `willTerminate` 의 `CrashReporter.markClean`(`clean shutdown`)과 중복 인스턴스
  yield 가 그 자리 — 둘 다 `writeAndFlush`(`queue.sync {}`). 판정은 주입된 sink 로 고정한다
  (`AppLogTests`) — `write` 는 `AppEnv.isBundledApp` 가드라 프로덕션 로그를 여는 테스트는 수정
  여부와 무관하게 통과한다. 부류 스윕: `write` 직후 `terminate`/`exit` 하는 자리를 전수하고
  `writeAndFlush` 로 묶는다. `AppLog.writeAndFlush` 는 테스트된 `backend.writeAndFlush` 를
  타야 한다 — `write()`+`flush()` 두 번째 쌍은 가드가 안 되고, `flush()` 만 빼면 스위트가
  초록인데 #174 가 다시 산다. (#174)

## 표시·UI

- **Floating-pet features share one click route and one bubble reservation.** Agent activity (#457)
  and pet interactions (#466) both changed the controller, hosting callbacks and sprite composition.
  Keeping either side of their conflict alone discards egg prayers or agent acknowledgement, or
  clips agent-only speech by reserving headroom only for limit alerts/hearts. Their original tests
  exercised each feature separately. Resolve the shared surface together: limit > agent done >
  agent waiting > hearts > hover/event; a plain click acknowledges agents before egg prayer or
  hatched-pet Open, while context-menu Open always opens. Keep the heart/particles attached to
  the sprite's bob modifier. `FloatingPetAgentTests` checks combined speech/headroom/event gates;
  `FloatingPetAgentWiringTests` invokes the production hosting callbacks for eggs and hatched pets.
  Amended by the one-emote rule below: hearts no longer reserve headroom; only limit and agent speech do.
  The old "… > hearts > hover/event" order now lives in `PetCrowd.Rank`, plus `speechOnMain`, which
  blocks only slot 0. Emotes stay inside the sprite's bob modifier.

- **Emotes over a Pokémon have one owner.** The floating pet had four emote sources (stroke hearts,
  friend stroke hearts, crowd bubbles, prayer/heart particles) that each drew on their own. A friend
  click fired two of them on the same friend, and a pet click could stack three. Tests asserted each
  source separately (`crowd.bubble(1) == .heart` and `hearts.friendIndex == 0` both passed for the
  same click), and none counted emotes per Pokémon. Now `PetCrowd.bubbles` is the only store,
  `PetCrowd.show` is the only write (rank idle < cheer < touch; speech blocks slot 0), and
  `CrowdMember` is the only renderer. `EmoteUnifyTests` counts heart pixels in a rendered row.
  Class sweep: any new reaction (click, stroke, prayer, event) calls `crowd.touched`/`clicked`/`cheer`,
  never its own overlay.

- **초기 설정 이동은 애니메이션 완료에 의존하지 않는다.** 세션 키 만료·등록 안내에서
  `startExpanded`로 연 고급 섹션의 animated `scrollTo`가 비활성·non-key native 호스트에서
  반영되지 않았다. 원래 500ms 검사 시 clip Y는 0, 입력란의 host Y는 1483이었고, 입력 포커스만
  `NSSecureTextView`로 이동했다. 기준 버전과 최종 전체 게이트에서 재현됐지만 단독·선별 실행은
  통과해 원인을 좁히지 못했다. 호스트 크기 지정·명시적 표시·bitmap 렌더·화면 안 배치로는
  해결되지 않았고, 원래 테스트에서 애니메이션만 끈 대조 실험은 통과했다.
  → 초기 `proxy.scrollTo`는 바로 적용한다. 80ms 대기·대상 ID·상단 anchor·포커스·1회 진입 가드는
  유지하고, 사용자가 누르는 고급 섹션의 펼침 애니메이션은 바꾸지 않는다. 스윕한 컬렉션 로그의
  위치 복원은 이미 직접 스크롤하므로 대상이 아니다. 원래 `SessionKeySettingsRenderingTests`의
  500ms·viewport·슬라이더·navigation 검사를 유지한 focused 실행은 1건, 실패 0건으로 통과했다
  (1.266초). 실제 clip Y는 1312, 입력란의 host Y는 171로 화면 안에 들어왔다. `scrollTo` 한 줄만
  제거한 대조 실행은 같은 테스트의 기존 viewport 검사만 실패했다(1건, 실패 1건, 1.524초).
  재현 범위는 native 호스팅 테스트이며 설치 앱의 활성·key 팝오버에서 같은 실패를 확인한 것은 아니다.

- **화면을 if/else로 갈아 끼우면 내려간 쪽의 `@State`는 Back에서 돌아오지 않는다.** 도감 상세는
  `CollectionView`에서 격자와 포획 로그를 대신 차지한다. 그래서 Back을 누르면 `DexGridView`가 새로 만들어지고
  `page`가 0으로 돌아갔다. 3페이지에서 연 포켓몬도 Back 하면 1페이지였다. 포획 로그도 같은 분기라 스크롤이
  맨 위로 갔다. 필터는 `CollectionView`에 있어서 멀쩡했고, 페이지만 내려가는 쪽에 있었다.
  **왜 못 걸렀나:** 휠 페이징(#393)과 스프라이트→상세(#394) 테스트는 페이지 이동과 상세 진입을 따로 봤다.
  상세에서 Back으로 돌아오는 왕복 경로를 밟은 테스트가 없었다.
  → `CollectionView`가 방금 본 종(`dexReturnAnchor`)과 로그 행(`logReturnAnchor`)을 기억한다. 다시 만들어진
  격자는 그 종이 있는 페이지에서 시작한다(`DexScrollPager.page(containing:)`).
  로그는 그 행을 가운데로 스크롤한다. 앵커는 한 번만 쓴다. `LazyVStack`의 첫 `scrollTo`는 아직 안 잰 행
  높이를 추정치로 써서, 드러난 행이 측정되면 대상이 밀려 한 행 못 미친다. 그래서 측정이 끝난 뒤 한 번 더
  스크롤한다. 처음엔 한 턴(`Task.yield`) 미뤄 한 번만 스크롤했는데, 로컬은 타이밍이 맞아 통과했고 CI
  (macOS 15)에서 한 행 못 미쳐 실패했다. 스크롤을 한 번만 하도록 되돌리면 로컬에서도 실패한다.
  `scrollPosition(id:)`도 시도했지만 macOS 14 API(`anchor:` 없음)는 마지막 행을 맨 위로 올리려다 목록 끝을
  넘겨 빈 화면을 보였다.
  격자 앵커는 처음에 Back마다 썼다. 그런데 지우는 곳은 격자의 `onAppear`뿐이라, 로그로 돌아가는 Back
  (로그 행에서 열었거나 로그 세그먼트에서 Home 스프라이트로 열었을 때)에서는 남았다가 다음에 도감으로
  전환할 때 소비됐다. 그래서 Back이 격자로 돌아갈 때만 쓴다. 일회성 앵커는 소비할 화면이 확실할 때만 쓴다.
  또 처음엔 앵커를 격자의 `selectedID` 초기값으로 넣어 페이지를 계산했다. 그러자 #264 이후 화면에서 볼 수
  없던 선택 테두리와 하단 정보 줄이 Back마다 되살아났고, 스크롤만 돌려놓는 로그와도 달라졌다. 테스트가 이
  부수 효과를 "선택 유지"라는 의도된 동작으로 단언해서 리뷰에서도 못 걸렀다. 위치 복원용 값은 선택과 다른
  상태(`DexGridView.returnAnchor`)로 둔다.
  **부류 스윕:** 팝오버에서 목록→상세→Back 구조는 컬렉션 탭뿐이다. 설정과 리캡은 화면 전체를 덮고 닫으면
  Home 맨 위로 돌아오는 게 의도한 동작이라 대상이 아니다.
  **회귀 가드:** `DexBackNavigationTests`는 실제 `CollectionView`를 창에 띄우고 상세→Back 왕복 후 렌더된
  글자를 Vision으로 읽는다. 앵커 저장, 1회 소비, 로그 앵커를 각각 지우면 실패한다. 격자 앵커를 무조건 쓰게
  되돌리면 `testBackToTheLogLeavesTheGridOnItsFirstPage`가 실패한다. 앵커로 종을 다시 선택하게 하면
  `testBackFromDetailReturnsToThePageOfThatSpecies`가 하단 줄의 종 이름을 읽고 실패한다. 접근성 트리는 AX 클라이언트
  없이는 비어 있어 쓸 수 없다. Back은 AppKit `NSButton`이라 합성 마우스 다운을 보내면 추적 루프가 마우스 업을
  기다리며 멈추니 `performClick`으로 누른다. 화면 전환 직후엔 뷰 트리가 이전 화면을 히트 테스트해 누름이
  빠질 수 있어(CI), 화면이 바뀔 때까지 다시 누른다.

- **"재인증하라" 플래그는 성공뿐 아니라 "조회할 로그인이 없음"(nil) 에서도 내린다.** Cursor 401 뒤
  로그아웃·`CURSOR_USAGE_API=0` 이면 `fetch()` 가 던지지 않고 nil 을 주는데, 플래그 해제가
  `if let status` 안에만 있어 재로그인 안내가 재시작까지 남았다. 회귀:
  `testCursorAuthExpiredClearsWhenThereIsNoCursorLoginAnymore`. (#411)
- **겹치는 두 슬라이더는 서로의 순서를 지켜야 한다.** 경고(50…95)·위험(80…100) 임계가 겹쳐 경고 95 /
  위험 80 이 가능했고, 85% 창이 경고선 아래에서 "위험" 알림을 띄우며 경고 단계는 영영 발화하지 않았다.
  한쪽을 넘기면 다른 쪽을 한 칸(5) 밀고, 저장값도 로드 시 정렬한다. 회귀:
  `testWarningStaysBelowCritical`, `testStoredThresholdsLoadInOrder`. (#409)
- **한도 막대는 `LimitProgressBar`·`PaceTier.gauge` 한 경로로만 그린다.** Cursor 행이 자체
  `ProgressView(value: utilization)` 와 절대 임계색을 써서, 잔량 모드에서 라벨은 "80% 남음"인데 막대는
  20% 만 차고 색도 메뉴바·다른 탭과 달랐다. 새 행을 추가할 때 `quotaRow` 를 거치지 않으면 같은 부류가
  재발한다. 회귀: `LimitPaceTests.testEveryPopoverLimitBarFollowsTheDisplayMode`. (#407)
- **`L.t` 는 위치 인자라 옆 칸 문구를 붙여도 컴파일·자리표시자 검사를 통과한다.** 포르투갈어 칸에
  스페인어 "evolución" 이 두 곳 들어가 홈 카드에 그대로 노출됐다(#405). 같은 문구를 옆 언어에서
  복사할 때 생기는 부류라 소스 전체의 `t(` 호출을 스캔해 es/pt 전용 표지를 교차 검사한다.
  회귀: `LocalizationColumnTests`.
- **외부 응답 배열의 원소 하나가 전체 디코드를 죽이지 않게 한다.** Antigravity 쿼터의 `remaining` 은
  protobuf oneof 라 `remainingFraction` 이 빠진 bucket 이 온다. 필드가 non-optional 이라 한 bucket 때문에
  응답 전체가 throw → 모든 Antigravity 막대가 직전 값에 얼어붙었다. 빠진 bucket 은 "소진"이 아니라
  "알 수 없음"이므로 버리고 나머지는 디코드한다. 회귀:
  `testBucketWithoutRemainingFractionDoesNotDropTheResponse`. (#413)
- **Antigravity 그룹 표시명은 한 헬퍼로.** API 의 `displayName`("Gemini Models" 등)을 알림·사탕·
  펫 버블에 그대로 넣으면 앱 언어가 한국어여도 본문에 영어가 섞인다. 팝오버만 `L` 로 바꾸던
  분기를 `L.antigravityGroupTitle` 로 끌어올려 candy / `buildLimitWindows` / 팝오버가 공유한다.
  판정 축은 `gemini` · `claude|gpt|3p`(status 의 gemini/thirdParty 헬퍼와 동일). 회귀:
  `AntigravityGroupLocalizationTests`.

- **계속 쌓이는 로그는 정렬이 아니라 실제 화면 생성 비용을 검증하라.** 포획 로그의
  `ScrollView` + `VStack` 이 화면 밖까지 모든 행을 만들고, 각 `SpriteView.init` 이 동기
  `cachedImage` 를 호출했다. 268개 기록(진화 단계 이미지 579개)으로 초기 레이아웃을 재면
  이미지 조회 1,160회, 783~953ms였다. 디스크 캐시가 있어도 파일 읽기와 `NSImage` 생성은
  메인 스레드에서 반복됐다. **왜 못 걸렀나:** `testLargeDexSortPerformanceAndCorrectness` 는
  1,000개 기록의 정렬만 측정했다. 실제 데이터의 정렬·집계는 약 0.18ms라 결함 경로와 달랐다.
  → 로그만 `LazyVStack` 으로 바꾸고, `SpriteLoader` 의 동기·async 경로가 `NSImage` 객체 캐시를
  공유한다(`NSCache`, `countLimit = 64`). 키는 파일 경로로 종·일반/이로치·PNG/GIF·디렉터리를
  구분한다. 이미지 생성 실패는 이 캐시에 넣지 않고, 일반색 폴백은 일반색 키에만 둬 이로치를 가리지 않는다.
  `countLimit` 은 엄격한 메모리 상한이 아니며, 실제 프로세스 메모리 사용량은 별도로 측정해야 한다.
  **부류 스윕:** 같은 동기 로딩을 하는 아이템 아이콘에도 공유 캐시를 적용했다. 도감은 24칸 페이지,
  상점·가방은 고정된 아이템 종류별 행이라 같은 무한 증가 조건이 없고, 알 이미지는 이미 메모이즈한다.
  **회귀 가드:** `CatchLogRenderingTests` 는 실제 `CollectionView` 를 300개 기록으로 세 번 생성하고
  스프라이트 레이아웃 작업 수와 고정 높이를 검사한다. `VStack` 재주입 시 매번 1,200회로 실패했다.
  `SpriteImageCacheTests` 는 임시 파일의 생성 이미지로 객체 재사용·동시 로드·폴백·재시도를 검증하며,
  동기 캐시 히트를 제거하면 포켓몬과 아이템 테스트가 모두 실패한다. 외부 이미지나 실제 세이브는
  테스트에 포함하지 않는다. SwiftUI 워밍업 후 같은 268개 데이터/520pt 높이의 release 프로브는 초기 4행,
  22~25ms, 재진입 디스크 읽기 0회였다(클릭부터 화면 표시까지의 전체 시간과는 별도 측정).
  끝까지 스크롤 → 희귀도 필터 → 필터 해제 → 도감 전환·로그 재진입도 격리된 앱에서 확인했다.
  (사용자 리포트: 200개 이상 포획 로그 진입 지연, 2026-09-10.)
- **A popover list that grows with the catalog is a `LazyVStack`, and its sections are rows, not boxes.**
  Opening the Shop stalled about a second. Its `ScrollView` held a plain `VStack`, so "All" built and laid
  out all 152 item cards (Held items 98, Mega 92, Evolution 45) on every open: about 1.0 s in a release
  build with 180 owned species, at 5–7 ms of SwiftUI layout per card. The store accessors each card calls
  cost under 1 ms for all of them together, and a warm image cache still took 1.0 s, so the cost was
  layout, not data or disk. The TM tab added `machineShopMoves`, which ran
  `learners(of:among:)` (a scan of every owned species) inside the sort comparator and folded the query
  and every move name per move: 40–50 ms in release at 180 species, 650 ms in debug at 1,000. Why
  nothing caught it: the catch-log fix above added a lazy-render guard to the Box and the log only; the
  sweep then judged the Shop and the Bag safe because their item kinds are fixed. They are fixed, but
  there are 150 of them. No test counted the cards the Shop builds. Fix: the Shop and the Bag lists are
  `LazyVStack`s with the same alignment and spacing, so all 86 Shop and README renders stayed
  byte-identical. `MachineShopSection` returns rows, not a `VStack`, so the lazy stack sees each card;
  a nested box would be built whole. Its filter (query, type, learnable) lives in `ShopView`, so the
  section no longer stays alive as a zero-height view during a search. The TM list builds the
  learnable-move set once and folds each move's names once at parse time. "All" now lays out 2 item
  icons on open and takes 36 ms; the TM tab 44 ms. A lazy stack keeps a removed `NSTextField` as a
  hidden subview, so a test that looks for a native field skips hidden ones. Guards:
  `ShopRenderingTests` pins a counting image for every item icon and fails when "All", Held items,
  Evolution, Mega or the Bag lay out 20 or more (a `VStack` lays out 45–152);
  `MachineShopTests.testTheListMatchesAPerMoveScanOfLearnersNamesAndPrices` compares the TM list with
  the old per-move scan; `ShopSearchTests.testASearchDropsTheTMTabAndClearingItBringsTheTMQueryBack`
  fails when the TM filter goes back into the section or the section is kept alive under a search.
  (User report: the Shop lags on open, 2026-11-19.)
- **앱 언어와 시스템 로케일은 다른 축이다 — SwiftUI 가 스스로 만드는 문장은 로케일을 따른다.**
  `L` 문구는 `AppLanguage` 를 따르는데 `Text(_, style: .relative)` 는 `Locale.current` 를 따라, 한국어
  Mac 에서 앱을 영어로 쓰면 "Catch log" 옆에 "3시간 46분" 이 붙는 한 화면 두 언어가 된다. 팝오버 루트
  (`PopoverView.body`)에서 `.environment(\.locale, companion.language.displayLocale)` 로 내려 8곳
  (한도 7 · 포획 로그 1)을 한 번에 맞춘다. **`body` 안에서 줘야 한다** — `rootView` 조립 시점에 주면
  설정에서 언어를 바꿔도 팝오버를 다시 열기까지 안 바뀐다. 경계: 이 환경값은 SwiftUI 가 생성하는
  문장에만 걸리고 `TokenFormatter` 처럼 포매터를 직접 만드는 코드는 여전히 시스템 로케일을 쓴다
  (ko/en/ja 는 천 단위 구분자가 같아 차이가 안 보인다). 회귀 가드 `DisplayLocaleTests` 는 코드 비교로
  끝내지 않고 **그 로케일이 실제로 해당 언어의 상대 시각을 만드는지**까지 본다 — 코드만 비교하면
  `.current` 로 잘못 매핑해도 통과한다.
- **`.task(id:)` 키와 그 안의 재로드 가드는 같은 축 집합을 써야 한다.** 두 곳이 어긋나면 태스크는
  재실행되는데 안의 작업만 조용히 건너뛴다 — 실패가 화면에만 남고 로그엔 안 남는다. `SpriteView` 는
  `.task(id:)` 에 `종+shiny` 를 담고 내부 가드는 `loadedID`(종)만 비교해, 도감의 이로치 토글
  (종 고정·shiny 만 뒤집힘)에서 색이 바뀌지 않았다 — 재렌더 플래시를 막던 가드가 토글을 삼킨 것.
  판정은 순수 함수로 빼고(`SpriteView.needsReload` — `frameDelay` 와 같은 이유) 축마다 회귀 테스트를
  둔다(`SpriteShinyReloadTests`, 양방향 토글). 부류 스윕 확인분: `menuSpriteKey`("id-shiny" 포함)·
  `SpriteStore.cacheKey`(3축)·`DexEntryRow`(항목+언어) 안전 — `SpriteView` 만 결함이었다.
  같은 상태를 두 곳에 나눠 들면 재발하므로, 축을 늘릴 땐 `SpriteSubject` 처럼 주체 하나로 모으는 쪽이
  낫다(현재는 `loadedShiny` 가 subject 밖에 있어 반영 시점을 손으로 맞춘다).
- **지연 백필로 채워지는 데이터는 화면마다 트리거가 필요하다 — 새 화면은 그 트리거를 물려받지 않는다.**
  `DexEntry.names` 는 나중에 생긴 필드라 그 전 졸업분은 `nil` 이고, 포획 로그가 행이 뜰 때
  `dexResolveChainNames` 로 채워 왔다. 종 격자는 저장분만 읽어서 구버전 저장분이 `#41` 로 남았고,
  하필 격자가 기본 화면이라 로그를 눌러야 고쳐지는 상태가 됐다 — 자가치유가 *다른 화면*에 달려 있으면
  그 화면을 안 여는 사용자에게는 치유가 없다. 파생 화면을 새로 만들 땐 원본 화면이 하던 **조회·백필까지**
  같이 옮겼는지 본다(`DexGridView.task` → `backfillMissingDexNames`). 폴백(`#id`)은 저장하지 말 것 —
  저장하면 이름이 영구히 번호로 굳는다(`testBackfillRetriesAfterAnOfflineAttempt`).
  부류 스윕 확인분: 저장분을 읽는 소비자는 `DexEntryRow`(자체 백필 보유)와 격자뿐이고,
  `activeDexEntry`·`graduate()` 의 `line.names` 는 소비가 아니라 생성 지점이라 무관.
- **상태 뱃지의 문구와 판정은 같은 의미여야 한다.** 현재 개체에서 파생된 도감 칸은 알을 새로 사거나
  (`buyEgg` 는 `active` 만 버리고 `dex` 는 안 건드린다) 메타몽이 리빌하면(`pathIDs` 가 통째로 교체)
  사라질 수 있다. 이를 설명하려고 졸업 기록이 없는 모든 도달 단계에 `키우는 중`을 달면, 진화 뒤 이전
  형태까지 동시에 키우는 포켓몬처럼 읽힌다. `키우는 중`은 저장 안정성이 아니라 현재 상태를 뜻하므로
  `id == active.currentID` 인 현재 형태 한 칸에만 표시하고, 지나온 형태에는 아무 뱃지도 표시하지 않는다.
  이전 형태의 휘발성을 안내해야 한다면 `키우는 중`을 재사용하지 말고 별도 개념으로 설계한다. 회귀는
  2단계 도달 상태의 `[false, true]`, 졸업한 라인을 다시 키우는 상태의 `[false, true, false]`, 현재 개체가
  없는 졸업 기록의 전부 `false`를 함께 고정한다.
- **뱃지로 설명하려던 휘발성은 애초에 없애는 게 답이었다.** 위 항목이 남긴 숙제 — "이전 형태의 휘발성을
  안내해야 한다면 별도 개념으로" — 의 결론은 새 뱃지가 아니라 **휘발 자체를 제거**하는 것이다. `buyEgg` 가
  `active` 만 버리고 `dex` 를 안 건드린 탓에, 현재 개체에서만 오던 종이 통째로 도감에서 빠져 종 수가 줄었다.
  수집 화면이 "쌓이기만 한다"는 약속을 주는데 이게 그 약속을 깨는 유일한 경로였다. 이제 놓아준 개체를
  `releasedAt` 을 단 `DexEntry` 로 `state.dex` 에 남긴다 — 도감(`dexSpecies`)이 `state.dex` 를 접으므로 종
  보존은 자동으로 따라오고, 포획 로그만 `놓아줌` 뱃지로 졸업분과 구분한다. 규칙 셋: ① **도달분만 기록**
  (`pathIDs.prefix(stageIndex + 1)` — `plannedPathIDs` 를 쓰면 알을 사서 포기하는 게 도감을 채우는 지름길이
  된다) ② 이로치는 `currentIsShiny`(위장 메타몽은 리빌 전까지 숨김 — 놓아주기가 리빌 수단이 되면 안 된다)
  ③ `collectedFinals` 는 그대로 — 끝까지 키운 게 아니므로 최종체 완성·분기 가중에 넣지 않는다.
  `releasedAt == nil` 이 곧 "졸업분"이라 구버전 저장분에 마이그레이션이 필요 없다. 부수 효과로, 놓아준 종을
  가리키던 **대표 선택이 이제 유지된다**(예전엔 종이 사라져 `reconcileRepresentativeSelection` 이 해제했다).
  가드: `testReleasedSpeciesStaysInTheDex`·`testReleasingMidChainCreditsOnlyReachedForms`·
  `testReleasingDisguisedDittoKeepsShinyHidden` — 기록을 빼거나 `plannedPathIDs` 로 바꾸면 실패한다(주입 확인).

- **위장 메타몽 이로치 숨김은 표시 경로 전부가 같은 판정을 써야 한다 — `MonState.displaysShiny`.**
  규칙은 `currentIsShiny`·`ownsShinySpecies` 에 손으로 두 번 적혀 있었고, 세이브 스냅샷(`SaveSnapshotManager`
  의 생성·목록·구버전 파일 경로 3곳)은 원값 `active.isShiny` 를 읽었다. 설정 → 스냅샷 행이
  `SpriteView(shiny: snapshot.currentIsShiny)` 로 위장 종을 이로치로 그려 리빌을 미리 누설했다.
  **왜 못 걸렀나:** 숨김 테스트는 `CompanionStore` 경로(홈·놓아주기·도감)만 봤고, 스냅샷은 `CompanionState` 를
  직접 받아 store 를 거치지 않는다 — 새 표시 경로가 규칙을 재구현하지 않고 원값을 읽어도 막을 장치가 없었다.
  **수정:** 판정을 `MonState.displaysShiny` 하나로 모으고 store·도감·스냅샷이 모두 그것을 쓴다.
  `graduate` 의 `DexEntry(isShiny: a.isShiny)` 는 저장값(표시 아님)이라 원값이 맞다.
  **회귀 가드:** `SaveSnapshotTests.testSnapshotDoesNotRevealShinyOfDisguisedDitto` — 생성·목록·구버전 파일
  3경로와 리빌 후 공개를 확인. 수정 전 4건 실패 확인.

- **컴팩트 표시는 오늘 사용한 프로바이더만.** 메뉴바(`menuLines`) 등 좁은 표시에서 한도·상태를 보일 땐
  `snapshots` 의 오늘 토큰>0 으로 게이트한다 — 설치만 되고 오늘 안 쓴 프로바이더(Codex 등)를 노출하지
  마라(#56 "미사용 프로바이더 탭" 계열의 표시 버전). 팝오버 상세 뷰는 전체 노출 유지(의도된 상세). 함정:
  Claude 한도(OAuth)·Codex 한도(프로세스)는 *설치/인증만 돼 있으면 오늘 사용과 무관하게 값이 존재*하므로
  `limits != nil`/`codexLimits != nil` 만으로 표시하면 미사용 프로바이더가 샌다.
- **다중 토글 UI 레이아웃은 조합표 전수로.** 토글/입력이 여러 개인 표시 레이아웃을 바꿀 때, 사용자
  지시가 여러 메시지에 걸쳐 진화하면 각 지시를 **전체 대체가 아니라 특정 조합(행)에 대한 제약**으로
  누적한다. 구현 전 **모든 토글 조합 → 기대 출력 표**를 만들어 누적 지시와 대조·확인하고, 각 조합을
  테스트로 고정한다(`testMenuLinesAllCombinations` 처럼). — 회귀: "토큰+비용 세로로"(2개 활성 케이스
  지시)를 전역 규칙으로 오해해 "3줄 금지"(3개 활성 케이스 제약)를 깨고 3줄을 만든 사례. 두 지시는 서로
  다른 조합에 관한 것이라 **둘 다 성립**해야 했다(2개→세로, 3개→토큰·비용 한 줄+한도 아랫줄). 최신
  지시가 이전 제약과 충돌해 보이면 조합별로 재조정하고, 못 풀면 조합표로 되물어라.
- **수동 관찰(withObservationTracking) 표면은 companion 직접 변이 경로까지 추적해야 한다.** SwiftUI
  표면(팝오버·플로팅 펫)은 읽는 속성을 자동 추적하지만, AppKit 수동 관찰(`AppDelegate`)은 *등록한 속성만*
  본다. 메뉴바 스프라이트 갱신이 `observeStore`(=`store.menuTitle`)에만 걸려 있으면 store 틱 없이
  companion 만 바뀌는 경로 — 사탕 진화·졸업(`useRareCandy`), 세이브 가져오기(`applySave`),
  `hatchIfNeeded`·`revealDitto` 의 async 완료 — 는 다음 사용량 폴링(기본 120s)까지 이전 포켓몬이
  메뉴바에 남는다(사탕 졸업 직후 잔상 리포트). 같은 부류의 선례가 `UsageStore.onRefresh` 주석(한도
  변경이 menuTitle 미변경으로 companion 에 안 전달)이다. 표시가 파생되는 원천(`currentSpeciesID`·
  `currentIsShiny`)을 직접 추적하는 관찰 루프를 별도로 건다(`AppDelegate.observeCompanionSprite`).
  회귀 가드: `testCandyGraduationFiresSpriteIdentityObservation` — AppDelegate 쪽 배선은 AppKit
  (NSStatusBar)이라 헤드리스 테스트 불가, 관찰 계약(변이가 발화하는지)을 CompanionStore 쪽에서 고정.
- **메뉴바(상태아이템) stale dim 금지.** 시간 기반 stale(=`isStale`)로 `appearsDisabled` 를 켜면
  슬립/런치 직후 refresh 완료 전 몇 초간 메뉴바가 회색이 돼 '고장/비활성'으로 오인된다(사용자 반복 지적,
  `&& lastUpdated != nil` 로 런치만 막는 건 슬립-후 stale 을 못 막음). '오래됨' 신호는 팝오버에서만.
- **UI 변경 → 스크린샷 stale** 은 `scripts/release-asset-gate.py` 가 잡는다. `release.sh` 는 경고로, 포크·train 의
  `fork-release.sh` 는 중단으로 받는다("Release paths that skipped the README asset gate").
- **번역 가드는 "이미 표에 있는 문구"만 본다 — 표에 *못 들어간* 문구는 구조상 안 보인다.**
  `LocalizationInterpolationTests` 는 `L(lang)` 을 거친 문자열의 `\(...)` 보간이 언어마다 살아남는지
  검사한다. 그래서 `Text("Antigravity 세션 갱신 필요")` 처럼 애초에 `L` 을 안 거친 리터럴은 통과한다 —
  #210 이 이 경로로 한국어 3줄(`PopoverView` 세션만료 안내)을 넣어 전 언어 사용자에게 한국어가 보일
  뻔했다. 가드가 답하는 질문("번역이 인자를 지켰나")과 결함의 질문("이 문구가 번역 대상이긴 한가")이
  다른 층이다. 그래서 표를 검사하지 말고 **소스를 스캔**한다(`LocalizedUILiteralTests`):
  `Sources/PokeTokenBar/UI/**` 의 문자열 리터럴에 한글이 있으면 실패. 한국어 *주석*은 하우스 스타일이라
  허용해야 해서 정규식이 아니라 문자 순회로 문자열/주석 상태를 추적한다 — `"https://x//경로"` 처럼
  리터럴 안의 `//` 를 주석으로 오인하면 진짜 결함을 놓친다(역검증에서 이 케이스로 반증함).
  새 프로바이더 UI 를 붙일 땐 같은 부류의 형제 문구(여기선 `claudeAuthExpiredTitle/Hint`)를 먼저 찾아
  문안 구조까지 맞춘다 — 문구만 새로 지으면 같은 화면에서 두 안내가 다른 말투로 갈린다.
- **`localizedCaseInsensitiveContains` ignores case, not diacritics.** Pokédex and Catch Log search
  promised accent-insensitive names but each screen had its own matcher built on it, so "flabebe"
  missed Flabébé; the tests only searched ASCII names. Name search goes through the one shared
  `CompanionStore.DexSearchMatcher` (`.caseInsensitive` + `.diacriticInsensitive`), and any new
  searchable list reuses it instead of adding a matcher. Guard:
  `testNameSearchIgnoresCaseAndDiacriticsInPokedexAndCatchLog` queries both screens.

- **팝오버 세로 `ScrollView` 는 콘텐츠 안쪽에 스크롤러 레인을 비운다 — `.reservesScrollerLane()`.**
  홈 탭을 `ScrollView` + 고정 520pt 로 감싸자(상점·가방·도감과 같은 높이), 오른쪽 끝에 붙은 수치(오늘 비용·Peak·추이 막대
  "오늘" 칸)를 스크롤러가 가렸다. 두 경로가 있다: ① 얇은 오버레이 스크롤러(기본)는 스크롤 중 콘텐츠
  위에 뜬다 — 상점·가방·도감 카드의 "구매" 버튼 끝도 같다. ② "스크롤 막대 항상 표시"에선 SwiftUI 가
  **넘칠 때만** legacy 거터(~15pt)를 예약하는데, 홈 콘텐츠가 520pt 보다 짧으면(실측 477.5pt) 거터 없이
  332pt 전폭으로 깔리고 빈 트랙이 그 위에 그려진다.
  **왜 못 걸렀나:** 고정 높이 변경은 "팝오버가 화면 밖으로 넘친다"만 검증했고, 스크롤러와 콘텐츠의 겹침은 어떤
  테스트도 보지 않았다. 오버레이 스크롤러는 스크롤할 때만 보여 정지 스크린샷에도 안 잡힌다.
  **수정:** 스크롤바를 숨기지 않는다(`.scrollIndicators(.never)` 는 스크롤 위치 단서를 없애고,
  사용자가 고른 "항상 표시" 설정을 무시한다). 대신 스크롤 콘텐츠에 trailing 12pt 를 항상 비운다
  (`PopoverMetrics.scrollerInset`) — 스크롤 여부와 무관하게 비워 탭 간 폭이 같다. 설정은 자체 16pt
  패딩이 있어 제외.
  **함정:** `.contentMargins(.trailing, _, for: .scrollContent)` 는 안 된다 — AppKit 이 오버레이
  스크롤러를 콘텐츠 인셋만큼 안쪽으로 옮겨 여전히 텍스트 위에 뜬다(렌더로 확인). 반드시 콘텐츠 **안쪽**
  패딩이어야 한다. 또 스크롤 안에서 폭을 고정하는 자식은 `scrollContentWidth` 를 써야 한다 — 제안 폭보다
  넓은 자식 하나가 열 전체를 다시 전폭으로 넓힌다(`frame(width:)`·`minWidth` 332 자식으로 재현).
  진화 라인의 현재 셀 폭(홈 310pt·도감 302pt)으로는 이 범위에 안 들어 실제 오버플로는 없지만, 페이징
  폭·페이드가 실제 보이는 폭과 맞도록 `scrollContentWidth` 로 바꿨다.
  **회귀 가드:** `ScrollerLaneTests` 가 `Sources/PokeTokenBar/UI` 의 모든 세로 `ScrollView` 가 자기
  클로저 안에서 `.reservesScrollerLane()` 을 쓰는지 괄호 매칭으로 검사한다(주석·문자열 제외, 바깥에 붙인
  패딩은 스크롤러까지 밀어 불인정). 다섯 곳 각각을 빼면 해당 `파일:줄` 로 실패하는 것을 확인했다.
- **A view that sets the cursor must reset it when it disappears, not only when hover ends.** Dex
  links (#394) used `.pointerStyle(.link)`. Clicking one navigates the link away while the pointer is
  still on it, so no hover-ended event arrives and the hand cursor stuck on the next screen. Nothing
  caught it: hover can't be synthesized in tests (offscreen `mouseMoved` events don't drive SwiftUI
  hover), and the PR screenshots were offscreen renders with no cursor. `DexEntryLink` now sets the
  cursor from `onContinuousHover` and resets it in `onDisappear` (only if it set it), via the pure
  `DexEntryLink.cursor(after:wasHovered:)`. **Regression guard:** `DexEntryLinkCursorTests`; with the
  disappear reset removed, it fails.
  **Test trap:** in the test process `NSCursor.arrow` compares equal to `nil` (`nil == .arrow` is
  true), so an `XCTAssertEqual` on `NSCursor?` passes no matter what. Decide with a plain enum and map
  to `NSCursor` only at the call site.

- **숫자 표기 구간은 원값이 아니라 반올림된 문자열로 판정한다.**
  `TokenFormatter.percent` 는 `value == value.rounded()` 로 정수 여부를 보고 아니면 `%.1f` 를 찍었다 —
  79.96 은 정수가 아니라 `%.1f` 로 가서 "80.0%" 가 됐다(88% 는 "88%" 인데 80% 만 소수점). `costCompact` 도
  `usd < 100` 을 원값으로 판정해 99.96 → "$100.0", 9 999.6 → "$10000"(K 구간 대신 5자리)이 나왔다.
  Cursor `usedPercent`·잔여 모드 `100 − x`·리캡 증감 `abs(delta)*100`·토큰 단가 기반 비용은 전부 임의의
  소수라 메뉴바·팝오버·알림에 실제로 나온다.
  **왜 못 걸렀나:** `testFormatterEdges` 는 구간 한가운데 값(88, 88.35, 9.54, 311.4)만 넣었다. 반올림이
  구간 경계를 넘는 값(x.95 이상)이 없으면 "판정 후 반올림" 순서 결함은 보이지 않는다.
  **수정:** 먼저 그 구간의 정밀도로 포맷하고, 그 문자열(파싱값)로 구간을 고른다.
  **회귀 가드:** `testFormatterRoundingBoundaries` — 경계 직전·직후 쌍(79.96/79.94, 99.96/99.94,
  9 999.6/9 999.4). 수정 전 코드로 5건 실패 확인. 스윕: `L.difficultyValue` 도 같은 모양이지만
  `snapDifficulty` 가 유효숫자 2자리로 스냅해 경계 넘는 입력이 존재하지 않아 손대지 않았다.

- **아이콘만 있는 `.plain` 버튼은 히트 영역을 명시한다(#379).** `.plain` 버튼은 라벨 프레임만 클릭되므로
  `Image(systemName:)` 하나를 라벨로 쓰면 글리프 크기(도감 셰브론은 약 7×12pt)가 곧 클릭 영역이라 자주
  빗나갔다. 라벨에 `.frame(width:height:)` + `.contentShape(Rectangle())` 로 최소 24~28pt 를 준다 —
  시각 위치를 지켜야 하면 바깥 음수 패딩으로 레이아웃 폭을 되돌린다(`DexPageButton`). 기존 렌더 테스트는
  픽셀·텍스트만 봤지 클릭 도달 여부는 안 봐서 못 걸렀다. **회귀:** `DexPageButtonHitAreaTests` 가 글리프
  밖·히트 영역 안 지점에 합성 마우스 이벤트를 보내 액션 발화를 확인한다. 스윕: 같은 형태의 나머지
  (`questionmark.circle` 키체인 도움말, 검색 지우기 `xmark.circle.fill`)는 채워진 원형 글리프라 라벨
  프레임이 이미 아이콘 전체라 제외.

- **A species page must not carry an individual's state, and a species-level screen is not the place to change it.**
  The Pokédex detail showed and edited a single Pokémon's held item, trade state and evolution progress
  because the catch log and the species page shared one view. A held item belongs to an individual
  (`instanceID`; graduated ones use `DexEntry.id`), so two Pikachu share one species page but not one slot, and the
  Battle tab's equip control hid which one it changed. Now the Pokédex is species only (count + "N in Box" link),
  the Box lists every owned individual and its detail is the only place that calls `equip`/`unequip`; Battle,
  evolution cards and Home only show the item and link to the Box detail. The live evolution progress is drawn only
  for the raised individual: in its Box detail, and (user, 2026-11-18) read-only on the Pokédex pages of its
  current species and of the species it waits to become, with no skip control or held-item row. Old tests passed because they built one Pokémon per species, where
  species and individual coincide. **Regression:** `BoxTests` source-scans `Sources/.../UI` so only `BoxDetailView`
  may call `.equip(`/`.unequip(`, renders the equip slot locked while listed for trade, and uses two individuals
  of one species. Sweep: held-item rows in Battle entry and the picker, the evolution cards and the Home tile were
  the other readers; none writes.

- **Data keyed by one end of a relation must also show at the other end.** Evolution rules are keyed by the species
  they produce, so a step's card showed only on that target's Pokédex page. A raised Munchlax sat a day at 3/30 pets
  because Munchlax's own page said nothing and the card lived on Snorlax's page. Only trade rules knew their parent
  (`from`), and only the Box used it. **Why the tests missed it:** `EvolutionCardTests` asserted the gap
  (`evolutionCards(for: 686).isEmpty`, "the Pokédex page is about the species"), so a test pinned the missing card as
  intended. Now every rule carries `from` (`EvolutionRuleTable.parents`), and a species page lists the steps into and
  out of it. **Regression:** `DexNextEvolutionTests.testEveryPreEvolutionPageShowsEachSpecialStepOutOfIt` walks the
  whole table (97 steps from 86 parents), and `EvolutionRulesTests` checks every `from` against the fixture's parent.
  Dropping the outgoing lookup fails 97 assertions. Sweep: Box detail already showed the raised and trade steps; the
  unowned page showed no card at all and now shows the same cards.

- **Anchors and measuring views go outside a `LazyVGrid`.** The Box scroll-to-top anchor was `Color.clear` placed
  inside the grid, so it took the first cell and the first Pokémon started in column two. The fix moves it above the
  grid. `testTheFirstBoxCellSitsInTheFirstColumn` counts the cards on the grid's top row, which a text-only render
  test could not see. Sweep: the Pokédex and Bag grids have no scroll anchor; the one `Color.clear` inside the Pokédex grid is a deliberate row filler.

- **A native segmented `Picker` has no width budget.** Adding the Box and Coworkers tabs made the picker 384–492pt
  wide against the 332pt content width in every language but Korean, and it widened the whole popover. The tab bar
  is now icon buttons where only the selected tab spells its name; `testTabBarFitsThePopoverWidthForEveryLanguageAndSelectedTab`
  measures `fittingSize` for every language × selected tab. A new tab or a longer label fails that test before it ships.
- **An OS update changes native controls.** macOS 27.3.1 pushed the Battle sub-tabs (es, pt) past the popover and cut
  floating-pet slot labels with no code change; the width test measured its own copy of the picker and no test
  measured the whole member row. **Rule:** width tests measure the production view and the whole row, in every
  language. The same update stopped backing SwiftUI menu pickers, menus and sliders with NSPopUpButton/NSSlider, so
  AppKit lookups failed or passed absence checks vacuously. **Rule:** find controls by accessibility role, and prove
  the lookup on a present control before asserting absence.

## 에너지 (상시 표시 애니메이션)

- **절전용 정지 상태는 짝 알림 하나에만 복구를 맡기지 마라.** `screensDidSleep` 이 폴링 타이머를 끄고
  `screensDidWake` 만 되살렸다. wake 알림을 놓치면 폴링이 영영 멈추고, 자정 `NSCalendarDayChanged` 갱신이
  남긴 빈 스냅샷(menuTitle "0", providers [])이 재시작 전까지 굳었다(#350, `lastError` 도 비어 무증상).
  **왜 못 걸렀나:** 정지/재개 경로에 테스트가 하나도 없었고, 실기기에서는 알림이 대개 짝지어 와서 재현이
  안 됐다. → 정지 중엔 5분 점검 타이머가 실제 디스플레이 상태(`CGDisplayIsAsleep`)를 보고 복구하고,
  `didWake`·모든 `refresh()` 진입도 같은 검사를 한다. 회귀 가드: `UsageStoreTests` 의
  `testSuspendedPollingProbe*`·`testSystemWakeResumes*`·`testRefreshWhileDisplays*`.

- **메뉴바 상태아이템 = idle CPU 저격수 (두 규칙 필수).** 실측: 라이브 앱 idle ~14% CPU → 수정 후 ~2%.
  ① **`statusItem.button.image` 대입은 반드시 `setDisableActions` 트랜잭션 안에서** (`AppDelegate.setStatusImage`).
  레이어 백드 `NSStatusBarButton` 은 이미지 대입마다 `NSStatusItemScene` 암묵적 전환 애니메이션
  (`updateSettings:transition:` → `NSAnimationContext runAnimationGroup:`)을 돌려 상태바를 재합성한다 —
  5fps 스프라이트 루프면 이 전환이 CPU를 먹는다. `CATransaction.begin()/setDisableActions(true)/commit()` 로
  즉시 반영해 전환을 없앤다(애니메이션은 유지). ② **`.transient` NSPopover 는 `contentViewController` 를
  평생 보유**해 닫혀도 `NSHostingView` 트리가 상주하며 매 디스플레이 사이클 재레이아웃된다(특히
  `Text(_, style:.relative)` 가 `requestUpdate` 로 self-invalidation → `StackLayout.placeChildren` 폭주). 위
  전환 CA 커밋이 이 레이아웃을 flush해 둘이 곱해진다. → `NSPopoverDelegate.popoverDidClose` 에서
  `contentViewController = nil`, 열 때 재생성(`buildPopoverContent`). ③ 메뉴 애니는 팝오버 열림 중 정지
  (`menuShouldAnimate` 에 `!popover.isShown`) — 팝오버 SpriteView가 이미 애니메이션하고, 트래킹 중 상태아이콘
  리드로우는 WindowServer 부하(데스크톱 비컨볼) 위험. **status-item 전용 앱은 occlusion 이 실제로 잘 안
  떠서**(앱이 status item 표시 중엔 occluded 안 됨) occlusion 게이팅은 보조 — 슬립/열림 게이팅이 실질 방어.
  검증 함정: bare/`open -n` 보조 인스턴스는 애니메이션이 안 돌아 14%를 **재현 못 함** → 실측은 설치된
  primary 앱 교체로만. **배터리(idle wakeup) 차원:** CPU% 낮아도 button.image 대입마다 레이어 dirty →
  CA 커밋 → WindowServer 디스플레이 사이클 왕복이 wakeup을 증폭한다(실측 ~47 wakeup/s). `setStatusImage`
  diff-gate(동일 프레임 객체 재대입 스킵 — 애니 프레임은 서로 다른 객체라 정상 통과) + GIF fps 하한
  (`AppDelegate.menuFrameFloor`, 당시 0.4s≈2.5fps) + `Timer.tolerance` 0.5(코얼레싱)로 ~5 wakeup/s(−89%),
  애니메이션 유지. **캡 값 자체는 튜닝 가능하고, 0 은 사용자가 고른 플로팅 펫 "원본"뿐이다(아래 네이티브 fps 항목).** 세 대책 중 CPU 14%의 주범은 CA 전환·팝오버
  상주였고 fps 캡의 몫은 wakeup 을 프레임 수에 비례해 줄이는 것뿐이다(22px 에서도 2.5fps 는 느리다는
  지적이 있어 값을 사용자 선택으로 열었다 — `UsageStore.AnimationQuality` 의 0.4/0.2/0.1. CA 전환이
  제거된 뒤라 14% 당시와 같은 조건이 아니다. 단 **fps 를 올리면 CPU 는 실제로 오른다**: 실측 idle
  0.2s/tol 0.5 = 1.8% → 0.1s/tol 0.1 = 5.1%(2.8배). "CA 전환이 주범이었으니 fps 는 공짜"가 아니라,
  주범이 사라진 만큼의 여유가 생긴 것뿐이다. 그래서 **기본값은 이 설정 이전과 같은 0.4s(powerSaver)**
  이고, 더 부드러운 쪽은 opt-in 이다).
  배터리-vs-AC/thermal 적응·CADisplayLink
  전환은 1인 로컬 노트북 기준 수확체감으로 판정, 미도입(필요 시 Agent Team 계획 참조). (Agent Team 조사 + 실측, 2026-07-22.)
- **프레임 교체는 `button.image` 대입이 아니라 `spriteLayer.contents` 로 한다 — 전환 억제와 다른 축이다.**
  `setDisableActions` 는 NSStatusItemScene *전환 애니메이션* 을 없앨 뿐, 대입 자체가 유발하는 **버튼
  재드로잉**(`NSViewBackingLayer display` → `_NSViewDrawRect`)은 그대로 남는다. 그 재드로잉에는 스프라이트
  22px 뿐 아니라 **2줄 attributedTitle 텍스트 렌더**가 통째로 포함돼, 5fps 루프에서 상시로 깔린다.
  프레임 픽셀을 전용 서브레이어(`AppDelegate.spriteLayer`)의 `contents` 로 넣으면 이미 업로드된 비트맵을
  바꿔 끼우는 것뿐이라 드로잉 경로를 아예 타지 않는다. `button.image` 는 폭 확보용 **투명 자리표시자**만
  두고(크기가 바뀔 때만 재대입) `imagePosition`·텍스트 배치·상태아이템 폭 계산은 AppKit 에 그대로 맡긴다.
  **실측** — ① A/B 프로브(같은 타이머·5fps·2줄 타이틀·60초×2라운드, `/tmp/ptb-probe.swift` 형태):
  `button.image`+CATransaction 2.00ms/프레임 · CATransaction 없이 3.51ms · **`layer.contents` 0.27ms**.
  ② 라이브 앱 `sample` 전후(메인스레드 샘플 비중): 타이머 경로 235/17212(1.37%) → 33/16581(0.20%),
  `CA::Transaction::commit` 163 → 14, `_NSViewDrawRect` 105 → **0**. 타이틀을 끄고 재면 2.00 → 1.43ms 라
  텍스트 렌더는 기여분의 일부일 뿐이고 나머지는 뷰 드로잉 왕복 자체다(= 텍스트만 손봐선 안 없어진다).
  `contentsScale` 은 화면이 아니라 **비트맵 자신의 픽셀/포인트 비율**을 따라야 한다 — 프레임은 `lockFocus`
  합성 시점의 백킹 스케일로 픽셀이 굳으므로, 화면에서 읽으면 1x 외부 모니터에서 스프라이트가 2배가 된다.
  **5-whys(왜 여태 안 보였나):** ① 14%→2% 를 만든 주범(CA 전환·팝오버 상주)이 워낙 커서, 남은 2% 는
  "프레임 수에 비례하는 어쩔 수 없는 비용"으로 읽혔다 — 실제로는 성격이 다른 축이 하나 더 있었다.
  ② 판정을 CPU% 로만 해서 "2% 면 충분히 낮다"에서 멈췄다. 콜스택을 뜨자 그 2% 안에서 드로잉 경로가
  단일 최대 항목으로 드러났다(추정이 아니라 `sample` 로 봐야 보이는 층). ③ fps·tolerance 처럼 *얼마나
  자주* 축만 튜닝 대상으로 보고, *한 번에 얼마나 비싼가* 축은 손댈 수 없는 상수로 취급했다.
  **회귀 방지:** 변환이 실패하면 `setStatusImage` 가 조용히 `button.image` 폴백으로 떨어져 애니메이션은
  멀쩡해 보이는 채로 절감만 사라진다(무성 실패) → `testMenuBarFramesConvertToLayerBitmaps` 가 전 스프라이트
  형태·bob 위상에서 변환을 못 박고, 빈 이미지로 **nil 이 실제 도달 가능함**까지 함께 단언한다(주입 검증).
  스케일은 `testSpriteContentsScaleFollowsTheBitmapNotTheScreen`. (실측 2026-09-01.)
- **fps 캡은 hold 가 아니라 decimate 다 — `max(floor, delay)` 는 애니메이션을 슬로모션으로 만든다.**
  프레임 delay 에 하한을 걸면(`max(floor, delay)`) 프레임 *수* 는 그대로라 각 프레임이 늘어나고, 결과적으로
  **루프 전체가 느려진다.** Gen-V 스프라이트는 55프레임×0.05s(=2.75s, 20fps)라 floor 0.4s 에서 22s 루프
  = **1/8 속도**가 됐다(메뉴바·플로팅 펫 둘 다). 올바른 적용은 누적 delay 가 floor 를 넘을 때만 프레임을
  내보내 **루프 길이를 보존**하는 것(`GIFDecoder.capFrameRate`) — 같은 wakeup 예산에서 속도가 원본이 되고,
  floor 0.4s 면 합성할 프레임이 55→6개로 줄어 오히려 가볍다.
  **5-whys(왜 안 걸렸나):** ① 원 근거가 "22px 에선 2.5fps 와 5fps 가 구분 안 된다"였는데 이는 *프레임
  레이트* 에만 맞는 말이고 *재생 속도* 8배 지연은 시야에 없었다. ② 테스트(`frameDelay(base:floor:)`)가
  **프레임 1개 단위**로만 검증해 — `max(0.1,0.4)==0.4` — 프레임이 55개 쌓였을 때 루프가 8배가 되는 걸
  구조적으로 볼 수 없었다(결함 트리거와 다른 경로로 통과하는 전형). ③ 2프레임 bob 은 늘리기와 솎아내기가
  같은 결과라 이 결함이 드러나지 않았고, bob 과 GIF 를 같은 하한으로 다룬 게 착시를 굳혔다.
  **영구 캡처:** 단일 프레임이 아니라 **루프 총 길이**를 단정한다(`testCapPreservesPlaybackSpeed` —
  옛 hold 방식 주입 시 11.0s/22.0s 를 잡고 실패 확인). 오용된 API `SpriteView.frameDelay` 는 제거했다.
  (사용자 리포트 "툴바 포켓몬이 팝오버보다 느리다", 2026-08-20.)
- **`Timer.tolerance`(및 `Task.sleep(tolerance:)`)는 곧 재생 지연의 상한이다.** tolerance 는 **늦게만**
  발화시킨다(Apple: "fire the timer later than the scheduled time, up to the tolerance"). 배수 0.5 는
  코얼레싱 강도가 아니라 "루프가 최대 1.5배까지 늘어져도 좋다"는 선언이었다 — 2.75s 루프가 최대 4.13s 가
  되어, `tolerance: .zero` 로 정확히 도는 팝오버와 나란히 보면 메뉴바만 느려 보였다(같은 리포트의 두 번째
  원인). 상시 애니메이션 표면에서 이 배수를 정할 땐 **wakeup 절약과 재생 지연을 같이 적어라** — 현재 0.1
  (지연 ≤10%). 가드: `testToleranceDoesNotVisiblyStretchPlayback`(>0 로 코얼레싱 유지 + 최악 지연 ≤15%).
- **항상 뜬 애니메이션 표면은 메뉴바와 같은 idle 규율을 공유한다.** 플로팅 펫(`FloatingPetPanel`)처럼 상시
  표시되는 두 번째 GIF 표면을 더할 땐 메뉴바 규율을 그대로 상속해야 회귀(#102 후속)를 안 만든다. **규율 =
  "캡이 존재한다(>0)"이며 값의 일치가 아니다** — 표면이 크면 같은 fps 에서도 끊김이 더 보여 값은 갈릴 수
  있다(현재는 두 표면이 사용자 설정 `UsageStore.AnimationQuality` 하나를 공유한다 — 표면별로 값을
  갈라야 할 근거가 생기면 그때 프리셋에서 표면별 값을 뽑아라): ① GIF fps 하한
  (`SpriteView(minFrameDelay:)` — 펫은 `store.animationQuality.effectiveFrameFloor`, 메뉴바는
  `AppDelegate.menuFrameFloor`, 팝오버 등 *일시적* 표시는 0=네이티브) + `Task.sleep(for:tolerance:)` 코얼레싱, ② 저전력 모드 정적화(`FloatingPetController.shouldAnimate(lowPower:)`
  — `NSProcessInfoPowerStateDidChange` 관찰 후 콘텐츠 재구성), ③ 숨김/슬립 시 `contentView=nil` 로 프레임 루프 정지
  (팝오버 `popoverDidClose` 패턴). 회귀 가드: `FloatingPetEnergyTests`(fps 하한 clamp·`native` 만 0·팝오버 불변·
  low-power 정적화 순수 판정 — SwiftUI `.task` 타이밍 자체는 호스트 없이 xctest 불가라 순수 경로만 잠금).
  **가드 비대칭 주의:** 펫 캡만 상수로 잠겨 있었고 메뉴바 캡은 인라인 리터럴 `max(0.4, delay)` 여서
  *캡이 통째로 사라져도 테스트가 못 잡았다*. 지금은 두 표면이 같은 프리셋 값을 읽어 비대칭 자체가
  구조적으로 불가능하고, 가드는 프리셋 계약에 걸린다(`testOnlyExplicitNativeChoiceRemovesTheCap`,
  `testTransientSurfaceIsTheOnlyUncappedOne` — 캡=0 주입으로 실패 확인). 상시 표시 표면을 더할 땐
  캡을 반드시 **이름 있는 값**으로 두고 `>0` 를 단정한다. occlusion 게이팅은
  all-spaces/`.floating` 펫이 실제로 거의 안 가려져 메뉴바와 동일 수확체감으로 미도입. (#102 리뷰 지적 반영, 2026-07-22.)
- **네이티브 fps("원본")는 사용자가 직접 고르는 플로팅 펫 전용 opt-in 이다 — 캡 없는 기본값·메뉴바 해제는 여전히 회귀다.**
  `AnimationQuality.native`(`frameFloor` 0)는 스프라이트 원래 delay(보통 20–30fps)로 돈다. 사용자가 팝오버와
  같은 부드러움을 원해 열었다(2026-11-13). 가드는 셋이다: 기본값은 `powerSaver`(저장값을 모르면 거기로
  내려앉음), 메뉴바는 `menuFrameFloor`(`max(frameFloor, 0.1)`)로 `native` 도 10fps 캡 — 22px 에서 이득이 없고
  상태바 재드로잉이 wakeup 증폭 경로다, 저전력 모드는 `effectiveFrameFloor` 로 둘 다 powerSaver 로 다시 캡.
  플로팅 펫 호출부는 날것 `frameFloor` 가 아니라 `effectiveFrameFloor` 를 읽는다(전엔 저전력에서 하한이
  안 걸렸다 — 정적화가 막아 드러나지 않았을 뿐). 가드: `testOnlyExplicitNativeChoiceRemovesTheCap`,
  `testNativeUncapsPetOnlyAndLowPowerCapsIt`, `testFloatingPetReadsTheEffectiveFloor`.

## 알림

- **Codex 사탕은 사용률 하락을 관측해야 다시 지급한다.** Codex는 구독 한도를 다 써도 credits로
  같은 세션을 계속 사용한다. 실제 로그에서도 credits 잔액이 감소하는 동안 주간 사용률은 100%,
  `resets_at`은 같은 값으로 유지됐다. 사용자는 이 상태에서 매 새로고침마다 사탕을 받았다고 보고했다.
  같은 epoch 반복 조회와 ±1초 지터는 #375의 `isNewEpoch`가 이미 막으므로, 보고된 반복 지급의 직접
  원인은 아직 확정하지 못했다. 다만 `evaluateCandyGrants`에는 리셋 시각이 창 규모(세션 30분, 주간
  24시간) 이상 전진하면 100%가 유지돼도 지급 기록을 지우는 경로가 남아 있다. #375 테스트도 Codex 키로
  큰 epoch 전진 시 재지급을 기대했고, credits 사용 중에도 그 기대가 맞는지는 검증하지 않았다.
  새 기준은 Codex primary와 secondary 창에 `epoch`를 넘기지 않아, epoch 변화만으로 지급 기록을 지우지
  않는 것이다. 판정 함수의 기존 계약(`epoch == nil`이면 사용률 하락으로만 재무장)을 그대로 쓰므로 별도
  플래그를 두지 않는다. 기존 세이브에 남은 Codex `candyWindowEpoch`는 더 읽히지 않는다.
  100% 미만을 관측한 뒤 다시 100%에 도달하면 지급한다. credits 보유 여부와 잔액은 지급 조건이 아니다. 앱 종료나 슬립 중 리셋과 재소진이 끝나 중간 사용률을 못 봤으면
  재지급하지 않는다. 최초 시드와 기존 지급 원장은 유지하고, 이미 지급한 사탕은 회수하지 않는다.
  스윕 결과 지급 기록 해제는 `CompanionStore`의 epoch 변경과 사용률 하락 두 경로에만 있고,
  `SaveTransfer`는 원장을 병합해 유지한다. Claude와 Antigravity는 기존 epoch 재무장을 유지한다.
  회귀 가드: `testCodexCreditsAtFullLimitDoNotRegrantWithoutUtilizationDrop`은 app-server 응답을 디코딩해
  `UsageStore → candyEligibleWindows → grantCandies`를 검증한다. primary가 주간인 실제 형태와
  primary=세션, secondary=주간 형태를 모두 다룬다. 잔액 감소, 동일 시각, 지터 왕복, 다음 epoch에서도
  추가 지급이 없고, 99%→100%에만 재지급한다. `testEligibleWindowsCodexOmitsResetEpoch`는 `resetsAt`이
  있는 응답에서도 Codex 창의 `epoch`가 비어 있는지 확인한다. 최초 시드, 재시작, 한도 조회 누락,
  재무장 영속과 Claude, Antigravity epoch 재지급도 별도 테스트로 검증한다. Codex 창에 `epoch`를
  되살리는 결함을 주입해 회귀 테스트가 실패하는 것을 확인했다.

- **사탕 재무장도 util dip 만 믿지 마라 — 창 epoch 를 같이 보되, 휘발성 지터에 재무장되지 않게 하라.**
  Codex는 위 사용률 관측 기준을 따른다. 지급 key 는 안정
  (`claude.fiveHour`)이어야 알림 dedup 과 같은 이유로 `resets_at` 을 key 에 넣으면 안 된다. 그런데
  재무장을 *오직* utilization&lt;100 관측에만 걸면, Mac 이 리셋 구간을 잠자거나 앱이 꺼져 있는 동안
  창이 바뀌고 다음 poll 이 다시 100%면 `candyGrantTier` 가 영원히 1 로 남아 "한도를 여러 번
  찍었는데 사탕이 안 온다"가 된다(#326). 해결: `candyWindowEpoch[key]=resets_at` 을 영속하고, 같은
  key 에서 epoch 가 바뀌면 util 과 무관하게 tier 를 비운 뒤 100%면 재지급. nil→첫 epoch 는 재무장이
  아니다(구세이브 업그레이드 폭탄 방지).
  **그러나 날 것의 epoch 문자열을 단순 `!=` 로 비교하면 안 된다**: Anthropic API 가 매 응답 새로 매기는
  마이크로초(`...00.928794` vs `...00.935515`)나 Codex app-server 의 ±1s 지터, 롤링 5h 창의 분 단위 드리프트로
  인해 매 poll(60초)마다 새 epoch 로 오판되어 100% 상태에서 사탕이 매분 무한 지급되는 결함이 터졌다.
  방지: ① `UsageStore` 에서 ISO8601 초 단위 정규화로 마이크로초 휘발성 제거, ② `CompanionStore.isNewEpoch` 에서
  타임스탬프 차이를 파싱해 창 규모(세션 ≥30분, 주간 ≥24시간) 이상 전진했을 때만 실제 리셋으로 인정(지터·1분 드리프트 차단).
  회귀 가드: `testRearmWhenWindowEpochAdvancesWhileStillAt100`·`testGrantAfterSeedWhenEpochAdvancesWithoutUtilDip`·
  `testLearningEpochForFirstTimeDoesNotRegrant`·`testVolatileMicrosecondEpochDoesNotRegrant`·
  `testCodexJitterEpochDoesNotRegrant`·`testRollingWindowMinorDriftDoesNotRegrant`·`testSessionFullResetWhileStillAt100Regrants`.

- **휘발성 필드를 dedup/identity 키에 쓰지 마라.** 매 fetch/refresh 마다 값이 변하는 필드(예: rolling
  한도 창의 `resets_at`)를 알림 중복방지 키에 넣으면 매번 새 키가 되어 dedup 이 무력화된다 — 주간 한도
  알림이 80·81·84…갱신마다 반복되던 회귀. 임계값 알림은 **엣지 트리거**(직전 tier 보다 높아진 순간만
  발화, 경고선 아래로 내려가면 재무장)로 구현하고, 판정은 부수효과(실 알림 전송·`.app` 번들 가드)와
  분리한 **순수 함수**(`UsageStore.evaluateLimitAlerts`)로 테스트한다 — 번들 가드 때문에 실 발화 경로는
  xctest 에서 조기 return 되어 커버 불가였던 게 무테스트의 원인.

## 상태 파일 이전·병합

- **상태 파일을 옮기거나 합칠 땐 "진행"과 "이 기기 장부"를 먼저 분류하라.** 같은 파일에 살아도 성격이
  다르다 — `usedSinceInstall`·`dex`·`inventory`·`candyGrantTier` 는 어느 기기에서든 참인 **진행**이고,
  `claimedTodayTokens`·`lastDate`·`installBaselineSet` 은 *그 기기가* 어디까지 적립했나를 적은 **로컬
  장부**다. 장부를 그대로 들여오면 옛 기기의 오늘 최고치가 문턱이 되어 `update` 의
  `todayTokens > claimedTodayTokens` 게이트가 이전 당일 내내 거짓 → 새 기기 사용분이 조용히 안 잡힌다
  (자정에 저절로 낫기 때문에 버그로 안 보인다). 반대로 계정 전역 근거로 만들어진 원장(`candyGrantTier`
  — 한도 창 key)은 **버리면** 같은 창에서 재지급된다. 이전·병합 경로를 만들 땐 필드를 전수로 이 두 부류에
  넣어 보고, 로컬 장부만 새 기기 기준으로 다시 잡는다(`SaveTransfer.rebasedForThisDevice`). 회귀 가드:
  `testTransferDayTokensStillCountAfterRebase` — 재정렬 없는 대조군을 같이 돌려 결함 조건이 살아 있는지도
  함께 확인한다(테스트가 트리거 브랜치를 실제로 밟는지 보증).
- **Time mode credits from a monotonic clock, with no daily cap.** Time mode
  (`ActiveTimeMeter`, `CompanionStore.creditActiveTime`) credits virtual tokens for active minutes. Intervals
  come from `ProcessInfo.systemUptime` (monotonic, stops in sleep) with a per-tick step cap, so a clock change
  or a long sleep cannot mint tokens; the wall clock is never read. The 8-hour daily cap and its
  `timeActiveDay`/`timeActiveSeconds` ledger were removed (the cap was a product limit, not a guard: the step
  cap and the uptime source already stop every over-credit path). Old saves still load, since the retired keys
  are ignored on decode. Provider deltas
  keep advancing the usage ledger in time mode and are simply not credited; switching back also skips the
  first refresh's delta, because usage seen for the first time after the switch happened in time mode. A user with no coding agent has no provider data, so the install
  baseline is set by the first time-mode tick instead of by `update()`.
  Guards: `TimeModeTests` (12 h in a day all credited, clock jump, sleep/idle, no retro credit, retired ledger decodes).
- **Read a rotated file into memory before any write that can prune it.** Snapshot restore took
  the pre-restore safety snapshot first; at exactly `maxSnapshotsToKeep` files that 11th snapshot
  pruned the oldest one, so restoring the oldest entry read a deleted file. The restore test only
  used two snapshots, below the retention limit where pruning never runs. Load and validate the
  selected snapshot first, then write the safety snapshot and apply the in-memory data; an
  unreadable selection must fail before anything is written or pruned.
  Guards: `testRestoreOldestSnapshotAtRetentionLimit`,
  `testRestoreUnreadableSnapshotLeavesStateAndSnapshotsUntouched`.
- **정규화는 "디코드 가능한데 쓰면 트랩인 값"까지 — 체인 내 중복 종 id.** `DexEntry.chainOrder`·
  `MonState.pathIDs` 에 같은 종이 두 번 들어간 세이브(손편집·외부 불러오기)는 디코드에 성공하지만,
  도감 이름 조회(`dexResolveChainNames` 오프라인·온라인 양쪽)·놓아주기·졸업이 그 배열로
  `Dictionary(uniqueKeysWithValues:)` 를 만들어 `Duplicate values for key` 로 앱이 죽는다. 디코드 성공이라
  `.corrupt` 복구도 안 걸린다.
  **왜 못 걸렀나:** `sanitized` 는 수치 트랩(토큰 상한·`totalForms`)만 다뤘고, 컬렉션 불변식(중복 없음)은
  "정상 플레이로는 안 생긴다"는 이유로 검사 대상이 아니었다 — 그러나 이 함수의 존재 이유가 손편집 입력이다.
  **수정:** `sanitized` 에서 `chainOrder`·`pathIDs`·`plannedPathIDs` 의 첫 등장만 남기고, `stageIndex` 는
  dedupe 전의 현재 종 위치로 다시 맞춘다. 디스크 로드·스냅샷 복구·불러오기가 모두 이 함수를 지난다.
  **회귀 가드:** `SaveTransferTests.testDuplicateSpeciesInSavedChainsAreRemovedOnLoad` — 수정 전엔
  `Fatal error: Duplicate values for key: '1'` 로 프로세스가 죽는 것을 확인.
  **스윕:** `CompanionStore` 의 나머지(`claimedTodayTokensByProvider` 키)는 딕셔너리 키라 유일하다. 세이브
  밖의 사용처(로그 스캔·PokéAPI 스탯)는 이 입력 경로가 아니라 범위 밖.
- **A one-time save migration keys on a version field, not on an old field being present.** The six-slot
  party (`CompanionState.party`) replaced `friendEntryIDs`. The decoder builds the party from the old list only
  while `partyVersion` is below `CompanionState.currentPartyVersion`, then sets the current version. Keying on
  the old key would re-add friends whenever a stale `friendEntryIDs` rode along in an imported or hand-edited
  save, undoing Send to Box. Launch, import and snapshot restore all decode through `CompanionState.init(from:)`
  and then `SaveTransfer.sanitized`, so the decoder is the one place to migrate.
  Guards: `PartySlotsTests.testASaveAlreadyOnPartiesIgnoresALeftoverFriendList`,
  `testAnImportedOldSaveMigratesThroughTheEnvelope` and the other `testAnOldSave…` cases.

## 렌더 기하 (스프라이트·이미지)

- **`.resizable()` + `.frame(w:h:)` 는 "맞춤"이 아니라 "늘여 채움"이다.** 대조 없이 정사각 프레임에 넣으면
  비정사각 원본은 그대로 왜곡된다. 이 부류가 오래 안 잡힌 이유가 핵심이다 — **정적 자산이 전부 정사각이라
  증상이 안 났다**(종 PNG 96×96, 아이템 30×30). 왜곡은 캔버스가 종마다 크롭된 **Gen-V 움직이는 GIF**
  에서만 드러났다(잭키 #325 는 36×66 → 가로 1.83배 뚱뚱, 피카츄 #25 50×46, 팬텀 #143 74×75). 즉 정적
  경로만 검증한 테스트는 통과하면서 GIF 경로를 통째로 비워 둔다. 규율은 셋이다:
  ① 원본 비율은 한 곳(`SpriteFit.size`)에서만 계산하고 **모든 렌더 경로가 그걸 공유한다** — SwiftUI
  (`SpriteView`·`ItemIconView`)든 AppKit `draw(in:)`(메뉴바 `menuBarLayout`)든.
  ② **바깥 슬롯은 정사각으로 유지하고 안쪽 이미지만 줄인다** — 진화 라인·도감 그리드의 폭 계산
  (`EvoLineView.rowWidth`)이 칸을 정사각으로 전제하므로 바깥을 건드리면 레이아웃이 흔들린다.
  (메뉴바는 예외: 세로 22 고정 + 가로는 맞춘 폭 — 정사각 고정이면 세로로 긴 종 좌우에 죽은 여백이 생겨
  사용량 숫자와 벌어진다.)
  ③ **크기가 0 인 원본**(디코드 실패)은 0 나눗셈이 되므로 정사각 폴백으로 막는다.
  회귀 가드(`SpriteAspectRatioTests`)는 실제 PokeAPI 캔버스 치수를 넣고, **"비정사각이 정사각으로 나오지
  않는다"는 트리거 명제를 따로 둔다** — 이게 없으면 원본이 애초에 정사각인 케이스로도 전부 통과한다.
- **In a fixed-height slot, fit the height, not a square.** The menu bar still fitted a 20pt
  square after the fix above, so a wide canvas was sized by its width: Swanna #581 (137×69) came out
  10pt tall, Tynamo #602 (57×19) under 7pt, and 345 of the 649 species missed the full 20pt height.
  The tests missed it because their widest fixture was Pikachu (50×46), where width and height
  barely differ, and the wide case asserted the square rule ("fills the 20pt content box" on the
  width). `menuBarLayout` now fits 20pt tall up to `menuBarSpriteMaxWidth` (36pt, 645/649 at full
  height). Measure a new cap against every canvas in the dex, not the cached few; the guard is
  `testWideSpriteFillsMenuBarHeightUntilTheWidthCap` with the real Swanna and Tynamo canvases.

- **Sprites from different sources must be cropped to their content at load, not fitted as raw canvases.**
  A report said the animations from different sources "differ a lot in size". Measured on 40 sprites
  (30 species, 10 Megas; static, GIF, shiny, back) at the 76pt Home box: the opaque height ran from 24 to
  76pt (median 58) because PokéAPI PNGs sit in a 96px canvas with 25–70% padding while the GIFs are tight,
  so the same Caterpie drew 28pt as a PNG and 73pt as a GIF. Sprites were also centred, so feet floated at
  different heights (median 9pt above the bottom, up to 26pt). The cause is that `SpriteFit` fits a
  canvas, and canvases are not comparable across sources. Why no test caught it: every fit test used one
  fixture shape, and the screenshot tests drew one source at a time. `SpriteFrame` now crops every PNG
  and GIF once, at decode (`SpriteLoader.cachedImage`/`image`/`rememberFrames`, `GIFDecoder.frames`), to the
  opaque box of the union of all frames (alpha above 16), so a frame never changes size mid-animation, an
  empty frame does not count and an all-empty sprite stays uncropped. `SpriteView.fitted` draws the
  cropped image aspect-fit into the box minus `SpriteFit.margin` (2% per side) and bottom-anchored, and
  `SpriteVisibleTop.inset` uses the same geometry. Any new sprite source must enter through
  `SpriteFrame.decode`/`decodeStill`; a new draw path must fit with `SpriteFit.contentBox` and anchor
  to the bottom. After the fix, the height at 76pt runs 38–72pt (median 70) and the median bottom gap is
  2pt. Real static/GIF pairs of one species still differ (median 8pt, max 34pt at 76pt, 8 of 33 pairs
  within 1pt) because the two sources draw different poses and aspect ratios; an aspect-fit cannot remove
  that, and animations that stretch (Greninja's jump, Mega GIFs on wide canvases) draw smaller because the
  union box is wider. Tests: `SpriteFrameTests` (union over frames, empty frame, no opaque pixel, static vs
  animated drawn height ±1pt for the same subject on different canvases, bottom gap equal for tall, wide
  and square shapes; injecting `.center` alignment or skipping the static crop fails them). The decode
  adds a one-time scan: 14ms per GIF on average, 34ms worst (-O), 33 sampled GIFs; frame bytes are
  unchanged for tight GIFs, so `capFrameRate` keeps its savings. `SpriteSizeShotTests` (opt-in with
  `PTB_SPRITE_SIZE_DIR`) re-measures all of this.
  Follow-up for the wide poses: `SpriteFit.animatedSize` scales a GIF up to its static art's drawn height
  when the plain fit draws it under 85% of that height, by at most 1.4 times its fitted width, never
  smaller; `SpriteView` clips the overflow at its own slot and uses the cached static PNG as the
  reference (no reference, plain fit). A 1.25 cap left Mega Charizard X at 0.79 of the PNG's visible
  height (frame 0, 76pt), which still read as a size jump; at 1.4 it is within 15%. Tests:
  `SpriteAspectRatioTests` (rule, cap, never shrink, no reference, bubble anchor) and `SpriteFrameTests`
  (a Mega Charizard X shaped fixture compares the visible height of frame 0, not the union box; removing
  the slot clip fails the other view test).

- **Scaling a pose past its fit, then clipping at the slot, cuts the Pokémon.** Vanillite (dex 582) lost its
  right edge and left bubbles. Its GIF is 55×45 with the body at x 30..53 in most frames and bubbles that
  reach x 0 and 54 in a few, so the union crop stays the full canvas; the static art is tall (24×36), so the
  rule above scaled the pose 1.22x and the slot cut about 5px of source per side. Measured on the 9 sprites
  the wide-pose rule changed, the body (median frame) reached past the slot in 8 of 9: Greninja 14.6pt, Tinkaton
  14.0pt, Koraidon 9.9pt, Mega Gyarados 9.8pt, Mega Charizard X 8.4pt, Mega Venusaur 7.5pt, Mega Garchomp
  6.6pt, Lugia 3.2pt at 76pt. Why no test caught it: the fixtures were solid full-width rectangles measured by height,
  and the clip test asserted the cut as the intended behavior. `SpriteBody.span` measures the median
  frame's left and right opaque edge once per animation (cached by first frame). `SpriteView.fitted` shifts
  the image by `SpriteFit.bodyOffset` so that span sits in the middle of the slot, and `animatedSize` stops
  the growth where the span's width fills the box, never below the plain fit. Effects outside the body
  (Vanillite's bubbles) may be cut at the slot. The bubble anchor's central band follows the body center
  (`opaqueTopFraction(of:center:)`), and the speech bubble stays centered on the slot, now the body.
  The cost is part of the earlier gain: bodies that fill the union width keep little of it (76pt: Greninja
  1.02x, Tinkaton 1.02x, Mega Venusaur 1.03x, Mega Garchomp 1.10x, Koraidon 1.13x, Mega Charizard X 1.14x,
  Mega Gyarados 1.18x); Vanillite (1.22x), Lugia (1.40x) and Corviknight (1.23x) keep it. `animatedSize` has
  two callers (`SpriteView.fitted` through `imageSize`, and `SpriteVisibleTop.inset`); both pass the span.
  Tests: `SpriteAspectRatioTests` (off-center narrow body centered and scaled by its width, body as wide as
  its union capped with no shift, median span, bubble band and anchor) and `SpriteFrameTests`; disabling
  the cap and the shift fails them. `WidePoseShotTests` (opt-in with `PTB_WIDE_POSE_DIR`) renders the
  production `SpriteView` and writes each body's shift and overflow.

## 프로세스 제어·업데이트

- **"나중에"는 이 버전을 다시 안 보여 주는 스킵이지, 다음에 또 물어보기가 아니다.** `skipCurrent()` 가
  `skippedUpdateVersion` 에 한 번 쓰면 `check()` 는 그 태그를 `available` 에서 빼고, Settings 의
  `else` 는 `available == nil` 을 "최신"으로 읽는다. 배너를 숨기는 것과 최신임을 선언하는 것은 다른
  상태다. 스킵한 릴리스는 `skipped` 로 남기고 Settings 는 "건너뜀" + 업데이트/다시 알리기를 보여 준다.
  더 새 태그는 배너로 돌아온다. 회귀: `testSkippedReleaseStaysVisibleAndANewerOneReturnsToTheBanner`,
  `testShowAgainRestoresTheBannerAndUpdateUsesTheSkippedRelease`.

- **쿨다운 스탬프는 *검증까지 통과한* 조회에만 찍는다.** `UpdateChecker.check` 가 GitHub 호출 *전에*
  `lastChecked` 를 쓰면 네트워크·파싱 실패도 30분 쿨다운을 시작해, 팝오버를 다시 열어도(`minInterval`
  디바운스) 재시도가 막히고 배너가 조용히 안 뜬다. "응답을 받았다"도 성공이 아니다 — 태그가 `MAJOR.MINOR.PATCH`
  가 아니면(`v2.6.0-beta.1`·`latest`·`v2.5`) `isNewer` 가 숫자 아닌 부분을 0 으로 읽어 prerelease 가 정식과
  같게, 쓰레기가 `0.0.0` 으로 비교된다. 실패·불안전 URL·지원하지 않는 태그는 스탬프하지 않고, 정규화
  (`normalizedReleaseVersion`)까지 통과한 릴리스만 스탬프한다. 조기 스탬프가 없어지면 겹친 `check()` 가
  동시에 나갈 수 있으므로 in-flight 가드도 둔다. 회귀(세 가드 각각 결함 주입으로 실패 확인):
  `testFailedCheckDoesNotStartTheCooldown`, `testRejectedReleaseUrlDoesNotStartTheCooldown`,
  `testMalformedOrPrereleaseTagIsAFailedCheckAndDoesNotBlockTheNextOne`, `testOverlappingChecksShareOneFetch`.

- **`pgrep -x <name>` 은 실행 파일의 정체성 검사이지, 기다리는 특정 프로세스에 대한 검사가 아니다.**
  중복 인스턴스가 떠 있는 동안 실행될 수 있는 모든 wait-for-exit 루프는 PID를 받아야 한다. `UpdateChecker`가
  자동 업데이트 시 앱 종료를 기다릴 때 `pgrep -x PokeTokenBar`를 쓰면, 중복 인스턴스가 살아있는 동안 루프를
  결코 빠져나오지 못하고 20초 타임아웃을 온전히 소모한다(#175). `ProcessInfo.processInfo.processIdentifier`로
  종료 대상 프로세스 PID를 전달하고 `kill -0 "$3"`로 특정 프로세스의 종료를 대기한다.

- **An empty SwiftUI `Settings` scene is still a real window.** The menu bar app registered
  `Settings { EmptyView() }` solely to satisfy its SwiftUI `App` entry point, although actual
  settings are hosted inside `PopoverView`. This leaves an unnecessary standalone Settings
  window available to framework launch/reopen behavior; the declaration predates the reported
  update. Keep the SwiftUI `App` and delegate adapter, and use `_EmptyScene()` instead of
  registering a window. The public underscored empty scene is present in macOS 14's SwiftUI;
  a bare empty `SceneBuilder` body does not compile with the macOS 14.5 SDK. Existing navigation
  tests only exercised
  the popover's settings flag and missed the separate framework-owned scene. Compare actual
  SwiftUI cold launch and status-item popover placement: changing startup to manual AppKit
  introduced clipped first-show geometry and was removed rather than adding placement code.

- **OCR output is an interpretation of rendered pixels.** `ZeroUsageHomeRenderingTests`
  failed on CI because Vision ranked `이번 달 일벌` before the correct `이번 달 일별`
  at the same maximum confidence. The saved fixture visibly contained the correct caption
  and chart; fixed-2× capture and lexical hints did not change the candidate ordering.
  Match the exact localized chart caption within one candidate from one observation's
  maximum-confidence tie, identically in both history states. Do not combine candidates,
  accept lower-confidence alternatives, or seed recognition with the expected vocabulary.
  Period summaries retain their top-1 text assertions. Hiding `MonthDailyTrend` must still
  fail the historical-chart assertion. Keep explicit pixel density, candidate diagnostics,
  and both CI fixture PNGs so recognition failures can be checked against rendered pixels.
  Other OCR harnesses passed the same CI runs; this repair is limited to the failing fixture.

- **A native coordinate test must hit the requested glyphs and await the whole transition.**
  CI run `41867694174` failed only the new region-chip test: Kanto's Maple card remained
  visible after one Johto click, although the local full gate passed. The test clicked the
  midpoint of Vision's whole observation and bypassed the existing navigation helper's
  bounded transition retry. Vision can combine adjacent chip labels into one observation,
  and native SwiftUI hit testing can lag the first rendered pixels. The original test saved
  neither click bounds nor pixels, so the CI log could not distinguish those two paths.
  Resolve the label's substring range against the same `VNRecognizedText` candidate and use
  its glyph bounds; do not fall back to the merged row's midpoint. Check the complete target
  state from one OCR snapshot before and after each bounded attempt, stopping immediately
  on success so a late first click is not blindly toggled back off. The class sweep found
  existing Back-navigation transitions already used a bounded retry; keep this repair on
  the new region interaction. Preserve exact both-visible → Johto-only → both-visible checks,
  log selected candidates/bounds, and save before/filtered/restored/failure PNGs into CI's
  existing native-render artifact. `testClickBoundsFocusOnTheRequestedTextInsideAMergedObservation`
  fails when glyph bounds are replaced by the full observation. The real CollectionView
  interaction must still fail if the production region selection is disconnected, even after
  all retry attempts. No production UI behavior or CI gate is changed for this harness repair.

- **A test must wait on the model, and a retry or a CI step that only passes by luck is not a fix.**
  `testRegionChipFiltersMountedCollectionAndTogglesBack` clicked the chip and then re-read the grid
  by OCR every second, clicking again when the grid had not changed. The chip is a toggle, so a
  grid that lagged behind a click that had worked was clicked back off, and the test failed on the
  fifth attempt with the chip checked and the old grid still on screen. It ran green alone (20/20
  on CI) and failed 3 of 12 when run with its classes (`UI_TESTS_DEX`), so every earlier look at it
  in isolation said "fine". A one-retry CI step (#27) hid the rate and its own edit broke `ci.yml`
  (a lost space made the workflow invalid, so no job ran and the PR merged on GitGuardian alone).
  The test now mounts `DexGridView` with a binding it owns and presses once, then waits for that
  binding (the model) before it looks at pixels; a press is repeated only while the binding has not
  moved. Animations are off in the harness, and the pixel wait has no click in it. The same loop on
  CI: old test 3/12 in both quiet and CPU-stressed runs, new test 12/12 in both. `workflow-lint.yml`
  runs actionlint as its own workflow, because a lint job inside an invalid `ci.yml` never starts.
  `scripts/invariant-tests.sh` runs the repo-wide scanners (every View `@MainActor`, no Hangul in UI
  sources, every language) that a focused `--filter` skips. When a UI test is flaky, loop the whole
  CI shard (`UI_TESTS_DEX`) under load; do not loop the one test.
- **Use unambiguous fixture words for exact OCR navigation assertions.**
  `DexBackNavigationTests.testBackFromDetailReturnsTheLogToWhereItWas` failed in CI run
  `39184274574`: after Back, Vision read the artificial oldest-catch label `Mon1` as
  `Mont`/`Monl` even though the rendered log had reached its bottom rows. Retrying the same
  pixels could not recover a candidate that was absent. A subsequent successful feature-branch
  run used `Oldest`, but that fixture repair had not reached `main`. Name only the first catch
  `Oldest` and keep the exact OCR match, rendered-row click, Back round trip, and segment-switch
  reset assertions. The production `CollectionView` and OCR candidate acceptance stay unchanged.
  This keeps the guard focused on restoring the viewed catch row rather than reading an
  ambiguous digit in a synthetic name.

- **A wider navigation label must not squeeze numeric period summaries.** Adding the localized
  recap capsule to the home's fixed-width summary row left too little space for its week/month
  labels and costs: the real English and German popovers split `$31.64` and `$121.30` across
  lines. The existing production render used Korean with costs disabled, so it never exercised
  that combination. Preserve the period totals' intrinsic width and let `ViewThatFits` move
  the recap button to a trailing row when the inline arrangement does not fit. If the two period
  groups alone exceed the content width (German `Nicht verfügbar`), stack those groups too;
  forcing their combined intrinsic width expands and clips the entire popover. The sibling
  Claude account period row has no recap control and does not share this trigger.
  `testRecapLabelKeepsPeriodCostsOnOneLine` renders the full production popover in English
  and German with costs enabled and requires each complete amount in one top-ranked OCR
  observation. Restoring the previous inline row makes both languages fail; joining OCR
  observations would conceal the broken digits. `testUnavailablePeriodCostsKeepGermanHomeWithinPopover`
  also requires the full leading home captions and both unavailable labels, so a clipped
  popover cannot pass merely because its trailing recap button remains visible.
  Match OCR recognition languages to each fixture: inheriting Korean for English made CI
  read `This` as `Thls` despite correct pixels. The period-cost fixtures retain strict labels
  and complete amounts; the original Korean quiet-day fixtures own the strict chart assertion.
  On the same CI image, English-only recognition corrected the period label but still read
  the unrelated chart caption `Daily` as `Dally`; do not teach OCR that misspelling or relax
  the original chart guard to make a period-row regression pass.
- **`FormMetadataNoteRenderingTests.assertNote` failed on CI with the loaded details never read.**
  Two of five CI runs on one branch failed `testDexExplainsTheDisplayedFormRatherThanTheOriginalSelection`
  in 10 to 13 s: the OCR text had no `grass` (the type chip) and no note, so the helper never saw a
  loaded screen within its 5 s window. Main runs before and after did not show it. The window is
  now 20 s, which only helps if the screen was merely slow; the root cause is not confirmed. If it
  fails again, check whether the detail load or the OCR is the missing piece before widening
  further.
- **Do not OCR rendered pixels that the assertion does not read.** `SnapshotHistoryRenderingTests`
  OCR'd the whole 1900 pt Settings page up to three times per state, plus a whole-page diagnostic
  pass, so two tests took 217 of 358 s on CI. One render per state is checked for rows and texts
  together, saved as the screenshot, and OCR starts at the backup section.

## YPoke 대결 봇

- **A battle the bot cannot run must say why, where the challenger and the opponent both see it.**
  A colleague linked the app right after installing it, but no Pokémon ever reached the bot: a fresh
  install starts with an egg and uploads nothing until it hatches, and off the office network nothing
  arrives at all. `/대결 @colleague` then answered only with an ephemeral "아직 파티를 올리지 않았어요",
  which read as "the battle does nothing", and the upload server logged no requests, so the bot log
  could not tell the two apart. The test covered the message text, not who sees it or the egg path.
  The upload server now logs each request's method, path and status (no query, token or address). The bot now tells linked-but-empty apart from never
  linked (`Store.is_linked`), posts both in the channel with the next step, and the app's battle tab
  says an egg sends nothing (`testAnEggWithNothingChosenSendsNothing`,
  `test_linked_opponent_without_an_upload_gets_the_egg_and_network_hint`).
- **A run battle won with nobody left standing must end the run.** A last member that knocks out the foe's last
  one and faints on its own recoil wins (the hit side is checked first), so the bot answered `won` with the next
  battle and a carry of all zeros, and that next battle crashed on an empty roster (`IndexError` in `_Team`). The
  gym tests only won runs with members to spare, and the golden runs never drew a recoil double KO until the
  status moves changed the turn order. Now a win whose carry has no member above 0 HP gives no `next` and no carry,
  like the last battle of a run (`test_a_run_win_that_leaves_nobody_standing_ends_the_run`). Class sweep: the
  carry is the only state a run passes on; `awake` already skips members carried at 0 HP.
- **A permanent PokéAPI cache key changes when the cached shape grows.** Moves gained PP and
  secondary-effect fields; the old `move/{id}` rows lack them, so the key is now `move-v2/{id}`.
- **A Pokémon that faints on its own move must end the turn for its side, not just for the loop's first check.**
  In 3v3 a first mover that fainted from recoil (Double-Edge, Life Orb, Struggle, confusion) was still the
  target of the slower foe's move in the same turn, so the log showed its knockout twice. `simulate` fixes the
  two actives per turn and only skipped an action when the *actor* had fainted, never when the *target* had.
  In 1v1 `_exhausted` ended the battle right after the faint, so every 1v1 test passed, and the existing recoil
  test (`test_recoil_can_knock_out_the_user`) called `_act` directly and never saw the second mover. Class
  sweep of `battle.py`: confusion self-hit shares the same loop guard; poison, weather chip and Leftovers
  already skip `hp == 0` and run before the replacement comes in; successors take no action before the next
  turn. A move that faints both sides keeps the old rule: the hit side is checked first, so a 1v1 double KO
  is a win for the attacker. Tests in `test_roster_battle.py` hit the exact trigger (3v3 with a recoil or
  Life Orb KO on the first mover).
- **State that travels with an offered Pokémon must be settled at completion, not read from the listing.**
  A Pokémon offered in a trade carries its held trade item to the receiver, but the bot stored the entry as it was
  when the offer (`give`) or the pick (`back`) was made, and `_complete` only checked that the id was still in the
  owner's pool. The sender could take the item off in between: the bag got it back and the receiver still got the
  snapshot's copy. Putting a different item on lost it instead (`applyTrades` cleared any trade item the sender held).
  The existing trade tests only ever changed the pool by removing an individual, never an item on one that stayed,
  and the app tests applied hand-built deliveries that never disagreed with the sender's state. Now the item slot of
  an individual in an open trade is locked in the store (`equip`, `unequip`, Linking Cord), the bot rewrites the item
  in both entries from each owner's latest pool at completion, and each delivery says which item left (`give_held_item`)
  so the sender removes exactly that one (off the Pokémon, else out of the bag). The lock set comes from the bot
  (`locked_ids`), plus the offer the app just sent. Class sweep of what can change on a listed Pokémon before
  completion: nature changes only on the raised one, which is never in the pool; a dex entry cannot be released or
  made the raised one by the user; evolution by Linking Cord used up the item, so it is locked too; a battle pick or
  raised Pokémon leaves the pool and `_complete` refuses (retry, no duplicate); a traded-away friend is removed by
  `save()`'s friend reconcile. Residual: an offer the other player picks in Slack reaches this app at its next sync
  (up to a minute), and a pool upload lags a few minutes, so an unequip in that gap is settled by `give_held_item`
  on delivery rather than prevented. Tests: `TradeItemLockTests`, `test_trades.py` (item taken off, put on, swapped).
- **A move whose power depends on the battle must not hit at PokéAPI's listed number.** Last Respects always hit at
  50 and Eruption at 150 at any HP: `_power` multiplied `move.power` by the ability and nothing else, and PokéAPI has
  one number per move. The tests built every move with a fixed power and `_power` took no target or battle state, so
  no test could have asked for a different number. Now `ypoke/move_power.py` holds one rule per move id (Gen 9,
  checked against Showdown's `basePowerCallback`/`onBasePower`) and `battle` resolves every move through it before
  scoring or hitting; the battle tracks what the rules read (fainted teammates per side at turn start, hits taken,
  who moved this turn, a hit by the foe, a stat drop, last turn's failed move, a knocked-off item). Weather Ball also
  changes type, so `move_power.typed` runs before the type is read anywhere. A Knock Off that takes a Choice item
  also ends the Choice lock. Class sweep: every non-status move in Showdown's `moves.ts` with a `basePowerCallback`,
  `onBasePower`, `onModifyType` or a power change in `onModifyMove` (past-generation moves included, since a
  learnset comes from a Pokémon's newest game), checked against the 458 attacking moves of `foe_moves.json`: 31 moves
  and Supreme Overlord implemented; left at listed power are moves that need state the battle does not model
  (terrain, consecutive-use streaks, Terastallization, doubles, the partner's Fusion move, damage from any source this
  turn), random power (Fickle Beam), type by form or IVs, and fixed-damage moves PokéAPI lists at power 1 (Ruination,
  Comeuppance). Moves PokéAPI lists with no power (Low Kick, Reversal, Gyro Ball…) never reach a battle:
  `attacking_moves` drops them. Tests in
  `test_move_power.py` hit each rule's boosted and plain branch, and the battle-state ones go through `simulate`/`_act`
  with a spy on the power actually used; each rule and each state line was broken once to see its test fail.
- **A replay must carry every change the app draws, not only what the app tracked first.** In the gym replay a
  Mega-evolved or form-changed fighter kept its base sprite for both NPCs and the player: `_events` sent only
  switch, move, damage, faint, status and finale, the rosters send one fixed `pokemon_id` per member, and the replay
  and the result team strip drew that id. Slack's narration had the Mega, so nobody missed it in the bot. The bot tests
  pinned the event types to that set, and the app fixtures had no form-changing member, so neither side could notice.
  Now a `form` event (`pokemon_id`, `kind`, plus `member` so an older app still decodes the reply and skips the type)
  follows the member's switch, and the app keeps it per member, so a Mega that a pivot brings back stays Mega. Class
  sweep of what the battle changes on a fighter: HP, status and forms reach the replay; stat stages and weather are
  log-only by design (`bot/API.md`). Surfaces that draw a gym fighter: the replay and the result team strip follow
  the form; the Battle tab's recent battles are Slack battles, not gym ones. Tests: `test_gym_api.py` (form events
  for an NPC Mega, a player Mega, Terastal, Stellar, Origin; a teal mask sends none), `GymReplayTests` (one member
  only, status kept, pivot return, a Mega with no sprite).
- **A move's accuracy and crit rate must not be taken from PokéAPI when its Gen 9 rule says "always".** Flower Trick
  (870) never missed but crit only at the base rate, because PokéAPI gives it `crit_rate` 0; Tachyon Cutter (911) always
  missed, because PokéAPI gives it accuracy 0 rather than null. The battle read both numbers as they came, and no test
  used either move. Class sweep of Gen 9 always-crit moves: Frost Breath, Storm Throw, Wicked Blow and Surging Strikes
  already carry `crit_rate` 6; Flower Trick is the only gap (Zippy Zap is left alone on purpose). Never-miss moves:
  every other one has accuracy null. Now `always-crit` and `never-miss` handlers run by move id from
  `data/battle/moves.json`; `test_flower_trick_always_crits_and_never_misses` and
  `test_tachyon_cutter_never_misses_despite_pokeapis_zero_accuracy` run 40 and 20 seeds, and taking either key out of
  the data fails them.
- **A defect injection that edits a source file and reruns within the same second can test a stale `.pyc`.** Python's
  bytecode cache checks the source's whole-second mtime and size, so two mutants of one file with the same length,
  written within a second, share a cached mutant: four field-state injections reported "missed" while the test caught
  the edit when run by hand. Run injection loops with `PYTHONDONTWRITEBYTECODE=1` after clearing `__pycache__`.
- **Every state a move leaves must have a narration label.** Lock-On, Foresight, Miracle Eye, Torment, Imprison,
  Electrify, Powder, Tar Shot, Focus Energy and Laser Focus ended with a `VolatileEnd` whose kind was missing from
  `VOLATILE_LABEL`, so the Slack narration of any battle that used one raised `KeyError`. The goldens replayed those
  battles but only stored the event log; nothing narrated them, and the narration tests built their own events by
  hand. Now `test_every_state_a_move_leaves_has_a_label` checks every `State` handler's key, and
  `test_every_replayed_battle_narrates` narrates each PvP golden battle. Removing the Lock-On label fails both.
- **A replay walk that steps through a list must step by a number coprime with its length.** The PvP replays picked
  each member's effect moves at `slot * 3` and `slot * 7 + 1` and its ability at `slot * 5`, modulo the list length.
  With 381 effect moves (3 × 127) the first pick reached only a third of them, and with 45 abilities the walk used 9.
  Nothing failed because the other pick and the focus cases still ran every handler; adding 18 moves made the length
  399 (3 × 7 × 19) and 68 handlers dropped out of the replays at once. Now `_stride` takes the first step from 3, 7
  and 5 up that shares no factor with the length, so every index is reached whatever the length.
- **Contact is a move flag, not the physical category.** Rocky Helmet chipped a Meowscarada's Flower Trick, and Static
  never answered Grass Knot: PokéAPI has no contact flag, so every contact check read `move.physical`, and the data
  said so in a "physical stands in" note. Every contact test used Tackle or Body Slam, physical moves that do make
  contact, so no test held a physical move without contact or a special one with it. Now moves carry Showdown's
  `flags.contact` (`generate_battle_data.py --showdown-flags`) and every hook asks `battle.makes_contact`, which
  also covers Long Reach, Punching Glove and Protective Pads. Class sweep: Rocky Helmet, the contact abilities, the
  contact shields (King's Shield, Spiky Shield, Baneful Bunker family) and Beak Blast; Shell Trap and the counter
  moves keep the category on purpose. `test_move_contact.py` holds one move of each kind (Flower Trick, Close
  Combat, Grass Knot, Earthquake); putting back `return move.physical` fails 12 tests.
- **A Mega Evolution happens at the start of its holder's turn, after its entry ability.** A Staraptor holding its
  stone entered already Mega, so its base Intimidate never fired and its Mega ability took over at once. Mega
  Evolution was built as one of the entry forms, and `test_an_unknown_mega_ability_replaces_the_base_one_with_nothing`
  pinned the wrong rule (no Intimidate). Now `_mega_evolutions` runs after `start_turn` (Mega, Ultra Burst, Stellar);
  a Primal orb still reverts on entry. The Mega ability's entry effect (Drought) fires as it evolves. Class sweep of
  `_enter_forms`: Terapagos' Terastal form and the item forms are entry effects in the games too. Stat stage changes now
  go through `battle.shift_stage`, where Contrary turns each one around before Mist or Clear Body judges it.
  A self stat change (Close Combat, Flame Charge) used to be skipped when the hit knocked the target out, because
  `_resolve` ran every added effect only on a target still up; `_stat_changes` now runs the user's own change on a
  knockout too (`test_self_stat_on_ko.py`).
- **A button that starts something must be used up in the store, not only checked for who pressed it.** The loser
  could press 다시 붙기 on the same result card again and again, and each press played a new recorded battle.
  `CommandHandler.rematch` checked only the presser (a fighter, the loser in a recorded battle), and the card kept
  its button. The tests asked who may press, never the same card twice. Now `Store.claim_rematch` inserts
  (channel, card `ts`) with `INSERT OR IGNORE` after the who-checks, so a wrong press spends nothing and two racing
  presses play one battle; the listener then drops the actions block from the card (a failed edit is only logged).
  The key is the card's own `ts`, not the thread root: every later card lives in the first card's thread
  (`test_the_new_cards_button_works_once_even_inside_the_old_cards_thread`). Removing the claim fails 6 tests.
- **A picture of a battler is drawn from the form it ended in, not from its roster entry.** The result card's header
  showed a winner that had Mega Evolved in its base form: `_winner_sprite` read the `Combatant`'s `pokemon_id`, which
  never changes, while the forms live only in `MegaEvolution`/`FormShift` events. The turn-log images read those events
  but passed `shiny=False`, and `test_the_opening_mega_image_sits_in_the_first_turns_log_block` pinned a shiny
  holder's plain art. The header tests built cards with no events, so none held a form. Now `_final_forms` replays the
  events (last form per side and name) for the header, and the log images take each member's shiny state. A
  transformed Ditto stays Ditto (`AbilityTransform` is not a form). Three forms have no shiny official artwork (Stellar
  Terapagos, Mega Garchomp Z, Mega Tatsugiri: a HEAD sweep of all 106 battle form ids), and Slack can reject a whole
  message on an image URL that 404s, so `sprite_url` falls back to the plain art for `dex.NO_SHINY_ART`. Class sweep of
  battler pictures: the gym replay already follows forms; `recent_battles` sends lead species ids by contract; the
  lineup columns are text. Tests in `test_narration.py` (Mega standing, Mega fainted, Terapagos, Ditto, shiny Mega);
  ignoring the form events fails three.
  Class sweep: the trade buttons move `status` with a guarded `UPDATE … WHERE status = …` and the pending battles
  with `claim_pending`, so both already act once. Known edge: a press whose battle fails on PokéAPI still spends
  the card; `/대결` remains.
- **Every option in a Pokémon select must read differently.** The direct trade's pick select labelled each option
  with name and level only, so two Lv.15 Eevees with different natures, sexes or shininess read the same and the
  receiver could not tell which one they gave. The tests used pools of distinct species, so no test held two
  look-alikes. Now `trades.option_labels` adds sex, ✨ and the Korean nature, and any labels still equal get
  ` #2`, ` #3` (the suffix fits inside Slack's 75-character limit). The miracle trade picker uses the same labels
  (`test_select_labels_tell_same_species_individuals_apart`,
  `test_the_direct_trade_picker_uses_the_same_distinct_labels`); removing the
  suffix fails 3 tests. Class sweep: the miracle picker and the direct pick select are the bot's only Pokémon
  selects; the card text and DMs name one Pokémon each. Known gap: the app's trade grid shows sprite and level
  only, so two look-alikes there are told apart by place, not by text.
- **A cap on what one side sends must be the same rule the other side's buttons read, and a test must run at the
  cap's size.** Some Box Pokémon could not go up for Miracle Trade or a trade although they held no item and were not
  in the lineup; the bot said they were being raised or in battle. `TradePool.build` kept only the newest 100 entries
  and 48,000 bytes (61 of 264 tradable on a real save), and the bot's body limit was 64 KB. The Box detail button, the
  offer grid and the Slack pickers each used their own rule, so the app showed a post button for Pokémon the bot never
  got, and the bot's `unknown_individual` text guessed a cause.
  **Why no test caught it:** every trade test used a pool of 1–5 Pokémon, far under both caps. The button gate
  (`tradeRefusal`) and the pool (`build`) had no shared rule and no test that compared them. The 100-option Slack
  `static_select` cap was never hit in tests.
  **Class:** a cap applied silently on one side of a contract while the other side (button, picker, error text)
  assumes everything passed. Swept: the pool count, byte and per-entry caps (app), `MAX_POOL` and `MAX_BODY_BYTES`
  (bot), the two Slack pickers (100-option cap). The per-entry cap stays; the largest record a sanitized save can hold
  is tested to fit.
  **Guards:** `TradePoolCapacityTests` (300 → all 300, body under the bot's limit read from the bot source; button and
  pool agree past the cap), `bot/tests/test_trade_pool_full.py` (oldest of 300 posts and trades; pickers past 100 find
  and pick the 130th). Injecting the old caps fails both.
- **An ability that cancels something visible in the log must say so in the log.** A duel of Rayquaza (Air Lock)
  against Sandaconda showed Sand Spit's 🏜️ and then no sand chip, which read as a bug. The engine was right, but Air
  Lock and Cloud Nine emitted no event, so nothing in the Slack log or the gym log said why.
  **Why no test caught it:** `test_air_lock_stops_the_sandstorm_chip_while_the_weather_counts_down` pinned the state
  (no `WeatherDamage`, the countdown), not what a reader sees.
  Now the holder announces itself on entry (`[에어록] 날씨 효과 없음`, joined to a later send-out line), and a weather
  that starts while it is out carries `cleared_by`, narrated as `(에어록: 효과 없음)` (entry abilities, Sand Spit,
  weather moves, Chilly Reception). The announcement keeps the old entry order and its speed-tie draw
  (`_entry_takes_turns`): the event-log goldens gained 16 announcement lines and 8 `cleared_by` fields and nothing
  else, the gym logs did not change, and the 48 digest battles match the old text once the new text is stripped
  (their hashes changed with the event repr). Tests: `test_weather_clearer_log.py`; dropping the entry
  announcement fails 5, dropping the note fails 6, and letting the announcement join the entry order fails the
  `focus` golden.
  **Class sweep (left silent on purpose, the games do not announce them either):** chip immunity (Magic Guard; Overcoat;
  Sand Veil, Sand Rush, Sand Force, Ice Body in their weather; Rock Head's recoil), damage taken (Thick Fat, Filter,
  Solid Rock, Prism Armor, Fluffy, Ice Scales, Heatproof, Aura Guard, Purifying Salt, Water
  Bubble, Punk Rock), Unaware, and the passive stat and power multipliers. Multiscale, Shadow Shield and Tera Shell
  now name themselves on the hit they cut (next entry).
- **A form that brings its own ability must carry it, or the uploaded one stays.** A full-HP Terastal Terapagos took
  a neutral Flamethrower from 100% to 60%: it fought with the uploaded `tera-shift`, so Tera Shell never ran.
  `combatant()` takes `ability_id` from the form data, and only `mega_form()` (Megas, origin and rusted items) adds one;
  `_form_data` built the Terastal form from plain `pokemon(10276)`.
  **Why no test caught it:** the Tera Shell tests and the `focus tera-shell` golden handed `tera-shell` straight to a
  non-Terapagos fighter, and the Terapagos tests checked the form shift and stats, never its ability.
  Now the Terastal form sets `TERASTAL_ABILITY` (like the Stellar form's `STELLAR_ABILITY`); `combatant.tera` still
  drives the entry form line, and the Stellar form replaces the ability with Teraform Zero. Multiscale and Shadow Shield
  worked but were silent, so they read as broken; Tera Shell, Multiscale and Shadow Shield now answer `lessens_hit`
  and a hit they cut carries the ability in `Action.ability` (`[테라셸]`, `[멀티스케일]`, `[스펙터가드]`). A breaker
  (Mold Breaker, Turboblaze, Teravolt) leaves Tera Shell and Multiscale off and untagged; Shadow Shield is not breakable.
  Set damage (Seismic Toss) is not tagged. Known edge: the hit tags keep `MAX_TAGS`, so a critical hit plus
  `효과 별로` drops the ability tag, and the ability tag can push a status or stat change tag out.
  **Class sweep of forms built from `pokemon(form_id)`:** Terapagos Terastal (fixed); Ogerpon's masks kept the
  member's ability then, which was wrong (fixed later, see "A masked Ogerpon fights with its form's ability");
  the `abilities.FORMS` forms keep the ability that switches them, as in the games. Origin, rusted, Mega, Primal and Ultra
  Burst forms go through `mega_form()` and the Stellar form through `STELLAR_ABILITY`; Arceus' plates change types only.
  **Guards:** `test_lessened_hit_log.py`. Dropping the Terastal ability fails 2 tests and the goldens; dropping the tag
  fails 6 and the goldens.
- **A lineup rule enforced only in the app's picker is not a rule.** A coworker's `/대결 6` sent six Eternatus (one
  holding Black Sludge) and won 6:5. Nothing limited a species, and the item clause lived in the app's picker and
  upload, so a save from before it or a hand-made upload got past both. The bot trusted whatever party it stored.
  **Why no test caught it:** no test held a repeated species, and the bot's own fixtures used `[member(25, 50)] * 6`
  in 17 tests, which pinned six Pikachu as a normal party.
  Now `bot/ypoke/entry_rules.py` applies the species clause (national species via `form_species.json`, so forms and
  Megas count once) and then the item clause among the members left, at every battle prep (`_prepare` for slash,
  mention, rematch, practice and pending; `gym_battle.battle` keeps the team length and benches the duplicate). The
  card says so per side. The app's picker, Box slot control and `place` refuse a second of a species, and the upload,
  gym, Elite Four and hideout teams send `BattleEntry.fighters` (first of each species).
  **Guards:** `bot/tests/test_entry_rules.py` (six Eternatus send one; Rotom + Rotom-Wash; the gym API and a hideout
  carry), `SpeciesClauseTests` (picker, pre-rule save, `GymTeam` ids match members). Dropping the bot filter fails 6
  tests, dropping the app filter fails 3, and turning off the app's picker check fails the picker test.
  **Class sweep (a rule enforced at one end only):** the item clause now runs at battle time too; the upload already
  stripped duplicate items. `/파티` still shows the stored party as uploaded. `TradePool.fightingIDs` keeps the full
  lineup, so a benched duplicate stays trade-locked like any picked member.
- **A Slack edit the app has not applied yet must show everywhere the party is read.** A `lineup` op changes the
  party in the bot before the app picks it up at its next sync. Every reader of the stored upload (`/대결`, `/파티`,
  `battle_overview`, `leads_except`, `GET /v1/party`, the warm-up of stored parties, the coworkers list in the upload
  reply) has to read `RemoteOps.view` (upload plus pending ops replayed), or a coworker battles the old party and the
  player sees an edit that did nothing. An old-style upload that arrives before the app applied the op must not undo
  it either: replay runs on every read, and an op leaves the queue only on the app's ack.
  **Class sweep:** `rg '_store\.(party|leads_except)\(' bot/ypoke` lists every raw reader; outside `RemoteOps` itself
  only `_wait` is left, and it asks whether an upload exists, which replay cannot change. The app side cancels the whole op with a reason when an
  individual, item or TM is gone, so nothing is half-applied (`RemoteLineup.refusal` runs before any change).
  **Guards:** `bot/tests/test_remote_lineup.py` (replay readers, old upload, ack, epoch); pointing `battle_overview`,
  `leads_except` or `GET /v1/party` back at the raw upload fails 2, 2 and 1 tests. `RemoteLineupTests` (all or
  nothing, restart, clauses); skipping the app's item check fails the missing-item test.
  The same holds for money: a `buy` op takes its cost off the replayed `wallet` and puts the items in the replayed
  `bag`, so the spendable balance in `/상점`, `/가방` and the `/파티` item menu all read `RemoteOps.view`; only `view`
  reads `wallet`, `bag` and `shop` from the upload (`rg 'remote\.get\("(wallet|bag|shop)"' bot/ypoke`). Shop lines
  carry `equip`/`held_item` so a bought copy is holdable before the app syncs. **Guards:**
  `bot/tests/test_remote_shop.py`; dropping the replay's wallet deduction fails 4 tests, including the refusal past
  the pending buys. `RemoteBuyTests`; dropping the app's balance check fails the short-balance cancel.
  A `train` op spends the same way: a Mint or Mirror Herb with none in the bag takes the shop price off the replayed
  `wallet`, every other action takes its item off the replayed `bag`, so a pending training lowers what `/상점` can
  spend and a pending buy is what `/트레이닝` uses. The replay edits the member in both `party` and `trade_pool`, so
  every reader above sees the new nature, ability, IVs, form or moves. Slack runs the same pure check
  (`remote_train.train`) before queueing that the replay runs after, and the app checks the price, the bag item and
  the ability target it would use before calling its own training, so a stale op cancels whole. **Guards:**
  `bot/tests/test_remote_training.py`; dropping the replay's wallet deduction fails 4 tests, including the refusal
  of a second Mint bought past the balance. `RemoteTrainTests`; dropping the app's price check fails the cancel test.
  Trades are the one reader that stays on the upload: a trade gives away the pool entry the app sent, and the app
  applies the delivery to its own saved Pokémon. So the replay cannot fix a trade; pending ops hold what they touch
  instead (`RemoteOps.holds`, passed to `TradeService` as `holds`). A Box Pokémon a pending `lineup` puts in battle
  is `in_lineup` (offering it would make the app cancel the whole lineup with `trade_locked`), and one a pending op
  changes (`OpKind.changes`, today `train`) is `pending_change` (the coworker would get the untrained snapshot and the
  app would cancel the training). The hold sits in `TradeService` itself, so `POST /v1/trades`, `POST /v1/miracle`,
  the DM picker, the Miracle picker, `free_entries` and `/교환`·`/미라클` all refuse the same way. A held item needs
  no new rule: `locked_ids` already keep it in place. **Guards:** `bot/tests/test_remote_trade.py`; pointing the
  lineup hold at the raw upload fails 2 tests, dropping the pending-change hold fails 1.
- **A screen the bot builds must pass Slack's block rules, not only the bot's own tests, and a response URL that
  refuses it must leave a log line.** The `/파티` and `/트레이닝` "기술" button did nothing: the moves menu was a
  `multi_static_select` inside an `actions` block, which Slack does not allow in a message (Block Kit Builder:
  `Unsupported element: multiselect`), so the response URL refused the whole screen and the old one stayed. The
  shop's buy buttons had the same fault from another rule: several `shop_buy` buttons with one `action_id` in one
  `actions` block (`action_id "shop_buy" already exists`).
  **Why no test caught it:** the tests read the screens as Python dicts (`screen.blocks[1]["elements"][0]`) and asserted
  the contents, never Slack's rules for them, and `respond(...)` returns Slack's refusal (the SDK does not raise on a
  400), which no listener read, so the live bot log showed a clean button press and nothing else.
  **Class:** a screen shape only Slack can reject. Swept every editor screen (`/파티`, `/박스`, `/상점`, `/트레이닝`,
  `/교환`, `/미라클`) in Block Kit Builder from a real save and with `tests/slack_rules.py` (element kinds per block,
  unique block and action ids per block, 100 options, 75-character texts, `initial_options` among the options); only
  the two above broke a rule. The moves menu is now the accessory of its section, the buy buttons are
  `shop_buy_<count>` (the handler matches the prefix, so an older card still works). `transport.answer` logs a response
  URL reply that is not 200 with its status and Slack's error, and every options request logs its block and option
  count.
  **Guards:** `test_every_lineup_screen_follows_slacks_block_rules`, `..._training_...`, `..._shop_...`,
  `..._trade_and_miracle_...`; putting a moves menu back into an `actions` block or giving two buttons one `action_id`
  fails them. Not understood yet: the swap menu showing options on the first slot only; the bot answered every slot's
  options request offline, so the new `options` log line says whether the requests arrive.
- **Two services compared in one test must share a fixed clock.** `test_a_slack_miracle_post_makes_the_app_card_and_one_offer_at_a_time_holds`
  compared the Slack and the app Miracle offer status, and both carry `expires_at` stamped to the second from the real
  clock; the two posts fell in different seconds now and then and the train's pytest failed once.
  **Why no test caught it:** it passes whenever both posts land in one second, and `make_api` built `TradeService` and
  `MiracleService` without their injectable `now`. A run with a one-second pause between the posts fails it every time,
  with only `expires_at` differing. Now `make_api` passes `NOW`. Class sweep: `make_api` is the only helper that builds two
  service sets for one comparison; the other `datetime.now` uses in `bot/tests` are offsets for one service
  (`test_upload_server`), not stamps compared across two. No scan guard: a service built without `now` is fine alone.
- **The bot's Slack socket stayed deaf for 40–50 s after every drop, and its drops were never explained.** About four
  BrokenPipe/SSL `BAD_LENGTH` episodes a day; the slash command then fails with Slack's "앱이 반응하지 않아". The builtin
  client pings every 10 s and only reconnects after 5 failed pings or 4 missed pongs, so the dead window is
  `ping_interval` × 4–5. **Why no test caught it:** nothing ran the client against a dead peer; the bot's tests never
  touch the socket. Measured offline against a local endpoint that shuts down without a closing handshake: reconnect after
  18 s at the default 10 s interval, 2.3 s at 2 s. Now `socket_handler` pings every 2 s and logs Slack's `disconnect`
  reason and every close, so the next drop names its cause.
  **Not proven:** why the socket dies. Three recent drops followed a 100-option `lineup_swap` answer by 21–25 s and no
  other interaction did, but a 13 KB and a 61 KB answer pass the same client intact on a local TLS endpoint and 14 of the
  older 16 drops had no interaction at all. Options answers are now capped at 30 (about 4 KB) as the cheap experiment; read
  the `slack asked to disconnect` / `socket closed` lines after the next drop before blaming the payload or the adapter.
- **An answer to a hit reads the HP the hit took, counting a Substitute's share, and does nothing when that is 0.** Drain and recoil used `max(1, …)` on a total that skipped the doll, so Disguise, Ice Face and Endure at 1 HP gave exactly 1 HP and a Substitute gave 1 whatever it took. Substitute's `takes_hit` now returns what it took (`volley.absorbed`), and `test_ability_forms.py` covers each path. The holder's after-move item read the same skipped total: `_attacker_item_effect` got `volley.dealt` and returned on 0, so Life Orb took no recoil when its hit landed on a Substitute, Disguise or Ice Face, and Big Root's boost on a drain into a doll was not shown. In the games Life Orb recoils whenever a damaging move lands (Showdown keeps a target whose hit returned HIT_SUBSTITUTE or 0, so AfterMoveSecondarySelf runs), while Shell Bell heals from `move.totalDamage`, which a doll hit adds 0 to. The item now runs when a damaging move landed, with `dealt` still the HP the target lost, and Shell Bell checks `dealt > 0` itself. **Why train 59 missed it:** its sweep covered `_recoil_or_drain`, and the item gate read `volley.dealt` on its own line; the only Life Orb test was a plain hit. `test_items.py` covers Substitute, Disguise, Ice Face and the seven no-recoil cases. Fixed in a later train: Showdown runs onAfterSubDamage for Rapid Spin, Mortal Spin, Steel Roller, Ice Spinner, Stone Axe and Ceaseless Edge when the hit lands on a Substitute. The move hook `after_sub_damage` now runs for each hit that lands on the doll, in that hit's own stage. Only those six handlers have it, so Knock Off, Thief, Covet, Pluck, Bug Bite and Fell Stinger still skip a doll (`test_field_states.py`: six doll rows and a Knock Off row). Mortal Spin clears hazards through a doll but does not poison. **Sheer Force:** Showdown skips AfterMoveSecondarySelf for a move Sheer Force boosts (`suppressingSecondaries`), so Shell Bell heals nothing and Throat Spray stays unused. Sheer Force is now one stage: the battle reads it once per damaging move (`MoveResult.sheer_forced`) and skips the move's added effects, its own after-hit effects, the target's AfterMoveSecondary answers and the user's AfterMoveSecondarySelf answers (Life Orb, Shell Bell, Magician). The boosted set is Showdown's `secondaries` from `showdown-events.json`, not a PokéAPI guess (`test_showdown_events.py`). Throat Spray alone still reads `sheer_forced_by`, because it also answers status moves. Showdown also gates the spins' hazard clearing and Stone Axe's and Ceaseless Edge's hazard on `!move.hasSheerForce`. It gives Mortal Spin, Stone Axe and Ceaseless Edge a secondary that PokéAPI lacks, so Sheer Force now boosts them and drops their effects (a Sheer Force Kleavor's Stone Axe). Closed by the entry below.
- **A move's "removes its own hazards and states" list is copied from Showdown's data, not from the hazards alone.** Rapid Spin and Mortal Spin cleared the user's hazards and binding but not its Leech Seed, so a seeded spinner kept draining at the end of the turn. Showdown's `rapidspin` and `mortalspin` run `pokemon.removeVolatile('leechseed')` in both `onAfterHit` and `onAfterSubDamage`, under `!move.hasSheerForce` (`onAfterSubDamage` also checks `pokemon.hp`; `onAfterHit` does not, but a fainted user's seed is gone with it). `_spun_free` now sheds the seed and logs a `VolatileEnd`; Sheer Force and a fainted user keep it. **Why no test caught it:** the spin tests asserted hazards and the Speed raise only, and no test seeded the spinner. `test_field_states.py` covers a normal hit and a Substitute hit with the next upkeep draining nothing. Class: a hand-written effect list checked against the hazards, not against the move's full Showdown body.
- **Each hit of a move runs its own answers, in Showdown's order.** The bot landed every hit first, then ran the secondaries, the contact answers and the move's after-hit effects once on the merged result. So a two-hit move rolled Static, Stench, King's Rock and its own flinch once; Stamina raised by the hit count in one step; a Substitute broken mid-move hid the later hits from every answer; Air Balloon and Core Enforcer ignored a hit on a Substitute; and a busted Disguise or Ice Face hit counted as not landed, so Knock Off, Thief, Rocky Helmet, Air Balloon and Kee Berry skipped it. Blunder Policy also fired on a type-immune target, because accuracy was rolled before immunity. **Why the tests missed it:** the unit tests used one-hit moves or checked totals, so once-per-move and per-hit gave the same answer; the recorded Showdown scenarios for these cases existed but were xfailed. Now `_land_hits` calls `_answer_hit` after each hit: the first hit's self stat changes, then on a Substitute its AfterSubDamage (move and item hooks); otherwise the secondaries, DamagingHit (contact chip, `on_contact` or `on_fainted_by`, the ability and item `damaging_hit`, `source_damaging_hit`) and the move's `after_hit`. A Disguise hit lands with 0 damage and neutral effectiveness. AfterMoveSecondary reads the last hit. Type immunity is checked before the accuracy roll. `test_showdown_scenarios.py` has no open defects and `test_showdown_events.py` no known gaps; a new per-hit answer needs a multi-hit unit test (Static per hit: `test_ability_contact.py`).
- **A bot-only dependency is imported only where the bot runs it, because the repo scripts load the same modules.** `blocks.py` imported `slack_sdk` at the top, and `scripts/generate-trainer-sprites.py` reaches it through `ypoke.gyms` → `upload_server` → `remote_buy` → `remote_ops` → `trades` → `blocks`. The `scripts-test` CI job runs plain `python3 -m unittest` with Pillow only, so it failed at import. **Why bot pytest did not catch it:** its venv always has `slack_sdk`. `blocks.send` now imports `SlackApiError` when it runs, and `test_only_the_slack_entry_points_need_the_slack_libraries_to_import` imports every `ypoke` module except `transport` and `__main__` with `slack_sdk` and `slack_bolt` blocked (restoring the top-level import fails it). Class sweep: no other `ypoke` module outside those two imports a Slack library.
- **Closing the Socket Mode client before it served its new link hung the bot's pytest.** `test_a_link_that_dies_silently_is_replaced_within_seconds` waited for the fake server to accept a second socket and then called `handler.close()`. The accept comes before the reconnect finishes. The session runner picks up the new link up to 0.1 s later, and slack_sdk's `_run_current_session` sets `terminated = False` on entry. When `close()` set `terminated = True` first and then disconnected the link, the runner looped on the closed link (`connection.py:408`), and `close()` waited in `IntervalRunner.shutdown` → `Thread.join()` with no timeout. Stacks: main in `join` under `close`, runner at line 408. 5 of 200 runs of the file alone, and 10 of 10 with the interleaving forced by events. Two more defects hid behind it. The fake answered pings with an empty 2-byte pong, which slack_sdk's frame parser takes as an incomplete frame, so the replacement link never delivered a message. `Connection.disconnect` raises AttributeError when another client thread closes the same link between its `None` check and `sock.close()`, and `stop()` suppressed that, leaving the client's threads running. **Why no test caught it:** the condition counted server accepts, which the hang, the deaf link and a finished reconnect all satisfy, and the file passed alone on an idle Mac. Now the tests wait until the client has read a hello on the new link, the fake echoes ping payloads, link 1 drops on an event, and `stop()` bounds `close()`. `test_a_replacement_counts_only_once_the_client_reads_from_it` holds the runner off link 2 and fails if the condition fires at accept. Guards: the autouse `every_thread_a_test_starts_ends` fixture fails a test whose threads outlive it by 10 s (only the disconnect-reason test leaked), `faulthandler_timeout = 60` with exit on timeout dumps every stack and ends the run, and an unhandled exception in a test thread is an error. Production does not call `close()`; on the live path the AttributeError is caught and logged, and the next monitor tick reconnects. Class sweep: this is the only bot test that drives a third-party client's threads; the HTTP-server tests shut down and join their servers. The first fix passed on macOS and failed on the Linux CI runner: the double's `shutdown` was a reset only on macOS, and closing a listener wakes `accept()` only on macOS. The double now resets with SO_LINGER 0 and shuts the listener down before closing it. Class: a socket double states reset or FIN explicitly and never relies on `close()` to wake `accept()`; run a bot test that drives sockets on Linux (the CI runner) before handing it off.
- **Ogerpon's moves and masks are checked against Showdown, not against hand-built test moves.** A check of Ivy Cudgel and Horn Leech found four gaps. (1) Ivy Cudgel had crit stage 0: PokéAPI has no meta for it, and Showdown gives it `critRatio: 2`. It now carries `args.meta.crit_rate: 1`. **Why no test caught it:** the golden `MOVE_POOL` builds Ivy Cudgel by hand with `crit_rate=1`, so the replay never read `moves.json`. `test_ivy_cudgel_as_the_bot_serves_it_has_a_raised_critical_hit_stage` reads it through `PokeAPIService.move` and fails if it reaches PokéAPI. Class sweep: every move in `moves.json` against Showdown's `critRatio` and `willCrit`; Ivy Cudgel was the only miss. (2) Ogerpon could not pick Horn Leech: PokéAPI lists some Scarlet/Violet level-1 moves under the `reminder` method, and `learnset_from` kept only `level-up` and `machine`. Showdown lists them as `9L1`. Reminder moves of the chosen version group now count as level 1, and the learnset cache key is `learnset-v3`. Fourteen species gain moves (Roaring Moon, Ogerpon, Gouging Fire, Meowscarada, Walking Wake, Raging Bolt and eight Paradox Pokémon with Sunny Day or Electric Terrain); default moves change only below level 21 for four of them. **Why no test caught it:** the learnset tests had `egg` and `tutor`, never `reminder`, and the app takes its move list from the bot. (3) A drain heal used `floor`, so an odd hit healed 1 HP less than Showdown's `Math.round` (Substitute: `Math.ceil`, which round-half-up matches for a 50% drain). **Why no test caught it:** `test_giga_drain_heals_half_the_damage_dealt` and the Substitute test asserted `dealt // 2`, the bot's own formula. `test_a_drain_rounds_its_share_of_the_damage_half_up` pins 101 → 51 and a 75% drain of 2 → 2. Recoil still floors; not changed here. (4) A masked Ogerpon kept the uploaded ability (Defiant). In Showdown the Wellspring, Hearthflame and Cornerstone forms have Water Absorb, Mold Breaker and Sturdy. The mask form is now read through `mega_form()`, which brings its first ability, like origin and rusted items. **Why no test caught it:** `test_a_mask_keeps_the_members_own_ability_and_nickname` pinned the wrong answer, from a sweep that took Embody Aspect for the form's ability. The injection fails it for the three masks, and `test_warm_fetches_the_form_so_building_the_combatant_makes_no_network_call` fails if the warm-up caches the mask form without its ability. Class sweep over every place a form's data replaces the species': origin and rusted items and Megas read their ability through `mega_form()`, Terastal and Stellar Terapagos set theirs, and ability-driven forms keep the ability that drives them. Not checked: whether a regional variety, uploaded under its own id, carries the variety's ability. Still a deliberate difference from Showdown: the mask gives the Embody Aspect +1 on every entry and the Teal Mask exists as an item (×1.2, +1 Speed). Showdown has neither without Terastal, and the engine has no Terastal for Ogerpon.
- **What a guard on the target does to a move is decided by the move's Showdown flags, not by hand-written predicates.** Protect stopped Confide, Play Nice, Tearful Look and Decorate and let the swap and split moves through; Snatch took Acupressure, Rototiller and Flower Shield but not Power Trick; Magic Coat bounced Pain Split, Lock-On, Memento and Decorate but not Stealth Rock; Cotton Spore hit Grass types; Burning Bulwark stopped status moves. The bot asked its own predicates (`attacking`, `aimed`, `hits_foe`, `snatchable`, `SOUND_MOVES`) where Showdown reads `flags.protect`, `reflectable`, `snatch`, `bypasssub` and `powder`. Burning Bulwark also always missed: PokéAPI gives it an accuracy of 0, and the guard moves drew for accuracy like any status move, so only the ones PokéAPI leaves at null never missed. **Why the tests missed it:** the guard tests used hand-built moves with id 0, which carry no flags, or one move per mechanic (Growl, Leer, Swords Dance), where the predicate and the flag agree; the audit compared generic data only. Now `generate_battle_data.py --showdown-flags` copies `SHOWDOWN_FLAGS` from Showdown's `moves.ts`, and the Protect family, Quick Guard, Substitute, Magic Coat, Magic Bounce, Snatch and powder read them; every guard move never misses, as in Showdown (`accuracy: true`). Class sweep: every fieldable move against each guard; the extras the sweep found (Spikes and Stealth Rock bounce; Light Screen, Reflect, Tailwind and 16 others are snatched; Taunt, Encore, Disable and 9 others pass a Substitute; Guard and Power Split do not; Mimic, Me First and Defog meet Protect) follow from the same flags. `test_fidelity_flags.py` holds each row and its other branch; dropping any one flag from `Move.flagged`, giving Burning Bulwark `blocks_status`, or letting a guard miss fails it. Left: Crafty Shield (no protect check in Showdown), the Magic Bounce chooser in `battle._wasted_on`, and the stat-drop chooser picking Cotton Spore into a Grass foe.
- **The guard streak follows Showdown's `stall` volatile, which one flag could not model.** `Guard.counted` meant both "draws against the streak" and "adds to it". Quick Guard never draws but adds (Showdown's `onHitSide` adds `stall`), so a Protect right after it worked every time instead of 1 in 3, and Quick Guard after Protect reset the streak. Feint, Phantom Force, Shadow Force and the Hyperspace moves removed the guard but left the streak, though Showdown deletes `stall` when `breaksProtect` breaks something. Two more one-offs: Substitute left a binding move on its user (Showdown's condition `onStart` deletes `partiallytrapped`), and Shed Tail cost half the max HP rounded down and worked with a Substitute up (Showdown: `Math.ceil`, and it fails on an existing Substitute). Dark Void had no Darkrai check. **Why the tests missed it:** the streak test used Protect twice and nothing between, the Shed Tail test computed its expected cost with the same `max_hp // 2` as the code, so it agreed with itself; no test bound a Pokémon before Substitute or called Dark Void from another Pokémon; the audit compared data, not callbacks. Now `Guard.rolls` (draws) and `counted` (adds) are separate, `BreaksGuard.after_move` ends the streak only when it lifted a guard (an immune target keeps both), Substitute pops `binding`, Shed Tail costs `ceil` and `wanted` uses the same check, and `protection.OWN_USER` makes Dark Void fail from any Pokémon but Darkrai in `fails`, which runs before the accuracy draw and before a bounce, so a bounced Dark Void still sleeps its Darkrai and a copy called by another Pokémon (Copycat, Mirror Move, Metronome) fails. `Inflict.wanted` checks the owner too: the chooser picks a status move by `wanted`, which never asks `fails`, so a Pokémon holding Dark Void (Mimic, or the golden corpus's drawn movesets) kept picking a move that fails. Class sweep: Showdown's `stall` adders (Protect family, Endure, Quick Guard) and `StallMove` users (all but Quick Guard) match `counted`/`rolls`; the `breaksProtect` moves are exactly the `lifts` moves; the other `onTry` species checks are Hyperspace Fury (leaf `ptb/hoopa-prison-bottle`, same `OWN_USER` map) and Aura Wheel (Morpeko only learns it). `test_fidelity_protect.py` holds each row and its other branch; dropping the streak reset, the `binding` pop, the ceil, the Substitute check, the Darkrai check, or setting Quick Guard's `rolls` or clearing its `counted` fails it. Left: a transformed Pokémon passes the Darkrai check whatever it copied (Transform keeps no species).
- **A lock's end follows Showdown's own clock, not "the turn the move landed".** All four locks ended or counted on
  the wrong event. Outrage, Thrash, Petal Dance and Raging Fury left their user untired when the last turn missed, hit
  an immune foe or the user was fully paralyzed. Showdown counts `trueDuration` down at each residual and confuses the
  user whenever the lock ends on its last turn. A user asleep at the residual calms down untired. Uproar ended on a
  miss and guarded only its own user. Showdown keeps it for three turns from the first hit, and its `onAnySetStatus`
  stops every Pokémon's sleep, the foe's Rest included, through the third turn's end. Yawn still lands; only its
  sleep waits. Bide stored the HP its user lost, so poison chip counted and a heal erased hits. Showdown's `onDamage`
  sums move damage only, and a turn the user cannot move ends it. Rage raised Attack only at the user's next Rage.
  Showdown raises it on each hit and keeps the raises after Rage ends. **Why no test caught it:** the lock tests used
  a duel with no foe in the field, set `user.hp` by hand for Bide, and read Rage's raise off the next Rage. Each one
  passed through a path the real trigger never takes. Now `Rampage.volatile_end` tires on an unspent last turn,
  `_hushed` asks both active Pokémon's `guards_field_ailment` (`_open_to` and Rest's `sleepable`; Yawn's own check
  passes `later=True`), and the new state hook `struck` runs per hit that reaches the holder (Bide sums
  `hit.current.damage`, Rage shifts at once). **Class sweep:** every sleep source goes through `_open_to` except
  Rest's `sleepable`, now fixed. Rollout's lock is S4's (Defense Curl). **Guards:** `test_fidelity_rampage.py` pins
  each trigger and its other branch to Showdown sim runs, and undoing each fix fails its rows.
- **A field effect follows Showdown's hit steps and target rules, not a guess at what the move can touch.** Five field moves differed. Brick Break, Psychic Fangs and Raging Bull kept the screens of a target their type could not touch, but Showdown's `onTryHit` breaks them in the TryHit step, before type immunity (after semi-invulnerability and Protect). Psychic Terrain stopped only attacks, but Showdown stops any move above priority 0 aimed at a grounded foe, so a Prankster Thunder Wave or Baby-Doll Eyes landed. Self, side and field moves still pass, because they never reach TryHit. Gravity did not bring down a Pokémon mid-Fly or Bounce and kept Magnet Rise and Telekinesis (`onFieldStart`). Tidy Up left both Substitutes (`getAllActive()` covers the user too). Mortal Spin's poison ran after the hit with no Shield Dust or Covert Cloak check, but it is a Showdown `secondary`. **Why the tests missed it:** `test_brick_break_..._but_not_on_a_ghost` pinned the guess. The Psychic Terrain test used only an attacking priority move, the Gravity test grounded a Pokémon that was not airborne, and the Tidy Up and Mortal Spin tests had no doll and no Shield Dust. Now `ScreenBreaker.before_hit` breaks without a type check. `PsychicTerrain.stops_move` reuses Quick Guard's `attacking or aimed` predicate. Gravity pops a flying `semi-invulnerable` (not Dig) and the lifting states, and logs `grounded`. Tidy Up pops both dolls and counts that as success. Mortal Spin's poison moved to the `secondary` hook with `_chance_scale`. `test_fidelity_field.py` has a seeded `simulate` test and its other branch for each, and each fix reverted fails it. Golden: pvp-080 scenario 83 no longer spends turns on Baby-Doll Eyes into Psychic Terrain. Class sweep: Spectral Thief's `before_hit` type check, and the Shield Dust gaps in `after_hit.py` `secondary` handlers (Throat Chop and others), belong to slice S6.
- **A set-damage attack shows no effectiveness, is computed again on each hit, and its answer reads the last hit.** Showdown's damageCallback moves (Night Shade, Seismic Toss, Dragon Rage, Super Fang, Ruination, Nature's Madness, Endeavor, Final Gambit, the OHKO moves, Counter, Mirror Coat, Metal Burst, Comeuppance) skip `modifyDamage`, so `typeMod` stays 0: no 효과 굉장/별로 line, and Weakness Policy and Enigma Berry do not fire. The bot passed `aim.multiplier` to `_hit` and `Action`, so Night Shade on a Psychic logged 효과 굉장 and used up the foe's Weakness Policy. `_Volley.multiplier` is now neutral when `fixed_damage` returns a value; immunity, Wonder Guard and the AI score still read the real multiplier. `_land_hits` also asked `fixed_damage` once and reused it for every hit, so Parental Bond Ruination took 50+50 instead of 50+25. Showdown hits Endeavor, Final Gambit, Explosion, Self-Destruct, Misty Explosion, Rollout and Ice Ball once under Parental Bond (`noparentalbond`); the bot hit them twice, so Endeavor took the foe to 0 and Final Gambit dealt twice the user's HP. Their handlers now return `hit_count` 1. Counter, Mirror Coat, Metal Burst and Comeuppance read `Hurt.dealt`, which summed every hit: after a Double Kick of 40+37 Counter dealt 154 where Showdown deals 74. `Hurt.dealt` is now the last hit. PokéAPI gives Ruination and Comeuppance power 1 where Showdown has 0; `pokeapi._battle_move` now gives every set-damage move power 0 (cache key `move-v5`) and `POWERLESS_ATTACKS` takes the set-damage keys, so they stay attacks. **Why no test caught it:** the set-damage tests used neutral targets, the retaliation tests a single hit, and no test gave the user Parental Bond. `test_fidelity_fixed.py` covers each branch against Showdown values; dropping the neutral multiplier on `Action` or `_hit`, the per-hit recompute, the last-hit `Hurt`, any of the four `hit_count` hooks, the power override or the key clause fails it. Class sweep: `hit.multiplier` is read only by Weakness Policy and Enigma Berry, `Action.multiplier` by the narration and the immunity checks, `Hurt.dealt` only by the retaliation handlers; among set-damage moves only Ruination and Comeuppance had a PokéAPI power. Left open: Showdown's Parental Bond also skips `charge` and `futuremove` moves, but the bot still hits Solar Beam, Fly and Dig twice on their release turn (`ability_damage.py` checks only `damaging` and `max_hits`). Fling does nothing in the bot, so its `noparentalbond` has nothing to guard.
- **Move-effect handlers tested only on their common branch.** Stuff Cheeks was tested at +0 Defense, Teatime never with a hidden foe, Chloroblast never under Rock Head, two-turn moves never for ability timing, and Toxic, Relic Song and Sky Drop not at all. The Baton Pass test listed a few keys with no whole-set guard. Each test passed by a path other than the trigger. Fixed to match Showdown: Chloroblast's cost is blocked by Rock Head; Stuff Cheeks boosts first, fails at +6 and keeps its berry; Stuff Cheeks and Teatime force the eat past Unnerve, and an item-suppressed berry is used up for nothing; Teatime skips a hidden foe; Baton Pass hands over every state Showdown copies; a two-turn move runs the user's before-move ability as the charge starts (Protean, Gulp Missile on Dive), once; Dig and Dive shelter the user from weather chip; a Poison type's Toxic reaches a hidden foe; Sheer Force powers up Electro Shot and Order Up (Showdown `hasSheerForceBoost`, recorded in `showdown-events.json`) and keeps their effects; Relic Song switches Meloetta between Aria and Pirouette (the form comes from the move's `args.forms`); Sky Drop lifts with no accuracy draw and no Power Herb, fails on a Substitute or 200 kg, holds the foe until its user drops it or faints, and does nothing to a Flying foe. `test_fidelity_misc.py` covers the trigger and the other branch of each, and `test_every_volatile_is_either_passed_by_baton_pass_or_listed_as_left_behind` fails when a new volatile key is in neither list. Class sweep: the forced eat (Stuff Cheeks, Teatime); Bug Bite and Pluck eat a stolen berry the normal way and are left as is.
- **A heal rounds the way Showdown computes that heal, and a delayed heal waits on its slot or its entrant.** Every
  share heal floored. Showdown has three roundings: `heal: [n, d]` moves (Recover, Roost, Slack Off, Milk Drink,
  Soft-Boiled, Heal Order, Life Dew) use `Math.round`, so an odd max HP heals one more. Heals through `this.modify`
  (Swallow, Jungle Healing, Lunar Blessing, Synthesis, Morning Sun, Moonlight, Shore Up, Floral Healing in Grassy
  Terrain) take 0.5, 0.667 or 0.25 as a 4096ths fixed point and round half down. Purify, Heal Pulse and Floral
  Healing use `Math.ceil`. Big Root multiplied by 1.3 and truncated; Showdown's `chainModify([5324, 4096])` gives one
  more at 12, 13 and 22 HP. It also skipped Leech Seed, Ingrain, Aqua Ring and Strength Sap. Wish was a volatile on
  its user, so a U-turn replacement got nothing and the heal used the receiver's max HP. Showdown keeps it on the
  slot with the wisher's half and drops it if the slot is empty at the due turn. Healing Wish and Lunar Dance spent
  themselves on a healthy entrant; Showdown waits for one that is hurt or has a status, and Lunar Dance also for spent
  PP, which it restores. Strength Sap failed when the drop was blocked and healed by the boosted stat with abilities
  and items. Showdown heals by the staged stat alone, heals through Clear Body or Mist, and fails then only at full
  HP. Swallow at full HP kept its stockpile; Showdown spends it. **Why no test caught it:** the heal tests computed
  the expected HP with the same `max_hp // share` as the code. Wish was tested on one fighter that never switched,
  and Healing Wish only with a hurt entrant. **Class sweep:** every `restore(` and `max_hp //` in the effects, Big
  Root's other users, and the readers of `arena.hazards`: Court Change swapped a waiting Healing Wish to the foe,
  and the Defog, Court Change, Tidy Up and Rapid Spin choosers counted it as a hazard layer. They now read
  `fs.HAZARDS` keys only; the clearers already popped hazard keys by name. Heal Bell and Aromatherapy were checked and are right: in Gen 5+ Showdown ignores a benched
  Pokémon's ability, so Soundproof on the bench does not block the cure. **Guards:** `test_fidelity_healing.py` pins
  each heal at odd and even max HP and each branch to Showdown sim runs, and undoing each fix fails its rows.
- **A set-damage attack shows no effectiveness, is computed again on each hit, and its answer reads the last hit.** Showdown's damageCallback moves (Night Shade, Seismic Toss, Dragon Rage, Super Fang, Ruination, Nature's Madness, Endeavor, Final Gambit, the OHKO moves, Counter, Mirror Coat, Metal Burst, Comeuppance) skip `modifyDamage`, so `typeMod` stays 0: no 효과 굉장/별로 line, and Weakness Policy and Enigma Berry do not fire. The bot passed `aim.multiplier` to `_hit` and `Action`, so Night Shade on a Psychic logged 효과 굉장 and used up the foe's Weakness Policy. `_Volley.multiplier` is now neutral when `fixed_damage` returns a value; immunity, Wonder Guard and the AI score still read the real multiplier. `_land_hits` also asked `fixed_damage` once and reused it for every hit, so Parental Bond Ruination took 50+50 instead of 50+25. Showdown hits Endeavor, Final Gambit, Explosion, Self-Destruct, Misty Explosion, Rollout and Ice Ball once under Parental Bond (`noparentalbond`); the bot hit them twice, so Endeavor took the foe to 0 and Final Gambit dealt twice the user's HP. Their handlers now return `hit_count` 1. Counter, Mirror Coat, Metal Burst and Comeuppance read `Hurt.dealt`, which summed every hit: after a Double Kick of 40+37 Counter dealt 154 where Showdown deals 74. `Hurt.dealt` is now the last hit. PokéAPI gives Ruination and Comeuppance power 1 where Showdown has 0; `pokeapi._battle_move` now gives every set-damage move power 0 (cache key `move-v5`) and `POWERLESS_ATTACKS` takes the set-damage keys, so they stay attacks. **Why no test caught it:** the set-damage tests used neutral targets, the retaliation tests a single hit, and no test gave the user Parental Bond. `test_fidelity_fixed.py` covers each branch against Showdown values; dropping the neutral multiplier on `Action` or `_hit`, the per-hit recompute, the last-hit `Hurt`, any of the four `hit_count` hooks, the power override or the key clause fails it. Class sweep: `hit.multiplier` is read only by Weakness Policy and Enigma Berry, `Action.multiplier` by the narration and the immunity checks, `Hurt.dealt` only by the retaliation handlers; among set-damage moves only Ruination and Comeuppance had a PokéAPI power. The `charge` and `futuremove` moves and the four `hit_count` hooks are settled in the next entry.
- **Parental Bond reads Showdown's `charge`, `futuremove` and `noparentalbond` flags to keep a move at one hit.** Showdown's `parentalbond.onPrepareHit` skips those three flags. The bot checked only `damaging` and `max_hits`, so Solar Beam, Fly, Dig and the other charge moves hit twice on their release turn (also when sun or Power Herb skipped the charge), and Future Sight and Doom Desire hit twice when they landed. `--showdown-flags` now imports the three flags (17 `charge`, 2 `futuremove`, 9 `noparentalbond`), and `ParentalBond` and its `expected_hits` skip them through one predicate. The set-damage fix above had kept Rollout, Ice Ball, Endeavor and Final Gambit at one hit with their own `hit_count` hooks; the flag covers them, so those three hooks are gone. The self-KO hook stays: Misty Explosion has no `noparentalbond` flag, but Showdown faints its user before the hit loop, and the loop stops once the user has no HP, so it lands once. **Why no test caught it:** the Parental Bond tests used one-turn attacks. `test_fidelity_pbond.py` covers both branches (each charge kind, sun, Power Herb, both future moves, Hyper Beam still twice, the AI's expected hits) and checks that every damaging `charge-turn`, `semi-invulnerable` and `delayed-hit` move carries its flag; dropping any one of the three flags, the `expected_hits` clause or the data import fails it. Class sweep: the other `hit_count` sources are multi-hit only (Skill Link, Loaded Dice, Beat Up), Showdown's `spreadHit`, `isZ` and `isMax` have no bot counterpart, Dragon Darts is multi-hit, and Fling does nothing in the bot.
- **Ability and type changers fail on Showdown's per-move ability flags, not one shared list.** Role Play, Doodle, Skill Swap, Entrainment, Simple Beam, Worry Seed and Gastro Acid all refused the same `FIXED_ABILITIES` superset, so Gastro Acid could not suppress Wonder Guard or Neutralizing Gas, Skill Swap refused Forecast and Trace, Role Play refused a Trace user, and Simple Beam missed a Stellar Terapagos (Teraform Zero). Truant was not refused by Worry Seed, Simple Beam or Entrainment, and Embody Aspect was not refused at all. Skill Swap failed on two equal abilities, which only gens 3–5 do. Conversion, Conversion 2, Camouflage, Reflect Type, Soak and Magic Powder changed Arceus' and Silvally's types, which Showdown's `setType` never does. Conversion failed only when the user's types equalled the new one, so a Normal/Flying user turned pure Normal; Showdown fails when the user has the type at all. Conversion 2 always picked the resisting type the foe hits least; Showdown picks at random among resisting types the user lacks. Reflect Type failed on equal types; Showdown does not. **Why no test caught it:** the tests pinned one example per move (Multitype, Disguise), and both sit in every flag list, so the superset and the real flags agreed on them. Now `changers.py` keeps `CANT_SUPPRESS`, `FAIL_ROLE_PLAY` (= `noentrain`) and `FAIL_SKILL_SWAP` from `abilities.ts`, each move names its foe and user lists (`Ability.FOE_BLOCKS`, `USER_BLOCKS`), and `retypable` locks Arceus and Silvally. Each row was run in Showdown at seed [1, 2, 3, 4] first. `test_fidelity_changers.py` pins both branches per move, and putting back the superset, the missing lock, the equal-types checks or the lowest pick fails it. **Class sweep, left:** Mummy, Lingering Aroma, Wandering Spirit, Trace and the Pickpocket taker still read `FIXED_ABILITIES` (Showdown: `cantsuppress`, `failskillswap`, `notrace`). A Trace user that gains Trace by Skill Swap does not trace again, and Techno Blast and Multi-Attack keep their drive or memory type under Magic Room and Embargo.
- **Ability and type changers fail on Showdown's per-move ability flags, not one shared list.** Role Play, Doodle, Skill Swap, Entrainment, Simple Beam, Worry Seed and Gastro Acid all refused the same `FIXED_ABILITIES` superset, so Gastro Acid could not suppress Wonder Guard or Neutralizing Gas, Skill Swap refused Forecast and Trace, Role Play refused a Trace user, and Simple Beam missed a Stellar Terapagos (Teraform Zero). Truant was not refused by Worry Seed, Simple Beam or Entrainment, and Embody Aspect was not refused at all. Skill Swap failed on two equal abilities, which only gens 3–5 do. Conversion, Conversion 2, Camouflage, Reflect Type, Soak and Magic Powder changed Arceus' and Silvally's types, which Showdown's `setType` never does. Conversion failed only when the user's types equalled the new one, so a Normal/Flying user turned pure Normal; Showdown fails when the user has the type at all. Conversion 2 always picked the resisting type the foe hits least; Showdown picks at random among resisting types the user lacks. Reflect Type failed on equal types; Showdown does not. **Why no test caught it:** the tests pinned one example per move (Multitype, Disguise), and both sit in every flag list, so the superset and the real flags agreed on them. Now `changers.py` keeps `CANT_SUPPRESS`, `FAIL_ROLE_PLAY` (= `noentrain`) and `FAIL_SKILL_SWAP` from `abilities.ts`, each move names its foe and user lists (`Ability.FOE_BLOCKS`, `USER_BLOCKS`), and `retypable` locks Arceus and Silvally. Each row was run in Showdown at seed [1, 2, 3, 4] first. `test_fidelity_changers.py` pins both branches per move, and putting back the superset, the missing lock, the equal-types checks or the lowest pick fails it. **Class sweep:** Mummy, Lingering Aroma and Core Enforcer now skip only `CANT_SUPPRESS`, Wandering Spirit only `FAIL_SKILL_SWAP`, and Trace skips `FAIL_ROLE_PLAY` minus Wonder Guard (Showdown's `notrace`) plus `CANT_SUPPRESS`, and copies nothing while its holder has an Ability Shield. Before, they refused Wonder Guard, Trace and Forecast, and Trace copied Embody Aspect. `FIXED_ABILITIES` is gone (Pickpocket never read it). Left: a Pokémon that gains Trace by Skill Swap or Wandering Spirit does not trace again.
- **A move typed by its user's held item reads the item at each use.** Techno Blast, Multi-Attack and Judgment got their drive, memory or plate type once, when `combatants.py` built the team, so Magic Room, Embargo and Klutz left them Fire where Showdown hits Normal, and Conversion read the built type. **Why no test caught it:** the tests checked the built `Combatant.moves`, which is right when nothing idles the item. Now `move_types.ItemType.modify_type` reads `hooks.held(user)`, the one helper `hooks.item` also uses, at each `move_power.typed` call. `test_fidelity_changers.py` pins plain, no item, Magic Room, Embargo and Klutz per move against Showdown at seed [1, 2, 3, 4]. Left: a Fire move thaws its frozen user in the bot, and Showdown thaws the user only on defrost-flag moves. Klutz idles Ability Shield and the Power items, which Showdown's `ignoreKlutz` keeps working.
- **A move's own `secondary` hook skipped Shield Dust and Covert Cloak.** `battle._chance_scale` gates the ailment, the stat changes and the chance-rolled handlers (flinch, Tri Attack), but the after-hit handlers act at 100% and never rolled. So Throat Chop, Psychic Noise, Salt Cure, Syrup Bomb, Eerie Spell, Sparkling Aria, Burning Jealousy and Alluring Voice reached a Shield Dust or Covert Cloak holder, which Showdown's `onModifySecondaries` stops. **Why no test caught it:** each handler test used a plain target, and the Shield Dust tests used moves with a rolled chance. Now `after_hit.secondary_blocked(move, user, target)` blocks only moves in Showdown's `secondaries` set (`SHOWDOWN_SECONDARIES`) and reads the target's guard through `_chance_scale`, so Smelling Salts and Wake-Up Slap (a primary `onHit` cure) still cure. Class sweep: of the 14 `secondary` hook handlers, the secondary.py ones roll through `chance()`, and Binding, Smelling Salts, Wake-Up Slap, Clear Smog, Sappy Seed, Core Enforcer, Incinerate, Smack Down and Thousand Arrows have no Showdown secondary; exactly the 8 above do. `test_fidelity_afterhit.py` runs each of the 8 with no guard, Shield Dust and Covert Cloak. Fixed in the same slice: Smack Down and Thousand Arrows left their state on any target, so a grounded one could not use Magnet Rise afterward (Showdown's `onStart` applies only to a Flying type or Levitate not grounded by Iron Ball, Ingrain or Gravity, or a target in Fly, Magnet Rise or Telekinesis; Air Balloon does not count). Incinerate burnt berries but not gems. Spectral Thief stole in `before_hit`, before the accuracy roll, so a miss still stole; it now steals in `draws`. Syrup Bomb kept dropping Speed after its user left and its drop had no source, so Clear Body and Mist did not stop it. Class: a 100% after-hit effect is still a secondary in Showdown; check the move's `secondary` block before writing its handler.
- **A move's own `secondary` hook skipped Shield Dust and Covert Cloak.** `battle._chance_scale` gates the ailment, the stat changes and the chance-rolled handlers (flinch, Tri Attack), but the after-hit handlers act at 100% and never rolled. So Throat Chop, Psychic Noise, Salt Cure, Syrup Bomb, Eerie Spell, Sparkling Aria, Burning Jealousy and Alluring Voice reached a Shield Dust or Covert Cloak holder, which Showdown's `onModifySecondaries` stops. **Why no test caught it:** each handler test used a plain target, and the Shield Dust tests used moves with a rolled chance. Now `after_hit.secondary_blocked(move, user, target)` blocks only moves in Showdown's `secondaries` set (`SHOWDOWN_SECONDARIES`) and reads the target's guard through `_chance_scale`, so Smelling Salts and Wake-Up Slap (a primary `onHit` cure) still cure. Class sweep: of the 14 `secondary` hook handlers, the secondary.py ones roll through `chance()`, and Binding, Smelling Salts, Wake-Up Slap, Clear Smog, Sappy Seed, Core Enforcer, Incinerate, Smack Down and Thousand Arrows have no Showdown secondary; exactly the 8 above do. `test_fidelity_afterhit.py` runs each of the 8 with no guard, Shield Dust and Covert Cloak. Fixed in the same slice: Smack Down and Thousand Arrows left their state on any target, so a grounded one could not use Magnet Rise afterward (Showdown's `onStart` applies only to a Flying type or Levitate not grounded by Iron Ball, Ingrain or Gravity, or a target in Fly, Magnet Rise or Telekinesis; Air Balloon does not count). Incinerate burnt berries but not gems. Spectral Thief stole in `before_hit`, before the accuracy roll, so a miss still stole; it now steals in `draws`. Syrup Bomb kept dropping Speed after its user left and its drop had no source, so Clear Body and Mist did not stop it. Octolock had the same two gaps and also hit Ghost types (Showdown's 'trapped' immunity); both states now tie to their user through `volatiles.mark_source`/`source_in`. The user's token sits under a separate key, so a target that locks the newcomer does not keep the old lock alive. Swept: every other drop a foe causes already passes `by`. Burning Jealousy and Alluring Voice compared stages with a turn-start snapshot, so a Psych Up copy counted as a raise and a raise lowered again the same turn did not. Showdown sets `statsRaisedThisTurn` only in `boost()`, and Psych Up, Transform, Topsy-Turvy and the swaps write stages directly. The bot now sets `fighter.raised` in `shift_stage`. It clears the flag on leaving and at each turn start except turn 1, so a raise made on entry still counts. Class: a 100% after-hit effect is still a secondary in Showdown; check the move's `secondary` block before writing its handler.
- **A move's own `secondary` hook skipped Shield Dust and Covert Cloak.** `battle._chance_scale` gates the ailment, the stat changes and the chance-rolled handlers (flinch, Tri Attack), but the after-hit handlers act at 100% and never rolled. So Throat Chop, Psychic Noise, Salt Cure, Syrup Bomb, Eerie Spell, Sparkling Aria, Burning Jealousy and Alluring Voice reached a Shield Dust or Covert Cloak holder, which Showdown's `onModifySecondaries` stops. **Why no test caught it:** each handler test used a plain target, and the Shield Dust tests used moves with a rolled chance. Now `after_hit.secondary_blocked(move, user, target)` blocks only moves in Showdown's `secondaries` set (`SHOWDOWN_SECONDARIES`) and reads the target's guard through `_chance_scale`, so Smelling Salts and Wake-Up Slap (a primary `onHit` cure) still cure. Class sweep: of the 14 `secondary` hook handlers, the secondary.py ones roll through `chance()`, and Binding, Smelling Salts, Wake-Up Slap, Clear Smog, Sappy Seed, Core Enforcer, Incinerate, Smack Down and Thousand Arrows have no Showdown secondary; exactly the 8 above do. `test_fidelity_afterhit.py` runs each of the 8 with no guard, Shield Dust and Covert Cloak. Fixed in the same slice: Smack Down and Thousand Arrows left their state on any target, so a grounded one could not use Magnet Rise afterward (Showdown's `onStart` applies only to a Flying type or Levitate not grounded by Iron Ball, Ingrain or Gravity, or a target in Fly, Magnet Rise or Telekinesis; Air Balloon does not count). Incinerate burnt berries but not gems. Spectral Thief stole in `before_hit`, before the accuracy roll, so a miss still stole; it now steals in `draws`. Syrup Bomb kept dropping Speed after its user left and its drop had no source, so Clear Body and Mist did not stop it. Octolock had the same two gaps and also hit Ghost types (Showdown's 'trapped' immunity); both states now tie to their user through `volatiles.mark_source`/`source_in`. The user's token sits under a separate key, so a target that locks the newcomer does not keep the old lock alive. Swept: every other drop a foe causes already passes `by`. Burning Jealousy and Alluring Voice compared stages with a turn-start snapshot, so a Psych Up copy counted as a raise and a raise lowered again the same turn did not. Showdown sets `statsRaisedThisTurn` only in `boost()`, and Psych Up, Transform, Topsy-Turvy and the swaps write stages directly. The bot now sets `fighter.raised` in `shift_stage`. It clears the flag on leaving and at each turn start except turn 1, so a raise made on entry still counts. `fighter.lowered` (Lash Out) follows the same turn-1 rule, as Showdown's `statsLoweredThisTurn` does, so an Intimidate drop on entry powers Lash Out on turn 1. Class: a 100% after-hit effect is still a secondary in Showdown; check the move's `secondary` block before writing its handler.
- **A bot test asserted on output drawn from an unpinned `secrets.randbits`.** `test_practice_with_a_rental_uses_the_same_level_on_both_sides` failed once in a full run and passed alone. `CommandHandler._prepare` drew each battle's seed with `secrets.randbits(31)`, and a practice battle picks the bot's species from that seed (`bot_entry`, ids 1–1025). The test's fake PokéAPI names 12 of those ids (피카츄, 꼬부기 and their stand-ins), so about 1.1% of seeds labelled the bot side "꼬부기" instead of "야생몬"; seed 31 fails every time. **Why no test caught it:** neighbouring tests pinned the seed by monkeypatching `randbits` one test at a time, and this one didn't; a 1% flake passes nearly every run. `CommandHandler` now takes `new_seed` like `GymBattles` and `TowerBattles`, `test_commands.py` passes a fixed `SEED` that `test_the_fixed_seed_never_draws_a_species_the_fake_names_so_the_bot_side_stays_wild` checks against every lineup size, `conftest.py` pins `secrets.randbits` for every bot test, and `test_seed_scan.py` fails on any `secrets`/`random` draw in `ypoke/` outside a `new_seed` default. Class: test output that depends on an unpinned random seed.

- **A form ability is keyed by every variety id an upload can carry, not by the default species alone.** `abilities.FORMS` listed only the default id (555 Darmanitan, 774 red Minior, 875 Eiscue, 877 Morpeko, 351 Castform). An upload of a changed variety (10017 Zen Darmanitan, 10130–10142 Minior colours, 10185 Noice Eiscue, 10187 Hangry Morpeko, 10013–10015 weather Castform) had no forms, so its ability did nothing: a Zen Darmanitan stayed Zen at full HP, a blue Minior never put its shell on, a weather Castform kept its weather type in clear skies. The app uploads 10017 and 10013–10015. The other colours only arrive in a hand-made upload. Each changed id now has its own row, with `base` back to the id it reverts to. `_kind` reads the form a fighter entered in from that row, so the next end of turn or entry reverts or flips it as Showdown's handlers do (raw sim, no battle-only folding). Ice Face reads the face it wears from its stats (`_wearing`), not from `once`. In the same pass: Aura Wheel turns Dark from Hangry Mode (`form-type`); Tera Starstorm from Terapagos-Stellar (10277) is a Stellar move, neutral on every type, 4915/4096 STAB, physical when staged Attack beats Special Attack; Color Change ignores Stellar; Battle Bond raises stats only for Battle Bond Greninja (10116), the Gen 9 rule; an uploaded Ash-Greninja (10117) with Battle Bond throws Water Shuriken 3 times at 20 power. **Why the tests missed it:** the unit tests built forms by hand (`holder(*kinds)`) and never went through the table by an uploaded id, and the Showdown harness ran no entry, end of turn or weather, read the form from `once`, and built no uploaded id. **Latent bug found by the goldens:** a move's `hit_count` that returns None (Water Shuriken off Ash-Greninja) replaced the chooser's expected hits, because the hook's `default=` applies only when no handler exists; `_expected_hits` now falls back on None. **Class sweep:** every `abilities.FORMS` ability. Disguise, Gulp Missile, Schooling, Stance Change, Zero to Hero and Power Construct's Complete form have changed ids the app cannot upload, so they get no rows. **Guards:** `test_ability_forms.py` (each path with and without its trigger, by real ids) and 16 recorded Showdown scenarios (`zen-mode-*`, `shields-down-*`, `ice-face-uploaded-*`, `aura-wheel-*`, `forecast-uploaded-*`, `tera-starstorm-*`); the recorder now takes `id`, `form_id`, `weather` and `residual`. Breaking any of 13 guards (entered form, shell block, Noice block, snow restore, Aura Wheel form, Ash species, Ash ability, Stellar form, Stellar category, Color Change, Stellar STAB, None hit count, Battle Bond species) fails them. Known gaps: other moves from Terapagos-Stellar get no Stellar STAB; a Stellar move is not super effective on a terastallized target; Aura Wheel does not fail for a user that is not Morpeko.

- **A move's condition reads the same state Showdown reads, at the moment Showdown reads it, not a nearby state the bot already had.** Fake Out and First Impression read `last_used`, which only a move that ran sets, so a turn the user flinched, slept or was fully paralyzed did not count (Showdown counts every `runMove` in `activeMoveActions`). Assurance read `hurt`, which only move damage sets, so Life Orb recoil, confusion, weather and hazards did not double it (Showdown's `hurtThisTurn` is set by every `battle.damage`, but not by `directDamage`). Echoed Voice counted per user after a hit; Showdown keeps one field counter, raised when either side tries it, a miss included. Fusion doubled after a partner that missed (Showdown needs `lastSuccessfulMoveThisTurn`). Beak Blast burned in its own after-move, so a user that missed, was blocked or could not move burned no one; Showdown burns each contact hitter while it heats up. Sucker Punch, Thunderclap and Upper Hand counted a recharging foe's picked move, and Sucker Punch refused a picked Me First. Glaive Rush stayed until the end of the next turn instead of ending when its user next tries a move. Beat Up left out a user with a status. Poltergeist failed against an item the battle does not model. Shell Side Arm compared item- and ability-modified ratios with ties always special and only swapped the stats it reads; Showdown compares its floored damage estimate from stage-only stats (under Wonder Room, the other defense's stage), breaks a tie with a coin, and the use becomes physical for everything that reads the class — contact, Reflect, Counter. Photon Geyser was always special, and Barb Barrage had no 50% poison because PokéAPI has no ailment for it. **Why the tests missed it:** each test drove the state the code read (`user.hurt = …`, `last_used`, a hit that landed) instead of the event that sets it in Showdown, so the code and the test agreed on the wrong source. **Class sweep:** every HP write in `bot/ypoke` — `_Fighter.__setattr__` now marks any HP drop as `hurt_this_turn` and `pay_hp` is the one path for Showdown's `directDamage` (Substitute, Shed Tail, Belly Drum, Clangorous Soul, Fillet Away, ghost Curse, Struggle recoil); the other writers (Disguise, Gulp Missile, Liquid Ooze, hazards, items, contact chip) are `battle.damage` in Showdown too. Each condition handler in `conditional.py` and `variable_power.py` was checked against its Showdown body. **Guards:** `bot/tests/test_fidelity_conditional.py`, a trigger branch and the other branch per move pinned to probes of Showdown 5b88c476 (Shell Side Arm tie 105/200 physical, Choice Band ignored, +1 Atk always physical, Wonder Room; a physical Photon Geyser halved by Reflect, not Light Screen, and touching nothing); putting any of 21 old behaviours back fails it. A move whose class changes per use takes it from the `category` hook in `_resolve`, which hands `_strike` a copy with that class, so no reader of `move.physical` needs its own case. **Dropped:** Facade under freeze — a frozen user thaws (status gone) or does not move in both engines, so the missing `freeze` is unreachable. **Left:** Pain Split (`sethp`) still counts as hurt; a Dancer copy made earlier in the same turn does not count for Fake Out; a form change that lowers HP counts as hurt; a contact hitter that moves after a Beak Blast user whose move was stopped is not burned (Showdown keeps the volatile until its after-move); Beak Blast heats up on its picked move even when the user is recharging or locked into another.

- **A move's condition reads the same state Showdown reads, at the moment Showdown reads it, not a nearby state the bot already had.** Fake Out and First Impression read `last_used`, which only a move that ran sets, so a turn the user flinched, slept or was fully paralyzed did not count (Showdown counts every `runMove` in `activeMoveActions`). Assurance read `hurt`, which only move damage sets, so Life Orb recoil, confusion, weather and hazards did not double it (Showdown's `hurtThisTurn` is set by every `battle.damage`, but not by `directDamage`). Echoed Voice counted per user after a hit; Showdown keeps one field counter, raised when either side tries it, a miss included. Fusion doubled after a partner that missed (Showdown needs `lastSuccessfulMoveThisTurn`). Beak Blast burned in its own after-move, so a user that missed, was blocked or could not move burned no one; Showdown burns each contact hitter while it heats up. Sucker Punch, Thunderclap and Upper Hand counted a recharging foe's picked move, and Sucker Punch refused a picked Me First. Glaive Rush stayed until the end of the next turn instead of ending when its user next tries a move. Beat Up left out a user with a status. Poltergeist failed against an item the battle does not model. Shell Side Arm compared item- and ability-modified ratios with ties always special and only swapped the stats it reads; Showdown compares its floored damage estimate from stage-only stats (under Wonder Room, the other defense's stage), breaks a tie with a coin, and the use becomes physical for everything that reads the class — contact, Reflect, Counter. Photon Geyser was always special, and Barb Barrage had no 50% poison because PokéAPI has no ailment for it. **Why the tests missed it:** each test drove the state the code read (`user.hurt = …`, `last_used`, a hit that landed) instead of the event that sets it in Showdown, so the code and the test agreed on the wrong source. **Class sweep:** every HP write in `bot/ypoke` — `_Fighter.__setattr__` now marks any HP drop as `hurt_this_turn` and `pay_hp` is the one path for Showdown's `directDamage` (Substitute, Shed Tail, Belly Drum, Clangorous Soul, Fillet Away, ghost Curse, Struggle recoil); the other writers (Disguise, Gulp Missile, Liquid Ooze, hazards, items, contact chip) are `battle.damage` in Showdown too. Each condition handler in `conditional.py` and `variable_power.py` was checked against its Showdown body. **Guards:** `bot/tests/test_fidelity_conditional.py`, a trigger branch and the other branch per move pinned to probes of Showdown 5b88c476 (Shell Side Arm tie 105/200 physical, Choice Band ignored, +1 Atk always physical, Wonder Room; a physical Photon Geyser halved by Reflect, not Light Screen, and touching nothing); putting any of 21 old behaviours back fails it. A move whose class changes per use takes it from the `category` hook in `_resolve`, which hands `_strike` a copy with that class, so no reader of `move.physical` needs its own case. **Dropped:** Facade under freeze — a frozen user thaws (status gone) or does not move in both engines, so the missing `freeze` is unreachable. **Left:** closed by the next entry.
- **The S11 leftovers: a condition read the move or the state next to the one Showdown reads.** Pain Split lowered HP through the plain setter, so the side that lost HP counted as hurt and doubled Assurance (Showdown's `sethp` never sets `hurtThisTurn`). A dance copied by Dancer did not spend the copier's first action, so Fake Out, First Impression and Mat Block still worked the next turn (Showdown's `runMove` raises `activeMoveActions` for an external move too). Mat Block read `last_used`, so a first turn its user slept or flinched through still left it ready. Beak Blast stopped heating once its user `acted`, which the bot sets before the move can be stopped, so a user stopped by sleep or full paralysis burned no later hitter (Showdown's volatile lasts until the after-move, which a stopped move never reaches; a miss does reach it). Beak Blast also heated up when a recharging user had it as its picked move (Showdown queues `recharge`, so its priority charge never runs). Upper Hand read the target's base priority, so it failed against Gale Wings, Triage and Grassy Glide in Grassy Terrain (Showdown reads the action's priority after `ModifyPriority`). **Why the tests missed it:** the S11 tests set `user.acted` and `user.hp` by hand and used only moves with base priority, so the state they set and the state the code read agreed. **Class sweep:** every first-turn reader (Fake Out, First Impression, Mat Block) now shares `conditional.first_action_spent`; every priority reader other than Upper Hand already went through `battle._move_priority`; Pain Split was the only `sethp` move in Showdown's data. A Beak Blast user locked into Thrash or a charge move is pinned by `forces_move`, so it never picks Beak Blast. **Guards:** `bot/tests/test_fidelity_s11_left.py`, a trigger branch and the other branch per item pinned to probes of Showdown 5b88c476; putting any one of the six old behaviours back fails it. **Dropped:** a form change that lowers HP — `_take_form` never lowers HP and `_mega_evolve` scales HP by the max-HP ratio, and no Mega, Primal, Ultra or Stellar form has a lower base HP than its base form, so the drop is unreachable.

- **A state's length depends on whether its target has moved this turn, and a "until the next move" state ends on
  that move, not on a turn count.** Disable lasted 4 turns flat and Encore 3. Showdown gives Disable 5 and takes one
  off when `queue.willMove(target)`, and gives Encore 3 plus one when the target has already moved. So against a foe
  that had moved, both ended a turn early. Encore also missed Showdown's `onOverrideAction`: the turn loop locked
  each side's move at turn start, so a target encored before it moved still used its own pick that turn. Encore
  stayed after its move ran out of PP; Showdown's residual ends it then. Disable worked on a move with no PP left;
  Showdown fails it. Destiny Bond and Grudge ended by count (1 turn after a slower user, 2 after a faster one).
  Showdown ends them at the user's next `BeforeMove` or `MoveAborted`, so a slower user knocked out first next turn
  was unbonded, and a faster user that moved and was then knocked out still bonded. Grudge failed on the turn after
  it worked; only Destiny Bond does that (`onPrepareHit`), and Grudge just starts over. Foresight and Odor Sleuth
  worked on a foe under Miracle Eye, and Miracle Eye on one under Foresight; each fails on the other. **Why no test
  caught it:** the tests checked that the state banned or forced the move, not for how long, and only from one turn
  order. A Destiny Bond test pinned the countdown itself. They used `_resolve`, which skips the turn loop's choice
  and `after_own_move`. Now Disable and Encore use `turns + foe.acted` like Taunt (Cursed Body keeps 4, as
  Showdown's `activePokemon` branch does), `battle._overridden` re-reads `forces_move` right before a side acts and
  keeps the turn order, and Destiny Bond and Grudge hold the turn they started and drop it in `after_own_move` on any
  later turn. **Class sweep:** Showdown changes a duration by `willMove` only for Disable, Encore and Taunt (Taunt was
  already right). States that end at `BeforeMove`: Destiny Bond, Grudge, Rage (fx-rampage) and Glaive Rush, which
  still counts turns and is S11's row. **Guards:** `test_fidelity_volatiles.py` pins each move's trigger branch and
  its other branch to seeded `simulate` runs or turn-loop steps, and undoing each fix fails its rows.

- **Ability and type changers fail on Showdown's per-move ability flags, not one shared list.** Role Play, Doodle, Skill Swap, Entrainment, Simple Beam, Worry Seed and Gastro Acid all refused the same `FIXED_ABILITIES` superset, so Gastro Acid could not suppress Wonder Guard or Neutralizing Gas, Skill Swap refused Forecast and Trace, Role Play refused a Trace user, and Simple Beam missed a Stellar Terapagos (Teraform Zero). Truant was not refused by Worry Seed, Simple Beam or Entrainment, and Embody Aspect was not refused at all. Skill Swap failed on two equal abilities, which only gens 3–5 do. Conversion, Conversion 2, Camouflage, Reflect Type, Soak and Magic Powder changed Arceus' and Silvally's types, which Showdown's `setType` never does. Conversion failed only when the user's types equalled the new one, so a Normal/Flying user turned pure Normal; Showdown fails when the user has the type at all. Conversion 2 always picked the resisting type the foe hits least; Showdown picks at random among resisting types the user lacks. Reflect Type failed on equal types; Showdown does not. **Why no test caught it:** the tests pinned one example per move (Multitype, Disguise), and both sit in every flag list, so the superset and the real flags agreed on them. Now `changers.py` keeps `CANT_SUPPRESS`, `FAIL_ROLE_PLAY` (= `noentrain`) and `FAIL_SKILL_SWAP` from `abilities.ts`, each move names its foe and user lists (`Ability.FOE_BLOCKS`, `USER_BLOCKS`), and `retypable` locks Arceus and Silvally. Each row was run in Showdown at seed [1, 2, 3, 4] first. `test_fidelity_changers.py` pins both branches per move, and putting back the superset, the missing lock, the equal-types checks or the lowest pick fails it. **Class sweep:** Mummy, Lingering Aroma and Core Enforcer now skip only `CANT_SUPPRESS`, Wandering Spirit only `FAIL_SKILL_SWAP`, and Trace skips `FAIL_ROLE_PLAY` minus Wonder Guard (Showdown's `notrace`) plus `CANT_SUPPRESS`, and copies nothing while its holder has an Ability Shield. Before, they refused Wonder Guard, Trace and Forecast, and Trace copied Embody Aspect. `FIXED_ABILITIES` is gone (Pickpocket never read it).- **A move typed by its user's held item reads the item at each use.** Techno Blast, Multi-Attack and Judgment got their drive, memory or plate type once, when `combatants.py` built the team, so Magic Room, Embargo and Klutz left them Fire where Showdown hits Normal, and Conversion read the built type. **Why no test caught it:** the tests checked the built `Combatant.moves`, which is right when nothing idles the item. Now `move_types.ItemType.modify_type` reads `hooks.held(user)`, the one helper `hooks.item` also uses, at each `move_power.typed` call. `test_fidelity_changers.py` pins plain, no item, Magic Room, Embargo and Klutz per move against Showdown at seed [1, 2, 3, 4].
- **A gained Trace starts, and Klutz spares Showdown's `ignoreKlutz` items.** Skill Swap and Wandering Spirit only renamed the two abilities, so a Pokémon that got Trace kept it. Showdown runs the gained ability's Start, and Trace copies the foe's new ability: a Blaze user that Skill Swaps a Trace whose Ability Shield was knocked off ends with Blaze on both sides, and a Trace user that hits Wandering Spirit leaves Wandering Spirit on both. Klutz idled every held item, so a Klutz holder's Ability Shield let Skill Swap and Gastro Acid through, and Macho Brace and the Power items stopped halving Speed. Showdown's `ignoringItem` spares the `ignoreKlutz` items; Magic Room and Embargo still idle them, and Klutz still idles an Iron Ball. **Why no test caught it:** the Skill Swap test read the abilities right after the swap and listed Trace as one more swapped ability, and no Klutz test held an `ignoreKlutz` item. Now `changers.swap_abilities` changes both abilities, then starts a Trace on the target and then the source, and `Klutz.KEPT` names the spared items. `test_fidelity_s13_left.py` pins each case and its control against Showdown at seed [1, 2, 3, 4]. **Still open:** Showdown's `setAbility` and Skill Swap start every gained ability (Skill Swap that hands over Intimidate lowers the foe's Attack at once), and a Trace that copied nothing keeps seeking, so a Trace that faced a Trace copies the next foe that switches in. The bot starts only a swapped Trace and traces only on its own entry.

- **A gained Trace starts, and Klutz spares Showdown's `ignoreKlutz` items.** Skill Swap and Wandering Spirit only renamed the two abilities, so a Pokémon that got Trace kept it. Showdown runs the gained ability's Start, and Trace copies the foe's new ability: a Blaze user that Skill Swaps a Trace whose Ability Shield was knocked off ends with Blaze on both sides, and a Trace user that hits Wandering Spirit leaves Wandering Spirit on both. Klutz idled every held item, so a Klutz holder's Ability Shield let Skill Swap and Gastro Acid through, and Macho Brace and the Power items stopped halving Speed. Showdown's `ignoringItem` spares the `ignoreKlutz` items; Magic Room and Embargo still idle them, and Klutz still idles an Iron Ball. **Why no test caught it:** the Skill Swap test read the abilities right after the swap and listed Trace as one more swapped ability, and no Klutz test held an `ignoreKlutz` item. Now `changers.swap_abilities` changes both abilities, then starts a Trace on the target and then the source, and `Klutz.KEPT` names the spared items. `test_fidelity_s13_left.py` pins each case and its control against Showdown at seed [1, 2, 3, 4]. The next entry starts every gained ability and keeps an idle Trace seeking.
- **A gained ability starts at once, and a Trace that copied nothing keeps seeking.** Skill Swap, Wandering Spirit, Role Play, Doodle, Entrainment, Mummy, Lingering Aroma, Transform and Trace's own copy only renamed the ability, so a Skill Swap that handed over Intimidate left the foe's Attack alone, a gained Drought or Electric Surge set nothing, and a gained Slow Start, Truant or Unburden counted from the holder's entry. Showdown's `setAbility` and `skillSwap` run the new ability's Start (Skill Swap: the target's first). A Trace that found nothing (Trace against Trace, or a foe with Forecast or Zen Mode) stayed Trace for good; Showdown's Trace keeps `seek` and copies the next foe that comes in, unless an Ability Shield stopped it. **Why no test caught it:** each changer test read the abilities after the move and never a stat, weather or terrain the new ability sets on Start, and the Trace tests always had something to copy on entry. Now `battle._start` is the one Start path, used on entry and by `changers.take_ability`, `swap_abilities` and `callers.transform`; `changers.started` skips Imposter, Air Lock and Cloud Nine, which Showdown runs or announces only on switch-in. Each Start logs after the event that gave the ability. Trace re-seeks in `on_update`, Slow Start and Truant set their state in `on_entry`. Each row was run in Showdown at seed [1, 2, 3, 4] first, and `test_fidelity_gained.py` pins it with its control. Undoing each guard alone fails its own rows: the switch-in-only list, the Skill Swap order (Drought for Drizzle ends in rain), the Wandering Spirit log order, Transform's same-ability check and Trace's Ability Shield. **Class sweep:** Mega Evolution already starts its ability through `_enter_battle`; Gastro Acid and Core Enforcer leave none. Receiver and Power of Alchemy fire only on an ally's faint, which singles never reaches. **Not handled:** the old ability's End (Neutralizing Gas or a primal weather ending when swapped away), and Trace facing a foe whose ability Gastro Acid or Core Enforcer removed: the bot keeps seeking, while Showdown's suppression leaves the ability in place for Trace to copy.

- **Only a defrost-flag move thaws its frozen user, and a `thawsTarget` move thaws the target it hits.** Any Fire move thawed a frozen user, so a frozen Charizard's Ember and Flamethrower always went through. Showdown's `frz.onBeforeMove` skips the 1-in-5 roll only for a move with `flags.defrost` (Flame Wheel, Flare Blitz, Sacred Fire, Fusion Flare, Pyro Ball, Sizzly Slide, Hydro Steam, Scald, Steam Eruption, Scorching Sands, Matcha Gotcha; Burn Up only for a Fire-type user), and the bot rolled before it checked the move. Hydro Steam is also `thawsTarget` but did not thaw a frozen target, because only the `thaw` key (Scald and the rest) did. **Why no test caught it:** the freeze test pinned Flamethrower thawing its user, taking the bot's rule as the expected value instead of a Showdown run. The golden `focus` battle had a frozen Flamethrower user act. Now `flags.defrost` comes from Showdown through `SHOWDOWN_FLAGS`, `battle._defrosts` checks it before the roll, and the same flag thaws a frozen target: the non-Fire defrost moves are exactly Showdown's `thawsTarget` set, so the `thaw` key's hook is gone. A Fire hit still thaws its target, as Showdown's `frz.onDamagingHit` does. `test_fidelity_defrost.py` pins each move both ways against Showdown at seed [1, 2, 3, 4]. The `focus` golden now leaves that Flamethrower user frozen.

- **The move callers picked from a hand-kept list, and the turn loop treated a called move as its caller.** Showdown's callers read move flags: Metronome takes `metronome` moves whose `isNonstandard` is empty or "Unobtainable" (581 at the pinned commit), Sleep Talk skips `nosleeptalk` and `charge`, Assist skips `noassist`, Copycat `failcopycat`, Me First `failmefirst` and any recharging foe, Mirror Move needs `mirror`, Mimic `failmimic`, Sketch `nosketch`, and Mimic and Sketch fail while the user is transformed. The bot used one `UNCALLABLE` key set for all of them, so Sleep Talk called Solar Beam and never Protect, Metronome could roll Counter, Snore or Past moves but never U-turn or Explosion, Copycat, Assist and Me First called Counter, Mirror Move copied Swords Dance, Mimic copied Chatter but refused U-turn, and Sketch refused Protect. The pools now come from the flags, and `--showdown-flags` also imports `isNonstandard` as `nonstandard` (215 moves; no other field moved). The turn loop also read self-KO, the HP cost, the switch-out and `arena.last_move` from the slot move, so a called Explosion left its user standing, a called U-turn did not switch out, and Copycat copied the caller instead of the called move. `_act_with` and `_resolve_with` now return the move that acted, and those four read it; PP and the Choice lock still use the slot move, as in Showdown. Me First's 1.5× is a `boosts_call` hook on the strike only, so a following Copycat gets the plain move, as Showdown keeps the boost on the user's volatile. **Why no test caught it:** the caller tests called `resolve`, which goes through `_resolve` and never reaches the turn loop's self-KO and switch-out, and built moves without ids, so no flag lookup could match. `test_fidelity_callers.py` runs the turn loop's `_act_with` and pins each branch to Showdown's flags; removing any flag check, the `nonstandard` filter, the recharge or transform guard, the Me First boost, or returning the slot or boosted move from `_resolve_with` fails it. All 581 pool moves were run through Metronome and two more turns without an error. Class sweep: the only other reader of `arena.last_move` is Fusion Flare/Bolt, which now sees the called move like Showdown's `lastSuccessfulMoveThisTurn`; the other flag tuples (`NO_SECOND_HIT`) already read Showdown flags; Encore does not check `failencore` yet. Inert pool moves (Roar, Whirlwind and the like) are left for the move-effect slice that gives them effects.
- **Weather moves read the field's weather, not the weather on the Pokémon it acts on.** Showdown asks `pokemon.effectiveWeather()`: a Mega Sol mover's moves act in sun, else a Utility Umbrella keeps sun and rain off its holder. Accuracy reads the target's weather (Hurricane and Thunder sure-hit in rain and 50 in sun, the storms' sure hit in rain); power, type, healing and stages read the user's (Solar Beam and Solar Blade weakening, Weather Ball, Morning Sun, Synthesis, Moonlight, Growth); Hydro Steam's 1.5× reads the user's sun, and the usual Fire and Water boost the target's. The bot only sheltered the target from the Fire and Water boost, so against an Umbrella holder Thunder never missed in rain and dropped to 50 in sun, an Umbrella user's Solar Beam was halved in rain, its Weather Ball turned Fire or Water and doubled, its Morning Sun healed 2/3 in sun and 1/4 in rain, its Growth gave +2, a Mega Sol user holding one charged Solar Beam in rain, and its Hydro Steam got 1.5× in sun where Showdown gives 0.5× (1× with both holding one). Bleakwind, Wildbolt and Sandsear Storm also missed in rain: PokéAPI has no always-hits-in entry for them, so `moves.json` now gives them `always-hits-in` with `weathers: ["rain"]` and keeps their meta. One helper, `move_power.weather_on(fighter, mover, weather)`, now feeds every weather read in `move_power`, `battle` (accuracy, the charge skip, the AI's accuracy and boost estimates), `healing` and `stats`; Thunder and Hurricane's 50 in sun moved from `modify_type` to a `weather_accuracy` hook on the target's weather. **Why no test caught it:** the weather-move tests ran with no items, and the one Umbrella test covered only the Fire and Water boost on the holder, its stats and its Solar Beam charge in sun, so no move read the weather on a holder. `test_fidelity_weather.py` pins each move's branch and its other branch against Showdown (both sides holding or not, sandstorm with an Umbrella, Mega Sol over an Umbrella); dropping the shelter in any of the six readers, putting the Umbrella before Mega Sol, removing `weather_accuracy` or the storms' rain key fails it. Class sweep: every `weather.kind` read in the bot; Spectral Thief's `_multiplier` reads type only, the weather ability hooks and `_Fighter.stat` already shelter their holder, and Showdown's primal douse, Aurora Veil and Protosynthesis read the field's weather, as the bot does. Left: Showdown's sun keeps a Pokémon from being frozen (`effectiveWeather`), which the bot does not model.

- **Self-boost moves kept only their stages and failed when no stage moved.** Minimize, Defense Curl and Autotomize were plain `stages` moves, so Minimize set no state (Stomp and the other eight `flags.minimize` moves neither doubled nor skipped accuracy), Defense Curl did not double Rollout or Ice Ball, and Autotomize did not cut 100 kg. Geomancy boosted on its first turn though it carries Showdown's `charge` flag. The shared `Stages._apply` failed whenever no stage moved, before the move's own part ran: Stockpile at +6 Def failed instead of adding a layer, Take Heart at +6 did not cure its user, and Minimize or Defense Curl at +6 set nothing. Stockpile's undo took one stage per layer from each defense, so a layer that raised only Sp. Def took Defense down too. Spit Up spent the Stockpile only on a hit, not when Protect, a Ghost or a miss stopped it. Psych Up failed on equal stages and did not copy or drop Focus Energy and Laser Focus. Clangorous Soul paid a third of max HP and failed at a third, where Showdown pays and checks `maxhp * 33 / 100`, and it drew for accuracy. **Why no test caught it:** the stage tests asserted the stage change only and set up Stockpile by writing `memory["stockpile"]` and the stages by hand, so no test reached a stage at +6 or a defense that did not move; the Spit Up test called `resolve`, which stops before the turn loop's after-move step; and the cost was a divisor, so Belly Drum's 1/2 hid the Clangorous Soul rounding. Now `--showdown-flags` imports `flags.minimize` (nine moves). Minimize, Defense Curl and Autotomize are their own keys on `Stages`: `minimize` answers `sure_hit_by` and `takes_more` for flagged moves (a hidden target still dodges), `defense-curl` doubles Rollout and Ice Ball in `Rollout.base_power`, and `autotomize` subtracts 1000 hg through a `lightens` hook in `battle.base_weight`, floored at 1, gone on switch. Geomancy carries `charge-turn`. `Stages._after` says whether the move worked without a stage, the cost is a percent (`belly-drum` 50, `fillet-away` 50, `clangorous-soul` 33), Stockpile records which stat each layer moved, and Spit Up spends it in a new `once_used` hook the turn loop runs after the move is used. A status move on its user or the field no longer draws for accuracy (`StatusMove._aimed`). `test_fidelity_selfboost.py` pins each move both ways against Showdown; removing any of these fails it. Class sweep: Charge and No Retreat also work with no stage moved, as in Showdown; every status move's draw was checked against Showdown's target, which also stops Court Change missing a foe with raised evasion (Doodle still draws, the guards already never missed); `combatant.weight` has one reader, `_weight`. Golden moves: Geomancy charges first in pvp 35, 79 and 122; Clangorous Soul pays 33% in pvp 135; and in pvp 48 and 92 a Clangorous Soul that no longer draws for accuracy shifts the next damage roll.

- **A move kept inert by design note stays wrong until the note is reopened.** Roar and Whirlwind were marked inert, and Dragon Tail and Circle Throw dealt damage only, all under the note "the battle has no forced switch". Suction Cups was inert for the same reason, and Guard Dog answered Intimidate only. Dragon Tail sits on gym and tower NPC slots, so those battles lost the drag. **Why no test caught it:** the note made the gap a decision, and no test asked what a forced switch does. Showdown-gen9 now holds: the move marks the foe (`battle.DRAGGED`), and once the action ends `battle._drag_out` benches it and drags in a random waiting member (battle RNG), through hazards and entry abilities. Showdown picks from the whole bench; here the pick stays in the active member's group (`battle.draggable`), so a gym's finale member never comes in early with its line and second Mega (product decision, 2026-12-02). A member dragged in does not act that turn: the turn loop skips a side whose active is not the one that chose. Roar and Whirlwind fail with no member waiting and on an anchored foe (`switching.anchor`: Suction Cups, Guard Dog unless Mold Breaker, then Ingrain, named in `blocked`), and pass Protect and Substitute. Dragon Tail and Circle Throw drag only when a hit reached the foe itself, still drag when Rocky Helmet knocks out their user, and Suction Cups and Guard Dog announce that they hold. Magic Bounce turns Roar back. `test_fidelity_forceswitch.py` covers each branch; removing any guard fails at least one test. Class sweep: Red Card, Eject Button, Eject Pack, Emergency Exit and Wimp Out were still inert (next entry). Golden note: the replay generator walks the effect moves and abilities by index, so any new effect key rewrites every replay; with the four moves and Suction Cups hidden from it, only one pvp battle differs (a Dragon Tail drag). The walk had carried the only `doused` action, so the `doused` focus case now pins it.
- **Items and abilities that switch their holder or the attacker out were inert while the forced switch they wait on did not exist.** Red Card, Eject Button, Eject Pack, Emergency Exit and Wimp Out carried `inert` notes from before `battle.DRAGGED` landed, so a held Red Card or Eject Button did nothing and a Golisopod never left at half HP. **Why no test caught it:** the inert note made each gap a decision, and the forceswitch sweep named them without reopening them. Showdown-gen9 now holds. Red Card drags the attacker after a hit that reached its holder (`DRAGGED`), is used up even against Suction Cups or Ingrain (the anchor announces), and stays held under a Sheer Force-boosted move, with no member waiting, behind a Substitute, after a faint or when the holder itself is being dragged. Eject Button and Emergency Exit mark their holder (`battle.EJECTED`) and switch it to `pivot_target`; Emergency Exit and Wimp Out check a fall from over half to half or less after each hit (after a Sitrus Berry had its say), after the user's own recoil, Life Orb or crash, after end-of-turn chip and after entry hazards, never for a pivot user's own fall. Eject Pack primes on any stat drop except Parting Shot's and fires at the next switch point (after an action, an entry, a Mega Evolution, the end of the turn). `battle._switch_outs` drains in Showdown's order: Eject Pack, then drag, then self-switch, then the pivot, again while a newcomer's entry marks more; a self-switch takes a pivot's switch, and every self-switch stays in the active member's group so a gym's finale member never comes in early. `test_fidelity_eject.py` covers each branch, and removing any guard fails at least one test. Each switch point spends the readiness even when the pack stays held (a fainted holder, no member waiting, another Pokémon already leaving), as Showdown deletes `effectState.eject` after every `useItem` try; so a Close Combat into an Eject Button holder leaves the pack held, and no primed pack ever reaches a switch-out. Golden note: un-inerting shifts the replay walk's item and ability index, so every replay is rewritten; with the five hidden from the walk, no pvp, gym or digest battle changes, and the digest moved only through the new `VolatileTick.effect` field in its repr. Follow-up: the row first reached a train without Red Card, Eject Button and Eject Pack in the shop, and `BattleDataCoverageTests.testTheShopSellsEveryHeldItemWithABattleEffect` failed there. **Why the leaf missed it:** a bot-only change ran the bot suite and `invariant-tests.sh`, and that test, which reads `data/battle` against `ItemKind`, was in neither. `invariant-tests.sh` now runs `BattleDataCoverageTests`; with Red Card dropped from the shop it fails.

## Tests and the user's desktop

- **A test run must not take the user's focus: render through `OffscreenRender`, and keep any window it needs off every screen.**
  A user working in another app reported that reviewing screenshots "pops up" something and breaks
  their focus. About 35 test files built their own `NSWindow`, called `orderFront` (one called
  `makeKeyAndOrderFront` with a `canBecomeKey` override) and slept; nothing stopped a new one from
  doing the same. Measured before the fix: under `swift test` the process is already
  `.prohibited` (`type="BackgroundOnly"` in `lsappinfo`), `lsappinfo front` sampled every 0.25 s
  never named xctest, and no Dock entry appeared, even with every `PTB_*_DIR` screenshot variable
  set. So the tests did not reproduce the focus loss; those windows were a risk that rested on
  the activation policy never changing. The cause is not proven. Candidates outside `swift test`:
  `scripts/e2e.sh` (opens the installed app, `AXPress` on the status item, a global Escape key
  code), capturing "the running app" for PR images (the `prepare-pr` skill used to suggest it),
  and agent steps that open or click the installed app. Why no test or review caught the window
  risk: each test was correct in isolation, none asserted anything about the desktop, and a
  one-test diff with `window.orderFront(nil)` at -10000,-10000 looks harmless.
  The fix removes the dependency. `OffscreenRender` renders a windowless `NSHostingView`
  (`onAppear`, `.task`, `ScrollView` and AppKit controls run without a window).
  `OffscreenRender.windowHosting` is the single place that builds a window, for the tests that
  deliver clicks or need real window layout or `ScrollViewReader.scrollTo`: `DexPageButtonHitArea`,
  `DexBackNavigation`, `CollectionReadabilityRendering`, `HomeFitRendering`,
  `SessionKeySettingsRendering`, `ZeroUsageHomeRendering`, `TradeBeforeAfterShot`,
  `EvolutionStoneScreenshot`, `LimitProgressRendering` (pace-marker pixels). That window is ordered in behind everything at (-10000, -10000) on
  no screen, so it is not on any display; it is never key or main, and the process is
  `.prohibited`, so it cannot become the front app. Delivering events and `scrollTo` did not work
  on a window that was never ordered in.
  `OffscreenRenderGuardTests` (listed in `scripts/invariant-tests.sh`) fails when any other
  Tests file builds an `NSWindow`/`NSPanel`, orders a window, makes one key or main, calls
  `activate(`, or touches `NSWorkspace` or `/usr/bin/open`. The `PTB_VERIFY_KEYBOARD_FOCUS` branch
  of `SessionKeySettingsRenderingTests` made a window key on purpose; it is gone, and its check
  needs a person at the machine anyway.
  Class sweep: nothing else in `Tests/` opens or activates the app. In `scripts/`, only `e2e.sh`
  does; it now says at the top that it is attended-only, and `RELEASE.md` says the same. The
  `prepare-pr` skill no longer tells agents to capture the running app. Steps outside the repo
  that open the installed app or click its popover or pet are not covered by any test here.
  Rendering differences when comparing old and new PNGs: a windowless host draws AppKit controls
  in their active color (the limit bar is green, it was grey in an inactive window), and animated
  sprites differ by frame.

- **A pixel test must render at a fixed scale, never at the host screen's.**
  `LimitProgressRenderingTests.testPaceMarkerStaysCloseToPaintedTrackHeight` failed on a Mac with a
  1080p display (track 6.0pt, marker 8.0pt, expected 10 ± 1) and passed in CI and on Retina Macs.
  `OffscreenRender.bitmap(of:)` took the `scale == 1` path through `bitmapImageRepForCachingDisplay`,
  which allocates at the main screen's backing scale. At 1x the anti-aliased ends of a 2pt marker fall
  under the darkness threshold, so the measured height is short. The test itself divides by
  `pixelsHigh / height`, so it was correct at any scale; only the bitmap changed with the machine.
  Why no test caught it: the suite only ever ran on 2x displays and CI, and nothing asserted the scale.
  `OffscreenRender.bitmap(of:scale:)` now always allocates the bitmap (2x by default), and 9 call sites
  that used `bitmapImageRepForCachingDisplay` directly go through it. A test that counts pixels
  converts to points with `pixelsWide / bounds.width` (`DexBackNavigationTests.pixels` did not and failed at 2x until it counted square points).
  Guard: `OffscreenRenderGuardTests.testNoTestRendersAtTheHostScreensScale` fails on
  `bitmapImageRepForCachingDisplay` or `NSScreen` anywhere under `Tests/` outside `OffscreenRender.swift`,
  and `testTheBitmapIsAtTheRequestedScaleWhateverTheDisplayIs` pins the requested scale.
  Not covered: `ImageRenderer` without an explicit `scale`, and tests that read colors from an
  `NSAppearance` or font the host overrides.

- **A test must leave nothing in the user's account behind: a UserDefaults suite named by a UUID string leaves a plist in `~/Library/Preferences` that no `removePersistentDomain` removes.**
  A security check found 39,222 `ptb-<suite>-<UUID>.plist` files (905 MB) there (`ptb-test` 13,995,
  `ptb-accounts` 12,054, `ptb-diff` 3,664, `ptb-tracked` 3,036, and more), one per suite of every
  local run and every CI run on the self-hosted runner (same Mac user), and cfprefsd tracks all of
  them. Whys: each suite is `UserDefaults(suiteName: "<label>-\(UUID())")`; the domain was never
  removed, or was removed by `removePersistentDomain`, which leaves a 42-byte plist holding an empty
  dictionary; and deleting that file right after does not help, because cfprefsd rewrites the empty
  plist 2 to 6 seconds later. Why no test or review caught it: every test passed, nothing counted
  files in the account, the leak is invisible in a diff (one more `UUID()` literal looks like the
  last 290), and the tests that did call `removePersistentDomain` looked cleaned up.
  The fix: `TestScratch.suiteName` names the suite by an absolute path in a per-process folder under
  the temp dir (`UserDefaults(suiteName: "/…/ptb-test-suites-<pid>/<label>-<UUID>")` keeps its plist
  there and nothing in `~/Library/Preferences`). `TestScratch` removes each case's domains and files
  when the case finishes (`XCTestObservation`) and the folder when the bundle finishes; `ptb-` temp
  folders and files come from `TestScratch.directory` / `TestScratch.file` and go the same way.
  Before and after the 182 touched suites (2,067 tests): `ptb-*-<UUID>.plist` 39,835 to 39,835, `ptb-` temp
  entries 6,273 to 6,273, no suite folder left. A control run that skipped the cleanup left 65 files.
  Guard: `TestScratchGuardTests` (in `scripts/invariant-tests.sh`) fails on any Tests line that has
  `UUID` and `suite`, or `UUID` and `"ptb-`, outside the helper (`.prefix(8)` socket folders are exempt: a unix
  socket path has a length limit). With a `"x-\(UUID())"` suite line injected it failed on that line.
  Class sweep: the 79,000 entries in `$TMPDIR` are mostly folders and `.json` files of other tests (`shop-<UUID>.json`
  15,072, `box-dex-<UUID>.species-names.json` 7,361, ...) that no test removes; about 530 `temporaryDirectory` uses
  are not on `TestScratch` yet, so the temp-folder part of the guard covers `ptb-` names only. No test
  writes to Application Support (four files mention the path as a string) or adds keychain items (the
  keychain tests only build queries). The leftovers on the dev Mac were deleted by exact name pattern.

- **A test must leave nothing in `$TMPDIR` either: every temp file and folder comes from `TestScratch`, and the guard bans the temp-dir APIs, not one name prefix.**
  After the `ptb-` fix, `$TMPDIR` still held about 79,000 entries (`shop-<UUID>.json`, `scout-<UUID>.json`,
  `box-dex-<UUID>.json`, and 320 more labels) from about 530 `temporaryDirectory` uses in 234 test files.
  Whys: the previous sweep took the names it had counted (`ptb-`) as the class, so the guard matched a
  name prefix; a new test with any other prefix passed it. Why no test or review caught the rest: each
  test passed, most had no cleanup at all and the leak is invisible in a diff, and `CompanionStore`
  writes a `<name>.species-names.json` sibling that no test knew about.
  The class is "a path under the shared temp folder", so the sweep is by API, not by name.
  The fix: `TestScratch.directory` / `.file` (and `short: true` for unix socket folders, 8 hex
  characters) are the only way to get a path; per-case cleanup also removes the species-names sibling
  and a suite's own folder and `.json`. 530 uses moved. Sites that joined a suite name (already an
  absolute path) onto the temp folder now use the suite path itself.
  Guard: `TestScratchGuardTests.testNoTestReachesForTheSharedTempFolderOutsideTheHelper` fails on
  `.temporaryDirectory`, `NSTemporaryDirectory`, `mkdtemp` and `mkstemp` in any Tests file but the helper.
  With one `FileManager.default.temporaryDirectory` line injected into `ShopTests` it failed on that line.
  Proof: the 293 touched suites (2,366 tests) run with `TMPDIR` pointed at an empty folder left only
  SwiftPM's own lock files and `TemporaryDirectory.*` there, no test entries.
  Count in the shared `$TMPDIR` before and after one run, by the 324 labels the migrated sources use:
  65,625 to 67,079, so it grew, but parallel leaves were running the old tests in the same folder and
  the 306 `.species-names.json` siblings were still missed by that run's helper. That is why the proof
  uses a private `TMPDIR`; the shared folder cannot show a clean run on a Mac with other builds going.
  Not covered: `Sources/` writes `poketokenbar-<UUID>.jsonl/.stderr` (`ProcessRunner`) and
  `PokeTokenBar-update-<UUID>` (`UpdateChecker`) under the temp folder by design; no test needed a
  path through a Sources default. Leftovers on the dev Mac (68,736 top-level entries with a test label or
  `ptb-` prefix and a UUID, older than 10 minutes) were moved aside, not deleted.

## Waiting in tests

- **A test waits for the condition it asserts, never for a duration.** Render and store suites went
  red on CI almost daily and were patched by raising a duration or rerunning. They waited a fixed
  time (`settle(host, for: .seconds(N))` in 43 captures, `Task.sleep` after building a store,
  `RunLoop.run(until: +0.1)`, 1–6 s polling deadlines, 1–2 s expectation timeouts) and then read
  frames or pixels. The self-hosted Mac also runs leaf builds, so under load the `.task`, the
  observation hop or the line fetch had not finished when the time ran out. Some waited for
  animations that never finish offscreen (no display link ticks), and the pace-marker test read
  pixels with no wait at all. Why tests and review missed it: every one passed on an idle Mac, a
  duration reads like a wait in a diff, and the fix for each flake was a longer duration. Three
  suites had their own private settle loops, so there was no single place to fix.
  `OffscreenRender.settle` now waits until a fingerprint of the view tree (frames, control state,
  the accessibility tree) is the same on three reads in a row, after an optional `until:` condition.
  `waitUntil` / `OffscreenRender.waitUntil` poll a condition. `stableBitmap` waits for two identical
  frames, for views without animation. `waitCeiling` (60 s) is only a hang guard: it fails the test,
  and nothing waits for it. `OffscreenRender.host` and `.controller` turn animations off.
  Guard: `OffscreenRenderGuardTests.testNoTestWaitsForAFixedTime` fails on `Task.sleep`,
  `Thread.sleep`, `usleep`, `RunLoop.run(until:/before:)`, `asyncAfter`, `settle(..., for:)` and a
  numeric expectation timeout, and on `ContinuousClock.now` / `.duration(to:)` elapsed-time
  assertions, anywhere under `Tests/` outside `OffscreenRender.swift`. Two fakes keep
  a sleep by count: the slow log sink in `AppLogTests` and the RSS sampler in
  `CodexLargeRolloutPerformanceTests`. Injecting one `Task.sleep` into a new test file fails it.
  Found while converting: the `HomeFitRendering` fixture graduates its Gyarados as soon as the line
  loads, which the old 300 ms sleep hid; an `NSHostingView` does not paint a `ProgressView` track
  while an `NSHostingController` does, so `LimitProgressRendering` stays on a controller.
  `SpriteAnimationRecoveryTests` asserted that cancellation returned within 1 s and that the first
  retry took at least 2 s. It now records the backoff durations and checks that the production
  backoff (`SpriteLoader.retryBackoff`) ends with `CancellationError` and the retry never fires; a
  backoff that swallows cancellation fails it.
  Not covered: `Date().timeIntervalSince(` stays allowed because only print-only parity probes and
  the opt-in 512 MiB performance budget use it.

- **A test must not rely on an `NSCache` keeping what it put there.** Five render tests drew a solid
  sprite by writing it into `SpriteLoader.imageCache` and then counted or sampled those pixels.
  `NSCache` may drop any entry at any time, under memory pressure or past `countLimit = 64`. On the
  shared CI Mac, train 19 lost the red squares before `BoxView` drew, so the cells showed real
  sprites and `BoxTests.testTheFirstBoxCellSitsInTheFirstColumn` waited out the 60 s ceiling. Why
  tests and review missed it: on an idle Mac the entries survive, so the test passed alone and after
  every suite that runs before it, and main and trains 12–18 were green. Clearing the cache after
  seeding (`removeAllObjects()`) reproduced the exact CI failure. Tests now call
  `pinSprite(_:at:)`, which writes `SpriteLoader.pinnedImages`; the sprite loaders read that before
  the cache, and it is empty in the app. Guard:
  `PinnedSpriteGuardTests.testNoTestSeedsTheEvictableSpriteCache` fails on any `imageCache.setObject`
  under `Tests/`, and `testAPinnedSpriteSurvivesACacheEviction` clears the cache after pinning.

- **Cache-identity tests start from an empty `imageCache`.** `UnownSpriteCacheTests` compares
  `NSImage` objects with `===`. In a ~190-class filtered run it failed (one test, a different
  assertion on different runs) while it passed alone and passed in the same run on main. Filling the
  cache with 64 dummy entries first did not reproduce it, so the cause is open: some earlier suite
  leaves state in the shared `imageCache` that changes what a lookup returns. Clearing the cache in
  `setUp` of `UnownSpriteCacheTests` and `SpriteImageCacheTests` makes the run green; taking the clear
  out again turns it red. A new test that asserts image identity clears the cache in `setUp` too.

## Repo-wide tests outside a leaf's filter

- **Every test that reads `Sources/` or `Tests/`, reflects over a model or sweeps languages is in
  `scripts/invariant-tests.sh`, method by method.** `SwiftUIIsolationTests`, `ScrollerLaneTests`,
  `DesignTokenScanTests`, the `SaveTransferTests` field classification and the `BoxTests` source
  scans first failed on CI. They were listed, but leaves ran only their own filter, and the drift
  check could not see gaps: it worked per file and only on the literal `Sources/PokeTokenBar`.
  It missed `GymTermGuardTests` (builds the path from `"Sources"`), any method dropped from a file
  that still had another listed method (`BoxTests`, `SaveTransferTests` via `Mirror`), and 31
  language sweeps without a matching name. The drift check now works per test method and triggers
  on `"Sources`, `repositoryFile(`, `Mirror(reflecting:`, `AppLanguage.allCases` and
  `enumerator(at:`; a fixture-only match goes in `NOT_INVARIANT` with its reason. Delisting each of
  the five classes above, or `GymTermGuardTests`, fails the drift check; the old check missed three
  of those six. The scan fails loudly if it finds nothing.
- **A new saved field, even a nested one, changes the save fixture.** Train 73 went red on
  `SaveFormatPinTests` when the tower added `boast` inside `TowerProgress`. Only
  `testTheFixtureSetsEveryField` was listed, and it checks top-level fields, so the three tests that
  compare the encoded JSON ran only on CI. The whole class is now listed.

## Rendering tests that read text with OCR

- **No test reads rendered text with OCR.** Vision ranks look-alike glyphs differently on macOS 15 (CI)
  and macOS 26 (developer machines), so every OCR assertion was a coin flip on one of them: main went
  red twice (이번→미번, Dieser→Dleser) after local runs were green. Folding look-alikes (below) only
  moved the failure to the next string. All OCR is gone and `NoOCRInTestsGuardTests` fails on
  `import Vision`, `VNRecognizeTextRequest` or `OCRText` anywhere under `Tests/`. Each former OCR intent
  now has a deterministic check:
  - one line, not wrapped, not truncated: `LayoutMeasure` (SwiftUI's own `sizeThatFits`, so the view
    makes its `ViewThatFits` choice on the machine that runs the test);
  - this label is shown: the localized string source, or the native `NSButton` title/tooltip
    (`NativeControls`) for controls, and sprite colors for which cell is on screen;
  - existing pixel checks stay pixel checks.
  A new check must fail when its defect is injected; a passing run alone does not show that. The OCR
  history below is kept for the failure modes; do not reintroduce `OCRText`.

- **(Superseded) An OCR test must not assert exact text: fold look-alike glyphs, and check layout by geometry or by observation.**
  `ZeroUsageHomeRenderingTests.testRecapLabelKeepsPeriodCostsOnOneLine` failed on CI main with
  `Missing visible Dieser Monat`. The CI log shows one observation, `"Dleser Monat 17.9M $121.30"`,
  so the row did not wrap: Vision read the `i` as `l`. The same suite had already been patched once
  for 이번 read as 미번 and once for 일별 ranked below 일벌. Each patch fixed one string; the next
  confusion (i/l/1/|, o/0, 이/미) failed another run. It passed three times locally because the CI
  runner's Vision model ranks candidates differently from the developer machine's, so a local green
  run says nothing about the CI model.
  Why review missed it: the assertion matched `contains(label)` on the top candidate, which is only
  as reliable as the runner's model, and the diff that added the row passed on the author's machine.
  The suite now compares text through `OCRText.folded` (case, spaces, i/l/1/|/!, o/0, 이/미
  folded), and the "costs stay on one line" check asks whether label and amount sit in the same
  observation (Vision returns one observation per text line), which does not depend on reading
  either word exactly. `OCRTextTests` pins the fold.
  Class sweep: every OCR user now goes through `OCRText` (`ZeroUsageHomeRenderingTests`,
  `BoxTests`, `CollectionReadabilityRenderingTests`, `DexColorRenderingTests`,
  `DexBackNavigationTests`, `FormMetadataNoteRenderingTests`, `SnapshotHistoryRenderingTests`,
  `SessionKeySettingsRenderingTests`). The exact-equality lookups (`SessionKeySettingsRendering`,
  `DexBackNavigation`) compare folded text across the top candidates. A new OCR assertion starts
  from `OCRText` and asks for layout (same observation, bounding boxes), not an exact string.

## CI on a stale base

- **A PR's green CI says nothing about a scanner that landed on `main` after the PR's base.** #89 added
  `RoundedRectangle(cornerRadius: 8)` in `TimeModeViews.swift`. Its CI ran on a base from before #79
  merged, and #79 had added the repo-wide `DesignTokenScanTests`, so the scan never saw the line and
  main went red on merge. Why review missed it: the PR was green and the scanner lived in a PR that
  merged later; nothing re-ran the new global guard against the older branch.
  `merge-pr.sh` no longer requires the PR to be up to date with `main` (rebases restart the stalled
  macOS queue), so this class is closed by the merge queue (`ci-ok`/`bot-ok` run on the merge result),
  not by rebasing. Class sweep: a grep of `Sources/` for numeric `cornerRadius:`, `.system(size:` and
  `Color(red:` outside `Palette.swift` found no other numeric literal.

## CI toolchain older than the local one

- **A test that compiles on this Mac's Xcode can fail to compile on CI's older Xcode.** #101 added
  `EverstoneTests`, a `@MainActor` XCTestCase. Its `tearDown() async throws` ended with
  `try await super.tearDown()`, and Xcode 16.4 on `macos-15` rejected it with "sending value of
  non-Sendable type 'XCTestCase' risks causing data races". The first fix, a sync
  `tearDownWithError()`, also failed there. That override is nonisolated, so reading the class's
  main-actor stored properties is an error. Local Swift 6.4.2 accepted both versions.
  Why it was missed: #101's own macOS jobs were cancelled for lack of runners and never compiled it.
  It joined train #107 on local checks alone, and `ci-ok` passed a run whose macOS jobs came back
  `abandoned`.
  The fix copies `BoxTests`: register cleanup with `addTeardownBlock` inside the helper and
  capture only local `Sendable` values (`URL`, `String`), with no `setUp`/`tearDown` override.
  An `async` override with no `super` call that touches stored properties is also green on CI
  (`BattleEntryTests`, `PartyUploadTests`, `MachineShopTests`).
  A branch whose macOS CI was cancelled or abandoned has not been compiled by CI. Treat it as
  untested until a run where `build-test` actually ran is green.
  Class sweep: the train's added test lines contained no other `setUp`/`tearDown` override.

## Filtered test runs that ran nothing

- **A `swift test --filter` part that matches no test runs nothing, and the run still passes.** In
  train 10 (2026-11-17) leaves passed file names (`PartyUploadTests`, `HeldItemsMoreTests`,
  `CompanionTests`, `BagTests`) as filter parts. None is an XCTest class, so four parts ran 0 tests,
  and one row's filter named `GymSlotTagScreenshotTests`, which another row had deleted. Every run
  said "passed". Why it was missed: the check was a doc line ("each part appears as
  `Test Suite '<Name>' started`") that people had to read the log for, and `swift test` exits 0 when a
  part matches nothing. `scripts/swift-test-filter.py` now wraps every filtered run (invariant-tests.sh,
  ui-shots.sh, the perf script, CI's UI render steps). It matches each top-level `|` part against the
  `Module.Class/method` of every test that started, and exits non-zero naming each part that matched
  none, or when no test ran. A regex part matches the way SwiftPM does (a search); a plain `Class` or
  `Class/method` part must name the class exactly, so `ShopTests` is not met by `MachineShopTests`. CI runs `scripts/tests` in the `scripts-test` job,
  where `test_swift_test_filter.py` drives the wrapper with a fake `swift`. Class sweep: every class
  named in the CI render groups, ui-shots.sh, the perf script and invariant-tests.sh exists in `Tests/`.
  `scripts/tests` had never run in CI either, and its first run found
  `test_release_stops_before_side_effects_when_notes_are_missing` red: release.sh began calling
  `xcode-pin.sh` and the fixture had no stub for it.

## Release paths that skipped the README asset gate

- **v3.0.0 to v3.5.0 shipped with stale README images.** The Shop image still showed an "Uncommon
  Egg", a 1B egg price and the 2.5.6 tab bar; Home showed four text tabs; the Pokédex was a light
  render with the old rarity names; gyms, replays and Exp. Share had no image at all.
  Why: the docs and asset checks (stale-screen warning, "UI feat needs a new asset" hard gate) lived
  inside `release.sh`. Fork releases go `train_release.py` → `fork-release.sh`, a script written for
  fork SemVer that never called them. Why no test caught it: nothing ran either release script's
  doc check. The Swift tests read `fork-release.sh` as text for signing and the asset name, and
  `train_release.py` only dry-runs `fork-release.sh`, which had no gate to fail. Two more holes sat
  in the old check: any changed image in `assets/` cleared every changed screen, and any new file
  under `assets/` (153 trainer sprites) satisfied the hard gate.
  Fix: `scripts/release-asset-gate.py` holds the check and both scripts call it. `fork-release.sh`
  runs it before building, against the previous *release* tag from `gh release view` (train pushes
  the new tag first, so `git describe` would give an empty range), and stops on warnings and on the
  hard gate. `PTB_ASSET_GATE_SKIP="<reason>"` lets a reviewed exception through and appends the
  reason to the published notes. Staleness is per screen (`SCREENS`: UI file → image family, every
  `-ko`/`-ja` variant redrawn), and a new asset counts only as a README image shown in all three
  READMEs. Guards: `scripts/tests/test_release_asset_gate.py` builds a temp repo and drives the gate
  and `fork-release.sh` with stubbed `gh` and build steps; removing the `asset_gate` call or the
  hard-gate branch turns it red. `ScreenMapTests` fails when a `SCREENS` glob or image goes missing.
  `ReadmeScreenshotTests` redraws the popover images offscreen in one run.
  Class sweep: `fork-release.sh` also skips `test-gate.sh` and `release-metadata.py check-notes`,
  which `release.sh` runs before publishing. Train runs CI on the train PR, which covers the tests,
  but nothing checks fork release notes yet.

- **"Every variant's bytes changed" stood in for "redrawn", so a correct redraw of a change that is
  invisible in some language could never pass.** Train 23 localized move names: the en and ja move
  images changed, the ko ones were byte-identical (Korean names were already Korean). A no-visual
  refactor of `GymSection.swift` and the replay label left the gym and replay images identical in every
  language. One `ReadmeScreenshotTests` run at HEAD drew every family, and the gate still warned on five
  UI files, with `PTB_ASSET_GATE_SKIP` as the only way through. Why it stayed hidden: clock text and
  sprite animation frames change bytes on most redraws, so earlier trains cleared the check by noise
  (Home's "Night 10m" → "9m" would have cleared `PopoverView.swift` here). Why no test caught it: the
  gate tests used text blobs as images and only modeled "redrawn" as "changed".
  The gate now also clears a family when `PTB_README_FRESH_DIR` holds a fresh render of HEAD that
  matches every committed PNG variant through `png-diff.py` (pixels where a second render in
  `PTB_README_NOISE_DIR` disagrees count as noise). It prints which path cleared each file. A missing
  render, a missing variant or a real difference still fails. Tests in `test_release_asset_gate.py`
  cover a stale image, an identical render, noise-only differences and no render; each failed once with
  its guard removed. Class sweep: `release.sh` calls the same gate, so it gets the same path. No other
  check compares bytes to decide whether an image is current.

- **One current image family cleared a screen that maps several, so v3.50.0 shipped a pet
  speech-bubble regression past the gate.** `FloatingPetPanel.swift` maps `screenshot-pet-interactions`,
  `floating-pet` and `screenshot-floating-friends`. `stale_screens` stopped at the first family that was
  redrawn or matched the fresh render; `screenshot-floating-friends` has no bubble and matched, so
  `screenshot-pet-interactions` was never compared. The fresh render also came from
  `ReadmeScreenshotTests` alone, while `PetInteractionsBoardTests` draws the pet-interactions image. Why no
  test caught it: every gate test mapped one image family per screen. Fix: a changed screen clears only
  when every mapped family with PNG variants is redrawn or matches the fresh render, and the documented
  render command is `--filter 'ReadmeScreenshotTests|PetInteractionsBoardTests'` (fork-release.sh hint,
  release-workflow.md, ui-shots.sh). Guards: `test_one_matching_family_does_not_clear_a_sibling_family_that_differs`
  failed once with the any-family rule restored; `ScreenMapTests.test_every_drawn_screen_maps_a_png_family`
  keeps a screen from mapping only GIF families, which the gate skips.

- **A feat whose only UI change was access control still demanded a new README image, so v3.61.0 stopped
  at the hard gate.** `missing_new_image` took every `feat` commit that touched `Sources/PokeTokenBar/UI/`
  and never looked at the diff. The feat only turned `private static var deviceName` and `appVersion` in
  `SettingsView.swift` into `static var`; both fresh renders matched every asset. Why no test caught it:
  every feat in `test_release_asset_gate.py` added a real line, so "a feat touches UI" and "a feat changes
  the screen" were never told apart. Fix: a feat commit is skipped when every hunk of its UI diff
  (`git diff -U0 --no-renames`) equals its counterpart once access modifiers before a declaration keyword are
  removed and whitespace is squashed. Whole-line adds and removes, new, deleted and renamed files, a hunk
  that differs only in whitespace, and a `private` inside a string literal still count. Guards: the access-only
  test failed once with the skip removed; six sibling tests (one per case above) pin the cases that must still count.

## README renders that read the wall clock

- **The Home README image changed on every redraw, so the asset gate's fresh-render path could never
  clear `PopoverView.swift`.** `ReadmeScreenshotTests` pinned the companion clock for some images but
  not the usage store or the popover footer. The day/night label read the real minute ("Night 10m" →
  "9m"), the footer drew `Text(updated, style: .relative)`, which ticks on SwiftUI's own clock, and
  today's chart bar used `LocalUsageReader.todayKey()` at render time. GIF sprites also advanced on
  `Task.sleep` and loaded asynchronously, so a sprite could be on another frame or still missing.
  Why no test caught it: no test rendered the same image twice and compared bytes. The gate's
  noise dir hid the drift instead of failing on it.
  Fix: `UsageStore.pinnedNow` (nil in the app) is "now" for today's totals, the streak, the chart and
  the Updated age; the footer prints a static age from it. README shots pass the fixture clock to
  every `CompanionStore`, set `\.animatesSprites` to false (first GIF frame, no bob), and preload each
  shown sprite's PNG and GIF. Guard: `ReadmeScreenshotTests.testHomeShotIgnoresTheWallClock` renders
  Home, waits for a wall-clock second, then compares bytes twice: the same host again (a sprite still
  animating fails) and a fresh render (a wall-clock read fails). It also moves each pinned clock and
  expects the image to change. Unpinning the fixture, making the footer ignore the pin, or dropping
  `\.animatesSprites` turns it red. A day/night label that reads `Date()` is caught only when the
  dial moves a pixel in that second (3 of 5 runs).
  Class sweep: the other README families were redrawn twice and compared byte for byte; all 65 PNGs
  matched. Remaining `Date()` reads in `PopoverView` (limit rows, pace, reset clock) only draw when
  official limits are loaded, which no README shot does.
- **A fixture that builds usage from the 1st of the month to today has a 1-day history on the 1st.** `HomeFitRenderingTests.testHeavyHomeShowsEverythingWithoutScrolling` asserted `currentStreak.days > 1` and failed in train 77's CI run on 2026-12-01. Why no test caught it: every earlier run fell on day 2 or later. The fixture now spans at least 3 days ending today, so the month start no longer decides the streak. Class sweep: `ZeroUsageHomeRenderingTests` also builds from the month start but guards its history assertions with `day > 1`; the other `startOfMonth` readers only pass a scan lower bound. A fixture whose assertion depends on the number of days must not take its length from the day of the month.
- **A stored-friends README render drew Charmander in the evolution strip as the 🥚 placeholder.** The
  shot draws through a scratch `SpriteStore`, and its preload missed the strip's other species (4, 5)
  and the picker entries' GIFs, so those downloaded mid-shot and landed only when the network was fast.
  Why no test caught it: the clock guard covers Home on the warmed shared store, and nothing checked
  that a shot made no downloads. Fix: `preloadHeaderSprites` also warms each species in `lineNodes`
  (still and GIF), and `storedFriends` warms each picker entry's GIF. Guard: `ReadmeScreenshotTests.hosted`
  arms `LateSpriteRequests`, a URLProtocol that fails and lists every sprite request made while a shot is
  on screen, so a missed preload fails every time, whatever the network speed.
  `testStoredFriendsShotPreloadsEverySprite` runs it in CI. The shared store's disk cache can hide a miss
  on a warm machine; the scratch stores are always cold.
  Class sweep: every README shot goes through `hosted`, and only the three stored-friends images
  requested sprites; after the fix all 68 PNGs redrew byte-identical to `assets/` twice. The other
  `PTB_*_SHOT_DIR` tests write PR screenshots, not committed assets, so they stay unguarded.

## README renders that follow the host's screens

- **A README redraw rewrote 10 untouched image families because AppKit controls drew at the connected
  screens' scale.** Train 36 ran `PTB_README_SHOT_DIR=assets swift test --filter ReadmeScreenshotTests`, and
  battle, box-chips, collection-box, collection-pokedex, exp-share, gyms, home, miracle-trade, nature-picker
  and settings (28 PNGs) changed: popup button, toggle, segmented control and button text drew differently.
  Cause: a view with no window on a screen takes its backing scale from
  `+[NSScreen _fallbackBackingScaleFactor]`, which follows the connected screens. On a MacBook docked to
  1080p monitors with the lid closed, it is 1, so AppKit controls (`_NSCoreHostingView<AppKitPopUpButton>`
  and the like) drew their text and bezels at 1x and were upscaled into the 2x README bitmap. With the
  Retina panel on, it is 2. SwiftUI-drawn text and shapes follow the bitmap's own scale and did not change.
  The committed `assets/` were a mix: 68 PNGs drawn docked (1x) and 9 (egg-moves, status-moves,
  pokemon-profile) drawn with the panel on (2x), so every redraw churned one set or the other.
  Reproduced by setting the fallback scale to 1 and then to 2 in one process: pinning 2 reproduced exactly
  the integrator's 28 files, and pinning 1 reproduced the other 9.
  Why no test caught it: the wall-clock sweep redrew every family twice on one desktop and got identical
  bytes. That shows a render is stable, not that it is independent of the desktop. The earlier scale
  guard (`testNoTestRendersAtTheHostScreensScale`) pinned only the bitmap's scale, not the scale controls
  draw at inside it.
  Fix: `OffscreenRender.pinWindowlessBackingScale()` sets the fallback to 2 before `host`, `controller`,
  `windowHosting` and every bitmap, so all renders draw controls at 2x whatever screens are attached. The
  28 PNGs drawn at 1x were redrawn once. Guard: `ReadmeScreenshotTests.testReadmeShotIgnoresTheHostsScreens`
  renders Home on a simulated 1x desktop and on a 2x one, expects the same bytes, and checks that the
  pin is in effect after rendering. Making the pin a no-op fails it (171149 vs 171074 bytes, and
  "left the backing scale of a 1.0x desktop in place"). After the fix, two README runs in a row left
  `git status --porcelain assets/` empty, but that proved less than it claimed: both runs read the same
  live status page (next item).
  Class sweep: every test pixel goes through `OffscreenRender.fixedBitmap`, which now pins first. The 114
  classes that use `OffscreenRender` or `LayoutMeasure` pass with the pin.
  Not covered: the pin uses private AppKit SPI. If the selector disappears, `OffscreenRender` stops the
  run with a precondition failure instead of drawing at the host's scale. Other desktop state still
  reaches renders unpinned and was not varied here: the system accent and highlight colour (checkboxes
  and segmented controls draw in it), Increase Contrast, and Reduce Transparency. Layout-only hosts built
  with `NSHostingController` outside `OffscreenRender` get the pin only after an earlier test in the run
  has gone through `OffscreenRender`.
- **The README Home image gained a "Major outage · Claude Code" row because the test store read the live
  status pages.** Train 37's redraw check left 27 of 28 families byte-identical, but
  `assets/screenshot-home.png` changed. `ReadmeScreenshotTests` built Home's `UsageStore` without a
  `statusProvider`, so `refresh()` fell back to `StatuspageStatusProvider` and fetched status.claude.com and
  status.openai.com. The image showed whatever incident was open that hour.
  Why no test caught it: `testHomeShotIgnoresTheWallClock` and the two-run proof above compare renders made
  in one run, minutes apart. Both renders read the same live page, so they matched. A comparison inside one
  run cannot catch an input that stays constant across the run (live network, the host's screens, the
  system accent colour); only cutting that input off can.
  Fix: `UsageStore.offline(providers:defaults:pinnedNow:)` (in `OfflineUsageSources.swift`) passes a fake for
  every outside source: status (`NoProviderStatus`), every limits provider, session keys, Claude config
  folders, identity, prompts and display sleep. The README stores and nine other screenshot tests use it.
  The render tests that refresh (`HomeFitRenderingTests`, `ZeroUsageHomeRenderingTests`,
  `SecureStorageAccountsScreenshotTests`) now pass the offline limits fakes they were missing.
  Class sweep: 70 `UsageStore(` calls in Tests kept the default status provider. All 70 now pass
  `statusProvider: NoProviderStatus()` or use `.offline`.
  Guards: `LiveStatusGuardTests` (listed in `scripts/invariant-tests.sh`) scans Tests for any `UsageStore(`
  call without `statusProvider:`, skipping comments and strings. `ReadmeScreenshotTests` also fails every
  shared-session request made while Home's store refreshes and asserts there were none. Putting the old
  store back fails both: the scan names `ReadmeScreenshotTests.swift:415`, and the three Home tests report
  `["status.claude.com", "status.openai.com"]`.
  Not covered: the request trap sees only `URLSession.shared`. The limits providers (Cursor, OpenCode Go,
  Grok) build their own sessions, so the README stores rely on the fakes for them. Non-render unit tests
  still build stores that keep one or more default limits providers or session keys (`UsageStoreTests`,
  `AdditionalClaudeAccountsTests`, `UsageRecapTests`, `GrokUsageTests`, `AntigravityRateLimitsProviderTests`
  and a few others); nothing guards those.

## Wallet credit lost when the display sleeps across midnight

- **About 1.8B tokens (about 8%) of real usage since install never reached `usedSinceInstall`.** All
  of it came from five nights when the display was off across midnight (11-09 −0.31B, 11-10 −0.69B,
  11-11 −0.58B, 11-14 −0.14B, 11-15 −0.08B). `UsageStore` stops polling on `screensDidSleep`, but the
  agents keep writing. The first refresh after midnight took the `dateChanged` branch of
  `CompanionStore.update` and credited only the new day's total, so the old day's usage after its last
  refresh was dropped. The `NSCalendarDayChanged` refresh did not help: it already reads the new date,
  or it has no data for today and changes no ledger.
  Why no test caught it: the rollover tests (`testDateRolloverCreditsCurrentDayUsage` and its siblings)
  fed the last refresh of the old day straight into the first refresh of the new one. Nothing happened
  in between, so "credit only today" looked complete. The money depended on an unwritten assumption
  that a refresh always runs just before midnight.
  Fix: a token-mode date change also credits the unseen tail. That is `max(0, final − claimed)` for
  `lastDate` and the full total for any skipped day, read from `UsageStore.dayTotalsByProvider` (the
  rolling 21-day series, so the 1st of a month still sees the last day of the previous month). Only
  providers already in the ledger get a tail, matching the same-day rule that never back-credits a new
  provider. The series only lands in refresh phase 2, and phase 1 carries the previous scan's series,
  so after midnight a non-nil series can still be yesterday's. `dayTotalsByProvider` is nil until a
  phase 2 scan that started today has finished, and the companion holds the date change (no credit, no
  `lastDate` move) until then. Time mode is unchanged. There is no back-fill of the past loss.
  Guards: `MidnightDayTailTests` (tail, ledger-equal control, missing series, new provider, skipped
  day, 1st of the month, hold, time mode) and `UsageStoreDayTotalsTests`, which pauses phase 2 after
  midnight and expects nil while phase 1's carried series is visible. `DayTailReaderTests` checks that a
  scan on a Monday the 1st still reads the previous day and counts today as `fetchDaily` does (all 16
  providers build both from the same entry cache). Dropping the tail, the hold, or
  the scan-day gate turns them red (11 failures).
  Class: a two-phase refresh value read between the phases (see "2단계 갱신에서 파생 상태는…" above),
  here with the carried value looking valid instead of empty. Not covered: if the series is shorter
  than the gap (more than 21 days without a refresh), the days before it are not credited.

## Evolution result form lost
An evolution whose result form depends on how it evolved (item, tower, time of day, gender, nature, size) must set that form at the evolution step: the raised line (completeEvolution), the raised graduate (evolveGraduate) and the bag item path. The form is the PokéAPI variety the party upload sends, so a lost form silently becomes the default variety in the sprite, the types, the dex and the bot's battle data. A `formNotShown`-style flag must never stand in for "form not kept". `EvolutionRulesTests.testEveryStepWhoseResultFormDependsOnHowItEvolvedKeepsThatFormOrIsListedAsNotKept` lists every such step from the PokéAPI fixture as kept (checked per detail) or open with a reason. Fixing a save that lost one needs a record of the path. The tower is reset at evolution, so only the bag record (a spent scroll at 0, the other never owned) can settle it. Case: Urshifu from the Scroll of Waters came out Single Strike (2026-11-23).
- A Box line evolving in the party (`completeStoredEvolution`) is a fourth evolution step, and it never set the form: a stored Rockruff became Lycanroc with Rockruff's form, which is the default Midday variety. It now asks the rule for the form with the line's own context and copies it to the released Pokédex record. **Why the tests missed it:** the result-form sweep checks the rule table, not the call sites, and no form-picking species had a Box test. Guard: `EvolutionFormPickBoxTests` (Box line and raised graduate, each period and dusk).
- A child only one form can grow into (Basculegion from White-Striped Basculin, Sinistcha from the teacup that fits) was planned for every form, and a plan made before the rule existed kept it. `EvolutionRules.admitted` filters growth children, plans, graduate XP and the saved-plan check by `EvolutionRule.fromForms`; a saved plan through a child the form cannot reach is replanned at load. **Why the tests missed it:** no rule had depended on the parent's form before. Guards: `EvolutionFormPickStoreTests.testAWhiteStripedBasculinKeepsItsBasculegionPlanAndOthersAreReplannedToGraduate`, `testAPoltchageistEvolvesOnlyWithItsOwnTeacupIntoTheMatchingSinistcha`. Case: forms audit F6 (2026-12-02).

## Loading tasks on a view that can render nothing
A view whose `.task` loads the data that makes it visible must not be a `Group` with only an `if`. Inside a stack, an empty `Group` adds no view, so the `.task` never runs and the view stays empty forever. Wrap the branch in a `VStack` (it renders even when empty) and put `.task` on it. The battle tower ranking card in the Coworkers tab never loaded, and the Pokédex flavor card never loaded its genus and entry with cries turned off. **Why the tests missed it:** a view that is the hosting root runs its `.task` even when empty, so a test that hosts the card alone passes with the bug. `TowerTests.testTheRankingCardLoadsTheRecordOnceThoughItStartsEmpty` and `SpeciesFlavorLoadTests` host each card inside a `VStack` next to a sibling, as the screens do. Case: tower ranking shot timed out (2026-11-27).

## Form shown as species
A form that is its own PokéAPI variety (FormBattleData) has its own types, base stats and abilities. Every screen and rule that shows or uses them for an individual must go through `store.pokemonDetails(speciesID:form:)` or `store.types(speciesID:form:)`, never the species record. The Pokédex detail page read `pokemonDetailsByID` directly, and the Box type filter and the friend-type evolution check used species types, so a Rapid Strike Urshifu showed and counted as Dark/Fighting. **Why the tests missed it:** the v3.34.5 tests checked the form table and the party upload id, never a screen, and the dex page's only form test used Shaymin Sky, which has no FormBattleData, so the raw read looked intended. `FormDisplayTests` checks every FormBattleData form as a graduated dex entry on each screen, and `FormDisplayScanTests` fails on `pokemonDetailsByID[` under Sources/PokeTokenBar/UI. Moves, height and weight are still per species until details are fetched per variety. Case: Rapid Strike Urshifu showed Dark/Fighting (2026-11-23).

- **Every catalog form with its own `pokemonID` needs a FormBattleData row.** Without one, the battle tab row of that form had no stat line: it uploads the variety id, and the bot fights it with stats the app did not know, so `BattleStatPreview.details` returned nil on purpose. Meanwhile the dex page and Home showed the default form's numbers with the note. Sky Shaymin drew Sky art with no numbers, and 18 other forms did the same (Castform weathers, Deoxys, Wormadam, Rotom appliances, Origin Giratina, Blue-Striped Basculin, Zen Darmanitan, Resolute Keldeo, Pirouette Meloetta). All 19 now carry PokéAPI types, stats and abilities. **Why the tests missed it:** `FormDisplayTests` iterated only forms that already had FormBattleData, and the battle preview test pinned the blank row as intended. `FormDisplayTests` now sweeps every catalog form: default, non-default, form nil; as a graduate on the dex page, Box and battle preview, and as the raised Pokémon. It checks types, stats, ability, the note, and that a default form draws the plain species art. Case: Shaymin reported with no numbers and Sky art (2026-11-26).

## Form-change signature moves
- Hoopa's two varieties learn the same moves but one: Confined has Hyperspace Hole (593), Unbound has Hyperspace Fury (621). A saved move choice is tied to `pokemonID`, so a plain form change dropped the whole choice, and carrying it unchanged would upload a move the bot's `check_moves` rejects for the new variety. `MoveChoice.carried(to:)` is the one place a choice crosses a form change: it swaps the pair in `MoveChoice.formSignatureMoves` and returns nil for any other variety. Every read (`uploaded`, `chosenMoves`, `chooseMove`, `forgetMove`, `RemoteTrain.moves`) goes through it. A new species with per-form signature moves gets a row there, not a branch at a call site.
- The bot learns moves per variety, but callers (Mirror Move, Copycat, Sketch) can hand Fury to any Pokémon. `BreaksGuard.fails` keys `OWN_USER` by move id to the only variety that may use it; a transformed user keeps it, as in the games.
- Guards: `HoopaFormTests` (the swap both ways, other varieties drop the choice), `RemoteTrainTests.testMovesSetInSlackForUnboundHoopaReplaceTheCarriedChoice`, and `bot/tests/test_hoopa_unbound.py` (Fury fails for 720, None and other species; an Unbound upload with Hole fails `check_moves`). Case: Prison Bottle added (2026-12-01).
- Rotom's appliance forms differ from Hoopa: each appliance learns its own move on entering the form (PokéAPI learn method `form-change`), and plain Rotom learns none of them. A `FormMoves` row with `learned: true` adds the new form's move to a choice that never had the old one (a free slot, else the last), swaps it between appliances, and drops it on the way back to plain Rotom. The bot's learnset read `form-change` rows only as reminder-less noise, so an appliance's own move was missing from `/v1/moves` and from its default set. `learnset_from` now lists form-change moves at level 1, flags those that are not also level-up moves with `"form": true`, and sorts them last so the default four keep them (learnset cache `learnset-v4`). **Why the tests missed it:** no form tool reached Rotom's appliances before, and the learnset tests used species with no `form-change` rows. Guards: `FormKeyItemsTests` (append, replace last, swap, drop, machine filter, through the upload) and `bot/tests/test_form_tools_keyitems.py` (order, flag, defaults, a level-up move with a form-change row keeps its level). Case: Rotom Catalog added (2026-12-02).

- The Box form picker was a segmented control with no width check. Rotom's six forms made it 510–666pt wide in a 332pt popover, which pushed the whole Box page off the left edge; the sweep found Kyurem and Calyrex already overflowing in Russian on main. The picker now falls back to a menu (`ViewThatFits`). **Why the tests missed it:** every form tool had two or three forms, and no test measured the controls. `FormKeyItemsTests.testEveryFormToolPickerFitsTheBoxPageInEveryLanguage` measures each form tool's species in every app language (the segmented-only picker fails it). Case: Rotom Catalog shot (2026-12-02).

## Forms gated by the app's clock
Sky Shaymin needs daytime and reverts to Land when frozen. The app's day is `DayPeriod.at(clock())` (even ten-minute blocks), the same clock the time-of-day evolutions read; `FormTool.needsDay` names the one gated form, and `changeForm` returns `.night` before it spends anything, so Slack gets `night` and the Box shows `trainingOnlyByDay`. Going back to Land is never gated. The bot's freeze path (`_leave_sky_forme`) shifts Sky to Land for the rest of the battle, keeps a transformed Shaymin as it is, and fires once. **Why the tests missed it:** `TrainingFixture.now` sits on a night block, so a form test without a clock would pass or fail by accident. Tests that touch a gated form pass `TrainingFixture.day` or `.night` explicitly; `testTheFixtureClocksReadDayAndNight` pins both. Case: Gracidea added (2026-12-02).
- A Sky Shaymin frozen at the end of a tower battle came into the next one as Sky: `Carry` brings the status back, but `_Fighter.enter(carry)` sets it directly and only `_inflict` ran the revert. `_enter_forms` now reverts a fighter that enters frozen, before anyone moves, with a turn-1 `FormShift`. **Why the tests missed it:** the freeze tests inflicted freeze inside one battle and never started a battle from a carry. Guard: `bot/tests/test_sky_shaymin_carried_freeze.py` (carried freeze reverts with Natural Cure and Land stats, no other carried status does, Land Shaymin and a second freeze show no change, the shift comes before the first move); three of its tests were red before the fix.

## Gender art and gender varieties
- A female's still and animated art came from two hand lists that disagreed (Eevee female still, male animation; Basculegion the reverse), and several screens never passed the gender. One set, `PokemonAssets.femaleSpriteIDs`, now holds species with a female file in every still and animated folder. `GenderArtTests` checks it against `data/gender-differences.json`, which `scripts/generate-gender-fixture.py` builds from the PokéAPI sprite repo. `FormDisplayScanTests` fails when a sprite call of an individual drops `female:`.
- Female Meowstic, Indeedee, Basculegion and Oinkologne are their own PokéAPI varieties (10025/10186/10248/10254). They showed and uploaded the male species because gender never reached the pokemon id. `PokemonForm.varietyID(speciesID:form:gender:)` is the one place an individual's pokemon id comes from, and `gender:` is required on `FormBattleData.of`, `pokemonDetails` and `types` so a caller cannot skip it.
- **Why the tests missed it:** the old test pinned each list's membership, so it encoded the bug. Test the invariant (still == animated, list == source data), not the list. Case: female art and stats reported by the user (2026-11-25).

### Trade-only steps decided by PokéAPI's method list
- PokéAPI added a Legends: Arceus use-item way to 12 trade evolutions (Up-Grade, Dubious Disc, Metal Coat, Protector, Electirizer, Magmarizer, Reaper Cloth, Linking Cord). The prune treated a step as trade-only only when every method was a trade, so the steps stayed in raised lines. Their rules have empty paths, which count as open, so growth took them by XP alone. Raised graduates and Box lines never pruned trade steps at all.
- What growth may reach comes from the app's own rule table (`EvolutionRule.isTradeOnly`), never from the shape of an external method list. Raised lines, graduates and the Box all go through the same prune. `TradeOnlyGrowthTests` sweeps every trade-only rule with an extra use-item method added.
- **Why the tests missed it:** tests built pure-trade trees by hand, the evolution-steps fixture was frozen at 2026-11-13 before the drift, and graduate and Box tests used level-up trees only. Case: Porygon2 grew into Porygon-Z with no Dubious Disc (2026-11-26).

## XP past graduation discarded (Rare Candy, usage, Box)
- **Now:** the leftover share left with the Exp. Share. Every party Pokémon already takes the whole of each usage increase, so the XP past a graduation goes to no one, and the candy picker warns with `discardedXP`. The partners are read before the main is credited, so a main that graduates inside an increase is not credited again as a party graduate. Guards: `PartyGrowthTests.testAMainThatGraduatesInsideAnIncreaseIsCreditedOnce`, `BoxGraduationTests.testTheXPPastABoxGraduationGoesToNoOne`, `DittoRevealTests.testDisguisedCandyBatchGivesPartyMembersNothingAtTheReveal`. The entries below describe the removed share.
- Every graduation dropped the XP past the last stage. A candy batch lost up to almost one candy (20M, `discardedXP`). Real usage that graduated the raised line lost the rest of that delta, since the next egg starts at 0. A Box graduation (`graduateStoredLine`) lost the stored line's surplus. The candy path also calls `applyUsage` directly, not `creditUsage`, so Exp. Share holders never got any candy XP either. `applyUsage` and `graduateStoredLine` now pass the leftover through one `shareGraduationLeftover`. It goes in full to the holders, split evenly (remainder to the first in holder order), through the same per-holder credit as the usage share, so each holder's caps and evolution rules apply. It is not halved by `ExpShare.shareDivisor`.
- Credit what `applyUsage` actually overflowed at `graduate()`, never the preview's `discardedXP`. The preview walks the apparent path, so a disguised Ditto, a closed gate or an Everstone can show "graduates" while the real use stops early and keeps the XP in `usedAtStage`. Crediting the preview there mints XP.
- The graduating Pokémon can itself hold a copy (a stored line raised with its copy, or a Box graduate that keeps its copy). It is excluded from its own leftover. Usage that arrives after the graduation still goes to the egg; only the overflow at the graduation is redirected.
- **Why the tests missed it:** `RareCandyStoreTests` pinned `discardedXP` as intended, and the picker showed the loss as a warning, so the waste read as a design. Guards: `CandyLeftoverExpShareTests` (one and two holders with an odd leftover in both orders, no holders, a holder at the token cap, a part that rounds to 0, a non-graduating candy, the graduate not taking its own share, the home line cleared by the next graduation, usage that graduates the line, usage after the graduation), `BoxGraduationTests` (the Box surplus split over the other holders, none without them) and `DittoRevealTests.testDisguisedCandyBatchGivesExpShareHoldersNothingAtTheReveal`. Halving the leftover, moving the remainder, dropping either self-exclusion, the 0 guard, the line reset or either share call, or crediting the preview turns them red.
- The first fix covered only the candy path. A sweep for the same subtraction before `graduate()` found the usage and Box drops. When adding a new graduation path, route its overflow through `shareGraduationLeftover`. Case: user request (2026-11-27).

## Growth off the main slot
- A graduate in a side slot went through the main's evaluator (`openPath`), so a Kubfu there spent the scroll in the bag and a Gligar its Razor Fang. Off the main slot a graduate takes only `pathOpenByItself`, as a stored line does (`evolveGraduateIfReady(raised: false)`). Guards: `PartyGrowthTests.testAGraduateOffTheMainSlotLeavesTheBagItemItsStepWouldSpend`, `testTheSameGraduateSpendsTheItemOnceItIsTheMain`.
- `partyLines` is in memory only and loads after launch. A credit that arrives first must still add to a saved `graduateXP`; only creating a record and evolving need the line. Guard: `testAGraduateBanksItsEvolutionXPBeforeItsLineHasLoaded`.
- A graduate listed for a trade stays in its party slot, and the bot delivers the snapshot from the offer. It keeps banking XP but does not evolve until the lock ends (`isTradeLocked` in `evolveGraduateIfReady`). Guard: `testAGraduateListedForATradeBanksXPButEvolvesOnlyOnceTheTradeIsOver`.
- A resting line that takes a step is reconciled again after the step (`evolveRestingLineIfReady`), or its level stays at the old stage's cap until the next credit. Guard: `testAParkedLineThatTakesTwoStepsInOneIncreaseKeepsItsLevelInStep`.
- **Why the tests missed it:** the party tests used a line whose only gate is XP (Sliggoo's long stage), loaded the line before every credit, and credited one step at a time. When adding a growth path for a non-main Pokémon, test it with an item path, with the line unloaded, with a trade lock and with two steps in one credit.

## Formes a held item gives
- The bot fights Kyogre and Groudon as Primal (Blue/Red Orb), Dialga, Palkia and Giratina as Origin (Adamant Crystal, Lustrous Globe, Griseous Core), Zacian and Zamazenta as Crowned (Rusted Sword/Shield), Necrozma as Ultra (Ultranecrozium Z), and Arceus, Genesect and Silvally in their plate, drive and memory formes. The app drew all of them as the base species with base types, and Origin and Crowned rows had no stat line at all.
- A held item that changes the forme is drawn from the item, the same way a Mega Stone is. `HeldItemForm.of(item, speciesID:)` is the one place: every sprite surface, the Box detail types and the battle tab's lines and types read it. Primal and Ultra take the side's one Mega slot, so a second one in the lineup stays base, as in the bot.
- `data/battle/items.json` stays the source. The app cannot read it at runtime, so `HeldItemFormTests` parses it: a new `primal-orb`, `ultra-burst`, `form-item`, plate, drive or memory row that the app does not map fails the test.
- `MegaStone.missingSpriteIDs` held 10301 (Mega Zygarde) as having no sprite. PokéAPI has had its PNG since, so Zygardite drew the base Zygarde for nothing. A hand list of missing upstream files goes stale silently; the list is gone and Mega Zygarde draws its static PNG (there is still no GIF).
- **Why the tests missed it:** the battle preview test pinned the blank Origin/Crowned row as intended (`startsInOwnForm`), the Zygarde tests pinned the base sprite as intended, and no app test read the bot's forme items. Guards: `HeldItemFormTests` (items.json parity, each item with and without its species, the old Orbs staying base, sprite files for all 38 plate, drive and memory formes, Home and friends, battle types, the one-slot rule) and `BattleStatPreviewTests` (Showdown base stats for every variety forme). Seven faults injected in one run each turned their own test red: the species check, the held types, the slot rule, the Silvally form check in `PokemonForm.resolved`, the animated ids, the Origin/Crowned normal line and `currentHeldForm`. The `heldForm ??` overrides inside the views and the Box detail's held types have no test; the PR shots cover them.
- The first build still drew Silvally as the base Normal sprite under a Fire badge. The sprite-file test called `SpriteStore` directly, but `SpriteView` first passes the form through `PokemonForm.resolved(speciesID:form:)`, which dropped any form outside the catalog. Memory formes now pass through `resolved`, and `testTheSpriteViewKeepsTheMemoryFormeItIsGiven` checks the `SpriteView` path (frame task id and loaded form). A sprite test that skips the view's own form normalization proves nothing about what the view draws.
- The Box battle slot strip and a representative pinned in the dex still drew the base forme. Both now read it from the holder: the strip through `drawnSprite(instanceID:speciesID:form:female:)`, the pinned representative through `heldForm(forSpecies:)` next to `megaSpriteID(forSpecies:)`. The battle tab names the ability a Primal or Ultra forme fights with, as it does for a Mega. Guards: `HeldItemFormTests` (strip, pinned representative with and without its item, Primal/Ultra abilities). The dex page and grid stay species-level, as they are for Megas. Not covered: the Exp. Share slot, the bag's target row, coworker ghosts and the tower row still draw the stored form only. Base Necrozma and base Zygarde were fixed in "Mega Stones read by species, not by holder". Case: forms audit (2026-12-02).

## Battle formes stored as an individual's form
- The form catalog listed every forme with an animated sprite as something an individual keeps. Eggs hatched Zen Darmanitan, Sunshine Cherrim, weather Castform, Pirouette Meloetta, Origin Giratina, typed Arceus, Genesect with a drive and Resolute Keldeo; the dex counted slots for them, and the party upload sent the variety (a hatched Resolute Keldeo was 10024 without Secret Sword). Showdown gives these formes only in battle (`battleOnly`), from a held item (`requiredItem(s)`) or from a move (`requiredMove`).
- `PokemonForm.Entry.Kind` records that per entry. Only `.stored` forms hatch, fill dex slots, show the form picker and survive decoding; the rest stay in the catalog so battle replays, held-item formes and Keldeo's move still draw them (`resolved(speciesID:form:)` keeps them, `storedForm` does not). A save written before drops such a form to the base forme at decode (`resolved(baseID:form:)`), keeping the individual's everything else, and a pinned representative stays pinned on the species. Only Unown's letters feed a completion badge, so no badge is lost.
- **Why the tests missed it:** the catalog tests pinned the counts as intended (`forms(493).count == 18`, `lineForms(554) == [standard, zen]`) and nothing compared the catalog with a source that says what triggers a forme. Guard: `StoredFormCatalogTests` compares every catalog entry with Showdown's classification at a pinned commit, migrates an old save (two Zen Darmanitans and the other formes to base, Sky Shaymin, Heat Rotom and Unown kept, round trip), checks hatch and dex slots, drawing and Keldeo's upload. Case: forms F2 (2026-12-02).

## Move effects that drifted from Showdown
- A move audit against Showdown found effects the bot never ran or ran differently. The fixed ones: Aura Wheel worked from any Pokémon. A transformed user's signature move went by its own species, not the copied one. Sun did not stop freezing. Encore ignored Showdown's `failencore` flag. A called Hold Back did nothing. Stellar Terapagos got the Stellar boost only on Tera Starstorm. Conversion 2 read the foe's last move's base type, not the type it took (Weather Ball, a Stellar move). Losing Neutralizing Gas to a move did not restart the foe's ability. Trace could not copy an ability Gastro Acid or Core Enforcer took away.
- **Why the tests missed it:** each handler had tests, but only for the paths someone thought of, and nothing compared the move table with Showdown's. `bot/tests/test_move_fidelity.py` now reads `data/battle/showdown-moves.json` (Showdown's move table at `SHOWDOWN_COMMIT`). It checks every fieldable move's generic fields and that each special Showdown field has a bot key that can run it. `BY_DESIGN` lists only doubles-only, voluntary-switch and Tera moves. `KNOWN_GAPS` may only shrink, and a stale entry fails.
- The golden replays picked moves from a list derived from the effect keys, so adding one key reshuffled every party. The list is now pinned in `bot/tests/golden/replay-effect-moves.json`. Cover a new handler with a `FOCUS_CASES` entry; do not append to the pinned list.
- Known gaps: the six LGPE partner moves (`KNOWN_GAPS`). Case: move-effects audit (2026-12-02).
- Closed after the audit: Fling did nothing, also when Metronome called it. It now throws the held item with Showdown's per-item power and effect from the generated `data/battle/showdown-fling.json`, and uses the item up even into Protect. It still comes only from a caller: a known Fling would take a default move slot that fails without an item (`move_effects.attacks`). Neutralizing Gas leaving by switch-out, drag-out or faint now restarts the foe's ability, as losing it to a move already did. A restarted Intimidate skips a fainted holder. Role Play and Doodle now copy an ability Gastro Acid or Core Enforcer took away, as Trace does, and judge their `failroleplay`/`noentrain` lists on that base ability.
- **Why the tests missed them:** the gas pins only resolved a move that took the gas away, so the switch and faint paths never ran. The copy pins set the foe's ability directly and never suppressed it first. Fling was marked inert, so the Metronome pin listed it as expected to do nothing. Each fix now has a seeded Showdown repro behind its pins, and Fling has recorder scenarios (`bot/tests/showdown/fling-*.json`).

## Mega Stones read by species, not by holder
- The bot and the app keyed each Mega Stone, Primal orb and Ultranecrozium Z by the species (`args.species`) and gave one form. Showdown keys `megaStone` by the holder's forme. Female Meowstic (10025) Mega Evolved into the male Mega (10314) instead of 10326. Tatsugiri Droopy/Stretchy and Original Magearna became the default forme's Mega. Base Necrozma Ultra Burst, and base Zygarde Mega Evolved with Zygardite. Showdown only lets Dusk Mane/Dawn Wings Ultra Burst, and only lets Zygarde-Complete Mega Evolve. Floettite on base Floette was the same bug (Showdown: Eternal Flower only).
- `items.json` `args.holders` (holder `/pokemon` id → form id, Showdown's shape) is now the one source. Without it a stone stays `{species: form}`. The bot reads it in `mega_stones.HOLDERS`. The app mirrors it in `MegaStone.varietyHolders` and `HeldItemForm.ultraBurstHolderIDs`, and a test parses the JSON for parity. A Power Construct Zygarde turns Complete at the end of a turn and Mega Evolves on the next one, as in Showdown (`MegaForm.mega` on the lasting form). Knock Off still cannot take a stone from another forme of its species (`mega_stones.bound`).
- The sweep also found the NPC bosses that broke the rule: Kalos hidden (Floettite on 670, Zygardite on 718) and Alola (Z on 800). They now field Eternal Flower Floette, Power Construct Zygarde and Dawn Wings Necrozma. The app's shop and Box name the forme that Zygardite, Floettite and Ultranecrozium Z need. Floettite still does nothing in the app. The Zygarde Cube and the N-Solarizer/N-Lunarizer now reach the Power Construct and fused formes, so Zygardite and Ultranecrozium Z work, and their caption turns orange only on a forme that cannot use them.
- PokéAPI gives the Power Construct varieties (10220/10221 forms) the same names as plain 10%/50% Zygarde, so the picker listed two identical rows. `PokemonForm.label` adds the ability name to those two. Until names load it shows the plain identifier, not the identifier plus the suffix: the longer fallback wrapped and grew the Box header, which `FormDisplayTests` caught.
- A fused Necrozma needs its partner in the Box (`FormTool.partner`, `TrainingResult.noPartner`, Slack `not_ready`). Releasing Solgaleo or Lunala later does not undo a fusion, and the bot's form hints leave out a fusion whose partner is missing. The app checks again when it applies a Slack request. Guards: `FormKeyItemsBatch3Tests` and `bot/tests/test_form_tools_batch3.py`. Case: forms F6 batch 3 (2026-12-02).
- **Why the tests missed it:** every Mega test built the species id, never a variety, and the items table had no field to compare with Showdown. Guards: `bot/tests/test_variety_megas.py` (the Showdown holder table, all other stones species-only, each variety with and without its stone, Ultra only for 10155/10156 including NPC item checks, Zygarde's Mega only after Power Construct and the turn after it, Knock Off) and the app's `MegaStoneTests`/`HeldItemFormTests`/`BattleStatPreviewTests`. Not modelled: varieties the app catalog has no form for (Tatsugiri, Magearna, Floette formes). PokéAPI lists no ability for six Z-A Megas, Mega Zygarde included, so the bot keeps the pre-Mega ability. Case: forms audit F4 (2026-12-02).

## Megas whose ability PokéAPI does not list
- PokéAPI lists no ability for Mega Zygarde, Heatran, Darkrai, Magearna, Zeraora and Tatsugiri. The bot then kept the holder's pre-Mega ability, so Mega Zygarde fought with Power Construct, Mega Heatran could keep Flame Body and Mega Tatsugiri Storm Drain. Showdown sets `abilities[0]` on Mega Evolution. The app showed no ability for the six.
- The bot now falls back to Showdown's `abilities[0]` (`pokeapi._MEGA_ABILITIES`, cache key `mega-v3` so every Mega is fetched again after a redeploy). The app rows name the same abilities. The bot has no Commander (`abilities.NAMES`), so Mega Tatsugiri fights with no ability, as Commander does nothing in a single battle.
- **Why the tests missed it:** the fallback test only checked that missing data keeps the base ability, which was the defect itself, and nothing compared Mega abilities with Showdown. Guards: `bot/tests/test_mega.py::test_a_mega_pokeapi_lists_no_ability_for_takes_showdowns_first_one` and `MegaStoneTests.testEveryMegaNamesTheAbilityShowdownGivesIt`.

## Species-keyed rules applied to a regional variety
- A plain Mega Stone was matched by species alone, so Galarian Slowbro holding Slowbronite would turn into Mega Slowbro. Showdown allows a stone only when `megaEvolves` names the exact species forme. A stone outside `MegaStone.varietyHolders` now fits only when the holder uploads no variety id (`pokemonID == nil`), and the Box passes the holder's variety. **Why the tests missed it:** no variety of a Mega species existed before the regional formes. Guards: `MegaStoneTests.testStonesOutsideVarietyHoldersFitOnlyTheSpeciesItself`, `RegionalFormTests.testARegionalVarietyCannotUseItsSpeciesMegaStone`.
- The female folder was used for any form of a species with female art, so a female Alolan Raticate would have drawn the Kantonian female sprite. Female art now applies to a form only when that variety has every female file (`PokemonAssets.hasFemaleSprite(speciesID:form:)`, only Hisuian Sneasel among the formes). Guard: `GenderArtTests.testAFemaleOfAnotherFormIsDrawnFromTheFemaleFolderOnlyWhereItsVarietyHasEveryFemaleFile` (checked against `data/gender-differences.json`).
- The parent-form gate lived on `EvolutionRule`, so a child with no app rule (Perrserker, Persian, Clodsire) could not be gated, and the line preview and the final-stage check listed children with no gate at all: a Kantonian Farfetch'd showed Sirfetch'd as its next stage. `EvolutionRules.fromForms` is keyed by the child, and every place that lists next stages goes through `EvolutionRules.admitted`. **Why the tests missed it:** Basculegion was the only gated child, and its tests checked the plan, never the line display. Guards: `RegionalEvolutionGateTests`, which pins every form-restricted step against the PokéAPI fixture (`required_pokemon_form`), the four steps PokéAPI leaves open but the games close (Persian, Quagsire, Weavile, Cofagrigus), the line display and a saved plan. Case: regional formes (2026-12-02).
- `fromForms` gates a whole step, but on six steps PokéAPI opens every forme and gives each one its own way in. A Galarian Slowpoke levelled into Galarian Slowbro and took Galarian Slowking by a King's Rock trade, a Kantonian Slowpoke could use the Galarica Cuff and Wreath, a Kantonian Vulpix took the Ice Stone, an Alolan one the Fire Stone, and Kantonian Sandshrew, Voltorb and Darumaka took their regional stones. `EvolutionRules.wayForms` names the one parent forme for each way (growth, trade, one bag item), keyed by the child, and growth options, plan repair, the stone check, trade evolution, the trade cards, the Linking Cord hint and the held-item spend all go through `admits(_:parentID:form:via:)`. Stones still grow by XP for every forme; only the stone shortcut is gated. A Galarian using the Wreath keeps its King's Rock. **Why the tests missed it:** the fixture test compared step-level `required_pokemon_form` only, and hand-built Slowpoke trees had no forme. Guards: `RegionalWayGateRuleTests` derives every forme-split step from the fixture and pins it to `wayForms`, and `RegionalWayGateStoreTests` runs each way with and without its trigger (Linking Cord included) and pins the uploaded variety ids. Each guard was broken once by hand and a test failed. Case: Galarica items (2026-12-02).
- The Box evolution cards still drew the species rule, so a Kantonian Slowpoke was told to use the Galarica Wreath, a Galarian Slowking listed the King's Rock trade, and nothing told a Galarian Slowpoke it needs a Galarica item before graduating. Cards for an individual now go through `EvolutionRule.shown(to:)` and `EvolutionRules.itemSteps`, both read from `wayForms`. **Why the tests missed it:** the gate tests checked what evolves, never what the card says. Guard: `RegionalWayGateStoreTests.testTheBoxCardsShowOnlyTheWaysEachSlowpokeFormeTakes`.

## Alignment guides inside a conditional overlay
SwiftUI drops an `.alignmentGuide` set on a view inside an `if` that is the direct content of `.overlay` or `.overlayPreferenceValue`. Put the `if` inside a container and the guide on the container: `HungFromTop` (`UI/Design/Bubble.swift`) does this for every bubble hung over a sprite. The floating pet's speech bubble ("Your agent needs you", limit alerts) sat over the pet instead of 8pt above it from v3.50.0: the layout presets (c6985bd1) moved the solo pet from a `VStack` onto the friends row's `overlay { if let bubble { … .alignmentGuide } }`. That row (4371a8e2, v2.5.7-yp20) has the shape a probe showed SwiftUI drops the guide from, so a pet shown with friends likely had the bubble over it earlier; that older case was not rendered. The emote bubble (`CrowdMember`, since 6e899b2c, v3.25.0) had the same shape, so `CrowdBubble.topOffset` never moved an emote down to a short sprite's visible top. **Why the tests missed it:** `StrokeHeartBubbleTests` pinned the pure `topOffset` math, never the laid-out frame, and no test read where a bubble lands. The asset gate let it through because it clears a screen when any one of its image families is current: `screenshot-floating-friends` (no speech bubble) matched a fresh render while `screenshot-pet-interactions` was stale. Guard: `PetBubblePlacementTests` reads the speech, emote and sprite frames from `PetStageMarks` on the production `FloatingPetView` (solo and every preset) and `crowdMember` (a sprite whose visible top is 40pt down); putting each guide back inside its `if` fails all three. Case: pet-interactions README shot drifted (2026-12-14).

## Egg previews that roll again on pick
What a card shows before an egg exists is what hatches: species and form are decided when the card is drawn, and the egg stores them. A scout card drew each candidate in its default form (`DexSpecies.form` nil), and `pickScout` then rolled `rollLineForm` for the egg, so a Kanto Vulpix card hatched an Alolan Vulpix about one pick in four (Rattata, Sandshrew, Diglett, Meowth and every other line with hatch forms did the same). The form is now rolled with the draw, kept in `CompanionState.scoutDrawForms`, drawn on the card with its own name and types, and handed to the egg; a fixed-species egg never leaves `pendingForm` nil, because nil means "roll at hatch". Shiny, gender and nature are still decided at hatch and are not shown on any card. **Why the tests missed it:** `ScoutTests` checked only `pendingHatchID`, and its provider species had no hatch forms, so the form branch never ran. Guard: `ScoutFormTests.testEveryCandidateHatchesInTheFormItsCardShows` (regional Kanto lines, fails with the pick-time roll). Case: user report "보이는 포켓몬이랑 실제 얻는 포켓몬이랑 다름" (2026-12-18).

**Class sweep: previews that guess instead of reading the decision** (2026-12-18). The rule: a preview reads the stored decision or calls the same function the action calls. It never rebuilds the answer in the view. Results for the 8 sites:
- Trade arrival banner: it drew `SpriteView` without `form:` and without the cord path's gender. An Alolan Graveler drew as Kanto, and a female cord Steelix drew as male. `TradeArrival` is now built from the arrived `DexEntry` and gives the banner `sprite` (species, form, shiny, female). Guard: `TradeArrivalSpriteTests`.
- Hidden-boss prize sheet: the sheet listed the static `HiddenBossPrize.itemKeys`, but `grantPrize` skips an owned single-copy item. The Stellar Crystal is sold in the shop, so the Paldea sheet showed a crystal that was never paid. `applyGymReward` now returns the reward as paid, and `GymService` stores that in `last`. Guards: `HiddenBossPrizeTests.testTheResultSheetListsOnlyThePrizeItemsPaid` and `GymServiceTests.testTheResultKeepsTheRewardAsTheStorePaidIt`.
- Gym TM preview racing `grantTM`: not reachable. `GymService` is `@MainActor`, and `finish()` computes the reward and applies it with no suspension point between. `GymRewards.reward` is the only caller of `gymTM`/`finaleTM`, and the sheet reads the stored record.
- Rare Candy plan: `planRareCandyUse` summed stage costs and ignored the Everstone and closed gates. The Bag said "evolves" for a held Everstone or a Meltan short of candies, and the candy only progressed. `applyUsage` and the plan now share one per-stage decision, `growthBoundary`. The plan also counts the batch's own candies toward the candy gate. The Ditto disguise stays hidden on purpose. Guards: `RareCandyStoreTests.testThePreviewKeepsAnEverstoneHolderFromEvolving` and `testThePreviewWaitsForAClosedGateAndCountsTheBatchTowardsIt`.
- Evolution card's next step (`plannable().first` against the rng pick): not reachable. Every plan writer leaves the plan complete down to a growth leaf (hatch, Ditto reveal, replan, `normalizedEvolutionState`). The only short plan, from `TradeStepRepair`, ends at a trade-only child with no two growth siblings. The resolver is shared anyway: `previewStep` serves `pendingEvolutionGate`, `storedLineGate` and the candy plan, and `lineStep` uses the same planned-child and time/selector resolution. The one latent gap is a Box line from a pre-plan or hand-edited save, which `sanitizedMon` does not replan.
- Home evolution line for picked-form species (745, 849, 892): the next node drew the child in the parent's form, which the child resolves to its default. A modest Toxel showed Amped, a night Rockruff showed Midday, an Own Tempo Rockruff showed Midday instead of Dusk, and a Kubfu that chose the Tower of Waters showed Single Strike. `EvoLineItem.form` now carries `nextStepForm`, which calls the same `evolvedForm` that `completeEvolution` uses. Lycanroc's form still follows the clock at the moment it evolves. Guard: `EvolutionFormPickStoreTests.testTheHomeLineDrawsTheNextFormTheEvolutionGives`.
- Celebration cry: it played `currentSpeciesID` when the view caught up. One candy can evolve and then graduate, and then the live species is the next main or nil. `fireCelebration` now keeps `celebrated` (species and form) at fire time. Guard: `RareCandyStoreTests.testTheCelebrationCryIsTheEvolvedSpeciesEvenWhenItGraduatesAtOnce`.

**Why the tests missed them:** each test checked the action's result (granted item, evolved species, hatched form) and never read what the preview showed for the same state.

## Fixtures that look like secrets

A test fixture shaped like a credential makes outside scanners report a leak, even when the value is fake. GitGuardian flagged a fake YPoke token held in a `secret` constant in `ControlSettingsTests`; train 107 only silenced CI's own gitleaks with an allowlist line, so every scanner without our config still alerted. Gitleaks' `generic-api-key` rule fires on a name containing `secret`, `token`, `key` or `credential` next to a long literal. A second hit was an assertion on a parsed credential's rate-limit tier in `PokeTokenBarTests`. Fixtures are now named `fixtureValue` or read through a neutral local, and `.gitleaks.toml` has no allowlist.

**Why review missed it:** the literal was obviously fake to a reader, and CI's gitleaks job used our config, so it never ran with the rules outsiders use. The allowlist then hid the same signal from us. Sweep: `gitleaks dir` with stock rules over each of `Tests`, `Sources` and `bot` finds nothing else (`"accessToken":"tok"` is too short to match). Guard: `scripts/invariant-tests.sh` runs gitleaks with a temp stock config over those folders (skipped when gitleaks is not installed).
