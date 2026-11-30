# Cheatsheet Usability Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Turn `docs/CHEATSHEET.md` into one-line entries in groups, move the explanations to reference pages, and
replace the `cheat` function with a script that searches, shows one group, opens a picker and checks the file.

**Architecture:** The Markdown tables are the data. One awk program (`cheat.awk`) parses the groups and tables into
records and formats them. A bash script (`cheat`) picks the source file, runs awk/fzf/pagers through a `run` helper
that prints each command to stderr, and holds the repo-level checks (lint, coverage, pointers). Tests live in
`tests/cheat.sh` against a fixture repo, and `tests/host-profiles.sh` runs that file so CI picks it up.

**Tech Stack:** bash 3.2+, POSIX awk (gawk, mawk, BSD awk), optional `fzf`, `glow`, `bat`, `less`.

**Spec:** `docs/superpowers/specs/2026-11-30-cheatsheet-usability-design.md`

## Global Constraints

- Runs under bash 3.2 (no associative arrays, `mapfile`, `${x,,}`, `;&`). Works with gawk, mawk and macOS awk: no
  `gensub`, `IGNORECASE`, `asort`, `length(array)`. awk runs as `LC_ALL=C awk` (bytes) everywhere.
- No new packages. `fzf`, `glow`, `bat` and `less` are used only when `command -v` finds them.
- Every command `cheat` runs is printed first to **stderr** as `+ <command>` (shell-quoted; pipelines exactly as they
  run). The single exception is `cheat` re-invoked by its own fzf preview, which sets `CHEAT_NESTED=1` (the preview
  pane would otherwise show the `+` lines); the printed fzf command shows that preview command.
- `cheat` only reads files. `set -euo pipefail`.
- Entry format (spec §4.2): `## <Group>`, an intro line ending `More: [<title>](reference/<topic>.md)`, a table whose
  header is exactly `| Keys / Command | Does | Where |`, three cells per row, `Where` words from
  `mac`, `omarchy`, `linux`, `all` joined by ` · `, no `<br>`, `Does` ≤ 100 characters (warn > 80), `\|` allowed.
- Work in `~/.local/share/chezmoi-worktrees/cheatsheet-usability` on branch `feat/cheatsheet-usability`, never nested
  in the source. Conventional commits as Simar Singh `<simarpaulsingh@gmail.com>`, no agent trailers. No push.
- `~/.cfg` files (`~/guides`, `~/ai-tooling`) are committed with `config`, never plain git. No push.
- shellcheck clean (`shellcheck dot_local/bin/executable_cheat tests/cheat.sh`), gitleaks clean, `bash
  tests/host-profiles.sh` ends `0 failed`.

## Review Focus

1. **Search words with regex characters** (`cheat c++`, `cheat '*'`, `cheat .`) match literally and never raise an
   awk error. Test in Task 1.
2. **Multi-byte keys** (`←`, `–`, `·`, `→`) keep columns aligned: width counts characters, not bytes. Test in Task 1.
3. **No source at all** (no `$CHEATSHEET`, no repo, no `~/.cheatsheet.md`) gives one clear line and exit 1, not an awk
   error. Test in Task 1.
4. **`cheat` with no arguments off a terminal, or without `fzf`,** prints the group list and returns; it never waits
   on fzf. Test in Task 4.
5. **A group name that is also a prefix of another** (`Window` vs `Window Keys`): exact match wins; a name with spaces
   or parentheses works quoted. Test in Task 1.

---

## File Structure

