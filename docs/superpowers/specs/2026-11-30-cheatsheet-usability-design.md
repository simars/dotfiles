# Cheatsheet Usability Design

## 1. Intent

`cheat` should answer "what's the key for X?" in one step, show a group of related keys together, and let you browse
a group from top to bottom. It should look good in the terminal, on GitHub and in a Markdown reader, and stay easy for
agents to maintain.

**Why now.** Looking up the OCR shortcut failed: searching "OCR" found nothing usable, because the Captures table's key
column says `X` and only its header says `Caps+key`. No line contains `Caps+X`. Finding related keys (moving windows
between workspaces) means reading several tables and bullet lists. Read whole in the console, the file is a wall of
text.

**Today.** `docs/CHEATSHEET.md` (891 lines, about 50 `##`/`###` sections, 169 commits) is the only source.
`dot_cheatsheet.md.tmpl` includes it into `~/.cheatsheet.md`. `cheat` (a function in `dot_aliases`) pages the whole file
with `bat`, `less` or `cat` and ignores its arguments. Many sections have become explanations (the `claude-a` paragraph is
about 400 words), and the grouping has drifted ("§2 Search & Navigation" holds Window Keys, Captures, Dictation).
AGENTS.md §2 and `.agents/rules/maintain-cheatsheet.md` require updating the file with every change and link to it with
`file:///Users/simars/...` URLs, which are broken on GitHub and Omarchy.

## 2. Goals, non-goals, anti-goals

**Goals**
1. **Lookup:** `cheat ocr` prints the matching entries (`Caps+X  Text from the screen (OCR) → clipboard`), ignoring
   case. Each entry is complete on one line: full key or command, what it does, where it works.
2. **Group:** related keys sit together in one group, such as all window and workspace moves under Window Keys.
3. **Browse:** `cheat` with no arguments opens a light picker over every entry, and one group can be printed as a neat
   table.
4. **Readable everywhere:** the same file reads well on GitHub and in a Markdown reader. The terminal view is coloured
   and aligned.
5. **Easy to maintain:** you edit one Markdown file by hand, with no build step. A test rejects a malformed entry.

**Non-goals**
- Filtering by the current machine (every entry shows where it works; that is enough for now).
- New packages. It uses `fzf`, `bat` and `glow` only if they are present.
- Replacing `README.md`'s chezmoi table or the other `docs/*.md` guides.

**Anti-goals** (failure even if it works)
- **Losing information in the move.** Every fact in today's `CHEATSHEET.md` must end up in an entry or a reference page.
- **A search that misses** because an entry's key or meaning is split across columns, headers or bullets.
- **A GitHub view worse than today's.**
- **Breaking the roughly 60 `cheatsheet "Section"` pointers** in code comments and the apply's to-do messages.

## 3. Approaches considered

- **A. The Markdown tables are the data (chosen).** `docs/CHEATSHEET.md` holds groups of strict one-line tables, and
  `cheat` reads those tables directly. GitHub shows the same file, there is no build step, and a lint test keeps the
  format honest.
- **B. A TOML data file, with the Markdown generated from it.** Every entry has all its fields by construction. But you
  edit documentation as TOML, and GitHub needs the generated file committed plus a check that it is current: more to
  maintain than A's lint.
- **C. An existing cheat tool** (`navi`, `cheat/cheat`, `tldr` pages). These suit commands with arguments, not key
  combinations, and their files read badly on GitHub. Dropped.

The user also chose to **split explanations out**: the cheatsheet keeps one-line entries, and each group links to a
`docs/reference/<topic>.md` page with the full explanation. This beat keeping explanations under each table because
they are what makes the file hard to read at a glance.

The user handed over the remaining choices of how it is built. Those below are the designer's calls.

## 4. Design

### 4.1 File layout

| Path | Holds |
| :--- | :--- |
| `docs/CHEATSHEET.md` | A short intro, a table of contents (group names linked), then one `##` section per group |
| `docs/reference/<topic>.md` | The explanations: how it works, setup, permissions, troubleshooting, where it lives. One page per group, or shared by closely related groups |
| `dot_cheatsheet.md.tmpl` | Unchanged: renders `CHEATSHEET.md` to `~/.cheatsheet.md` |
| `dot_local/bin/executable_cheat` | The viewer (replaces the `cheat` and `cheatsheet` functions in `dot_aliases`) |

