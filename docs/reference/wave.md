# Wave Panes and Tabs

[← Cheatsheet](../CHEATSHEET.md)

Wave's keys differ per platform; the shell helpers are the same on both.

## Wave Panes and Tabs (macOS and Omarchy)

Wave's own keys use Cmd on macOS where they use Alt on Linux. Wave has no setting to change its keys.

The keys and shell helpers are in the cheatsheet's [Wave Panes and Tabs](../CHEATSHEET.md#wave-panes-and-tabs) group.

* **Omarchy's `Super + D`** (split right) is added by `~/guides/omarchy/wave-keys`, in Wave windows only; `Super + Shift + D` stays Omarchy's Docker, so split down is `Alt + Shift + D`.
* **Split with the mouse:** split buttons on each pane header (`app:showsplitbuttons`, set by chezmoi), on both.
* **Shell, inside Wave (both):** `wsr` (`wsplit right`), `wsd` (`wsplit down`), `wt` (a new pane in this folder, Wave picks where), `wr <command> [args...]` (a new pane running a command).

`wsr` and `wsd` press Wave's split keys through Hyprland on Omarchy, only when Wave is the active window. On macOS (and in a Wave session on another machine) they open a pane where Wave chooses and name the key to press instead: pressing keys from a script on macOS would need Accessibility permission for Wave, which would let anything running in Wave control every app. `wt`, `wr`, `wsr`, `wsd` exist only in Wave's shells (`WAVETERM_BLOCKID` set, `wsh` on `PATH`). New panes keep the folder and the connection of the focused pane.