| File | Responsibility |
| :--- | :--- |
| `dot_local/share/cheat/cheat.awk` | Parse CHEATSHEET.md into records; modes `tsv`, `search`, `groups`, `group`, `ref`, `check` |
| `dot_local/bin/executable_cheat` | CLI: source resolution, `run` helper, modes, picker, pagers, coverage and pointer checks |
| `dot_local/bin/symlink_cheatsheet` | Contents `cheat`: the second name |
| `docs/CHEATSHEET.md` | The groups (rewritten in Task 5) |
| `docs/reference/*.md` | Explanations moved out of the cheatsheet (Task 5) |
| `docs/cheatsheet-coverage-ignore.txt` | Internal commands not needing an entry, `name  # reason` |
| `tests/cheat.sh` | All cheat tests (own `check`, exits 1 on any failure) |
| `tests/fixtures/cheat-repo/` | A small repo: `docs/CHEATSHEET.md`, `docs/reference/*.md`, `dot_aliases`, `dot_local/bin/*`, ignore file |
| `tests/fixtures/cheat-bad/*.md` | One lint problem per file |
| `tests/host-profiles.sh` | Runs `tests/cheat.sh` as one check |

The awk file lives in `~/.local/share/cheat/`, not next to the script as the spec sketched, to keep `~/.local/bin`
executables only. `cheat` finds it at `${CHEAT_AWK:-$(dirname "$0")/../share/cheat/cheat.awk}`, which resolves both in
the repo (`dot_local/bin/../share/cheat/`) and deployed. `$0` may be the `cheatsheet` symlink: resolve the directory of
the link itself, which is the same folder.

## Interfaces (shared by all tasks)

**`cheat.awk`**: `LC_ALL=C awk -f cheat.awk -v mode=MODE [-v q=WORDS] [-v g=NAME] [-v color=0|1] [-v width=N] FILE`

- Parsing: a `## ` line starts a group (name = rest of line, trimmed). The first non-blank, non-table line after it is
  the intro. Table rows are lines starting `|` after a separator row (`| :--- |…`). Cells split on `|` not preceded by
  `\` (replace `\|` with `\001` first, restore as `|`). Keys/Does/Where are trimmed; for display, backticks are
  removed. `###` headings and other text are ignored for records.
- `tsv`: one line per entry, `group<TAB>keys<TAB>does<TAB>where`.
- `search`: `q` holds words separated by spaces. An entry matches when every word (lower-cased) is found with
  `index()` in the lower-cased `group keys does where`. Prints `KEYS  DOES  WHERE  GROUP` rows (no header), columns
  padded to the widest cell by **display width** (bytes minus UTF-8 continuation bytes `\200`–`\277`), two spaces
  apart. With `width` > 0, `DOES` wraps under its own column to fit. Exit 1 and print nothing on no match.
- `groups`: `Name (N)` per group, in file order.
- `group` and `ref`: resolve `g`: case-insensitive exact name, else the unique prefix, else the unique substring.
  Ambiguous: print `Ambiguous group "g": A, B` to stderr, exit 2. None: `No group matches "g"` to stderr, exit 1.
  `group` prints the name, the intro (its `More: [..](..)` replaced by `More: cheat -r <name>`), then its rows as in
  `search` without the GROUP column. `ref` prints the More link target exactly as written (`reference/captures.md`).
- `check`: lint per spec §4.6 (format rules only); one `FILE:LINE: message` per problem on stdout, exit 1 if any
  error. Warnings print `FILE:LINE: warning: …` and do not fail. Link existence is checked by the script, not awk.
- `color=1`: keys bold cyan (`\033[1;36m`), WHERE and GROUP dim (`\033[2m`), group name bold; reset `\033[0m`.

**`cheat` environment:** `CHEATSHEET` (source file override), `CHEAT_REPO` (repo root, default
`$HOME/.local/share/chezmoi`), `CHEAT_AWK`, `NO_COLOR`, `COLUMNS`, `CHEAT_NESTED`.

**Source resolution:** `$CHEATSHEET`, else `$CHEAT_REPO/docs/CHEATSHEET.md`, else `$HOME/.cheatsheet.md`, else
`cheat: no cheatsheet (looked at $CHEAT_REPO/docs/CHEATSHEET.md and ~/.cheatsheet.md)` on stderr, exit 1.
**Colour/width:** colour when stdout is a terminal and `NO_COLOR` is unset; width = `$COLUMNS`, else
`tput cols` (printed) when stdout is a terminal, else 0 (no wrapping).

