---
description: Maintain workstation cheatsheet whenever shell aliases, packages, scripts, keybindings or run_onchange scripts are modified
globs:
  - "dot_aliases"
  - ".chezmoidata/packages.toml"
  - "dot_zshrc.tmpl"
  - "run_onchange_*"
  - "dot_local/bin/*"
  - "dot_hammerspoon/*"
---

# Rule: Maintain Workstation Cheatsheet

> **Scope & Triggers:** This rule is automatically triggered whenever referencing, adding, modifying, or removing configurations in:
> - `dot_aliases`
> - `.chezmoidata/packages.toml`
> - `dot_zshrc.tmpl`
> - `run_onchange_*` (e.g. bootstrap scripts, package installers, runtime hooks)
> - `dot_local/bin/*` (commands) and `dot_hammerspoon/*` (keybindings)

Whenever modifying any of the triggered files above, the agent **MUST** adhere to the following mandatory workflow:

1. **Update [`docs/CHEATSHEET.md`](../../docs/CHEATSHEET.md)** with one line per entry:
   - Under `## <Group>`: an intro line ending `More: [<title>](reference/<topic>.md)`, then a table headed exactly `| Keys / Command | Does | Where |`.
   - Keys spelled in full in their own cell (never a bare suffix like `+X`, never relying on a header); one row per machine when keys differ.
   - `Does` names both platforms' words and the obvious search words; `--check` warns over 80 characters and fails over 100. `cheat` searches keys, does, where and group, not intros.
   - `Where` words: `mac`, `omarchy`, `linux`, `all`, joined by ` · `.

2. **Put explanations in the group's reference page**, [`docs/reference/`](../../docs/reference/), not in the table. Keep section titles as headings: a `cheatsheet` pointer (the command followed by a quoted title) must name a group or a reference heading. Internal helpers needing no entry go in `docs/cheatsheet-coverage-ignore.txt` as `name  # reason`.

3. **Verify:** run all three (the tests run them too). From the source use `CHEAT_REPO=$PWD`, since `~/.local/bin/cheat` reads `~/.local/share/chezmoi` by default:
   ```bash
   CHEAT_REPO=$PWD dot_local/bin/executable_cheat --check
   CHEAT_REPO=$PWD dot_local/bin/executable_cheat --check-coverage
   CHEAT_REPO=$PWD dot_local/bin/executable_cheat --check-pointers
   ```

4. **Atomic Commits:**
   - Commit configuration/code changes and the cheatsheet and reference updates together, in the same commit or task.
   - Never submit code changes that alter available utilities, packages, aliases or keys without updating the documentation.
