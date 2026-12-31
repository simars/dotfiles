# Window Keys

[← Cheatsheet](../CHEATSHEET.md)

How the window keys, the Caps Lock prefix and window rescue work on the Macs and on Omarchy.

## Window Keys (macOS and Omarchy)

One prefix for window keys on every machine: **Ctrl+Option+Cmd** on the Macs, **Ctrl+Alt+Super** on Omarchy. On a Windows-style keyboard that is the same three keys on both (Ctrl, Win, Alt: macOS treats Win as Cmd and Alt as Option); on a Mac keyboard, the three keys left of the space bar. Add Shift to move instead of look.

The keys are in the cheatsheet's [Window Keys](../CHEATSHEET.md#window-keys) group: Prefix + arrows, Prefix + Shift + arrows, Prefix + 1–9, Prefix + Shift + 1–9, Prefix + L, Prefix + U and Prefix + F (or Caps+F).

* **On the Mac** they come from Hammerspoon. Prefix + 1–9 goes to desktop N **of the screen under the mouse**; Prefix + U is window rescue (as Cmd+Ctrl+U, below).
* **On Omarchy** each is an alias of Omarchy's own key, which stays: Super+arrows, Super+Shift+arrows, Super+1–9 (workspace N of this monitor), Super+Shift+1–9, and window rescue as Super+Ctrl+U. Prefix + L has none (— Hyprland tiles by itself), and Prefix + F there is Omarchy's own full-screen-desktop toggle (stays).
* **Caps Lock is a one-key prefix:** hold Caps Lock instead of the three keys (Caps+arrows, Caps+Shift+arrows, Caps+1–9, Caps+Shift+1–9, Caps+L, Caps+U); a quick tap still turns capitals on and off. On Omarchy, Shift then Caps is still Compose. Typing fast from Caps onto a letter (within 200 ms) stays Caps Lock + letter, so it never fires a window or Omarchy shortcut. Mac: Hammerspoon (Caps Lock arrives as F18 while it runs); Omarchy: keyd, private guide `~/guides/omarchy/caps-prefix`.
* **Caps Lock in password fields (Mac):** macOS hides keys from Hammerspoon there (secure input), so a Caps tap does not toggle capitals in a password field; toggle before clicking into it. The three-key prefix works everywhere. If Caps Lock ever does nothing at all (Hammerspoon crashed), `hidutil property --set '{"UserKeyMapping":[]}'` gives it back until Hammerspoon starts again.
* **Swish keeps working:** the keys act only when pressed, nothing re-tiles behind your back, and macOS's own desktops stay the workspaces, so Swish's snaps and desktop swipes are untouched.
* **Desktop numbers are per screen**, as Omarchy's workspaces are per monitor. macOS itself counts desktops across screens (the main display's first), so the keys work out macOS's number and press its hidden "Switch to Desktop N" shortcut ("Same macOS Settings on Every Mac" in [macOS Settings](macos.md#same-macos-settings-on-every-mac)). Desktops keep their order (rearranging by recent use is off), up to 16 in total.
* **Sending** holds the window by its title bar while macOS switches desktop: the mouse jumps there for half a second after you let go of the keys. If an app's windows do not move (`~/Library/Logs/window-keys.log` says `NOT moved`), focus one and run `open -g "hammerspoon://window-keys-probe"`: the log lists the spots that drag it; add one to `GRAB` in `dot_hammerspoon/window_keys.lua.tmpl`.
* **Not taken:** Cmd+Ctrl+arrows stay Ghostty's split resize on the Mac. On Omarchy, Ctrl+Alt+Super+Shift+arrows replaces Ghostty's 100 px split resize (Super+Ctrl+Shift+arrows and the leader's Alt+arrows remain). macOS's Invert Colors shortcut (Ctrl+Option+Cmd+8) would take desktop 8: the apply warns if it is on.
* **Where:** Mac, `~/.hammerspoon/window_keys.lua` (chezmoi; needs Hammerspoon, see "Lost and Minimized Windows"); Omarchy, the private guide `~/guides/omarchy/window-keys` (`setup-guides apply`).
* **Near miss:** tmux and Herdr use Ctrl+Alt+arrows (panes, no prefix); add Super/Cmd and you are moving windows.

## Jump to a Window (macOS and Omarchy)

**Caps+J** lists every open window on every desktop or workspace. Type part of a title, app name or desktop number and press Enter to go to that window; Esc closes the list.

* **On the Mac** (also Ctrl+Option+Cmd+J) it is Hammerspoon's search list. The list is grouped by desktop: the one you are on first, then the others in order. A window macOS gives no title for is listed under its app's name. A window that is on every desktop is listed once, as "All desktops", and not at all if its app doesn't report it (a hidden panel). A window on another desktop is reached by switching there first, as Caps+1–9 does. Minimized windows that are on no desktop are not listed: Cmd+Ctrl+U brings them back. Where: `~/.hammerspoon/window_picker.lua` (chezmoi).
* **On Omarchy** it is Omarchy's menu, grouped by workspace as on the Macs: the one you are on first, then those on other monitors, then by number. Where: the private guide `~/guides/omarchy/desktop-keys`.

## Lost and Minimized Windows

Cmd+Tab picks an app, not a window: when every window of the app is minimized, or sits off-screen after a display change, the app comes to the front and nothing shows. These bring the windows back:

| You want | macOS | Omarchy |
| :--- | :--- | :--- |
| Bring back the app you just picked: unhide it, restore its minimized windows, pull its off-screen ones in, stacked on this screen | **Cmd+Ctrl+U** (Hammerspoon) | |
| The same for every app | **Cmd+Ctrl+Shift+U** | **Super+Ctrl+U**: every minimized window (Super+M) and every off-screen floating window to this workspace (private guide `~/guides/omarchy/window-rescue`) |
| Restore one minimized window while switching | Cmd+Tab to the app, press Option, then let go of Cmd (several minimized windows: may not work) | Click it in the dock |
| See all of an app's windows, minimized ones too | Ctrl+Down (App Exposé); click one | |
| Center or fill the active window | Fn+Ctrl+C / Fn+Ctrl+F | |
| Arrange several windows | Fn+Ctrl+Shift+arrows, or Swish's swipes | Hyprland tiles by itself |
| Unminimize with the trackpad | Swish's unminimize swipe: once for this screen, twice for all | |

* **Stacked:** each window brought back is centered on the screen you are using, the next one 40 px down and right, the last one focused; a short alert says what came back ("Nothing minimized or off-screen" otherwise).
* **Not moved:** windows on another Space (Cmd+Tab switches to their Space: macOS's default, System Settings > Desktop & Dock > Mission Control) and windows that are simply on another screen.
* **Hammerspoon** comes with the other casks (Intel Macs: by hand, `docs/INTEL_MACS.md`). chezmoi writes `~/.hammerspoon/init.lua`, `window_rescue.lua`, `window_keys.lua` and `capture_keys.lua` ("Window Keys" above and [Captures](captures.md)); put this Mac's own additions in `~/.hammerspoon/local.lua`. It reloads itself when they change and starts at login. Once per Mac: open it, choose Open at macOS's downloaded-app question, and switch it on in System Settings > Privacy & Security > Device Control and Data Access (Accessibility before macOS 27; add it with + if it is not listed). The config never asks for that permission itself: on macOS 27 asking showed "Hammerspoon would like to control this Mac" on every config reload. The apply lists Hammerspoon until it runs.
* **Closed to the tray** (the window closed, the app still running in the menu bar or Omarchy's tray): there is no window to bring back. Open the app again, or use its tray icon.
* **Check it:** each run adds a line to `~/Library/Logs/window-rescue.log`. Over SSH: `open -g "hammerspoon://window-rescue"` (`?all=1` for every app), then read the log.