**Exit codes:** 0 found/ok, 1 nothing found or a check failed, 2 usage error or ambiguous group.

---

### Task 1: Parser, search and group view

**Files:**
- Create: `dot_local/share/cheat/cheat.awk`, `dot_local/bin/executable_cheat`, `tests/cheat.sh`,
  `tests/fixtures/cheat-repo/docs/CHEATSHEET.md`, `tests/fixtures/cheat-repo/docs/reference/captures.md`,
  `tests/fixtures/cheat-repo/docs/reference/windows.md`
- Modify: `tests/host-profiles.sh` (one check that runs `tests/cheat.sh`)

**Interfaces:**
- Produces: `cheat.awk` modes `tsv`, `search`, `groups`, `group`, `ref`; `cheat <words…>`, `cheat -g [name]`,
  `cheat -h`; the `run` helper (`run CMD…` prints `+ ` and the shell-quoted words to stderr, then runs them;
  skipped printing when `CHEAT_NESTED=1`).

- [ ] **Step 1: Write the fixture** `tests/fixtures/cheat-repo/docs/CHEATSHEET.md` with three groups:
  - `## Captures`, intro `Screenshots and OCR. More: [Captures](reference/captures.md)`, rows:
    `` `Caps+C` | Screenshot of an area → clipboard | mac · omarchy ``,
    `` `Caps+X` | Text from the screen (OCR) → clipboard | mac · omarchy ``,
    `` `curl -s url \| fx` | Explore JSON from a URL | all ``.
  - `## Window Keys`, intro `… More: [Window keys](reference/windows.md)`, rows:
    `` `Ctrl+Option+Cmd+Shift+1–9` | Send the window to desktop/workspace N | mac ``,
    `` `Ctrl+Alt+Super+Shift+1–9` | Send the window to desktop/workspace N | omarchy ``,
    `` `Caps+←` | Focus the window to the left | mac · omarchy ``.
  - `## Window`, intro `… More: [Window keys](reference/windows.md)`, row `` `Caps+U` | Window rescue | mac · omarchy ``.
  Each reference page has a `# ` title and one `## ` heading.

- [ ] **Step 2: Write the failing tests** in `tests/cheat.sh` (header like `host-profiles.sh`: `set -u`, `cd` to repo,
  own `check NAME EXPECTED ACTUAL`, summary line `N passed, M failed`, exit 1 when M > 0). `cheat` is run as
  `CHEAT_REPO=$fx bash dot_local/bin/executable_cheat` (`fx=tests/fixtures/cheat-repo`), stdout and stderr captured
  separately:
  - `cheat ocr` and `cheat OCR`: stdout has exactly one line, containing `Caps+X` and `Text from the screen (OCR)` and
    `Captures`; exit 0.
  - `cheat send workspace`: two lines, one ending in `mac` before the group, one `omarchy`; `cheat send mac`: one line.
  - `cheat c++`, `cheat '*'`, `cheat '['`: exit 1, stderr has no `awk:` text.
  - `cheat fx`: the row shows `curl -s url | fx` (pipe restored, backticks gone).
  - piped output has no `\033`.
  - alignment: for `cheat send` (keys with `–`) and `cheat caps` (keys with `←`, DOES with `→`), after removing
    UTF-8 continuation bytes, the offset of the DOES text is the same on every line.
  - colour: the awk `search` mode with `-v color=1` wraps `Caps+X` in `\033[1;36m` … `\033[0m`; `NO_COLOR=1` on a
    terminal gives no escapes (via `on_tty` in Task 4).
  - `cheat -g` prints `Captures (3)`, `Window Keys (3)`, `Window (1)` in that order.
  - `cheat -g capt` prints `Captures`, then the intro ending `More: cheat -r Captures`, then 3 rows.
  - `cheat -g window` prints the `Window` group (exact wins); `cheat -g "window k"` prints Window Keys;
    `cheat -g win` exits 2 with stderr `Ambiguous group "win": Window Keys, Window`; `cheat -g nope` exits 1.
  - every run's stderr starts with `+ `; with `CHEAT_NESTED=1` stderr is empty.
  - no source: `CHEAT_REPO=/nonexistent HOME=$tmp cheat x` (empty `$tmp`) exits 1 with stderr
    `cheat: no cheatsheet …` and no `awk:` text; `CHEATSHEET=/nonexistent cheat x` exits 1 with
    `cheat: no cheatsheet at /nonexistent`.
  - `cheat -h` exits 0 and lists every option in the spec's usage table.
  - `LC_ALL=C awk -f dot_local/share/cheat/cheat.awk -v mode=search -v q=focus -v width=40 -v color=0 $fx/docs/CHEATSHEET.md`
    wraps nothing for a short row; with a 60-character DOES and `width=40` the continuation line starts at the DOES
    column.

