# Contributing to PokeTokenBar

**English** · [한국어](CONTRIBUTING.ko.md) · [日本語](CONTRIBUTING.ja.md)

Thanks for your interest in contributing! PokeTokenBar is a small, non-commercial
fan project, and contributions of all sizes are welcome — bug reports, fixes,
new usage providers, translations, and documentation.

Please read the short sections below before opening a pull request.

## Prerequisites

- **macOS 14 (Sonoma) or newer**
- **Swift 6 toolchain** (Xcode 16 or newer) — required by `Package.swift`
  (`swift-tools-version: 6.0`)

## Build & test

The project is a Swift Package. From the repository root:

```bash
swift build             # compile the app target
./scripts/test-gate.sh   # run all tests and enforce logic-core coverage
```

CI runs these same commands on every pull request. The test gate runs
`swift test --enable-code-coverage` and requires at least 75% logic-core line
coverage by default. The full suite and the coverage gate are CI's job: before submitting a PR, run
`swift build`, `./scripts/invariant-tests.sh` and `swift test --filter <TestCase>` for the tests of what
you changed (below). Running `./scripts/test-gate.sh` yourself is optional.

A focused filter does not run the repo-wide tests: the ones that read every Swift source (every
SwiftUI `View` is `@MainActor`, no Hangul literals in UI code, every scroll view reserves the
scroller lane, ...) or sweep every language. Adding a view, a string or a provider can fail one of
them from a suite that looks unrelated. Run them together with your own filter before every push:

```bash
./scripts/invariant-tests.sh                        # the repo-wide tests, one filtered run
./scripts/swift-test-filter.py --filter <TestCase>  # the tests for what you changed
```

Run every filtered test through `./scripts/swift-test-filter.py` (it takes `swift test`'s arguments):
a `--filter` part that names a file or a deleted class runs nothing and `swift test` still passes,
so the wrapper fails when any part matched no test that ran.

The script lists the classes and methods it runs. A test method named `...InEveryLanguage`,
`...EveryLanguage` or `...AllLanguages` joins it automatically, and the script fails if a test method
reads `Sources/` or `Tests/`, reflects over a model or sweeps `AppLanguage.allCases` without being
listed, so add new scanners and sweeps there.

Tests wait for the condition they assert (`waitUntil`, `OffscreenRender.settle`), never for a
duration: `OffscreenRenderGuardTests` fails on `Task.sleep`, `settle(for:)` and the like outside
`OffscreenRender.swift`.

Maintainer branches ride a train: each change lands on a local branch, and one integrator opens one
PR with one CI run. That run and every push to `main` use the maintainer's self-hosted Mac (labels
`self-hosted`, `macOS`, `ptb`) with the Xcode major in `.xcode-version`. The CI job waits for the
local build slot, so it never builds at the same time as a local `build-slot.sh` build. Each heavy CI
step (build, test gate, the two UI render steps) also runs through `scripts/ci-heavy.sh`: it takes
one of the Mac-wide heavy slots at `nice 10`, so CI shares the machine with local builds and with
other repos' heavy runs instead of competing with them. Without the heavy-slot script it runs the
step directly.

External contributors open normal PRs from forks. Their CI runs only after a maintainer approves it,
on a GitHub-hosted image with the same Xcode major. Before approving, read the PR's
`.github/workflows` diff: a workflow change could otherwise target the self-hosted runner.
`WorkflowInvariantTests` allows only the guarded `runs-on`.

## Contribution workflow

1. Create a feature branch off `main` (fork the repo if you don't have write
   access).
2. Make your change with tests. Keep the change focused.
3. Open a pull request against `main`.
4. Once CI passes and the change is reviewed, it is merged via **squash merge**.

### Language: English first

This repository uses **English as its first language** for collaboration
artifacts:

- **Pull request titles and bodies must be in English.**
- **Commit messages should be in English.**

Because the repository squash-merges, the PR title becomes the commit subject on
`main`, so English PRs keep the public history consistent.

### Commit & PR conventions

