# Dictation

[← Cheatsheet](../CHEATSHEET.md)

Hold a key and talk, on the Macs and on Omarchy.

## Dictation (macOS and Omarchy)

Hold a key and talk; let go and the text is typed where the cursor is. Superwhisper does the listening on both; each machine has one more backend (Apple's dictation on the Mac, Voxtype on Omarchy).

The keys are in the cheatsheet's [Dictation](../CHEATSHEET.md#dictation) group.

* **Hold Right Option (Mac) / Right Alt (Omarchy), alone:** dictate while held; on the Mac after **0.3 s** held alone, on Omarchy Omarchy's own key, unchanged.
* **Caps+Space** starts and stops on both. **Alt+Space** starts and stops on Omarchy (Omarchy's own, stays); on the Mac it is not used (Option+Space belongs to Gemini/ChatGPT).
* **Right Option + any key within 0.3 s types as before** (accents, symbols): nothing records and nothing flashes.
* **Which dictation:** `dictation-switch` shows the current one. Mac: `dictation-switch apple|superwhisper` (writes `~/.local/state/dictation/backend`; the Hammerspoon menu bar item shows it and has the same two choices). Omarchy: `dictation-switch voxtype|superwhisper` (runs `~/guides/omarchy/dictation/switch.sh`). Add `--dry-run` to only print the commands.
* **Mac without a choice saved:** Superwhisper when it is installed, else Apple's. Superwhisper needs one first launch with its setup finished; Hammerspoon sends it `superwhisper://record/start` and `/record/stop` with `open -g`, so Superwhisper stays in the background and the text goes where the cursor is (its CLI's `superwhisper start` brings it to the front, and the text went to Superwhisper). The CLI at `~/.local/bin/superwhisper` brings the shared vocabulary in. The apply names what is missing (`docs/NEW_MACHINE.md`).
* **Apple's dictation** stays as macOS has it (Globe twice, or whatever its Keyboard settings say): the apply only reports which keys are set (`INFO: Apple dictation keys`), never changes them and never lists them as a to-do. `dictation-switch apple` starts it from the Edit menu, which needs no key.
* **Vocabulary:** terms, replacements and pronunciations are shared between the machines by the private guide `~/guides/dictation`; check it with `~/guides/dictation/vocab.sh status`. `chezmoi apply` runs its pull. Apple's dictation takes no vocabulary, and the Mac's Superwhisper gets terms and replacements (pronunciations are Linux only).
