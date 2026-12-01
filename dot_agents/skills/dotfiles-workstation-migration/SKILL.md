---
name: dotfiles-workstation-migration
description: Use when migrating a new or existing workstation (Apple Silicon arm64, Intel x86_64, or Omarchy Linux) to modern chezmoi, mise, and hybrid age dotfiles, conducting pre-apply impact audits, adopting legacy thoughtbot/rcm dotfiles, or running post-apply verification.
---

# Dotfiles Workstation Migration

## Overview

A safe, idempotent, and reversible workflow for bootstrapping or migrating developer workstations to modern dotfiles managed via **`chezmoi`**, **`mise`**, and **hybrid `age` encryption**. 

**Core principle:** NEVER overwrite active configurations or delete legacy repositories without an upfront impact audit, pre-apply safety backup, and evidence-based post-apply verification.

---

## When to Use

Use this process whenever:
- Onboarding a new workstation (macOS Apple Silicon `arm64`, macOS Intel `x86_64`, or Omarchy Linux).
- Migrating a machine from legacy dotfiles systems (e.g. thoughtbot `rcm`, symlink farms, or bare git repos like `~/.cfg`).
- Applying major template refactors or new runtime versions across machines.
- Running health checks or post-migration verification on existing setups.

Do NOT use for:
- Routine single-file edits on an already verified workstation (use standard `chezmoi edit` and `chezmoi apply`).

---

## The 7-Stage Migration Workflow

```
[1. Discovery] ──> [2. Impact Audit] ──> [3. Pre-Apply Fixes] ──> [4. Safety Backup]
                                                                          │
[7. Document & Push] <── [6. Test Matrix] <── [5. Live Apply] <──────────┘
```

### Stage 1: Pre-Flight Discovery & Architecture Identification
Run environment discovery before touching any files:
```bash
# 1. Architecture and OS
uname -m && uname -s

# 2. Existing Homebrew / Package Manager state
which brew && brew --prefix
which chezmoi && chezmoi --version

# 3. Existing Legacy Storage & Invariants
ls -ld ~/.cfg ~/dotfiles ~/dotfiles-local ~/.aliases ~/.zshrc.local 2>/dev/null || true

# 4. Identity & Secret Files Presence
ls -la ~/.ssh/id_rsa ~/.ssh/id_rsa.pub ~/.config/chezmoi/key.txt ~/secrets.env 2>/dev/null || true
```

**Key Architectural Invariants:**
* **Apple Silicon (`arm64`):** Homebrew prefix is `/opt/homebrew`.
* **Intel Mac (`x86_64`):** Homebrew prefix is `/usr/local`. `chezmoi apply` installs no packages there; install tools by hand with `docs/INTEL_MACS.md` in the chezmoi source, and never `brew install` a formula its check reports as `compile` (Homebrew on Intel builds those from source).
* **Linux (Omarchy):** only the `[omarchy]` packages of `packages.toml`, with `omarchy pkg add` from a terminal. Omarchy keeps its own Neovim, Alacritty, Starship and mise configs; tmux and Herdr are shared, and chezmoi adds only `shared.lua` to Neovim and `conf.d/50-shared.toml` to mise (`AGENTS.md` section 4.2).

---

### Stage 2: Deep Impact Analysis & Dependency Audit
Inspect the precise diff against active files and identify potential collisions:

1. **Check Template State & Data:**
   ```bash
   chezmoi init
   chezmoi data
   ```
2. **Review Diff Line-by-Line:**
   ```bash
   chezmoi diff
   ```
   * **PATH Hierarchy:** Ensure `mise` shims, `~/.local/bin`, and Homebrew bin are preserved.
   * **Local Sources:** Ensure `.zshrc` preserves sourcing for machine-specific configs (`~/.aliases`, `~/.zshrc.local`, `~/secrets.env`, and the work env files that `~/.zshrc.local` sources).
   * **Git Config:** Verify `name`, `email`, editor (`code --wait` on macOS), and URL rewrites.
3. **Audit Dangling Symlinks:**
   Scan for files in `$HOME` that point to legacy dotfiles repositories:
   ```bash
   find ~ -maxdepth 3 -lname '*dotfiles/*' 2>/dev/null
   ```
