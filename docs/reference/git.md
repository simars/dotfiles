# Git

[← Cheatsheet](../CHEATSHEET.md)

Git shortcuts, the shared exclude list, the commit hooks and credential helpers, and the legacy `config` bare repository.

## Git Command Shortcuts

The shortcuts are in the cheatsheet's [Git](../CHEATSHEET.md#git) group. The `git` aliases come from `~/.gitconfig`: `git aa` (`git add --all`), `git ap` (`git add --patch`), `git ci` (`git commit -v`), `git pf` (`git push --force-with-lease`), `git st` (`git status`) and `git branches` (`git for-each-ref ...`: branches with relative commit age, author and branch name). `g` (`git`) and the `gcm` / `gcam` / `gcad` commits are Omarchy's helpers ([Omarchy Helpers](../CHEATSHEET.md#omarchy-helpers)).

* **Clone over SSH:** `git clone git@github.com:<owner>/<repo>.git`. Git rewrites no URLs, so an `https://` clone stays HTTPS: fine for public repositories, but private ones then ask for a token. Clone your own and work repositories with the SSH URL.
* **`gh config set git_protocol ssh`:** set by every apply when it is not, globally and for github.com (`-h github.com`: `gh auth login` writes its own value, which wins). Makes `gh repo clone` store SSH URLs. Check with `gh config get -h github.com git_protocol`.
* **Move a clone to SSH:** `git remote set-url origin git@github.com:<owner>/<repo>.git`, for an existing clone whose `git config --get remote.origin.url` starts with `https://github.com/`.

## Legacy Atlassian Bare Repository Invariant (`config`)

Before migration to `chezmoi`, dotfiles were historically tracked via an unmanaged Git bare repository located at `~/.cfg`.

* **Bare Repo Alias:**
  ```bash
  alias config='/usr/bin/git --git-dir=$HOME/.cfg/ --work-tree=$HOME'
  ```
* **Usage & Invariant Rules:**
  * Use `config status` or `config diff` to inspect legacy unmigrated files during audits.
  * Never commit new files to `config`. All active workstation dotfiles are strictly managed by `chezmoi`.
  * The `config` alias is preserved in `.zshrc` to protect historical auditability and prevent legacy automation breaks.
  * `~/.local/bin/config` runs the same command in shells that do not have the alias: Claude Code's bash, scripts, `xargs`. Interactive zsh still uses the alias.
  * `~/.cfg` no longer depends on the retired thoughtbot `~/dotfiles`: its hook shims are gone and it inherits the global `~/.gitignore`. Its `info/exclude` is its own list (secret files and clutter, written by the private repository's installer), not the shared list below, which hides kinds of files `~/.cfg` tracks (`*.local`, `*.env*`, `*.csv`, `bin/`).

## Shared Per-Repo Git Exclude List

Repositories created under the retired thoughtbot `init.templatedir` link `.git/info/exclude` to one shared list (media, archives, `*.env*`, `*.sql`, `*.csv`, `node_modules/`, Claude Code runtime files), managed by chezmoi at `~/.config/git/info-exclude`.

| Task | Command | Description |
| :--- | :--- | :--- |
| **Edit the list** | `chezmoi edit ~/.config/git/info-exclude` | Change patterns once; every linked repo picks them up on `chezmoi apply`. |
| **Link a new repo** | `ln -sfn ~/.config/git/info-exclude .git/info/exclude` | Opt a fresh clone into the shared list (new clones no longer get it automatically). |
| **Explain a match** | `git check-ignore -v <path>` | Show which list and line ignores a path (`.git/info/exclude:<line>:<pattern>`). |

## Secret Scanning & Identity Guard on Commit/Push (Git 2.54+)

Every `git commit`, in any repo, runs `~/.config/git/hooks/gitleaks-pre-commit` through `hook.gitleaks` in `~/.gitconfig` to scan staged changes for secrets. In addition, `~/.config/git/hooks/git-identity-guard` runs on `pre-commit` (`hook.identity-pre-commit`), `commit-msg` (`hook.identity-commit-msg`), and `pre-push` (`hook.identity-pre-push`) to enforce that the author and committer match the expected global identity (`~/.gitconfig`, whose work `includeIf` rules include `~/.gitconfig.work`, plus `~/.gitconfig.local`) and that no `Co-Authored-By:` trailer is present. A repo's own `.git/hooks/*` still runs after them.

| Task | Command | Description |
| :--- | :--- | :--- |
| **See active hooks** | `git hook list pre-commit` | Lists `gitleaks` and `identity-pre-commit` plus any repo hook (`git hook list commit-msg` and `git hook list pre-push` list the message and push guards). Empty output means this git is older than 2.54 and nothing runs. |
| **False positive** | `gitleaks:allow` comment on the line | Lets that line through; for findings you cannot annotate, add their fingerprint to `.gitleaksignore`. |
| **Skip once** | `git commit --no-verify` | Bypasses all pre-commit and commit-msg hooks for this commit only (`git push --no-verify` for pre-push). |
| **Opt a repo out** | `git config hook.gitleaks.enabled false` | Disables the secret scan in the current repo only (or `hook.identity-pre-commit.enabled false`, etc. for the identity guard). |
| **Scan by hand** | `gitleaks git --pre-commit --staged --redact` | Same check the hook runs, without committing. |
| **Check requirements** | `git --version` | The global hooks need git >= 2.54 (`.chezmoidata/requirements.toml`). Every `chezmoi apply` ends with a check: a `WARN` when git is older (the hooks then do not run on that machine), a `FAIL` when `gitleaks` is missing, each with its fix. |
| **Intel Macs: git for the hooks** | `~/.local/bin/git --version` | Apple's git there stops at 2.50.1 and Intel Homebrew has no git bottle: build git into `~/.local` by hand (`docs/INTEL_MACS.md`, section 4), or commits there go unscanned. |
| **Intel Macs: what Homebrew can install** | The check in `docs/INTEL_MACS.md`, section 1 | Lists each formula as `installed`, `pour` (safe to `brew install`) or `compile` (do not: Homebrew on Intel builds it from source, as it once did for 7 hours). |

## Git Credential Helpers

`git-helper-check` (every host, `~/.local/bin`) reads every credential helper in git's config (system, `~/.gitconfig`, `~/.config/git/config`) and names each one whose program is missing, with the file it comes from and the exact fix (`git config --file FILE --replace-all KEY '!gh auth git-credential' 'OLD'`, after a backup). That broke HTTPS to GitHub once, when `gh` moved from mise to a package and the helper kept mise's old path; a Homebrew upgrade can do the same on a Mac. Every apply runs it (a broken helper is a warning on the to-do list), as do `update-check` and `machines-update --check`. `-v` also lists the helpers that are fine. Never fix one with `gh auth setup-git`: it writes `~/.gitconfig`, which chezmoi manages.
