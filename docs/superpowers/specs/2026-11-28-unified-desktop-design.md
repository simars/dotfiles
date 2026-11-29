# One Desktop on Every Machine: Captures, Dictation, Herdr App, App Keys

Date: 2026-11-28. Status: decided with the user in conversation on 2026-11-28, including the reviewer's questions
(see "Decisions after review"); awaiting their approval of this document.
Builds on `2026-11-26-caps-lock-prefix-design.md` (Caps Lock as the window-key prefix) and
`2026-11-26-mac-window-keys-design.md` (the window keys).

## Intent

The user does office and mixed work on three machines: works (Omarchy), mbp-work and mbp (Apple silicon, macOS 27).
They want those three to feel like one machine, the way the window keys and the Caps prefix already do. Four areas,
in this order:

1. **Captures:** screenshot, text from screen (OCR), screen recording and colour picking on the same keys.
2. **Dictation:** the same dictation keys everywhere; on the Mac, an easy switch between Apple's dictation and
   Superwhisper, as Omarchy switches between Voxtype and Superwhisper; one vocabulary everywhere.
3. **Herdr:** the terminal Herdr (in Ghostty) and the Herdr desktop app both in use, because the user does not yet
   know which they will prefer.
4. **Apps:** the apps the user uses most installed everywhere, and one way to open or switch to them by key.

The Intel Macs (mbp-16i, mbp-32i) are used less, never for office work, and run Antigravity as their main agent.
They follow where it is cheap; gaps there are accepted.

**Goals:**
- One shared key layer on the Caps prefix for all of the above, identical on every machine.
- Additive: every key the user has today keeps working.
- Set up by `chezmoi apply` (Macs) and the Omarchy guides, like everything before it.

**Non-goals:**
- Changing what happens after a capture: Omarchy keeps omasnap's preview and editor, the Macs keep CleanShot's
  overlay.
- One session world for both Herdrs (the user said separate is fine).
- Porting the Herdr layout scripts (`herdr-layout`, `herdr-equalize`, `herdr-join`) to the app.
- Office-grade parity on Omarchy: Teams, Outlook and Gemini are web apps there.
- Moving Option+Space away from Gemini (mbp) or ChatGPT (mbp-work).

