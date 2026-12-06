# tmux and Herdr

[← Cheatsheet](../CHEATSHEET.md)

One tmux and Herdr config on every machine: sessions, the prefix keys, and the Herdr app.

## tmux Sessions

`tat` (`~/.local/bin/tat`, deployed by chezmoi) opens the tmux session named after the current directory, so each project keeps its own session that survives a detach. Dots and colons in the directory name become dashes (`my.app` gives `my-app`), because tmux cannot target a session name that contains them. `tat` prints the tmux command it runs (`→ tmux new-session -As my-app`) when stderr is a terminal. It is a POSIX `sh` script adapted from [thoughtbot/dotfiles](https://github.com/thoughtbot/dotfiles/blob/main/bin/tat).

The commands are in the cheatsheet's [tmux and Herdr](../CHEATSHEET.md#tmux-and-herdr) group.

* **`tat`:** `cd ~/code/my.app && tat` attaches `my-app`, creating it on first use; `tat scratch` gives an explicit session name. Inside tmux, `tat other-project` switches the client to that session instead of nesting one, creating it first if needed. After `Ctrl-b d` (detach), `tmux ls` lists sessions and `tat` re-attaches.
* **`tm`:** alias for `tmux new-session -A -s main` (in `~/.aliases`, so bash has it too).
* **`Ctrl-b !`** breaks the current pane out into its own window: press `Ctrl-b`, release, then `Shift-1`. herdr binds the same keys to move the pane into a new tab.
* **`Ctrl-b J`** moves the current pane into another window you pick: press `Ctrl-b`, release, then `Shift-j`. The program keeps running; a window left empty closes (in Herdr a tab, and a workspace left without tabs). herdr binds the same keys for its tabs.

## tmux and Herdr Keys

One config on every machine. The prefix is `Ctrl-b` or `Ctrl-Space` (Omarchy's old prefix) in both; Herdr needs 0.9.2 or later for `Ctrl-Space`, in its running server too (the apply's to-do list says when the server is older). Press the prefix, release, then the key. `Alt` chords need Option-as-Meta in a Mac terminal. On Omarchy, Super+Alt+K and Super+Ctrl+K list every key. New panes open zsh in both (tmux `default-shell`, Herdr `default_shell`), whatever shell started the server.

| Key | tmux | Herdr |
| :--- | :--- | :--- |
| `h` `j` `k` `l` (or arrows) | Focus pane left, down, up, right | Same |
| `{` `}` / `Shift-h` `Shift-l` | Swap pane up, down / left, right | Same |
| `Alt-arrows` (after the prefix) | Resize pane (tmux default) | Same |
| `"` `-` (or `Alt-Enter`) | Split, new pane below | Same |
| `%` `v` (or `Alt-Shift-Enter`) | Split, new pane to the right | Same |
| `x` (or `Alt-Esc`) | Kill pane (asks first) | Close pane (asks first) |
| `z` / `;` / `o` | Zoom / last pane / next pane | Same |
| `Shift-e` | Spread the current pane and its neighbours evenly (tmux `E`) | Make every pane in the tab equal, by `herdr-equalize` (Herdr has no such action; the script evens each split's ratio), as Ghostty's leader `Shift-e` does |
| `!` | Break pane into a new window | Move pane into a new tab |
| `Shift-j` | Move the pane into another window: pick it in `choose-tree`, the pane joins on the right (`join-pane -h`) | Same, in a popup that lists every other tab of every workspace (fzf, or a numbered list without it), by `herdr-join`, which unzooms first as tmux does; `Esc` (fzf) or Enter with no number (list) cancels |
| `Space` / `Alt-1`..`7` | Next preset layout / pick one: side by side, stacked, main on top, main on the left, tiled, main at the bottom, main on the right | Same, by `herdr-layout` (it rebuilds the tab through a temporary tab; programs keep running) |
| `Ctrl-o` / `Alt-o` | Rotate the panes forward / back (the next pane becomes the main pane; focus stays on the place) | Same, by `herdr-layout` |
| `c` / `,` / `&` | New / rename / kill window (asks first) | New / rename / close tab (asks first) |
| `1`..`9` (or `Alt-1`..`9`), `n` `p` | Go to window | Go to tab |
| `Alt-Left` / `Alt-Right` | Not bound (Omarchy's stock: previous / next window); passed to the pane, where zsh jumps a word | Same, for tabs |
| `R` `C` `K` `P` `N` | Rename / new / kill (asks first) / previous / next session | `Shift-r` (or `$`) `Shift-c` `Shift-k` `Shift-p` `Shift-n` for workspaces (closing asks first) |
| `s` / `w` | Choose session / choose window (tmux defaults) | Workspace picker (both keys) |
| `(` / `)` | Previous / next session (tmux defaults) | Previous / next workspace |
| `f` | Find window (tmux default) | Goto picker |
| `q` | Show pane numbers; press one to jump (tmux default) | Goto picker (also `g`); Herdr has no pane numbers |
| `r` | Reload config | Same |
| `[` | Copy mode (`v` select, `y` copy) | Same |
| `e` | Open the scrollback in `$EDITOR` (popup) | Same |
| `Shift-t` | Rename pane (tmux: pane title) | Same |
| `?` | Key list (Omarchy's menu on Omarchy) | Help |
| `d` | Detach | Same |
| `Ctrl-Alt-arrows` / `Ctrl-Alt-Shift-arrows` | Focus (through Vim, Neovim and LunarVim windows on the way, wrapping at the edge) / resize pane, no prefix | Same (`herdr-navigate`) |
| `b`, `Shift-o`, `Shift-s`, `Shift-g` | | Sidebar, notification target, settings, new git worktree |

On the Macs `Ctrl-arrows` after the prefix never arrive (macOS switches Spaces or opens Mission Control), so tmux's 1-cell resize and Herdr's resize mode work only on Omarchy; resize with `Alt-arrows` after the prefix, or `Ctrl-Option-Shift-arrows`.

**The Herdr app** (`herdr-app`, a separate program from terminal Herdr) has no prefix; chezmoi edits its `~/.config/herdr-app/keys.json` (never creates it: open the app once, let it install herdr-core on a Mac, then `chezmoi apply`) so the same chords work. Any edit makes that whole file yours, so an app update's new default keys do not arrive by themselves; the apply's to-do list says when the app version changed.

| Action | Terminal Herdr | Herdr app |
| :--- | :--- | :--- |
| Select tab 1..9 | `Alt-1` .. `Alt-9` | Same |
| Previous / next space | `Alt-Up` / `Alt-Down` | Same |
| Previous / next agent | — (terminal Herdr has no agent keys) | `Alt-Shift-Up` / `Alt-Shift-Down` |
| Split below / right | `Alt-Enter` / `Alt-Shift-Enter` | Same |
| Close pane | `Alt-Esc` | Same |
| Focus pane | `Ctrl-Alt-arrows`, through editor windows too (`herdr-navigate`) | `Ctrl-Alt-arrows`, panes only (the app's own keys) |
| Move tab left / right | `Alt-Shift-Left` / `Alt-Shift-Right` | Same |
| New tab | prefix `c` | `Ctrl-Shift-T` |
| Split down (stack) | prefix `"` or `Alt-Enter` | `Ctrl-Shift-E` |
| Split right (side by side) | prefix `%` or `Alt-Shift-Enter` | `Ctrl-Shift-O` |
| Close pane | prefix `x` | `Ctrl-Shift-X` |
| Zoom | prefix `z` | `Ctrl-Shift-Z` |
| Close tab | prefix `&` | `Ctrl-Shift-W` |
| New space | prefix `C` | `Ctrl-Shift-N` |
| Rename tab | prefix `,` | `F2` |

From a phone: `herdr` attaches to terminal Herdr's sessions; `hc` lists the Herdr app's terminals and attaches (`Ctrl+\` detaches; `hc attach --observe <terminal>` only watches).

tmux keys Herdr lacks: paste buffers (`]` `#` `=`), command prompt (`:`), mark (`m`), move or pick a window by number (`.` `'`), and `PageUp` into copy mode.

`omarchy refresh tmux` (or `herdr`) puts Omarchy's stock file back; `chezmoi apply ~/.config/tmux/tmux.conf` (or `~/.config/herdr/config.toml`) restores the shared one.
