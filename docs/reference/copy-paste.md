# Copy and Paste

[← Cheatsheet](../CHEATSHEET.md)

Copy, paste and clipboard history on every machine, and copy on select in the terminals and agents.

## Copy and Paste (macOS and Omarchy)

| | Omarchy | macOS |
| :--- | :--- | :--- |
| Copy / paste / cut / select all, in every app and terminal | `Super + C` / `V` / `X` / `A` (in a terminal, Omarchy sends `Ctrl + Shift + C` / `V`, so `Ctrl + C` still stops a program) | `Cmd + C` / `V` / `X` / `A` |
| Clipboard history | `Super + Ctrl + V`, or `Super + Shift + V` (like Paste's `Shift + Cmd + V`; added by `~/guides/omarchy/terminals-clipboard`) | Paste (Setapp): `Shift + Cmd + V`; also Spotlight's clipboard history |
| Copy in tmux (mouse or copy mode), herdr, Neovim, also on a remote host over SSH | lands on the clipboard (foot accepts OSC 52) | lands on the clipboard: Wave allows it by default; iTerm2's "Applications in terminal may access clipboard" is one of the shared global settings ("Same iTerm2 on Every Mac"; reopen iTerm2 after the apply that sets it) |

Programs in the terminal can **set** the clipboard this way, never read it. **Selecting with the mouse copies at once** in every terminal: iTerm2 (its default) and Wave (`term:copyonselect`, set by chezmoi) on macOS; foot (`selection-target=both`, set by chezmoi), Alacritty (`[selection] save_to_clipboard`, set by the Omarchy guide) and Wave on Omarchy; kitty (`copy_on_select clipboard`) and Ghostty (`copy-on-select = clipboard`) on both, set by chezmoi; and in herdr, the Herdr app and tmux everywhere. Copilot CLI, Antigravity, Codex and Claude Code take the mouse over from the terminal and Herdr and select text themselves; chezmoi sets Copilot's and Antigravity's `copyOnSelect` and Codex's `copy_on_select`, and reports Claude Code's (see "Same Keys in Every Agent" in [Agents](agents.md#same-keys-in-every-agent)), which Copilot has on by default only on macOS, so on Omarchy a selection there copied nothing until `Ctrl + C` or a right-click. foot stays Omarchy's default terminal; Alacritty, kitty, Ghostty, Wave (`waveterm-bin`, AUR) and the Herdr app (`herdr-app`) are installed beside it; Wave and the Herdr app are tagged as terminals (Omarchy tags the others itself) so `Super + C` / `Super + V` copy and paste there instead of sending `Ctrl + C`.
