# Dictation Keys, Switch and Shared Vocabulary Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Same dictation keys everywhere (hold Right Option/Right Alt, Caps+Space), a Mac switch between Apple dictation and Superwhisper, and one vocabulary synced into Superwhisper (all machines) and Voxtype (Omarchy) — Part 2 of the spec.

**Architecture:** Mac: a Hammerspoon module `dictation.lua` owns Caps+Space (through `window_keys.addKey`) and Right Option (its own `flagsChanged` tap with a 0.3 s held-alone rule) and drives the chosen backend; the choice lives in a state file written by `dictation-switch` (chezmoi, both platforms; on Omarchy it wraps the existing dictation guide's `switch.sh`). Vocabulary: a private, cross-platform guide `~/guides/dictation` with a CSV in Superwhisper's own export format and `vocab.sh`; `chezmoi apply` runs its `pull`. Omarchy's Caps+Space joins the `desktop-keys` guide block.

**Tech Stack:** Hammerspoon Lua, bash (3.2 on the Mac), jq, chezmoi templates, Superwhisper CLIs (Linux 1.3.1 service CLI; Mac CLI 0.2.0), Voxtype TOML.

**Spec:** `docs/superpowers/specs/2026-11-28-unified-desktop-design.md` (Part 2; "Decisions after review").

## Global Constraints

- Keys: Omarchy hold Right Alt (unchanged) + Caps+Space (new) + Alt+Space (stays); Mac hold Right Option (new, after **0.3 s held alone**) + Caps+Space (new). Option+Space stays with Gemini/ChatGPT.
- Right Option + any key within 0.3 s types as today: nothing records, nothing flashes. Omarchy's Right Alt behaviour is not changed.
- Apple dictation gets no vocabulary (accepted gap). Pronunciations sync to Linux Superwhisper only; Mac gets terms and replacements.
- Deliberate removals spread through a `removed.csv`; `pull` never deletes an entry that is not listed there; entries only one machine has are kept and reported.
- Mac facts (mbp-work, verified 2026-11-28): Superwhisper app `/Applications/superwhisper.app` (`com.superduper.superwhisper`, cask `superwhisper` 3.2.2), URL scheme `superwhisper://`; CLI 0.2.0 at `~/.local/bin/superwhisper` (installed by `curl -fsSL https://superwhisper.com/install-cli.sh | SUPERWHISPER_BINDIR=$HOME/.local/bin bash`) with `record` (toggle), `start`, `stop`, `vocab list|add|remove`; settings `~/Documents/superwhisper/settings/settings.json` exists only after the app's first launch.
- Linux facts (works): CSV header `word,replacement,pronunciation`; `word` = heard / term, `replacement` = written text (JSON `{"id","original","with"}`); CLI `superwhisper vocab add|remove TERM`, `replace FROM TO`, `remove-replacement FROM`, `pronounce TERM SOUNDS_LIKE`, `remove-pronunciation TERM`, `export CSV`; Voxtype replacements are the TOML table `[text.replacements]` in `~/.config/voxtype/config.toml` (not settable through `voxtype config set`), service `voxtype.service` (user), restart to apply.
- Apple dictation keys: macOS settings are NOT changed by this plan (AGENTS.md 3.5 needs an on-screen test first): the apply only reports them read-only.
- Every script prints each changing command as `+ <command>` and takes `--dry-run`; bash 3.2 on Macs; GNU-first fallbacks.
- Cheatsheet in the same commit; `tests/host-profiles.sh` ends `N passed, 0 failed` (baseline 1051). Commits conventional, no trailers, no push. Vocabulary words never in the public repo.

## Review Focus

1. Right Option tapped alone briefly (< 0.3 s) must do nothing; held then released must start then stop exactly once each.
2. Right Option used with a key (accent typing) must pass the key through unchanged and never start recording.
3. Superwhisper not installed / CLI missing / not yet launched on a Mac: keys alert instead of erroring; `vocab.sh pull` reports and exits 0.
4. A word present on one machine but not in the shared file must survive `pull` (reported), and a word in `removed.csv` must be deleted everywhere.
5. Voxtype config already containing its own `[text.replacements]` table: `pull` must not create a duplicate table (TOML error); it reports instead.

---

### Task 1: Hammerspoon dictation module

**Files:**
- Create: `dot_hammerspoon/dictation.lua`
- Modify: `dot_hammerspoon/init.lua` (load after capture_keys, inside `pcall`, alert on failure)
- Test: `tests/host-profiles.sh`

**Interfaces:**
- Consumes: `require("window_keys").addKey("space", false, fn)`.
- Produces: state file `~/.local/state/dictation/backend` containing `apple` or `superwhisper` (missing → `superwhisper` when `/Applications/superwhisper.app` exists, else `apple`); URL event `hammerspoon://dictation-changed` re-reads it and refreshes the menu bar.
- Produces (pure, testable without `hs`): `M.rightOption(kind, now)` where `kind` ∈ `"down"`, `"up"`, `"key"` (any other key down while Right Option is held), `"tick"` (timer check); returns `"start"`, `"stop"` or `nil`. Rules: `down` arms at `now`; `tick` with ≥ 0.3 s armed and no key → `"start"` once; `key` before start disarms (nothing recorded); `up` after start → `"stop"`; `up` before start → `nil`.
- Produces (pure): `M.commands(backend, op, hasCli)` → list of argv tables for `op` ∈ `toggle|start|stop`: superwhisper with CLI → `{ HOME.."/.local/bin/superwhisper", op_cli }` where op_cli is `record|start|stop`; superwhisper without CLI → toggle `{ "/usr/bin/open", "-g", "superwhisper://record" }`, start/stop the same toggle link; apple → `{ "menu" }` (handled by `M.appleDictation(op)`: the frontmost app's Edit menu item `Start Dictation…` / `Stop Dictation`, falling back to an alert `Apple dictation: press Control twice`).
- Menu bar: one `hs.menubar` item titled `🎙 SW` or `🎙 Apple`; its menu lists both backends with a check mark and runs `~/.local/bin/dictation-switch <backend>`.
- Right Option = key code 61 via a `flagsChanged` + `keyDown` eventtap; the tap never consumes events (typing must pass through).

- [ ] **Step 1: Write failing tests:** `luac -p`; `rightOption` sequences (each a `check` like the `caps()` helper): `down@0 tick@0.1 up@0.2` → `- - -`; `down@0 tick@0.35 up@1` → `- start stop`; `down@0 key@0.1 tick@0.5 up@0.6` → `- - - -`; `down@0 tick@0.35 tick@0.5 up@0.6` → `- start - stop`; `commands` for the three backends/ops; init.lua loads dictation after capture_keys in a `pcall`; darwin manages `.hammerspoon/dictation.lua`, Omarchy/Ubuntu do not.
- [ ] **Step 2: Run** — FAIL. **Step 3: Implement.** **Step 4: Run** — PASS.
- [ ] **Step 5: Commit** `feat(hammerspoon): dictation keys (hold Right Option, Caps+Space) and backend switch`

### Task 2: dictation-switch, install, checks and docs

**Files:**
- Create: `dot_local/bin/executable_dictation-switch.tmpl`
- Modify: `.chezmoidata/packages.toml` (cask `superwhisper`; `cask_apps` `superwhisper = "superwhisper.app"`), `docs/INTEL_MACS.md` (Superwhisper app + CLI by hand), `run_after_99_assert_requirements.sh.tmpl`, `docs/CHEATSHEET.md` (new "### Dictation (macOS and Omarchy)" after "Captures"), `docs/NEW_MACHINE.md`
- Test: `tests/host-profiles.sh`

**Interfaces:**
- Produces: `dictation-switch [apple|superwhisper|voxtype] [--dry-run]`; no argument prints the current backend. macOS: accepts `apple|superwhisper`, writes the state file atomically (`mkdir -p`, `mktemp`, `mv`), then `open -g hammerspoon://dictation-changed`. Omarchy: accepts `voxtype|superwhisper`, runs `~/guides/omarchy/dictation/switch.sh <backend>` (missing → message + exit 1); no argument runs `switch.sh` with no argument. Other values exit 2 with usage. Prints `+ <command>` lines.
- Requirement check (darwin, read-only, notes + todos): Superwhisper app installed but CLI `~/.local/bin/superwhisper` missing → todo with the install command (Global Constraints); app installed but settings file missing → todo "open Superwhisper once (permissions); in its settings clear its own keyboard shortcuts — Hammerspoon drives it (Option+Space belongs to Gemini/ChatGPT)"; Apple dictation keys reported as an info line from `com.apple.symbolichotkeys` 164 and `com.apple.HIToolbox AppleFnUsageType` (`Control twice` / `Globe twice` / other), plus a todo until both are confirmed on screen (NEW_MACHINE step).

- [ ] **Step 1: Failing tests:** script renders and `bash -n` on darwin and omarchy; darwin `--dry-run apple` prints the `mv` and `open -g hammerspoon://dictation-changed` lines and writes nothing (stub HOME); `superwhisper` writes `superwhisper`; bad value exits 2; omarchy `--dry-run superwhisper` prints the `switch.sh superwhisper` line; casks include `superwhisper`; requirement-check notes with stubbed paths (CLI missing → todo; settings missing → todo; both present → no todo).
- [ ] **Step 2–4:** RED, implement, GREEN.
- [ ] **Step 5:** Cheatsheet (keys table per platform, `dictation-switch`, vocabulary sync line pointing at the private guide), NEW_MACHINE (open Superwhisper once and clear its shortcuts; CLI install; set Apple dictation to Control twice and "Press 🌐 key to → Start Dictation"; confirm both work). Commit `feat: dictation-switch, Superwhisper on every Mac, dictation checks and docs`.

### Task 3: Private shared-vocabulary guide

**Files (private `~/guides/dictation/`, committed with `config`):** `vocabulary.csv`, `removed.csv`, `settings.env`, `common.sh`, `vocab.sh`, `test.sh`, `README.md`.

**Interfaces:**
- `vocabulary.csv` / `removed.csv`: header `word,replacement,pronunciation`, rows as Superwhisper exports them. Seed `vocabulary.csv` with: Omarchy, Superwhisper, Hyprland, chezmoi, Herdr, Ghostty, Antigravity, Tailscale, Hammerspoon, CleanShot (terms only). `removed.csv`: header only.
- `settings.env`: `LANGUAGE=en`, `TONE=semi-formal`.
- `vocab.sh pull|capture|status [--dry-run]`, exit 0 unless the usage is wrong (2):
  - Detects per platform: Linux Superwhisper (`superwhisper` on PATH and `superwhisper status` answers), Mac Superwhisper (`~/.local/bin/superwhisper` + settings file), Voxtype (Linux, `~/.config/voxtype/config.toml`).
  - `pull`: adds missing terms/replacements/pronunciations (Linux: CLI `add` / `replace` / `pronounce`; Mac: CLI `vocab add` for terms, replacements by a jq edit of the settings file written atomically, new entries get an `id` from `uuidgen`; pronunciations skipped on the Mac), removes entries listed in `removed.csv` (Linux `remove`/`remove-replacement`/`remove-pronunciation`; Mac `vocab remove` + jq), sets language and tone on Linux (`superwhisper general set language '"en"'`, `tone '"semi-formal"'`), writes Voxtype replacements as a marked block `# >>> shared vocabulary (~/guides/dictation)` … `# <<< shared vocabulary` holding a `[text.replacements]` table at the end of its config (refuses with a message if the file has its own `[text.replacements]` outside the block), restarts `voxtype.service` only when the block changed. Entries this machine has that are in neither CSV are listed: `only here: <word> → run vocab.sh capture`.
  - `capture`: appends this machine's extra entries to `vocabulary.csv` (never ones in `removed.csv`), prints the diff and the `config commit` command to run.
  - `status`: per backend, `in sync` or the counts missing / only-here / to-remove.
- `test.sh`: offline, stub `superwhisper` (Linux and Mac flavours, logging their argv), stub `voxtype`/`systemctl`, scratch HOME; covers Review Focus 3–5, pull idempotent (second run prints no `+` changing commands), dry-run changes nothing.

- [ ] **Step 1:** write `test.sh`; **Step 2:** RED; **Step 3:** implement; **Step 4:** GREEN, `bash -n`, and a dry run on works (`./vocab.sh pull --dry-run` prints the planned adds).
- [ ] **Step 5:** commit in `~/.cfg`: `feat(guides): shared dictation vocabulary for Superwhisper and Voxtype`.

### Task 4: Wire-up: apply runs the pull, Omarchy Caps+Space

**Files:**
- Create (chezmoi): `run_after_94_dictation_vocab.sh.tmpl` (every host): when `~/guides/dictation/vocab.sh` is executable and a Superwhisper CLI exists, run `vocab.sh pull` (stdin `/dev/null`, time limit 60 s with `timeout`/`gtimeout`/none), always exit 0, failures become a `todo` (`.chezmoitemplates/after-apply.sh`).
- Modify (private): `~/guides/omarchy/desktop-keys/common.sh` block gains `SUPER + CTRL + ALT + SPACE` → `omarchy-dictation toggle` described `Desktop keys: dictation start or stop`; its `test.sh`, `status.sh` (6 keys), README.
- Modify (chezmoi): cheatsheet Dictation section (Omarchy line), tests.

- [ ] **Step 1:** failing tests (chezmoi: script renders on all hosts, `bash -n`, stubbed vocab.sh is run with `pull`, a failing one adds a todo, missing guide is silent; guide: block has the SPACE bind, 6 keys).
- [ ] **Step 2–4:** RED, implement, GREEN.
- [ ] **Step 5:** commits (chezmoi `feat: chezmoi apply syncs the shared dictation vocabulary`; `.cfg` `feat(guides): Caps+Space starts dictation on Omarchy`). Controller then re-applies desktop-keys on works and runs `vocab.sh pull` there.
