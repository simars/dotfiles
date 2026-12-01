# Setup and Updates

[← Cheatsheet](../CHEATSHEET.md)

A new machine in one command, what is left after it, and what to check after an OS update.

## New Mac (one command)

From Terminal on a fresh Apple-silicon Mac (Intel Macs: `docs/INTEL_MACS.md`):

```bash
bash <(curl -fsSL https://raw.githubusercontent.com/simars/dotfiles/main/bootstrap/macos.sh)
```

Homebrew (its installer brings the Command Line Tools) and chezmoi from it, the SSH key (stops until `~/.ssh/id_rsa` is there),
`chezmoi init --apply` (apps, macOS settings, Ctrl+Space off, iTerm2's default profile, `gh` over SSH, Hammerspoon
opened once), GitHub over SSH and the passphrase, then `~/.cfg` and its installer (`~/guides/install.sh`: dotfiles-local
links, Claude Code, ai-tooling, `gh` login, remote access, power; it asks). Every command is printed before it runs;
safe to run again. Then yours: sign-ins, Tailscale, Hammerspoon's permission, iTerm2's Claude Code integration, Screen
Sharing control, a log out (`docs/NEW_MACHINE.md`, section A).

## New Omarchy Machine (one command)

From a terminal on a fresh Omarchy, signed in as yourself:

```bash
bash <(curl -fsSL https://raw.githubusercontent.com/simars/dotfiles/main/bootstrap/omarchy.sh)
# with the remote disk unlock (changes boot; per machine): add --with-remote-unlock
```

| Step | What happens | Your part |
| :--- | :--- | :--- |
| 1. chezmoi, git | `omarchy pkg add chezmoi git` | sudo password |
| 2. Dotfiles and setup | `chezmoi init --apply` (https): packages and apps, Tailscale and 1Password installers, the `omarchy_dev_env` runtimes (`go`), shell plugins | chezmoi's four questions (Git email and name, work email or `none`, work GitHub orgs); the Tailscale login link |
| 3. SSH key | stops until `~/.ssh/id_rsa` is there (copy it by hand), saves its passphrase (`ssh-key-remember`), checks GitHub over SSH, switches chezmoi's remote to SSH | copy the key; its passphrase once |
| 4. `~/.cfg` and the rest | clones the private bare repository, then runs its installer (`~/guides/install.sh`): checkout (never overwrites a file; stops and names it), the Claude Code login, ai-tooling, the `gh` login, `setup-guides apply` (the guides in `omarchy_guides`, `.chezmoidata/omarchy.toml`) | answer its questions (Enter takes the default) |
| 5. Remote disk unlock | only with `--with-remote-unlock`: the guide's `apply.sh`; the router steps are in its README | router, first unlock at the machine |
| 6. Summary | the requirement check and the guides' verdicts | read it |

Every command that changes the machine is printed (`$ command`) before it runs, in the bootstrap and in the installer.

