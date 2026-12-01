# Agents

[← Cheatsheet](../CHEATSHEET.md)

The coding agents: shortcuts, secrets with `with-op`, the alternate Claude account, shared settings and Claude Code's shell.

## 1Password-Aware Runner and Agent Shortcuts (`with-op`, `cldo`, `cldy`, ...)

`with-op <command...>` runs a command under `op run` when the current directory has a `.op-env` or a `.env`; with neither it runs the command untouched. `.op-env` lists 1Password Environment IDs (not names), one per line with `#` comments allowed, and each becomes `--environment <id>`; when two define the same variable the last one wins. `.env` is passed as `--env-file=.env`, so `op://` references in it resolve, and a legacy `OP_TARGET_ENVIRONMENT=<id>` line in it adds one more Environment. Only the current directory is checked, not its parents. It passes `--no-masking`: with secrets loaded, `op run` otherwise pipes output through a masking filter, interactive tools such as `claude` see no terminal, and `claude` falls into `--print` mode. The cost is that a secret the command prints shows in clear text. Before running, it prints `→ <command>` to the terminal (stderr, only when it is one, so pipes and agents never see it); without `.op-env` or `.env` the line ends `(no .op-env or .env: no secrets)`. It is a function (bash and zsh), so it also works where aliases are stripped.

| Command | Expands to | Use |
| :--- | :--- | :--- |
| `with-op <cmd>` | `op run --no-masking [--environment <id>]... [--env-file=.env] -- <cmd>` | Any command that needs the project's 1Password secrets. |

| Agent | `o` (secrets) | `y` (no prompts) | `oy` (both) | Plain |
| :--- | :--- | :--- | :--- | :--- |
| Claude Code | `cldo` = `with-op claude` | `cldy` = `claude --dangerously-skip-permissions` | `cldoy` | `claude` |
| Copilot | `cplo` = `with-op copilot` | `cply` = `copilot --yolo` | `cploy` | `copilot` |
| Cursor agent | `csao` = `with-op cursor-agent` | `csay` = `cursor-agent --yolo` | `csaoy` | `cursor-agent` |
| Cursor editor | `csro` = `with-op cursor .` | none | none | `cursor` |
| Codex | none | `cdxy` = `codex --dangerously-bypass-approvals-and-sandbox` | none | `codex` |
| Antigravity | none | `agyy` = `agy --dangerously-skip-permissions` | none | `agy` |