`docs/` is not deployed to `$HOME` (`.chezmoiignore`). `cheat` reads reference pages from the chezmoi source,
`$HOME/.local/share/chezmoi/docs/reference`, which every chezmoi machine has. Without it, `cheat` prints the page's
GitHub URL instead.

### 4.2 Entry format (the contract the parser and the lint rely on)

Each group looks like this:

```markdown
## Captures

Screenshots, recording, text from the screen (OCR) and the colour picker. More: [Captures](reference/captures.md)

| Keys / Command | Does | Where |
| :--- | :--- | :--- |
| `Caps+C` | Screenshot of an area → clipboard | mac · omarchy |
| `Caps+X` | Text from the screen (OCR) → clipboard | mac · omarchy |
| `screen-text` | Select an area; its text goes to the clipboard (OCR without CleanShot) | mac |
```

Rules:
1. **One `##` heading per group, one table per group**, always with the three columns `Keys / Command | Does | Where`. A
   group may have a second table only if it uses the same three columns.
2. **The intro line** has at most two sentences and ends with `More: [<title>](reference/<topic>.md)`. Every group has
   one, and the link must resolve.
3. **The key or command is complete in its own cell:** `Caps+X`, never `X` under a `Caps+key` header. Prefix spellings
   stay literal: `Ctrl+Option+Cmd+←`, `Caps+Shift+1–9`, `Super-b %`.
4. **When the keys differ per machine, use one row per machine** (`Ctrl+Option+Cmd+1–9 … mac`,
   `Ctrl+Alt+Super+1–9 … omarchy`). When they are the same, use one row with `mac · omarchy`.
5. **`Does` holds one short line, no `<br>`, at most about 80 characters.** It names the action in both platforms'
   words and the obvious search words ("desktop/workspace", "(OCR)", "clipboard"), so a search finds it from either
   side.
6. **`Where` uses a fixed vocabulary**, joined by ` · `: `mac`, `omarchy`, `linux` (every Linux host, Ubuntu too),
   `all`. The lint rejects other words.
7. **Escaped pipes (`\|`) are allowed in cells.** The parser unescapes them.
8. **Group names are unique.** Renaming one means updating every pointer to it (§4.5).

### 4.3 Groups (proposed; the builder may merge or split while migrating)

Organised by what you reach for, not by where it is implemented:

