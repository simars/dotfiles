# Machines and SSH

[← Cheatsheet](../CHEATSHEET.md)

Reaching the machines, telling them apart, and keeping them in step.

## SSH Hosts

`~/.ssh/config` (chezmoi) holds only what every host shares: `Host *` defaults, GitHub over port 443 (`ssh.github.com`), and first of all `Include config.d/*.conf`. Your own machines live in `~/.ssh/config.d/own-machines.conf`, which comes from the private `~/.cfg` repository (`config pull --rebase origin main` updates it), so this public repository names none of them, nor the tailnet, DDNS names or home addresses. Until `~/.cfg` is checked out, the include matches nothing and only GitHub and the defaults apply. The machine list, every path to each, the findings behind them and a check script are in `~/guides/ssh-reachability/` (also from `~/.cfg`).

Aliases follow `<machine>[-unlock].<how>`, where the suffix says how the name is reached; the bare name goes over Tailscale. Every path to one machine shares its `User`, key, agent forwarding, keepalives and one `HostKeyAlias`, so switching paths never asks to trust the machine again. Keepalives (every 30 s, 3 missed) end a dead connection within about 90 s, and the `ssh` wrapper then reconnects.

| Suffix | Reached through | Works from |
| :--- | :--- | :--- |
| `.tailnet` (or no suffix) | Tailscale's full MagicDNS name, which keeps resolving when another VPN replaces the DNS search list | anywhere Tailscale is up |
| `.local` | Bonjour/Avahi | home network |
| `.viaworks` | the Mac's `.local` name, through the always-on Omarchy machine over Tailscale | anywhere, while the Mac is at home: **wakes a sleeping Mac** (home-network traffic wakes a Mac on AC power; Tailscale traffic does not), and works when its Tailscale is off. Add `-J works.tplink` if yours is down too |
| `.lan` | the address reserved on the home router | home network |
| `.ddns`, `.tplink` | the router's port forwards, through a DDNS name | anywhere |

Agent forwarding is on for your own machines only, so `git pull`, `chezmoi update` and other GitHub access in an SSH session there use the key of the machine you connect from (a Mac's Keychain is locked to SSH sessions, and Omarchy sets its agent only for the desktop session). Never under `Host *`: while a session is open, an admin of the remote machine could use the key. A `-unlock` alias reaches a machine's disk-unlock screen while it boots (root on port 2222, its own host key alias, no agent; see `~/guides/omarchy/remote-disk-unlock`).

## Tailscale CLI on the Macs (`tailscale`)

`~/.local/bin/tailscale` (macOS only) runs Tailscale's CLI whichever variant is installed: Homebrew's open-source `tailscale` or the Standalone app's launcher in `/usr/local/bin` when present, otherwise the CLI inside the App Store app (`/Applications/Tailscale.app/Contents/MacOS/Tailscale`, which has no installer of its own). Omarchy and other Linux hosts use the packaged `/usr/bin/tailscale`. Over a plain `ssh host 'cmd'`, macOS's PATH is only `/usr/bin:/bin:/usr/sbin:/sbin`, so use `ssh host '~/.local/bin/tailscale status'` or a login shell (`ssh host zsh -lc 'tailscale status'`).

The commands are in the cheatsheet's [Machines and SSH](../CHEATSHEET.md#machines-and-ssh) group: `tailscale status` (peers, and how each is reached), `tailscale ping <host>` (whether a peer answers through Tailscale, and by which path) and `tailscale debug prefs` (this machine's settings: Tailscale SSH, exit node, auto-update).

## Which Machine Am I On

Every machine's short name is in three places:

| Where | Shows | When |
| :--- | :--- | :--- |
| zsh prompt | `~/proj ❯ … [works]` on the right of the line you type on, magenta | SSH sessions only (local terminals unchanged) |
| tmux status bar | the name at the right end of the top bar, magenta | always |
| Herdr tab bar | the name at the right end of the tab bar (after `ZOOM` when zoomed) | always; it runs on the Herdr server, so a session attached from another machine names the machine it runs on |

* **The names** are the SSH aliases (`works`, `mbp`, `mbp-work`, `mbp-16i`, `mbp-32i`): `~/.local/bin/host-label` prints this machine's from `~/dotfiles-local/host-labels` in the private `~/.cfg` ("hostname label" per line, the hostname as `hostname -s` prints it, any case), else its short hostname in lower case. `host-label` alone prints it; `host-label <hostname>` looks one up.
* **A new machine:** add its line to `~/dotfiles-local/host-labels`, commit with `config`.
* **The prompt** puts it on the right because Starship's prompt starts with a blank line. Inside a tmux or Herdr session started on the machine itself and attached over SSH, the shell does not know it runs over SSH, so there the bar names the machine instead of the prompt.

