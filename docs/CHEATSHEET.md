# Cheatsheet

Every key and command these machines set up, one line each, in groups; each group links to a reference page with the
explanations.

**How to use:** `cheat <word>` finds entries (`cheat ocr`), `cheat -g <group>` shows a group, `cheat -r <group>` its
reference page, and `cheat` alone opens a picker over everything.

**Groups:** [Window Keys](#window-keys) · [Captures](#captures) · [Dictation](#dictation) ·
[Open or Switch to an App](#open-or-switch-to-an-app) · [Copy and Paste](#copy-and-paste) ·
[Terminal Tabs and Splits](#terminal-tabs-and-splits) · [tmux and Herdr](#tmux-and-herdr) ·
[Wave Panes and Tabs](#wave-panes-and-tabs) · [Terminal Apps](#terminal-apps) · [Shell](#shell) ·
[CLI Tools](#cli-tools) · [GNU Tools on macOS](#gnu-tools-on-macos) · [Omarchy Helpers](#omarchy-helpers) ·
[Search](#search) · [Git](#git) · [chezmoi and Dotfiles](#chezmoi-and-dotfiles) · [Agents](#agents) ·
[Machines and SSH](#machines-and-ssh) · [Runtimes (mise)](#runtimes-mise) · [Editors](#editors) ·
[Setup and Updates](#setup-and-updates) · [macOS Settings](#macos-settings) · [Docker](#docker) ·
[Cheatsheet](#cheatsheet-1)

## Window Keys

Focus, swap and move windows between desktops/workspaces, fill, lay out and rescue them; Caps Lock held is the prefix. More: [Window Keys](reference/windows.md)

| Keys / Command | Does | Where |
| :--- | :--- | :--- |
| `Ctrl+Option+Cmd+arrows`, `Caps+arrows` | Focus the window in that direction, across screens too | mac |
| `Ctrl+Alt+Super+arrows`, `Caps+arrows`, `Super+arrows` | Focus the window in that direction | omarchy |
| `Ctrl+Option+Cmd+Shift+arrows`, `Caps+Shift+arrows` | Swap the focused window with the one in that direction | mac |
| `Ctrl+Alt+Super+Shift+arrows`, `Caps+Shift+arrows`, `Super+Shift+arrows` | Swap the focused window with the one in that direction | omarchy |
| `Ctrl+Option+Cmd+1–9`, `Caps+1–9` | Go to desktop/workspace N of the screen under the mouse | mac |
| `Ctrl+Alt+Super+1–9`, `Caps+1–9`, `Super+1–9` | Go to workspace/desktop N of this monitor | omarchy |
| `Ctrl+Option+Cmd+Shift+1–9`, `Caps+Shift+1–9` | Send (move) the window to desktop/workspace N of its screen, and go with it | mac |
| `Ctrl+Alt+Super+Shift+1–9`, `Caps+Shift+1–9`, `Super+Shift+1–9` | Send (move) the window to workspace/desktop N, and go with it | omarchy |
| `Caps+J` | Jump to a window: search open windows by title, app or desktop | mac · omarchy |
| `Ctrl+Option+Cmd+L`, `Caps+L` | Lay out (tile) this screen's windows once, like Hyprland's dwindle | mac |
| `Ctrl+Option+Cmd+F`, `Caps+F` | Fill the screen with the window (full screen, maximize); again restores it | mac |
| `Ctrl+Alt+Super+F`, `Caps+F` | Omarchy's own full-screen-desktop toggle | omarchy |
| `Super+F` | Full screen | omarchy |
| `Cmd+Ctrl+U`, `Ctrl+Option+Cmd+U`, `Caps+U` | Window rescue: unhide the app, restore minimized and off-screen windows here | mac |
| `Cmd+Ctrl+Shift+U` | Window rescue for every app | mac |
| `Super+Ctrl+U`, `Ctrl+Alt+Super+U`, `Caps+U` | Window rescue: every minimized and off-screen floating window to this workspace | omarchy |
| `Super+M` | Minimize the window | omarchy |
| `Cmd+Tab`, then `Option`, then let go of `Cmd` | Restore one minimized window while switching apps | mac |
| `Ctrl+Down` | App Exposé: all of an app's windows, minimized ones too | mac |
| `Fn+Ctrl+C`, `Fn+Ctrl+F` | Center / fill (maximize) the active window (macOS's own) | mac |
| `Fn+Ctrl+Shift+arrows` | Arrange several windows (macOS's own tiling) | mac |
| `open -g "hammerspoon://window-rescue"` | Window rescue over SSH (`?all=1` for every app); logs to window-rescue.log | mac |
| `open -g "hammerspoon://window-keys-probe"` | When a window will not move to another desktop: log the spots that drag it | mac |
| `hidutil property --set '{"UserKeyMapping":[]}'` | Give Caps Lock back if Hammerspoon crashed | mac |

## Captures

Screenshots, screen recording, text from the screen (OCR) and the colour picker, on the Caps layer. More: [Captures](reference/captures.md)

| Keys / Command | Does | Where |
| :--- | :--- | :--- |
| `Caps+C` | Screenshot of an area → clipboard | mac · omarchy |
| `Caps+Shift+C` | Screenshot of the full screen → clipboard | mac · omarchy |
| `Caps+X` | Text from the screen (OCR) → clipboard | mac · omarchy |
| `Caps+V` | Record the screen (screen recording, video); `Caps+V` again stops | mac · omarchy |
| `Caps+M` | Capture menu (CleanShot's All-in-One on the Mac) | mac · omarchy |
| `Caps+P` | Colour picker (color): the pick copied as `#RRGGBB` on the Mac | mac · omarchy |
| `Ctrl+Option+Cmd+C`, `Ctrl+Option+Cmd+X`, `Ctrl+Option+Cmd+V`, `Ctrl+Option+Cmd+M`, `Ctrl+Option+Cmd+P` | The same captures without Caps Lock | mac |
| `Ctrl+Alt+Super+C`, `Ctrl+Alt+Super+X`, `Ctrl+Alt+Super+V`, `Ctrl+Alt+Super+M`, `Ctrl+Alt+Super+P` | The same captures without Caps Lock | omarchy |
| `Cmd+Ctrl+Esc` | Stop a screen recording (macOS's own stop key) | mac |
| `Cmd+Shift+3`, `Cmd+Shift+4`, `Cmd+Shift+5` | macOS's own screenshot keys (still work) | mac |
| `Print`, `Alt+Print`, `Super+Print`, `Super+Ctrl+Print`, `Super+Ctrl+C` | Omarchy's own screenshot and capture keys (still work) | omarchy |
| `screen-text` | Select an area; its text goes to the clipboard (OCR without CleanShot) | mac |
| `screen-text --dry-run` | Print the commands `screen-text` would run | mac |
| `omarchy-capture-text` | Text from the screen (OCR), what `Caps+X` runs | omarchy |

## Dictation

Hold a key and talk; let go and the text is typed where the cursor is (speech to text, voice typing). More: [Dictation](reference/dictation.md)

| Keys / Command | Does | Where |
| :--- | :--- | :--- |
| `Right Option` (held alone) | Dictate while held, after 0.3 s held alone (push to talk) | mac |
| `Right Alt` (held) | Dictate while held (push to talk, Omarchy's own) | omarchy |
| `Caps+Space` | Start / stop dictation (speech to text, voice typing) | mac · omarchy |
| `Alt+Space` | Start / stop dictation (Omarchy's own) | omarchy |
| `F9` | Omarchy's dictation key, from `~/.config/hypr/bindings.lua` | omarchy |
| `Globe` twice | Apple's dictation, as macOS's Keyboard settings have it | mac |
| `dictation-switch` | Show which dictation backend is in use | mac · omarchy |
| `dictation-switch apple`, `dictation-switch superwhisper` | Use Apple's dictation or Superwhisper | mac |
| `dictation-switch voxtype`, `dictation-switch superwhisper` | Use Voxtype or Superwhisper | omarchy |
| `dictation-switch --dry-run` | Only print the commands a switch would run | mac · omarchy |
| `~/guides/dictation/vocab.sh status` | Check the shared vocabulary (terms, replacements) | mac · omarchy |

## Open or Switch to an App

Hold Caps Lock, tap O, then a letter: the app opens, or comes to the front if it runs (Esc or 3 seconds cancels). More: [Open or Switch to an App](reference/app-keys.md)

| Keys / Command | Does | Where |
| :--- | :--- | :--- |
| `Caps+O A` | Open or switch to Claude | mac · omarchy |
| `Caps+O B` | Open or switch to Chrome (browser) | mac · omarchy |
| `Caps+O C` | Open or switch to Cursor | mac · omarchy |
| `Caps+O E` | Open or switch to VS Code (editor) | mac · omarchy |
| `Caps+O G` | Open or switch to Ghostty (terminal) | mac · omarchy |
| `Caps+O H` | Open or switch to the Herdr app | mac · omarchy |
| `Caps+O I` | Open or switch to Antigravity IDE | mac · omarchy |
| `Caps+O M` | Open or switch to Gemini (a web app on Omarchy) | mac · omarchy |
| `Caps+O O` | Open or switch to Outlook (mail; a web app on Omarchy) | mac · omarchy |
| `Caps+O P` | Open or switch to 1Password (passwords) | mac · omarchy |
| `Caps+O S` | Open or switch to Slack | mac · omarchy |
| `Caps+O T` | Open or switch to Teams (a web app on Omarchy) | mac · omarchy |
| `Caps+O Z` | Open or switch to Zoom (a web app on Omarchy) | mac · omarchy |

## Copy and Paste

Copy, paste and clipboard history in every app and terminal; selecting with the mouse in a terminal copies at once. More: [Copy and Paste](reference/copy-paste.md)

| Keys / Command | Does | Where |
| :--- | :--- | :--- |
| `Cmd+C`, `Cmd+V`, `Cmd+X`, `Cmd+A` | Copy / paste / cut / select all, in every app and terminal | mac |
| `Super+C`, `Super+V`, `Super+X`, `Super+A` | Copy / paste / cut / select all, in every app and terminal | omarchy |
| `Ctrl+Shift+C`, `Ctrl+Shift+V` | Copy / paste in a terminal (what `Super+C` / `Super+V` send); `Ctrl+C` still stops | omarchy |
| `Shift+Cmd+V` | Clipboard history (Paste, from Setapp); Spotlight has one too | mac |
| `Super+Ctrl+V`, `Super+Shift+V` | Clipboard history | omarchy |
| Select with the mouse | Copies at once in every terminal (copy on select) | all |
| `Ctrl-b [ then v, y` | Copy in tmux or Herdr → the clipboard, over SSH too (OSC 52) | all |
| `y`, `p` in Neovim | Yank to / paste from the clipboard, in tmux, Herdr and over SSH too | all |

## Terminal Tabs and Splits

The terminal's own tabs and splits (Ghostty) with tmux's letters, behind `Cmd-b` on the Macs and `Super-b` on Omarchy. More: [Terminals](reference/terminals.md)

| Keys / Command | Does | Where |
| :--- | :--- | :--- |
| `Cmd-b c` | New tab (Ghostty) | mac |
| `Super-b c` | New tab (Ghostty) | omarchy |
| `Cmd-b %`, `Cmd-b v` | Split right (side by side): a new split/pane | mac |
| `Super-b %`, `Super-b v` | Split right (side by side): a new split/pane | omarchy |
| `Cmd-b "`, `Cmd-b -` | Split down (stacked): a new split/pane | mac |
| `Super-b "`, `Super-b -` | Split down (stacked): a new split/pane | omarchy |
| `Cmd-b h`, `Cmd-b j`, `Cmd-b k`, `Cmd-b l`, `Cmd-b arrows` | Focus the split/pane left, down, up, right | mac |
| `Super-b h`, `Super-b j`, `Super-b k`, `Super-b l`, `Super-b arrows` | Focus the split/pane left, down, up, right | omarchy |
| `Cmd-b ;`, `Cmd-b o` | Previous / next split | mac |
| `Super-b ;`, `Super-b o` | Previous / next split | omarchy |
| `Cmd-b x`, `Cmd-b &` | Close split / close tab (asks first while a program runs) | mac |
| `Super-b x`, `Super-b &` | Close split / close tab (asks first while a program runs) | omarchy |
| `Cmd-b z` | Zoom the split | mac |
| `Super-b z` | Zoom the split | omarchy |
| `Cmd-b 1–9`, `Cmd-b n`, `Cmd-b p` | Go to tab N, next / previous tab | mac |
| `Super-b 1–9`, `Super-b n`, `Super-b p` | Go to tab N, next / previous tab | omarchy |
| `Cmd-b ,` | Rename tab | mac |
| `Super-b ,` | Rename tab | omarchy |
| `Cmd-b Shift-e`, `Cmd-b =` | Make splits equal (tmux `E`) | mac |
| `Super-b Shift-e`, `Super-b =` | Make splits equal (tmux `E`) | omarchy |
| `Cmd-b Alt-arrows` | Resize the split 40 px and stay in resize mode (`Esc` or `Enter` stops) | mac |
| `Super-b Alt-arrows` | Resize the split 40 px and stay in resize mode (`Esc` or `Enter` stops) | omarchy |
| `Cmd-b r` | Reload Ghostty's config (new key bindings still need a restart) | mac |
| `Super-b r` | Reload Ghostty's config (new key bindings still need a restart) | omarchy |
| `Cmd-b ?` | Ghostty's command palette | mac |
| `Super-b ?` | Ghostty's command palette | omarchy |
| `Cmd+T`, `Cmd+D`, `Cmd+1–9` | Ghostty's native keys: new tab, split, go to tab | mac |
| `Ctrl+Shift+T`, `Ctrl+Shift+W`, `Ctrl+Tab` | Ghostty's native keys: new tab, close, next tab | omarchy |
| `Cmd+Opt+arrows` | Focus the split/pane in that direction (Ghostty and iTerm2's own) | mac |
| `Cmd+[`, `Cmd+]` | Previous / next Ghostty split | mac |
| `Super+Ctrl+[`, `Super+Ctrl+]` | Previous / next Ghostty split | omarchy |
| `Cmd+Ctrl+arrows` | Resize the Ghostty split | mac |
| `Super+Ctrl+Shift+arrows` | Resize the Ghostty split 100 px | omarchy |

## tmux and Herdr

One tmux and Herdr config on every machine; the prefix is `Ctrl-b` or `Ctrl-Space`: press it, release, then the key. More: [tmux and Herdr](reference/tmux-herdr.md)

| Keys / Command | Does | Where |
| :--- | :--- | :--- |
| `tat` | Attach to, or create, the tmux session named after this folder | all |
| `tat <name>` | Attach to, or create, a named session; inside tmux it switches instead | all |
| `tm` | Attach to, or create, the tmux session `main` | all |
| `Ctrl-Space` | The second tmux and Herdr prefix: works wherever `Ctrl-b` does | all |
| `Ctrl-b d` | Detach; the session keeps running (`tmux ls` lists them) | all |
| `Ctrl-b h`, `Ctrl-b j`, `Ctrl-b k`, `Ctrl-b l`, `Ctrl-b arrows` | Focus the pane left, down, up, right; wraps at the edge | all |
| `Ctrl-Alt-arrows` | Focus the pane in that direction, no prefix; through Vim, Neovim and LunarVim windows on the way | all |
| `Ctrl-Alt-Shift-arrows` | Resize the pane, no prefix | all |
| `Ctrl-b Alt-arrows` | Resize the pane | all |
| `Ctrl-b {`, `Ctrl-b }` | Swap the pane up / down | all |
| `Ctrl-b Shift-h`, `Ctrl-b Shift-l` | Swap the pane left / right | all |
| `Ctrl-b "`, `Ctrl-b -`, `Alt-Enter` | Split: a new pane below (stacked) | all |
| `Ctrl-b %`, `Ctrl-b v`, `Alt-Shift-Enter` | Split: a new pane to the right (side by side) | all |
| `Ctrl-b x`, `Alt-Esc` | Kill / close the pane (asks first) | all |
| `Ctrl-b z` | Zoom the pane | all |
| `Ctrl-b ;`, `Ctrl-b o` | Last pane / next pane | all |
| `Ctrl-b Shift-e` | Spread the panes evenly, equal sizes (Herdr: `herdr-equalize`) | all |
| `Ctrl-b !` | Break the pane out into a new window (tmux) or tab (Herdr) | all |
| `Ctrl-b Shift-j` | Move (join) the pane into another window or tab you pick | all |
| `Ctrl-b Space`, `Ctrl-b Alt-1–7` | Next preset layout / pick one: side by side, stacked, main, tiled… | all |
| `Ctrl-b Ctrl-o`, `Ctrl-b Alt-o` | Rotate the panes forward / back | all |
| `Ctrl-b c`, `Ctrl-b ,`, `Ctrl-b &` | New / rename / kill window (tmux) or tab (Herdr) | all |
| `Alt-1–9`, `Ctrl-b 1–9`, `Ctrl-b n`, `Ctrl-b p` | Go to window/tab N, next, previous | all |
| `Ctrl-b R`, `Ctrl-b C`, `Ctrl-b K`, `Ctrl-b P`, `Ctrl-b N` | tmux sessions: rename / new / kill / previous / next | all |
| `Ctrl-b Shift-r`, `Ctrl-b $`, `Ctrl-b Shift-c`, `Ctrl-b Shift-k`, `Ctrl-b Shift-p`, `Ctrl-b Shift-n` | Herdr workspaces: rename (`Shift-r` or `$`) / new / close / previous / next | all |
| `Ctrl-b s`, `Ctrl-b w` | Choose a session / window (tmux); workspace picker (Herdr) | all |
| `Ctrl-b (`, `Ctrl-b )` | Previous / next session (tmux) or workspace (Herdr) | all |
| `Ctrl-b f` | Find window (tmux); goto picker (Herdr) | all |
| `Ctrl-b q`, `Ctrl-b g` | Show pane numbers and jump (tmux); goto picker (Herdr) | all |
| `Ctrl-b r` | Reload the config | all |
| `Ctrl-b [` | Copy mode (`v` select, `y` copy) | all |
| `Ctrl-b e` | Open the scrollback in `$EDITOR` (popup) | all |
| `Ctrl-b Shift-t` | Rename the pane (pane title) | all |
| `Ctrl-b ?` | Key list (Omarchy's menu on Omarchy); help in Herdr | all |
| `Ctrl-b b`, `Ctrl-b Shift-o`, `Ctrl-b Shift-s`, `Ctrl-b Shift-g` | Herdr: sidebar, notification target, settings, new git worktree | all |
| `Alt-Up`, `Alt-Down` | Herdr: previous / next space | all |
| `Alt-Shift-Left`, `Alt-Shift-Right` | Herdr: move the tab left / right | all |
| `Alt-Shift-Up`, `Alt-Shift-Down` | Herdr app: previous / next agent | mac · omarchy |
| `Ctrl-Shift-T`, `Ctrl-Shift-E`, `Ctrl-Shift-O` | Herdr app: new tab, split down (stack), split right (side by side) | mac · omarchy |
| `Ctrl-Shift-X`, `Ctrl-Shift-Z`, `Ctrl-Shift-W`, `Ctrl-Shift-N`, `F2` | Herdr app: close pane, zoom, close tab, new space, rename tab | mac · omarchy |
| `Super+Alt+K`, `Super+Ctrl+K` | List every key | omarchy |
| `herdr` | Start or attach terminal Herdr (from a phone too) | all |
| `hc`, `hc attach --observe <terminal>` | The Herdr app's terminals: list and attach (`Ctrl+\` detaches) / only watch | mac · omarchy |
| `herdr-layout` | Herdr: preset layouts and rotation (behind `Ctrl-b Space`, `Ctrl-b Ctrl-o`) | all |
| `herdr-join` | Move a Herdr pane into another tab, behind `Ctrl-b Shift-j` | all |
| `herdr-equalize` | Make every pane in a Herdr tab equal, behind `Ctrl-b Shift-e` | all |
| `herdr-navigate` | Herdr pane focus that wraps and goes through editor windows, behind `Ctrl-b h` and `Ctrl-Alt-arrows` | all |
| `herdr server reload-config` | Reload Herdr's config in the running server | all |
| `herdr server stop` | Stop the Herdr server (ends the programs in its panes) | all |
| `omarchy refresh tmux`, `omarchy refresh herdr` | Put Omarchy's stock tmux or Herdr config back | omarchy |
| `chezmoi apply ~/.config/tmux/tmux.conf` | Restore the shared tmux config (`~/.config/herdr/config.toml` for Herdr) | all |

## Wave Panes and Tabs

Wave's own keys use Cmd on macOS where they use Alt on Linux; the shell helpers work inside Wave on both. More: [Wave Panes and Tabs](reference/wave.md)

| Keys / Command | Does | Where |
| :--- | :--- | :--- |
| `Cmd+D` | Wave: split right | mac |
| `Alt+D`, `Super+D` | Wave: split right | omarchy |
| `Cmd+Shift+D` | Wave: split down | mac |
| `Alt+Shift+D` | Wave: split down (`Super+Shift+D` stays Omarchy's Docker) | omarchy |
| `Cmd+T`, `Cmd+W` | Wave: new tab / close pane | mac |
| `Alt+T`, `Alt+W` | Wave: new tab / close pane | omarchy |
| `Cmd+[`, `Cmd+]` | Wave: previous / next tab | mac |
| `Alt+[`, `Alt+]` | Wave: previous / next tab | omarchy |
| `wsr` | Wave: split right from the shell (`wsplit right`) | mac · omarchy |
| `wsd` | Wave: split down from the shell (`wsplit down`) | mac · omarchy |
| `wsplit right`, `wsplit down` | Wave: split from the shell, as `wsr` / `wsd` | mac · omarchy |
| `wt` | Wave: new pane in this folder, Wave picks where | mac · omarchy |
| `wr <command> [args...]` | Wave: new pane running a command | mac · omarchy |

## Terminal Apps

iTerm2's shell integration, the keys the terminal must leave to the programs in it, and Ghostty over SSH. More: [Terminals](reference/terminals.md)

| Keys / Command | Does | Where |
| :--- | :--- | :--- |
| `Left Option` | Alt (Meta) in every Mac terminal; right Option types special characters | mac |
| `Cmd+Shift+Up`, `Cmd+Shift+Down` | iTerm2 shell integration: jump to the previous / next prompt | mac |
| `Cmd+Shift+A` | iTerm2: select the output of the last command (then `Cmd+C`) | mac |
| `Cmd+Shift+B` | iTerm2's Toolbelt: recent folders, command history, captured output | mac |
| `imgcat f.png` | iTerm2: show an image in the terminal | mac |
| `it2dl f`, `it2ul` | iTerm2: download / upload a file over SSH | mac |
| `it2copy` | iTerm2: copy to the clipboard | mac |
| `cc-status` | iTerm2: Claude Code status | mac |
| `Ctrl-Enter` | Claude Code: send queued messages now | all |
| `Ctrl-x Ctrl-s` | Claude Code: send queued messages where `Ctrl-Enter` arrives as Enter | all |
| `Shift-Enter`, `Ctrl-j` | Claude Code: new line (`Alt-Enter` splits in tmux and Herdr) | all |
| `Ctrl-b Ctrl-b` | Claude Code: run in the background, inside tmux or Herdr | all |
| `Ctrl-Tab`, `Ctrl-PgUp`, `Ctrl-PgDn` | Ghostty's own tabs (`Alt-1–9` go to tmux and Herdr) | omarchy |
| `Ctrl+Shift+,` | Reload Ghostty's config (new key bindings need a restart) | omarchy |
| `Cmd+Shift+,` | Reload Ghostty's config (new key bindings need a restart) | mac |
| `ghostty +list-keybinds` | The keys Ghostty still takes | all |
| `tic -x -o ~/.terminfo ~/.local/share/chezmoi/terminfo/xterm-ghostty.terminfo` | Install Ghostty's terminal description (garbled typing over SSH) | all |
| `infocmp -x xterm-ghostty \| ssh <host> 'tic -x -'` | Copy Ghostty's terminal description to a host | all |

## Shell

zsh's keys on every host (vi mode, history, completion), fzf's keys, zoxide jumps and small helpers. More: [Shell and CLI Tools](reference/shell.md)

| Keys / Command | Does | Where |
| :--- | :--- | :--- |
| `Esc` | vi normal mode at the prompt (`i`, `a`, `A` back to typing) | all |
| `Alt+Left`, `Alt+Right` | Back / forward one word (left Option on the Macs) | all |
| `Up`, `Down` | Previous / next command starting with what is typed (history search) | all |
| `→`, `End` | Accept the grey suggestion from history (autosuggestion) | all |
| `Tab`, `Shift+Tab` | Completion menu forward / back (any case, inside words) | all |
| `**<Tab>` | Complete with fzf | all |
| `$VAR<Tab>` | Complete a variable name | all |
| ` command` (leading space) | Run it without saving it to history | all |
| `# note` | A comment at the prompt, not an error | all |
| `somedir` | Type a folder's name to cd into it | all |
| `Ctrl+R` | fzf: search the command history | all |
| `Ctrl+T` | fzf: find a file and paste its path | all |
| `Alt+C`, `Esc+C` | fzf: cd into a subfolder you pick | all |
| `Ctrl+Alt+F` | fzf over files (`fd`); a token ending in `/` searches that folder | all |
| `Ctrl+Alt+L` | fzf over `git log`; pastes the chosen commit hashes | all |
| `Ctrl+Alt+V` | fzf over shell variables; pastes the name | all |
| `z <dir>` | Jump to the best-ranked folder matching (zoxide): `z chezmoi` | all |
| `z <query1> <query2>` | Jump matching several path parts: `z work api` | all |
| `zi` | Pick a folder to jump to with fzf (zoxide) | all |
| `z -` | Back to the previous folder (`cd -`) | all |
| `..`, `...`, `....` | cd up one, two or three folders | all |
| `path` | Print `$PATH`, one folder per line | all |
| `mkdir <dir>` | `mkdir -p`: makes the parent folders too | all |
| `ln` | `ln -v`: says what it links | all |
| `exec zsh` | Restart the shell, to load a changed config | all |

## CLI Tools

Modern CLI tools under their own names, each with a fallback; `ls`, `cat`, `df` and `du` stay standard. More: [Shell and CLI Tools](reference/shell.md)

| Keys / Command | Does | Where |
| :--- | :--- | :--- |
| `ls` | The system's own `ls`, in colour on a terminal (`\ls` skips the alias) | all |
| `ll` | Detailed list with icons and git status (eza; else `ls -lah`) | all |
| `lt` | Tree, two levels deep, long listing with git status (eza) | all |
| `ltree [path]` | Whole directory tree with icons (eza) | all |
| `preview <file>` | View a file with line numbers, syntax highlighting, git gutter (bat) | all |
| `fp` | Fuzzy-find files with a syntax-highlighted preview (fzf + bat) | all |
| `fx <file.json>` | Explore JSON: navigate, fold and query it (`fx package.json`) | all |
| `curl ... \| fx` | Explore JSON from a URL | all |
| `jq <filter>` | Filter and transform JSON: `curl -s api.endpoint \| jq '.items[0].id'` | all |
| `dfh` | Disk free (space) as a table (duf); `df` stays | all |
| `duh`, `duh -d 2` | Disk usage as a tree sorted by size (dust); `du` stays | all |
| `top` | btop: CPU, memory, disks and network monitor | all |
| `http GET api.github.com/users/simars`, `https` | HTTP requests with formatted, coloured JSON (httpie) | all |
| `man <command>` | Man pages, through `bat` | all |

## GNU Tools on macOS

On macOS `userland` picks the GNU or Apple versions of `ls`, `sed`, `grep` and the rest, in your interactive shell. More: [Shell and CLI Tools](reference/shell.md)

| Keys / Command | Does | Where |
| :--- | :--- | :--- |
| `userland` | Show the current mode | mac |
| `userland gnu` | GNU `ls`, `sed`, `grep`… under the plain names; scripts keep Apple's (default) | mac |
| `userland apple` | Apple's tools; GNU stays as `gsed`, `gls`, `gtar`, ... | mac |
| `userland gnu-path` | GNU first on `PATH`, for a Linux-minded script or Makefile too | mac |
| `export MACOS_USERLAND=apple` | This Mac's default mode (in `~/.zshrc.local`; or `gnu-path`) | mac |
| `\sed ...`, `command sed ...` | Run Apple's command once in `gnu` mode | mac |
| `find . -name '*.txt' -exec gsed -i 's/a/b/' {} +` | Use the `g` name after `sudo`, `xargs`, `find -exec`, `bash -c` | mac |
| `stat -c %Y f 2>/dev/null \|\| stat -f %m f` | Portable scripts: GNU form first, BSD fallback | all |

## Omarchy Helpers

Omarchy's own shell helpers and keys, on every host: the Macs load a generated copy. More: [Shell and CLI Tools](reference/shell.md)

| Keys / Command | Does | Where |
| :--- | :--- | :--- |
| `cx` | Claude Code in auto permission mode | all |
| `c` | opencode | all |
| `cy` | codex | all |
| `ca` | Antigravity CLI (`agy`) with no permission prompts | all |
| `t` | `tmux attach`, or a new `Work` session | all |
| `h` | `herdr` | all |
| `tdl c`, `tdl c cx` | tmux layout: editor, AI and terminal panes | all |
| `tdlm c` | The `tdl` layout, one window per subfolder | all |
| `tds` | tmux layout: editor, diff watch, terminal and opencode | all |
| `tsl 4 <cmd>` | The same command in N tmux panes | all |
| `hdl`, `hdlm`, `hds`, `hsl` | The same layouts in Herdr | all |
| `ic`, `ix`, `icx` | `tdl c`, `tdl cx`, `tdl c cx` | all |
| `ff` | fzf over files with a bat preview | all |
| `eff` | Edit the file picked with fzf | all |
| `sff host:/path/` | scp the files picked with fzf (newest first) | all |
| `n [path]` | nvim (`.` when no path) | all |
| `g` | `git` | all |
| `ga <branch>` | New git worktree beside the repo, and cd into it | all |
| `gd` | Remove the current git worktree and its branch (asks via `gum`) | all |
| `gcm`, `gcam`, `gcad` | `git commit -m`, `-a -m`, `-a --amend` | all |
| `fip host port...` | Forward local ports over SSH | all |
| `dip port...` | Stop forwarded ports | all |
| `lip` | List forwarded ports (on macOS only their PIDs) | all |
| `mup` | `mise up` without the release-age wait | all |
| `compress dir`, `decompress f.tar.gz` | tar.gz a folder / untar one | all |
| `ssh host` | Reconnecting ssh: a dropped session reconnects until `Ctrl + C` | all |

## Search

ripgrep (`rg`) searches folders recursively for a regex and respects `.gitignore`. More: [Shell and CLI Tools](reference/shell.md)

| Keys / Command | Does | Where |
| :--- | :--- | :--- |
| `rg <query>` | ripgrep: search this folder recursively for a regex (respects `.gitignore`) | all |
| `rg -i <query>` | Search ignoring case: `rg -i "homebrew"` | all |
| `rg -t <type> <query>` | Search one file type: `rg -truby`, `rg -tpy "dataclass"`, `rg -tgo` | all |
| `rg -g '<glob>' <query>` | Search files matching a glob: `rg -g '*.tmpl' "chezmoi"` | all |
| `rg -l <query>` | List only the files that match: `rg -l "TODO"` | all |
| `rg -C <num> <query>` | Show N lines of context around each match: `rg -C 3 "func main"` | all |
| `rg --hidden <query>` | Search hidden files and dotfiles too | all |
| `rg -l '\r$'` | Find files with CRLF line endings | all |

## Git

Git shortcuts, cloning over SSH, the shared exclude list, the commit hooks and the legacy `config` bare repository. More: [Git](reference/git.md)

| Keys / Command | Does | Where |
| :--- | :--- | :--- |
| `git aa` | `git add --all`: stage everything | all |
| `git ap` | `git add --patch`: stage hunks one by one | all |
| `git ci` | `git commit -v`: commit with the diff in the editor | all |
| `git pf` | `git push --force-with-lease`: force-push safely | all |
| `git st` | `git status` | all |
| `git branches` | Remote branches with commit age and author | all |
| `git clone git@github.com:<owner>/<repo>.git` | Clone over SSH (an `https://` clone of a private repo asks for a token) | all |
| `git remote set-url origin git@github.com:<owner>/<repo>.git` | Move an existing clone to SSH | all |
| `gh config set git_protocol ssh` | Make `gh repo clone` use SSH URLs (every apply sets it) | all |
| `config status`, `config diff` | The `~/.cfg` bare repo (guides, ai-tooling): what changed | all |
| `config pull --rebase origin main` | Update `~/.cfg` | all |
| `chezmoi edit ~/.config/git/info-exclude` | Edit the shared per-repo exclude list | all |
| `ln -sfn ~/.config/git/info-exclude .git/info/exclude` | Opt a new clone into the shared exclude list | all |
| `git check-ignore -v <path>` | Which list and line ignore a path | all |
| `git hook list pre-commit` | The hooks a commit runs (gitleaks, identity guard) | all |
| `gitleaks:allow` | Comment that lets one line past the secret scan | all |
| `git commit --no-verify`, `git push --no-verify` | Skip the hooks once | all |
| `git config hook.gitleaks.enabled false` | Turn the secret scan off in this repo | all |
| `gitleaks git --pre-commit --staged --redact` | Scan staged changes for secrets by hand | all |
| `git --version` | The global hooks need git 2.54 or later | all |
| `git-helper-check`, `git-helper-check -v` | Credential helpers whose program is missing, with the fix | all |

## chezmoi and Dotfiles

chezmoi applies these dotfiles from `~/.local/share/chezmoi`; each apply ends with a to-do list. More: [chezmoi and Dotfiles](reference/dotfiles.md)

| Keys / Command | Does | Where |
| :--- | :--- | :--- |
| `cz` | `chezmoi` | all |
| `chezmoi diff`, `chezmoi diff <file>` | What an apply would change, writing nothing | all |
| `chezmoi apply -v` | Apply the dotfiles to `$HOME` | all |
| `chezmoi status` | Managed files that differ from the source | all |
| `chezmoi update` | Pull, then apply | all |
| `chezmoi edit <target>` | Edit a dotfile's source or template | all |
| `chezmoi cd` | cd into the source, `~/.local/share/chezmoi` | all |
| `chezmoi re-add`, `chezmoi merge` | Keep a change made outside chezmoi | all |
| `chezmoi init --prompt` | Change the init answers (work email, work GitHub orgs) | all |
| `chezmoi --override-data '{"chezmoi":{"os":"linux","osRelease":{"id":"omarchy"}}}' managed --include=all` | Preview what another host (Omarchy, Ubuntu, Arch) would get | all |
| `tests/host-profiles.sh --base main` | Check what every host kind gets (CI runs it) | all |
| `git config --show-origin user.email` | Which identity (work or personal) a repo uses | all |
| `brews`, `brews --dry-run` | Upgrade Homebrew: formulae, then each cask whose app is not open | mac |
| `brew install --cask --adopt` | Take over an app Homebrew did not install | mac |
| `brew reinstall --cask NAME` | Repair an app an interrupted upgrade left gone or empty | mac |
| `~/.aliases.local` | This machine's own aliases | all |
| `~/.zshrc.local` | This machine's own zsh settings, `PATH`, work env files | all |
| `~/.gitconfig.local` | This machine's own git settings (signing keys) | all |
| `~/secrets.env` | Local secrets and API tokens (never committed) | all |

## Agents

The coding agents: shortcuts, the project's 1Password secrets, the alternate Claude account and Claude Code's shell. More: [Agents](reference/agents.md)

| Keys / Command | Does | Where |
| :--- | :--- | :--- |
| `with-op <cmd>` | Run a command with the project's 1Password secrets (`.op-env` or `.env`) | all |
| `cldo` | Claude Code with the project's secrets (`with-op claude`) | all |
| `cldy` | Claude Code with no permission prompts (yolo) | all |
| `cldoy` | Claude Code with secrets and no permission prompts (yolo) | all |
| `cplo` | Copilot CLI with the project's secrets | all |
| `cply` | Copilot CLI with no prompts (`copilot --yolo`) | all |
| `cploy` | Copilot CLI with secrets and no prompts (yolo) | all |
| `csao` | Cursor agent with the project's secrets | all |
| `csay` | Cursor agent with no prompts (`cursor-agent --yolo`) | all |
| `csaoy` | Cursor agent with secrets and no prompts (yolo) | all |
| `csro` | Cursor editor on this folder with the project's secrets | all |
| `cdxy` | Codex with no approvals and no sandbox (yolo) | all |
| `agyy` | Antigravity (`agy`) with no permission prompts (yolo) | all |
| `claude-a` | Claude Code on the alternate account (its own config, `~/.claude-a`) | all |
| `claude-a --sync`, `claude-a --sync --dry-run` | Only sync `~/.claude-a` from the main config | all |
| `claude-a --resume` | Continue, on the alternate account, a session the main one started | all |
| `cldo-a`, `cldy-a`, `cldoy-a` | `cldo`, `cldy`, `cldoy` on the alternate account | all |
| `CLAUDE_CONFIG_DIR=~/.claude-a claude auth login` | Sign the alternate account in (or `/login` inside `claude-a`) | all |
| `claude setup-token` | Make the alternate account's long-lived token | all |
| `claude-a mcp add` | Add an MCP server for `claude-a` only | all |
| `echo $CLAUDE_CODE_SHELL` | Which bash Claude Code runs its commands in | mac · omarchy |
| `export CLAUDE_CODE_SHELL=/bin/zsh` | Claude Code back on zsh on one host (in `~/.zshenv`) | mac |
| `~/.bashrc.local` | Host additions to Claude Code's bash (lines installers append) | mac |
| `.chezmoidata/agents.toml` | Vim keys, copy on select and mouse for every agent | all |

## Machines and SSH

Reaching the machines over SSH and Tailscale, telling them apart, and bringing them all in step after a push. More: [Machines and SSH](reference/machines.md)

| Keys / Command | Does | Where |
| :--- | :--- | :--- |
| `ssh <machine>`, `ssh <machine>.tailnet` | SSH over Tailscale | all |
| `ssh <machine>.local` | SSH on the home network (Bonjour/Avahi) | all |
| `ssh <machine>.viaworks` | SSH through the Omarchy machine at home: wakes a sleeping Mac | all |
| `ssh <machine>.lan` | SSH to the address reserved on the home router | all |
| `ssh <machine>.ddns`, `ssh <machine>.tplink` | SSH from anywhere through the router's port forwards | all |
| `ssh <machine>-unlock.<how>` | A machine's disk-unlock screen while it boots | all |
| `tailscale status` | Tailscale peers, and how each is reached (`direct` or `relay`) | all |
| `tailscale ping <host>` | Whether a peer answers through Tailscale, and by which path | all |
| `tailscale debug prefs` | This machine's Tailscale settings | all |
| `ssh host '~/.local/bin/tailscale status'` | Tailscale on a Mac over plain ssh, whose `PATH` lacks it | mac |
| `host-label`, `host-label <hostname>` | This machine's short name, as the prompt and bars show it / look one up | all |
| `ssh-key-remember` | Save the SSH key's passphrase in the keyring once | all |
| `ssh-key-remember --check` | Is the passphrase saved? Never prompts | all |
| `ssh-key-remember --force` | Save it again, after changing the passphrase | all |
| `ssh-key-remember <key>` | Another key than `~/.ssh/id_rsa` | all |
| `ssh-add -l` | Is this shell talking to an SSH agent? | all |
| `export SSH_AUTH_SOCK=$XDG_RUNTIME_DIR/gcr/ssh` | Back to GNOME keyring's agent in an open shell | linux |
| `machines-update` | Bring every machine in step after a push (roll out) | all |
| `machines-update mbp mbp-work` | Only those machines | all |
| `machines-update --status` | Read-only: how far each machine is behind GitHub | all |
| `machines-update --check` | Read-only health of every machine | all |
| `machines-update --dry-run` | Print the commands only | all |
| `dotfiles-behind`, `dotfiles-behind --fetch` | Is this machine behind GitHub? / check now | all |

## Runtimes (mise)

`mise` manages the runtimes (Node, Python, Go, Ruby); projects pin their own versions. More: [Runtimes (mise)](reference/runtimes.md)

| Keys / Command | Does | Where |
| :--- | :--- | :--- |
| `mise ls` | Installed runtime versions and which are active | all |
| `mise current` | The versions active in this shell | all |
| `mise use <tool>@<ver>` | Pin a runtime version for this folder: `mise use node@22` | all |
| `mise use -g python@3.12` | Set the global default version | all |
| `mise use --env local <tool>@<ver>` | Pin in `mise.local.toml` (globally git-ignored) | all |
| `mise install` | Install every version the project pins | all |
| `mise run <task>` | Run a task from `mise.toml`: `mise run test` | all |
| `mise doctor` | Check shims, `PATH`, plugins and config | all |
| `mise prune -y` | Remove unused and outdated runtime versions | all |
| `mise use -g go:<module>@latest` | Install a Go tool that survives Go upgrades | all |
| `mise up --bump` | Update the tools, Go tools too | all |
| `mise ls-remote python 3.11 \| tail -1` | Latest patch of a minor (a pin with no signed build) | all |
| `MISE_RUBY_COMPILE=true mise install ruby@<version>` | Compile a Ruby that has no prebuilt build | mac |
| `mise-audit` | Project pins mise has not installed (not on Omarchy) | mac · linux |
| `mise-audit --install` | Install the missing project pins (not on Omarchy) | mac · linux |
| `chezmoi execute-template '{{ .omarchy_mise_project_settings }}'` | Which mise option is live on Omarchy (`true` is B) | omarchy |
| `mise settings get idiomatic_version_file_enable_tools` | Which version files mise follows | all |
| `mise settings add idiomatic_version_file_enable_tools python` | Follow `.python-version` again (after `dev-env ruby`) | omarchy |
| `omarchy install dev-env go` | Install a runtime the Omarchy way (never `ruby` or `python`) | omarchy |
| `mise unuse -g --no-prune python` | Remove a global mise Python | omarchy |
| `uv tool install` | Install a Python CLI | all |
| `b` | `bundle` | all |
| `s` | `rspec` | all |
| `migrate` | Rails: migrate, roll back, migrate again, prepare the test database | all |

## Editors

The default editor, Neovim (LazyVim, as on Omarchy) and line endings. More: [Editors](reference/editors.md)

| Keys / Command | Does | Where |
| :--- | :--- | :--- |
| `e <file>` | Open in `$EDITOR`, the default editor | all |
| `v <file>` | Open in `$VISUAL`, or `$EDITOR` when it is unset | all |
| `echo $EDITOR $VISUAL` | Which editor was picked | all |
| `<leader>ff`, `<leader>fb` | Neovim (nvim): find files / buffers (leader is Space) | all |
| `<leader>sg`, `<leader>/` | Neovim: live grep (search in files) | all |
| `<leader>fg` | Neovim: git files | all |
| `<leader>gg` | Neovim: lazygit | all |
| `<leader>e` | Neovim: file tree (neo-tree) | all |
| `Ctrl+h`, `Ctrl+j`, `Ctrl+k`, `Ctrl+l` | Vim, Neovim, LunarVim: move between windows, then on into the next tmux or Herdr pane | all |
| `:Lazy restore` | Neovim: install the pinned plugin commits | all |
| `:lua vim.g.autoformat = true` | Neovim: format on save for this session | all |
| `:Lf`, `:Lf!` | Save with LF line endings (fixes CRLF and mixed) | all |
| `:set ff?` | The buffer's line-ending format (`dos` is CRLF) | all |
| `file <path>` | A file's line endings, from the shell | all |
| `rg -l0 '\r$' . \| xargs -0 perl -pi -e 's/\r$//'` | Convert CRLF to LF in bulk | all |

## Setup and Updates

A new machine in one command, what is left afterwards, and what to check after an OS update. More: [Setup and Updates](reference/setup.md)

| Keys / Command | Does | Where |
| :--- | :--- | :--- |
| `bash <(curl -fsSL https://raw.githubusercontent.com/simars/dotfiles/main/bootstrap/macos.sh)` | Set up a new Apple-silicon Mac in one command | mac |
| `bash <(curl -fsSL https://raw.githubusercontent.com/simars/dotfiles/main/bootstrap/omarchy.sh)` | Set up a new Omarchy machine in one command (`--with-remote-unlock`) | omarchy |
| `~/guides/install.sh` | The private `~/.cfg` installer: logins, ai-tooling, dotfiles-local links | all |
| `~/install.sh` | Admin-password apps (Teams, Outlook, Zoom, Tailscale), permissions | mac |
| `update-check` | What an OS update changed that this setup cares about | mac · omarchy |
| `update-check -v` | The same, printing each command it runs | mac · omarchy |
| `update-check --if-changed` | Only when macOS changed or the last report is a day old | mac |
| `setup-guides`, `setup-guides apply` | Each Omarchy guide's verdict / apply the guides | omarchy |
| `cd ~/guides/omarchy/NAME && ./status.sh` | One guide's status; then `./apply.sh` | omarchy |
| `omarchy pkg add`, `omarchy pkg aur add` | Install a package the Omarchy way | omarchy |
| `omarchy install service tailscale`, `service 1password` | Install Tailscale or 1Password with Omarchy's installer | omarchy |
| `omarchy plugin add <url> --enable`, `omarchy plugin update` | Add / update an Omarchy shell plugin | omarchy |
| `mkdir -p ~/.local/share/lunarvim && ln -s /usr/share/lunarvim ~/.local/share/lunarvim/lvim` | LunarVim's one-time link, then `lvim --headless +qa` | omarchy |
| `~/guides/omarchy/zsh/undo.sh` | Undo the zsh hand-over in `~/.bashrc` | omarchy |
| `sudo pacdiff` | Merge `.pacnew` files | omarchy |

## macOS Settings

The settings chezmoi keeps the same on every Mac, the privacy permissions it checks, and the shared iTerm2 look. More: [macOS Settings](reference/macos.md)

| Keys / Command | Does | Where |
| :--- | :--- | :--- |
| `mac-permissions` | Privacy permissions this setup needs: `OK`, `DENIED` or `NOT ASKED` | mac |
| `mac-permissions --open` | At the Mac: open each one's System Settings page | mac |
| `mac-permissions --reset` | Clear denied answers, so the app asks again | mac |
| `mac-permissions --open --dry-run` | Print the commands only (`--reset` too) | mac |
| `.chezmoidata/macos.toml` | Dock, Finder, trackpad, iTerm2 settings for every Mac | mac |
| `Ctrl+Option+Shift+1–0`, `Ctrl+Option+Shift+-`, `Ctrl+Option+Shift+=` | macOS's hidden "Switch to Desktop N" (the window keys press it) | mac |
| `Ctrl+Option+Cmd+8` | Invert Colors: keep it off, it takes desktop 8 | mac |
| `Cmd-Space` | Spotlight (its menu bar icon is off) | mac |

## Docker

Docker helpers, in `~/.aliases` (zsh and bash). More: [Docker](reference/docker.md)

| Keys / Command | Does | Where |
| :--- | :--- | :--- |
| `dkill` | `docker compose down` in every subfolder with a compose file: `cd ~/code && dkill` | all |
| `dprune` | Remove every stopped container, unused image, network and volume, no prompt | all |
| `d` | `docker` | all |
| `Super+Shift+D` | Omarchy's Docker | omarchy |

## Cheatsheet

Finding things in this cheatsheet from the terminal. More: [Cheatsheet](reference/cheatsheet.md)

| Keys / Command | Does | Where |
| :--- | :--- | :--- |
| `cheat <words>` | Entries matching every word, any case: `cheat ocr` | all |
| `cheat` | A picker over every entry (fzf), else the group list | all |
| `cheat -g`, `cheat -g <name>` | The groups / one group (`cheat -g window`) | all |
| `cheat -r <name>` | A group's reference page | all |
| `cheat -a` | The whole cheatsheet, paged | all |
| `cheat --check`, `--check-coverage`, `--check-pointers` | Check the format, that every command has an entry, and pointers | all |
| `cheatsheet` | Another name for `cheat` | all |
