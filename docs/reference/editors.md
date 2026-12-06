# Editors

[← Cheatsheet](../CHEATSHEET.md)

The default editor, Neovim and line endings.

## Default Editor

`~/.zshrc` sets `EDITOR` to the first of `nvim`, `vim` and `vi` found on `PATH`, and `VISUAL` to the same unless it is already set. A value already in the environment wins, so to choose another editor export both in `~/.zshenv`, which zsh reads before `~/.zshrc`. This runs before `~/.aliases` is read, so the aliases below get the chosen editor.

| Command | Purpose | Example |
| :--- | :--- | :--- |
| `e <file>` | Open in `$EDITOR` | `e notes.md` (`chezmoi edit` uses the same program; `git commit` follows `core.editor`: VS Code on macOS, `nvim` on other Linux; Omarchy sets no `core.editor`, so git follows `$EDITOR`, Omarchy's `omarchy-launch-editor`) |
| `v <file>` | Open in `$VISUAL`, or `$EDITOR` when `VISUAL` is unset (Omarchy sets only `EDITOR`) | `v notes.md` |
| `echo $EDITOR $VISUAL` | See which editor was picked | Prints `nvim nvim` where Neovim is installed, `vim vim` otherwise |

## Neovim (LazyVim, the same as Omarchy's)

Every machine runs Omarchy's LazyVim setup. On Omarchy it is Omarchy's own (`omarchy-nvim`); chezmoi adds only `~/.config/nvim/lua/plugins/shared.lua`. Elsewhere chezmoi deploys a copy of it without the Omarchy-only parts (theme switcher, the 19 extra theme plugins); Omarchy's clipboard helper comes too, with macOS added (see Clipboard below). `lazy-lock.json` and `lazyvim.json` are seeded once and then belong to Neovim (`:Lazy restore` installs the pinned commits). Needs `lazygit` and `tree-sitter-cli`.

| Key or setting | What it does | Notes |
| :--- | :--- | :--- |
| `<leader>` | Space | |
| `<leader>ff` / `<leader>fb` | Find files / buffers | snacks picker (was Telescope on the Mac) |
| `<leader>sg` or `<leader>/` | Live grep | Was `<leader>fg` on the Mac |
| `<leader>fg` | Git files | LazyVim's default |
| `<leader>gg` | lazygit | |
| `<leader>e` | File tree (neo-tree) | |
| `Ctrl+h` `j` `k` `l`, `Ctrl+Alt+arrows` | Move between windows, then on into the next tmux or Herdr pane | The same in Vim and LunarVim (`~/.vim/plugin/pane-navigate.vim`); see "Moving Between Panes" in [Terminals](terminals.md#moving-between-panes-and-where-it-can-trip-you) |
| Indent 2, relative numbers off, format on save off | Omarchy's settings | `:lua vim.g.autoformat = true` turns formatting on for the session |
| Theme | `tokyonight-night` | `lua/plugins/theme.lua`; Omarchy follows its own theme switcher |
| Treesitter | LazyVim's parsers plus `go`, `gomod`, `gowork`, `gosum` | Built on first launch (`shared.lua`) |

### Clipboard

Yanks go to the system clipboard and `p` pastes from it (LazyVim's `clipboard=unnamedplus`), as on Omarchy, also in tmux, Herdr and over SSH. Omarchy's `lua/config/remote_clipboard.lua` does this there; the other hosts get a copy of it with macOS added (`pbcopy` / `pbpaste` where Omarchy uses `wl-copy` / `wl-paste`). LunarVim loads the same file from `~/.config/lvim/config.lua` (Omarchy's on Omarchy, the copy elsewhere), so it behaves the same. It never asks the terminal to read the clipboard (OSC 52 reads), so to paste something copied on the machine you SSH'd from, use the terminal's paste (`Cmd + V`, `Super + V`).

| Where Neovim runs | A yank goes to | `p` pastes |
| :--- | :--- | :--- |
| Mac, no tmux or Herdr | the Mac clipboard (Neovim's own `pbcopy`; the helper stays out of the way) | the Mac clipboard |
| Mac, in tmux or Herdr | the Mac clipboard and tmux's buffer | the Mac clipboard (Omarchy's file unchanged would paste tmux's buffer, missing what another app copied) |
| Over SSH, in tmux | tmux's buffer, which tmux sends to your own terminal (OSC 52); the remote Mac's clipboard is left alone | tmux's buffer |
| Over SSH, no tmux | your own terminal (OSC 52) | this Neovim's last yank |

When Omarchy changes its copy, the drift report on Omarchy shows the change (`docs/omarchy-stock/nvim/`): merge it into `dot_config/nvim/lua/config/remote_clipboard.lua` and refresh the snapshot. `tests/host-profiles.sh` fails if the copy drops a stock line other than the two it replaces.

## Line Endings (Vim, Neovim, LunarVim)

`~/.vim/plugin/line-endings.vim`, which all three editors load, flags files that are not LF. Opening one prints `notes.txt: CRLF line endings; :Lf saves it with LF`, and the status line shows `[CRLF]` or `[mixed]` (in LunarVim's lualine, `CRLF` or `mixed`) until the file is saved with LF. Mixed means some lines end in CRLF and others in LF: Vim shows those lines with `^M`, and `:set ff?` still says `unix`. `~/.config/lvim/config.lua` is managed by chezmoi for this; change it with `chezmoi edit`. In Neovim, `lua/plugins/shared.lua` sources the script and puts the label first in lualine's right side.

| Command | Purpose | Example |
| :--- | :--- | :--- |
| `:Lf` | Save the file with LF: converts CRLF and mixed lines and drops a UTF-8 byte-order mark | `:Lf`, or `:Lf!` for a read-only file |
| `:set ff?` | The buffer's format (`dos` is CRLF) | Says `unix` for a mixed file; the label does not |
| `.editorconfig` in a project | Every save in that project writes LF | `root = true`, `[*]`, `end_of_line = lf`. Built into Neovim; `~/.vimrc` turns it on in Vim |
| `file <path>` | Check one file from the shell | `ASCII text, with CRLF line terminators` |
| `rg -l '\r$'` | List the files with CRLF lines | `rg -l '\r$' ~/projects/app` |
| `perl -pi -e 's/\r$//' <files>` | Convert in bulk, the same with Apple or GNU tools | `rg -l0 '\r$' . \| xargs -0 perl -pi -e 's/\r$//'` |

* Git already stores LF: `core.autocrlf=input` converts CRLF when you commit. Files outside a repository keep their CRLF until saved with `:Lf`.
* Files that end lines with CR alone (old Mac OS) are flagged as mixed; `:Lf` does not split them.