4. **Inventory Legacy Version Managers & Project Pins:**
   mise replaces asdf, rbenv, pyenv and nvm, but it does not adopt their installs, and it reads `.ruby-version`, Gemfile `ruby` lines, `.python-version` and `.nvmrc` only for the tools listed in `idiomatic_version_file_enable_tools`. A pin nothing honours fails silently: the project runs the system runtime.
   ```bash
   # Old managers, their installed versions, and the architecture of each binary (x86_64 = Intel-era leftover)
   ls -d ~/.asdf/installs/*/* ~/.rbenv/versions/* ~/.pyenv/versions/* ~/.nvm/versions/node/* 2>/dev/null
   file ~/.rbenv/versions/*/bin/ruby ~/.pyenv/versions/*/bin/python3 2>/dev/null
   # Home-level pins: the sync script runs `mise install` in $HOME, so these install (or compile) during apply
   ls -la ~/.tool-versions ~/.ruby-version ~/.python-version ~/.nvmrc ~/.node-version ~/Gemfile 2>/dev/null
   # Project pins (after apply, `mise-audit` does this properly)
   find ~ -maxdepth 5 \( -type d -name '.?*' -prune \) -o -type f \( -name .tool-versions -o -name .ruby-version -o -name .python-version -o -name .nvmrc \) -print 2>/dev/null
   ```
   Note old patch pins (for example Python `3.11.7`): mise verifies GitHub attestations on prebuilt Python and Ruby, and builds without them fail to install.

---

### Stage 3: Upfront Bottleneck Remediation
Resolve known friction points before applying:

* **Homebrew Cask Collisions:**
  If an application was previously downloaded manually (e.g. `/Applications/Wave.app`), adopt it into Homebrew first:
  ```bash
  brew install --cask --force <app-name>
  ```
* **Homebrew Dependency Tab Warnings:**
  If `brew` warns of circular dependencies (e.g., `libtiff`, `webp`), refresh local receipts:
  ```bash
  brew reinstall libtiff webp
  ```
* **Age Binary Encryption Engine:**
  Ensure `useBuiltin = false` is configured under `[age]` in `.chezmoi.toml.tmpl`. This directs chezmoi to use `/opt/homebrew/bin/age` or `~/.local/bin/age`, preventing mixed-case `ssh-rsa` recipient errors.

---

### Stage 4: Mandatory Safety Backup
Create both a target file directory backup and a full archive of legacy repositories:

```bash
# 1. Target files backup
BACKUP_DIR="$HOME/.dotfiles.backup.$(date +%Y%m%d_%H%M%S)"
mkdir -p "$BACKUP_DIR/.config" "$BACKUP_DIR/.ssh"
cp -P ~/.zshrc ~/.zprofile ~/.gitconfig ~/.tmux.conf "$BACKUP_DIR/" 2>/dev/null || true
cp -P ~/.ssh/config "$BACKUP_DIR/.ssh/" 2>/dev/null || true
[[ -d ~/.config/herdr ]] && cp -RP ~/.config/herdr "$BACKUP_DIR/.config/"
[[ -d ~/.config/mise ]] && cp -RP ~/.config/mise "$BACKUP_DIR/.config/"

# 2. Legacy repository tarball archive (if legacy ~/dotfiles exists)
if [[ -d "$HOME/dotfiles" ]]; then
    tar -czf "$HOME/.dotfiles.legacy.$(date +%Y%m%d_%H%M%S).tar.gz" -C "$HOME" dotfiles
fi
```

---

### Stage 5: Live Apply & Execution Monitoring
Execute dry-run first, followed by live apply:

```bash
# Dry run verification
chezmoi apply -v --dry-run

# Live execution
chezmoi apply -v
```

