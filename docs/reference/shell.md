# Shell and CLI Tools

[← Cheatsheet](../CHEATSHEET.md)

The shell's keys and helpers, the modern CLI tools, and the GNU tools on macOS.

## Modern CLI & Observability Tools

Modern Rust and Go tools, each under its own name and with a fallback. The commands are in the cheatsheet's [CLI Tools](../CHEATSHEET.md#cli-tools) group.

| Command | Runs | Notes |
| :--- | :--- | :--- |
| `ls` | `ls --color=auto` | The system's own `ls` on every host, in colour on a terminal. Only colour is added, so its flags (`ls -ltr`, `ls -S`) and piped output stay standard. On Omarchy this replaces Omarchy's eza `ls` (Omarchy's `lsa` follows); on macOS `userland gnu` makes it `gls --color=auto`. `\ls` skips the alias. |
| `ll` | `eza` (or `ls`) | Falls back to `ls -lah` if `eza` absent |
| `lt` | `eza --tree` | 2 directory levels, long listing with git status (`--long --git`), the same as Omarchy's (on Omarchy, Omarchy's own `lt` is kept) |
| `ltree [path]` | `eza --tree` | Recursive, with icons |
| `..` `...` `....` | `cd ..` | Omarchy's names; its own are kept there |
| `preview <file>` | `bat` | `preview config.json` |
| `fp` | `fzf` + `bat` | Preview as you type |
| `fx <file.json>` | `fx` | `fx package.json` or `curl ... \| fx` |
| `jq <filter>` | `jq` | `curl -s api.endpoint \| jq '.items[0].id'` |
| `dfh` | `duf` | Mounted filesystems and their use |
| `duh` | `dust` | `duh` or `duh -d 2` |
| `top` | `btop` | |
| `http` / `https` | `httpie` | `http GET api.github.com/users/simars` |

## Guarded Alias Architecture

In `~/.aliases`, modern aliases (`ll`, `lt`, `ltree`, `preview`, `fp`, `dfh`, `duh`, `top`) are strictly guarded with `if command -v <tool> &> /dev/null`. If a tool is not installed or unavailable on legacy architectures, the alias gracefully falls back (e.g. `ll` falling back to `ls -lah`) or remains cleanly inactive without throwing shell syntax errors.

All aliases are for interactive shells. When `~/.zshrc` is sourced by a shell that is not interactive, as Claude Code does to build its tool shell, it ends by removing every alias, including those from `~/.aliases.local`, `~/.zshrc.local` and the env files it sources. Commands then run as typed, and a helper function named like an alias (`g`, `config`) can be defined. `config` still works there as `~/.local/bin/config`.

## GNU & Linux-Compatible Tools (macOS)

On macOS, `userland` decides which variant the plain names `ls`, `sed`, `grep`, `find`, `tar`, `awk`, `make` and the rest of coreutils run. The default, `gnu`, aliases them to the GNU versions in your interactive shell only; scripts and other child processes keep Apple's tools, so macOS scripts that use BSD flags keep working. On Ubuntu the plain names are GNU already.

| Mode | What You Type | Scripts & Child Processes | Use It For |
| :--- | :--- | :--- | :--- |
| `userland gnu` (default) | GNU (`ls` is an alias for `gls`) | Apple | Everyday Linux-style work |
| `userland apple` | Apple | Apple | Following macOS docs; GNU stays available as `gsed`, `gls`, `gtar`, ... |
| `userland gnu-path` | GNU | GNU (`gnubin` first on `PATH`) | Running a Linux-minded script or Makefile from this shell |

* **Current mode:** `userland`. Switching changes the current shell only; a new shell starts in the host default.
* **Host default:** `export MACOS_USERLAND=apple` (or `gnu-path`) in `~/.zshrc.local`.
* **One Apple command in `gnu` mode:** `\sed ...` or `command sed ...` skips the alias; full paths (`/usr/bin/sed`, `/bin/ls`) always work.
* **Where the aliases stop:** after `sudo`, `xargs`, `find -exec`, `watch`, `env` and `nohup`, and inside `bash -c`, commands come from `PATH`, which is Apple's in `gnu` mode. Use the `g` name there (`find . -name '*.txt' -exec gsed -i 's/a/b/' {} +`) or switch to `userland gnu-path`.
* **Interactive shells only:** `~/.zshrc` runs `userland` only when the shell is interactive. Claude Code sources `~/.zshrc` in a non-interactive shell and replays its aliases into every command, so without this guard `date -v-1d` ran `gdate` there and failed.

