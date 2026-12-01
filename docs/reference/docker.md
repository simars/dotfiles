# Docker

[← Cheatsheet](../CHEATSHEET.md)

Docker helpers on every host.

## Docker Helpers

Defined in `~/.aliases`, so they work in zsh and bash (Omarchy).

| Command | Purpose | Example |
| :--- | :--- | :--- |
| `dkill` | `docker compose down` in every subdirectory of the current directory that has a `docker-compose.yml` or `.yaml`, printing each `(cd <dir>/ && docker compose down)` first when run on a terminal | `cd ~/code && dkill` |
| `dprune` | `docker system prune -a --volumes -f`: removes every stopped container, unused image, network and volume, without asking | `dprune` |