Monitor during execution:
1. **Package Provisioning:** on Apple silicon only, Homebrew `brew bundle --no-upgrade` (including `vim`, `neovim`, `herdr`, and modern CLI utilities: `eza`, `bat`, `btop`, `duf`, `dust`, `httpie`, `jq`, `fx`).
2. **Intel Macs and Linux:** the package script only prints that it skipped. On an Intel Mac, install the tools afterwards with `docs/INTEL_MACS.md`: its bottle check, the standalone binaries, and the optional git build for the global hooks.
3. **Editor Automation:** LunarVim (`lvim`) installed automatically via unattended installer once `neovim` and runtimes are present.
4. **Runtime Compilation:** `mise install --yes` (Node 22, Go latest, Python 3.12 + httpie/pip/ruff/black/pytest). This installs the global tools only; project pins are listed by the `mise-audit` warning at the end of the apply and installed in Stage 6.
5. **Post-Apply Hooks:** Keychain enrollment. Secret scanning is the global gitleaks hook from `~/.gitconfig` (`git hook list pre-commit` lists it in any repo); this repository installs no hook of its own.

---

### Stage 6: Post-Apply Verification Matrix
Validate all subsystems in a fresh login interactive shell (`zsh -lic`):

```bash
# 1. Prompt & PATH
zsh -lic 'TERM=xterm-256color starship prompt && echo "PATH: $PATH"'

# 2. Core CLI Tools & Terminal Orchestrator
zsh -lic 'which zoxide fzf rg tmux age gitleaks herdr && herdr --version'

# 3. Modern CLI Utilities
zsh -lic 'which eza bat btop duf dust http jq fx'

# 4. Modern & Legacy Shell Aliases
zsh -lic 'type fp ll lt ltree preview dfh duh top'
zsh -lic 'type b && type migrate && type s'
if alias config &>/dev/null; then
    zsh -lic 'config status --short'
fi

# 5. Dynamic FZF Bat Preview Verification
zsh -lic 'head -n 20 ~/.zshrc | bat --style=numbers --color=always'

# 6. Editor Ecosystem (Vim, Neovim, LunarVim)
zsh -lic 'which vim && vim --version | head -n 1'
zsh -lic 'which nvim && nvim --version | head -n 1'
zsh -lic 'which lvim && lvim --version | head -n 1'

# 7. Directory Navigation Functions
zsh -lic 'type z && type zi'

# 8. Polyglot Runtimes: global tools, then every project pin under $HOME
zsh -lic 'mise current && go version && python --version && node --version'
zsh -lic 'mise-audit'               # lists pins mise has not installed; exit 0 means none
zsh -lic 'mise-audit --install'     # then re-run mise-audit; record anything still FAILED
# Outside any project, ruby must still be the system one (no global ruby on purpose)
(cd ~ && zsh -lc 'ruby -v')         # expect /usr/bin/ruby's version, not a mise Ruby

# 9. Git & SSH Configuration
zsh -lic 'git config user.email && git config core.editor'
ssh -T -p 443 git@ssh.github.com

# 10. Hybrid Age Round-Trip Test
TMP_DIR=$(mktemp -d)
TMP_KEY="$TMP_DIR/key.txt"
TMP_PUB=$(age-keygen -o "$TMP_KEY" 2>&1 | grep "Public key:" | awk '{print $3}')
MSG="VERIFICATION_TEST_$(date +%s)"
ENCRYPTED=$(echo "$MSG" | chezmoi encrypt --age-recipient "$TMP_PUB")
DECRYPTED=$(echo "$ENCRYPTED" | age -d -i "$TMP_KEY")
[[ "$DECRYPTED" == "$MSG" ]] && echo "SUCCESS: Age crypto verified"
rm -rf "$TMP_DIR"

# 11. Workstation Cheatsheet & Agentic Maintenance Verification
command -v cheat && cheat --check && cheat ocr
test -f ~/.cheatsheet.md && grep -q "^## Captures" ~/.cheatsheet.md && echo "SUCCESS: ~/.cheatsheet.md verified"
test -f ~/.local/share/chezmoi/AGENTS.md && test ! -e ~/AGENTS.md && test ! -e ~/CLAUDE.md && echo "SUCCESS: agent instructions are repo-only"
```

#### Multi-Platform Subsystem Verification Matrix

