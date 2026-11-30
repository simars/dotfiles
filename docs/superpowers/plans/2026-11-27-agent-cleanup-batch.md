# Agent Cleanup Batch Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Close the deferred follow-ups from the 2026-11-27 agent-unification work: reload hints only when this apply changed the file, chezmoi keeps sole ownership of Claude's usability keys, and the deploy's temp files, time limit, and Herdr-skill edge cases match what the scripts already claim.

**Architecture:**
- Chezmoi records a checksum of each watched file in a new `run_before_` script. `reload_hint` compares the file after the apply with that record, so an agent rewriting its settings between applies no longer asks for a restart.
- ai-tooling's deploy keeps the same steps. The step temp file is removed on exit and on interrupt. Herdr's time limit sends KILL five seconds after TERM. The skill step skips work it cannot use, and only deletes skill temp files older than the time limit.
- Two policy calls, made here because the handoff left them open: Claude's `settings.json` stays mode `0600` even when the bytes do not change, and a hand-written `~/.claude/rules/host.md` stays valid, so that line is no longer a warning.

**Tech Stack:** bash, chezmoi templates, jq. Tests: chezmoi `bash tests/host-profiles.sh`, ai-tooling `make -C ~/ai-tooling test`, and `shellcheck` on `scripts/tests/test_deploy.sh`.

**Spec:** `~/ai-tooling/docs/superpowers/specs/2026-11-27-unified-agent-experience-design.md` (Parts 1–2, already shipped) and the deferred list in `~/ai-tooling/docs/superpowers/handoff/2026-11-27-agent-unification-next.md`, section 3.

## Global Constraints

- Chezmoi edits happen in a worktree `~/.local/share/chezmoi-worktrees/agent-cleanup`, branched from current `main`. Never commit inside the source checkout. Fast-forward `main` only when finishing; never a merge commit.
- ai-tooling is the bare repo `~/.cfg`. From `$HOME`, commit with `/usr/bin/git --git-dir=$HOME/.cfg/ --work-tree=$HOME` and paths under `ai-tooling/`. Never run plain `git` in `$HOME`.
- Commits are conventional, author `Simar Singh <simarpaulsingh@gmail.com>` (do not change git config), with no agent trailers. Do not push.
- The public chezmoi repo contains no work organisation names.
- Tests never run a real `make deploy`, `chezmoi apply`, `make setup`, or `herdr integration install`. Use a scratch `HOME`. A command-line `ARGS=` overrides an environment `ARGS=--dry-run`; do not invoke deploy through `make` in tests. Safe real-machine output is `bash ~/ai-tooling/scripts/deploy.sh --dry-run`.
- `bash tests/host-profiles.sh` ends with `0 failed`. `make -C ~/ai-tooling test` prints `ALL PASS`. `gitleaks detect --source . -v` in the chezmoi worktree is clean.
- Chezmoi docs that name a behavior change in the same commit as the code (cheatsheet, AGENTS.md when a sentence becomes wrong).

## Review Focus

1. An agent rewrites `settings.json` after the last apply, and this apply writes the same bytes: no restart to-do. Task 1.
2. This apply really changes the file while the process is running: the restart to-do still appears. Task 1.
3. `settings.local.json` setting `editorMode` is a `⚠` on deploy and does not change chezmoi's value by itself. Task 2.
4. A Herdr command that ignores TERM dies within the limit plus five seconds, and exit 137 counts as a timeout. Task 5.
5. Two deploys at once: the newer `.SKILL.md.*` temp file is not deleted. Task 6.

---

### Task 1: Reload hints follow this apply

**Files:**
- Modify: `.chezmoitemplates/after-apply.sh` (`reload_hint`, add `reload_record`)
- Create: `run_before_00_reload_baselines.sh.tmpl`
- Test: `tests/host-profiles.sh` (the `aa_run` / `reload hint` block, about lines 1794–1837)

