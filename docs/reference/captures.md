# Captures

[← Cheatsheet](../CHEATSHEET.md)

Screenshots, recording, text from the screen (OCR) and the colour picker on the Caps layer.

## Captures (macOS and Omarchy)

Capture keys on the Caps layer (hold Caps Lock; the Ctrl+Option+Cmd prefix on the Mac and Ctrl+Alt+Super on Omarchy work too). Nothing in CleanShot has to be set: the Mac reaches it through its `cleanshot://` links.

| Keys | Does | Omarchy | Mac (CleanShot X) | Mac without CleanShot |
| :--- | :--- | :--- | :--- | :--- |
| Caps+C | Screenshot of an area | `omarchy-capture-screenshot` (Omarchy's own) | Capture Area | `screencapture -i -c` (to the clipboard) |
| Caps+Shift+C | Screenshot of the full screen | `omarchy-capture-screenshot --capture-fullscreen` | Capture Fullscreen | `screencapture -c` |
| Caps+X | Text from the screen (OCR) | `omarchy-capture-text` | Capture Text | `screen-text`: select an area, its text goes to the clipboard |
| Caps+V | Record the screen | Omarchy's screen recording toggle | macOS's own: the screenshot toolbar in video mode (as Cmd+Shift+5); Caps+V again stops | same |
| Caps+M | Capture menu | Omarchy's capture menu | All-in-One | the Screenshot app |
| Caps+P | Colour picker | `hyprpicker` | macOS colour panel, the pick copied as `#RRGGBB` | same |

* **Existing keys stay:** Print, Alt+Print, Super+Print, Super+Ctrl+Print and Super+Ctrl+C on Omarchy; Cmd+Shift+3/4/5 on the Mac.
* **Recording on the Mac:** Caps+V opens macOS's toolbar in video mode: pick the whole screen or an area, then Record. Caps+V again (while that toolbar's task runs) presses **Cmd+Ctrl+Esc**, macOS's stop key, which also works on its own, as does the stop button in the menu bar. The file goes where the toolbar's Options say (its "Save to"). CleanShot's own recorder stays in its menu.
* **`screen-text`** (Mac): select an area (Esc cancels) and its text goes to the clipboard, read by macOS's own text recognition (`~/.local/bin/ocr-image`, which `chezmoi apply` builds from Swift with the Xcode command line tools); the last line says what happened. `screen-text --dry-run` prints the commands. Caps+X uses it on a Mac without CleanShot X.
* **Screen Recording permission:** the first time Hammerspoon runs `screencapture` (Caps+V on every Mac; Caps+C or Caps+X without CleanShot), macOS asks: "Hammerspoon is requesting to bypass the system private window picker and directly access your screen and audio". Choose **Allow**. Chose Open Settings instead, or Don't Allow? `mac-permissions --open` at the Mac opens the page (Screen & System Audio Recording: switch Hammerspoon on, then Quit & Reopen). The apply's to-do list names it while it is missing ("Privacy Permissions (macOS)").
* **If another app holds Ctrl+Option+Cmd+V** (CleanShot's Record Screen shortcut, for example), Hammerspoon says so when it loads and Caps+V still works; clear that shortcut in the other app to get the prefix key back.
* **Where:** Mac, `~/.hammerspoon/capture_keys.lua` (chezmoi; CleanShot is looked for at each press); Omarchy, the private guide `~/guides/omarchy/desktop-keys` (`setup-guides apply`).