- [ ] **Step 3: Run** `bash tests/cheat.sh` — expected: failures (script missing).

- [ ] **Step 4: Implement `cheat.awk`** (`tsv`, `search`, `groups`, `group`, `ref`) and **`executable_cheat`**
  (option parsing with a `case` loop; `run`; source resolution; colour/width; `cheat <words…>` → `run env LC_ALL=C
  awk -f "$awk" -v mode=search -v q="$*" …`; `cheat -g [name]`; `-h` text in a heredoc). Unknown option: usage on
  stderr, exit 2.

- [ ] **Step 5: Run** `bash tests/cheat.sh` — expected: `0 failed`. Then `shellcheck dot_local/bin/executable_cheat
  tests/cheat.sh` — no output.

- [ ] **Step 6: Wire into CI:** in `tests/host-profiles.sh`, near the other cheatsheet check (around line 775), add
  `check "cheat tests (tests/cheat.sh)" "0" "$(bash tests/cheat.sh > "$work/cheat.log" 2>&1; echo $?)"`, printing
  `$work/cheat.log` when it is not 0. Run `bash tests/host-profiles.sh | tail -1` — `0 failed`.

- [ ] **Step 7: Commit** `feat(cheat): search and group view over the cheatsheet tables`

### Task 2: Lint (`cheat --check`)

**Files:**
- Modify: `dot_local/share/cheat/cheat.awk` (mode `check`), `dot_local/bin/executable_cheat`, `tests/cheat.sh`
- Create: `tests/fixtures/cheat-bad/{header,cells,where,br,long,dup,intro,link}.md`

**Interfaces:**
- Consumes: Task 1's parser and `run`.
- Produces: `cheat --check [FILE]`. With FILE: lint it, links resolved against FILE's directory. Without: repo mode,
  lint `$CHEAT_REPO/docs/CHEATSHEET.md` and scan for `file:///` in `$CHEAT_REPO/docs` (excluding
  `docs/superpowers/`), `$CHEAT_REPO/AGENTS.md`, `$CHEAT_REPO/.agents`, `$CHEAT_REPO/dot_agents`, reported as
  `FILE:LINE: file:/// link`.

- [ ] **Step 1: Write the bad fixtures**, each a copy of a valid one-group sheet with one fault: wrong header text
  (`header`), a row with 4 cells (`cells`), `Where` = `macos` (`where`), a `<br>` (`br`), a 101-char DOES (`long`), two
  groups named `Captures` (`dup`), a group with no `More:` intro (`intro`), a `More:` link to a missing page (`link`).
  Add one valid sheet with an 85-char DOES.