> **Done 2026-11-30, adapted:** since this plan, `reload_hint` gained a jq filter (`<file>@keys` records, Cursor's `.editor.vimMode`), which fixed only Cursor's case. `reload_record FILE [JQ]` takes the same filter, so both scripts compute the same record; a record kept without the filter is never compared with one. Instead of a fixed path list in the test, a test checks that the before script records every path (and filter) `run_after_99` passes to `reload_hint`, on darwin and omarchy. AGENTS.md 3.5 and the cheatsheet's "After every apply" say so.

**Interfaces:**
- Produces: `reload_record FILE`. Writes one line to `$XDG_STATE_HOME/chezmoi-after-apply/<path-with-slashes-as-underscores>` (same path `reload_hint` uses today). The line is the word `absent` when `FILE` is missing, otherwise `cksum`'s output. Prints nothing.
- Produces: `reload_hint FILE PROCESS MESSAGE` reads that record and does not write it. No record, or a missing `FILE`: return 0. Record differs from the current checksum, and the process test passes (unchanged: empty `PROCESS` skips it; otherwise `pgrep -x` or `pgrep -f "^([^ ]*/)?$process( |$)"`): `todo MESSAGE`.
- The before script includes `after-apply.sh` and calls `reload_record` once for each path `run_after_99_assert_requirements.sh.tmpl` passes to `reload_hint`: Ghostty, foot, Herdr, tmux, the five agent settings files, and `.zshrc`, `.zprofile`, `.aliases`. It prints nothing.

- [x] **Step 1: Write the failing tests** in `tests/host-profiles.sh`. Replace the "first apply only records" sequence. With the existing `aa_run` helper:
  - `reload_record` then `reload_hint` on an unchanged file prints the nothing-to-do line.
  - Change the file, call `reload_record` again, then `reload_hint`: nothing to do (the rewrite happened before this apply).
  - `reload_record`, then change the file, then `reload_hint` while the process is "running": the to-do line. With `PGREP_EXIT=1`: nothing to do. With `PROCESS ""`: the to-do, even when pgrep would fail.
  - Update `ps_hint` so it records checksum `a`, then changes the file to `b` without recording again, and still expects the Antigravity hint once.
  - Render `run_before_00_reload_baselines.sh.tmpl` on omarchy and assert it contains `reload_record` for `~/.claude/settings.json`, `~/.copilot/settings.json`, `~/.cursor/cli-config.json`, the Antigravity settings path, and `~/.codex/config.toml`.
- [x] **Step 2: Run** `bash tests/host-profiles.sh`. Expected: FAIL on the new checks.
- [x] **Step 3: Implement** `reload_record` and the new `reload_hint` comparison. Update the comment at the top of `after-apply.sh`: the hint fires when this apply changed the file. Add the before script.
- [x] **Step 4: Run** `bash tests/host-profiles.sh`. Expected: `0 failed`.
- [x] **Step 5: Commit** in the chezmoi worktree: `fix: reload hints only when this apply changed the file`.

### Task 2: Usability keys stay chezmoi's, including local and env paths

**Files:**
- Modify: `~/ai-tooling/scripts/tests/test_usability_keys_owned_by_chezmoi.sh`
- Modify: `~/ai-tooling/scripts/lib/symlinks.sh` (`merge_settings`, `claude_settings_check`)
- Test: `~/ai-tooling/scripts/tests/test_settings_merge.sh`

> **Done 2026-11-30, as planned plus:** test 3's fixture moved from `tui` to `voice`, since a local `tui` no longer overrides. The merge leaves chezmoi's keys out of local (`del(...)`), so live keeps chezmoi's value as Review Focus 3 asks. The static test's retired check is prefix-based both ways (`["env"]` and `["tui","x"]` also fail), the shared check also rejects `env.CLAUDE_CODE_DISABLE_MOUSE` (AI_TOOLING.md already said ai-tooling never sets it), and both jq checks run on fixtures first. `includeCoAuthoredBy` (retired) and `attribution` (shared) are untouched. AI_TOOLING.md names the warning.

**Interfaces:**
- The static test still rejects `editorMode`, `tui`, and `copyOnSelect` as top-level keys of `settings.shared.json`. It also rejects a `settings.retired.json` path of any length that is one of those keys, or exactly `["env","CLAUDE_CODE_DISABLE_MOUSE"]`.
- Produces: `claude_local_usability_conflict`. Reads `$CLAUDE_HOME/settings.local.json` (missing or blank is fine). If that object sets `editorMode`, `tui`, `copyOnSelect`, or `env.CLAUDE_CODE_DISABLE_MOUSE`, print one line `  ⚠ settings.local.json sets chezmoi's keys: <names>` (names space-separated, in that order) and return 1. Otherwise print nothing and return 0.
- `merge_settings` calls it after a successful merge and ignores the return code, so the deploy stays exit 0 and the `⚠` still marks the claude step as a warning. It does not delete or rewrite those keys (chezmoi owns the live values; the warning tells the operator to take them out of the local file).
- `claude_settings_check` calls it and, on conflict, returns 1 after its existing drift line (print the `⚠` line as well).

- [x] **Step 1: Write the failing tests.**
  - Static: a fixture is unnecessary for the repo files (they are clean). Add a comment that the retired jq matches any length. Temporarily the test cannot fail on the repo; instead add a small inline fixture in the test file that runs the same jq against a here-doc containing `["env","CLAUDE_CODE_DISABLE_MOUSE"]` and expects failure. Then point that jq at the repo file and expect success. Do not leave the retired fixture as the repo file.
  - `test_settings_merge.sh`: local file `{"editorMode":"vim","env":{"CLAUDE_CODE_DISABLE_MOUSE":"1"}}` makes `merge_settings` print the `⚠` line and leave the live file's existing `editorMode` as it was (shared does not set it). A local file without those keys prints no `⚠`.
- [x] **Step 2: Run** `bash ~/ai-tooling/scripts/tests/test_usability_keys_owned_by_chezmoi.sh` and `bash ~/ai-tooling/scripts/tests/test_settings_merge.sh`. Expected: FAIL on the new local-file check.
- [x] **Step 3: Implement** the jq and `claude_local_usability_conflict`.
- [x] **Step 4: Re-run both tests.** Expected: pass.
- [x] **Step 5: Commit** from `$HOME` with the config git: `fix: warn when Claude's local settings override chezmoi`.

### Task 3: Cheatsheet intro says the two special cases once

**Files:**
- Modify: `docs/CHEATSHEET.md` (the "Same Keys in Every Agent" paragraph, about line 276)

**Interfaces:**
- Replace the two sentences that each say "exception" with this paragraph ending, and change nothing else in the paragraph:

  `A false writes the agent's opposite value; it does not leave the key alone. Two cases differ, and their rows say how: Antigravity drops editorMode instead of writing a value, and Claude Code's copy on select lives in ~/.claude.json, which chezmoi does not write, so the apply only reports it when it is off.`

  Keep the surrounding backticks the file already uses for values and paths.

- [x] **Step 1: Write the failing test** in `tests/host-profiles.sh`: the cheatsheet contains `Two cases differ` and does not contain the line `The one exception is Claude Code`.
- [x] **Step 2: Run** `bash tests/host-profiles.sh`. Expected: FAIL.
- [x] **Step 3: Replace the sentences.**
- [x] **Step 4: Re-run.** Expected: `0 failed`.
- [x] **Step 5: Commit** in the chezmoi worktree: `docs: one sentence for the two agent setting exceptions`.

### Task 4: The deploy step temp file is removed on interrupt

> **Done 2026-11-30, as planned.** bash runs the TERM/INT trap once the running step's command returns (Ctrl-C stops both at once), so the test's stub sleeps 2 s, not 30.

**Files:**
- Modify: `~/ai-tooling/scripts/deploy.sh` (`deploy_step`)
- Test: `~/ai-tooling/scripts/tests/test_deploy.sh`

**Interfaces:**
- `STEP_TMP` is a global, empty at start. `deploy_step` stores the `mktemp "${TMPDIR:-/tmp}/ai-tooling-step.XXXXXX"` path there before running the command, and clears it after the successful `rm -f`.
- Traps: `EXIT` removes `$STEP_TMP` if set. `INT` and `TERM` remove it and exit 130 or 143. An EXIT-only trap does not run when the script is killed by SIGTERM, which is the leak this task closes.
- The trap must not hide a normal non-zero exit: EXIT only deletes the file.

- [x] **Step 1: Write the failing test.** A stub step runs `sleep 30`. Start `deploy.sh` in the background with `TMPDIR` set to an empty scratch dir, `kill -TERM` it after it has printed the `+` line, wait, and assert the scratch dir has no `ai-tooling-step.*` file. A normal successful stub run also leaves none (already true; keep a temp_left-style assert if one is not already next to that run).
- [x] **Step 2: Run** `bash ~/ai-tooling/scripts/tests/test_deploy.sh`. Expected: FAIL (the file remains).
- [x] **Step 3: Implement** the global and the traps. Do not trap inside `deploy_step` in a way that replaces the script's EXIT trap on the second step; set the traps once at startup.
- [x] **Step 4: Re-run.** Expected: pass.
- [x] **Step 5: Commit** from `$HOME`: `fix: remove the deploy step temp file on interrupt`.

### Task 5: Herdr's time limit escalates to KILL

> **Done 2026-11-30, adapted:** `limit-cmd.pl` is found beside `deploy.sh` (`$(dirname "$0")`), not under `AI_HOME`, because the tests point `AI_HOME` at stub folders. The gtimeout stand-in drops its first three arguments (`-k 5 60`) before `exec`. The skill steps (`herdr --skill`, `herdr-app --skill`, `hc --skill`) and `claude-plugins` use the same wrapper, so they get the KILL too.

**Files:**
- Modify: `~/ai-tooling/scripts/deploy.sh` (`TIMEOUT_CMD`, the timeout exit check)
- Create: `~/ai-tooling/scripts/limit-cmd.pl`
- Test: `~/ai-tooling/scripts/tests/test_deploy.sh` (`wrap_prefix`, the no-timeout farm)

**Interfaces:**
- `timeout` and `gtimeout` are invoked as `timeout -k 5 SECONDS` and `gtimeout -k 5 SECONDS`. `SECONDS` stays `AI_DEPLOY_HERDR_TIMEOUT` (default 60).
- Exit 124 and exit 137 both mean "timed out": the step fails and the output gains `timed out after <SECONDS> s`.
- When neither binary exists, the wrapper is `perl <AI_HOME>/scripts/limit-cmd.pl SECONDS 5 --`. The perl program forks, `exec`s the command, sends TERM at SECONDS, and if the child is still alive five seconds later sends KILL. It exits 142 when TERM ended the child and 137 when KILL did. Both already count as a timeout (142 today, 137 from this task).
- Update the header comment that lists the wrapper.

- [x] **Step 1: Write the failing tests.**
  - `wrap_prefix` in the test prints `timeout -k 5 60 ` when `timeout` exists, else `gtimeout -k 5 60 `. Existing herdr `+` line asserts keep passing once both sides match.
  - Hide `timeout` with the existing farm, put a `gtimeout` script on PATH that records its arguments and `exec`s `"$@"`, and assert the printed status line starts `+ gtimeout -k 5 60 herdr integration status`.
  - A herdr stub that `trap '' TERM` and sleeps 30, with `AI_DEPLOY_HERDR_TIMEOUT=1`, finishes in under 8 seconds, the step fails, and the output contains `timed out after 1 s`. Run that once under `timeout` and once with `timeout` and `gtimeout` hidden (the perl program).
- [x] **Step 2: Run** `bash ~/ai-tooling/scripts/tests/test_deploy.sh`. Expected: FAIL.
- [x] **Step 3: Implement** the flags, the exit check (`124` or `137` or the perl `142`), and `limit-cmd.pl`.
- [x] **Step 4: Re-run.** Expected: pass.
- [x] **Step 5: Commit** from `$HOME`: `fix: kill a Herdr command that ignores the time limit`.

### Task 6: Herdr skill temp files, symlinks, and the warning

> **Done 2026-11-30, adapted:** the code moved into `generated_skill_step` (shared by herdr, herdr-app and herdr-core), so all three get it, and the file warning says "the <tool> skill". The age threshold is the time limit plus the 5 s KILL grace from Task 5, since a live temp file can be that old.

**Files:**
- Modify: `~/ai-tooling/scripts/deploy.sh` (`herdr_skill_step`)
- Test: `~/ai-tooling/scripts/tests/test_deploy.sh` (the stale-temp, symlink, unmarked-folder, and dry-run blocks)

**Interfaces:**
- When `owned` is 2 (the `herdr` folder is a symlink), return 0 before `herdr --skill`, on a real run and on `--dry-run`. Print one line `(left alone: <dir> is a link)` to the step's stdout (fd 3, same as `step_say`). No `⚠`.
- Stale `.SKILL.md.*` files are removed only when their mtime is at least `HERDR_TIMEOUT` seconds old (`stat -c %Y`, or `stat -f %m` on macOS). Newer ones, including another deploy's live temp file, stay. Print `+ rm -f <path>` for each file removed. `--dry-run` prints those `rm -f` lines and does not delete.
- The unmarked warning:
  - a directory: keep today's words (`remove it, or touch <marker> to let ai-tooling manage it`);
  - a regular file: `⚠ <dir> is a file, so Herdr's skill is not installed there (move it aside; a directory can then be managed with <marker>)`. Do not tell the operator to `touch` a path inside the file.

- [x] **Step 1: Write the failing tests.**
  - Backdate two `.SKILL.md.*` files with `touch -t 200001010000` and `touch` a third with the current time. A real run removes only the old ones and prints `rm -f` for them. A `--dry-run` prints `rm -f` for the old ones and deletes nothing.
  - Symlink folder: output contains `is a link` and does not contain `herdr --skill`.
  - `herdr` as a regular file, skill text would change: exit 0, the file's bytes unchanged, the warning names it as a file and does not say `touch`.
- [x] **Step 2: Run** `bash ~/ai-tooling/scripts/tests/test_deploy.sh`. Expected: FAIL.
- [x] **Step 3: Implement.** The age check and the dry-run `rm` lines happen in the dry-run branch too, before the early return for a link. A link returns before `herdr --skill` and before creating a temp file.
- [x] **Step 4: Re-run.** Expected: pass.
- [x] **Step 5: Commit** from `$HOME`: `fix: Herdr skill cleanup skips live temps and unusable folders`.

### Task 7: Copilot's settings file is private

> **Done 2026-11-30, as planned.** No doc named the old source file. `chezmoi dump` shows perm 384 (0600) for both `~/.copilot/settings.json` and `~/.claude/settings.json`.

**Files:**
- Rename: `private_dot_copilot/modify_settings.json.tmpl` → `private_dot_copilot/modify_private_settings.json.tmpl`
- Modify: `tests/host-profiles.sh` (the two `render` / `execute-template` paths, and add a source-name check next to Claude's)
- Modify: any AGENTS.md or cheatsheet mention of the old source name (grep `modify_settings.json.tmpl` under `private_dot_copilot`)

**Interfaces:**
- The rendered script is the same program. Only the source name changes, so chezmoi treats `~/.copilot/settings.json` as private (mode `0600`). The directory stays `private_dot_copilot`.

- [x] **Step 1: Write the failing test.** `[[ -f private_dot_copilot/modify_private_settings.json.tmpl && ! -e private_dot_copilot/modify_settings.json.tmpl ]]` plus the existing render paths updated to the new name. Mirror the Claude check's wording: `Copilot: settings.json is private, the folder already is`.
- [x] **Step 2: Run** `bash tests/host-profiles.sh`. Expected: FAIL.
- [x] **Step 3: Rename** with `git mv`. Update the test paths and any doc mention.
- [x] **Step 4: Re-run.** Expected: `0 failed`.
- [x] **Step 5: Commit** in the chezmoi worktree: `fix: keep Copilot settings.json private`.

### Task 8: An unchanged Claude settings file is mode 0600

> **Done 2026-11-30, as planned.** `chmod` left the mtime alone on this machine (checked with `stat`). AI_TOOLING.md says the file is mode 600.

**Files:**
- Modify: `~/ai-tooling/scripts/lib/symlinks.sh` (`merge_settings`, the unchanged branch)
- Test: `~/ai-tooling/scripts/tests/test_settings_merge.sh` (test 12, about line 217)

**Interfaces:**
- Policy: a regular `settings.json` is mode `0600`. New writes already are, because `mktemp` creates mode `0600`. The unchanged branch must `chmod 600` the file and still not rewrite its bytes.
- Do not chmod a symlink (that branch does not take the unchanged path).
- The status line stays `  = <path> (unchanged)`.

- [x] **Step 1: Change the failing assertion** in test 12: after the second `merge_settings`, mode is `600`, mtime is unchanged, and `cmp` still matches. The setup `chmod 640` stays, so a file that was looser gets tightened.
- [x] **Step 2: Run** `bash ~/ai-tooling/scripts/tests/test_settings_merge.sh`. Expected: FAIL (mode stays `640`).
- [x] **Step 3: `chmod 600`** on the unchanged branch, after the `cmp` succeeds, only when `! -L` and `-f`.
- [x] **Step 4: Re-run.** Expected: pass. Confirm mtime is unchanged on this machine (`stat` before and after); `chmod` does not update mtime.
- [x] **Step 5: Commit** from `$HOME`: `fix: tighten an unchanged Claude settings file to 0600`.

### Task 9: A real host.md is not a standing to-do

> **Done 2026-11-30, as planned.** AI_TOOLING.md never called this case a warning, so it did not change.

**Files:**
- Modify: `~/ai-tooling/scripts/lib/symlinks.sh` (`claude_host_rule_link`)
- Test: `~/ai-tooling/scripts/tests/test_claude_host_rules.sh`
- Modify: `~/ai-tooling/docs/AI_TOOLING.md` only if it says this case is a warning

**Interfaces:**
- A real file is still never replaced (the existing test "a hand-written host.md is never replaced" stays).
- Replace `warn "$dst is a real file; left unchanged"` with `echo "  = $dst is a real file; left unchanged"`. The line has no `⚠`, so deploy does not turn it into a to-do. Return 0, as today.

- [x] **Step 1: Extend the hand-written test:** deploy output contains `is a real file; left unchanged` and does not contain `⚠`.
- [x] **Step 2: Run** `bash ~/ai-tooling/scripts/tests/test_claude_host_rules.sh`. Expected: FAIL.
- [x] **Step 3: Change the echo.**
- [x] **Step 4: Re-run.** Expected: `PASS test_claude_host_rules`.
- [x] **Step 5: Commit** from `$HOME`: `fix: a hand-written Claude host.md is not a standing warning`.

### Task 10: Shellcheck notes and the stray grep escape

> **Done 2026-11-30, narrowed:** the chezmoi grep escape was already fixed in 6af9191, so there is no chezmoi commit. The shellcheck findings had moved (SC2016 at four stub lines, one of them from Task 4, and a new SC2015 on the herdr-app `--dry-run` check), and `test_claude_host_rules.sh` had the same SC2154 trap; all are fixed. `run_real` drops its unused `"$@"`.

**Files:**
- Modify: `~/ai-tooling/scripts/tests/test_deploy.sh` (the eight shellcheck notes: SC2154 at the EXIT trap, SC2120/SC2119 on `run_real`, SC2088 on the two `~/.claude` fail strings, SC2016 on two single-quoted strings)
- Modify: `tests/host-profiles.sh` about line 1364, the pattern `'setup-guides\" apply|...'`

**Interfaces:**
- Behavior stays. For SC2154, initialize `status=0` before the trap. For SC2120/SC2119, give `run_real` its arguments only if callers pass them; if the empty call is the point, a one-line disable comment is the fix. For SC2088, the two hits are fail messages: use `$H` in the message. For SC2016, if the single quotes are the assertion's literal text, a disable comment on that line is the fix, not double quotes.
- The chezmoi pattern becomes `'setup-guides" apply|config status.showUntrackedFiles|set-upstream-to'` so grep does not see a backslash before a quote. The count the test expects does not change.

- [x] **Step 1: Run** `shellcheck -f gcc ~/ai-tooling/scripts/tests/test_deploy.sh` and `bash tests/host-profiles.sh` once so the current pass is known.
- [x] **Step 2: Apply** the fixes above.
- [x] **Step 3: Run** `shellcheck -f gcc ~/ai-tooling/scripts/tests/test_deploy.sh` (no output), `bash ~/ai-tooling/scripts/tests/test_deploy.sh`, and `bash tests/host-profiles.sh`. Expected: shellcheck silent, deploy test pass, `0 failed`. Also `grep -n 'setup-guides' tests/host-profiles.sh` shows no `\\"`.
- [x] **Step 4: Commit** the chezmoi line in the worktree (`test: drop a stray grep escape`) and the shellcheck edits from `$HOME` (`test: quiet shellcheck in the deploy tests`).

## Self-review

- Handoff items 1–12 in section 3 each have a task. Item 10's decision is "0600 is policy" (Task 8). Item 11's decision is "a real host.md is valid" (Task 9).
- Item 12's "deploy --help range is fixed" is already done; no task.
- No task runs a real deploy or apply.