The letters mean the same for every agent: `o` runs it under `with-op` (the project's 1Password secrets), `y` adds its no-prompt flag, `oy` does both, and the plain name is the tool itself. Only Claude, Copilot and Cursor get `o`, since they are the agents used with project secrets. Each alias exists only where its tool is installed, and extra arguments append (`cldy -p "hi"`). Codex has no `--yolo`: its flag also turns off its sandbox. `cld` and `csr` were replaced by `cldo` and `csro`. These are aliases, so interactive shells only.

**Alternate Claude account (`claude-a`, `-a` suffix).** For when the main account's credits run out: `claude-a` (a script in `~/.local/bin`, so it also works under `with-op` and without aliases) runs `claude` on the alternate account with its own config directory, `~/.claude-a`. Its own directory because in the main one claude sends the main account's ID, cached in `~/.claude.json`, with every request, so usage shows against the main login although the token pays. Before each start it syncs `~/.claude-a` from the main config: every entry of `~/.claude` is linked (settings, `CLAUDE.md`, rules, skills, commands, hooks, plugins, themes, `projects` with session history and memory, history), except the per-account and per-process ones (sign-in, org policy and settings caches, sessions, jobs, daemon, telemetry, caches); `~/.claude.json` is copied without its account keys (`oauthAccount`, cached usage, org and model data), so MCP servers, preferences and project trust follow, while the alternate account keeps its own values for those keys, its own trusted folders and the MCP servers it added itself (`claude-a mcp add`; one removed from the main config goes from it too). An entry of its own where a link now belongs moves to `~/.claude-a/.pre-link/`. `claude-a --resume` continues a session the main account started. `claude-a --sync` only syncs and `--sync --dry-run` prints without changing anything; each command it runs is printed (`→ ...`, to a terminal when starting claude), never the token. `cldo-a`, `cldy-a` and `cldoy-a` are `cldo`, `cldy` and `cldoy` on it. It signs in with its own login when it has one, else with a long-lived token. The login (`CLAUDE_CONFIG_DIR=~/.claude-a claude auth login`, or `/login` inside `claude-a`) is stored for `~/.claude-a` only, never touching the main sign-in, and brings claude.ai connectors, the organisation's plugins and Remote Control; `claude-a` uses it whenever `~/.claude-a/.claude.json` has an `oauthAccount`, which a login writes and a token never does. The token goes in `CLAUDE_CODE_OAUTH_TOKEN`: the last `CLAUDE_A_OAUTH_TOKEN=` line of `~/.config/ai-tooling/secrets.env` (chmod 600, never committed; read, not sourced), or `CLAUDE_A_OAUTH_TOKEN` in the environment, made with `claude setup-token`; it makes model requests only, so connectors, the organisation's plugins, Remote Control and `/schedule` are off. Do either in a browser signed in as the alternate account: one still signed in to the main account signs in, or mints a token for, the main account. It warns when `ANTHROPIC_API_KEY` or `ANTHROPIC_AUTH_TOKEN` would outrank its sign-in. **Its own plugins and servers:** a token brings no claude.ai connectors or organisation plugins, so `claude-a` adds what stands in for them, for itself only, when these files exist: `~/.config/claude-a/settings.json` (passed as `--settings=`; enables plugins on top of the shared settings) and `~/.config/claude-a/mcp.json` (passed as `--mcp-config=`; servers for `claude-a` only). Which plugins and servers is a personal choice, so they come from `~/ai-tooling` (private), whose deploy, run by every `chezmoi apply`, links both files and installs the plugins they enable where missing, leaving them off in the main config, which has the connectors. Sign in to each one in `/mcp` inside `claude-a`, as yourself: MCP sign-ins are stored per config directory, so the main config's stay untouched. claude.ai-only connectors (Microsoft 365, Claude Docs, custom ones) stay with plain `claude`.

| Command | Expands to |
| :--- | :--- |
| `claude-a` | sync, then `CLAUDE_CONFIG_DIR=~/.claude-a claude`, with its login or `CLAUDE_CODE_OAUTH_TOKEN=<CLAUDE_A_OAUTH_TOKEN>` |
| `claude-a --sync [--dry-run]` | the sync alone |
| `~/.config/claude-a/settings.json`, `mcp.json` | plugins and MCP servers for `claude-a` only (from `~/ai-tooling`) |
| `cldo-a` | `with-op claude-a` |
| `cldy-a` | `claude-a --dangerously-skip-permissions` |
| `cldoy-a` | `with-op claude-a --dangerously-skip-permissions` |

## Same Keys in Every Agent

The CLI coding agents get the same three settings: vim keys in the prompt, copy on select, and the mouse. The values come from `[agent_usability]` in `.chezmoidata/agents.toml`, they apply only where the agent is set up (its folder exists or its command is installed), and each apply puts every value back and leaves the rest of the file alone. A `false` writes the agent's opposite value; it does not leave the key alone. Two cases differ, and their rows say how: Antigravity drops `editorMode` instead of writing a value, and Claude Code's copy on select lives in `~/.claude.json`, which chezmoi does not write, so the apply only reports it when it is off. A setting an agent does not have says "not available".

| Agent | File | Vim keys | Copy on select | Mouse |
| :--- | :--- | :--- | :--- | :--- |
| Claude Code | `~/.claude/settings.json` | `editorMode` | on by default; kept in `~/.claude.json`, which chezmoi does not write; the apply's to-do list says if it is off | no setting: `env.CLAUDE_CODE_DISABLE_MOUSE` (`"1"` turns the mouse off; removed when on), with `tui` set to `fullscreen` |
| Copilot CLI | `~/.copilot/settings.json` | `editorMode` | `copyOnSelect` | `mouse` |
| Cursor's agent (`cursor-agent`) | `~/.cursor/cli-config.json` | `editor.vimMode` | not available | not available |
| Antigravity (`agy`) | `~/.gemini/antigravity-cli/settings.json` | `editorMode` `vim`, which Antigravity's settings check accepts; off removes the key (its default), since it rejects `normal` | on is its default, so the key is removed (it drops `true` itself); `copyOnSelect` `false` is written only when off | always on in its full-screen mode; no setting |
| Codex | `~/.codex/config.toml` (`[tui]`) | `vim_mode_default` | `copy_on_select = "always"` | not available (Codex has only `mouse_scroll_speed`) |

`cursor-agent` reads `$XDG_CONFIG_HOME/cursor/cli-config.json` instead of `~/.cursor/cli-config.json` when `XDG_CONFIG_HOME` is set. Nothing here sets it, so the managed file is the one Cursor uses.

## Claude Code's Shell (macOS and Omarchy)

Claude Code runs its Bash tool in bash, not zsh. Claude writes bash, and zsh differs from it in ways that break those commands: `"$sha:path"` applies the `:a` or `:s` modifier, `"$r[: ]"` is read as an array subscript, and an unquoted `$pair` is not split on spaces. `~/.zprofile` therefore exports `CLAUDE_CODE_SHELL`: Homebrew's bash 5, or Apple's `/bin/bash` 3.2 where Homebrew has none (Intel Macs). Claude Code then sources `~/.bashrc` instead of `~/.zshrc`. That file is deployed by chezmoi and defines no aliases, because an alias also blocks a function of the same name. On Omarchy, interactive zsh exports `CLAUDE_CODE_SHELL=/usr/bin/bash` from `~/.zshrc`, and Claude Code reads Omarchy's `~/.bashrc` there (not managed by chezmoi).

| Command | Purpose | Example |
| :--- | :--- | :--- |
| `echo $CLAUDE_CODE_SHELL` | See which bash Claude Code will use | `/opt/homebrew/bin/bash`. Takes effect for `claude` started from a new terminal |
| Ask Claude to run `echo "$BASH_VERSION"` | Confirm the tool shell | Prints `5.3...`. Empty output means it is still zsh |
| `export CLAUDE_CODE_SHELL=/bin/zsh` | Go back to zsh on one host | In `~/.zshenv`, which zsh reads before `~/.zprofile` |
| `~/.bashrc.local` | Host additions to Claude's bash | Lines installers append to `~/.bashrc` (fzf, LM Studio) belong here |