- [ ] **Step 2: Write the failing tests:** `cheat --check $fx/docs/CHEATSHEET.md` exits 0 with no stdout; each bad file
  exits 1 and prints one line matching `<file>:<line>: ` with the faulty line's number; the 85-char file exits 0 and
  prints one `warning:` line; repo mode on the fixture repo with a `file:///Users/x` line added to a temp copy of its
  `docs/reference/captures.md` exits 1 naming that file and line, and a `file:///` inside `docs/superpowers/` of the
  copy does not count.

- [ ] **Step 3: Run** `bash tests/cheat.sh` — expected: the new checks fail.

- [ ] **Step 4: Implement** the awk `check` mode and the script's link existence and `file:///` scan (`run grep -rn
  'file:///' …`).

- [ ] **Step 5: Run** `bash tests/cheat.sh` — `0 failed`; shellcheck clean.

- [ ] **Step 6: Commit** `feat(cheat): --check lints the entry format and links`

### Task 3: Coverage and pointer checks

**Files:**
- Modify: `dot_local/bin/executable_cheat`, `tests/cheat.sh`
- Create: `tests/fixtures/cheat-repo/dot_aliases`, `tests/fixtures/cheat-repo/dot_local/bin/executable_screen-text`
  (empty), `tests/fixtures/cheat-repo/dot_local/bin/symlink_cheatsheet`, `tests/fixtures/cheat-repo/docs/cheatsheet-coverage-ignore.txt`,
  `tests/fixtures/cheat-repo/src/notes.txt` (pointers)

**Interfaces:**
- Consumes: Task 1's `tsv` mode (the KEYS cells).
- Produces: `cheat --check-coverage` and `cheat --check-pointers [DIR…]`.

Rules (spec §4.5, §4.6):
- **Commands defined:** each file in `$CHEAT_REPO/dot_local/bin` named `executable_<n>`, `executable_<n>.tmpl` or
  `symlink_<n>` gives `<n>`; `dot_aliases` gives every `alias <n>=` and every `<n>()` / `function <n>` at any
  indentation. **Commands documented:** the first word of every backticked span in any KEYS cell (raw Markdown, before
  backticks are removed). **Ignored:** `docs/cheatsheet-coverage-ignore.txt`, `<name>  # reason` per line; a line
  without `# reason` is an error, and so is a name defined nowhere.
- Message per missing command, exactly: `not in the cheatsheet: <n> (<source file>): add an entry, or list it in
  docs/cheatsheet-coverage-ignore.txt with a reason`; per stale ignore: `ignored but not defined: <n>
  (docs/cheatsheet-coverage-ignore.txt:<line>)`.
- **Pointers:** `grep -rnoiE 'cheatsheet:? *"[^"<]+"'` over the DIRs (default `$CHEAT_REPO`, then excluding `tests/`),
  always excluding `.git/` and `docs/superpowers/`. A pointer resolves when its text equals (case-insensitive) a `## `
  group in the cheatsheet or a `#`, `##` or `###` heading in `docs/reference/*.md` (of `$CHEAT_REPO`). Message:
  `<file>:<line>: cheatsheet "<X>" names no group or reference heading`.

- [ ] **Step 1: Write the fixtures:** `dot_aliases` defines `alias ll='ls -l'`, `alias undocumented='true'`,
  an indented `  wr() {`, `function helper() {` and `__echo_cmd() {`; the ignore file lists `__echo_cmd  # internal
  helper`; the cheatsheet gets rows for `ll`, `wr`, `screen-text`, `cheatsheet`. `src/notes.txt` has
  `cheatsheet "Captures"`, `Cheatsheet: "window keys"`, `cheatsheet "Gone Section"`, `cheatsheet "<group>"`.