1. Window Keys (focus, swap, desktop/workspace N, send window, layout, fill, rescue)
2. Captures
3. Dictation
4. Open or Switch to an App
5. Copy and Paste
6. Terminal Tabs and Splits (Ghostty leader, moving between panes)
7. tmux and Herdr
8. Wave
9. Shell (zsh line editor, fzf keys, zoxide, Omarchy's helpers on every host, the modern CLI aliases)
10. Search (`rg` patterns)
11. Git and Dotfiles (git shortcuts, `config`, chezmoi workflow, shared excludes, secret scanning)
12. Agents (`with-op`, `cld*`/`cpl*`/`csa*`/…, `claude-a`, same keys in every agent)
13. Machines and SSH (SSH hosts, Tailscale, which machine, `ssh-key-remember`, machines in step)
14. Runtimes and Editors (`mise`, project runtimes, Neovim, line endings, default editor)
15. Setup and Updates (new Mac, new Omarchy machine, after an OS update, Omarchy setup, mise on Omarchy, macOS settings,
    iTerm2 on every Mac, privacy permissions, Option as Alt, local overrides, terminal apps)
16. Docker

A section that is mostly explanation with few commands (Same iTerm2 on Every Mac, Guarded Alias Architecture) keeps a
handful of entries in its group, and the rest moves to its reference page.

### 4.4 The `cheat` command

A bash script in `~/.local/bin`, so it works where aliases are stripped (Claude Code's shell) and under `with-op`. It must
run under bash 3.2 (Intel Macs, macOS CI runners), Linux bash and Ubuntu. It only reads files.

| Usage | Does |
| :--- | :--- |
| `cheat` | On a terminal with `fzf`: a picker over every entry (`Keys  Does  Where  [Group]`), filtered as you type, ignoring case. The preview pane shows the entry's whole group. Enter prints that group; `Ctrl-O` shows the group's reference page. Without `fzf` or a terminal: the group list, as for `cheat -g` |
| `cheat <words…>` | Entries matching every word (case-insensitive, matched against keys, does, where and group name), printed as an aligned table with the group column. Exit 1 with "No entries match" when none do |
| `cheat -g` | The groups with entry counts |
| `cheat -g <name>` | That group: heading, intro and table. `<name>` matches case-insensitively, a prefix or substring is enough (`cheat -g capt`); when the name is ambiguous it lists the candidates |
| `cheat -r <name>` | The group's reference page, through `glow` if present, else `bat -l md`, else `less`, else `cat` |
| `cheat -a` | The whole cheatsheet, paged (today's behaviour) |
| `cheat --check [file]` | The lint (§4.6). Exit 1 with one line per problem |
| `cheat --check-coverage` | Every script and alias the repo defines has an entry (§4.6). Exit 1 naming each missing one |
| `cheat --check-pointers <dir>…` | Every `cheatsheet "X"` in those folders resolves (§4.5). Exit 1 with `file:line` per broken one |
| `cheat -h` | Usage |

**Output.** On a terminal: bold group headings, keys in one colour column-aligned, `Where` dimmed, and wrapped to the
terminal width so a long `Does` wraps under its column rather than across the next one. When stdout is not a terminal,
or `NO_COLOR` is set: the same table with no colour. Plain ANSI escapes via `printf`, no `gum` dependency.

**Every command is printed first** (the user's rule for utility scripts, confirmed for `cheat`): a small `run` helper
writes `+ <command>`, shell-quoted, with pipelines and redirects exactly as they run, to **stderr**, then runs it. So
`cheat ocr | head` and the tests' captured stdout carry only the results, while the terminal shows what ran. This
includes the `fzf` command before the picker opens (`fzf` uses `--height`, so the line stays visible above it) and the
pager or renderer for `-a` and `-r`. Long `awk` programs live in a file next to the script (`~/.local/bin/cheat.awk`,
from `dot_local/bin/cheat.awk`) so the printed line stays short and copyable. Tests check that each mode's stderr starts
with `+ `.

**Source file.** `$CHEATSHEET` if set (tests), else the chezmoi source's `docs/CHEATSHEET.md` when it exists (it can be
ahead of the last apply), else `~/.cheatsheet.md`.

**Parsing.** `awk` reads the `##` heading as the group, the intro line, and table rows after the header separator,
splitting on unescaped `|`. It strips backticks for display (keeping them in the Markdown) and emits one tab-separated
record per entry: `group, keys, does, where`. Every mode works from that stream.

**`cheatsheet`** stays as a second name (a symlink, `dot_local/bin/symlink_cheatsheet`).

### 4.5 Keeping pointers working

About 60 comments and messages in 48 files say `cheatsheet "Section Name"` (`cheatsheet: "Captures"`, `Cheatsheet:
"Same iTerm2 on Every Mac"`). During the move, each one is updated to the group that now holds it, or to the reference
page (`docs/reference/iterm2.md`) when the detail moved there. The test (§4.6) fails on any `cheatsheet "X"` whose `X`
is neither a `##` group in `CHEATSHEET.md` nor a heading in a `docs/reference/*.md` page. `docs/superpowers/**` (specs
and plans are records of their day) is skipped.

**Outside this repo** (designer's call, from the builder check): the private `~/.cfg` repo uses the same convention, in
`~/guides/omarchy/window-keys/README.md`, `~/guides/omarchy/caps-prefix/README.md`,
`~/guides/macos/remote-access/README.md`, `~/guides/omarchy/README.md`, `~/guides/omarchy/remote-disk-unlock/README.md`
and `~/ai-tooling/docs/AI_TOOLING.md`. They are updated in the same piece of work, in a separate commit made with
`config` (never plain git; no push). `~/guides/omarchy/README.md`'s "update `docs/CHEATSHEET.md` in the same commit"
gains "and the group's reference page". CI cannot see `~/.cfg`, so `cheat --check-pointers <dir>...` runs the same
pointer check on any folders; the plan runs it on `~/guides` and `~/ai-tooling` before committing.

**Held machines:** `~/guides/machines/update.sh`'s `hold` mode applies only `~/.cheatsheet.md`. It also applies
`~/.local/bin/cheat` (and the `cheatsheet` link), so a held machine gets the new viewer with the new file; `cheat` only
reads files, so it is safe to let through. Until a held machine has it, its old `cheat` function still pages the new
file whole.

### 4.6 Lint and tests

`cheat --check` checks:
- every group has the intro line with a `More:` link to an existing `docs/reference/*.md`;
- every table in a group has the header `Keys / Command | Does | Where` and exactly three cells per row;
- `Where` uses only the fixed vocabulary;
- no `<br>`, and no `Does` over 100 characters (a warning at 80);
- group names are unique;
- no `file:///` links in `docs/` (except `docs/superpowers/**`), `AGENTS.md`, `.agents/` or `dot_agents/`.

**Coverage (content drift).** `cheat --check-coverage` (added at the user's request after approval) fails when a command
exists but no entry names it:
- every script in `dot_local/bin` (`executable_<name>`, `executable_<name>.tmpl`, `symlink_<name>`, by target name);
- every alias and function name defined in `dot_aliases`;

must appear in some entry's `Keys / Command` cell (as the first word of a backticked command, so `` `cheat -g <name>` ``
covers `cheat`). Internal helpers are listed in `docs/cheatsheet-coverage-ignore.txt`, one name per line with a `#`
reason, and an ignored name that no longer exists is an error too, so the list cannot rot. The message names the
command and the file it came from (`not in the cheatsheet: screen-text (dot_local/bin/executable_screen-text): add an
entry, or list it in docs/cheatsheet-coverage-ignore.txt with a reason`), so an agent can fix it in one step. Keys
defined in Hammerspoon, keyd, Herdr or Ghostty configs are not extracted (too varied to parse reliably); the written
rule (§4.7) covers them.

`tests/host-profiles.sh` (run in CI on Ubuntu and both macOS runners) gains:
- `cheat --check-coverage` passes on the repo, and fails on a fixture with an undocumented alias, an undocumented
  script and a stale ignore entry;
- `cheat --check docs/CHEATSHEET.md` passes;
- every `cheatsheet "X"` pointer in the repo resolves (§4.5);
- behaviour on a small fixture cheatsheet (`tests/fixtures/cheatsheet.md`): `cheat ocr` and `cheat OCR` print the
  `Caps+X` row; `cheat move desktop` matches only rows with both words; `cheat -g capt` prints the group; an ambiguous
  `-g` lists the candidates; `cheat nothing-matches` exits 1; output piped has no escape codes; an escaped `\|` survives;
  each lint rule rejects a broken fixture;
- a real-file smoke check: `cheat ocr` finds `Caps+X`, and `cheat workspace` finds both the Mac and the Omarchy
  send-to-desktop rows.

### 4.7 Maintenance rules

- **AGENTS.md §2** and **`.agents/rules/maintain-cheatsheet.md`**: one line per entry in the §4.2 format, explanations go
  to the group's reference page, and `cheat --check` and `cheat --check-coverage` run before committing (the tests run
  both too). Replace the `file:///Users/...` links with
  relative ones, and the verify step `zsh -c 'source dot_aliases && cheat | head'` with `cheat --check` plus a sample
  lookup.
- The rule's globs gain `dot_local/bin/*` and `dot_hammerspoon/*` (keys are defined there too).
- `dot_agents/skills/dotfiles-workstation-migration/SKILL.md`: the same verify step.
- `README.md`: one line linking to the cheatsheet and to `cheat`.

### 4.8 Migration

1. Write the new `CHEATSHEET.md` and the `docs/reference/*.md` pages from today's file, section by section.
2. **No-loss check:** every non-blank line of today's file is accounted for in an entry or a reference page, or
   deliberately dropped as a duplicate. The builder lists the dropped lines in the PR or commit message for review.
3. Update the pointers (§4.5) and the maintenance rules (§4.7).
4. Remove the `cheat`/`cheatsheet` functions from `dot_aliases`. A function would shadow the script.

## 5. Constraints

- Bash 3.2 compatible. Works with GNU and BSD `awk`/`sed` (use the forms both accept). No new packages.
- Work in a worktree under `~/.local/share/chezmoi-worktrees/`, not nested inside the source.
- Conventional commits as Simar Singh, no agent trailers. Linear history. No push without an explicit ask.
- The repo's existing rules hold: shellcheck clean, gitleaks clean, the test suite passes on all CI runners.

## 6. Left to the builder

- The final group list and names (§4.3 is a proposal), and which reference pages groups share.
- The exact colours and the column widths.
- The `fzf` key bindings beyond Enter and `Ctrl-O`.
