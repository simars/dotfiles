# Cheatsheet

[← Cheatsheet](../CHEATSHEET.md)

How `cheat` finds things in the cheatsheet, and how an entry is written.

## The `cheat` Command

`cheat` (`~/.local/bin/cheat`, also called `cheatsheet`) reads `docs/CHEATSHEET.md` from the chezmoi source when it is
there, else `~/.cheatsheet.md`. It only reads files, and prints every command it runs first (`+ ...`, on stderr).

| Usage | Does |
| :--- | :--- |
| `cheat` | On a terminal with `fzf`: a picker over every entry, filtered as you type. Enter prints the entry's group; `Ctrl-O` shows the group's reference page. Without `fzf` or a terminal: the group list |
| `cheat <words>` | Entries matching every word (any case, in keys, does, where and group name), as an aligned table. A quoted phrase matches as one (`cheat "ctrl-b k"`). On a terminal, long keys wrap at their commas. Exit 1 when none do |
| `cheat -- <words>` | The same, for words that start with `-` (`cheat -- --dry-run`) |
| `cheat -g` | The groups with entry counts |
| `cheat -g <name>` | That group: heading, intro and table. A prefix or part of the name will do (`cheat -g capt`) |
| `cheat -r <name>` | The group's reference page, through `glow`, `bat`, `less` or `cat` |
| `cheat -a` | The whole cheatsheet, paged |
| `cheat --check [file]` | Check the format; one line per problem |
| `cheat --check-coverage` | Every script in `dot_local/bin` and every alias and function in `dot_aliases` has an entry, or a line in `docs/cheatsheet-coverage-ignore.txt` |
| `cheat --check-pointers [dir...]` | Every `cheatsheet "<group>"` pointer in those folders (no folder: the repo, without `tests`) names a group or a heading of a reference page |

## Writing an Entry

* **One `##` group, one table**, with the header `| Keys / Command | Does | Where |`, after an intro line that ends
  `More: [title](reference/topic.md)`.
* **The key or command is complete in its own cell:** `Caps+X`, never `X` under a `Caps+key` header.
* **One row per machine when the keys differ** (`Ctrl+Option+Cmd+1–9` on mac, `Ctrl+Alt+Super+1–9` on omarchy).
* **`Does` is one short line** (`--check` warns over 80 characters and fails over 100) naming the action in both
  platforms' words and the obvious search words (desktop/workspace, OCR, clipboard).
* **`Where`** is `mac`, `omarchy`, `linux` (every Linux host) or `all`, joined by ` · `.
* **Explanations** (how it works, setup, permissions, troubleshooting, where it lives) go to the group's reference page.
