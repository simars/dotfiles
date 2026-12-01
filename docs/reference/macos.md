# macOS Settings

[← Cheatsheet](../CHEATSHEET.md)

The settings chezmoi keeps the same on every Mac, the privacy permissions it checks, and the shared iTerm2 look.

## Same macOS Settings on Every Mac

chezmoi writes macOS's own settings from `[[macos_defaults]]` in `.chezmoidata/macos.toml`, key by key where a Mac differs, after every apply (`run_after_97_macos_defaults.sh`, every Mac, Intel too). A change made in System Settings goes back at the next apply: change the repo instead (commit, push, `chezmoi update` on each Mac). Before that, `update-check` names it (`macOS setting ... is X here, Y in the repo`; it runs the same script check-only, writing nothing).

| Area | Settings |
| :--- | :--- |
| Dock | hidden, shown on hover at once with a quick slide; small icons (16) magnified to 128 on hover; minimized windows get their own Dock tile (Scale effect); no bouncing; no recent apps |
| Mission Control | windows grouped by app; dragging a window to the top edge does nothing; thumb and three fingers spread shows the desktop; desktops keep the order you give them (never rearranged by recent use); each display has its own desktops |
| Desktop shortcuts | macOS's own "Switch to Desktop 1–16" on a hidden combination (Ctrl+Option+Shift + `1`–`0` `-` `=` `[` `]` `;` `'`), which the window keys press for you ("Window Keys" in [Window Keys](windows.md)); Desktop N counts across screens, the main display's first |
| Caps Lock | arrives as F18 while Hammerspoon runs (it sets macOS's own `hidutil` remap at start, after a wake, at unlock and when a USB device appears, and clears it when it quits); Hammerspoon turns a tap back into Caps Lock and a hold into the window-key prefix ("Window Keys" in [Window Keys](windows.md)) |
| Windows and keys | double-clicking a title bar fills the screen; clicking the scroll bar jumps there; holding a key repeats it (no accent pop-up: Option+key still types accents) |
| Appearance | Dark, never Auto (the terminals' colours are dark) |
| Trackpad | natural scrolling (mouse too), tracking speed 2.5, tap to click; no tap-to-drag, drag lock or three-finger drag, so three-finger swipes stay for spaces and Mission Control |
| Finder | list view, path bar, status bar, folders first, search the current folder, new windows in Downloads, no extension-change warning, external drives on the desktop |
| Menu bar | battery percentage on, Spotlight icon off (Cmd-Space still works); both keys are older macOS's and were not yet seen working on macOS 27: check the menu bar after the first apply |

* **Left to each Mac:** the Dock's apps, hot corners, the clock (macOS's "date when space allows"), which Control Center items show in the menu bar.
* **When it changes something** the apply restarts the Dock, Finder or Control Center (only while they run), says which keys it wrote, and puts **log out and back in** on the to-do list for the trackpad, scrolling, appearance and Spotlight keys, which macOS reads at login. Apps pick up the title-bar, scroll-bar and key-repeat settings when reopened.
* **Invert Colors:** if macOS's Accessibility shortcut Invert colors (Ctrl+Option+Cmd+8) is turned on, the apply names it and puts turning it off on the to-do list: it takes the window key for desktop 8.
* **Remote access is checked, not set:** the same script reports Remote Login (SSH), Screen Sharing and wake for network access on AC, and puts any that is off on the to-do list with its fix (`OK:   remote access: ...` when all are on). Turning them on needs System Settings or sudo, so chezmoi never does it.
* **List view** applies to folders that never saved their own view; others keep theirs (View > as List, then View > Show View Options > Use as Defaults).

## Privacy Permissions (macOS)

macOS lets no script switch a privacy permission on, so they are checked instead: `mac-permissions` reads macOS's own list (System Settings > Privacy & Security) for the permissions this setup needs, `[[macos_permissions]]` in `.chezmoidata/macos.toml`. Every apply puts what is denied or not asked yet on its to-do list, as one line.

| App | Permission (its list in System Settings) | Without it |
| :--- | :--- | :--- |
| Hammerspoon | Device Control and Data Access (Accessibility before macOS 27) | the Caps keys, the window keys and the Cmd+Ctrl+U window rescue |
| Hammerspoon | Screen & System Audio Recording | Caps+V recording, and Caps+C and Caps+X without CleanShot X |
| Superwhisper | Device Control and Data Access | dictated text typed where the cursor is |
| CleanShot X | Screen & System Audio Recording | Caps+C, Caps+Shift+C, Caps+X and Caps+M through CleanShot X |
| 1Password | Device Control and Data Access | filling passwords into apps (Universal Autofill) |

| Command | Does |
| :--- | :--- |
| `mac-permissions` | one line per permission: `OK`, `DENIED` or `NOT ASKED`, each with its fix (apps not installed are left out); exit 1 when something needs a hand |
| `mac-permissions --open` | at the Mac: opens the System Settings page of each one that needs a hand and names what to switch on there |
| `mac-permissions --reset` | clears each denied answer (`tccutil reset SERVICE BUNDLE_ID`), so the app asks again the next time it needs it |
| `--dry-run` | with `--open` or `--reset`: prints the commands only |

* **Clicked Don't Allow (or Open Settings and lost the page)?** `mac-permissions --open` at the Mac. A denied app is already listed there with its switch off; one never asked can be added with **+**.
* **Full Disk Access:** reading macOS's list needs it. SSH sessions have it (Remote Login), terminal apps usually do not. Each successful read is saved (`~/.local/state/mac-permissions/rows`) and used, with its time, where the list cannot be read, so a check at the Mac shows the last apply over SSH (`machines-update`) until the next one. A read from before a macOS update is not used (an update can reset permissions): the check says so until the next apply over SSH.
* **Not checked:** the microphone (Superwhisper asks for it during its own setup): macOS 27 keeps that answer where the list above cannot see it.
* **~/install.sh** at the Mac offers `mac-permissions --open` while something is missing.

## Same iTerm2 on Every Mac

chezmoi gives every Mac the same iTerm2 look from the repo. A second dynamic profile, **"Shared Look (chezmoi)"** (`~/Library/Application Support/iTerm2/DynamicProfiles/chezmoi-0-shared-look.json`, from `chezmoi-0-shared-look.json.tmpl`), is the parent of "Default (Left Option as Alt)", so that profile shows the shared look plus left Option as Alt.

| What | Where it lives |
| :--- | :--- |
| The look: JetBrains Mono Nerd Font Mono 12, no second font, no ligatures (iTerm2 drops GPU rendering with ligatures on), the Atom colours, silent bell with a screen flash, 10,000 lines of scrollback | `chezmoi-0-shared-look.json.tmpl`; chezmoi owns the whole file and iTerm2 never rewrites it |
| Triggers in full-screen apps (herdr, tmux, vim, Claude Code): off, so iTerm2 stops warning that triggers are slow there | `iterm2_triggers_in_interactive_apps` in `.chezmoidata/macos.toml` |

* **Change the look:** edit the template in the repo, commit, push, then `chezmoi update` on each Mac. iTerm2 reloads dynamic profiles by itself.
* **Changes made in iTerm2's Settings** to "Default (Left Option as Alt)" stay on that Mac only, and every apply names them; except right Option and the "triggers in interactive apps" checkbox, which the next apply resets to the shared look's values. The shared look itself goes back to the repo's values when its file reloads.
* **The profile list** shows "Shared Look (chezmoi)" too; it cannot be hidden. Use "Default (Left Option as Alt)".
* **Global settings**, kept outside profiles and written key by key where a Mac differs (`[iterm2_globals]` in `.chezmoidata/macos.toml`): clipboard access for programs (OSC 52), copy on select, double-click selects a whole URL or path, no tab bar in full screen, no Touch Bar Esc feedback, print in black and white, a pasted tab becomes 4 spaces. iTerm2 reads them at start, so the apply that changes one says to reopen iTerm2. Window frames, the toolbelt and update checks stay per Mac.
* **After every apply** `run_after_96_macos_iterm2.sh` prints, with `OK:` or `NOTE:`: whether the global settings match, whether chezmoi's profile is the default, whether the Claude Code integration is installed, and which settings were saved in "Default (Left Option as Alt)" on this Mac only (keys beyond chezmoi's own whose value differs from the shared look, since iTerm2 keeps some keys it saves even with the shared look's value; and triggers beyond the two Claude Code ones). The first three put their fix on the to-do list; local changes are only reported, since a deliberate local tweak may stay.
* **Still by hand, once per Mac:** install the Claude Code integration (iTerm2 > Install Claude Code Integration), make chezmoi's profile the default, reopen iTerm2 after the first apply, and Warp's Option setting if you use Warp.
