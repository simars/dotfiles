# Runtimes (mise)

[← Cheatsheet](../CHEATSHEET.md)

Runtimes and tools come from `mise`; projects pick their own versions.

## Environment & Runtime Management (`mise`)

`mise` is the polyglot runtime and tool version manager powering the workstation (managing Node, Python, Go, and developer utilities).

The commands are in the cheatsheet's [Runtimes (mise)](../CHEATSHEET.md#runtimes-mise) group.

* **`mise use <tool>@<ver>`** sets the runtime version for the current directory (creates `.tool-versions` or updates `mise.toml`): `mise use node@22`; `mise use -g python@3.12` sets the global default.
* **`mise install`** installs all runtime versions specified in `.tool-versions` or `mise.toml`; `mise doctor` verifies shims, PATH ordering, plugin health and configuration sanity.
* **`mise-audit`** lists the runtime pins under `$HOME` that mise has not installed (also run, as a warning, after every `chezmoi apply`); `mise-audit --install` runs `mise install` in every project with a missing pin, then reports what still failed.

## mise on Omarchy

Omarchy owns `/etc/mise/conf.d/` and `~/.config/mise/config.toml`; chezmoi never touches either. Since omarchy 4.6 it declares no mise tools there: the agent CLIs (`claude`, `codex`, `copilot`, `agy`, `opencode`, `cursor-agent`), `gh`, `uv` and `nodejs` are packages, and mise keeps only the runtimes set up from Install > Development (`go`, `node` here). Whether mise there also follows projects' own version files is one switch, `omarchy_mise_project_settings` in `.chezmoidata/omarchy.toml`:

| | **A** (`false`) | **B** (`true`, current) |
| :--- | :--- | :--- |
| What chezmoi deploys | Nothing for mise. `~/.config/mise/conf.d/50-shared.toml` renders empty, so an apply deletes an earlier copy | `~/.config/mise/conf.d/50-shared.toml`: version files for python and ruby, `uv_venv_auto`, prebuilt Rubies only (`ruby.compile = false`) |
| `.python-version`, `.ruby-version`, Gemfile `ruby` | Ignored by mise | Pick the runtime in that project |
| `.nvmrc`, `.node-version` | Ignored by mise | **Also ignored**: Omarchy's npm-based agent CLIs run, and auto-update, on the `node` mise picks for the folder, so a project must not change it. Pin a Node project with `mise use --env local node@<version>` |
| A repo's uv `.venv` | Not switched on (use `uv run`, or `source .venv/bin/activate`) | Switched on at `cd` |
| `.tool-versions`, `mise.toml`, `mise.local.toml` | Read | Read |
| Pinning a repo | `mise use --env local ruby@$(cat .ruby-version)` writes `mise.local.toml` (globally git-ignored) | Nothing to do for Python and Ruby; `mise install` once if the version is missing |

| Task | Command |
| :--- | :--- |
| Which option is live | `chezmoi execute-template '{{ .omarchy_mise_project_settings }}'` (`true` is B) and `mise settings get idiomatic_version_file_enable_tools` (`["python", "ruby"]` is B, `[]` is A) |
| Switch for good | Set the value in `.chezmoidata/omarchy.toml`, commit, then on Omarchy `chezmoi diff ~/.config/mise` and `chezmoi apply ~/.config/mise` |
| Try the other option without a commit | Add `omarchy_mise_project_settings = false` (or `true`) under `[data]` in `~/.config/chezmoi/chezmoi.toml` (wins over the repo value until `chezmoi init` rewrites the file), then `chezmoi apply ~/.config/mise`. Remove the line and apply again to go back |
| Pin a project mise does not follow by itself | `mise use --env local python@3.12` (unpinned repos), `mise use --env local node@22.13.0` (`.nvmrc` repos), then `mise install` |

**`omarchy install dev-env`:** `go`, `python` and `node` only add or install the global runtime Omarchy already declares, and are safe. **Never `dev-env ruby`:** it installs a global Rails and writes `idiomatic_version_file_enable_tools = ["ruby"]` into `~/.config/mise/config.toml`, which replaces this repository's list and silently stops `.python-version` from being followed. The requirement check after `chezmoi apply` warns when the effective list is not python and ruby and names the file that set it. Fix: `mise settings add idiomatic_version_file_enable_tools python`. Rails stays per project: `bundle install`, then `bin/rails`; a new app with `bundle init && bundle add rails && bundle exec rails new . --force`.

**Habits:** run `omarchy update`, `omarchy pkg …` and `uv tool install` from `~`, not inside a pinned repo; install Python CLIs with `uv tool install` or `omarchy pkg add`, not as loose `#!/usr/bin/env python3` scripts.

Neither option sets `go.set_gobin = false` (bash on Omarchy never puts `~/go/bin` on `PATH`). The deprecated `python.default_packages_file` is gone everywhere: the other hosts install global Python packages with a postinstall hook in `config.toml`, which chezmoi does not manage on Omarchy. So on Omarchy `go install` writes to the current Go version's `bin` directory, which is on `PATH` until the next Go upgrade. Install Go tools you keep with `mise use -g go:<module>@latest` (for example `mise use -g go:github.com/air-verse/air@latest`): mise builds each one into its own directory, so it survives Go upgrades, lists it in Omarchy's `~/.config/mise/config.toml`, and `mise up --bump` updates it. `mise-audit` is not deployed on Omarchy.

## Project Runtimes

Projects choose their runtime; nothing global changes outside them.

* **Files mise reads:** `.tool-versions`, `mise.toml`, and (enabled in `~/.config/mise/config.toml`) `.ruby-version`, a Gemfile `ruby "3.2.3"` line, `.python-version`, `.nvmrc` and `.node-version`. On Omarchy (option B above) only the Python and Ruby ones.
* **Ruby:** no global version, so outside a project `ruby` is macOS's `/usr/bin/ruby`. mise never compiles Ruby on its own on macOS: Apple silicon installs prebuilt Rubies and refuses versions that have none (EOL 2.x), and Intel Macs have no prebuilt Rubies. Compile on purpose with `MISE_RUBY_COMPILE=true mise install ruby@<version>` (or `MISE_RUBY_COMPILE=true mise-audit --install`).
* **Go:** `go.mod` is not read as a pin (Go runs older modules on the newest toolchain); pin an exact Go in `.tool-versions` if a project needs one. `go install` writes to `~/go/bin`, which is on `PATH` (on Omarchy, see *mise on Omarchy* above).
* **Pin fails with `No GitHub artifact attestations found`:** the pinned patch release has no signed build. Pin the latest patch of the same minor instead: `mise ls-remote python 3.11 | tail -1`.