| Linux Command | Formula | Notes & Example |
| :--- | :--- | :--- |
| `ls`, `cat`, `cp`, `date`, `df`, `du`, `stat`, `readlink`, `sort`, `timeout`, ... | `coreutils` | All of GNU coreutils:<br>`date -d '2 days ago'`, `readlink -f .`, `timeout 5 curl -s example.com` |
| `sed` | `gnu-sed` | In-place edit without BSD's `''` argument:<br>`sed -i 's/foo/bar/' file` |
| `grep`, `egrep`, `fgrep` | `grep` | Perl-compatible regex:<br>`grep -P '\d{3}' file` |
| `awk` | `gawk` | `awk '{ print toupper($1) }' file` |
| `find`, `xargs`, `locate` | `findutils` | `find . -name '*.log' -printf '%s %p\n'`<br>`... \| xargs -r rm` (skips `rm` when the input is empty) |
| `tar` | `gnu-tar` | `tar --exclude-vcs -czf ../src.tgz .` |
| `make` | `make` | GNU Make 4.x (`/usr/bin/make` is 3.81). |
| `bash` | `bash` | Bash 5 for `bash` and `#!/usr/bin/env bash`; `/bin/bash` stays 3.2. |
| `rsync` | `rsync` | rsync 3 instead of Apple's `openrsync`; `/usr/bin/rsync` stays. |
| `wget` | `wget` | `wget -qO- example.com` |
| `ip`, `bridge`, `ss` | `iproute2mac` | `ip addr`, `ip route get 1.1.1.1`, `ip neigh` (wraps `ifconfig`, `route` and `netstat`). |
| `watch` | `watch` | procps-ng's `watch`:<br>`watch -n 2 'docker ps'` |
| `pstree` | `pstree` | `pstree -p $$` (this shell's ancestors and children) |
| `ps`, `pgrep`, `pkill`, `uptime`, `w` | built in | BSD versions; `ps aux` and `ps -ef` both work. |
| `free`, `vmstat` | none | procps-ng (the `procps` formula) is Linux-only because it reads `/proc`; use `btop` or `vm_stat`. |

* **The same in every mode:** `bash` 5, `rsync` 3, `wget`, `timeout`, `ip`, `watch` and `pstree` are on `PATH` regardless (`/bin/bash` stays 3.2 and `/usr/bin/rsync` stays `openrsync`).
* **Scripts for both systems:** where BSD and GNU flags differ, try the GNU form first and fall back: `stat -c %Y f 2>/dev/null || stat -f %m f`. Never the other way round: GNU `stat -f` prints filesystem information and fails, so the fallback's output is appended to it. Or use a form both accept: `sed -i.bak`, `base64 -d`, `mktemp "${TMPDIR:-/tmp}/x.XXXXXX"`. Branch on `$OSTYPE` only for OS facts such as paths, launchd vs systemd, or the package manager.
* **Intel Macs (secondary hosts):** dotfiles only; their tools are installed by hand (`docs/INTEL_MACS.md`). `userland gnu` aliases only the GNU tools that are installed there: `findutils`, `gnu-sed` and `make` pour on Intel, so `sed`, `find`, `xargs` and `make` are GNU while `ls`, `grep`, `awk` and `tar` stay Apple's.

## ripgrep (`rg`) Patterns

`ripgrep` recursively searches directories for regex patterns while respecting `.gitignore`.

The patterns are in the cheatsheet's [Search](../CHEATSHEET.md#search) group. More examples: `rg "MISE_ENV_AUTO_RELOAD"`, `rg -truby "ActiveRecord"`, `rg -tpy "dataclass"`, `rg -tgo "http.Handler"`, `rg --hidden "TODO"`.

## fzf Interactive Keybindings

`fzf` provides fuzzy interactive completion directly in `zsh` sessions:

The keys are in the cheatsheet's [Shell](../CHEATSHEET.md#shell) group. In the history search (`Ctrl + R`), press `Enter` to run or `Tab` to edit on command line; `Ctrl + T` pastes the selected path at the cursor; `Alt + C` (or `Esc + C`) immediately `cd`s into the selection.

## zsh Line Editor

`~/.zshrc` gives zsh the same keys and completion on every machine: Omarchy's zsh settings, with vi keys.

| Key / setting | What it does |
| :--- | :--- |
| `Esc` | vi normal mode (`i`, `a`, `A` back to typing). Set with `bindkey -v` in `~/.zshrc`, so it no longer depends on `$EDITOR`. |
| `Alt + Left` / `Alt + Right` | Back / forward one word, staying in typing mode (left Option on the Macs, as in every Mac app). Works inside tmux and herdr too: they leave these keys to the shell. |
| `Up` / `Down` | Previous / next command that **starts with what is already typed** (empty line: every command). Insert and normal mode. |
| `→` or `End` | Accept the grey suggestion from history (`zsh-autosuggestions`). |
| `Tab` / `Shift + Tab` | Highlighted completion menu, forward / back. Case-insensitive, matches inside words, coloured like `ls`. `**<Tab>` opens fzf. |
| Syntax highlighting | Commands turn green when they exist, red when not (`zsh-syntax-highlighting`, loaded last). |
| ` command` (leading space) | Not saved to history (`HIST_IGNORE_SPACE`). |
| `# note` at the prompt | A comment, not an error (`INTERACTIVE_COMMENTS`). |
| `somedir` | `cd somedir` (`AUTO_CD`). `cd` into a symlink goes to its real path (`CHASE_LINKS`). |

* **Plugins:** `zsh-autosuggestions` and `zsh-syntax-highlighting` come from the system package: `packages.toml` (Homebrew on Apple silicon; `zsh-autosuggestions` via `omarchy pkg add` on Omarchy, whose zsh already brings syntax highlighting). An old oh-my-zsh clone of autosuggestions still works as a fallback. Without a package, zsh runs without it, and the requirement check after `chezmoi apply` prints a `WARN` with the fix.
* **Omarchy:** its zsh options pick emacs keys; `~/.zshrc` switches to vi afterwards and binds the arrows, Shift-Tab and Omarchy's `Ctrl + Alt + F/L/V` fzf keys again in vi mode.
* **`$VAR<Tab>`** completes variable names on every host (Omarchy's zsh turns this off; `~/.zshrc` turns it back on). `Ctrl + Alt + V` also picks a variable with fzf.

## Omarchy's Helpers on Every Host

On the Macs (and any host without Omarchy) `~/.zshrc` loads `~/.config/zsh/shared-helpers.zsh`, which chezmoi generates from snapshots of Omarchy's own files (`docs/omarchy-stock/shell/`), so the same helpers and keys work as on Omarchy. Interactive zsh only.

The helpers and keys are in the cheatsheet's [Omarchy Helpers](../CHEATSHEET.md#omarchy-helpers) group (the fzf keys `Ctrl + Alt + F`, `Ctrl + Alt + L` and `Ctrl + Alt + V` in [Shell](../CHEATSHEET.md#shell)).

* **`ca`** is the Antigravity CLI (`agy`, no permission prompts; Omarchy 4.6).
* **`compress dir`** makes a tar.gz of a folder; Apple's `/usr/bin/compress` stays for scripts.
* **`ssh host` (typed, interactive):** Omarchy's reconnecting ssh: a session that drops after 30 s or more reconnects until `Ctrl + C`; resets the mouse and screen modes a dead remote tmux left on. Runs in bash, as on Omarchy. Scripts, `ssh -f` and `ssh host cmd` are unchanged.

Not taken over: Linux-only helpers (`a`, `rsw`/`lsw`/`dsw`, `iso2sd`, `format-drive`, `open`); `cd` stays plain on every host (Omarchy's zoxide `cd` is removed there too; `z` / `zi` jump); `r` stays zsh's repeat-last-command on the Macs (Omarchy keeps `r` = rails); each side keeps its own prompt. Decisions: `docs/ZSH_UNIFICATION.md`. The `Ctrl + Alt` keys (and fzf's `Alt + C`) need the terminal to send Option as Alt; see "Option as Alt in the Mac Terminals" in [Terminals](terminals.md#option-as-alt-in-the-mac-terminals). Man pages go through `bat` on every host. `gum` is in `packages.toml` for `gd`.

## zoxide (`z`) Directory Jumping

`zoxide` tracks the directories you visit most frequently and jumps to them instantly using fuzzy matching.

The commands are in the cheatsheet's [Shell](../CHEATSHEET.md#shell) group: `z chezmoi` -> `~/.local/share/chezmoi`, `z work api` -> `~/workspace/work-api`, and `zi` opens an interactive `fzf` menu of scored directories.
