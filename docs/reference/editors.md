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

Every machine runs Omarchy's LazyVim setup. On Omarchy it is Omarchy's own (`omarchy-nvim`); chezmoi adds only `~/.config/nvim/lua/plugins/shared.lua`. Elsewhere chezmoi deploys a copy of it without the Omarchy-only parts (theme switcher, Wayland clipboard helper, the 19 extra theme plugins). `lazy-lock.json` and `lazyvim.json` are seeded once and then belong to Neovim (`:Lazy restore` installs the pinned commits). Needs `lazygit` and `tree-sitter-cli`.

| Key or setting | What it does | Notes |
| :--- | :--- | :--- |
| `<leader>` | Space | |
| `<leader>ff` / `<leader>fb` | Find files / buffers | snacks picker (was Telescope on the Mac) |
| `<leader>sg` or `<leader>/` | Live grep | Was `<leader>fg` on the Mac |
| `<leader>fg` | Git files | LazyVim's default |
| `<leader>gg` | lazygit | |
| `<leader>e` | File tree (neo-tree) | |
| Indent 2, relative numbers off, format on save off | Omarchy's settings | `:lua vim.g.autoformat = true` turns formatting on for the session |
| Theme | `tokyonight-night` | `lua/plugins/theme.lua`; Omarchy follows its own theme switcher |
| Treesitter | LazyVim's parsers plus `go`, `gomod`, `gowork`, `gosum` | Built on first launch (`shared.lua`) |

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