## SSH Key Passphrase

`ssh-key-remember` (`~/.local/bin`, every host) saves the `~/.ssh/id_rsa` passphrase in the machine's own keyring once, so the SSH agent unlocks the key by itself after every login and reboot instead of asking. On Omarchy it stores the entry GNOME keyring's SSH agent (`gcr-ssh-agent`) looks up, after checking the passphrase against the key; on macOS it runs `ssh-add --apple-use-keychain`, and `UseKeychain yes` plus `ssh-add --apple-load-keychain` in `~/.zprofile` read it back. Nothing goes into this repository. Run it in a terminal on the machine itself: macOS's Keychain is locked to SSH sessions. After every `chezmoi apply` the requirement check runs `--check` and warns while the passphrase is not saved.

* **Asked for the passphrase although it is saved?** The shell is not talking to that agent: `ssh-add -l` says `Error connecting to agent`. A tmux or Herdr server started from an SSH login hands every pane that login's forwarded agent socket (Herdr through `~/.config/herdr/herdr.sock.agent`), which is gone once the login ends; only a `herdr --remote` attach points Herdr's link somewhere else. On Linux, `~/.zshrc` then switches a new shell to GNOME keyring's agent (`$XDG_RUNTIME_DIR/gcr/ssh`) whenever `SSH_AUTH_SOCK` is dead, and leaves a live one alone. In a shell that is already open: `export SSH_AUTH_SOCK=$XDG_RUNTIME_DIR/gcr/ssh`. For good, start the server from a terminal at the machine (`herdr server stop` ends the programs in its panes, then `herdr`), so its panes also stop inheriting that login's `SSH_CONNECTION` (the `[works]` tag in the prompt, and Copilot CLI taking itself for remote) and get `WAYLAND_DISPLAY`.

The commands are in the cheatsheet's [Machines and SSH](../CHEATSHEET.md#machines-and-ssh) group.

* **`ssh-key-remember`** saves the passphrase once on this machine (says so and exits if it is already saved); `--force` saves it again, after changing the passphrase; `ssh-key-remember <key>` takes another key than `~/.ssh/id_rsa`.
* **`ssh-key-remember --check`** reports only, never prompts: exit 0 saved (or no passphrase), 1 not saved, 2 cannot tell (a Mac over SSH).

## Machines in Step

After a push, one command brings the other machines along, and a machine that missed it says so itself.

| Command | What it does |
| :--- | :--- |
| `machines-update` | For each machine in the private `~/guides/machines/hosts`, in order: SSH check, `config pull --rebase origin main`, `chezmoi update`; the machine you are on runs locally. A machine that holds changes back (mbp-32i) only pulls (`chezmoi git -- pull --ff-only`) and gets the cheatsheet. Ends with a summary: each machine's to-do list, the held-back count, `OFFLINE` for one that is off. Every command printed first; logs in `~/.local/state/machines-update/`. |
| `machines-update mbp mbp-work` | Only those machines. |
| `machines-update --status` | Read-only: how far each machine is behind GitHub, and chezmoi changes not applied. `--dry-run` prints the commands only. |
| `machines-update --check` | Read-only health of every machine in one summary: on Omarchy `update-check`'s CHECK lines; elsewhere git credential helpers whose program is missing (`git-helper-check`), macOS privacy permissions denied or not asked yet (`mac-permissions`, which over SSH can read them and saves the check for the Mac's own shells), files changed outside chezmoi. Exit 1 when anything needs a look. |
| `dotfiles-behind` | Runs in every new interactive zsh: one line such as `dotfiles: 3 new (chezmoi update) · ~/.cfg: 1 new (config pull --rebase origin main)`, or `2 not pushed`; silent when in step. It compares with the last fetch (no network), and fetches in the background at most every 6 hours, never asking for a passphrase. `dotfiles-behind --fetch` checks now. A machine marked to hold changes back (`~/.local/state/dotfiles-behind/hold`, set by `machines-update`) is told to pull without applying. |

`machines-update` is an alias to the private `~/guides/machines/update.sh` (in `~/.cfg`); `dotfiles-behind` is `~/.local/bin/dotfiles-behind`.