| Subsystem / Component | Verification Command | Apple Silicon Mac (`arm64`) | Intel Mac (`x86_64`) | Omarchy Linux | Verification Strategy & Invariants |
|---|---|---|---|---|---|
| **Cheatsheet Command** | `command -v cheat && cheat --check && cheat ocr` | `cheat` on `PATH` (`~/.local/bin`) | `cheat` on `PATH` | `cheat` on `PATH` | A script, not a function; lints and searches `docs/CHEATSHEET.md` in the source, falls back to `~/.cheatsheet.md` |
| **Cheatsheet File** | `test -f ~/.cheatsheet.md` | Present & up-to-date | Present & up-to-date | Present & up-to-date | Managed via `dot_cheatsheet.md.tmpl`, rendered from single source `docs/CHEATSHEET.md` |
| **Agentic Invariants** | `test ! -e ~/AGENTS.md && test ! -e ~/CLAUDE.md` | Repo-only | Repo-only | Repo-only | `AGENTS.md` (and its `CLAUDE.md` symlink) stay in `~/.local/share/chezmoi` via `.chezmoiignore`, so agents read them only when working in the repo |
| **Prompt & Shell** | `starship prompt` | Native `/opt/homebrew` | By hand: `/usr/local` or `~/.local/bin` | Omarchy's own | Fast, deterministic prompt with git status & exit codes |
| **Core Utilities** | `which zoxide fzf rg tmux age gitleaks herdr` | Native Homebrew bottles | By hand: bottles or standalone binaries (`docs/INTEL_MACS.md`) | pacman (Omarchy) | Zero compilation overhead; modern CLI tools installed |
| **Observability Tools** | `which eza bat btop duf dust http jq fx` | Native Homebrew bottles | By hand: Homebrew / `~/.local/bin` / `mise` | pacman / `mise` | Guarded aliases degrade safely on Tier 3 Intel |
| **Modern Aliases** | `type fp ll lt ltree preview dfh duh top` | Modern `eza`, `bat`, `duf`, `dust`, `btop` | Guarded `ls -lah`, `bat`, `duf`, `dust`, `btop` | Guarded aliases active | Idempotent aliases across all architectures |
| **Bare-Repo Invariant** | `type config` | Active (`alias config=...`) | Active (`alias config=...`) | Active (`alias config=...`) | Preserved for legacy bare repo interaction (`~/.cfg`) |
| **Polyglot Runtimes** | `mise current` (Node, Go, Python) | Managed by `mise` | Managed by `mise` | Managed by `mise` | Fully isolated polyglot environment |
| **Project Runtime Pins** | `mise-audit` | Prebuilt Ruby/Python, attestation-checked | Python prebuilt; Ruby only on purpose (`MISE_RUBY_COMPILE=true`) | Prebuilt (glibc) | Exit 0 = every pin under `$HOME` installed; EOL Ruby 2.x stays `FAILED` on macOS (containers) |
| **Hybrid Age Crypto** | `chezmoi encrypt` + `age -d` | RSA & native Age keys | RSA & native Age keys | Standalone Age keys | Round-trip encryption and decryption verified |

---

### Stage 7: Legacy Decommissioning & Documentation Feedback
Once all verifications pass:

1. **Promote Remaining Assets to Chezmoi (if not already done):**
   * Global gitignore: `dot_gitignore`
   * Commit template: `dot_gitmessage`
   * Shell aliases: `dot_aliases`
   * Classic vim: `dot_vimrc`
   * Tool configs: `dot_psqlrc`, `dot_gemrc`, `dot_rspec`
2. **Prune Dangling Symlinks:**
   Remove obsolete thoughtbot symlinks (`~/.rcrc`, `~/.bin`, `~/.git_template`, `~/.zsh`).
3. **Retire Legacy Directory:**
   Safely remove `~/dotfiles` (backed up in tarball).
4. **Retire Legacy Version Managers:**
   Once `mise-audit` passes (or lists only accepted failures), remove `~/.asdf`, `~/.rbenv`, `~/.pyenv` and `~/.tool-versions` after checking nothing references them (shell files, editor settings, launchd plists, repo `.vscode/settings.json`). Go's module cache is read-only, so run `chmod -R u+w` on the tree before `rm -rf`. Keep any tool that lives only there: compare `~/.asdf/installs/golang/*/packages/bin` with `~/go/bin`.