Safe to run again: after a stop (the SSH key, a failed step) fix the cause and run the same command. Per machine afterwards: monitors (the bar's Display widget, monitor-layout), the tablet mapping, theme, web apps, and signing in to the apps. The installer offers the `claude` and `gh` logins (run `~/guides/install.sh` again for any you declined), and every apply sets `gh`'s `git_protocol` to ssh; `chezmoi apply` deploys ai-tooling once `~/.cfg` is checked out, and the to-do list at the end of it names whatever is left. The whole list, Mac included: `docs/NEW_MACHINE.md`.

## Omarchy Setup

Listed in `.chezmoidata/omarchy.toml`; `chezmoi apply` on Omarchy does what it can and the requirement check after every apply reports the rest, each with its fix.

| What | Listed as | Done by `chezmoi apply` | If missing |
| :--- | :--- | :--- | :--- |
| Runtime `go` (`omarchy install dev-env`). Never `python`: python3 outside projects stays Arch's; the check warns about a global mise Python | `omarchy_dev_env` | yes, from a terminal (needs sudo); otherwise prints the command | `omarchy install dev-env <lang>`; for Python: `mise unuse -g --no-prune python` |
| Tailscale (service, login, operator, Taildrop, bar widget) and 1Password (+ CLI, browser extension) | `omarchy_installers` | yes, from a terminal, when the package is missing | `omarchy install service tailscale` / `service 1password` |
| Shell plugins: monitor-layout (replaces Omarchy's display widget), drawing-tablet, sandman | `omarchy_plugins` | yes: `omarchy plugin add <url>` (latest version), enabled in the bar's right section | `omarchy plugin add <url> --enable` |
| Guides `zsh`, `terminals-clipboard`, `wave-keys`, `window-rescue`, `window-keys`, `caps-prefix` (`~/guides/omarchy`, private `~/.cfg`) | `omarchy_guides` | **no**, only reported | `setup-guides apply` (`setup-guides` alone shows each guide's verdict) |

Plugin settings stay per machine: `~/.config/omarchy/monitor-layout.json` (your monitors), `~/.config/omarchy-drawing-tablet/tablets.json` (tablet to screen), `~/.config/omarchy/sandman.json`. Update plugins with `omarchy plugin update`. On a new machine, `setup-guides` first asks for `~/.cfg` and prints the clone command.

## After an OS Update

On Omarchy, `omarchy update` runs `update-check` at its end (Omarchy's post-update hook, managed by chezmoi on Omarchy), and again after the next restart (post-boot hook, only when Omarchy's version or packages changed, or the last report is more than a day old). On a Mac, which has no update hook, every new terminal starts `update-check --if-changed` in the background, and it runs only when the macOS version or build changed since its last report, or once that report is a day old (which catches changes made by hand or by an app); there it checks files changed outside chezmoi, the macOS settings kept the same on every Mac, git helpers and links, and privacy permissions (`mac-permissions`). It reports in one place what the update changed that this setup cares about; until that report is clear, every new terminal says `update-check: N thing(s) to look at ...`, so a missed notification is not a missed problem.

| `update-check` reports | Means | Usual fix |
| :--- | :--- | :--- |
| `guide NAME: ...` | a guide is no longer active (Omarchy rewrote a file it marks, or a key clashes) | `cd ~/guides/omarchy/NAME && ./status.sh`, then `./apply.sh` (or `setup-guides apply`) |
| `... runs more than one action` | a key of ours is also bound by something else, and Hyprland runs both | re-run the guide's `apply.sh`: its keys replace whatever else has the chord |
| `new since the last report: ... replaces Omarchy's default` | an Omarchy update bound one of our keys; ours wins (INFO from then on) | keep ours, or give the key back (the guide's README) |
| `Omarchy replaced ~/.config/...` | an Omarchy migration reset a config (old copy kept as `NAME.bak.<epoch>`) | chezmoi-managed: `chezmoi apply`; a guide's block: `setup-guides apply`; else compare the two |
| `changed outside chezmoi` | a file chezmoi manages was rewritten (by the OS, the app or you) | the line names both ways: keep yours (`chezmoi re-add`, `chezmoi merge` for a template, or edit the `modify_` script) or ours (`chezmoi apply FILE`) |
| `macOS setting ... is X here, Y in the repo` (Mac) | a setting from `[[macos_defaults]]` was changed (in System Settings, or by a macOS update) | keep yours: set it in `.chezmoidata/macos.toml`; ours: `chezmoi apply` (the next apply puts it back anyway) |
| `privacy permission: ...` (Mac) | macOS has a permission this setup needs denied or not asked yet (an update can reset them) | at the Mac: `mac-permissions --open` |
| `remote access: ...` (Mac) | a Baseline line of `~/guides/macos/remote-access` is off (Remote Login, Screen Sharing, Touch ID for sudo); its per-Mac decisions are not reported, and always-on's verdict is INFO only | `cd ~/guides/macos/remote-access && ./status.sh`, then `./apply.sh` (sudo) or the System Settings page it names |
| `Omarchy's stock ... changed` | a file the shared tmux, Herdr or shell configs were merged from changed | merge it into the chezmoi source, refresh `docs/omarchy-stock/` |
| `git ... runs ..., which is gone` / `broken link` | a helper or link points at a program that moved (a mise tool that became a package) | point it at the program on `PATH` |
| failed service, `.pacnew` | as it says | `systemctl status`, `sudo pacdiff` |

Run `update-check` again after fixing; `update-check -v` prints each command it runs (all read-only). Keys our guides bind replace an Omarchy default on the same chord instead of both firing (`~/guides/omarchy/lib/rebind.lua`: `hl.unbind` matches the key text literally, so every modifier order is unbound).