**Anti-goals** (failure even if it works):
- Taking over an Omarchy default key or a key the user has today.
- Dictation that fires while typing, e.g. Right Option used for a character starting a recording.
- A managed file that silently stops an app from updating itself (the Herdr app's key file, see Part 3).
- Vocabulary words learnt on one machine being lost by a sync.
- Work names in the public chezmoi repository.

## Constraints (from the repositories)

- **Omarchy's Hyprland files are changed only by private guides** in `~/guides/omarchy/<name>` (tracked in `~/.cfg`):
  a marked block in `~/.config/hypr/bindings.lua`, with `apply.sh`, `undo.sh`, `status.sh`, `test.sh`, `--dry-run`,
  every command printed (`run` helper). chezmoi only reports them (`omarchy_guides` in `.chezmoidata/omarchy.toml`).
- **Omarchy packages** only through `[omarchy]` in `.chezmoidata/packages.toml` (`omarchy pkg add` / `aur add`).
- **Apple silicon packages** through `[darwin.brew]`; apps already in `/Applications` are adopted
  (`[darwin.brew.cask_apps]`). **Intel Macs: never automated**, by hand with `docs/INTEL_MACS.md`.
- **App-written files** get only their keys from a `modify_` script, never a full copy.
- **Mac scripts run under bash 3.2**; GNU-first fallbacks for BSD/GNU differences.
- **Caps prefix:** Omarchy keyd 2.6.0 makes held Caps = Ctrl+Alt+Super (never `keyd reload`). On the Mac,
  Hammerspoon's `M.capsKey` turns F18 into actions **only for keys it knows** and swallows every other key, so each new
  Caps key needs an entry there as well as a `PREFIX` hotkey for Ctrl+Option+Cmd.
- **Test desktop keys on an unlocked Mac**, judged on screen, not over SSH.
- Cheatsheet (`docs/CHEATSHEET.md`) in the same commit as any key or tool change; `tests/host-profiles.sh` for
  platform rules; the end-of-apply to-do list for anything the user must do by hand.
- No work identifiers in this repository. The vocabulary lives in the private `~/.cfg`.

## The shared Caps layer (decided)

Caps held = Ctrl+Alt+Super (Omarchy) = Ctrl+Option+Cmd (Mac). Keys already used under it on Omarchy and left alone:
B, D, E, F, R, T, W, Z (Omarchy's own), C (screenshot), U, comma, Delete, digits, arrows. New keys:

| Caps + | Does | Omarchy | Mac (CleanShot X on mbp-work, mbp) |
| :--- | :--- | :--- | :--- |
| C | screenshot of a region | already Omarchy's (`omarchy-capture-screenshot`) | `cleanshot://capture-area` |
| Shift+C | full screen | `omasnap --capture-fullscreen` (through `omarchy-capture-screenshot`) | `cleanshot://capture-fullscreen` |
| X | text from screen to the clipboard | `omarchy-capture-text` | `cleanshot://capture-text` |
| V | start / stop screen recording | the Alt+Print command | CleanShot's own Record shortcut (see Part 1) |
| M | capture menu | `{ menu = "capture" }` | `cleanshot://all-in-one` |
| P | colour picker | `hyprpicker -a` | `hs.dialog.color` (macOS colour panel and its eyedropper); builder's call |
| Space | dictation start / stop | `omarchy-dictation toggle` | the chosen dictation app (Part 2) |
| F | (Omarchy's own: full-screen desktop) | unchanged | fill the screen / back (new, Hammerspoon) |
| O, then a letter | open or switch to an app | Hyprland submap | Hammerspoon modal |

Existing keys stay: Print, Alt+Print, Super+Print, Super+Ctrl+Print, Super+Ctrl+C on Omarchy; Cmd+Shift+3/4/5
(CleanShot) on the Macs; Alt+Space and Ctrl+Alt+Space on Omarchy.

## Part 1: Captures

**Approach (picked by the user): a shared layer on the Caps prefix.** Considered and rejected: Mac keys on Omarchy
(Super+Shift+3/4/5 clash with Omarchy's move-window-to-workspace) and Omarchy's Print keys on the Mac (no Print key on
MacBooks; may come later for PC keyboards).

- **Omarchy:** a new guide adds the binds in the table to its marked block.
- **Mac:** a Hammerspoon module (in `dot_hammerspoon/`) opens CleanShot's `cleanshot://` links with
  `open -g`. CleanShot (Setapp, `com.getcleanshot.app-setapp`, 5.0.2 on both Macs) has no link that stops a recording,
  so **Caps+V uses CleanShot's own Record Screen shortcut** set to Ctrl+Option+Cmd+V, which starts and stops it.
  - **Changed 2026-11-28 (later):** Caps+V is macOS's own recording on every Mac (`screencapture -i -U -J video -p`; Caps+V again
    presses Cmd+Ctrl+Esc), so nothing in CleanShot is set or checked; Caps+X without CleanShot runs `screen-text`
    (macOS's text recognition). Apple's dictation keys are no longer a to-do.
  - CleanShot keeps its shortcuts as JSON data in its defaults (`LAVAtakeArea` = `{"carbonKey":21,"carbonModifiers":768}`
    on both Macs). The Record key's name is unknown: set it once by hand on one Mac and diff `defaults read`. If it
    can be written reliably, chezmoi sets it; otherwise it is a once-per-Mac step in `docs/NEW_MACHINE.md` with a
    to-do when missing.
  - Whether Hammerspoon's Caps path can reach CleanShot's own hotkey (a posted key event versus Hammerspoon's
    `PREFIX` hotkey catching it first) needs a hands-on check.
- **Fallback where CleanShot is missing** (Intel Macs, a new Mac): C and Shift+C use macOS `screencapture`
  (`-i -c`, `-c`), M opens macOS's Screenshot app, X and V do nothing. Accepted gaps.

## Part 2: Dictation

**Keys (decided):**

| | Omarchy | Mac |
| :--- | :--- | :--- |
| Push-to-talk | hold Right Alt (today) | hold Right Option (new) |
| Start / stop | Caps+Space (new); Alt+Space stays | Caps+Space (new) |
| Apple's own keys | — | Globe pressed twice **and** Control pressed twice, on every Mac (today: Globe on mbp-work, Control twice on mbp) |

Option+Space stays with Gemini (mbp) and ChatGPT (mbp-work).

**Install:** Superwhisper on every Mac: Homebrew cask `superwhisper` (3.2.2) on Apple silicon, `docs/INTEL_MACS.md`
on Intel (it supports Intel, macOS 14+). Plus its CLI (`superwhisper` with `vocab`, from
`https://superwhisper.com/install-cli.sh`; how it gets installed, and whether it needs a licence, the builder checks).

**Switching (Mac):** a `dictation-switch apple|superwhisper` command (no argument prints the current choice) plus a
Hammerspoon menu-bar item that runs it. The chosen app gets Caps+Space and hold-Right-Option; the other one gets none.
Proposed mechanism, to be proven by a spike:
- Superwhisper chosen: Superwhisper runs, its push-to-talk key is Right Option, Caps+Space opens its record link
  (`superwhisper://record`, from a community source; confirm).
- Apple chosen: Superwhisper is quit; Hammerspoon starts and stops Apple dictation on Caps+Space and on Right Option
  down/up (how: the focused app's Edit > Start Dictation menu item, or posting the Control-twice key; pick what works).
- Apple's own Control-twice key works in both states.
On Omarchy, `dictation-switch` wraps `~/guides/omarchy/dictation/switch.sh` (Voxtype / Superwhisper), so the command
is the same everywhere.

**Apple's two keys:** macOS appears to keep them in two separate settings: "Press 🌐 key to → Start Dictation (press 🌐
twice)" and the dictation shortcut "Press Control key twice" (`com.apple.symbolichotkeys` 164; mbp-work has the Globe
form today). Confirm on one Mac's screen by changing each in System Settings and diffing `defaults read` (AGENTS.md
3.5), then set them as macOS settings data. If macOS allows only one, it keeps Control twice and Hammerspoon adds
Globe twice.

**Right Option and typing (decided: a short delay, Macs only):** chezmoi keeps right Option for special characters on
the Mac (Canadian layout). Recording starts only after Right Option has been held **alone** for about 0.3 s; Right
Option + a key within that time types the character as today and nothing records or flashes. Hammerspoon owns the
key and drives the chosen app, unless Superwhisper's own push-to-talk turns out to wait the same way. Omarchy is
unchanged: Right Alt starts at once, as the user uses it today.

**One vocabulary (my call on where):** a private, cross-platform guide `~/guides/dictation/` in `~/.cfg` holds
`vocabulary.csv` (Superwhisper's own `vocab export` format: terms, pronunciations, replacements), the shared language
(`en`) and tone (`semi-formal`, today's), and a `vocab.sh` (`pull`, `capture`, `status`):
- `pull` puts the shared list into this machine's Superwhisper through its CLI (Linux `vocab import`, Mac `vocab`).
  Entries only this machine has are **kept** and reported as a to-do ("run `vocab.sh capture`"), never deleted.
- **Deliberate removals (my call):** the shared file has a `removed` list. `pull` deletes those entries on every
  machine; `capture` never adds them back. Removing a word = moving it to that list. The same applies to the Mac
  modes.
- `capture` adds this machine's own entries to the shared file and shows the diff; the user commits with `config`.
- **Voxtype too (decided):** on Omarchy `pull` also writes the shared replacements into Voxtype
  (`voxtype config set text.replacements.<heard> '<want>'`), so they apply whichever app is chosen. Voxtype has no
  term list, only replacements. **Apple dictation gets nothing (accepted gap):** its only route is macOS's
  system-wide text replacements, which would also rewrite what the user types.
- `chezmoi apply` runs `pull` where the guide and Superwhisper exist (as it runs ai-tooling's deploy).
- Language and tone are set on Omarchy through `superwhisper general set`; on the Mac by whatever the CLI or the
  settings file allows (the builder checks), else a to-do.
- **Cleanup instructions** (Mac modes with a custom prompt, `~/Documents/superwhisper/modes/*.json`) exist on the Mac
  only: they sync between the Macs through the same guide; Omarchy has only the built-in cleanup and tone.
  Superwhisper's own Filesync needs a licence on every install, and the Omarchy copy is unlicensed, so it is not used.

## Part 3: Herdr: terminal and app side by side

**Facts (2026-11-28):** the Herdr app (0.1.16; `herdr-app`, core `hc` 0.1.22) is installed on works, mbp-work and
mbp, and has never been opened on the Macs. It runs its own core (`herdr-core serve`) beside the terminal Herdr server
(0.9.5); its manual says "The app does not read the TUI's config.toml". Its keys are `~/.config/herdr-app/keys.json`:
single chords, no prefix. "Any edit, even whitespace, keeps the entire file as yours; new default shortcuts must then
be added by hand."

**Decided:** both stay; separate worlds; the user picks one per task.

- **Keys:** a chezmoi `modify_` script for `keys.json` (both platforms) sets only these keys, so the app means what the
  terminal Herdr means where the same chord exists in both:

  | Chord | Terminal Herdr | App today | App after |
  | :--- | :--- | :--- | :--- |
  | Alt+1..9 | tab N | space N | tab N |
  | Alt+Up / Alt+Down | previous / next workspace | previous / next agent | previous / next space |
  | Alt+Enter / Alt+Shift+Enter | split down / right | — | split down / right |
  | Alt+Esc | close pane | — | close pane |
  | Ctrl+Alt+arrows | focus pane | — | focus pane |
  | Ctrl+Alt+Shift+arrows | resize pane | — | resize (if the app has a command) |
  | Alt+Shift+Left / Right | move tab | — | move tab |
  | Alt+Left / Right | go to the program (word jump) | focus pane | go to the program |

  Everything else stays the app's (Ctrl+Shift+T new tab, Ctrl+Shift+O/E split, Ctrl+Shift+X close, Ctrl+Shift+Z
  zoom, F2 rename, ...): those are its equivalents of the prefix actions. Where the agent keys go (app's Alt+Up/Down
  today) is the builder's call. The Mac's key file may use Cmd where Linux uses Ctrl: check it after the first launch.
- **App updates:** because a managed `keys.json` stops getting new defaults, the apply records the app version it
  last checked; when the version changes it adds a to-do: look at the app's new default keys (the app's update notes).
- **Agents:** ai-tooling's deploy installs the app's two skills (`herdr-app --skill`, `hc --skill`) next to
  terminal Herdr's, the same way (marker file, time limit).
- **From a phone (SSH, e.g. Termius):** `herdr` attaches to the terminal Herdr's sessions; `hc` lists the app's
  terminals and attaches to one (Ctrl+\ detaches; `hc attach --observe` to watch). Verified that `hc` reaches the
  core from a bare SSH-like shell; attaching from a phone is a hands-on test.
- Fix the wrong comment in `dot_config/herdr-app/modify_settings.json` ("The app reads ~/.config/herdr/config.toml for
  everything herdr shares").
- Cheatsheet: one table with both Herdrs side by side, and the phone line.

## Part 4: Apps

**Installs:**
- Apple silicon list (one list for every Apple-silicon Mac; Teams and Outlook on mbp too, confirmed): add
  `superwhisper`, `zoom`, `microsoft-teams`, `microsoft-outlook`, `antigravity-ide`, each
  adopted where already installed (mbp's Teams is `Microsoft Teams (work or school).app`: check what the cask
  installs). Gemini.app is not from the App Store; whether Homebrew has a cask for it the builder checks, else by hand.
- Omarchy: `antigravity-ide` from the AUR (84 votes, 2.8.0), web apps for Teams, Outlook and Gemini through
  `omarchy-webapp-install` (Zoom's already exists).
- Intel Macs: added to `docs/INTEL_MACS.md`, by hand.

**Open or switch by key (decided): hold Caps, tap O, tap a letter.** Chosen over Caps+Shift+letter (three keys on the
left hand, and Shift on the Caps layer already means "send the window") and over taking Omarchy's Caps letters.

| Caps+O, then | App | Omarchy |
| :--- | :--- | :--- |
| A | Claude (desktop) | `claude-desktop` |
| B | Chrome | app |
| C | Cursor | app |
| E | VS Code | app |
| G | Ghostty | app |
| H | Herdr app | app |
| I | Antigravity IDE | AUR |
| M | Gemini | web app |
| O | Outlook | web app |
| P | 1Password | app |
| S | Slack | app |
| T | Teams | web app |
| Z | Zoom | web app |

- Opens the app if closed, focuses it if open. Omarchy: `omarchy-launch-or-focus` / `omarchy-launch-or-focus-webapp`;
  Mac: Hammerspoon `hs.application.launchOrFocus`.
- After Caps+O a small list of the letters shows; any other key or Esc leaves; a timeout leaves too. Works whether
  Caps is still held or released between the taps. Omarchy: Hyprland submap (0.56.2 has `keybinds.submap`); keyd's
  200 ms roll rule applies to the first tap. Mac: `hs.hotkey.modal` entered from `M.capsKey`.
- The list of apps and letters is data, shared by both sides where practical (the builder decides how far).

**Window extra:** Caps+F on the Mac fills the screen and a second press puts the window back (Omarchy's Caps+F is its
own full-screen-desktop toggle, left alone). Already matching, nothing to build: Cmd/Super+Space launcher,
Cmd/Super+Shift+V clipboard history (Mac: Paste, `com.wiheads.paste-setapp`; confirm its key).

## Where things go

| What | Where |
| :--- | :--- |
| Mac keys (captures, dictation, app modal, Caps+F), Caps entries | `dot_hammerspoon/` (new modules + `M.capsKey`) |
| `dictation-switch` | `dot_local/bin/` (both platforms) |
| Herdr app keys | `dot_config/herdr-app/modify_keys.json` |
| Packages | `.chezmoidata/packages.toml`, `docs/INTEL_MACS.md` |
| Apple dictation key (Control twice) | macOS settings data, as the desktop keys in `run_after_97` |
| Omarchy binds, web apps | new private guide `~/guides/omarchy/desktop-keys`, listed in `omarchy_guides` |
| Vocabulary, language, tone, Mac modes | private `~/guides/dictation/` |
| App skills | `~/ai-tooling` deploy |
| Docs | `docs/CHEATSHEET.md`, `docs/NEW_MACHINE.md`, this spec |

## Rollout

works, then mbp-work (judged on screen), then mbp; mbp-16i later; mbp-32i only approved targets (held-back review).
Each part can ship on its own, in the order above.

## Unknowns to settle by spike or hands-on test

1. CleanShot's Record shortcut key name and whether a posted Ctrl+Option+Cmd+V reaches it.
2. Superwhisper on the Mac: link names, Right Option as push-to-talk and whether it ignores Right Option + a key,
   CLI install and `vocab` syntax, licence needs.
3. Starting/stopping Apple dictation from Hammerspoon; whether macOS keeps Globe-twice and Control-twice together.
4. The Herdr app's keys on macOS (Cmd vs Ctrl) and its resize command.
5. Hyprland submap from Omarchy's Lua `bindings.lua`.

## Decisions after review (2026-11-28)

A reviewer read this as its builder. The user decided:
- Right Option push-to-talk waits about 0.3 s held alone (Macs only).
- The shared vocabulary feeds Superwhisper and Voxtype; Apple dictation is an accepted gap.
- Both Apple dictation keys (Globe twice and Control twice) on every Mac.
- Teams and Outlook on every Apple-silicon Mac, mbp included.
My call: deliberate removals spread through a `removed` list in the shared vocabulary.

## Left to the builder

Module and file names, how the app list is shared between the platforms, the hint list's look, the colour picker on
the Mac, where the Herdr app's agent keys move, the order of commits.