4. **Document & Push:**
   Update `docs/TESTING_AND_VERIFICATION_GUIDE.md` and `docs/FUTURE_CONSIDERATIONS.md` with machine-specific findings, commit with Gitleaks check, and push to `origin/main`.

---

## Troubleshooting & Platform Edge Cases

| Symptom | Root Cause | Remediation |
|---|---|---|
| `mixed case` error on age recipient | Chezmoi built-in Go age library does not handle RSA SSH recipients. | Set `useBuiltin = false` in `.chezmoi.toml.tmpl` to invoke `/opt/homebrew/bin/age` or `~/.local/bin/age`. |
| `brew bundle` hangs compiling LLVM | Unbottled formula on an Intel Mac, which Homebrew builds from source. | Intel Macs are no longer automated: install by hand with `docs/INTEL_MACS.md`, and never `brew install` a formula its check reports as `compile`. |
| Cask install fails with `already an App at ...` | App was previously downloaded outside Homebrew. | Adopt before apply: `brew install --cask --force <app>`. |
| Prompt fails with `TERM=dumb` in non-interactive tests | Subshell launched without full terminal emulation. | Run with `TERM=xterm-256color zsh -lic 'starship prompt'`. |
| `zi: command not found` | `zoxide` or `fzf` missing from package registry. | Both must be declared in `.chezmoidata/packages.toml` (Apple silicon); on an Intel Mac, install them by hand (`docs/INTEL_MACS.md`). |
| `promptStringOnce` hangs in headless SSH | Automated script lacks interactive `/dev/tty`. | Provide default parameters in `.chezmoi.toml.tmpl` so headless runs resolve automatically. |
| `Host key verification failed` during headless clone | GitHub SSH host key not pre-cached in `~/.ssh/known_hosts`. | Add `StrictHostKeyChecking accept-new` to SSH client config (`private_dot_ssh/private_config.tmpl`). |
| Unbottled `herdr` or `neovim` on Intel macOS | Homebrew Tahoe x86_64 lacks bottles for modern formulae. | Install the standalone binaries by hand (`docs/INTEL_MACS.md`, section 3). |
| `No GitHub artifact attestations found for python@X` on every `python` call in a project | The project pins an old patch release whose prebuilt build has no attestations; mise auto-installs on each call and refuses it. | Pin the latest patch of the same minor in the project (`mise ls-remote python 3.11 \| tail -1`). Do not disable `github_attestations`. |
| A project runs `/usr/bin/ruby` (or the global Python/Node) despite its `.ruby-version`, Gemfile `ruby` line, `.python-version` or `.nvmrc` | mise ignores idiomatic version files for tools not in `idiomatic_version_file_enable_tools`, and with no mise Ruby there is no shim, so the system one answers without an error. | Keep `ruby`, `python` and `node` in that setting (chezmoi's mise config does), then `mise-audit --install`. |
| `WARN: python3 resolves to ~/.local/bin/python3 in a login shell, ahead of mise's shim` | Something put a runtime into `~/.local/bin`, which `.zprofile` places before the mise shims, most often `uv python install` or a hand-made link to a uv Python. It wins in every project, pin or not. | Remove that link. uv tools keep working: their venvs point at uv's own Python directory, and a versioned `python3.X` link does not collide with mise. |
| `no precompiled ruby found for core:ruby@X on macos` | macOS hosts set `ruby.compile = false`. On Apple silicon only EOL Ruby lacks a prebuilt build (compiling it would need OpenSSL 1.1, which Homebrew no longer ships); Intel Macs have no prebuilt Rubies at all. | EOL pins: run that project in a container. Otherwise compile on purpose: `MISE_RUBY_COMPILE=true mise install ruby@X`. |
| Unbottled modern CLI utilities on Intel macOS (`bat`, `dust`, `fx`, `eza`) | Homebrew on Intel (Tier 3) has no bottle for them and would build them from source. | Standalone binaries by hand for `bat`, `dust`, `fx` (`docs/INTEL_MACS.md`); `httpie` via `default-python-packages`; guarded `ll` alias safely degrades to `ls -lah`. |