- Use [Conventional Commits](https://www.conventionalcommits.org/) style:
  `feat:`, `fix:`, `docs:`, `chore:`, `refactor:`, `test:`, etc.
- Use an English PR title such as `fix(home): retain idle usage history` and fill
  out every applicable section and checklist in the pull request template.
- **Every visible UI change** requires embedded images in `UI changes`, including
  changes caused outside `Sources/PokeTokenBar/UI/`. Actual screenshots, local
  renders of the production UI, and clearly labeled illustrations are accepted.
  Label sample-data renders explicitly. Existing screens need before/after
  images; a new screen needs its image and an explanation that no previous screen
  exists. Text alone is insufficient. If images are missing, coding agents
  generate and attach them as part of the authorized PR work. Try suitable
  generation and attachment alternatives; keep publication pending only if a
  concrete failure still prevents completion. Canonical `assets/` screenshots
  are regenerated at release, not per PR.
- Coding agents use the shared `prepare-pr` skill in `.agents/skills/prepare-pr/`;
  `.claude/skills/prepare-pr` points to the same skill for Claude Code. Before
  publishing, run its local check with the chosen base ref and PR body file:
  `python3 scripts/check-pr.py --base origin/main --title 'docs: clarify PR requirements' --body-file /tmp/pr-body.md`.
  Add `--ui-changes` when visible behavior changes outside the UI directory.

## Code conventions

The app is provider-agnostic by design. When extending it, follow these rules
(they are also enforced by tests):

- **Adding a usage source** (a new AI CLI) = implement the `UsageProvider`
  protocol (`Sources/PokeTokenBar/Core/UsageProvider.swift`) in one new type and
  register it in the default `providers:` array of `UsageStore.init`
  (`Sources/PokeTokenBar/Core/UsageStore.swift`). These are the core entry points,
  not a two-file limit. Depending on the source, also add or update its reader,
  shared cache integration, custom scan roots, and tests. Follow the
  [provider extension guide](docs/reference/provider-extension.md) and the
  [provider contribution checklist](https://github.com/chattymin/PokeTokenBar/issues/115).
- **Generic behavior must aggregate across all providers** (today/week/month
  totals, burn tier, companion rhythm). Do not attach a generic calculation to a
  single provider, and do not add `providerID == "..."` literal branches on
  generic paths. Provider-specific behavior (e.g. official limits) is the only
  thing that may branch on `providerID`.
- **Adding a version manager / install path** = add it to
  `BinaryLocator.commonToolDirectories()` — the single source that discovery and
  child-process `PATH` both share.
- **Adding an append-only SQLite usage store** (rowid/`id` high-water, like Cursor
  or Copilot) = call `LocalAdditionalUsageReader.scanIncrementalStores` with the
  format-specific URL / `MAX` SQL / row query / parse. Do not copy the watermark
  loop.

## Legal / intellectual property

PokeTokenBar is an **unofficial, non-commercial fan project** and is not
affiliated with Nintendo, Game Freak, Creatures Inc., or The Pokémon Company
(see the disclaimer in the [README](README.md#license--disclaimer)). To keep the
project safe to maintain and distribute, contributions **must** follow these
rules:

- **Do not commit or bundle any Pokémon (or other third-party) copyrighted
  assets** — sprites, artwork, audio, fonts, or bulk name/data files. Pokémon
  species data and sprites are fetched **at runtime** from the public
  [PokéAPI](https://pokeapi.co) and cached locally on the user's device; keep it
  that way.
- **Do not add features intended for commercial use**, or features that
  redistribute or export copyrighted assets.
- **Do not commit secrets, credentials, or references to private/internal
  tooling.** Keep everything in the repository generic and public-safe.
- By submitting a contribution, you confirm it is your **own original work** and
  agree that it is licensed under this project's [MIT License](LICENSE). The MIT
  license covers this project's source code only — it does not grant any rights
  to third-party trademarks, artwork, or data.

## Reporting bugs & requesting features

Please use the issue templates. For bugs, include your macOS version, the app
version, which AI CLI(s) you use, and steps to reproduce.

If you are a rights holder with a concern about this project, please open an
issue or contact the maintainer, and we will respond promptly.
