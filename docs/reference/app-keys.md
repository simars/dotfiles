# Open or Switch to an App

[← Cheatsheet](../CHEATSHEET.md)

Caps+O, then a letter: open an app or bring it to the front.

## Open or Switch to an App (macOS and Omarchy)

Hold Caps Lock, tap **O**, then tap a letter: that app opens, or comes to the front if it is already running. A small list of the letters shows while it waits. Esc, any other key, or 3 seconds of nothing cancels. It works whether Caps is still held or already let go.

| Keys | App | On Omarchy |
| :--- | :--- | :--- |
| Caps+O A | Claude | app |
| Caps+O B | Chrome | app |
| Caps+O C | Cursor | app |
| Caps+O E | VS Code | app |
| Caps+O G | Ghostty | app |
| Caps+O H | Herdr app | app |
| Caps+O I | Antigravity IDE | app (`antigravity-ide`, AUR) |
| Caps+O M | Gemini | web app (gemini.google.com) |
| Caps+O O | Outlook | web app (outlook.office.com) |
| Caps+O P | 1Password | app |
| Caps+O S | Slack | app |
| Caps+O T | Teams | web app (teams.microsoft.com) |
| Caps+O Z | Zoom | web app |

* **Mac apps missing:** the apply's to-do `Open-or-switch apps missing: ...` names them with `brew install --cask ...`. Gemini (`google-gemini`; the cask named `gemini` is another app) is in `brew bundle`. Teams, Outlook and Zoom run installer packages that ask for the admin password, so they are `admin_casks` in `.chezmoidata/packages.toml`, outside `brew bundle`: `~/install.sh` at a terminal offers the missing ones (step 6), and leaves alone a copy from the App Store or IT.
* **Where:** Mac, `~/.hammerspoon/app_keys.lua` (chezmoi); Omarchy, the private guide `~/guides/omarchy/desktop-keys` (`setup-guides apply`). Caps+F (fill the screen) is under "Window Keys" ([Window Keys](windows.md)).