- [ ] **Step 2: Write the failing tests:**
  - `--check-coverage` on the fixture exits 1 with exactly two lines: `undocumented (dot_aliases)` and `helper
    (dot_aliases)` in the message format.
  - after adding a `` `helper` `` row to a temp copy, only `undocumented` remains; after adding `ghost  # x` to the
    copy's ignore file, an `ignored but not defined: ghost` line appears; an ignore line with no `#` is reported.
  - `--check-pointers $fx/src` exits 1 with exactly one line, for `Gone Section`, with `notes.txt:3`; a heading
    `## Window Rescue Details` in `reference/windows.md` makes `cheatsheet "window rescue details"` resolve.

- [ ] **Step 3: Run** `bash tests/cheat.sh` — the new checks fail.

- [ ] **Step 4: Implement** both checks in the script (bash + `grep`/`sed`, each through `run`; bash 3.2: newline
  lists and `while read`, no arrays of arrays).

- [ ] **Step 5: Run** `bash tests/cheat.sh` — `0 failed`; shellcheck clean.

- [ ] **Step 6: Commit** `feat(cheat): --check-coverage and --check-pointers catch content drift`

### Task 4: Picker, reference pages, whole file, and the switch from the function

**Files:**
- Modify: `dot_local/bin/executable_cheat`, `dot_aliases` (remove `cheat()` and `cheatsheet()` at lines 100–122),
  `tests/cheat.sh`
- Create: `dot_local/bin/symlink_cheatsheet` (contents: `cheat`)

**Interfaces:**
- Consumes: `tsv`, `group`, `ref` modes.
- Produces: `cheat` (no args), `cheat -r NAME`, `cheat -a`.

