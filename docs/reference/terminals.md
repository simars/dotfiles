# Terminals

[← Cheatsheet](../CHEATSHEET.md)

The terminal's own tabs and splits, the keys a terminal must leave alone, and how each terminal app is set up.

## Terminal Tabs and Splits (`Cmd-b` / `Super-b`)

The terminal's own tabs and splits use tmux's letters behind a different prefix: `Cmd-b` on the Macs, `Super-b` on Omarchy (Super is Omarchy's Cmd). Press the leader, release, then the key, exactly as after `Ctrl-b` in tmux. `Ctrl-b` / `Ctrl-Space` stay tmux's and Herdr's. Any other key after the leader does nothing (it is never typed into the program); `Esc` leaves. foot has no tabs or splits; whether `Super-b` types anything there is still to be checked by hand. Native keys still work: Cmd+T, Cmd+D, Cmd+1..9 on the Macs; Ctrl+Shift+T, Ctrl+Shift+W, Ctrl+Tab on Omarchy's Ghostty.

The keys are in the cheatsheet's [Terminal Tabs and Splits](../CHEATSHEET.md#terminal-tabs-and-splits) group, the same letters on Ghostty on the Mac and on Omarchy. iTerm2 (Mac): not yet (iTerm2 leader still to come).

* **Close:** `x` / `&` close the split / the tab, and ask first while a program runs.
* **Resize:** `Alt-arrows` (Mac: left `Option`) resize 40 px, then stay in resize mode: `h` `j` `k` `l` / arrows 20 px, `Alt-arrows` 40 px; `Esc` or `Enter` to stop.
* **Reload:** `r` reloads Ghostty's config (as `r` reloads tmux and Herdr); new key bindings still need a restart.

Ghostty cannot move a split into its own tab, so `!` does nothing. Set in Ghostty's config by `dot_config/ghostty/modify_config.tmpl` (key tables `term` and `term_resize`).

## Moving Between Panes (and Where It Can Trip You)

Each layer has its own keys; the letters are the same, the prefix says which layer moves.

| Layer | Omarchy | Mac |
| :--- | :--- | :--- |
| Desktop windows | `Super+arrows` (Hyprland) | |
| Ghostty splits | `Super-b` then `h` `j` `k` `l` / arrows; `Super+Ctrl+[` `]` previous / next | `Cmd-b` then `h` `j` `k` `l` / arrows; `Cmd+Opt+arrows`; `Cmd+[` `]` |
| iTerm2 panes | | `Cmd+Opt+arrows` (iTerm2's own; no leader yet) |
| tmux and Herdr panes | `Ctrl-b` then `h` `j` `k` `l` / arrows; `Ctrl+Alt+arrows`, which also go through editor windows | Same (left Option only) |
| Vim, Neovim and LunarVim windows | `Ctrl+h` `j` `k` `l` or `Ctrl+Alt+arrows`; at the editor's edge, on into the next tmux or Herdr pane | Same |

**Editors and panes are one layer.** In tmux and Herdr, `Ctrl+Alt+arrows` in a pane that runs Vim, Neovim or LunarVim go to the editor, which moves between its windows and, at its edge, moves the pane (vim-tmux-navigator's idea, without the plugin). `Ctrl+h` `j` `k` `l` do the same from inside the editor; coming back into an editor takes `Ctrl+Alt+arrows` or `Ctrl-b h`, because tmux and Herdr leave `Ctrl+h` `j` `k` `l` to the program in the pane (zsh's `Ctrl+l` clears the screen, fzf and Claude Code use `Ctrl+j` / `Ctrl+k`). Every pane move wraps at the edge, in tmux (`select-pane`) and in Herdr (`herdr-navigate`, since Herdr's own focus stops there). One script serves the three editors: `~/.vim/plugin/pane-navigate.vim`, loaded by Vim and sourced by Neovim (`lua/plugins/shared.lua`, after LazyVim's keymaps) and LunarVim (`config.lua`).

One key cannot carry on from tmux or Herdr into the next Ghostty split: Ghostty can be told to pass a split key on when it has no split that way (`performable:`), but then Ghostty moves first and skips tmux's panes, and tmux has no way to tell Ghostty to move. Where it can trip you (seen in the configs and sources, not yet in use):

* **`;` differs.** tmux and Herdr go to the pane last used; Ghostty has no such action, so `Super-b ;` / `Cmd-b ;` goes to the previous split in layout order. Same with two splits, not always with three.
* **At the edge.** tmux and Herdr wrap (`h` in the leftmost pane goes to the rightmost), and so does an editor at its edge in a pane; Ghostty stays put, and an editor outside tmux and Herdr stops at its edge.
* **The wrong prefix does nothing, silently.** `Cmd-b h` inside tmux moves Ghostty's split, not tmux's pane; with no Ghostty split there, nothing happens. Cmd and Ctrl sit side by side on the Mac.
* **Resize mode stays on.** After `Super-b` / `Cmd-b` then `Alt-arrow`, every key but `h` `j` `k` `l`, arrows, `Alt-arrows`, `Esc` and `Enter` is ignored until `Esc` or `Enter`.
* **An editor on another host (ssh).** tmux and Herdr see `ssh`, not the editor, so `Ctrl+Alt+arrows` move the pane; inside the remote editor `Ctrl+h` `j` `k` `l` still move between its windows.
* **tmux inside Herdr, or Herdr inside tmux.** The outer one takes `Ctrl+Alt+arrows` first, and an editor talks to tmux when both are set.
* **ssh to a host without this tmux config.** Stock tmux has no `h` `j` `k` `l` or `Ctrl+Alt+arrows`; use `Ctrl-b` arrows, `o`, `;`.
* **Herdr inside tmux.** tmux takes `Ctrl-b` and `Ctrl+Alt+arrows` first (parked: `docs/FUTURE_CONSIDERATIONS.md` §11).
* **Omarchy: `Super+arrows` moves windows**, never Ghostty's splits.
* **Mac: right Option is not Alt**, so `Ctrl+right Option+arrows` does not reach tmux or Herdr; iTerm2 has no `Cmd-b` leader yet.

Other fixes considered: `docs/FUTURE_CONSIDERATIONS.md` section 12.

## Keys the Terminal Must Not Take (macOS and Omarchy)

A key reaches Claude Code, Herdr, tmux or zsh only if nothing before it takes it: first the desktop (Hyprland, macOS), then the terminal app, then Herdr or tmux. A key that is taken does something else instead (Ctrl-Enter in Ghostty made the window full screen, which hides Omarchy's top bar).

| Key | Needed by | Taken by | What to do |
| :--- | :--- | :--- | :--- |
| `Ctrl-Enter` | Claude Code: send queued messages now | Ghostty on Omarchy (full screen) | Given back by chezmoi. Full screen is `Super-F`. Where a terminal sends it as plain Enter, use `Ctrl-x Ctrl-s` |
| `Alt-1`..`9` | Herdr and tmux: go to tab / window | Ghostty on Omarchy (its own tabs) | Given back by chezmoi. Ghostty's tabs: `Ctrl-Tab`, `Ctrl-PgUp` / `Ctrl-PgDn` |
| `Ctrl-Alt-arrows` | Herdr and tmux: focus pane | Ghostty on Omarchy (its own splits) | Given back by chezmoi |
| `Ctrl-b` | Claude Code: run in the background | Herdr and tmux (the prefix) | Press it twice |
| `Super-b` | Ghostty's terminal leader on Omarchy | Hyprland, if Omarchy ever binds Super+B | Left free on purpose; after each apply the requirement check says `OK:   Super+B is free in Hyprland`, or warns and names the binding |
| `Cmd-b` | Ghostty's terminal leader on the Macs (iTerm2's too, once its leader is set up) | Nothing on macOS | |
| `Ctrl-Space` | tmux and Herdr: second prefix | macOS: Select the previous input source, while that shortcut is on | The apply turns it off on every Mac (`run_after_97_macos_defaults.sh`); these Macs never switch input language. |
| `Alt-Enter` | Claude Code: new line | Herdr and tmux (split) | `Shift-Enter` or `Ctrl-j` |
| `Alt-t` `Alt-d` `Alt-n` `Alt-w` `Alt-g` `Alt-1`..`9` ... | Claude Code (`Alt-t` thinking), zsh (`Alt-d` delete word), Herdr | Wave on Omarchy: Wave's Mac `Cmd` keys are `Alt` on Linux, and Wave cannot change them | Run agents and Herdr in Ghostty or foot on Omarchy; Wave is fine on macOS |
| `Alt-Space`, right `Alt`, `F9` | Programs | Omarchy's dictation (toggle; push to talk), once a dictation app is installed; `F9` comes from `~/.config/hypr/bindings.lua` | Not changed; delete the `F9` lines there to give `F9` back |

A running Ghostty needs a restart for changed key bindings: quit it (every window; a new window joins the running Ghostty) and start it again. Reloading its config (`Ctrl-Shift-,`) applies most other settings, but did not pick up new key bindings on 2026-11-20. `ghostty +list-keybinds` shows what Ghostty still takes.

## Option as Alt in the Mac Terminals

A Mac terminal sends `Alt` keys (`Esc` plus the key) only when Option is set to act as Meta; otherwise Option types special characters (`ƒ`, `©`, `ü`). chezmoi sets **left Option = Alt, right Option = special characters** (macOS only):

| Terminal | How chezmoi sets it |
| :--- | :--- |
| iTerm2 | Dynamic profile "Default (Left Option as Alt)" (`~/Library/Application Support/iTerm2/DynamicProfiles/chezmoi-option-as-alt.json`): the shared look "Shared Look (chezmoi)" ("Same iTerm2 on Every Mac" in [macOS Settings](macos.md#same-iterm2-on-every-mac)) with left Option `Esc+`; right Option comes from the shared look (`Normal`). chezmoi sets only its keys, adds the Claude Code workgroup triggers when missing, and keeps what iTerm2 saves there (the profile is rewritable, as the Claude Code integration asks). Make it the default once: Settings > Profiles, select it, Other Actions > Set as Default. Change looks in the repo's shared look, not in "Default" or in iTerm2's Settings. |
| Warp | **Not managed by chezmoi:** Warp syncs its settings through your Warp account and overwrote chezmoi's value. Set it once in Warp (Settings > Features > Keys: Left Option is Meta on, Right Option is Meta off); the sync carries it to the other Macs. |
| Wave | `~/.config/waveterm/settings.json`: `"term:macoptionismeta": true` (Wave has no left/right split: both Option keys act as Alt there). Only this key is set. |
| kitty | `~/.config/kitty/kitty.conf`: `macos_option_as_alt left` (with `copy_on_select clipboard`), appended under a chezmoi marker; the rest of the file is kept. |
| Ghostty | `~/.config/ghostty/config`: `macos-option-as-alt = left` (with `copy-on-select = clipboard`), the same way. |
| Herdr app | `~/.config/herdr-app/settings.json`: `"option_as_alt": "left"` (its default `auto` covers only US-style layouts, not Canadian). It reads herdr's own `~/.config/herdr/config.toml` for keys, default shell and copy on select. |

## iTerm2 Shell Integration and Claude Code (macOS)

`~/.zshrc` loads iTerm2's shell integration from the app itself, only in iTerm2 (inside tmux there too; not in Wave, Warp or SSH sessions).

The keys and utilities are in the cheatsheet's [Terminal Apps](../CHEATSHEET.md#terminal-apps) group. iTerm2's utilities (`imgcat f.png`, `it2dl f`, `it2ul`, `it2copy`, `cc-status`) are on `PATH` in iTerm2 only. Edit > Marks and Annotations > Alert on next mark notifies when the running command ends.

**Claude Code integration** (iTerm2 3.7, set up once per Mac from the menu **iTerm2 > Install Claude Code Integration**; when it asks about the dynamic profile, choose **Mark Rewritable and Install**): shows each tab's Claude Code state (working, waiting for you, idle) in iTerm2's Session Status and tab indicators, through a hook it adds to `~/.claude/settings.json`. ai-tooling's settings merge keeps that hook (it merges your live settings first and owns no `hooks` key). Undo: **iTerm2 > Uninstall Claude Code Integration**. iTerm2's separate **AI Chat** needs its own model provider and API key and is not set up.

## Ghostty over SSH (every host)

Ghostty sets `TERM=xterm-ghostty`, and ssh passes it on through every hop (Ghostty on a Mac → works → another Mac). A host without that terminal description garbles typing: zsh can't move the cursor, so each redraw appends and the history suggestion looks like typed text. chezmoi compiles Ghostty's description into `~/.terminfo` on every host whose system has none (`run_onchange_after_92_ghostty_terminfo.sh`, from `terminfo/xterm-ghostty.terminfo`; Omarchy has it from the `ghostty-terminfo` package), and the check after every apply warns if it is missing. By hand: `tic -x -o ~/.terminfo ~/.local/share/chezmoi/terminfo/xterm-ghostty.terminfo`, or from a host that has it, `infocmp -x xterm-ghostty | ssh <host> 'tic -x -'`. Refresh the copy after a Ghostty update: `infocmp -x xterm-ghostty`, keeping the file's comment lines. A session started before the fix needs `exec zsh` or a new login.

## Terminal Applications (macOS)

| App | Installed By | Notes |
| :--- | :--- | :--- |
| iTerm2 | `cask "iterm2"` in `packages.toml` | Brew adopts an existing `/Applications/iTerm.app` without replacing it. |
| Warp | `cask "warp"` in `packages.toml` | Same adoption behaviour as iTerm2. |
| Wave | `cask "wave"` in `packages.toml` | Adopt or reinstall it from a different terminal, never from inside Wave. |
| Alacritty | Not managed by Homebrew | Its cask was disabled on 2026-09-01 for failing the macOS Gatekeeper check, so install or update the app by hand. `~/.config/alacritty/alacritty.toml` is still deployed by chezmoi. |