Behaviour:
- **No args:** when stdin and stdout are terminals and `fzf` exists:
  `awk … -v mode=tsv FILE | fzf --height=80% --layout=reverse --delimiter='\t' --with-nth=2,3,4,1 --ignore-case
  --preview='CHEAT_NESTED=1 <self> -g {1}' --preview-window=down,60% --bind='ctrl-o:execute(<self> -r {1})'`, printed
  first as one `+ ` line exactly as run (`<self>` is the script's own path, quoted). Enter prints `<self> -g` of the
  chosen group. Otherwise: same as `cheat -g`.
- **`-r NAME`:** `ref` mode gives the link; the page is `$(dirname FILE)/<link>` when FILE is in a repo `docs/`, else
  `$CHEAT_REPO/docs/<link>`; if missing, print `https://github.com/simars/dotfiles/blob/main/docs/<link>` and exit 0.
  Show it with `glow -p`, else `bat --style=plain --paging=auto -l md`, else `less -RF`, else `cat` (paging only on a
  terminal).
- **`-a`:** the whole file the same way (`bat --style=plain --paging=auto`, `less -RF`, `cat`; today's behaviour).

- [ ] **Step 1: Write the failing tests:**
  - with `PATH` holding a stub `fzf` that would `exit 99` and stdin from `/dev/null`: `cheat` prints the group list
    and exits 0 (never called fzf).
  - with a `PATH` without fzf on a terminal (`on_tty`, copied from `host-profiles.sh` with its skip rule): group list.
  - `cheat -r capt` with `PATH` limited to stubs (no glow/bat/less) prints the fixture page and its stderr has `+ cat
    …/reference/captures.md`; with a stub `glow` first on `PATH`, stderr has `+ glow -p …`.
  - `cheat -r window` when `reference/windows.md` is removed in a temp copy prints the GitHub URL.
  - `cheat -a | head -1` is the fixture's first line.
  - `bash -c 'source dot_aliases; type cheat'` (and `zsh -c` when zsh exists) does not report a function.
  - the deployed pair works: `chezmoi … archive` for the `darwin` and `omarchy` hosts includes `.local/bin/cheat`,
    `.local/bin/cheatsheet` (symlink to `cheat`) and `.local/share/cheat/cheat.awk` — add this to
    `tests/host-profiles.sh` next to the Task 1 check, using its `chezmoi` wrapper and `host_data`.

- [ ] **Step 2: Run** — the new checks fail.

- [ ] **Step 3: Implement**, remove the functions from `dot_aliases`, add the symlink.

- [ ] **Step 4: Run** `bash tests/cheat.sh` and `bash tests/host-profiles.sh | tail -1` — `0 failed`. Try it by hand
  on a terminal: `CHEAT_REPO=$PWD/tests/fixtures/cheat-repo dot_local/bin/executable_cheat`, type `ocr`, Enter.

- [ ] **Step 5: Commit** `feat(cheat): fzf picker, reference pages and a script in place of the function`

### Task 5: Migrate the content

**Files:**
- Rewrite: `docs/CHEATSHEET.md`
- Create: `docs/reference/<topic>.md` (one per group, or shared), `docs/cheatsheet-coverage-ignore.txt`
- Modify: files holding `cheatsheet "X"` pointers whose X no longer resolves (list from `--check-pointers`)

**Interfaces:**
- Consumes: `cheat --check`, `--check-coverage`, `--check-pointers` (Tasks 2–3).

Rules:
- Groups: spec §4.3 (merge or split if the content asks; keep today's group names where a group survives, so
  pointers keep resolving). The file starts with a title, one sentence, a "How to use" line (`cheat <word>`,
  `cheat -g`, `cheat -r <group>`) and a linked list of groups.
- **Reference pages keep today's section titles as their `##`/`###` headings** (for example `## Same iTerm2 on Every
  Mac` in `reference/setup.md`). Pointers then resolve without edits; edit a pointer only when its title is gone.
- Every row follows the entry format (Global Constraints). Keys complete in their cell; one row per machine when keys
  differ; `Does` uses both machines' words and obvious search words.
- Prose, bullets, setup steps, permissions, troubleshooting and "where it lives" go to the reference page, word for
  word where possible.

- [ ] **Step 1: Save the old file:** `git show main:docs/CHEATSHEET.md > "$tmp/old.md"`.

- [ ] **Step 2: Write the new cheatsheet and the reference pages,** one old section at a time, top to bottom.

- [ ] **Step 3: No-loss check.** Every backticked span of the old file appears in the new cheatsheet or a reference
  page:
  ```bash
  grep -o '`[^`]*`' "$tmp/old.md" | sort -u > "$tmp/spans"
  cat docs/CHEATSHEET.md docs/reference/*.md > "$tmp/new.md"
  while IFS= read -r s; do grep -qF -- "$s" "$tmp/new.md" || echo "$s"; done < "$tmp/spans"
  ```
  Expected: nothing, or only spans deliberately dropped. Then read old and new side by side for each section: every
  sentence is kept or deliberately dropped. Record the dropped spans and sentences, with why, for the commit message.

- [ ] **Step 4: Run the checks on the repo:** `CHEAT_REPO=$PWD dot_local/bin/executable_cheat --check` (format only
  yet; `file:///` hits in AGENTS.md and `.agents/` are fixed in Task 6), `--check-coverage` (add missing entries, or
  ignore lines with reasons for internal helpers such as `__echo_cmd`), `--check-pointers` (fix each broken pointer to
  the group or reference heading that now holds it). Re-run until only the `file:///` lines remain.

- [ ] **Step 5: Try the motivating lookups:** `cheat ocr` shows `Caps+X`; `cheat workspace` shows the Mac and Omarchy
  send-to-desktop rows; `cheat -g window` shows the window keys; `cheat -r captures` shows the Captures page. Run
  `bash tests/host-profiles.sh | tail -1`: an existing check that greps `docs/CHEATSHEET.md` for a phrase (around
  line 775, "the two agent setting exceptions") must point at the file that now holds the phrase.

- [ ] **Step 6: Commit** `docs: cheatsheet as one-line entries in groups; explanations in docs/reference`, with the
  dropped list in the body.

### Task 6: Maintenance rules and repo-level checks in CI

**Files:**
- Modify: `AGENTS.md` (§2, §5 steps 3–4), `.agents/rules/maintain-cheatsheet.md`,
  `dot_agents/skills/dotfiles-workstation-migration/SKILL.md`, `README.md`, `tests/cheat.sh`

- [ ] **Step 1: Write the failing tests** in `tests/cheat.sh`, on the real repo (`CHEAT_REPO=$repo`):
  `--check` exits 0; `--check-coverage` exits 0; `--check-pointers` exits 0; `cheat ocr` has a line with `Caps+X`;
  `cheat workspace` has one line whose WHERE column is `mac` and one whose WHERE column is `omarchy` (the
  send-to-desktop rows).

- [ ] **Step 2: Run** — `--check` fails on the `file:///` links.

- [ ] **Step 3: Update the rules:**
  - AGENTS.md §2: the entry format in five lines (group, intro with `More:`, three columns, one line, `Where`
    words), "explanations go to the group's `docs/reference/` page", "run `cheat --check`, `cheat --check-coverage`
    and `cheat --check-pointers` before committing (the tests run them too)", "a `cheatsheet \"X\"` pointer must name a
    group or a reference heading". Relative links only. §5 step 3 becomes `cheat --check` and `cheat ocr`; step 4
    names the reference pages.
  - `.agents/rules/maintain-cheatsheet.md`: the same, globs gain `dot_local/bin/*` and `dot_hammerspoon/*`;
    relative links.
  - the skill's verify step: the same commands.
  - README: one line under "Day-to-Day Cheat Sheet" linking `docs/CHEATSHEET.md` and naming `cheat`.

- [ ] **Step 4: Run** `bash tests/cheat.sh`, `bash tests/host-profiles.sh | tail -1`, `shellcheck
  dot_local/bin/executable_cheat tests/cheat.sh`, `gitleaks detect --source . -v` — all clean.

- [ ] **Step 5: Commit** `docs(agents): cheatsheet entry format, reference pages and cheat checks`

### Task 7: Private guides and ai-tooling (`~/.cfg`)

**Files:**
- Modify: `~/guides/omarchy/window-keys/README.md`, `~/guides/omarchy/caps-prefix/README.md`,
  `~/guides/macos/remote-access/README.md`, `~/guides/omarchy/README.md`,
  `~/guides/omarchy/remote-disk-unlock/README.md`, `~/ai-tooling/docs/AI_TOOLING.md`, `~/guides/machines/update.sh`

- [ ] **Step 1: Find the broken pointers:** `CHEAT_REPO=<worktree> <worktree>/dot_local/bin/executable_cheat
  --check-pointers ~/guides ~/ai-tooling`. Fix each to the group or reference heading that holds it now.
  Pointers that already resolve stay as they are.

- [ ] **Step 2: Update the rule** in `~/guides/omarchy/README.md` line 86: the cheatsheet entry and the group's
  `docs/reference/` page change in the same commit as the thing they describe.

- [ ] **Step 3: Held machines:** in `~/guides/machines/update.sh`, `hold:update` applies
  `"$HOME/.cheatsheet.md" "$HOME/.local/bin/cheat" "$HOME/.local/bin/cheatsheet" "$HOME/.local/share/cheat"`
  instead of the cheatsheet alone; update the header comment (line 6) to say "the cheatsheet and `cheat`". Check:
  `bash -n ~/guides/machines/update.sh`, `shellcheck ~/guides/machines/update.sh`, and `update.sh --status` still runs.

- [ ] **Step 4: Re-run** the pointer check from Step 1 — exit 0.

- [ ] **Step 5: Commit** with `config add <files>` and `config commit -m "docs: cheatsheet pointers and held machines
  follow the new cheat"`. No push.

---

## Finishing

Rebase `feat/cheatsheet-usability` onto `main` if needed so it fast-forwards, then fast-forward `main`. Run `chezmoi
apply` on this machine (with `chezmoi diff` first), then `cheat ocr` from a new shell. No push until asked; other
machines get it through `machines-update` after the push.
