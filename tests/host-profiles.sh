#!/usr/bin/env bash
#
# Check what each kind of host gets from this repository, from any machine, without applying anything.
# `chezmoi --override-data` renders the templates as if this were macOS, Omarchy, Arch, Ubuntu or Debian, and the
# checks below hold the platform rules of AGENTS.md section 4: Omarchy keeps its own configs except the merged tmux and
# Herdr ones, Omarchy installs only with `omarchy pkg`, and ~/.bashrc is managed on macOS only.
#
# Usage: tests/host-profiles.sh [--base <git ref>]
#   --base also reports each run_onchange_ script whose macOS or Ubuntu render differs from <ref>: hosts like that
#   re-run it on their next apply. A report, not a failure.
#
# Makes its own chezmoi config from .chezmoi.toml.tmpl (below). Runs under bash 3.2, the macOS /bin/bash.
#
# SC2016 is off for this file: single-quoted `$` here is deliberate, either a grep pattern for a literal `$VAR` in a
# rendered file or code for a child shell (`bash -c`, `zsh -c`, stub scripts) that must expand it there, not here.
# shellcheck disable=SC2016

set -u

base=""
if [[ "${1:-}" == "--base" ]]; then
    base="${2:?--base needs a git ref}"
fi

cd "$(dirname "$0")/.." || exit 1
repo="$PWD"

# Every host sets both id and idLike: --override-data merges into the real data, so a Linux runner's own
# ID_LIKE=debian would otherwise leak into the Arch host.
host_data() {
    case "$1" in
        darwin) echo '{"chezmoi":{"os":"darwin","arch":"arm64","osRelease":{"id":"","idLike":""}},"agents_present":true}' ;;
        intel) echo '{"chezmoi":{"os":"darwin","arch":"amd64","osRelease":{"id":"","idLike":""}},"agents_present":true}' ;;
        omarchy) echo '{"chezmoi":{"os":"linux","osRelease":{"id":"omarchy","idLike":"arch"}},"agents_present":true}' ;;
        arch) echo '{"chezmoi":{"os":"linux","osRelease":{"id":"arch","idLike":""}},"agents_present":true}' ;;
        ubuntu) echo '{"chezmoi":{"os":"linux","osRelease":{"id":"ubuntu","idLike":"debian"}},"agents_present":true}' ;;
        debian) echo '{"chezmoi":{"os":"linux","osRelease":{"id":"debian","idLike":""}},"agents_present":true}' ;;
    esac
}
hosts="darwin intel omarchy arch ubuntu debian"

# Targets Omarchy ships and updates itself (plus herdr's existing config there, and the script that runs
# `mise install`). They must be managed everywhere else, so the Omarchy rule cannot leak.
omarchy_owned=".config/nvim/init.lua .config/nvim/lua/config/options.lua .config/alacritty/alacritty.toml
.config/starship.toml .config/mise/config.toml 90_sync_runtimes.sh .local/bin/mise-audit"

work="$(mktemp -d "${TMPDIR:-/tmp}/host-profiles.XXXXXX")"
trap 'rm -rf "$work"' EXIT

# Every chezmoi call here reads a config made just now from .chezmoi.toml.tmpl with CI's answers, and this checkout as
# the source: never this machine's own config or source directory, so a local run sees what CI sees. A later --config
# or --source on a call wins.
suite_config="$work/chezmoi.toml"
printf '' > "$work/blank.toml"
if ! command chezmoi --config "$work/blank.toml" --source "$repo" execute-template --init --no-tty \
    --promptString "What is your Git email address=ci-bot@example.com" \
    --promptString "What is your Git full name=CI Runner" \
    --promptString "Work email for your work GitHub orgs (none if this machine has no work repositories)=work@example.com" \
    --promptString "Work GitHub orgs (separate with commas)=example-org, other-org" \
    "$(cat "$repo/.chezmoi.toml.tmpl")" < /dev/null > "$suite_config"; then
    echo "FAIL .chezmoi.toml.tmpl does not render: $(cat "$suite_config")"
    exit 1
fi
chezmoi() { command chezmoi --config "$suite_config" --source "$repo" "$@"; }

# Every host renders the whole tree with that fresh config: a template reading a key the config no longer writes
# fails here, not on a new machine.
fresh_render_failures() { # prints "HOST: first error line; " for each host that fails
    local host err
    for host in $hosts; do
        if ! err="$(chezmoi --destination "$work/dest-$host" --override-data "$(host_data "$host")" archive --output /dev/null 2>&1 > /dev/null)"; then
            printf '%s: %s; ' "$host" "$(printf '%s\n' "$err" | head -1)"
        fi
    done
}
pass=0
fail=0

check() { # check NAME EXPECTED ACTUAL
    if [[ "$3" == "$2" ]]; then
        pass=$((pass + 1))
    else
        fail=$((fail + 1))
        echo "FAIL $1: expected [$2], got [$3]"
    fi
}

# Terminal checks: on_tty runs a command with stdin, stdout and stderr on a pseudo-terminal (script(1)) and prints
# its output with the carriage returns removed. util-linux script takes the command as one string (-c); BSD/macOS
# script takes it as arguments after the typescript file.
on_tty() { # on_tty CMD...
    local words
    if script --version 2> /dev/null | grep -q util-linux; then
        words="$(printf ' %q' "$@")"
        SHELL=/bin/bash script -qec "${words# }" /dev/null < /dev/null | tr -d '\r'
    else
        # BSD script writes the EOF character to the pty when stdin ends; the tty echoes it as ^D plus two
        # backspaces, possibly after the child's first output, so strip every ^D, not only a leading one.
        script -q /dev/null "$@" < /dev/null | tr -d '\r\b' | sed 's/\^D//g'
    fi
}
tty_ok=no
probe="$(on_tty sh -c '[ -t 2 ] && echo yes' 2> /dev/null)"
if [[ "$probe" == "yes" ]]; then
    tty_ok=yes
else
    echo "SKIP terminal checks: the probe printed [$(printf '%s' "$probe" | od -c | head -2 | tr -s ' ' | tr '\n' ';')], not [yes]"
fi
tty_check() { # tty_check NAME EXPECTED DIR CMD...: check, with CMD run in DIR on a terminal; skipped without one
    local name="$1" expected="$2" dir="$3"
    shift 3
    [[ "$tty_ok" == yes ]] || return 0
    check "$name" "$expected" "$(cd "$dir" && on_tty "$@")"
}

manages() { # manages HOST TARGET
    if grep -qxF -- "$2" "$work/$1.managed"; then echo yes; else echo no; fi
}

render() { # render HOST FILE [SOURCE_DIR]
    local source="${3:-.}"
    chezmoi --source "$source" --override-data "$(host_data "$1")" execute-template < "$source/$2"
}

check "every host renders with a fresh config" "" "$(fresh_render_failures)"

for host in $hosts; do
    if ! chezmoi --override-data "$(host_data "$host")" managed --include=all > "$work/$host.managed"; then
        echo "FAIL chezmoi managed for $host"
        exit 1
    fi
done

for target in $omarchy_owned; do
    check "omarchy leaves $target alone" no "$(manages omarchy "$target")"
    for host in darwin arch ubuntu; do
        check "$host manages $target" yes "$(manages "$host" "$target")"
    done
done

for host in $hosts; do
    expected=no
    [[ "$host" == darwin || "$host" == intel ]] && expected=yes
    check "$host manages .bashrc" "$expected" "$(manages "$host" .bashrc)"
    check "$host does not manage the repository's own tests" no "$(manages "$host" tests/host-profiles.sh)"
done

packages=run_onchange_before_00_install_packages.sh.tmpl
for host in $hosts; do
    render "$host" "$packages" > "$work/$host.packages"
    check "$host package script is valid bash" "" "$(bash -n "$work/$host.packages" 2>&1)"
done
# Packages install only on Apple silicon Macs. Intel Macs and Linux hosts are set up by hand and only say so.
check "darwin package script runs brew bundle" yes "$(grep -q 'brew bundle --no-upgrade' "$work/darwin.packages" && echo yes || echo no)"
for host in intel omarchy arch ubuntu debian; do
    check "$host package script installs nothing (no brew, apt, curl or sudo)" 0 "$(grep -cE 'brew |apt-get|dpkg|curl|sudo' "$work/$host.packages")"
done
for host in intel arch ubuntu debian; do
    check "$host package script reports the skip" 1 "$(grep -c '==> Skipping' "$work/$host.packages")"
    check "$host package script never calls omarchy" 0 "$(grep -c 'omarchy pkg\|install_missing' "$work/$host.packages")"
done
# Omarchy installs its listed packages with Omarchy's own commands only, never pacman directly.
check "omarchy package script installs with omarchy pkg add" 1 "$(grep -c '^install_missing "pkg add" ' "$work/omarchy.packages")"
check "omarchy package script installs AUR with omarchy pkg aur add" 1 "$(grep -c '^install_missing "pkg aur add" "antigravity" "antigravity-ide" "lunarvim-git" "waveterm-bin"$' "$work/omarchy.packages")"
check "omarchy package list leaves out bitwarden-cli (Node conflict)" 0 "$(grep -c 'bitwarden' "$work/omarchy.packages")"
check "omarchy package script never calls pacman or yay" 0 "$(grep -cE 'pacman |yay ' "$work/omarchy.packages")"
check "omarchy package script installs only from a terminal" 1 "$(grep -c '\[\[ -t 0 && -t 1 \]\]' "$work/omarchy.packages")"

# No host rewrites URLs: a rewrite to SSH made every fetch need an unlocked key (brew update, LazyVim).
for host in $hosts; do
    check "$host ~/.gitconfig rewrites no URLs" 0 "$(render "$host" dot_gitconfig.tmpl | grep -ciE 'insteadof')"
done

# Leak guard: on Omarchy chezmoi writes exactly one Neovim file; every other host gets the whole LazyVim tree.
check "omarchy manages only shared.lua under .config/nvim" ".config/nvim/lua/plugins/shared.lua" \
    "$(chezmoi --override-data "$(host_data omarchy)" managed --include=files | grep -E '^\.config/nvim/' | xargs)"
for host in darwin intel arch ubuntu; do
    for target in .config/nvim/init.lua .config/nvim/lua/config/options.lua .config/nvim/lua/plugins/shared.lua \
        .config/nvim/lua/plugins/theme.lua .config/nvim/lazy-lock.json .config/nvim/.neoconf.json; do
        check "$host manages $target" yes "$(manages "$host" "$target")"
    done
    check "$host gets no Omarchy-only Neovim file" "" "$(grep -E 'omarchy-theme-hotreload|all-themes' "$work/$host.managed")"
    # Omarchy's clipboard helper, with macOS added (pbcopy/pbpaste outside SSH), loaded as Omarchy's options.lua does.
    check "$host manages the Neovim clipboard helper" yes "$(manages "$host" .config/nvim/lua/config/remote_clipboard.lua)"
done
check "Neovim options.lua loads the clipboard helper" 1 \
    "$(grep -cxF 'require("config.remote_clipboard").setup()' dot_config/nvim/lua/config/options.lua)"
# The port only adds to Omarchy's file: of the stock lines, it replaces just these two, so a merge keeps Omarchy's code.
check "Neovim clipboard helper keeps every other stock line" \
    '<   local osc52 = require("vim.ui.clipboard.osc52")|<       if has_tmux and register == "+" and (in_ssh or not has_wayland)' \
    "$(diff docs/omarchy-stock/nvim/remote_clipboard.lua dot_config/nvim/lua/config/remote_clipboard.lua | grep '^<' | paste -sd'|' -)"

# Leak guard: on Omarchy chezmoi writes exactly these under ~/.config/mise, and nothing else.
check "omarchy manages only the shared mise settings" ".config/mise .config/mise/conf.d .config/mise/conf.d/50-shared.toml" \
    "$(grep -E '^\.config/mise(/|$)' "$work/omarchy.managed" | sort | xargs)"
for host in darwin intel arch ubuntu; do
    check "$host does not manage mise conf.d" no "$(manages "$host" .config/mise/conf.d/50-shared.toml)"
    check "$host manages default-python-packages" yes "$(manages "$host" .config/mise/default-python-packages)"
    check "$host mise config skips deprecated default_packages_file" 0 "$(render "$host" dot_config/mise/config.toml.tmpl | grep -c default_packages_file)"
done
# mise on Omarchy: option B (.chezmoidata/omarchy.toml, the default since 2026-11-06) deploys the shared settings
# without node; option A renders them empty, so chezmoi deletes any earlier copy. Neither carries tools,
# default_packages_file or set_gobin.
check "omarchy mise defaults to option B" true "$(chezmoi execute-template '{{ .omarchy_mise_project_settings }}')"
omarchy_a='{"chezmoi":{"os":"linux","osRelease":{"id":"omarchy","idLike":"arch"}},"omarchy_mise_project_settings":false}'
check "omarchy option A renders no mise settings" "" "$(chezmoi --override-data "$omarchy_a" execute-template < dot_config/mise/conf.d/50-shared.toml.tmpl | tr -d '[:space:]')"
omarchy_b='{"chezmoi":{"os":"linux","osRelease":{"id":"omarchy","idLike":"arch"}},"omarchy_mise_project_settings":true}'
chezmoi --override-data "$omarchy_b" execute-template < dot_config/mise/conf.d/50-shared.toml.tmpl > "$work/omarchy-b.mise"
check "omarchy option B follows python and ruby version files and uv venvs" 2 "$(grep -cE '^idiomatic_version_file_enable_tools = \["python", "ruby"\]$|^uv_venv_auto = true$' "$work/omarchy-b.mise")"
# Omarchy's npm-based agent CLIs run on the node mise picks for the folder, so a project's .nvmrc must not reach them.
check "omarchy option B never follows node version files" 0 "$(grep -c '"node"' "$work/omarchy-b.mise")"
check "omarchy option B installs prebuilt Rubies only" 1 "$(grep -cE '^compile = false$' "$work/omarchy-b.mise")"
check "omarchy option B mise settings carry no tools" 0 "$(grep -cE '^\[tools\]|^(node|python|go) *=' "$work/omarchy-b.mise")"
check "omarchy option B skips the deprecated default_packages_file" 0 "$(grep -c default_packages_file "$work/omarchy-b.mise")"
check "omarchy option B leaves GOBIN to mise (bash has no ~/go/bin)" 0 "$(grep -cE 'settings\.go|set_gobin' "$work/omarchy-b.mise")"
for host in darwin intel arch ubuntu; do
    check "$host mise config follows node, python and ruby version files" 1 "$(render "$host" dot_config/mise/config.toml.tmpl | grep -c '^idiomatic_version_file_enable_tools = \["node", "python", "ruby"\]$')"
    check "$host mise config keeps set_gobin = false" 1 "$(render "$host" dot_config/mise/config.toml.tmpl | grep -c '^set_gobin = false$')"
done

# tmux and Herdr are one shared config everywhere, Omarchy included. Herdr keeps Omarchy's chrome only there.
for host in $hosts; do
    check "$host manages tmux.conf" yes "$(manages "$host" .config/tmux/tmux.conf)"
    check "$host manages herdr config" yes "$(manages "$host" .config/herdr/config.toml)"
    check "$host does not manage ~/.tmux.conf" no "$(manages "$host" .tmux.conf)"
done
render omarchy dot_config/herdr/config.toml.tmpl > "$work/omarchy.herdr"
render darwin dot_config/herdr/config.toml.tmpl > "$work/darwin.herdr"
for line in 'window_title = "{hostname}: {workspace}"' 'panel_bg = "reset"' 'surface_dim = "black"' 'prefix = ["ctrl+b", "ctrl+space"]'; do
    check "omarchy herdr has $line" 1 "$(grep -cxF -- "$line" "$work/omarchy.herdr")"
done
check "darwin herdr has no Omarchy chrome" 0 "$(grep -cE 'window_title|panel_bg|^\[theme' "$work/darwin.herdr")"
# Omarchy's [ui] holds exactly its stock [ui] settings (order, comments and blank lines aside), except confirm_close:
# every host asks before closing (stock false).
check "omarchy herdr [ui] is Omarchy's stock [ui]" "" "$(diff <(sed -n '/^\[ui\]/,$p' docs/omarchy-stock/herdr.toml | grep -vE '^(#|$|confirm_close|tab_bar_right)' | sort) <(sed -n '/^\[ui\]/,$p' "$work/omarchy.herdr" | grep -vE '^(#|$|confirm_close|tab_bar_right)' | sort))"
for host in darwin omarchy; do
    check "$host herdr asks before every close" 1 "$(grep -cx 'confirm_close = true' "$work/$host.herdr")"
done
check "darwin herdr keeps gaps" 1 "$(grep -cxF 'pane_gaps = true' "$work/darwin.herdr")"
for host in darwin omarchy; do
    check "$host herdr takes Ctrl-b and Ctrl-Space as prefixes, like tmux" 1 "$(grep -cxF 'prefix = ["ctrl+b", "ctrl+space"]' "$work/$host.herdr")"
    check "$host herdr has tmux's ( ) for previous/next workspace and f for find" "1 1 1" \
        "$(grep -c '^previous_workspace = \["prefix+(",' "$work/$host.herdr") $(grep -c '^next_workspace = \["prefix+)",' "$work/$host.herdr") $(grep -c '^goto = .*"prefix+f"' "$work/$host.herdr")"
done
check "requirement check reports Claude Code's copy on select when off, read-only" 1 "$(render omarchy run_after_99_assert_requirements.sh.tmpl | grep -c "jq -e '.copyOnSelect == false'")"
check "requirement check never writes ~/.claude.json" 0 "$(render omarchy run_after_99_assert_requirements.sh.tmpl | grep -cE '>>? *"?\$HOME/\.claude\.json')"
check "requirement check names a stale Herdr server" 1 "$(render omarchy run_after_99_assert_requirements.sh.tmpl | grep -c 'server_binary_stale')"
# tmux's layout keys after the prefix run herdr-layout: Space, Alt+1..7, Ctrl+o, Alt+o.
for host in darwin omarchy; do
    check "$host herdr: tmux's layout and rotate keys run herdr-layout" \
        "next even-horizontal even-vertical main-horizontal main-vertical tiled main-horizontal-mirrored main-vertical-mirrored rotate-up rotate-down" \
        "$(for k in space alt+1 alt+2 alt+3 alt+4 alt+5 alt+6 alt+7 ctrl+o alt+o; do grep -A3 -xF "key = \"prefix+$k\"" "$work/$host.herdr" | sed -n 's|^command = .*/\.local/bin/herdr-layout" \([a-z-]*\) .*|\1|p'; done | xargs)"
done
# Herdr has no equalize: prefix Shift+e runs herdr-equalize (tmux's E, Ghostty's equalize_splits), on every host.
for host in darwin omarchy; do
    check "$host herdr: prefix Shift+e runs herdr-equalize" 1 \
        "$(grep -A3 -xF 'key = "prefix+shift+e"' "$work/$host.herdr" | grep -c '^command = .*/\.local/bin/herdr-equalize')"
done
# tmux's join-pane: prefix Shift+j picks another tab and moves the pane there (tmux J, Herdr through herdr-join).
for host in darwin omarchy; do
    check "$host herdr: prefix Shift+j opens herdr-join in a popup" "type = \"popup\" 1" \
        "$(grep -A3 -xF 'key = "prefix+shift+j"' "$work/$host.herdr" | grep '^type') $(grep -A3 -xF 'key = "prefix+shift+j"' "$work/$host.herdr" | grep -c '^command = .*/\.local/bin/herdr-join" "$HERDR_ACTIVE_PANE_ID"')"
done
check "tmux: prefix J picks a window and joins the pane to it, on the right" 1 \
    "$(grep -cxF 'bind -N "Move pane into another window" J choose-tree -Zw "join-pane -h -t '"'%%'"'"' dot_config/tmux/tmux.conf)"
# Pane navigation (cheatsheet "Moving Between Panes"): Ctrl+Alt+arrows go through Vim, Neovim and LunarVim windows and
# on into tmux or Herdr panes; Ctrl+h/j/k/l leave an editor at its edge. tmux and Herdr never take Ctrl+h/j/k/l.
check "tmux: Ctrl+Alt+arrows send the key to an editor, else select-pane" 4 \
    "$(grep -cE '^bind -N "Focus pane (left|right|up|down) \(through editor windows\)" -n C-M-(Left|Right|Up|Down) if-shell "\$is_editor" "send-keys C-M-(Left|Right|Up|Down)" "select-pane -[LRUD]"$' dot_config/tmux/tmux.conf)"
check "tmux: the editor check is hidden from panes and finds vim, nvim and lvim" 1 \
    "$(grep -c '^%hidden is_editor=.*l?n?vim?x?' dot_config/tmux/tmux.conf)"
check "tmux: Ctrl+h/j/k/l stay with the program in the pane" 0 "$(grep -cE '^bind .*-n C-[hjkl] ' dot_config/tmux/tmux.conf)"
for host in darwin omarchy; do
    check "$host herdr: Herdr's own pane focus is unbound (herdr-navigate wraps)" 4 \
        "$(grep -cE '^focus_pane_(left|down|up|right) = ""$' "$work/$host.herdr")"
    check "$host herdr: prefix h/j/k/l and arrows run herdr-navigate --panes-only" "left down up right" \
        "$(for d in left:h down:j up:k right:l; do grep -A3 -xF "key = [\"prefix+${d#*:}\", \"prefix+${d%%:*}\"]" "$work/$host.herdr" | sed -n 's|^command = .*/\.local/bin/herdr-navigate" \([a-z]*\) --panes-only "$HERDR_ACTIVE_PANE_ID"'"'"'$|\1|p'; done | xargs)"
    check "$host herdr: Ctrl+Alt+arrows run herdr-navigate, through editor windows" "left down up right" \
        "$(for d in left down up right; do grep -A3 -xF "key = \"ctrl+alt+$d\"" "$work/$host.herdr" | sed -n 's|^command = .*/\.local/bin/herdr-navigate" \([a-z]*\) "$HERDR_ACTIVE_PANE_ID"'"'"'$|\1|p'; done | xargs)"
    check "$host herdr: Ctrl+Alt+arrows are bound once" 4 "$(grep -cE '"ctrl\+alt\+(left|down|up|right)"' "$work/$host.herdr")"
done
for host in $hosts; do
    check "$host manages the shared pane navigation (Vim script, herdr-navigate)" "yes yes" \
        "$(manages "$host" .vim/plugin/pane-navigate.vim) $(manages "$host" .local/bin/herdr-navigate)"
done
check "Neovim maps pane navigation after LazyVim's keymaps" "1 1" \
    "$(grep -c 'pane-navigate.vim' dot_config/nvim/lua/plugins/shared.lua) $(grep -c 'pattern = "LazyVimKeymaps"' dot_config/nvim/lua/plugins/shared.lua)"
check "LunarVim maps pane navigation and drops its own Ctrl+h/j/k/l" "1 1" \
    "$(grep -c 'vim.fn.PaneNavigateMap()' dot_config/lvim/config.lua) $(grep -c 'lvim.keys.normal_mode\[key\] = nil' dot_config/lvim/config.lua)"
check "Vim: ~/.vimrc leaves Ctrl+h/j/k/l to the shared script" 0 "$(grep -cE '^nnoremap <C-[hjkl]>' dot_vimrc)"
# The editor side, where an editor is installed: two windows, a stub tmux on PATH that logs. Ctrl+l (PaneNavigate('l'))
# moves to the right window first, then at the edge asks tmux to select the pane to the right.
for ed in vim nvim; do
    command -v "$ed" > /dev/null 2>&1 || continue
    pn="$work/pane-nav-$ed"; mkdir -p "$pn/bin"
    printf '#!/bin/sh\necho "$*" >> "%s/calls"\n' "$pn" > "$pn/bin/tmux"; chmod +x "$pn/bin/tmux"; : > "$pn/calls"
    PATH="$pn/bin:$PATH" TMUX=/tmp/stub,1,0 TMUX_PANE=%7 HERDR_PANE_ID='' "$ed" -u NONE -N -i NONE -es \
        -c "source private_dot_vim/plugin/pane-navigate.vim" -c "vsplit" \
        -c "call writefile([winnr()], '$pn/win', 'a')" -c "call PaneNavigate('l')" -c "call writefile([winnr()], '$pn/win', 'a')" \
        -c "call PaneNavigate('l')" -c "call writefile([winnr()], '$pn/win', 'a')" -c "qa!" < /dev/null > /dev/null 2>&1
    check "$ed: pane navigation moves through windows, then hands over to tmux at the edge" "1 2 2 | select-pane -t %7 -R" \
        "$(xargs < "$pn/win") | $(cat "$pn/calls")"
done
if command -v jq > /dev/null 2>&1; then
    # herdr-navigate: a stub herdr with three panes in a row (p1 p2 p3). process-info reports name/argv0 from files,
    # edges and focus follow the row (Herdr stops at the edge), send-keys and focus are logged.
    nav="$work/herdr-nav"; mkdir -p "$nav"
    cat > "$nav/herdr" <<'STUB'
#!/usr/bin/env bash
d=$(dirname "$0"); row=(p1 p2 p3)
idx() { for i in 0 1 2; do [ "${row[$i]}" = "$1" ] && echo "$i"; done; }
case "$1 $2" in
    "pane process-info") printf '{"result":{"process_info":{"foreground_processes":[{"name":"%s","argv":["%s"]}]}}}\n' "$(cat "$d/name")" "$(cat "$d/argv0")" ;;
    "pane edges") i=$(idx "$4"); l=false; r=false; [ "$i" = 0 ] && l=true; [ "$i" = 2 ] && r=true
        printf '{"result":{"edges":{"left":%s,"right":%s,"up":true,"down":true}}}\n' "$l" "$r" ;;
    "pane focus") i=$(idx "$4")
        case "$6" in left) [ "$i" -gt 0 ] && i=$((i - 1)) ;; right) [ "$i" -lt 2 ] && i=$((i + 1)) ;; esac
        echo "focus $4 $6" >> "$d/calls"; printf '{"result":{"focus":{"focused_pane_id":"%s"}}}\n' "${row[$i]}" ;;
    "pane send-keys") shift 2; echo "send-keys $*" >> "$d/calls"; echo '{}' ;;
    *) exit 2 ;;
esac
STUB
    chmod +x "$nav/herdr"
    nav_run() { # nav_run NAME ARGV0 ARGS...: the calls, separated by |, then the exit code
        echo "$1" > "$nav/name"; echo "$2" > "$nav/argv0"; shift 2; : > "$nav/calls"
        HERDR_BIN_PATH="$nav/herdr" bash dot_local/bin/executable_herdr-navigate "$@" 2> /dev/null; local rc=$?
        echo "$(paste -sd'|' - < "$nav/calls") exit $rc"
    }
    check "herdr-navigate: a shell pane moves the focus" "focus p2 left exit 0" "$(nav_run zsh zsh left p2)"
    check "herdr-navigate: Neovim gets the key" "send-keys p2 ctrl+alt+right exit 0" "$(nav_run nvim nvim right p2)"
    check "herdr-navigate: LunarVim (nvim run as lvim) gets the key" "send-keys p2 ctrl+alt+up exit 0" "$(nav_run nvim lvim up p2)"
    check "herdr-navigate: Vim found by its path gets the key" "send-keys p2 ctrl+alt+down exit 0" "$(nav_run vim /opt/homebrew/bin/vim down p2)"
    check "herdr-navigate: a name that only contains vim is not an editor" "focus p2 left exit 0" "$(nav_run nvimpager nvimpager left p2)"
    check "herdr-navigate: --panes-only moves even from an editor" "focus p2 right exit 0" "$(nav_run nvim nvim right --panes-only p2)"
    check "herdr-navigate: left at the left edge wraps to the far pane" "focus p1 right|focus p2 right exit 0" "$(nav_run zsh zsh left p1)"
    check "herdr-navigate: right at the right edge wraps to the first pane" "focus p3 left|focus p2 left exit 0" "$(nav_run zsh zsh right p3)"
    check "herdr-navigate: a bad direction is refused" " exit 2" "$(nav_run zsh zsh sideways p2)"
fi
if command -v jq > /dev/null 2>&1; then
    # A stub herdr: `pane layout` prints layout.<n>.json, `pane resize` logs its arguments and, unless the state dir
    # has a file named stuck, moves on to the next layout.
    eq="$work/herdr-eq"; mkdir -p "$eq"
    cat > "$eq/herdr" <<'STUB'
#!/usr/bin/env bash
d=$(dirname "$0"); n=$(cat "$d/n")
case "$1 $2" in
    "pane layout") printf '{"result":{"layout":%s}}\n' "$(cat "$d/layout.$n.json")" ;;
    "pane resize") shift 2; echo "$*" >> "$d/calls"; [ -e "$d/stuck" ] || echo $((n + 1)) > "$d/n"; echo '{}' ;;
    *) exit 2 ;;
esac
STUB
    chmod +x "$eq/herdr"
    eq_run() { echo 0 > "$eq/n"; : > "$eq/calls"; HERDR_BIN_PATH="$eq/herdr" bash dot_local/bin/executable_herdr-equalize p1 2> "$eq/err"; echo "exit $?"; }
    pane() { printf '{"pane_id":"%s","rect":{"x":%s,"y":0,"width":%s,"height":40}}' "$@"; }
    # Three columns at 60/30/30 (two nested right splits at 0.5): the root split is fixed through p1, by -1/6.
    printf '{"panes":[%s,%s,%s],"splits":[{"id":"split_0_root","direction":"right","ratio":0.5,"rect":{"x":0,"y":0,"width":120,"height":40}},{"id":"split_1_1","direction":"right","ratio":0.5,"rect":{"x":60,"y":0,"width":60,"height":40}}]}' \
        "$(pane p1 0 60)" "$(pane p2 60 30)" "$(pane p3 90 30)" > "$eq/layout.0.json"
    printf '{"panes":[%s,%s,%s],"splits":[{"id":"split_0_root","direction":"right","ratio":0.33333334,"rect":{"x":0,"y":0,"width":120,"height":40}},{"id":"split_1_1","direction":"right","ratio":0.5,"rect":{"x":40,"y":0,"width":80,"height":40}}]}' \
        "$(pane p1 0 40)" "$(pane p2 40 40)" "$(pane p3 80 40)" > "$eq/layout.1.json"
    rm -f "$eq/stuck"
    check "herdr-equalize: evens three columns with one resize" "exit 0" "$(eq_run)"
    check "herdr-equalize: shrinks the root split through the pane after it, by a sixth" "1 --pane p2 --direction left --amount 0.1666" \
        "$(wc -l < "$eq/calls" | tr -d ' ') $(cut -c1-42 "$eq/calls")"
    touch "$eq/stuck"
    check "herdr-equalize: a split that will not move fails, no loop" "exit 1 1 1" \
        "$(eq_run) $(wc -l < "$eq/calls" | tr -d ' ') $(grep -c 'stayed at' "$eq/err")"
    rm -f "$eq/stuck"
    # A|(B|C) at 1/3 and 0.6: the inner split must shrink. Herdr moves the split at the named edge of the pane, so the
    # pane after the boundary (p3) moves left; p2 moving left would move the root split instead.
    printf '{"panes":[%s,%s,%s],"splits":[{"id":"split_0_root","direction":"right","ratio":0.33333334,"rect":{"x":0,"y":0,"width":120,"height":40}},{"id":"split_1_1","direction":"right","ratio":0.6,"rect":{"x":40,"y":0,"width":80,"height":40}}]}' \
        "$(pane p1 0 40)" "$(pane p2 40 48)" "$(pane p3 88 32)" > "$eq/layout.0.json"
    check "herdr-equalize: a shrinking inner split moves through the pane after it" "exit 0 --pane p3 --direction left" \
        "$(eq_run) $(cut -c1-26 "$eq/calls")"
    # Herdr moves a ratio at most 0.5 per call: 0.9 to 1/3 goes in steps, and stops when the ratio arrives.
    printf '{"panes":[%s,%s,%s],"splits":[{"id":"split_0_root","direction":"right","ratio":0.9,"rect":{"x":0,"y":0,"width":120,"height":40}},{"id":"split_1_1","direction":"right","ratio":0.5,"rect":{"x":108,"y":0,"width":12,"height":40}}]}' \
        "$(pane p1 0 108)" "$(pane p2 108 6)" "$(pane p3 114 6)" > "$eq/layout.0.json"
    printf '{"panes":[%s,%s,%s],"splits":[{"id":"split_0_root","direction":"right","ratio":0.45,"rect":{"x":0,"y":0,"width":120,"height":40}},{"id":"split_1_1","direction":"right","ratio":0.5,"rect":{"x":54,"y":0,"width":66,"height":40}}]}' \
        "$(pane p1 0 54)" "$(pane p2 54 33)" "$(pane p3 87 33)" > "$eq/layout.1.json"
    printf '{"panes":[%s,%s,%s],"splits":[{"id":"split_0_root","direction":"right","ratio":0.33333334,"rect":{"x":0,"y":0,"width":120,"height":40}},{"id":"split_1_1","direction":"right","ratio":0.5,"rect":{"x":40,"y":0,"width":80,"height":40}}]}' \
        "$(pane p1 0 40)" "$(pane p2 40 40)" "$(pane p3 80 40)" > "$eq/layout.2.json"
    check "herdr-equalize: a big change goes in steps of at most 0.45" "exit 0 2 0.45" \
        "$(eq_run) $(wc -l < "$eq/calls" | tr -d ' ') $(head -1 "$eq/calls" | awk '{print $NF}')"
    rm -f "$eq/stuck"
    printf '{"panes":[%s],"splits":[]}' "$(pane p1 0 120)" > "$eq/layout.0.json"
    check "herdr-equalize: one pane, nothing to do" "exit 0 0" "$(eq_run) $(wc -l < "$eq/calls" | tr -d ' ')"
    # herdr-layout: tmux's preset layouts, next-layout and rotate-window. The stub serves layout.json, logs the rest, and
    # answers a move with the moved pane's id and, for --new-tab, the temporary tab w1:t9.
    lay="$work/herdr-lay"; mkdir -p "$lay"
    cat > "$lay/herdr" <<'STUB'
#!/usr/bin/env bash
d=$(dirname "$0")
[ "$1" = pane ] || exit 2
shift
case "$1" in
    layout) printf '{"result":{"layout":%s}}\n' "$(cat "$d/layout.json")" ;;
    move) echo "$*" >> "$d/calls"; [ -e "$d/fail-move" ] && [ "$(wc -l < "$d/calls")" -ge "$(cat "$d/fail-move")" ] && exit 1
          printf '{"result":{"move_result":{"pane":{"pane_id":"%s"},"created_tab":{"tab_id":"w1:t9"}}}}\n' "$2" ;;
    swap | zoom) echo "$*" >> "$d/calls"; echo '{}' ;;
    *) exit 2 ;;
esac
STUB
    chmod +x "$lay/herdr"
    lay_set() { # lay_set WIDTH FOCUSED ZOOMED PANE...
        local w=$1 f=$2 z=$3; shift 3
        jq -nc --argjson w "$w" --arg f "$f" --argjson z "$z" '$ARGS.positional as $p
            | {tab_id: "w1:t1", focused_pane_id: $f, zoomed: $z, area: {x: 0, y: 0, width: $w, height: 48},
               panes: [$p[] | {pane_id: ., rect: {x: 0, y: 0, width: 1, height: 1}}], splits: []}' --args "$@" > "$lay/layout.json"
    }
    lay_run() { : > "$lay/calls"; HERDR_BIN_PATH="$lay/herdr" XDG_STATE_HOME="$lay/state" bash dot_local/bin/executable_herdr-layout "$@" p1 2> "$lay/err"; echo "exit $?"; }
    lay_calls() { paste -sd'|' "$lay/calls"; }
    rm -rf "$lay/state" "$lay/fail-move"
    lay_set 160 p1 false p1 p2 p3
    # Herdr focuses a swap's source pane; tmux keeps focus on the place, so the pane rotated into it gets focus: a pair
    # of swaps with that pane as source puts the panes back and focuses it.
    check "herdr-layout rotate-up: each pane one place back, the first goes last, focus stays on the place (tmux C-o)" \
        "exit 0 swap --source-pane p1 --target-pane p2|swap --source-pane p1 --target-pane p3|swap --source-pane p2 --target-pane p3|swap --source-pane p2 --target-pane p3" "$(lay_run rotate-up) $(lay_calls)"
    rm -rf "$lay/state"; lay_set 160 p2 false p1 p2 p3
    check "herdr-layout rotate-up: focus goes to the pane rotated into the focused place" \
        "swap --source-pane p3 --target-pane p2|swap --source-pane p3 --target-pane p2" "$(lay_run rotate-up >/dev/null; sed -n '3,4p' "$lay/calls" | paste -sd'|' -)"
    lay_set 160 p1 false p1 p2 p3
    rm -rf "$lay/state"
    check "herdr-layout rotate-down: the last pane comes first, already focused (tmux M-o)" \
        "exit 0 swap --source-pane p3 --target-pane p2|swap --source-pane p3 --target-pane p1" "$(lay_run rotate-down) $(lay_calls)"
    rm -rf "$lay/state"
    check "herdr-layout even-horizontal: out to a temporary tab, back side by side, equal" \
        "exit 0 move p2 --new-tab --no-focus|move p3 --tab w1:t9 --split right --target-pane p2 --no-focus|move p2 --tab w1:t1 --split right --target-pane p1 --ratio 0.3333 --no-focus|move p3 --tab w1:t1 --split right --target-pane p2 --ratio 0.5000 --no-focus" \
        "$(lay_run even-horizontal) $(lay_calls)"
    check "herdr-layout remembers the preset for next" "even-horizontal" "$(cat "$lay/state/herdr-layout/default_w1_t1.layout")"
    check "herdr-layout next: the preset after the last one (even-vertical stacks)" "exit 0 2 even-vertical" \
        "$(lay_run next) $(grep -c -- '--split down' "$lay/calls") $(cat "$lay/state/herdr-layout/default_w1_t1.layout")"
    lay_set 160 p3 false p1 p2 p3 p4
    check "herdr-layout main-vertical: main 80 of 160 columns, the rest stacked, focus kept" \
        "exit 0 move p2 --tab w1:t1 --split right --target-pane p1 --ratio 0.5000 --no-focus|move p3 --tab w1:t1 --split down --target-pane p2 --ratio 0.3333 --focus|move p4 --tab w1:t1 --split down --target-pane p3 --ratio 0.5000 --no-focus" \
        "$(lay_run main-vertical) $(sed -n '4,$p' "$lay/calls" | paste -sd'|' -)"
    lay_set 200 p1 false p1 p2 p3
    check "herdr-layout main-vertical-mirrored: the rest on the left, main (80 of 200) on the right" \
        "exit 0 move p3 --new-tab --no-focus|move p1 --tab w1:t9 --split right --target-pane p3 --no-focus|move p1 --tab w1:t1 --split right --target-pane p2 --ratio 0.6000 --focus|move p3 --tab w1:t1 --split down --target-pane p2 --ratio 0.5000 --no-focus" \
        "$(lay_run main-vertical-mirrored) $(lay_calls)"
    lay_set 160 p1 false p1 p2 p3 p4 p5
    check "herdr-layout tiled: 5 panes in rows of 2, 2 and 1, as tmux 3.8" \
        "exit 0 move p3 --tab w1:t1 --split down --target-pane p1 --ratio 0.3333 --no-focus|move p5 --tab w1:t1 --split down --target-pane p3 --ratio 0.5000 --no-focus|move p2 --tab w1:t1 --split right --target-pane p1 --ratio 0.5000 --no-focus|move p4 --tab w1:t1 --split right --target-pane p3 --ratio 0.5000 --no-focus" \
        "$(lay_run tiled) $(sed -n '5,$p' "$lay/calls" | paste -sd'|' -)"
    check "herdr-layout next after tiled wraps to even-horizontal" "exit 0 even-horizontal" "$(lay_run next) $(cat "$lay/state/herdr-layout/default_w1_t1.layout")"
    rm -rf "$lay/state"; lay_set 160 p1 false p1 p2
    check "herdr-layout tiled: 2 panes stacked, as tmux" "move p2 --tab w1:t1 --split down --target-pane p1 --ratio 0.5000 --no-focus" "$(lay_run tiled >/dev/null; sed -n 2p "$lay/calls")"
    lay_set 160 p1 false p1 p2 p3
    check "herdr-layout: each Herdr session keeps its own state" "exit 0 even-vertical tiled" \
        "$( (export HERDR_SESSION=s2; lay_run even-vertical) ) $(cat "$lay/state/herdr-layout/s2_w1_t1.layout") $(cat "$lay/state/herdr-layout/default_w1_t1.layout")"
    rm -rf "$lay/state"
    lay_set 160 p2 true p1 p2 p3
    check "herdr-layout unzooms first, as tmux does" "zoom --pane p2 --off" "$(lay_run rotate-up >/dev/null; head -1 "$lay/calls")"
    # tmux's pane numbers do not change with a layout, only with a rotation: herdr-layout keeps the order per tab.
    rm -rf "$lay/state"; lay_set 160 p1 false p1 p2 p3
    check "herdr-layout keeps the pane order it used" "p1 p2 p3" "$(lay_run main-horizontal-mirrored >/dev/null; cat "$lay/state/herdr-layout/default_w1_t1.order")"
    lay_set 160 p1 false p2 p3 p1
    echo "p2 p3 p1" > "$lay/state/herdr-layout/default_w1_t1.tree" # the split tree that layout left (the stub cannot)
    check "herdr-layout: after a mirrored layout the main pane is still the first one (tmux numbering)" \
        "exit 0 move p2 --tab w1:t1 --split right --target-pane p1 --ratio 0.5000 --no-focus" "$(lay_run main-vertical) $(sed -n 3p "$lay/calls")"
    check "herdr-layout rotate-up rotates the kept order, so the next pane becomes main" \
        "swap --source-pane p1 --target-pane p2|swap --source-pane p1 --target-pane p3|swap --source-pane p2 --target-pane p3|swap --source-pane p2 --target-pane p3 p2 p3 p1" "$(lay_run rotate-up >/dev/null; lay_calls) $(cat "$lay/state/herdr-layout/default_w1_t1.order")"
    lay_set 160 p1 false p4 p2 p3 p1
    check "herdr-layout: a new pane joins the order at the end" "p2 p3 p1 p4" "$(lay_run tiled >/dev/null; cat "$lay/state/herdr-layout/default_w1_t1.order")"
    rm -rf "$lay/state"
    lay_set 160 p1 false p1
    check "herdr-layout: one pane, nothing to do" "exit 0 0" "$(lay_run tiled) $(wc -l < "$lay/calls" | tr -d ' ')"
    lay_set 160 p1 false p1 p2 p3
    echo 3 > "$lay/fail-move"
    check "herdr-layout: a failed move names the tab still holding panes" "exit 1 1" "$(lay_run even-vertical) $(grep -c 'w1:t9' "$lay/err")"
    rm -f "$lay/fail-move"
    check "herdr-layout: an unknown layout is refused" "exit 2" "$(lay_run sideways)"
    check "herdr-layout: no action prints the usage" "exit 2 1" "$(lay_run '') $(grep -c '^usage: herdr-layout' "$lay/err")"
    # Herdr's own swaps (prefix { } H L) change which pane sits in each place; like tmux's swap-pane, they change the
    # pane numbers, so the main pane is whichever now sits in the first one's place.
    rm -rf "$lay/state"; mkdir -p "$lay/state/herdr-layout"
    echo "p1 p2 p3" > "$lay/state/herdr-layout/default_w1_t1.order"; echo "p1 p2 p3" > "$lay/state/herdr-layout/default_w1_t1.tree"
    lay_set 160 p1 false p2 p1 p3
    check "herdr-layout: after Herdr swapped p1 and p2, p2 is the main pane" \
        "exit 0 move p1 --tab w1:t1 --split right --target-pane p2 --ratio 0.5000 --focus" "$(lay_run main-vertical) $(sed -n 3p "$lay/calls")"
    rm -rf "$lay/state"; mkdir -p "$lay/state/herdr-layout/default_w1_t1.lock"
    sleep 30 & live=$!
    echo "$live" > "$lay/state/herdr-layout/default_w1_t1.lock/pid"
    check "herdr-layout: a second run at once is refused" "exit 1 1" "$(lay_run tiled) $(grep -c 'already running' "$lay/err")"
    kill "$live" 2> /dev/null; wait "$live" 2> /dev/null
    check "herdr-layout: a lock left by a run that died is taken over" "exit 0 0" "$(lay_run tiled) $(find "$lay/state/herdr-layout" -maxdepth 1 -name default_w1_t1.lock 2> /dev/null | wc -l | tr -d ' ')"
    # herdr-join: tmux's join-pane. The stub serves the pane's layout (tab w1:t1), tabs.json and workspaces.json, logs
    # a move and answers it with move.json. Not a terminal here, so the script reads a number from stdin.
    join="$work/herdr-join"; mkdir -p "$join"
    cat > "$join/herdr" <<'STUB'
#!/usr/bin/env bash
d=$(dirname "$0")
case "$1 $2" in
    "pane layout") if [ -e "$d/layout.$4.json" ]; then cat "$d/layout.$4.json"
                   else echo '{"result":{"layout":{"tab_id":"w1:t1","focused_pane_id":"p1","zoomed":false}}}'; fi ;;
    "pane list") echo '{"result":{"panes":[{"pane_id":"p1","tab_id":"w1:t1"},{"pane_id":"q1","tab_id":"w2:t1"},{"pane_id":"q2","tab_id":"w2:t1"}]}}' ;;
    "pane zoom") shift; echo "$*" >> "$d/calls"; echo '{}' ;;
    "tab list") printf '{"result":{"tabs":%s}}\n' "$(cat "$d/tabs.json")" ;;
    "workspace list") echo '{"result":{"workspaces":[{"workspace_id":"w1","label":"chezmoi"},{"workspace_id":"w2","label":"other"}]}}' ;;
    "pane move") shift; echo "$*" >> "$d/calls"; cat "$d/move.json" ;;
    *) exit 2 ;;
esac
STUB
    chmod +x "$join/herdr"
    join_tabs() { # join_tabs TAB_ID:LABEL:PANES...
        local t
        for t in "$@"; do
            jq -nc --arg t "$(cut -d: -f1,2 <<< "$t")" --arg l "$(cut -d: -f3 <<< "$t")" --argjson n "${t##*:}" \
                '{tab_id: $t, workspace_id: ($t | split(":")[0]), number: ($t | split(":t")[1] | tonumber), label: $l, pane_count: $n}'
        done | jq -sc . > "$join/tabs.json"
    }
    # ${2-p1} unquoted on purpose: join_run X '' must pass no argument at all, not an empty one.
    # shellcheck disable=SC2086
    join_run() { : > "$join/calls"; printf '%s\n' "$1" | HERDR_BIN_PATH="$join/herdr" bash dot_local/bin/executable_herdr-join ${2-p1} 2> "$join/err"; echo "exit $?"; }
    join_calls() { paste -sd'|' "$join/calls"; }
    echo '{"result":{"move_result":{"changed":true}}}' > "$join/move.json"
    join_tabs w1:t1:1:2 w1:t2:2:1 w2:t1:logs:3
    check "herdr-join lists every other tab, in every workspace, numbered" \
        "1) chezmoi  2  (1 pane)|2) other  1: logs  (3 panes)" "$(join_run '' > /dev/null; grep -E '^[0-9]+\) ' "$join/err" | paste -sd'|' -)"
    check "herdr-join moves the pane right of the picked tab's focused pane, focus following (tmux join-pane -h)" \
        "exit 0 move p1 --tab w2:t1 --split right --focus" "$(join_run 2) $(join_calls)"
    check "herdr-join: an empty choice cancels" "exit 0 " "$(join_run '') $(join_calls)"
    # Herdr refuses a move into or out of a zoomed tab (reason zoomed_tab); tmux's join-pane unzooms. Unzoom through the
    # tab's focused pane, so focus stays where it was.
    echo '{"result":{"layout":{"tab_id":"w2:t1","focused_pane_id":"q2","zoomed":true}}}' > "$join/layout.q1.json"
    check "herdr-join unzooms the picked tab through its focused pane first" \
        "exit 0 zoom --pane q2 --off|move p1 --tab w2:t1 --split right --focus" "$(join_run 2) $(join_calls)"
    rm "$join/layout.q1.json"
    echo '{"result":{"layout":{"tab_id":"w1:t1","focused_pane_id":"p1","zoomed":true}}}' > "$join/layout.p1.json"
    check "herdr-join unzooms the pane's own tab first" "exit 0 zoom --pane p1 --off|move p1 --tab w2:t1 --split right --focus" \
        "$(join_run 2) $(join_calls)"
    check "herdr-join: a cancel leaves the zoom alone" "exit 0 " "$(join_run '') $(join_calls)"
    rm "$join/layout.p1.json"
    check "herdr-join: a number not on the list is refused" "exit 1 " "$(join_run 9) $(join_calls)"
    check "herdr-join: a choice that is not a number is refused" "exit 1 " "$(join_run x) $(join_calls)"
    echo '{"error":{"code":"tab_not_found","message":"tab w1:t2 not found"}}' > "$join/move.json"
    check "herdr-join shows Herdr's refusal" "exit 1 1" "$(join_run 1) $(grep -c 'tab w1:t2 not found' "$join/err")"
    echo 'oops' > "$join/move.json"
    check "herdr-join: an answer that is not JSON fails" "exit 1" "$(join_run 1)"
    echo '{"result":{"move_result":{"changed":false,"reason":"same_tab"}}}' > "$join/move.json"
    check "herdr-join: a move Herdr did not make fails" "exit 1 1" "$(join_run 1) $(grep -c 'same_tab' "$join/err")"
    join_tabs w1:t1:1:2
    check "herdr-join: no other tab, no move" "exit 1 1 " "$(join_run 1) $(grep -c 'no other tab' "$join/err") $(join_calls)"
    check "herdr-join: no pane id" "exit 1" "$(HERDR_ACTIVE_PANE_ID='' HERDR_PANE_ID='' join_run 1 '')"
fi
check "requirement check wants Herdr 0.9.2 or later (multiple prefixes)" 1 "$(render darwin run_after_99_assert_requirements.sh.tmpl | grep -c 'version_ge "$herdr_version" 0.9.2')"
# The stock-drift report runs on Omarchy only and never fails.
drift=run_after_95_omarchy_stock_drift.sh.tmpl
for host in $hosts; do
    expected=0
    [[ "$host" == omarchy ]] && expected=1
    check "$host stock-drift report present" "$expected" "$(render "$host" "$drift" | grep -c '^check_stock "tmux config"')"
done
check "omarchy stock-drift report is valid bash" "" "$(render omarchy "$drift" | bash -n 2>&1)"

# git's editor: VS Code on macOS; none on Omarchy, so git follows $EDITOR (Omarchy's launcher); nvim elsewhere.
check "darwin ~/.gitconfig editor" "editor = code --wait" "$(render darwin dot_gitconfig.tmpl | grep -E '^\s*editor' | xargs)"
check "omarchy ~/.gitconfig sets no editor" 0 "$(render omarchy dot_gitconfig.tmpl | grep -c 'editor =')"
check "ubuntu ~/.gitconfig editor" "editor = nvim" "$(render ubuntu dot_gitconfig.tmpl | grep -E '^\s*editor' | xargs)"

# zsh on Omarchy: interactive shells load Omarchy's defaults first (the omarchy-zsh package's options, then Omarchy's
# own envs, aliases and helpers), so everything after them, ~/.aliases included, still wins. Panes and nested shells
# follow zsh; Claude Code keeps bash. No other host gets any of it.
render omarchy dot_zshrc.tmpl > "$work/omarchy.zshrc"
check "omarchy ~/.zshrc loads omarchy-zsh options in interactive shells only" 1 \
    "$(grep -c '^if \[\[ -o interactive && -r /usr/share/omarchy-zsh/shell/zoptions ' "$work/omarchy.zshrc")"
check "omarchy ~/.zshrc loads Omarchy's aliases" 1 "$(grep -c 'source "$OMARCHY_PATH/default/bash/aliases"' "$work/omarchy.zshrc")"
check "omarchy ~/.zshrc runs ssh and the drive helpers in bash" 3 "$(grep -cE '^ +(ssh|iso2sd|format-drive)\(\) \{ _omarchy_bash ' "$work/omarchy.zshrc")"
# The machine's short name (~/.local/bin/host-label): from ~/dotfiles-local/host-labels (private), else the short
# hostname in lower case. Used by the zsh prompt over SSH, tmux's status bar and Herdr's tab bar.
mkdir -p "$work/hl/dotfiles-local"
printf '# hostname label\nSimars-MacBook-Work mbp-work\nsimars-works works\n' > "$work/hl/dotfiles-local/host-labels"
hl() { HOME="$1" sh dot_local/bin/executable_host-label ${2:+"$2"} 2>&1; }
check "host-label: from the private table, any case, comments skipped" "mbp-work|works" "$(hl "$work/hl" simars-macbook-work.local)|$(hl "$work/hl" simars-works)"
check "host-label: without the table, the short hostname in lower case" "simar-mbp" "$(hl "$work/none" Simar-MBP.local)"
check "host-label: with no argument it names this machine" "$(hostname | cut -d. -f1 | tr '[:upper:]' '[:lower:]')" "$(hl "$work/none")"
for host in darwin omarchy; do
    check "$host ~/.zshrc tags the prompt with the machine only over SSH" 1 \
        "$(render "$host" dot_zshrc.tmpl | grep -cF '[[ -n "${SSH_CONNECTION:-}" ]] && command -v host-label > /dev/null && RPROMPT="%F{magenta}[$(host-label)]%f"')"
    check "$host gets host-label" yes "$(manages "$host" .local/bin/host-label)"
    render "$host" dot_config/herdr/config.toml.tmpl > "$work/$host.herdr-hl"
    check "$host Herdr's tab bar shows the machine's short name" 1 \
        "$(grep -cxF 'tab_bar_right = [{ type = "zoom" }, { type = "command", command = "~/.local/bin/host-label", interval_seconds = 3600, timeout_seconds = 2 }]' "$work/$host.herdr-hl")"
done
check "tmux's status bar shows the machine's short name in magenta" 1 \
    "$(grep -cF '#[fg=magenta]#(~/.local/bin/host-label 2>/dev/null || hostname -s)' dot_config/tmux/tmux.conf)"
check "omarchy ~/.zshrc sets SHELL to zsh" 1 "$(grep -c '^ *export SHELL=/usr/bin/zsh$' "$work/omarchy.zshrc")"
check "omarchy ~/.zshrc keeps Claude Code on bash" 1 "$(grep -c '^ *export CLAUDE_CODE_SHELL=/usr/bin/bash$' "$work/omarchy.zshrc")"
omarchy_block=$(grep -n 'omarchy-zsh/shell/zoptions ' "$work/omarchy.zshrc" | head -1 | cut -d: -f1)
aliases_line=$(grep -n 'source "$HOME/.aliases"' "$work/omarchy.zshrc" | head -1 | cut -d: -f1)
check "omarchy ~/.zshrc loads Omarchy's defaults before ~/.aliases" yes "$([[ ${omarchy_block:-0} -gt 0 && ${omarchy_block:-0} -lt ${aliases_line:-0} ]] && echo yes || echo no)"
if command -v zsh > /dev/null 2>&1; then
    check "omarchy ~/.zshrc is valid zsh" "" "$(zsh -n "$work/omarchy.zshrc" 2>&1)"
fi
for host in darwin intel arch ubuntu debian; do
    check "$host ~/.zshrc has no Omarchy zsh block" 0 "$(render "$host" dot_zshrc.tmpl | grep -c 'omarchy')"
done

# zsh feels the same on every host: vi keys set explicitly (after Omarchy's emacs default), Up/Down search history by
# prefix in vi mode, history suggestions from the system package, and syntax highlighting last unless already loaded.
for host in $hosts; do
    render "$host" dot_zshrc.tmpl > "$work/$host.zshrc"
    check "$host ~/.zshrc sets vi keys" 1 "$(grep -c '^ *bindkey -v$' "$work/$host.zshrc")"
    check "$host ~/.zshrc searches history by prefix in vi mode" 1 \
        "$(grep -c 'bindkey -M "$_keymap" "$_key" history-search-backward' "$work/$host.zshrc")"
    check "$host ~/.zshrc finds packaged zsh-autosuggestions" 1 \
        "$(grep -c '^ */usr/share/zsh/plugins/zsh-autosuggestions/zsh-autosuggestions.zsh \\$' "$work/$host.zshrc")"
    check "$host ~/.zshrc loads syntax highlighting only once" 1 \
        "$(grep -c 'ZSH_HIGHLIGHT_VERSION:-}" ]]; then$' "$work/$host.zshrc")"
    keys=$(grep -n '^ *bindkey -v$' "$work/$host.zshrc" | head -1 | cut -d: -f1)
    fzf=$(grep -n 'fzf --zsh' "$work/$host.zshrc" | head -1 | cut -d: -f1)
    highlight=$(grep -n 'ZSH_HIGHLIGHT_VERSION:-}' "$work/$host.zshrc" | head -1 | cut -d: -f1)
    local_rc=$(grep -n 'source "$HOME/.zshrc.local"' "$work/$host.zshrc" | head -1 | cut -d: -f1)
    check "$host ~/.zshrc sets vi keys before fzf binds its keys" yes "$([[ ${keys:-0} -gt 0 && ${keys:-0} -lt ${fzf:-0} ]] && echo yes || echo no)"
    check "$host ~/.zshrc loads syntax highlighting after ~/.zshrc.local" yes "$([[ ${highlight:-0} -gt ${local_rc:-0} && ${local_rc:-0} -gt 0 ]] && echo yes || echo no)"
    if command -v zsh > /dev/null 2>&1; then
        check "$host ~/.zshrc is valid zsh" "" "$(zsh -n "$work/$host.zshrc" 2>&1)"
    fi
done
check "omarchy ~/.zshrc sets vi keys after Omarchy's emacs default" yes \
    "$([[ ${omarchy_block:-0} -gt 0 && ${omarchy_block:-0} -lt $(grep -n '^ *bindkey -v$' "$work/omarchy.zshrc" | cut -d: -f1) ]] && echo yes || echo no)"
check "darwin packages include the zsh plugins" 2 "$(grep -cE '^brew "zsh-(autosuggestions|syntax-highlighting)"$' <(render darwin run_onchange_before_00_install_packages.sh.tmpl))"
check "omarchy packages include zsh-autosuggestions" 1 "$(render omarchy run_onchange_before_00_install_packages.sh.tmpl | grep -c '"zsh-autosuggestions"')"
# Omarchy's helpers on hosts without Omarchy: generated from the snapshots, deployed and sourced everywhere but Omarchy,
# with what is not taken over removed, and Omarchy's Ctrl+Alt+F widget renamed so fzf's Ctrl-T one cannot replace it.
check "omarchy does not get shared-helpers.zsh" no "$(manages omarchy .config/zsh/shared-helpers.zsh)"
for host in darwin intel arch ubuntu; do
    check "$host gets shared-helpers.zsh" yes "$(manages "$host" .config/zsh/shared-helpers.zsh)"
    check "$host ~/.zshrc sources shared-helpers.zsh" 1 "$(grep -c 'source "$HOME/.config/zsh/shared-helpers.zsh"' "$work/$host.zshrc")"
done
render darwin dot_config/zsh/shared-helpers.zsh.tmpl > "$work/helpers.zsh"
check "shared helpers define tdl, hdl, fip, ga and sff" 5 "$(grep -cE '^(tdl|hdl|fip|ga|sff)\(\) \{' "$work/helpers.zsh")"
check "shared helpers drop open, zd, a, cd and r, keep compress" 2 "$(grep -cE '^(unalias a cd r|unfunction zd open) 2> /dev/null$' "$work/helpers.zsh")"
check "shared helpers define Omarchy's compress" 1 "$(grep -c '^compress() {' "$work/helpers.zsh")"
check "shared helpers run ssh through Omarchy's reconnect wrapper in bash" 1 "$(grep -c 'ssh() { bash -c .source "$1"; shift; ssh "$@". ssh-reconnect "$HOME/.config/zsh/ssh-reconnect.bash" "$@"; }' "$work/helpers.zsh")"
check "omarchy does not get ssh-reconnect.bash" no "$(manages omarchy .config/zsh/ssh-reconnect.bash)"
for host in darwin intel arch ubuntu; do
    check "$host gets ssh-reconnect.bash" yes "$(manages "$host" .config/zsh/ssh-reconnect.bash)"
done
check "ssh-reconnect.bash is Omarchy's function, valid bash" "1 " "$(render darwin dot_config/zsh/ssh-reconnect.bash.tmpl | grep -c '^ssh() {') $(render darwin dot_config/zsh/ssh-reconnect.bash.tmpl | bash -n 2>&1)"
check "omarchy stock-drift report covers ssh-reconnect" 1 "$(render omarchy run_after_95_omarchy_stock_drift.sh.tmpl | grep -c 'ssh-port-forwarding ssh-reconnect tmux')"
check "every host's ~/.aliases makes cd plain where Omarchy aliased it to zd" "" "$(bash -c 'alias cd=zd; source dot_aliases; alias cd 2>&1 | grep zd')"
check "tmux opens zsh in new panes" 1 "$(grep -c "^if-shell '\[ -x /usr/bin/zsh \]' 'set -g default-shell /usr/bin/zsh' 'if-shell \"\[ -x /bin/zsh \]\" \"set -g default-shell /bin/zsh\"'$" dot_config/tmux/tmux.conf)"
check "shared helpers rename the Ctrl+Alt+F widget" "0 1" "$(grep -c 'fzf-file-widget()' "$work/helpers.zsh") $(grep -c "^  bindkey '\^\[\^F' fzf-find-files-widget" "$work/helpers.zsh")"
check "shared helpers' sff prefers GNU find" 1 "$(grep -cF 'file=$(${commands[gfind]:-find} . -type f' "$work/helpers.zsh")"
if command -v zsh > /dev/null 2>&1; then
    check "shared helpers are valid zsh" "" "$(zsh -n "$work/helpers.zsh" 2>&1)"
fi
check "omarchy ~/.zshrc turns variable completion back on" 1 "$(grep -c 'unfunction _parameters 2> /dev/null && autoload -Uz _parameters' "$work/omarchy.zshrc")"
check "omarchy ~/.zshrc keeps Omarchy's Ctrl+Alt+F widget" 1 "$(grep -c 'functions\[fzf-find-files-widget\]=\$functions\[fzf-file-widget\]' "$work/omarchy.zshrc")"
check "omarchy stock-drift report covers the shell snapshots" 1 "$(render omarchy run_after_95_omarchy_stock_drift.sh.tmpl | grep -c '^check_stock "zsh options (fzf keys)"')"
check "omarchy stock-drift report covers the Neovim clipboard helper" 1 "$(render omarchy run_after_95_omarchy_stock_drift.sh.tmpl | grep -c '^check_stock "Neovim clipboard helper" /etc/skel/')"

# Terminal settings set by chezmoi: iTerm2's dynamic profile (left Option as Alt) on macOS; Wave's settings (copy on
# select, plus Option as Alt on macOS) on macOS and Omarchy; foot's selection-target=both on Omarchy. Modify scripts
# change only those settings in files the apps (or Omarchy) write themselves. Warp is left to its own settings sync.
iterm="Library/Application Support/iTerm2/DynamicProfiles/chezmoi-option-as-alt.json"
check "darwin manages the iTerm2 profile" yes "$(manages darwin "$iterm")"
for host in omarchy arch ubuntu; do check "$host leaves the iTerm2 profile alone" no "$(manages "$host" "$iterm")"; done
for host in darwin omarchy; do check "$host manages Wave's settings" yes "$(manages "$host" .config/waveterm/settings.json)"; done
for host in arch ubuntu; do check "$host leaves Wave's settings alone" no "$(manages "$host" .config/waveterm/settings.json)"; done
check "omarchy manages foot's settings" yes "$(manages omarchy .config/foot/foot.ini)"
for host in darwin arch ubuntu; do check "$host leaves foot's settings alone" no "$(manages "$host" .config/foot/foot.ini)"; done
for host in $hosts; do check "$host leaves Warp's settings alone" no "$(manages "$host" .warp/settings.toml)"; done
iterm_modify="private_Library/private_Application Support/iTerm2/DynamicProfiles/modify_chezmoi-option-as-alt.json"
check "iTerm2 profile: left Option Esc+, right Option from the shared look, rewritable, Claude triggers" "2 null true iTermEnterWorkgroupTrigger,iTermExitWorkgroupTrigger" \
    "$(printf '' | bash "$iterm_modify" | jq -r '.Profiles[0] | "\(."Option Key Sends") \(."Right Option Key Sends") \(.Rewritable) \(.Triggers | map(.action) | join(","))"')"
check "iTerm2 profile: keeps what iTerm2 wrote, adds no duplicate trigger" "x,iTermEnterWorkgroupTrigger,iTermExitWorkgroupTrigger" \
    "$(printf '{"Profiles": [{"Triggers": [{"action": "x"}, {"action": "iTermEnterWorkgroupTrigger"}], "Right Option Key Sends": 0}]}' | bash "$iterm_modify" | bash "$iterm_modify" | jq -r '.Profiles[0].Triggers | map(.action) | join(",")')"
# The shared look: a second dynamic profile chezmoi owns entirely (iTerm2 never rewrites it), the parent of the profile
# above, so every Mac gets the same font, colours, bell and scrollback, and the repo's trigger switch.
shared="Library/Application Support/iTerm2/DynamicProfiles/chezmoi-0-shared-look.json"
shared_tmpl="private_Library/private_Application Support/iTerm2/DynamicProfiles/chezmoi-0-shared-look.json.tmpl"
shared_look() { # shared_look repo|true|false: the shared look as a Mac renders it, with the repo's trigger switch or this value
    local data
    data="$(host_data darwin)"
    [[ "$1" == repo ]] || data="$(printf '%s' "$data" | jq -c ". + {iterm2_triggers_in_interactive_apps: $1}")"
    chezmoi --override-data "$data" execute-template < "$shared_tmpl"
}
check "darwin manages the shared iTerm2 look" yes "$(manages darwin "$shared")"
for host in omarchy arch ubuntu; do check "$host leaves the shared iTerm2 look alone" no "$(manages "$host" "$shared")"; done
check "shared look loads before the profile that inherits from it (iTerm2 loads files in name order)" "chezmoi-0-shared-look.json chezmoi-option-as-alt.json" \
    "$(grep 'iTerm2/DynamicProfiles/' "$work/darwin.managed" | sed 's#.*/##' | LC_ALL=C sort | xargs)"
check "shared look: identity and parent" "Shared Look (chezmoi)|chezmoi-shared-look|Default|false" \
    "$(shared_look repo | jq -r '.Profiles[0] | "\(.Name)|\(.Guid)|\(."Dynamic Profile Parent Name")|\(has("Rewritable"))"')"
check "shared look: JetBrains Mono Nerd Font Mono, no second font, no ligatures" "JetBrainsMonoNFM-Regular 12|JetBrainsMonoNFM-Regular 12|false|false|false" \
    "$(shared_look repo | jq -r '.Profiles[0] | "\(."Normal Font")|\(."Non Ascii Font")|\(."Use Non-ASCII Font")|\(."ASCII Ligatures")|\(."Non-ASCII Ligatures")"')"
check "shared look: silent, flashing bell and all 16 ANSI colours" "true|true|true" \
    "$(shared_look repo | jq -r '.Profiles[0] as $p | "\($p."Silence Bell")|\($p."Flashing Bell")|\([range(0;16) | "Ansi \(.) Color"] | all(. as $k | $p | has($k)))"')"
check "shared look: 10000 lines of scrollback" "10000|false" \
    "$(shared_look repo | jq -r '.Profiles[0] | "\(."Scrollback Lines")|\(."Unlimited Scrollback")"')"
check "shared look: one colour set, not separate light and dark ones (which would hide the Atom colours)" false \
    "$(shared_look repo | jq '.Profiles[0]."Use Separate Colors for Light and Dark Mode"')"
check "shared look: no per-Mac or left-Option keys" "" \
    "$(shared_look repo | jq -r '.Profiles[0] | keys[] | select(IN("Description","Default Bookmark","Shortcut","Tags","Working Directory","Option Key Sends"))')"
check "shared look: names no font that isn't installed (Hack)" 0 "$(shared_look repo | grep -c Hack)"
check "shared look: triggers off in full-screen apps by default" false "$(shared_look repo | jq '.Profiles[0]."Enable Triggers in Interactive Apps"')"
check "shared look: switch on writes true" true "$(shared_look true | jq '.Profiles[0]."Enable Triggers in Interactive Apps"')"
check "shared look: a quoted \"true\" still writes true" true "$(shared_look '"true"' | jq '.Profiles[0]."Enable Triggers in Interactive Apps"')"
check "shared look: any other switch value stops the render with a clear message, instead of invalid JSON" 1 \
    "$(shared_look '"yes"' 2>&1 | grep -c 'iterm2_triggers_in_interactive_apps must be true or false')"
check "iTerm2 profile: inherits from the shared look" "chezmoi-shared-look|false|false|false|2" \
    "$(printf '' | bash "$iterm_modify" | jq -r '.Profiles[0] | "\(."Dynamic Profile Parent GUID")|\(has("Dynamic Profile Parent Name"))|\(has("Right Option Key Sends"))|\(has("Enable Triggers in Interactive Apps"))|\(."Option Key Sends")"')"
check "iTerm2 profile: drops the old parent and a local trigger switch, keeps other local settings" "false|false|x" \
    "$(printf '{"Profiles": [{"Dynamic Profile Parent Name": "Default", "Enable Triggers in Interactive Apps": true, "Font": "x"}]}' | bash "$iterm_modify" | jq -r '.Profiles[0] | "\(has("Dynamic Profile Parent Name"))|\(has("Enable Triggers in Interactive Apps"))|\(.Font)"')"
check "iTerm2 profile: leaves a file that is not JSON alone" "not json" "$(printf 'not json' | bash "$iterm_modify")"
if command -v jq > /dev/null 2>&1; then
    wave() { render "$1" dot_config/waveterm/modify_settings.json.tmpl > "$work/wave.$1.sh"; printf '%s' "$2" | bash "$work/wave.$1.sh"; }
    check "Wave on macOS: copy on select, split buttons and Option as Alt, rest kept" '{"a":1,"term:copyonselect":true,"app:showsplitbuttons":true,"term:macoptionismeta":true}' "$(wave darwin '{"a": 1}' | jq -c .)"
    check "Wave on Omarchy: copy on select and split buttons" '{"a":1,"term:copyonselect":true,"app:showsplitbuttons":true}' "$(wave omarchy '{"a": 1}' | jq -c .)"
    check "Wave: leaves a file that is not JSON alone" "not json" "$(wave darwin 'not json')"
fi
foot() { printf '%b' "$1" | bash dot_config/foot/modify_foot.ini | paste -sd'|' -; }
check "foot: sets selection-target at the end of [main]" "[main]|font=x|selection-target=both|[colors]|bg=1" "$(foot '[main]\nfont=x\n[colors]\nbg=1\n')"
check "foot: replaces an existing selection-target" "[main]|selection-target=both|font=x" "$(foot '[main]\nselection-target=primary\nfont=x\n')"
check "foot: settings above the first header are [main]" "font=x|selection-target=both|[colors]|bg=1" "$(foot 'font=x\n[colors]\nbg=1\n')"
check "foot: second run changes nothing" "$(foot '[main]\nfont=x\n')" "$(printf '[main]\nfont=x\n' | bash dot_config/foot/modify_foot.ini | bash dot_config/foot/modify_foot.ini | paste -sd'|' -)"

# Copilot CLI copies what the mouse selects (copyOnSelect; its default is on only on macOS), on every host. Only that
# key is set; the rest of the file, which Copilot writes, is kept.
for host in $hosts; do check "$host manages Copilot CLI's settings" yes "$(manages "$host" .copilot/settings.json)"; done
# The JSON agents share .chezmoitemplates/modify-json.sh: the intents (vim keys, copy on select, mouse) arrive as the jq
# arguments $vim, $copy and $mouse. A `false` writes the agent's opposite value; it does not leave the key alone.
if command -v jq > /dev/null 2>&1; then
    render omarchy private_dot_copilot/modify_private_settings.json.tmpl > "$work/copilot.sh"
    render omarchy dot_claude/modify_private_settings.json.tmpl > "$work/claude.sh"
    render omarchy dot_cursor/modify_cli-config.json.tmpl > "$work/cursor.sh"
    render omarchy dot_gemini/antigravity-cli/modify_private_settings.json.tmpl > "$work/antigravity.sh"
    off='{"vim_keys":false,"copy_on_select":false,"mouse":false}'
    false_data="$(host_data omarchy | jq -c ".agent_usability = $off")"
    chezmoi --source . --override-data "$false_data" execute-template < private_dot_copilot/modify_private_settings.json.tmpl > "$work/copilot-false.sh"
    chezmoi --source . --override-data "$false_data" execute-template < dot_claude/modify_private_settings.json.tmpl > "$work/claude-false.sh"
    chezmoi --source . --override-data "$false_data" execute-template < dot_cursor/modify_cli-config.json.tmpl > "$work/cursor-false.sh"
    chezmoi --source . --override-data "$false_data" execute-template < dot_gemini/antigravity-cli/modify_private_settings.json.tmpl > "$work/antigravity-false.sh"
    jqc() { jq -cS . ; }
    check "Copilot: vim keys, copy on select and mouse, rest kept" '{"a":1,"copyOnSelect":true,"editorMode":"vim","mouse":true}' "$(printf '{"a": 1}' | bash "$work/copilot.sh" | jqc)"
    check "Copilot: turns the keys back on" '{"copyOnSelect":true,"editorMode":"vim","mouse":true}' "$(printf '{"copyOnSelect": false, "editorMode": "normal", "mouse": false}' | bash "$work/copilot.sh" | jqc)"
    check "Copilot: a missing file gets only the keys" '{"copyOnSelect":true,"editorMode":"vim","mouse":true}' "$(printf '' | bash "$work/copilot.sh" | jqc)"
    check "Copilot: key order (vim, copy, mouse)" '{"a":1,"editorMode":"vim","copyOnSelect":true,"mouse":true}' "$(printf '{"a": 1}' | bash "$work/copilot.sh" | jq -c .)"
    check "Copilot: second run changes nothing" "$(printf '{"a": 1}' | bash "$work/copilot.sh")" "$(printf '{"a": 1}' | bash "$work/copilot.sh" | bash "$work/copilot.sh")"
    check "Copilot: false intents write the opposite values" '{"editorMode":"normal","copyOnSelect":false,"mouse":false}' "$(printf '{}' | bash "$work/copilot-false.sh" | jq -c .)"
    check "Copilot: leaves a file that is not JSON alone" "not json" "$(printf 'not json' | bash "$work/copilot.sh")"
    check "Claude: keys set, the mouse switch-off removed, other env kept" '{"model":"x","env":{"K":"v"},"editorMode":"vim","tui":"fullscreen"}' "$(printf '{"model":"x","env":{"CLAUDE_CODE_DISABLE_MOUSE":"1","K":"v"}}' | bash "$work/claude.sh" | jq -c .)"
    check "Claude: no env key when there is nothing to put in it" '{"editorMode":"vim","tui":"fullscreen"}' "$(printf '{}' | bash "$work/claude.sh" | jq -c .)"
    check "Claude: an emptied env is dropped" '{"editorMode":"vim","tui":"fullscreen"}' "$(printf '{"env":{"CLAUDE_CODE_DISABLE_MOUSE":"1"}}' | bash "$work/claude.sh" | jq -c .)"
    check "Claude: a missing file gets only the keys" '{"editorMode":"vim","tui":"fullscreen"}' "$(printf '' | bash "$work/claude.sh" | jq -c .)"
    check "Claude: second run changes nothing" "$(printf '{"env":{"K":"v","CLAUDE_CODE_DISABLE_MOUSE":"1"}}' | bash "$work/claude.sh")" "$(printf '{"env":{"K":"v","CLAUDE_CODE_DISABLE_MOUSE":"1"}}' | bash "$work/claude.sh" | bash "$work/claude.sh")"
    check "Claude: false intents write the opposite values" '{"editorMode":"normal","tui":"fullscreen","env":{"CLAUDE_CODE_DISABLE_MOUSE":"1"}}' "$(printf '{}' | bash "$work/claude-false.sh" | jq -c .)"
    check "Claude: false then true removes the mouse switch-off again" '{"editorMode":"vim","tui":"fullscreen"}' "$(printf '{}' | bash "$work/claude-false.sh" | bash "$work/claude.sh" | jq -c .)"
    check "Claude: leaves a file that is not JSON alone" "not json" "$(printf 'not json' | bash "$work/claude.sh")"
    check "Claude: a copyOnSelect already in the file is kept as it is" "false" "$(printf '{"copyOnSelect": false}' | bash "$work/claude.sh" | jq -c .copyOnSelect)"
    # A failed read (a directory as stdin) must exit non-zero with nothing on stdout: that stdout would replace the file.
    for agent in copilot claude cursor antigravity; do
        out="$(bash "$work/$agent.sh" < "$work" 2> /dev/null)" && rc=0 || rc=$?
        check "$agent: a failed read exits non-zero" "yes" "$([[ $rc -ne 0 ]] && echo yes || echo no)"
        check "$agent: a failed read prints nothing on stdout" "0" "${#out}"
    done
    # Pass-through is byte for byte, trailing newline included ($(...) would strip it).
    for agent in copilot claude cursor antigravity; do
        check "$agent: a non-JSON file ending in a newline comes back byte for byte" "6e6f74206a736f6e0a" "$(printf 'not json\n' | bash "$work/$agent.sh" | od -An -tx1 | tr -d ' \n')"
    done
    check "Copilot: whitespace-only input gives the keys only" '{"editorMode":"vim","copyOnSelect":true,"mouse":true}' "$(printf '  \n' | bash "$work/copilot.sh" | jq -c .)"
    check "Claude: whitespace-only input gives the keys only" '{"editorMode":"vim","tui":"fullscreen"}' "$(printf '  \n' | bash "$work/claude.sh" | jq -c .)"
    # Cursor's agent has only vim keys (editor.vimMode); Antigravity has editorMode (vim, or the key removed) and copyOnSelect (removed when on, false when off).
    check "Cursor: vim keys on, rest kept" '{"editor":{"vimMode":true},"display":{"mode":"zen"}}' "$(printf '{"editor":{"vimMode":false},"display":{"mode":"zen"}}' | bash "$work/cursor.sh" | jq -c .)"
    check "Cursor: a missing file gets only the key" '{"editor":{"vimMode":true}}' "$(printf '' | bash "$work/cursor.sh" | jq -c .)"
    check "Cursor: whitespace-only input gives the key only" '{"editor":{"vimMode":true}}' "$(printf '  \n' | bash "$work/cursor.sh" | jq -c .)"
    check "Cursor: false intent writes vimMode false" '{"editor":{"vimMode":false}}' "$(printf '{}' | bash "$work/cursor-false.sh" | jq -c .)"
    check "Cursor: second run changes nothing" "$(printf '{"a": 1}' | bash "$work/cursor.sh")" "$(printf '{"a": 1}' | bash "$work/cursor.sh" | bash "$work/cursor.sh")"
    check "Cursor: leaves a file that is not JSON alone" "not json" "$(printf 'not json' | bash "$work/cursor.sh")"
    check "Antigravity: vim keys on, copy on select left at its default, rest kept" '{"trustedWorkspaces":["/x"],"editorMode":"vim"}' "$(printf '{"trustedWorkspaces":["/x"]}' | bash "$work/antigravity.sh" | jq -c .)"
    check "Antigravity: a copyOnSelect true (its default, which agy drops itself) is removed" '{"editorMode":"vim"}' "$(printf '{"copyOnSelect":true}' | bash "$work/antigravity.sh" | jq -c .)"
    check "Antigravity: a missing file gets only the vim key" '{"editorMode":"vim"}' "$(printf '' | bash "$work/antigravity.sh" | jq -c .)"
    check "Antigravity: whitespace-only input gives the vim key only" '{"editorMode":"vim"}' "$(printf '  \n' | bash "$work/antigravity.sh" | jq -c .)"
    check "Antigravity: false intents remove editorMode (agy rejects normal) and write copyOnSelect false" '{"copyOnSelect":false}' "$(printf '{"editorMode":"vim"}' | bash "$work/antigravity-false.sh" | jq -c .)"
    check "Antigravity: false intents on an empty object write copyOnSelect false" '{"copyOnSelect":false}' "$(printf '{}' | bash "$work/antigravity-false.sh" | jq -c .)"
    check "Antigravity: turns the keys back on" '{"editorMode":"vim"}' "$(printf '{"editorMode":"default","copyOnSelect":false}' | bash "$work/antigravity.sh" | jq -c .)"
    check "Antigravity: second run changes nothing" "$(printf '{"a": 1}' | bash "$work/antigravity.sh")" "$(printf '{"a": 1}' | bash "$work/antigravity.sh" | bash "$work/antigravity.sh")"
    check "Antigravity: leaves a file that is not JSON alone" "not json" "$(printf 'not json' | bash "$work/antigravity.sh")"
    # Modes: ~/.cursor and ~/.gemini/antigravity-cli are 755 folders (dot_), cli-config.json is 644, settings.json is 600.
    check "Cursor: cli-config.json is 644, the folder is not private" "yes" "$([[ -f dot_cursor/modify_cli-config.json.tmpl && ! -e private_dot_cursor ]] && echo yes || echo no)"
    check "Antigravity: settings.json is private, the folders are not" "yes" "$([[ -f dot_gemini/antigravity-cli/modify_private_settings.json.tmpl && ! -e private_dot_gemini && ! -e dot_gemini/private_antigravity-cli ]] && echo yes || echo no)"
    # ~/.claude is a 755 folder (dot_), only settings.json is 600 (private_ in the script's name).
    check "Claude: settings.json is private, the folder is not" "yes" "$([[ -f dot_claude/modify_private_settings.json.tmpl && ! -e private_dot_claude ]] && echo yes || echo no)"
    check "Copilot: settings.json is private, the folder already is" "yes" "$([[ -f private_dot_copilot/modify_private_settings.json.tmpl && ! -e private_dot_copilot/modify_settings.json.tmpl ]] && echo yes || echo no)"
    # Codex keeps its settings in TOML: [tui] vim_mode_default and copy_on_select (a lowercase enum, auto|always|never);
    # it has no mouse setting. The script has no jq dependency; the shared awk body is toml-section-set.awk.sh.
    render omarchy dot_codex/modify_private_config.toml.tmpl > "$work/codex.sh"
    chezmoi --source . --override-data "$false_data" execute-template < dot_codex/modify_private_config.toml.tmpl > "$work/codex-false.sh"
    codex_shape=$'[features]\nhooks = true\n\n[tui]\nscreen_reader_detection_done = true\n\n[hooks.state]\n\n[hooks.state."/home/u/.codex/hooks.json:session_start:0:0"]\ntrusted_hash = "sha256:abc"\n'
    # Every Codex output that should be TOML is parsed with python's tomllib (3.11+); without it those checks are skipped, not counted.
    toml_ok=no
    if python3 -c 'import tomllib' 2> /dev/null; then toml_ok=yes; else echo "SKIP TOML parse checks: python3 with tomllib (3.11+) not found"; fi
    toml_check() { # toml_check NAME TEXT: TEXT must parse as TOML
        [[ "$toml_ok" == yes ]] || return 0
        check "$1" yes "$(if printf '%s' "$2" | python3 -c 'import sys,tomllib; tomllib.loads(sys.stdin.read())' > /dev/null 2>&1; then echo yes; else echo no; fi)"
    }
    codex_run() { # codex_run INPUT [SCRIPT]: the script's output, byte for byte (an x keeps the final newlines)
        local out
        out="$(printf '%s' "$1" | bash "$work/${2:-codex.sh}"; printf x)"
        printf '%s' "${out%x}"
    }
    codex_case() { # codex_case NAME EXPECTED INPUT [SCRIPT]: exact output, and it parses as TOML
        local out
        out="$(codex_run "$3" "${4:-codex.sh}"; printf x)"; out="${out%x}"
        check "$1" "$2" "$out"
        toml_check "$1 (TOML)" "$out"
    }
    codex_hex() { printf '%s' "$1" | od -An -tx1 | tr -d ' \n'; }   # hex of an argument
    codex_runhex() { codex_run "$1" | od -An -tx1 | tr -d ' \n'; }   # hex of one run (a pipe keeps the final newlines)
    codex_run2hex() { codex_run "$1" | bash "$work/codex.sh" | od -An -tx1 | tr -d ' \n'; }   # hex of a second run on the first's output
    codex_keys=$'[tui]\nvim_mode_default = true\ncopy_on_select = "always"'
    codex_case "Codex: this machine's file keeps [features] and [hooks.state], [tui] gets both keys" $'[features]\nhooks = true\n\n[tui]\nvim_mode_default = true\ncopy_on_select = "always"\nscreen_reader_detection_done = true\n\n[hooks.state]\n\n[hooks.state."/home/u/.codex/hooks.json:session_start:0:0"]\ntrusted_hash = "sha256:abc"\n' "$codex_shape"
    codex_case "Codex: no [tui] gets one appended at the end" $'[features]\nhooks = true\n\n'"$codex_keys"$'\n' $'[features]\nhooks = true\n'
    codex_case "Codex: trailing blank lines before an appended [tui] become one" $'[features]\nhooks = true\n\n'"$codex_keys"$'\n' $'[features]\nhooks = true\n\n\n'
    codex_case "Codex: [tui.notifications] is another section" "$codex_keys"$'\n[tui.notifications]\nx = 1\n' $'[tui]\ncopy_on_select = "never"\n[tui.notifications]\nx = 1\n'
    check "Codex: copy_on_select is written exactly once" 1 "$(codex_run $'[tui]\ncopy_on_select = "never"\n[tui.notifications]\nx = 1\n' | grep -c '^copy_on_select')"
    # Valid TOML where [tui.notifications] and an array of tables with another name come before any [tui]: one [tui] is appended.
    codex_out="$(codex_run $'[tui.notifications]\nx = 1\n[[tui_profiles]]\ncopy_on_select = "never"\n')"
    check "Codex: [tui.notifications] and [[tui_profiles]] are not [tui]: exactly one [tui]" 1 "$(printf '%s\n' "$codex_out" | grep -c '^\[tui\]$')"
    check "Codex: ... the appended [tui] comes last and [[tui_profiles]] keeps its copy_on_select" $'[tui.notifications]\nx = 1\n[[tui_profiles]]\ncopy_on_select = "never"\n\n'"$codex_keys" "$codex_out"
    toml_check "Codex: [tui.notifications] and [[tui_profiles]] (TOML)" "$codex_out"
    codex_case "Codex: keys are replaced only inside [tui], an [[array]] header ends it" "$codex_keys"$'\nmouse_scroll_speed = 3\n[[other]]\ncopy_on_select = "auto"\n' $'[tui]\nvim_mode_default = false\ncopy_on_select = "never"\nmouse_scroll_speed = 3\n[[other]]\ncopy_on_select = "auto"\n'
    codex_case "Codex: whitespace around the header and the key is allowed" $'  [tui]  \nvim_mode_default = true\ncopy_on_select = "always"\n' $'  [tui]  \n  copy_on_select="never"\n'
    codex_case "Codex: a missing file gets [tui] and the keys" "$codex_keys"$'\n' ''
    codex_case "Codex: whitespace-only input gives [tui] and the keys only" "$codex_keys"$'\n' $'  \n\n'
    codex_case "Codex: false intents write false and never" $'[tui]\nvim_mode_default = false\ncopy_on_select = "never"\n' '' codex-false.sh
    codex_case "Codex: false intents on this machine's file" $'[features]\nhooks = true\n\n[tui]\nvim_mode_default = false\ncopy_on_select = "never"\nscreen_reader_detection_done = true\n\n[hooks.state]\n\n[hooks.state."/home/u/.codex/hooks.json:session_start:0:0"]\ntrusted_hash = "sha256:abc"\n' "$codex_shape" codex-false.sh
    codex_case "Codex: turns the keys back on" "$codex_keys"$'\n' $'[tui]\nvim_mode_default = false\ncopy_on_select = "never"\n'
    check "Codex: second run changes nothing" "$(codex_runhex "$codex_shape")" "$(codex_run2hex "$codex_shape")"
    check "Codex: second run changes nothing when [tui] was appended" "$(codex_runhex $'[features]\nhooks = true\n')" "$(codex_run2hex $'[features]\nhooks = true\n')"
    codex_case "Codex: a file with no [tui] and no trailing newline keeps its bytes before the new section" $'a = 1\n\n'"$codex_keys"$'\n' 'a = 1'
    codex_case "Codex: a comment line that mentions copy_on_select is kept" "$codex_keys"$'\n# copy_on_select = "never"\n' $'[tui]\n# copy_on_select = "never"\n'
    # [tui] already defined without a header: a second [tui] would be invalid TOML (Codex refuses to start), so the file comes back byte for byte.
    for codex_in in $'tui.vim_mode_default = false\n' $'tui.copy_on_select = "never"\n[features]\nhooks = true\n' $'tui = { copy_on_select = "never" }\n[features]\nhooks = true\n' $'"tui".copy_on_select = "never"\n' $'  tui . copy_on_select = "never"\n'; do
        check "Codex: [tui] defined without a header comes back byte for byte: $(printf '%s' "$codex_in" | head -1)" "$(codex_hex "$codex_in")" "$(codex_runhex "$codex_in")"
    done
    codex_in=$'[features]\ntui.x = 1\n'
    check "Codex: a dotted tui key under another header is not the tui table" "$(codex_hex "$codex_in"$'\n'"$codex_keys"$'\n')" "$(codex_runhex "$codex_in")"
    codex_in=$'tuix = 1\n# tui.x = 1\n'
    check "Codex: a key that only starts with tui, and a comment, are not the tui table" "$(codex_hex "$codex_in"$'\n'"$codex_keys"$'\n')" "$(codex_runhex "$codex_in")"
    check "Codex: config.toml is private, the folder is not" "yes" "$([[ -f dot_codex/modify_private_config.toml.tmpl && ! -e private_dot_codex ]] && echo yes || echo no)"
    if command -v shellcheck > /dev/null 2>&1; then
        check "Codex: the rendered script passes shellcheck" "" "$(shellcheck -S warning -s bash "$work/codex.sh" 2>&1)"
    fi
fi

# Every CLI coding agent gets the same usability settings (vim keys, copy on select, mouse), but only where it is set up:
# a host without the agent gets no folder for it. `agents_present` (tests only) stands in for the detection.
agents=".copilot/settings.json .claude/settings.json .cursor/cli-config.json .gemini/antigravity-cli/settings.json .codex/config.toml"   # each agent's target is added as its script lands
for host in $hosts; do for t in $agents; do check "$host manages $t where the agent is present" yes "$(manages "$host" "$t")"; done; done
absent="$(chezmoi --override-data "$(host_data omarchy | jq -c '.agents_present = false')" managed --include=all)"
# .gemini/AGENTS.md belongs to ai-tooling and is never managed. .gemini itself is managed (as a folder) only where
# Antigravity is set up, and ignored elsewhere.
for host in $hosts; do check "$host does not manage .gemini/AGENTS.md" no "$(manages "$host" .gemini/AGENTS.md)"; done
check "no agent: the rest of the repository is still managed" 1 "$(printf '%s\n' "$absent" | grep -cx '\.zshrc')"
for t in .claude .copilot .cursor .codex .gemini; do check "no agent: $t is left alone" 0 "$(printf '%s\n' "$absent" | grep -cE "^${t//./\\.}(/|$)")"; done
check "usability intents are vim keys, copy on select and mouse" "true true true" "$(chezmoi --override-data "$(host_data omarchy)" execute-template '{{ .agent_usability.vim_keys }} {{ .agent_usability.copy_on_select }} {{ .agent_usability.mouse }}')"
check "agents reference names the two agent setting exceptions once" "1 0 0" \
    "$(grep -c 'Two cases differ, and their rows say how' docs/reference/agents.md) $(grep -c 'The one exception is Claude Code' docs/reference/agents.md) $(grep -c 'Antigravity is the exception' docs/reference/agents.md)"
# cheat (search and show the cheatsheet's groups) has its own suite; its FAIL lines are shown when it fails.
cheat_rc="$(bash tests/cheat.sh > "$work/cheat.log" 2>&1; echo $?)"
check "cheat tests (tests/cheat.sh)" "0" "$cheat_rc"
[[ "$cheat_rc" == 0 ]] || cat "$work/cheat.log"
# cheat is deployed as a script, its second name as a link beside it, and its parser in ~/.local/share/cheat. A link's
# mode in the archive means nothing (chezmoi writes 0): only its type is compared.
for host in darwin omarchy; do
    deployed="$(chezmoi --destination "$work/dest-$host" --override-data "$(host_data "$host")" archive \
        --output "$work/cheat-$host.tar" > /dev/null 2>&1 && tar -tvf "$work/cheat-$host.tar" |
        grep -E ' \.local/(bin/cheat|bin/cheatsheet|share/cheat/cheat\.awk)( |$)' |
        sed -E -e 's/^([^ ]+) .* (\.local\/.*)$/\1 \2/' -e 's/^l[^ ]* /l /')"
    check "$host deploys cheat, the cheatsheet link and the parser" "-rw-r--r-- .local/share/cheat/cheat.awk
-rwxr-xr-x .local/bin/cheat
l .local/bin/cheatsheet -> cheat" "$(printf '%s\n' "$deployed" | LC_ALL=C sort)"
done

# SSH agent on Linux: a dead SSH_AUTH_SOCK (a tmux or Herdr server started over SSH, after that login ended) falls back to
# GNOME keyring's agent; a live socket, and an unset one, are left alone. The Macs use their own agent.
for host in omarchy arch ubuntu debian; do check "$host ~/.zshrc replaces a dead SSH agent socket" 1 "$(grep -c '! -S "$SSH_AUTH_SOCK"' "$work/$host.zshrc")"; done
for host in darwin intel; do check "$host ~/.zshrc leaves the SSH agent socket alone" 0 "$(grep -c 'gcr/ssh' "$work/$host.zshrc")"; done
if command -v zsh > /dev/null 2>&1 && command -v python3 > /dev/null 2>&1; then
    agent_dir="$work/agent"
    mkdir -p "$agent_dir/gcr"
    # Real sockets, since the guard tests with -S: GNOME keyring's, and one standing for a live forwarded agent.
    python3 -c 'import socket, sys
for p in sys.argv[1:]: socket.socket(socket.AF_UNIX).bind(p)' "$agent_dir/gcr/ssh" "$agent_dir/forwarded"
    ln -s "$agent_dir/gone" "$agent_dir/dangling"
    sed -n '/^# SSH agent: /,/^fi$/p' "$work/omarchy.zshrc" > "$work/ssh-agent-guard.zsh"
    agent_after() { # agent_after SSH_AUTH_SOCK|-: the socket the guard leaves (- for unset)
        if [[ "$1" == - ]]; then
            env -u SSH_AUTH_SOCK XDG_RUNTIME_DIR="$agent_dir" zsh -fc 'source "$1"; print -r -- "${SSH_AUTH_SOCK:-unset}"' zsh "$work/ssh-agent-guard.zsh"
        else
            SSH_AUTH_SOCK="$1" XDG_RUNTIME_DIR="$agent_dir" zsh -fc 'source "$1"; print -r -- "${SSH_AUTH_SOCK:-unset}"' zsh "$work/ssh-agent-guard.zsh"
        fi
    }
    check "SSH agent: a dangling link (Herdr's herdr.sock.agent) moves to GNOME keyring's agent" "$agent_dir/gcr/ssh" "$(agent_after "$agent_dir/dangling")"
    check "SSH agent: a missing socket moves to GNOME keyring's agent" "$agent_dir/gcr/ssh" "$(agent_after "$agent_dir/missing")"
    check "SSH agent: a live forwarded socket stays" "$agent_dir/forwarded" "$(agent_after "$agent_dir/forwarded")"
    check "SSH agent: an unset socket stays unset" unset "$(agent_after -)"
    check "SSH agent: without GNOME keyring's agent a dead socket stays" "$agent_dir/missing" \
        "$(SSH_AUTH_SOCK="$agent_dir/missing" XDG_RUNTIME_DIR="$work/no-agent" zsh -fc 'source "$1"; print -r -- "$SSH_AUTH_SOCK"' zsh "$work/ssh-agent-guard.zsh")"
fi
check "omarchy packages include alacritty and waveterm-bin" 2 "$(render omarchy run_onchange_before_00_install_packages.sh.tmpl | grep -oE '"(alacritty|waveterm-bin)"' | sort -u | wc -l | tr -d ' ')"

# Closing a pane, window/tab or session always asks first (left Option is Alt on the Macs); Alt+Left/Right jump words in zsh.
check "tmux Alt-Esc asks before killing the pane" 1 "$(grep -c '^bind -N "Kill pane (asks first)" -n M-Escape confirm-before ' dot_config/tmux/tmux.conf)"
check "tmux asks before every kill binding" "0 4" "$(grep -E '(kill-pane|kill-window|kill-session)$' dot_config/tmux/tmux.conf | grep -vc 'confirm-before') $(grep -cE '^bind .*confirm-before -p "kill-(pane|window|session) ' dot_config/tmux/tmux.conf)"
check "darwin ~/.zshrc binds Alt+Left to backward-word" 1 "$(grep -cF "for _key in '^[[1;3D' '^[^[[D'; do bindkey -M \"\$_keymap\" \"\$_key\" backward-word" "$work/darwin.zshrc")"

# Alt+Left/Right belong to the shell (word jumps), not to tmux windows or herdr tabs.
check "tmux unbinds Alt-Left/Right and binds nothing to them" "2 0" "$(grep -cE '^unbind -n M-(Left|Right)$' dot_config/tmux/tmux.conf) $(grep -cE '^bind .* -n M-(Left|Right) ' dot_config/tmux/tmux.conf)"
# tmux before 3.8 does not recognise Ghostty, so its extended keys (Ctrl+Enter, Shift+Enter) are declared once.
check "tmux declares Ghostty's extended keys once" 1 "$(grep -cxF 'set -ag terminal-features "xterm-ghostty:extkeys"' dot_config/tmux/tmux.conf)"
check "herdr binds nothing to alt+left/right" 0 "$(grep -vE '^ *#' dot_config/herdr/config.toml.tmpl | grep -cE '"alt\+(left|right)"')"

# iTerm2's after-script (macOS only): the repo's global settings (clipboard access for OSC 52 copies in tmux, herdr and
# Neovim among them), then three checks: the default profile, the Claude Code integration, and settings changed on this
# Mac only. Run here in a stub Mac: stub defaults and pgrep, ITERM2_APP, HOME and PATH pointed at $work/it.
it96=run_after_96_macos_iterm2.sh.tmpl
check "darwin runs the iTerm2 after-script, not the old clipboard one" "yes no" "$(manages darwin 96_macos_iterm2.sh) $(manages darwin 96_macos_terminal_clipboard.sh)"
check "darwin iTerm2 script turns on clipboard access with the other globals" 1 "$(render darwin "$it96" | grep -cx 'ensure_global "AllowClipboardAccess" -bool true')"
check "darwin iTerm2 script sets 9 globals" 9 "$(render darwin "$it96" | grep -c '^ensure_global "')"
check "darwin iTerm2 script: bool, int and spaced keys" 3 \
    "$(render darwin "$it96" | grep -cxE 'ensure_global "Print In Black And White" -bool true|ensure_global "ShowFullScreenTabBar" -bool false|ensure_global "PasteTabToStringTabStopSize" -int 4')"
check "darwin iTerm2 script is valid bash" "" "$(render darwin "$it96" | bash -n 2>&1)"
for host in omarchy arch ubuntu; do
    check "$host gets no iTerm2 script" "" "$(render "$host" "$it96" | tr -d '[:space:]')"
done
it="$work/it"
it_profile="$it/home/Library/Application Support/iTerm2/DynamicProfiles/chezmoi-option-as-alt.json"
mkdir -p "$it/iTerm.app" "$it/bin" "$it/home/.claude" "$it/home/.config/iterm2" "${it_profile%/*}"
cat > "$it/bin/defaults" << 'EOF'
#!/bin/bash
# Stub: defaults read|write com.googlecode.iterm2 KEY [-bool true|false | -int N], one file per key under $IT/defaults.
case "$1" in
    read) [[ -f "$IT/defaults/$3" ]] || exit 1; cat "$IT/defaults/$3" ;;
    write)
        grep -qxF "$3" "$IT/fail_write" 2> /dev/null && exit 1
        case "$4 $5" in "-bool true") v=1 ;; "-bool false") v=0 ;; *) v="$5" ;; esac
        printf '%s\n' "$v" > "$IT/defaults/$3"
        printf '%s\n' "$3" >> "$IT/defaults/written" ;;
esac
EOF
printf '#!/bin/sh\nexit "$(cat "$IT/running")"\n' > "$it/bin/pgrep"
chmod +x "$it/bin/defaults" "$it/bin/pgrep"
render darwin "$it96" > "$it/script.sh"
it_reset() { # the all-OK state, iTerm2 not running ($it/running holds pgrep's exit code)
    rm -rf "$it/defaults" "$it/cache" "$it/fail_write" "$it/nojq"
    mkdir -p "$it/defaults"
    for k in AllowClipboardAccess CopySelection DoubleClickPerformsSmartSelection "Print In Black And White"; do echo 1 > "$it/defaults/$k"; done
    for k in ShowFullScreenTabBar HapticFeedbackForEsc SoundForEsc VisualIndicatorForEsc; do echo 0 > "$it/defaults/$k"; done
    echo 4 > "$it/defaults/PasteTabToStringTabStopSize"
    echo chezmoi-left-option-as-alt > "$it/defaults/Default Bookmark Guid"
    printf '{"hooks":{"Stop":[{"hooks":[{"type":"command","command":"\\"/Users/x/.config/iterm2/it2\\" handle-agent-hook"}]}]}}\n' > "$it/home/.claude/settings.json"
    printf '#!/bin/sh\n' > "$it/home/.config/iterm2/it2"
    chmod +x "$it/home/.config/iterm2/it2"
    printf '' | bash "$iterm_modify" > "$it_profile"
    shared_look repo > "${it_profile%/*}/chezmoi-0-shared-look.json"
    echo 1 > "$it/running"
}
iterm_after() { # the script's output in the stub Mac, then exit=<code>
    local out rc
    out="$(IT="$it" HOME="$it/home" PATH="${it_path:+$it_path:}$it/bin:$PATH" ITERM2_APP="${it_app:-$it/iTerm.app}" CHEZMOI_CACHE_DIR="$it/cache" XDG_STATE_HOME="$it/state" bash "$it/script.sh" 2>&1)"
    rc=$?
    printf '%s\nexit=%s' "$out" "$rc"
}
it_todo() { cat "$it/cache"/after-apply.* 2> /dev/null; }
ok4="OK:   iTerm2's global settings match the repo|OK:   iTerm2's default profile is chezmoi's (left Option as Alt)|OK:   iTerm2's Claude Code integration is installed|OK:   iTerm2 profile has no settings changed on this Mac only|exit=0"
it_reset
check "iTerm2 script: all OK on chezmoi's own profile, nothing written" "$ok4|no" "$(iterm_after | paste -sd'|' -)|$([[ -e "$it/defaults/written" ]] && echo yes || echo no)"
it_reset
echo 0 > "$it/defaults/DoubleClickPerformsSmartSelection"
echo 0 > "$it/running"
check "iTerm2 script: a changed global is written back; reopen iTerm2 goes on the to-do list" \
    "NOTE: iTerm2 global settings updated: DoubleClickPerformsSmartSelection; quit and reopen iTerm2 for them to take effect|1|1" \
    "$(iterm_after | head -1)|$(cat "$it/defaults/DoubleClickPerformsSmartSelection")|$(it_todo | grep -c 'reopen iTerm2')"
it_reset
rm "$it/defaults/PasteTabToStringTabStopSize"
check "iTerm2 script: a missing global is written (iTerm2 not running)" "OK:   iTerm2 global settings updated: PasteTabToStringTabStopSize|4" \
    "$(iterm_after | head -1)|$(cat "$it/defaults/PasteTabToStringTabStopSize")"
for guid in 246D2B5F ""; do
    it_reset
    printf '%s\n' "$guid" > "$it/defaults/Default Bookmark Guid"
    check "iTerm2 script: default profile [$guid], iTerm2 closed: made chezmoi's, command printed" \
        "1|1|chezmoi-left-option-as-alt|0" \
        "$(iterm_after > "$it/out"; grep -c '^\$ defaults write com.googlecode.iterm2 "Default Bookmark Guid" -string chezmoi-left-option-as-alt$' "$it/out")|$(grep -c "^OK:   iTerm2's default profile is chezmoi's (set now)" "$it/out")|$(cat "$it/defaults/Default Bookmark Guid")|$(it_todo | grep -c 'Set as Default')"
    it_reset
    printf '%s\n' "$guid" > "$it/defaults/Default Bookmark Guid"
    echo 0 > "$it/running"
    check "iTerm2 script: default profile [$guid], iTerm2 running: left alone, quit and apply again" \
        "1|1|$guid" \
        "$(iterm_after | grep -c "^NOTE: iTerm2's default profile is not chezmoi's")|$(it_todo | grep -c 'Quit iTerm2, then run chezmoi apply')|$(cat "$it/defaults/Default Bookmark Guid")"
done
it_reset
printf '{}\n' > "$it/home/.claude/settings.json"
check "iTerm2 script: no hook means no Claude Code integration" 1 "$(iterm_after | grep -c "^NOTE: iTerm2's Claude Code integration is missing")"
it_reset
rm "$it/home/.config/iterm2/it2"
check "iTerm2 script: no it2 helper means no Claude Code integration" 1 "$(iterm_after | grep -c "^NOTE: iTerm2's Claude Code integration is missing")"
it_reset
jq '.Profiles[0] += {"Font": "x", "Columns": 100} | .Profiles[0].Triggers += [{"action": "iTermHighlightLineTrigger"}]' "$it_profile" > "$it/p.json" && mv "$it/p.json" "$it_profile"
check "iTerm2 script: names settings changed on this Mac only, off the to-do list" \
    "NOTE: iTerm2 settings changed on this Mac only, not shared: Columns, Font, trigger iTermHighlightLineTrigger. To share them, move them into chezmoi-0-shared-look.json.tmpl; to drop them, delete them from ~/Library/Application Support/iTerm2/DynamicProfiles/chezmoi-option-as-alt.json|0" \
    "$(iterm_after | grep '^NOTE: iTerm2 settings changed')|$(it_todo | grep -c 'this Mac only')"
# iTerm2 keeps some keys it saves even when they equal the parent's value ("Use Separate Colors for Light and Dark
# Mode" on 2026-11-20, after a font change and back on a real Mac): a value equal to the shared look is no local change.
it_reset
jq '.Profiles[0] += {"Use Separate Colors for Light and Dark Mode": false}' "$it_profile" > "$it/p.json" && mv "$it/p.json" "$it_profile"
check "iTerm2 script: a setting saved with the shared look's own value is not a local change" 1 "$(iterm_after | grep -c '^OK:   iTerm2 profile has no settings changed on this Mac only$')"
it_reset
jq '.Profiles[0] += {"Use Separate Colors for Light and Dark Mode": true}' "$it_profile" > "$it/p.json" && mv "$it/p.json" "$it_profile"
check "iTerm2 script: the same setting with another value is one" 1 "$(iterm_after | grep -c 'not shared: Use Separate Colors for Light and Dark Mode\.')"
it_reset
jq '.Profiles[0] += {"Use Separate Colors for Light and Dark Mode": false}' "$it_profile" > "$it/p.json" && mv "$it/p.json" "$it_profile"
rm "${it_profile%/*}/chezmoi-0-shared-look.json"
check "iTerm2 script: without the shared look file, every extra setting counts" 1 "$(iterm_after | grep -c 'not shared: Use Separate Colors for Light and Dark Mode\.')"
it_reset
printf 'not json' > "$it_profile"
check "iTerm2 script: a profile that is not JSON gives no local-changes line, exit 0" "0|exit=0" "$(iterm_after | grep -c 'changed on this Mac only')|$(iterm_after | tail -1)"

# macOS settings (run_after_97_macos_defaults.sh, every Mac): the keys in [[macos_defaults]] of .chezmoidata/macos.toml,
# written where a Mac differs, then the remote-access check. Run here in a stub Mac: stub defaults (-currentHost too),
# pgrep, killall, launchctl (a loaded job = a file under $MD/launchd) and pmset (prints $MD/pmset).
md97=run_after_97_macos_defaults.sh.tmpl
for host in darwin intel; do
    check "$host runs the macOS settings script" yes "$(manages "$host" 97_macos_defaults.sh)"
done
for host in omarchy arch ubuntu; do
    check "$host gets no macOS settings script" "" "$(render "$host" "$md97" | tr -d '[:space:]')"
done
check "darwin macOS settings script is valid bash" "" "$(render darwin "$md97" | bash -n 2>&1)"
check "darwin macOS settings script sets 43 keys" 43 "$(render darwin "$md97" | grep -c "^ensure_default '")"
check "darwin macOS settings: bool, float, string, int and per-machine keys" 5 "$(render darwin "$md97" | grep -cxE \
    "ensure_default 'Dock' - 0 'com.apple.dock' 'autohide' -bool true|ensure_default 'Dock' - 0 'com.apple.dock' 'autohide-time-modifier' -float 0.15|ensure_default 'Finder' - 0 'com.apple.finder' 'FXDefaultSearchScope' -string 'SCcf'|ensure_default 'logout' - 1 'com.apple.AppleMultitouchTrackpad' 'TrackpadFiveFingerPinchGesture' -int 2|ensure_default 'ControlCenter' -currentHost 0 'com.apple.controlcenter' 'BatteryShowPercentage' -bool true")"
check "darwin macOS settings: new Finder windows open in this Mac's Downloads" 1 \
    "$(render darwin "$md97" | grep -cxF "ensure_default 'Finder' - 0 'com.apple.finder' 'NewWindowTargetPath' -string 'file://$HOME/Downloads/'")"
check "darwin macOS settings: three-finger drag and tap-to-drag off on both trackpads" 6 \
    "$(render darwin "$md97" | grep -cE "'(TrackpadThreeFingerDrag|Dragging|DragLock)' -bool false$")"
md="$work/md"
mkdir -p "$md/bin"
cat > "$md/bin/defaults" << 'EOF'
#!/bin/bash
# Stub: defaults [-currentHost] read DOMAIN KEY | write DOMAIN KEY TYPE VALUE, one file per key under $MD/prefs.
scope=user
[[ "$1" == -currentHost ]] && { scope=host; shift; }
f="$MD/prefs/$scope/$2/$3"
case "$1" in
    read) [[ -f "$f" ]] || exit 1; cat "$f" ;;
    write)
        grep -qxF "$3" "$MD/fail_write" 2> /dev/null && exit 1
        if [[ "$4" == -dict-add ]]; then
            # A symbolic hotkey: append the entry in defaults' text form (the last entry for an id wins when read).
            set -- $(printf '%s' "$6" | grep -oE '<integer>[0-9]+</integer>|<(true|false)/>' | sed -E 's/<integer>([0-9]+)<\/integer>/\1/; s/<true\/>/1/; s/<false\/>/0/') "$5"
            mkdir -p "${f%/*}" && printf '    %s =     {\n        enabled = %s;\n        value =         {\n            parameters =             (\n                %s,\n                %s,\n                %s\n            );\n            type = standard;\n        };\n    };\n' "$5" "$1" "$2" "$3" "$4" >> "$f"
            printf '%s %s %s %s\n' "$5" "$1" "$3" "$4" >> "$MD/hotkeys-written"
            exit 0
        fi
        case "$4 $5" in "-bool true") v=1 ;; "-bool false") v=0 ;; *) v="$5" ;; esac
        mkdir -p "${f%/*}" && printf '%s\n' "$v" > "$f"
        printf '%s %s %s\n' "$scope" "$2" "$3" >> "$MD/written" ;;
esac
EOF
printf '#!/bin/sh\nexit "$(cat "$MD/running")"\n' > "$md/bin/pgrep"
printf '#!/bin/sh\necho "$1" >> "$MD/killed"\n' > "$md/bin/killall"
printf '#!/bin/sh\necho "$1" >> "$MD/activated"\n' > "$md/bin/activateSettings"
cat > "$md/bin/hidutil" << 'EOF_HID'
#!/bin/bash
# Stub: hidutil property --get UserKeyMapping | --set JSON, the state in $MD/hidutil (hidutil's own text form).
case "$1 $2" in
    "property --get") cat "$MD/hidutil" ;;
    "property --set")
        [[ -e "$MD/hidutil_fail" ]] && exit 1
        echo "$3" >> "$MD/hidutil-set"
        src=$(printf '%s' "$3" | grep -oE '"HIDKeyboardModifierMappingSrc": *[0-9]+' | grep -oE '[0-9]+$')
        dst=$(printf '%s' "$3" | grep -oE '"HIDKeyboardModifierMappingDst": *[0-9]+' | grep -oE '[0-9]+$')
        printf 'RegistryID  Key                   Value\n10000075d   UserKeyMapping   (\n        {\n        HIDKeyboardModifierMappingDst = %s;\n        HIDKeyboardModifierMappingSrc = %s;\n    }\n)\n' "$dst" "$src" > "$MD/hidutil" ;;
esac
EOF_HID
printf '#!/bin/sh\n[ "$1" = print ] && [ -e "$MD/launchd/${2#system/}" ]\n' > "$md/bin/launchctl"
printf '#!/bin/sh\ncat "$MD/pmset"\n' > "$md/bin/pmset"
chmod +x "$md/bin/defaults" "$md/bin/pgrep" "$md/bin/killall" "$md/bin/launchctl" "$md/bin/pmset" "$md/bin/activateSettings" "$md/bin/hidutil"
render darwin "$md97" > "$md/script.sh"
md_reset() { # a Mac with Remote Login, Screen Sharing and wake for network access on AC
    rm -rf "$md/prefs" "$md/written" "$md/killed" "$md/fail_write" "$md/cache" "$md/launchd" "$md/hotkeys-written" "$md/activated" "$md/hidutil-set" "$md/hidutil_fail"; echo 0 > "$md/running"
    printf 'RegistryID  Key                   Value\n10000075d   UserKeyMapping   (null)\n' > "$md/hidutil"
    mkdir -p "$md/launchd" && touch "$md/launchd/com.openssh.sshd" "$md/launchd/com.apple.screensharing"
    printf 'Battery Power:\n sleep                1\n womp                 0\nAC Power:\n sleep                1\n womp                 1\n' > "$md/pmset"
}
md_run() { MD="$md" PATH="$md/bin:$PATH" ACTIVATE_SETTINGS="$md/bin/activateSettings" HIDUTIL="$md/bin/hidutil" CHEZMOI_CACHE_DIR="$md/cache" XDG_STATE_HOME="$md/state" bash "$md/script.sh" 2>&1; echo "exit=$?"; }
md_todo() { cat "$md/cache"/after-apply.* 2> /dev/null; }
md_set() { mkdir -p "$md/prefs/$1/$2" && printf '%s\n' "$4" > "$md/prefs/$1/$2/$3"; } # SCOPE DOMAIN KEY VALUE
md_reset
md_run > "$md/out"
check "macOS settings on a new Mac: writes every key whose unset value differs (30 of 43)" 30 "$(wc -l < "$md/written" | tr -d ' ')"
check "macOS settings on a new Mac: leaves keys that are already right when unset" 0 \
    "$(grep -cE ' (Dragging|DragLock|TrackpadThreeFingerDrag|TrackpadFiveFingerPinchGesture|AppleInterfaceStyleSwitchesAutomatically|com.apple.swipescrolldirection|ShowExternalHardDrivesOnDesktop)$' "$md/written")"
check "macOS settings on a new Mac: restarts the Dock, Finder and Control Center" "Dock|Finder|ControlCenter" "$(paste -sd'|' - < "$md/killed")"
check "macOS settings on a new Mac: says what it updated, and log out goes on the to-do list" "1|1|1|exit=0" \
    "$(grep -c '^OK:   macOS settings updated: autohide, autohide-delay, ' "$md/out")|$(grep -c '; restarted Dock, Finder, ControlCenter; apps pick up the title-bar, scroll-bar and key-repeat settings' "$md/out")|$(md_todo | grep -c '^Log out of macOS and back in')|$(tail -1 "$md/out")"
check "macOS settings on a new Mac: desktops keep their order; separate Spaces left as macOS's default" "1|0" \
    "$(grep -cx 'user com.apple.dock mru-spaces' "$md/written")|$(grep -c 'spans-displays' "$md/written")"
check "desktop shortcuts on a new Mac: Desktops 1-16 (ids 118-133) written once, enabled, settings activated once" "16|$(seq 118 133 | paste -sd' ' -)|16|1|1" \
    "$(awk '$1 >= 118' "$md/hotkeys-written" | wc -l | tr -d ' ')|$(awk '$1 >= 118 { print $1 }' "$md/hotkeys-written" | paste -sd' ' -)|$(awk '$1 >= 118 && $2 == 1' "$md/hotkeys-written" | wc -l | tr -d ' ')|$(wc -l < "$md/activated" | tr -d ' ')|$(grep -c '^OK:   macOS settings updated: .*desktop shortcuts' "$md/out")"
check "desktop shortcuts: when macOS cannot reload them, log out goes on the to-do list" "1|1" \
    "$(md_reset; printf '#!/bin/sh\nexit 1\n' > "$md/bin/activateSettings-fails"; chmod +x "$md/bin/activateSettings-fails"; MD="$md" PATH="$md/bin:$PATH" ACTIVATE_SETTINGS="$md/bin/activateSettings-fails" CHEZMOI_CACHE_DIR="$md/cache" XDG_STATE_HOME="$md/state" bash "$md/script.sh" 2>&1 | grep -c '^NOTE: macOS did not reload the keyboard shortcuts it just wrote (window-key desktops, Ctrl+Space), so they work only after a log out$')|$(md_todo | grep -c 'Log out of macOS and back in, so the keyboard shortcuts the apply wrote take effect')"
md_reset
md_run > "$md/out"
check "desktop shortcuts use one hidden modifier mask and 16 different keys" "1|16" \
    "$(awk '$1 >= 118 { print $4 }' "$md/hotkeys-written" | sort -u | wc -l | tr -d ' ')|$(awk '$1 >= 118 { print $3 }' "$md/hotkeys-written" | sort -u | wc -l | tr -d ' ')"
check "Ctrl+Space input-source shortcut on a new Mac: turned off (id 60), said" "60 0 49 262144|1" \
    "$(grep '^60 ' "$md/hotkeys-written")|$(grep -c '^OK:   macOS settings updated: .*input-source shortcut off' "$md/out")"
check "macOS settings: per-machine keys go to -currentHost" "host com.apple.controlcenter BatteryShowPercentage|host com.apple.Spotlight MenuItemHidden" \
    "$(grep '^host ' "$md/written" | paste -sd'|' -)"
rm -f "$md/written" "$md/killed" "$md/hotkeys-written" "$md/activated" "$md/hidutil-set" "$md/cache"/after-apply.*
check "macOS settings: a second apply writes nothing and restarts nothing" "OK:   macOS settings match the repo|OK:   remote access: Remote Login, Screen Sharing, wake for network access on AC|exit=0|no|no|0" \
    "$(md_run | paste -sd'|' -)|$([[ -e "$md/written" ]] && echo yes || echo no)|$([[ -e "$md/killed" ]] && echo yes || echo no)|$(md_todo | wc -l | tr -d ' ')"
check "desktop shortcuts: a Mac that already has them writes none and activates nothing" "no|no" \
    "$([[ -e "$md/hotkeys-written" ]] && echo yes || echo no)|$([[ -e "$md/activated" ]] && echo yes || echo no)"
hk="$md/prefs/user/com.apple.symbolichotkeys/AppleSymbolicHotKeys"
sed -n '/^    120 = /,/^    };/p' "$hk" | sed -E 's/^( +)([0-9]+)$/\1999/' > "$md/hk120" # Desktop 3's mask changed by hand
cat "$md/hk120" >> "$hk"
check "desktop shortcuts: one entry with the wrong mask is rewritten alone, then activated" "120|1" \
    "$(md_run > /dev/null; cut -d' ' -f1 "$md/hotkeys-written" | paste -sd' ' -)|$(wc -l < "$md/activated" | tr -d ' ')"
rm -f "$md/written" "$md/killed" "$md/hotkeys-written" "$md/activated" "$md/cache"/after-apply.*
printf '    21 =     {\n        enabled = 1;\n    };\n' >> "$hk"
check "macOS Invert Colors on Ctrl+Option+Cmd+8 is named and goes on the to-do list" "1|1" \
    "$(md_run | grep -c "^NOTE: macOS's Invert Colors shortcut (Ctrl+Option+Cmd+8) takes the window key for desktop 8$")|$(md_todo | grep -c 'Accessibility > Invert colors')"
rm -f "$md/cache"/after-apply.*
printf '    21 =     {\n        enabled = 0;\n    };\n' >> "$hk"
check "macOS Invert Colors turned off: nothing said" "0|0" "$(md_run | grep -c 'Invert Colors')|$(md_todo | grep -c 'Invert colors')"
rm -f "$md/written" "$md/killed" "$md/hotkeys-written" "$md/activated" "$md/cache"/after-apply.*
md_set user com.apple.AppleMultitouchTrackpad Dragging 1
md_set user com.apple.dock autohide-time-modifier 0.150
check "macOS settings: tap-to-drag turned on is turned off again; a float equal as a number is left; no restart" \
    "user com.apple.AppleMultitouchTrackpad Dragging|0|no|1" \
    "$(md_run > /dev/null; cat "$md/written")|$(cat "$md/prefs/user/com.apple.AppleMultitouchTrackpad/Dragging")|$([[ -e "$md/killed" ]] && echo yes || echo no)|$(md_todo | grep -c '^Log out')"
rm -f "$md/written" "$md/cache"/after-apply.*
md_set user NSGlobalDomain com.apple.trackpad.scaling 2
md_set user com.apple.dock autohide 0
echo 1 > "$md/running"
check "macOS settings: a different value is written; nothing restarted while the Dock is not running" "2.5|1|no" \
    "$(md_run > /dev/null; cat "$md/prefs/user/NSGlobalDomain/com.apple.trackpad.scaling")|$(cat "$md/prefs/user/com.apple.dock/autohide")|$([[ -e "$md/killed" ]] && echo yes || echo no)"
# update-check's check-only run (MACOS_DEFAULTS_CHECK=1): each key that differs, nothing written or restarted, and
# nothing after the keys (shortcuts, remote access) runs.
md_reset
md_run > /dev/null
rm -f "$md/written" "$md/killed" "$md/hotkeys-written" "$md/activated" "$md/cache"/after-apply.*
md_set user com.apple.dock autohide 0
md_set host com.apple.controlcenter BatteryShowPercentage 0
rm "$md/prefs/user/com.apple.dock/mineffect"
check "macOS settings check-only: one line per key that differs (unset and per-machine too), nothing else, exit 0" \
    "DIFFERS: com.apple.dock autohide is false here, true in the repo|DIFFERS: com.apple.dock mineffect is not set here, scale in the repo|DIFFERS: -currentHost com.apple.controlcenter BatteryShowPercentage is false here, true in the repo|exit=0" \
    "$(MACOS_DEFAULTS_CHECK=1 md_run | paste -sd'|' -)"
check "macOS settings check-only: writes, restarts and lists nothing" "no|no|no|no|0" \
    "$([[ -e "$md/written" ]] && echo yes || echo no)|$([[ -e "$md/killed" ]] && echo yes || echo no)|$([[ -e "$md/hotkeys-written" ]] && echo yes || echo no)|$([[ -e "$md/activated" ]] && echo yes || echo no)|$(md_todo | wc -l | tr -d ' ')"
md_reset
printf 'mineffect\n' > "$md/fail_write"
md_run > "$md/out"
check "macOS settings: a key that cannot be written is named and goes on the to-do list" "1|1|exit=0" \
    "$(grep -c '^NOTE: macOS settings could not be written: com.apple.dock mineffect$' "$md/out")|$(md_todo | grep -c 'com.apple.dock mineffect')|$(tail -1 "$md/out")"
check "macOS settings: Dock size and key repeat are set" 4 "$(grep -cE ' (tilesize|magnification|largesize|ApplePressAndHoldEnabled)$' "$md/written")"
check "macOS remote access: all on gives one OK line and no remote-access to-do" "1|0" \
    "$(grep -c '^OK:   remote access: Remote Login, Screen Sharing, wake for network access on AC$' "$md/out")|$(md_todo | grep -cE 'Remote Login|Screen Sharing|womp')"
md_reset
rm "$md/launchd/com.openssh.sshd"
sed -i.bak '/^AC Power:/,$ s/womp                 1/womp                 0/' "$md/pmset"
md_run > "$md/out"
check "macOS remote access: Remote Login off and no wake on AC are named and go on the to-do list, exit 0" \
    "1|1|1|0|exit=0" \
    "$(grep -c '^NOTE: remote access off on this Mac: Remote Login, wake for network access on AC$' "$md/out")|$(md_todo | grep -c 'System Settings > General > Sharing > Remote Login')|$(md_todo | grep -c 'sudo pmset -c womp 1')|$(md_todo | grep -c 'Screen Sharing')|$(tail -1 "$md/out")"
md_reset
rm "$md/launchd/com.apple.screensharing"
printf 'Battery Power:\n sleep                1\n' > "$md/pmset"
md_run > "$md/out"
check "macOS remote access: Screen Sharing off is listed; a Mac with no AC section is not judged on wake" "1|1|0" \
    "$(grep -c '^NOTE: remote access off on this Mac: Screen Sharing$' "$md/out")|$(md_todo | grep -c 'Remote Management (or Screen Sharing)')|$(md_todo | grep -c womp)"
it_reset
echo 0 > "$it/defaults/DoubleClickPerformsSmartSelection"
echo DoubleClickPerformsSmartSelection > "$it/fail_write"
it_out="$(iterm_after)"
check "iTerm2 script: a global it cannot write is named, goes on the to-do list, and the apply goes on" \
    "NOTE: iTerm2 global settings could not be written: DoubleClickPerformsSmartSelection|0|1|exit=0" \
    "$(printf '%s\n' "$it_out" | head -1)|$(printf '%s\n' "$it_out" | grep -c "global settings match")|$(it_todo | grep -c "Set iTerm2's global settings by hand")|$(printf '%s\n' "$it_out" | tail -1)"
it_reset
jq '.Profiles[0] += {"Font": "x"}' "$it_profile" > "$it/p.json" && mv "$it/p.json" "$it_profile"
mkdir -p "$it/nojq"
printf '#!/bin/sh\nexit 127\n' > "$it/nojq/jq"
chmod +x "$it/nojq/jq"
check "iTerm2 script: without a working jq, no local-changes line, the other three, exit 0" "3|0|exit=0" \
    "$(it_path="$it/nojq" iterm_after | grep -c '^OK: ')|$(it_path="$it/nojq" iterm_after | grep -c 'this Mac only')|$(it_path="$it/nojq" iterm_after | tail -1)"
it_reset
jq '.Profiles[0].Triggers += [{"regex": "x"}]' "$it_profile" > "$it/p.json" && mv "$it/p.json" "$it_profile"
check "iTerm2 script: a trigger without an action is named \"unnamed\"" 1 "$(iterm_after | grep -c 'not shared: trigger unnamed\.')"
it_reset
check "iTerm2 script: silent without iTerm2" "|exit=0" "$(it_app="$it/none" iterm_after | paste -sd'|' -)"
check "the iTerm2 script leaves Ctrl+Space to the macOS settings script" 0 "$(render darwin run_after_96_macos_iterm2.sh.tmpl | grep -c 'symbolichotkeys\|Select the previous input source')"

# Wave pane commands: only inside Wave (WAVETERM_BLOCKID set and wsh on PATH), in bash and zsh.
check "Wave pane commands are not defined outside Wave" "" "$(bash -c 'source dot_aliases; type -t wt wr wsplit wsr wsd 2> /dev/null')"
check "Wave pane commands are defined inside Wave (bash)" "function function function function function" \
    "$(PATH="$work/fakebin:$PATH" WAVETERM_BLOCKID=x bash -c 'mkdir -p "$0/fakebin"; printf "#!/bin/sh\n" > "$0/fakebin/wsh"; chmod +x "$0/fakebin/wsh"; source dot_aliases; type -t wt wr wsplit wsr wsd | xargs' "$work")"
if command -v zsh > /dev/null 2>&1; then
    check "Wave pane commands parse in zsh" "" "$(zsh -n dot_aliases 2>&1)"
fi

# with-op turns ./.op-env into --environment flags, dropping # comments, in bash and in the interactive zsh, which
# has EXTENDED_GLOB on (dot_zshrc.tmpl): there an unquoted # in a pattern is a glob operator and `#*` a bad pattern.
# A stub `op` prints the arguments it was given.
mkdir -p "$work/with-op/bin"
printf '#!/bin/sh\necho "$@"\n' > "$work/with-op/bin/op"
chmod +x "$work/with-op/bin/op"
printf '# first environment\nenv111 # inline comment\n  env222\n' > "$work/with-op/.op-env"
with_op_expected="run --no-masking --environment env111 --environment env222 -- true"
check "with-op reads .op-env (bash)" "$with_op_expected" \
    "$(cd "$work/with-op" && PATH="$work/with-op/bin:$PATH" bash -c 'source "$0"; with-op true' "$repo/dot_aliases" 2>&1)"
if command -v zsh > /dev/null 2>&1; then
    check "with-op reads .op-env (zsh with EXTENDED_GLOB)" "$with_op_expected" \
        "$(cd "$work/with-op" && PATH="$work/with-op/bin:$PATH" zsh -fc 'setopt EXTENDED_GLOB; source "$0"; with-op true' "$repo/dot_aliases" 2>&1)"
fi

# Agent aliases (o = with-op, y = no prompts, oy = both): defined only for installed tools. Stubs stand in for the
# agents; $work/agents/some holds only codex and agy. Each check sources dot_aliases in /bin/bash under its own PATH.
mkdir -p "$work/agents/bin" "$work/agents/some"
for agent in claude copilot cursor-agent cursor codex agy; do
    printf '#!/bin/sh\necho "$0 $*"\n' > "$work/agents/bin/$agent"
    chmod +x "$work/agents/bin/$agent"
done
cp "$work/agents/bin/codex" "$work/agents/bin/agy" "$work/agents/some/"
agent_aliases="cldo cldy cldoy cldo-a cldy-a cldoy-a cplo cply cploy csao csay csaoy csro cdxy agyy"
agent_shell() { # PATH, then the command body; the alias list arrives as $AGENT_ALIASES
    PATH="$1" AGENT_ALIASES="$agent_aliases" /bin/bash -c "source dot_aliases 2> /dev/null; $2"
}
check "agent aliases expand as designed" "alias cldo='with-op claude'
alias cldy='claude --dangerously-skip-permissions'
alias cldoy='with-op claude --dangerously-skip-permissions'
alias cldo-a='with-op claude-a'
alias cldy-a='claude-a --dangerously-skip-permissions'
alias cldoy-a='with-op claude-a --dangerously-skip-permissions'
alias cplo='with-op copilot'
alias cply='copilot --yolo'
alias cploy='with-op copilot --yolo'
alias csao='with-op cursor-agent'
alias csay='cursor-agent --yolo'
alias csaoy='with-op cursor-agent --yolo'
alias csro='with-op cursor .'
alias cdxy='codex --dangerously-bypass-approvals-and-sandbox'
alias agyy='agy --dangerously-skip-permissions'" "$(agent_shell "$work/agents/bin:$PATH" 'alias $AGENT_ALIASES')"
check "only installed agents get aliases" "cdxy agyy" "$(agent_shell "$work/agents/some" 'out=; for n in $AGENT_ALIASES; do alias "$n" > /dev/null 2>&1 && out="$out $n"; done; echo "${out# }"')"
check "cld and csr are gone" "" "$(agent_shell "$work/agents/bin:$PATH" 'alias cld csr 2> /dev/null')"
check "codex and agy never run under with-op" "" "$(agent_shell "$work/agents/bin:$PATH" 'alias | grep -E "with-op (codex|agy)"')"

# claude-a: claude with the alternate account's token in CLAUDE_CODE_OAUTH_TOKEN and its own CLAUDE_CONFIG_DIR, synced
# from the main config first: entries linked except the per-account ones, ~/.claude.json copied without its account
# keys. The token is read (never sourced) from the secrets file's last CLAUDE_A_OAUTH_TOKEN= line, or from
# CLAUDE_A_OAUTH_TOKEN in the environment, which wins. A stub `claude` prints what it got. Run through bash: the
# source file is not executable.
claude_a="$repo/dot_local/bin/executable_claude-a"
ca="$work/claude-a"
mkdir -p "$ca/bin"
printf '#!/bin/sh\necho "cfg=${CLAUDE_CONFIG_DIR##*/} token=$CLAUDE_CODE_OAUTH_TOKEN args=$* other=${OTHER_SECRET-unset}"\n' > "$ca/bin/claude"
chmod +x "$ca/bin/claude"
printf 'OTHER_SECRET=x\nCLAUDE_A_OAUTH_TOKEN=old\nexport CLAUDE_A_OAUTH_TOKEN="tok-file"\n' > "$ca/secrets.env"
claude_a_main() { # claude_a_main DIR: a main config in DIR/main and DIR/main.json
    mkdir -p "$1/main/skills" "$1/main/projects" "$1/main/sessions" "$1/main/plugins"
    echo '{}' > "$1/main/settings.json"
    echo x > "$1/main/.credentials.json"
    echo x > "$1/main/policy-limits.json"
    echo x > "$1/main/daemon.lock"
    echo '{"oauthAccount":{"accountUuid":"MAIN"},"cachedUsageUtilization":1,"orgModelDefaultCache":1,"theme":"dark","mcpServers":{"m":{}},"projects":{"/p":{"hasTrustDialogAccepted":true}}}' > "$1/main.json"
}
claude_a_run() { # claude_a_run DIR VAR=VALUE... -- ARGS...: claude-a against the main config in DIR
    local dir="$1"
    shift
    local vars=()
    while [[ "$1" != -- ]]; do vars+=("$1"); shift; done
    shift
    env -u CLAUDE_A_OAUTH_TOKEN -u CLAUDE_CODE_OAUTH_TOKEN -u ANTHROPIC_API_KEY -u ANTHROPIC_AUTH_TOKEN \
        PATH="$ca/bin:$PATH" CLAUDE_A_SECRETS_FILE="$ca/secrets.env" CLAUDE_A_MAIN_DIR="$dir/main" \
        CLAUDE_A_MAIN_JSON="$dir/main.json" CLAUDE_A_CONFIG_DIR="$dir/alt" CLAUDE_A_SETTINGS="$ca/missing" \
        CLAUDE_A_MCP_CONFIG="$ca/missing" ${vars[@]+"${vars[@]}"} bash "$claude_a" "$@"
}
claude_a_main "$ca/run"
check "claude-a runs claude in its own config with the secrets file's token and every argument" \
    "cfg=alt token=tok-file args=--resume fix the bug other=unset" "$(claude_a_run "$ca/run" -- --resume "fix the bug" 2>&1)"
check "claude-a prefers CLAUDE_A_OAUTH_TOKEN from the environment" "cfg=alt token=tok-env args=-p hi other=unset" \
    "$(claude_a_run "$ca/run" CLAUDE_A_OAUTH_TOKEN=tok-env -- -p hi 2>&1)"
claude_a_out="$(claude_a_run "$ca/run" CLAUDE_A_SECRETS_FILE="$ca/missing" -- 2>&1)" && claude_a_rc=0 || claude_a_rc=$?
check "claude-a without a login or token fails before running claude" "1 claude-a: no login or token." \
    "$claude_a_rc ${claude_a_out%% Sign*}"
check "claude-a warns when an API key outranks its token" "yes" \
    "$(claude_a_run "$ca/run" ANTHROPIC_API_KEY=k -- 2>&1 | grep -q 'warning: ANTHROPIC_API_KEY is set' && echo yes)"
# Its own extras: plugins (--settings=) and MCP servers (--mcp-config=) for claude-a only, in the = form so a
# subcommand after them stays a subcommand; each only when its file exists.
echo '{}' > "$ca/extra-settings.json"
echo '{}' > "$ca/extra-mcp.json"
check "claude-a passes its own settings and MCP servers before the arguments" \
    "cfg=alt token=tok-file args=--settings=$ca/extra-settings.json --mcp-config=$ca/extra-mcp.json mcp list other=unset" \
    "$(claude_a_run "$ca/run" CLAUDE_A_SETTINGS="$ca/extra-settings.json" CLAUDE_A_MCP_CONFIG="$ca/extra-mcp.json" -- mcp list 2>&1)"
check "claude-a passes only the extras that exist" "cfg=alt token=tok-file args=--mcp-config=$ca/extra-mcp.json -p hi other=unset" \
    "$(claude_a_run "$ca/run" CLAUDE_A_MCP_CONFIG="$ca/extra-mcp.json" -- -p hi 2>&1)"
claude_a_main "$ca/login"
claude_a_run "$ca/login" -- --sync 2> /dev/null
jq '.oauthAccount = {"accountUuid":"ALT"}' "$ca/login/alt/.claude.json" > "$ca/t"
mv "$ca/t" "$ca/login/alt/.claude.json"
check "claude-a uses its own login when it has one, never a token" "cfg=alt token= args=-p hi other=unset" \
    "$(claude_a_run "$ca/login" CLAUDE_CODE_OAUTH_TOKEN=inherited CLAUDE_A_SECRETS_FILE="$ca/missing" -- -p hi 2>&1)"
check "claude-a keeps its own login across syncs" '"ALT"' \
    "$(claude_a_run "$ca/login" -- --sync 2> /dev/null; jq -c .oauthAccount.accountUuid "$ca/login/alt/.claude.json")"
# shellcheck disable=SC2012 # a scratch folder of fixed names: ls lists it plainly
check "claude-a links shared entries, never the per-account ones" \
    ".claude.json .sync-mcp.json .sync.jq plugins@ projects@ settings.json@ skills@" \
    "$(cd "$ca/run/alt" && for f in $(ls -A | LC_ALL=C sort); do [[ -L "$f" ]] && f="$f@"; printf '%s ' "$f"; done | sed 's/ $//')"
check "claude-a copies ~/.claude.json without its account keys" \
    '{"mcpServers":{"m":{}},"projects":{"/p":{"hasTrustDialogAccepted":true}},"theme":"dark"}' "$(jq -cS . "$ca/run/alt/.claude.json")"
check "claude-a keeps its .claude.json private" "600" \
    "$(stat -c %a "$ca/run/alt/.claude.json" 2> /dev/null || stat -f %Lp "$ca/run/alt/.claude.json")"

# Later syncs: main changes follow, the alternate account's own account keys, projects and MCP servers stay, a
# server removed from the main file goes, its own entry where a link now belongs moves to .pre-link, a link to a
# removed entry goes, and a sync with nothing new only reads.
claude_a_main "$ca/sync"
claude_a_run "$ca/sync" -- --sync 2> /dev/null
jq '.oauthAccount = {"accountUuid":"ALT"} | .projects["/q"] = {"hasTrustDialogAccepted":true} | .mcpServers.own = {}' \
    "$ca/sync/alt/.claude.json" > "$ca/t"
mv "$ca/t" "$ca/sync/alt/.claude.json"
jq '.theme = "light" | .mcpServers = {"n":{}}' "$ca/sync/main.json" > "$ca/t"
mv "$ca/t" "$ca/sync/main.json"
mkdir "$ca/sync/alt/agents" "$ca/sync/main/agents"
rmdir "$ca/sync/main/plugins"
check "claude-a --sync prints each command it runs" "mkdir mv ln rm jq mv jq" \
    "$(claude_a_run "$ca/sync" -- --sync 2>&1 | awk '{printf "%s%s", sep, $2; sep=" "}')"
check "claude-a merges .claude.json: main settings, its own account keys, projects and MCP servers" \
    '{"mcpServers":{"n":{},"own":{}},"oauthAccount":{"accountUuid":"ALT"},"projects":{"/p":{"hasTrustDialogAccepted":true},"/q":{"hasTrustDialogAccepted":true}},"theme":"light"}' \
    "$(jq -cS . "$ca/sync/alt/.claude.json")"
# shellcheck disable=SC2012 # a scratch folder of fixed names: ls lists it plainly
check "claude-a keeps its own entry aside before linking" "agents yes" \
    "$(ls "$ca/sync/alt/.pre-link" | sed 's/\..*//') $([[ -L "$ca/sync/alt/agents" && ! -e "$ca/sync/alt/plugins" ]] && echo yes)"
ln -s "$ca/nowhere" "$ca/sync/main/dangling"
check "claude-a --sync with nothing new only reads, and skips a link to nothing" "jq" \
    "$(claude_a_run "$ca/sync" -- --sync 2>&1 | awk '{printf "%s%s", sep, $2; sep=" "}')"
claude_a_main "$ca/dry"
check "claude-a --sync --dry-run prints and changes nothing" "mkdir ln ln ln ln printf echo jq mv jq absent" \
    "$(claude_a_run "$ca/dry" -- --sync --dry-run 2>&1 | awk '{printf "%s ", $2}')$([[ -e "$ca/dry/alt" ]] || echo absent)"

tty_check "claude-a echoes its commands, never the token" "→ jq --slurpfile a $ca/run/alt/.claude.json --slurpfile p $ca/run/alt/.sync-mcp.json -f $ca/run/alt/.sync.jq $ca/run/main.json > $ca/run/alt/.claude.json.sync
→ CLAUDE_CONFIG_DIR=$ca/run/alt claude --resume  (CLAUDE_CODE_OAUTH_TOKEN = CLAUDE_A_OAUTH_TOKEN from $ca/secrets.env)
cfg=alt token=tok-file args=--resume other=unset" "$work" env -u CLAUDE_A_OAUTH_TOKEN PATH="$ca/bin:$PATH" \
    CLAUDE_A_SECRETS_FILE="$ca/secrets.env" CLAUDE_A_MAIN_DIR="$ca/run/main" CLAUDE_A_MAIN_JSON="$ca/run/main.json" \
    CLAUDE_A_CONFIG_DIR="$ca/run/alt" CLAUDE_A_SETTINGS="$ca/missing" CLAUDE_A_MCP_CONFIG="$ca/missing" bash "$claude_a" --resume

# with-op prints the command it runs, to a terminal only (the two checks above capture stderr and see nothing).
mkdir -p "$work/no-secrets"
op_p="PATH=$work/with-op/bin:$PATH"
op_line="→ op run --no-masking --environment env111 --environment env222 -- true"
stub_line="run --no-masking --environment env111 --environment env222 -- true"
tty_check "with-op echoes the op run command (bash)" "$op_line
$stub_line" "$work/with-op" env "$op_p" bash -c 'source "$0"; with-op true' "$repo/dot_aliases"
if command -v zsh > /dev/null 2>&1; then
    tty_check "with-op echoes the op run command (zsh EXTENDED_GLOB)" "$op_line
$stub_line" "$work/with-op" env "$op_p" zsh -fc 'setopt EXTENDED_GLOB; source "$0"; with-op true' "$repo/dot_aliases"
fi
tty_check "with-op says when no secrets load" "→ echo hi  (no .op-env or .env: no secrets)
hi" "$work/no-secrets" bash -c 'source "$0"; with-op echo hi' "$repo/dot_aliases"
tty_check "with-op quotes arguments with spaces" "$op_line fix\\ the\\ bug
$stub_line fix the bug" "$work/with-op" env "$op_p" bash -c 'source "$0"; with-op true "fix the bug"' "$repo/dot_aliases"
check "with-op passes the exit status through" 1 \
    "$(cd "$work/no-secrets" && bash -c 'source "$0"; with-op false; echo $?' "$repo/dot_aliases" 2>&1)"

# tat prints the tmux command it runs, to a terminal only.
mkdir -p "$work/tat/bin" "$work/tat/my.app"
printf '#!/bin/sh\nif [ "$1" = has-session ]; then exit "${STUB_TMUX_HAS:-1}"; fi\necho "tmux $*"\n' > "$work/tat/bin/tmux"
chmod +x "$work/tat/bin/tmux"
tat_dir="$work/tat/my.app"; tat="$repo/dot_local/bin/executable_tat"; tp="PATH=$work/tat/bin:$PATH"
check "tat is silent off a terminal" "tmux new-session -As my-app" "$(cd "$tat_dir" && env -u TMUX "$tp" sh "$tat" 2>&1)"
tty_check "tat echoes outside tmux" "→ tmux new-session -As my-app
tmux new-session -As my-app" "$tat_dir" env -u TMUX "$tp" sh "$tat"
tty_check "tat echoes create and switch inside tmux" "→ tmux new-session -Ad -s my-app
tmux new-session -Ad -s my-app
→ tmux switch-client -t my-app
tmux switch-client -t my-app" "$tat_dir" env TMUX=x STUB_TMUX_HAS=1 "$tp" sh "$tat"
check "tat is valid sh" "" "$(sh -n "$tat" 2>&1)"

# dkill prints each docker compose down it runs, to a terminal only.
mkdir -p "$work/dkill/bin" "$work/dkill/api" "$work/dkill/web" "$work/dkill/docs" "$work/dkill/my svc"
touch "$work/dkill/api/docker-compose.yml" "$work/dkill/web/docker-compose.yaml" "$work/dkill/my svc/docker-compose.yml"
printf '#!/bin/sh\necho "docker $* in $(basename "$PWD")"\n' > "$work/dkill/bin/docker"
chmod +x "$work/dkill/bin/docker"
dkill_out="docker compose down in api
docker compose down in my svc
docker compose down in web"
dp="PATH=$work/dkill/bin:$PATH"
check "dkill is silent off a terminal" "$dkill_out" \
    "$(cd "$work/dkill" && env "$dp" bash -c 'source "$0"; dkill' "$repo/dot_aliases" 2>&1)"
dkill_tty="→ (cd api/ && docker compose down)
docker compose down in api
→ (cd my\\ svc/ && docker compose down)
docker compose down in my svc
→ (cd web/ && docker compose down)
docker compose down in web"
tty_check "dkill echoes each folder (bash)" "$dkill_tty" "$work/dkill" env "$dp" bash -c 'source "$0"; dkill' "$repo/dot_aliases"
if command -v zsh > /dev/null 2>&1; then
    tty_check "dkill echoes each folder (zsh EXTENDED_GLOB)" "$dkill_tty" "$work/dkill" env "$dp" zsh -fc 'setopt EXTENDED_GLOB; source "$0"; dkill' "$repo/dot_aliases"
fi

# Omarchy setup beyond packages (.chezmoidata/omarchy.toml): dev-env runtimes and shell plugins by a run_onchange
# script, guides only reported (setup-guides). Nothing of it on other hosts.
render omarchy run_onchange_after_91_omarchy_setup.sh.tmpl > "$work/omarchy.setup"
# LunarVim's one-time link (link_lunarvim): scratch HOME, a stub lvim that logs, LVIM_SHARE pointed at a scratch dir.
sed -n '/^link_lunarvim() {/,/^}/p' "$work/omarchy.setup" > "$work/lvim.sh"
mkdir -p "$work/lv/bin" "$work/lv/share" "$work/lv/home"
printf '#!/bin/sh\necho "lvim $*" >> "$LV/log"\n' > "$work/lv/bin/lvim"
chmod +x "$work/lv/bin/lvim"
lvim_link() { LV="$work/lv" HOME="$work/lv/home" LVIM_SHARE="$work/lv/share" PATH="$work/lv/bin:$PATH" bash -c 'source "$0"; link_lunarvim' "$work/lvim.sh" 2>&1 | paste -sd'|' -; }
check "LunarVim: linked for you, commands printed, lvim run headless once" \
    "\$ mkdir -p $work/lv/home/.local/share/lunarvim|\$ ln -s $work/lv/share $work/lv/home/.local/share/lunarvim/lvim|\$ lvim --headless +qa|link|lvim --headless +qa" \
    "$(lvim_link)|$([[ -L "$work/lv/home/.local/share/lunarvim/lvim" ]] && echo link)|$(cat "$work/lv/log")"
rm -f "$work/lv/log"
check "LunarVim: already linked, nothing done" "|no-run" "$(lvim_link)|$([[ -e "$work/lv/log" ]] && echo ran || echo no-run)"
check "LunarVim: never its init-lvim.sh" 0 "$(grep -c 'init-lvim' "$work/lvim.sh")"
check "LunarVim: the setup script reaches the link (before its exit 0)" yes \
    "$(awk '/^    link_lunarvim$/ { call = NR } /^exit 0$/ { ex = NR } END { print (call && ex && call < ex) ? "yes" : "no" }' "$work/omarchy.setup")"
mkdir -p "$work/lv/home2/.local/share/lunarvim" && ln -s "$work/lv/missing" "$work/lv/home2/.local/share/lunarvim/lvim"
check "LunarVim: a dangling link counts as linked (no ln error)" "" \
    "$(LV="$work/lv" HOME="$work/lv/home2" LVIM_SHARE="$work/lv/share" PATH="$work/lv/bin:$PATH" bash -c 'source "$0"; link_lunarvim' "$work/lvim.sh" 2>&1)"

check "omarchy setup script is valid bash" "" "$(bash -n "$work/omarchy.setup" 2>&1)"
check "omarchy setup adds the three shell plugins" 3 "$(grep -cE '^    if omarchy plugin add "https://github.com/[^"]+" --yes; then$' "$work/omarchy.setup")"
check "omarchy setup turns off Omarchy's display widget for monitor-layout" 1 "$(grep -c 'omarchy plugin disable "omarchy.monitor"' "$work/omarchy.setup")"
check "omarchy setup installs dev-env only from a terminal" 1 "$(grep -c '^elif \[\[ -t 0 && -t 1 \]\]; then$' "$work/omarchy.setup")"
check "omarchy setup never applies guides" 0 "$(grep -cE 'apply\.sh' "$work/omarchy.setup")"
check "omarchy setup never installs a global python (dev-env go only)" 'for lang in "go" ; do' "$(grep '^for lang in' "$work/omarchy.setup")"
check "omarchy requirement check warns about a global mise Python" 1 "$(render omarchy run_after_99_assert_requirements.sh.tmpl | grep -c 'Fix: mise unuse -g --no-prune python')"
for host in darwin intel arch ubuntu; do
    check "$host gets no Omarchy setup script" "" "$(render "$host" run_onchange_after_91_omarchy_setup.sh.tmpl | tr -d '[:space:]')"
    check "$host gets no setup-guides" no "$(manages "$host" .local/bin/setup-guides)"
    check "$host requirement check has no Omarchy setup" 0 "$(render "$host" run_after_99_assert_requirements.sh.tmpl | grep -c 'setup-guides')"
done
check "omarchy gets setup-guides" yes "$(manages omarchy .local/bin/setup-guides)"
render omarchy dot_local/bin/executable_setup-guides.tmpl > "$work/setup-guides"
check "setup-guides is valid bash" "" "$(bash -n "$work/setup-guides" 2>&1)"
check "setup-guides lists the guides" 'guides=("zsh" "terminals-clipboard" "wave-keys" "window-rescue" "window-keys" "caps-prefix" "desktop-keys" )' "$(grep '^guides=' "$work/setup-guides")"
check "omarchy requirement check reports guides with setup-guides apply" 1 "$(render omarchy run_after_99_assert_requirements.sh.tmpl | grep -c 'Fix: setup-guides apply')"
check "omarchy packages include omarchy-zsh" 1 "$(render omarchy run_onchange_before_00_install_packages.sh.tmpl | grep -c '"omarchy-zsh"')"

# Ghostty's terminfo (xterm-ghostty) on every host: compiled from terminfo/ unless the system has its own copy.
for host in $hosts; do
    render "$host" run_onchange_after_92_ghostty_terminfo.sh.tmpl > "$work/$host.terminfo.sh"
    check "$host terminfo script is valid bash" "" "$(bash -n "$work/$host.terminfo.sh" 2>&1)"
    check "$host terminfo script carries the whole description" "$(grep -cv '^#' terminfo/xterm-ghostty.terminfo)" \
        "$(sed -n "/^cat > \"\$src\" << 'TERMINFO_EOF'$/,/^TERMINFO_EOF$/p" "$work/$host.terminfo.sh" | grep -cv -e '^#' -e 'TERMINFO_EOF')"
    check "$host terminfo script leaves a system copy alone" 1 "$(grep -c 'env -u TERMINFO -u TERMINFO_DIRS HOME=/nonexistent infocmp xterm-ghostty' "$work/$host.terminfo.sh")"
    check "$host does not deploy terminfo/" 0 "$(grep -c '^terminfo' "$work/$host.managed")"
    check "$host requirement check looks for xterm-ghostty" 1 "$(render "$host" run_after_99_assert_requirements.sh.tmpl | grep -c '^if infocmp xterm-ghostty > /dev/null 2>&1; then$')"
done
check "terminfo script re-runs when the description changes" 1 \
    "$(grep -c '^# terminfo hash: {{ include "terminfo/xterm-ghostty.terminfo" | sha256sum }}$' run_onchange_after_92_ghostty_terminfo.sh.tmpl)"
if command -v tic > /dev/null 2>&1; then
    ti="$work/terminfo"
    tic -x -o "$ti" terminfo/xterm-ghostty.terminfo 2> /dev/null
    check "terminfo/xterm-ghostty.terminfo compiles (256 colours)" 256 "$(TERMINFO="$ti" TERM=xterm-ghostty tput colors 2>&1)"
fi

# iTerm2 shell integration: macOS ~/.zshrc only, loaded from the app, only in iTerm2 and not in SSH sessions.
check "darwin ~/.zshrc loads iTerm2 shell integration only in iTerm2" 1 "$(grep -c 'TERM_PROGRAM:-}" == iTerm.app || "${LC_TERMINAL:-}" == iTerm2 ) && -z "${SSH_CONNECTION:-}"' "$work/darwin.zshrc")"
for host in omarchy arch ubuntu; do
    check "$host ~/.zshrc has no iTerm2 shell integration" 0 "$(grep -c 'iterm2_shell_integration' "$work/$host.zshrc")"
done

# herdr opens zsh in new panes on every host.
check "darwin herdr default shell is /bin/zsh" 1 "$(render darwin dot_config/herdr/config.toml.tmpl | grep -cx 'default_shell = "/bin/zsh"')"
check "omarchy herdr default shell is /usr/bin/zsh" 1 "$(render omarchy dot_config/herdr/config.toml.tmpl | grep -cx 'default_shell = "/usr/bin/zsh"')"

# New Omarchy machine: one bootstrap command (bootstrap/omarchy.sh), kept in the repository, never deployed to $HOME.
for host in $hosts; do
    check "$host does not deploy bootstrap/" 0 "$(grep -c '^bootstrap' "$work/$host.managed")"
done
check "bootstrap/omarchy.sh is valid bash" "" "$(bash -n bootstrap/omarchy.sh 2>&1)"
if command -v shellcheck > /dev/null 2>&1; then
    check "bootstrap/omarchy.sh passes shellcheck" "" "$(shellcheck -S warning bootstrap/omarchy.sh 2>&1)"
fi
for b in omarchy macos; do
    check "bootstrap/$b.sh reads the installer first and stops loudly without it, or when the clone fails" "1 1 1" \
        "$(grep -cF 'installer="$(git --git-dir="$HOME/.cfg" show HEAD:guides/install.sh 2> /dev/null)" || die' bootstrap/$b.sh) $(grep -cF 'run git clone --bare "$CFG_SSH" "$HOME/.cfg" || die' bootstrap/$b.sh) $(grep -cF 'bash <(printf '"'"'%s\n'"'"' "$installer") || echo "    The installer reported a step that failed (above); fix it, then run this bootstrap again."' bootstrap/$b.sh)"
done
check "bootstrap/omarchy.sh prints its GitHub test login (it writes known_hosts)" 1 \
    "$(grep -cF "echo '    \$ ssh -o StrictHostKeyChecking=accept-new -T git@github.com'" bootstrap/omarchy.sh)"
check "bootstrap/omarchy.sh section comments match its step numbers" "1 1" \
    "$(grep -c '^# 5\. Remote disk unlock' bootstrap/omarchy.sh) $(grep -c '^# 6\. Summary' bootstrap/omarchy.sh)"
check "bootstrap/omarchy.sh prints the installer line readably (not /dev/fd)" 1 \
    "$(grep -cF "printf '    \$ bash <(git --git-dir=%s/.cfg show HEAD:guides/install.sh)" bootstrap/omarchy.sh)"
check "bootstrap/omarchy.sh prints each command it runs (run helper)" "1 1 1" \
    "$(grep -c '^run() {' bootstrap/omarchy.sh) $(grep -c '^run omarchy pkg add chezmoi git$' bootstrap/omarchy.sh) $(grep -c '^    run git clone --bare' bootstrap/omarchy.sh)"
check "bootstrap/omarchy.sh leaves the .cfg settings and guides to the installer" 0 \
    "$(grep -cE 'setup-guides" apply|config status.showUntrackedFiles|set-upstream-to' bootstrap/omarchy.sh)"
# New Mac: bootstrap/macos.sh, run with stand-ins (uname, brew, chezmoi, ssh, git, ssh-key-remember)
# in a scratch HOME; BREW_PREFIX points at a scratch Homebrew; BOOTSTRAP_ASSUME_TTY stands in for a terminal.
check "bootstrap/macos.sh is valid bash" "" "$(bash -n bootstrap/macos.sh 2>&1)"
if command -v shellcheck > /dev/null 2>&1; then
    check "bootstrap/macos.sh passes shellcheck" "" "$(shellcheck -S warning bootstrap/macos.sh 2>&1)"
fi
bm="$work/bm"
bm_reset() { # bm_reset [nokey]: a Mac with Homebrew and its chezmoi, and ~/.ssh with the key unless nokey
    rm -rf "$bm"; mkdir -p "$bm/bin" "$bm/home/.local/bin" "$bm/brew/bin"
    [[ "${1:-}" == nokey ]] || { mkdir -p "$bm/home/.ssh"; touch "$bm/home/.ssh/id_rsa"; }
    printf '#!/bin/sh\necho "chezmoi $*" >> "$BM/log"\nmkdir -p "$HOME/.local/share/chezmoi/.git"\n' > "$bm/chezmoi"
    cp "$bm/chezmoi" "$bm/brew/bin/chezmoi"
    # brew shellenv puts the scratch Homebrew first; brew install chezmoi installs the stand-in.
    printf '#!/bin/sh\ncase "$1" in\n  shellenv) printf "export PATH=%s/brew/bin:\\$PATH\\n" ;;\n  install) echo "brew $*" >> "$BM/log"; cp "$BM/chezmoi" "$BM/brew/bin/chezmoi" ;;\nesac\n' "$bm" > "$bm/brew/bin/brew"
    printf '#!/bin/sh\ncase "$1" in -s) echo "${UNAME_S:-Darwin}" ;; -m) echo "${UNAME_M:-arm64}" ;; esac\n' > "$bm/bin/uname"
    printf '#!/bin/sh\n[ -n "${GH_REJECT:-}" ] && { echo "git@github.com: Permission denied (publickey)."; exit 255; }\necho "Hi! You'"'"'ve successfully authenticated, but GitHub does not provide shell access."\n' > "$bm/bin/ssh"
    printf '#!/bin/sh\necho "ssh-key-remember" >> "$BM/log"\n' > "$bm/home/.local/bin/ssh-key-remember"
    cat > "$bm/bin/git" << 'EOF_GIT'
#!/bin/bash
case " $* " in
  *" show HEAD:guides/install.sh "*) echo 'echo "installer ran" >> "$BM/log"' ;;
  *" clone --bare "*) echo "git $*" >> "$BM/log"; mkdir -p "$HOME/.cfg" ;;
  *) echo "git $*" >> "$BM/log" ;;
esac
EOF_GIT
    chmod +x "$bm/bin/"* "$bm/chezmoi" "$bm/brew/bin/"* "$bm/home/.local/bin/ssh-key-remember"
}
# shellcheck disable=SC2119,SC2120 # macboot passes its own arguments on; most calls have none
macboot() { BM="$bm" HOME="$bm/home" BREW_PREFIX="$bm/brew" PATH="$bm/bin:/usr/bin:/bin" bash bootstrap/macos.sh "$@" 2>&1; echo "exit=$?"; }
bm_reset
check "bootstrap/macos.sh on an Intel Mac stops, pointing to INTEL_MACS.md, nothing run" "1|exit=1|no-log" \
    "$(UNAME_M=x86_64 BOOTSTRAP_ASSUME_TTY=1 macboot | grep -c 'docs/INTEL_MACS.md')|$(UNAME_M=x86_64 BOOTSTRAP_ASSUME_TTY=1 macboot | tail -1)|$([[ -e "$bm/log" ]] && echo logged || echo no-log)"
check "bootstrap/macos.sh off macOS stops" "exit=1" "$(UNAME_S=Linux BOOTSTRAP_ASSUME_TTY=1 macboot | tail -1)"
bm_reset nokey
check "bootstrap/macos.sh without the SSH key: stops before chezmoi, naming the copy command, nothing run" "1|exit=1|no-log" \
    "$(BOOTSTRAP_ASSUME_TTY=1 macboot > "$bm/out"; grep -c 'install -m 600 <copy>/id_rsa' "$bm/out")|$(tail -1 "$bm/out")|$([[ -e "$bm/log" ]] && echo logged || echo no-log)"
# A new Mac has no ~/.ssh: the scp hint copies into it, so it must exist (700) when the script stops for the key.
check "bootstrap/macos.sh without the SSH key: ~/.ssh is there for the scp hint, mode 700" "700" \
    "$(stat -c %a "$bm/home/.ssh" 2> /dev/null || stat -f %Lp "$bm/home/.ssh" 2> /dev/null || echo missing)"
bm_reset
check "bootstrap/macos.sh when GitHub refuses the key: stops, and the dotfiles remote stays https (a re-run can still pull)" "0|exit=1" \
    "$(GH_REJECT=1 BOOTSTRAP_ASSUME_TTY=1 macboot > "$bm/out"; grep -c 'remote set-url' "$bm/log")|$(tail -1 "$bm/out")"
bm_reset
BOOTSTRAP_ASSUME_TTY=1 macboot > "$bm/out"
check "bootstrap/macos.sh: chezmoi, passphrase, SSH remote (after GitHub accepts the key), .cfg clone, installer, in that order" \
    "chezmoi|ssh-key-remember|git -C|git clone --bare|installer ran|chezmoi|exit=0" \
    "$(cut -d' ' -f1-2 "$bm/log" | sed -E 's/^(chezmoi|ssh-key-remember|installer ran).*/\1/; s/^git (-C|clone).*/git \1/; s/^git clone$/git clone --bare/' | paste -sd'|' -)|$(tail -1 "$bm/out")"
check "bootstrap/macos.sh prints each command before it runs" "1 1 1 1 1" \
    "$(grep -c '^    \$ ssh -o StrictHostKeyChecking=accept-new -T git@github.com' "$bm/out") $(grep -c '^    \$ git -C .* remote set-url origin git@github.com:simars/dotfiles.git' "$bm/out") $(grep -c '^    \$ .*ssh-key-remember' "$bm/out") $(grep -c '^    \$ git clone --bare git@github.com:simars/.cfg.git' "$bm/out") $(grep -c '^    \$ bash <(git --git-dir=.*/.cfg show HEAD:guides/install.sh)' "$bm/out")"
# Homebrew's installer installs the Command Line Tools itself; chezmoi comes from Homebrew, so brew upgrade keeps it
# current (get.chezmoi.io's copy in ~/.local/bin never updated).
check "bootstrap/macos.sh leaves the Command Line Tools to Homebrew and never downloads chezmoi itself" "0 0" \
    "$(grep -c 'xcode-select' bootstrap/macos.sh) $(grep -c 'curl -fsLS get.chezmoi.io' bootstrap/macos.sh)"
bm_reset
rm "$bm/brew/bin/chezmoi"
BOOTSTRAP_ASSUME_TTY=1 macboot > "$bm/out"
check "bootstrap/macos.sh without Homebrew's chezmoi: brew install chezmoi first (printed), then chezmoi init" \
    "brew install chezmoi|chezmoi init --apply https://github.com/simars/dotfiles.git|1|exit=0" \
    "$(sed -n 1,2p "$bm/log" | paste -sd'|' -)|$(grep -c '^    \$ brew install chezmoi$' "$bm/out")|$(tail -1 "$bm/out")"
bm_reset
printf '#!/bin/sh\necho "old chezmoi $*" >> "$BM/log"\n' > "$bm/home/.local/bin/chezmoi"; chmod +x "$bm/home/.local/bin/chezmoi"
check "bootstrap/macos.sh on a Mac with the old bootstrap's ~/.local/bin/chezmoi: runs Homebrew's" "0" \
    "$(BOOTSTRAP_ASSUME_TTY=1 macboot > /dev/null; grep -c '^old chezmoi' "$bm/log")"
bm_reset
check "bootstrap/macos.sh without a terminal lists the steps and changes nothing" "no-log|exit=0|1" \
    "$(macboot < /dev/null > "$bm/out"; [[ -e "$bm/log" ]] && echo logged || echo no-log)|$(tail -1 "$bm/out")|$(grep -c 'run it in a terminal' "$bm/out")"
check "bootstrap refuses to run without a terminal" 1 "$(bash bootstrap/omarchy.sh < /dev/null > /dev/null 2>&1; echo $?)"
# New Omarchy machine: bootstrap/omarchy.sh, run with stand-ins (omarchy, chezmoi, ssh, git, ssh-key-remember,
# setup-guides, the remote-unlock guide) in a scratch HOME; OS_RELEASE is a scratch /etc/os-release and
# BOOTSTRAP_ASSUME_TTY stands in for a terminal.
ob="$work/ob"
ob_reset() { # ob_reset [nokey]: an Omarchy machine, with ~/.ssh and the key unless nokey
    rm -rf "$ob"; mkdir -p "$ob/bin" "$ob/home/.local/bin" "$ob/home/guides/omarchy/remote-disk-unlock"
    [[ "${1:-}" == nokey ]] || { mkdir -p "$ob/home/.ssh"; touch "$ob/home/.ssh/id_rsa"; }
    printf 'NAME="Omarchy"\nID=omarchy\n' > "$ob/os-release"
    printf '#!/bin/sh\necho "omarchy $*" >> "$OB/log"\n' > "$ob/bin/omarchy"
    printf '#!/bin/sh\necho "chezmoi $*" >> "$OB/log"\nmkdir -p "$HOME/.local/share/chezmoi/.git"\n' > "$ob/bin/chezmoi"
    printf '#!/bin/sh\n[ -n "${GH_REJECT:-}" ] && { echo "git@github.com: Permission denied (publickey)."; exit 255; }\necho "Hi! You'"'"'ve successfully authenticated, but GitHub does not provide shell access."\n' > "$ob/bin/ssh"
    cat > "$ob/bin/git" << 'EOF_GIT'
#!/bin/bash
case " $* " in
  *" show HEAD:guides/install.sh "*) echo 'echo "installer ran" >> "$OB/log"' ;;
  *" clone --bare "*) echo "git $*" >> "$OB/log"; mkdir -p "$HOME/.cfg" ;;
  *) echo "git $*" >> "$OB/log" ;;
esac
EOF_GIT
    printf '#!/bin/sh\necho "ssh-key-remember" >> "$OB/log"\n' > "$ob/home/.local/bin/ssh-key-remember"
    printf '#!/bin/sh\necho "setup-guides $*" >> "$OB/log"\n' > "$ob/home/.local/bin/setup-guides"
    printf '#!/bin/sh\necho "remote-unlock apply" >> "$OB/log"\n' > "$ob/home/guides/omarchy/remote-disk-unlock/apply.sh"
    chmod +x "$ob/bin/"* "$ob/home/.local/bin/"* "$ob/home/guides/omarchy/remote-disk-unlock/apply.sh"
}
# shellcheck disable=SC2119,SC2120 # omboot passes its own arguments on; most calls have none
omboot() { OB="$ob" HOME="$ob/home" OS_RELEASE="$ob/os-release" BOOTSTRAP_ASSUME_TTY=1 PATH="$ob/bin:/usr/bin:/bin" bash bootstrap/omarchy.sh "$@" 2>&1; echo "exit=$?"; }
ob_log() { cut -d' ' -f1-2 "$ob/log" | sed -E 's/^(chezmoi (init|apply|update)|ssh-key-remember|installer ran|remote-unlock apply|setup-guides).*/\1/; s/^git (-C|clone).*/git \1/' | paste -sd'|' -; }
ob_reset
check "bootstrap/omarchy.sh on Omarchy without a terminal stops at that check, nothing run" "1|exit=1|no-log" \
    "$(OB="$ob" HOME="$ob/home" OS_RELEASE="$ob/os-release" PATH="$ob/bin:/usr/bin:/bin" bash bootstrap/omarchy.sh < /dev/null > "$ob/out" 2>&1; echo "exit=$?" >> "$ob/out"; grep -c 'run it in a terminal' "$ob/out")|$(tail -1 "$ob/out")|$([[ -e "$ob/log" ]] && echo logged || echo no-log)"
check "bootstrap/omarchy.sh off Omarchy stops, nothing run" "1|exit=1|no-log" \
    "$(printf 'ID=arch\n' > "$ob/os-release"; omboot > "$ob/out"; grep -c 'this is not Omarchy' "$ob/out")|$(tail -1 "$ob/out")|$([[ -e "$ob/log" ]] && echo logged || echo no-log)"
ob_reset nokey
omboot > "$ob/out"
check "bootstrap/omarchy.sh without the SSH key: chezmoi first, then stops naming the copy command" \
    "omarchy pkg|chezmoi init|1|exit=1" "$(ob_log)|$(grep -c 'install -m 600 <copy>/id_rsa' "$ob/out")|$(tail -1 "$ob/out")"
check "bootstrap/omarchy.sh without the SSH key: ~/.ssh is there for the scp hint, mode 700" "700" \
    "$(stat -c %a "$ob/home/.ssh" 2> /dev/null || stat -f %Lp "$ob/home/.ssh" 2> /dev/null || echo missing)"
ob_reset
check "bootstrap/omarchy.sh when GitHub refuses the key: stops, and the dotfiles remote stays https" "0|exit=1" \
    "$(GH_REJECT=1 omboot > "$ob/out"; grep -c 'remote set-url' "$ob/log")|$(tail -1 "$ob/out")"
ob_reset
omboot > "$ob/out"
check "bootstrap/omarchy.sh: packages, chezmoi, passphrase, SSH remote, .cfg clone, installer, apply, guides, in that order" \
    "omarchy pkg|chezmoi init|ssh-key-remember|git -C|git clone|installer ran|chezmoi apply|setup-guides|exit=0|1" \
    "$(ob_log)|$(tail -1 "$ob/out")|$(grep -c 'Remote disk unlock: skipped' "$ob/out")"
rm -f "$ob/log"
check "bootstrap/omarchy.sh run again: chezmoi update, no second clone; --with-remote-unlock runs that guide" \
    "omarchy pkg|chezmoi update|ssh-key-remember|git -C|installer ran|remote-unlock apply|chezmoi apply|setup-guides|exit=0" \
    "$(omboot --with-remote-unlock > "$ob/out"; ob_log)|$(tail -1 "$ob/out")"
check "omarchy setup runs the Tailscale and 1Password installers" 2 "$(grep -cE '^        omarchy install service (tailscale|1password) ' "$work/omarchy.setup")"
check "omarchy packages include the declared apps" 6 "$(render omarchy run_onchange_before_00_install_packages.sh.tmpl | grep -oE '"(chezmoi|claude-desktop|cursor-bin|google-chrome|slack-desktop|visual-studio-code-bin)"' | sort -u | wc -l | tr -d ' ')"

# kitty and Ghostty: copy on select everywhere, Option as Alt on macOS, as one-key edits of the apps' own files; the
# Herdr desktop app gets Option as Alt on macOS. Macs and Omarchy only (where they are installed).
for host in darwin omarchy; do
    check "$host manages kitty.conf" yes "$(manages "$host" .config/kitty/kitty.conf)"
    check "$host manages Ghostty's config" yes "$(manages "$host" .config/ghostty/config)"
done
for host in arch ubuntu; do
    check "$host leaves kitty and Ghostty alone" "no no" "$(manages "$host" .config/kitty/kitty.conf) $(manages "$host" .config/ghostty/config)"
done
check "darwin manages the Herdr app's settings" yes "$(manages darwin .config/herdr-app/settings.json)"
check "omarchy leaves the Herdr app's settings alone" no "$(manages omarchy .config/herdr-app/settings.json)"
# Hammerspoon's window rescue (Cmd+Ctrl+U): every Mac, no Linux host.
for host in darwin intel; do
    check "$host manages Hammerspoon's window rescue" "yes yes" "$(manages "$host" .hammerspoon/init.lua) $(manages "$host" .hammerspoon/window_rescue.lua)"
done
for host in omarchy arch ubuntu debian; do
    check "$host leaves ~/.hammerspoon alone" no "$(manages "$host" .hammerspoon/init.lua)"
done
check "darwin installs the hand-installed apps and gh with Homebrew" 7 \
    "$(render darwin run_onchange_before_00_install_packages.sh.tmpl | grep -cxE 'cask "(1password|claude|google-chrome|slack|visual-studio-code|cursor)"|brew "gh"')"
# Adopting apps already in /Applications (adopt-casks.sh): a stub brew logs its arguments; APPS_DIR is a scratch folder.
ad="$work/adopt"
mkdir -p "$ad/bin" "$ad/Applications"
printf '#!/bin/sh\n[ "$1" = list ] && { cat "$AD/brew-has" 2>/dev/null; exit 0; }\necho "$*" >> "$AD/brew-log"\n' > "$ad/bin/brew"
chmod +x "$ad/bin/brew"
render darwin run_onchange_before_00_install_packages.sh.tmpl > /dev/null
chezmoi --override-data "$(host_data darwin)" execute-template '{{ template "adopt-casks.sh" . }}' > "$ad/adopt.sh" 2>&1
adopt() { AD="$ad" PATH="$ad/bin:$PATH" bash -c 'source "$0"; adopt_casks "$1"; echo "skipped=[$skipped_casks]"' "$ad/adopt.sh" "$ad/Applications" 2>&1 | paste -sd'|' -; }
mkdir -p "$ad/Applications/Google Chrome.app/Contents"
check "adopt: a hand-installed app is adopted, its command printed first" \
    '$ brew install --cask --adopt google-chrome|skipped=[]|install --cask --adopt google-chrome' "$(adopt)|$(cat "$ad/brew-log")"
rm -rf "$ad/Applications/"* "$ad/brew-log"
mkdir -p "$ad/Applications/Slack.app/Contents/_MASReceipt"
check "adopt: an App Store app is skipped, named, and left out of the Brewfile" \
    'skipped: Slack.app is from the App Store; Homebrew leaves it alone|skipped=[slack]|no-log' "$(adopt)|$([[ -e "$ad/brew-log" ]] && echo logged || echo no-log)"
rm -rf "$ad/Applications/"*
mkdir -p "$ad/Applications/Visual Studio Code.app/Contents"
echo visual-studio-code > "$ad/brew-has"
check "adopt: an app Homebrew already has, or one not installed, is left to brew bundle" "skipped=[]|no-log" \
    "$(adopt)|$([[ -e "$ad/brew-log" ]] && echo logged || echo no-log)"
# The requirement check names an app Homebrew should have but does not manage (a failed adoption), never an App Store
# one: check_casks, extracted from the rendered darwin script, with the same stub brew and scratch APPS_DIR.
render darwin run_after_99_assert_requirements.sh.tmpl | sed -n '/^check_casks() {/,/^}/p' > "$ad/check.sh"
check_casks_out() { AD="$ad" PATH="$ad/bin:$PATH" bash -c 'note() { echo "NOTE: $1"; }; source "$0"; check_casks "$1"' "$ad/check.sh" "$ad/Applications" 2>&1 | paste -sd'|' -; }
rm -rf "$ad/Applications/"* "$ad/brew-has"; mkdir -p "$ad/Applications/Cursor.app/Contents" "$ad/Applications/Slack.app/Contents/_MASReceipt"
check "requirement check: an app Homebrew does not manage goes on the to-do list with the fix; App Store ones never" \
    "NOTE: Cursor.app is not managed by Homebrew (taking it over failed?). Fix: brew install --cask --adopt cursor" "$(check_casks_out)"
echo cursor > "$ad/brew-has"
check "requirement check: managed apps say nothing" "" "$(check_casks_out)"
# B4: an interrupted brew upgrade once left Homebrew listing casks whose apps were gone or empty, unnoticed for days.
rm -rf "$ad/Applications/Cursor.app"
check "requirement check: a cask Homebrew lists whose app is gone goes on the to-do list with the reinstall" \
    "NOTE: Cursor.app is missing or empty although Homebrew lists the cursor cask (an interrupted upgrade?). Fix: brew reinstall --cask cursor" "$(check_casks_out)"
mkdir -p "$ad/Applications/Cursor.app"
check "requirement check: a cask Homebrew lists whose app has no Contents (an empty shell) needs the reinstall too" \
    "NOTE: Cursor.app is missing or empty although Homebrew lists the cursor cask (an interrupted upgrade?). Fix: brew reinstall --cask cursor" "$(check_casks_out)"
mkdir -p "$ad/Applications/Cursor.app/Contents"
check "only Apple-silicon Macs check the casks" "1 0" \
    "$(render darwin run_after_99_assert_requirements.sh.tmpl | grep -c '^check_casks /Applications$') $(render intel run_after_99_assert_requirements.sh.tmpl | grep -c '^check_casks /Applications$')"
check "the package script drops skipped casks from the Brewfile" 1 \
    "$(render darwin run_onchange_before_00_install_packages.sh.tmpl | grep -c 'drop_casks "$brewfile" $skipped_casks')"
# brews (B5): formulae first, then each outdated cask on its own, never one whose app is open; a failure doesn't stop it.
bw="$work/brews"; mkdir -p "$bw/bin"
cat > "$bw/bin/brew" << 'STUB'
#!/bin/bash
echo "$*" >> "$BW/log"
case "$*" in
    "outdated --cask --quiet") printf 'wave\nvisual-studio-code\nbroken\n' ;;
    "info --cask --json=v2 wave") echo '{"casks":[{"artifacts":[{"app":["Wave.app"],"target":"/Applications/Wave.app"}]}]}' ;;
    "info --cask --json=v2 visual-studio-code") echo '{"casks":[{"artifacts":[{"uninstall":[]},{"app":["Visual Studio Code.app"]}]}]}' ;;
    "info --cask --json=v2 broken") echo '{"casks":[{"artifacts":[{"app":["Broken.app"]}]}]}' ;;
    "upgrade --cask broken") exit 1 ;;
esac
exit 0
STUB
printf '#!/bin/sh\ncase "$2" in *"$RUNNING"*) exit 0 ;; esac\nexit 1\n' > "$bw/bin/pgrep"
chmod +x "$bw/bin/brew" "$bw/bin/pgrep"
brews_run() { rm -f "$bw/log"; BW="$bw" RUNNING="${RUNNING:-none-running}" PATH="$bw/bin:$PATH" bash dot_local/bin/executable_brews "$@" > "$bw/out" 2>&1; echo "rc=$?"; }
check "brews: update, formulae, then casks one by one (an open app skipped, a failed one not stopping the rest), cleanup; exit 1 for the failure" \
    "rc=1|update|upgrade --formula|upgrade --cask visual-studio-code|upgrade --cask broken|cleanup|autoremove|1|1" \
    "$(RUNNING=/Applications/Wave.app/Contents/MacOS/ brews_run)|$(grep -v '^info \|^outdated' "$bw/log" | paste -sd'|' -)|$(grep -c '^  skipped wave: Wave.app is open. Quit it, then: brew upgrade --cask wave$' "$bw/out")|$(grep -c '^==> Not upgraded while open: wave' "$bw/out")"
check "brews: an app found by its name in /Applications when brew gives no target" "1 0" \
    "$(RUNNING='/Applications/Visual Studio Code.app/Contents/MacOS/' brews_run > /dev/null; grep -c '^  skipped visual-studio-code: Visual Studio Code.app is open' "$bw/out") $(grep -c '^upgrade --cask visual-studio-code$' "$bw/log")"
check "brews --dry-run: prints every command, runs no upgrade" "rc=0|0|1|1" \
    "$(brews_run --dry-run)|$(grep -c '^upgrade\|^update\|^cleanup\|^autoremove' "$bw/log")|$(grep -c '^+ brew upgrade --formula$' "$bw/out")|$(grep -c '^+ brew upgrade --cask broken$' "$bw/out")"
check "brews is a Mac script, not an alias any more" "0 1 0" \
    "$(render darwin dot_zshrc.tmpl | grep -c 'alias brews=') $(render omarchy .chezmoiignore | grep -cx '.local/bin/brews') $(render darwin .chezmoiignore | grep -cx '.local/bin/brews')"
# A failed brew bundle is not run again until packages.toml changes: the package step keeps its Brewfile, and the
# requirement check names the retry on every apply until brew bundle check passes, then removes the file.
check "darwin package step keeps a failed bundle's Brewfile and drops it after a clean one" "1 1" \
    "$(render darwin run_onchange_before_00_install_packages.sh.tmpl | grep -c '^    mkdir -p "$kept_dir" && cp "$brewfile" "$kept_dir/Brewfile"$') $(render darwin run_onchange_before_00_install_packages.sh.tmpl | grep -c '^    rm -f "$kept_dir/Brewfile"$')"
render darwin run_after_99_assert_requirements.sh.tmpl | sed -n '/^check_brew_bundle() {/,/^}/p' > "$ad/bundle.sh"
printf '#!/bin/sh\necho "brew $* NO_AUTO_UPDATE=$HOMEBREW_NO_AUTO_UPDATE" >> "$AD/brew.log"\n[ -e "$AD/bundle-ok" ]\n' > "$ad/bin/brew"; chmod +x "$ad/bin/brew"
bundle_out() { AD="$ad" XDG_STATE_HOME="$ad/state" PATH="$ad/bin:$PATH" bash -c 'note() { echo "NOTE: $1"; }; source "$0"; check_brew_bundle' "$ad/bundle.sh" 2>&1 | paste -sd'|' -; }
rm -rf "$ad/state" "$ad/bundle-ok" "$ad/brew.log"
check "requirement check: no kept Brewfile, nothing said and brew not run" "|no-brew" "$(bundle_out)|$([[ -e "$ad/brew.log" ]] && echo brew || echo no-brew)"
mkdir -p "$ad/state/brew-bundle"; echo 'cask "x"' > "$ad/state/brew-bundle/Brewfile"
check "requirement check: a kept Brewfile that still fails names the retry, checked without Homebrew's auto-update" \
    "NOTE: Some Homebrew packages failed to install at the last package step. Fix: brew bundle --no-upgrade --file=$ad/state/brew-bundle/Brewfile (the next apply checks again)|1" \
    "$(bundle_out)|$(grep -c 'bundle check --no-upgrade --file=.* NO_AUTO_UPDATE=1$' "$ad/brew.log")"
touch "$ad/bundle-ok"
check "requirement check: once it passes, the kept Brewfile goes and the check says so" "OK:   the Homebrew packages that failed at the last package step are installed now|gone" \
    "$(bundle_out)|$([[ -e "$ad/state/brew-bundle/Brewfile" ]] && echo kept || echo gone)"
check "darwin requirement check runs check_brew_bundle; Intel has no package step" "1 0" \
    "$(render darwin run_after_99_assert_requirements.sh.tmpl | grep -c '^check_brew_bundle$') $(render intel run_after_99_assert_requirements.sh.tmpl | grep -c '^check_brew_bundle$')"
# chezmoi comes from Homebrew (bootstrap/macos.sh, packages.toml); the old bootstrap's get.chezmoi.io copy in
# ~/.local/bin is never updated and comes first on PATH, so the requirement check names it until it is removed.
check "darwin Homebrew formulae include chezmoi" 1 "$(render darwin run_onchange_before_00_install_packages.sh.tmpl | grep -cx 'brew "chezmoi"')"
render darwin run_after_99_assert_requirements.sh.tmpl | sed -n '/^check_chezmoi_copy() {/,/^}/p' > "$ad/chezmoi-copy.sh"
mkdir -p "$ad/cc/home/.local/bin" "$ad/cc/brew"
printf '#!/bin/sh\necho "chezmoi version v2.73.2, commit x"\n' > "$ad/cc/home/.local/bin/chezmoi"
printf '#!/bin/sh\necho "chezmoi version v2.74.2, commit y"\n' > "$ad/cc/brew/chezmoi"
chmod +x "$ad/cc/home/.local/bin/chezmoi" "$ad/cc/brew/chezmoi"
cc_out() { HOME="$ad/cc/home" BREW_CHEZMOI="$ad/cc/brew/chezmoi" bash -c 'note() { echo "NOTE: $1"; }; source "$0"; check_chezmoi_copy' "$ad/chezmoi-copy.sh" 2>&1 | paste -sd'|' -; }
check "requirement check: an old chezmoi in ~/.local/bin hiding Homebrew's is named, with both versions and the fix" \
    "NOTE: ~/.local/bin/chezmoi (2.73.2, from get.chezmoi.io, never updated) comes before Homebrew's chezmoi (2.74.2, kept current by brew upgrade). Fix: rm ~/.local/bin/chezmoi" \
    "$(cc_out)"
check "requirement check: no copy in ~/.local/bin, or no Homebrew chezmoi yet: nothing said" "|" \
    "$(rm "$ad/cc/home/.local/bin/chezmoi"; cc_out)|$(cp "$ad/cc/brew/chezmoi" "$ad/cc/home/.local/bin/chezmoi"; rm "$ad/cc/brew/chezmoi"; cc_out)"
check "darwin requirement check runs check_chezmoi_copy" 1 "$(render darwin run_after_99_assert_requirements.sh.tmpl | grep -c '^check_chezmoi_copy$')"
check "darwin casks include Hammerspoon" 1 "$(render darwin run_onchange_before_00_install_packages.sh.tmpl | grep -cx 'cask "hammerspoon"')"
check "the Mac requirement check names Hammerspoon; only Intel points to INTEL_MACS.md" "1 0 1" \
    "$(render darwin run_after_99_assert_requirements.sh.tmpl | grep -c 'cask hammerspoon"$') $(render darwin run_after_99_assert_requirements.sh.tmpl | grep -c 'hammerspoon (docs/INTEL_MACS.md)') $(render intel run_after_99_assert_requirements.sh.tmpl | grep -c 'hammerspoon (docs/INTEL_MACS.md)')"
check "the Mac requirement check names all Hammerspoon runs: window keys, Caps Lock prefix, window rescue" 3 \
    "$(render darwin run_after_99_assert_requirements.sh.tmpl | grep -c 'window keys, the Caps Lock prefix and the Cmd+Ctrl+U window rescue')"
# Hammerspoon opened once after install (check_hammerspoon): stubs open and pgrep, HAMMERSPOON_APP and XDG_STATE_HOME
# pointed at scratch dirs.
render darwin run_after_99_assert_requirements.sh.tmpl | sed -n '/^check_hammerspoon() {/,/^}/p' > "$work/hs.sh"
hsd="$work/hsd"
mkdir -p "$hsd/bin" "$hsd/Hammerspoon.app"
printf '#!/bin/sh\necho "open $*" >> "$HSD/log"\n' > "$hsd/bin/open"
printf '#!/bin/sh\nexit "$(cat "$HSD/running")"\n' > "$hsd/bin/pgrep"
printf '#!/bin/sh\necho "xattr $*" >> "$HSD/log"\n' > "$hsd/bin/xattr"
chmod +x "$hsd/bin/"*
hs_check() { HSD="$hsd" HAMMERSPOON_APP="$hsd/Hammerspoon.app" XDG_STATE_HOME="$hsd/state" PATH="$hsd/bin:$PATH" bash -c 'note() { echo "NOTE: $1"; }; source "$0"; check_hammerspoon' "$work/hs.sh" 2>&1 | paste -sd'|' -; }
echo 1 > "$hsd/running"
check "Hammerspoon installed, never opened: opened once, command printed, the note says what to click" "1|1|open -a $hsd/Hammerspoon.app" \
    "$(hs_check > "$hsd/out"; grep -c "^\\$ open -a $hsd/Hammerspoon.app" "$hsd/out")|$(grep -c 'choose Open' "$hsd/out")|$(cat "$hsd/log")"
rm -f "$hsd/log"
check "Hammerspoon opened before and still not running: not opened again, only the note" "1|no-open" \
    "$(hs_check | grep -c '^NOTE: Hammerspoon is installed but not running')|$([[ -e "$hsd/log" ]] && echo opened || echo no-open)"
echo 0 > "$hsd/running"
check "Hammerspoon running: OK, nothing opened, never xattr" "1|no-open" \
    "$(hs_check | grep -c '^OK:   Hammerspoon is running')|$([[ -e "$hsd/log" ]] && echo opened || echo no-open)"
mkdir -p "$hsd/state/hammerspoon"; echo missing > "$hsd/state/hammerspoon/permission"
check "Hammerspoon running without its permission (its own file says missing): a todo naming the settings page" "1|0" \
    "$(hs_check | grep -c '^NOTE: Hammerspoon runs without its permission.*Device Control and Data Access')|$(hs_check | grep -c '^OK:')"
echo allowed > "$hsd/state/hammerspoon/permission"
check "Hammerspoon running with its permission: OK" 1 "$(hs_check | grep -c '^OK:   Hammerspoon is running')"
check "Linux requirement checks never mention Hammerspoon" "0 0" \
    "$(render omarchy run_after_99_assert_requirements.sh.tmpl | grep -ci hammerspoon.app) $(render ubuntu run_after_99_assert_requirements.sh.tmpl | grep -ci hammerspoon.app)"
if command -v luac > /dev/null 2>&1; then
    check "Hammerspoon's Lua files compile" ok "$(luac -p dot_hammerspoon/*.lua 2>&1 && echo ok)"
fi
# Caps Lock as F18 is Hammerspoon's to set (window_keys.lua) while it runs: no login agent, and the macOS settings
# script never sets it, so Caps Lock is never a dead key while Hammerspoon is not running.
check "no Mac gets a Caps Lock login agent" "no no" "$(manages darwin Library/LaunchAgents/dotfiles.caps-lock-f18.plist) $(manages intel Library/LaunchAgents/dotfiles.caps-lock-f18.plist)"
check "the macOS settings script never sets the Caps Lock remap" 0 "$(render darwin run_after_97_macos_defaults.sh.tmpl | grep -c 'hidutil')"
# Window keys (Ctrl+Option+Cmd): every Mac, no Linux host; a template fed by .chezmoidata/macos.toml.
for host in darwin intel; do
    check "$host manages the window keys" yes "$(manages "$host" .hammerspoon/window_keys.lua)"
done
for host in omarchy arch ubuntu debian; do
    check "$host has no window keys" no "$(manages "$host" .hammerspoon/window_keys.lua)"
done
render darwin dot_hammerspoon/window_keys.lua.tmpl > "$work/wk.lua"
lua_bin="$(command -v lua5.4 || command -v lua || true)"
luac_bin="$(command -v luac5.4 || command -v luac || true)"
if [[ -n "${CI:-}" ]]; then
    check "CI has lua and luac for the window-keys tests" "yes yes" "$([[ -n "$lua_bin" ]] && echo yes || echo no) $([[ -n "$luac_bin" ]] && echo yes || echo no)"
fi
check "the hidden mask is the sum of the hidden modifiers" "$(chezmoi execute-template '{{ .desktop_shortcuts.mask }}')" \
    "$(chezmoi execute-template '{{ range .desktop_shortcuts.hs_modifiers }}{{ . }} {{ end }}' | awk '{ for (i = 1; i <= NF; i++) s += ($i == "cmd" ? 1048576 : $i == "ctrl" ? 262144 : $i == "alt" ? 524288 : $i == "shift" ? 131072 : 1e9) } END { print s }')"
check "window keys bind on Ctrl+Option+Cmd" 1 "$(grep -cxF 'local PREFIX = { "cmd", "ctrl", "alt" }' "$work/wk.lua")"
if [[ -n "$lua_bin" ]]; then
    # The permission file ~/install.sh and the to-do list read: written when it changes, atomically, nothing left over.
    perm="$work/perm"; mkdir -p "$perm"
    cat > "$work/perm.lua" << 'LUA'
hs = { fs = { mkdir = function(p) os.execute('mkdir -p "' .. p .. '"') end } }
local M = dofile(arg[1])
for i = 2, #arg do
  M.notePermission(arg[i] == "1")
  io.write(io.open(os.getenv("XDG_STATE_HOME") .. "/hammerspoon/permission"):read("l"), " ")
end
LUA
    perm_lua() { XDG_STATE_HOME="$perm" "$lua_bin" "$work/perm.lua" "$work/wk.lua" "$@" 2>&1; }
    check "window keys: the permission file follows the Caps Lock tap (missing, then allowed once it runs)" "missing missing allowed |permission" \
        "$(perm_lua 0 0 1)|$(ls "$perm/hammerspoon")"
fi
check "init.lua never asks for Accessibility (macOS 27 shows the dialog on every reload, even when allowed)" 0 \
    "$(grep -c 'accessibilityState' dot_hammerspoon/init.lua)"
check "init.lua starts the window keys right after the rescue" 'require("window_keys").start()' \
    "$(grep -A1 -xF 'require("window_rescue").start()' dot_hammerspoon/init.lua | tail -1)"
# Capture keys (Caps+C/Shift+C/X/V/M/P): every Mac, no Linux host; loaded after the window keys inside a pcall.
for host in darwin intel; do
    check "$host manages the capture keys" yes "$(manages "$host" .hammerspoon/capture_keys.lua)"
done
for host in omarchy arch ubuntu debian; do
    check "$host has no capture keys" no "$(manages "$host" .hammerspoon/capture_keys.lua)"
done
check "init.lua loads capture_keys right after the window keys, inside a pcall that alerts" \
    'require("window_keys").start()|local capturesOk, capturesErr = pcall(function() require("capture_keys").start() end)|if not capturesOk then hs.alert.show("capture_keys failed: " .. tostring(capturesErr)) end' \
    "$(grep -A3 -xF 'require("window_keys").start()' dot_hammerspoon/init.lua | grep -v '^--' | paste -sd'|' -)"
check "no host checks CleanShot's settings any more (Caps+V is macOS's own recording)" "0 0" \
    "$(render darwin run_after_99_assert_requirements.sh.tmpl | grep -c 'check_cleanshot') $(render omarchy run_after_99_assert_requirements.sh.tmpl | grep -c 'check_cleanshot')"
if [[ -n "$luac_bin" ]]; then
    check "capture keys compile" ok "$("$luac_bin" -p dot_hammerspoon/capture_keys.lua 2>&1 && echo ok)"
fi
if [[ -n "$lua_bin" ]]; then
    cap_actions() { "$lua_bin" - "$1" << 'EOF_LUA'
hs = {}
local M = dofile("dot_hammerspoon/capture_keys.lua")
local actions = M.actions(arg[1] == "true")
local ids = {}
for id in pairs(actions) do ids[#ids + 1] = id end
table.sort(ids)
local out = {}
for _, id in ipairs(ids) do out[#out + 1] = id .. "=" .. actions[id].kind .. ":" .. actions[id].value end
io.write(table.concat(out, "|"))
EOF_LUA
    }
    check "capture keys with CleanShot: its URLs, V is macOS's recording toolbar, P is the colour panel" \
        "c=url:cleanshot://capture-area|m=url:cleanshot://all-in-one|p=color:|shift+c=url:cleanshot://capture-fullscreen|v=record:/usr/sbin/screencapture -i -U -J video -p|x=url:cleanshot://capture-text" "$(cap_actions true)"
    check "capture keys without CleanShot: macOS's own tools; X is screen-text" \
        "c=cmd:/usr/sbin/screencapture -i -c|m=cmd:/usr/bin/open -a Screenshot|p=color:|shift+c=cmd:/usr/sbin/screencapture -c|v=record:/usr/sbin/screencapture -i -U -J video -p|x=text:$HOME/.local/bin/screen-text" "$(cap_actions false)"
    # M.start registers the six ids, each with its prefix hotkey too; M.run opens URLs with /usr/bin/open -g (no shell),
    # starts the recording toolbar and stops it with Cmd+Ctrl+Esc while its task runs, runs screen-text and shows its
    # last line, copies the picked colour as #RRGGBB.
    cap_run() { "$lua_bin" - "$1" << 'EOF_LUA'
local mode, out = arg[1], {}
local added = {}
package.loaded.window_keys = {
  addKey = function(key, shift, fn, opts)
    local caps = opts and opts.hotkey == false
    if arg[1] == "start-taken" and key == "v" and not caps then return nil, "hotkey could not be enabled" end
    added[#added + 1] = (shift and "shift+" or "") .. key .. (caps and "(caps only)" or "")
    return true
  end,
  postKey = function(mods, k) out[#out + 1] = "post " .. table.concat(mods, "+") .. "+" .. k end,
}
local installed = mode ~= "run-plain" and mode ~= "run-text"
local colorCb
local tasks = {}
hs = {
  application = { pathForBundleID = function(id) return installed and id == "pl.maketheweb.cleanshotx" and "/Applications/CleanShot X.app" or nil end },
  task = { new = function(path, cb, args)
    local t = { running = false }
    function t:start() out[#out + 1] = path .. " " .. table.concat(args, " ") self.running = true return self end
    function t:isRunning() return self.running end
    function t:finish(code, so, se) self.running = false if cb then cb(code, so, se) end end
    tasks[#tasks + 1] = t
    return t
  end },
  alert = { show = function(m) out[#out + 1] = "alert " .. m end },
  pasteboard = { setContents = function(c) out[#out + 1] = "clip " .. c end },
  dialog = { color = { callback = function(fn) colorCb = fn end, show = function() out[#out + 1] = "panel" end } },
}
local M = dofile("dot_hammerspoon/capture_keys.lua")
if mode == "start" or mode == "start-taken" then
  M.start()
  io.write(table.concat(added, " ") .. (out[1] and " | " .. table.concat(out, " | ") or ""))
  return
end
if mode == "run-color" then
  M.run("p")
  colorCb({ red = 1, green = 0.5, blue = 0 }, false)  -- still choosing: nothing copied
  colorCb({ red = 1, green = 0.5, blue = 0 }, true)
elseif mode == "run-color-bad" then
  M.run("p")
  colorCb({ white = 1 }, true)
elseif mode == "run-record" then
  M.run("v")                 -- opens the toolbar
  M.run("v")                 -- its task still runs (recording): stop key
  tasks[1]:finish(0, "", "") -- the recording ended
  M.run("v")                 -- a new toolbar
  M.run("v")                 -- stop key
  tasks[2]:finish(1, "", "screencapture: cannot record\n")  -- a failure is named
elseif mode == "run-record-late" then
  M.run("v") tasks[1].running = false  -- the first task ends ...
  M.run("v")                           -- ... a second toolbar starts ...
  tasks[1]:finish(0, "", "")           -- ... then the first one's callback arrives late
  M.run("v")                           -- still the second one's stop key
elseif mode == "run-text" then
  local results = { { 0, "+ screencapture -i -x a.png\nCopied 12 characters\n", "" },
    { 0, "+ screencapture -i -x a.png\nCancelled\n", "" }, { 1, "+ text=$(ocr-image a.png)\n", "ocr-image: cannot read a.png\n" } }
  for i, r in ipairs(results) do
    M.run("x")
    if tasks[i] then tasks[i]:finish(r[1], r[2], r[3]) end
  end
else
  M.run("c") M.run("v") M.run("x")
end
io.write(table.concat(out, " | "))
EOF_LUA
    }
    check "capture keys start: six ids, each with its prefix hotkey (V too: CleanShot no longer owns Ctrl+Option+Cmd+V)" "c shift+c x v m p" "$(cap_run start)"
    check "capture keys run with CleanShot: open -g URL by task (no shell), V opens macOS's recording toolbar, X opens the URL" \
        "/usr/bin/open -g cleanshot://capture-area | /usr/sbin/screencapture -i -U -J video -p | /usr/bin/open -g cleanshot://capture-text" "$(cap_run run-installed)"
    check "capture keys: Ctrl+Option+Cmd+V held by another app: V falls back to Caps only and says so" \
        "c shift+c x v(caps only) m p | alert capture key v: hotkey could not be enabled (another app has the Ctrl+Option+Cmd key; Caps works)" "$(cap_run start-taken)"
    check "capture keys: V while its toolbar task runs presses Cmd+Ctrl+Esc; after it ends, V opens a new toolbar; a failure is named" \
        "/usr/sbin/screencapture -i -U -J video -p | post cmd+ctrl+escape | /usr/sbin/screencapture -i -U -J video -p | post cmd+ctrl+escape | alert Screen recording: screencapture: cannot record" "$(cap_run run-record)"
    check "capture keys: a late callback from an old recording does not forget the current one" \
        "/usr/sbin/screencapture -i -U -J video -p | /usr/sbin/screencapture -i -U -J video -p | post cmd+ctrl+escape" "$(cap_run run-record-late)"
    mkdir -p "$work/caphome/.local/bin"; printf '#!/bin/sh\n' > "$work/caphome/.local/bin/screen-text"
    check "capture keys without CleanShot: X runs screen-text and shows its last line (not Cancelled), or its error" \
        "$work/caphome/.local/bin/screen-text  | alert Copied 12 characters | $work/caphome/.local/bin/screen-text  | $work/caphome/.local/bin/screen-text  | alert ocr-image: cannot read a.png" \
        "$(HOME="$work/caphome" cap_run run-text)"
    check "capture keys without CleanShot and without screen-text: X says what is missing" \
        "alert Text from screen: ~/.local/bin/screen-text is missing (chezmoi apply)" "$(HOME="$work/nohome" cap_run run-text | awk -F' [|] ' '{ print $1 }')"
    check "capture keys: P shows the colour panel and copies the pick as #RRGGBB" "panel | clip #FF8000" "$(cap_run run-color)"
    check "capture keys: a colour that is not RGB alerts and copies nothing" "panel | alert Colour not in RGB" "$(cap_run run-color-bad)"
fi
# Dictation keys (hold Right Option, Caps+Space): every Mac, no Linux host; loaded after the capture keys in a pcall.
for host in darwin intel; do
    check "$host manages the dictation keys" yes "$(manages "$host" .hammerspoon/dictation.lua)"
done
for host in omarchy arch ubuntu debian; do
    check "$host has no dictation keys" no "$(manages "$host" .hammerspoon/dictation.lua)"
done
check "init.lua loads dictation right after capture_keys, inside a pcall that alerts" \
    'local capturesOk, capturesErr = pcall(function() require("capture_keys").start() end)|if not capturesOk then hs.alert.show("capture_keys failed: " .. tostring(capturesErr)) end|local dictationOk, dictationErr = pcall(function() require("dictation").start() end)|if not dictationOk then hs.alert.show("dictation failed: " .. tostring(dictationErr)) end' \
    "$(grep -A3 -F 'local capturesOk' dot_hammerspoon/init.lua | grep -v '^$' | paste -sd'|' -)"
# App keys (Caps+O, then a letter): every Mac, no Linux host; loaded after dictation in a pcall.
for host in darwin intel; do
    check "$host manages the app keys" yes "$(manages "$host" .hammerspoon/app_keys.lua)"
done
for host in omarchy arch ubuntu debian; do
    check "$host has no app keys" no "$(manages "$host" .hammerspoon/app_keys.lua)"
done
check "init.lua loads app_keys right after dictation, inside a pcall that alerts" \
    'local dictationOk, dictationErr = pcall(function() require("dictation").start() end)|if not dictationOk then hs.alert.show("dictation failed: " .. tostring(dictationErr)) end|local appKeysOk, appKeysErr = pcall(function() require("app_keys").start() end)|if not appKeysOk then hs.alert.show("app_keys failed: " .. tostring(appKeysErr)) end' \
    "$(grep -A3 -F 'local dictationOk' dot_hammerspoon/init.lua | paste -sd'|' -)"
if [[ -n "$luac_bin" ]]; then
    check "app keys compile" ok "$("$luac_bin" -p dot_hammerspoon/app_keys.lua 2>&1 && echo ok)"
fi
if [[ -n "$lua_bin" ]]; then
    app_pick() { "$lua_bin" - << 'EOF_LUA'
hs = {}
local M = dofile("dot_hammerspoon/app_keys.lua")
local out = {}
for _, k in ipairs({ "a", "b", "c", "e", "g", "h", "i", "m", "o", "p", "s", "t", "z", "q" }) do out[#out + 1] = k .. "=" .. tostring(M.pick(k)) end
io.write(table.concat(out, " "), "|", M.hint())
EOF_LUA
    }
    check "app keys: every letter picks its bundle ID, other letters nil, the hint lists them" \
        "a=com.anthropic.claudefordesktop b=com.google.Chrome c=com.todesktop.230313mzl4w4u92 e=com.microsoft.VSCode g=com.mitchellh.ghostty h=dev.herdr.app i=com.google.antigravity-ide m=com.google.GeminiMacOS o=com.microsoft.Outlook p=com.1password.1password s=com.tinyspeck.slackmacgap t=com.microsoft.teams2 z=us.zoom.xos q=nil|A Claude  B Chrome  C Cursor  E VS Code  G Ghostty  H Herdr  I Antigravity  M Gemini  O Outlook  P 1Password  S Slack  T Teams  Z Zoom" \
        "$(app_pick)"
fi
if [[ -n "$luac_bin" ]]; then
    check "dictation keys compile" ok "$("$luac_bin" -p dot_hammerspoon/dictation.lua 2>&1 && echo ok)"
fi
if [[ -n "$lua_bin" ]]; then
    # M.rightOption(kind, now): each step is "kind@seconds"; the result lists each step's action or -.
    rightopt() { "$lua_bin" - "$@" << 'EOF_LUA'
hs = {}
local M = dofile("dot_hammerspoon/dictation.lua")
local out = {}
for i = 1, #arg do
  local kind, at = arg[i]:match("^(%a+)@(.+)$")
  out[#out + 1] = M.rightOption(kind, tonumber(at)) or "-"
end
io.write(table.concat(out, " "))
EOF_LUA
    }
    check "right option: a brief tap does nothing" "- - -" "$(rightopt down@0 tick@0.1 up@0.2)"
    check "right option: held 0.3 s starts, release stops" "- start stop" "$(rightopt down@0 tick@0.35 up@1)"
    check "right option: a key before 0.3 s disarms, nothing records" "- - - -" "$(rightopt down@0 key@0.1 tick@0.5 up@0.6)"
    check "right option: a non-Right-Option modifier or a click while armed counts as a key" "- - - -" "$(rightopt down@0 key@0.1 tick@0.5 up@0.6)"
    mayarm() { "$lua_bin" - "$@" << 'EOF_LUA'
hs = {}
local M = dofile("dot_hammerspoon/dictation.lua")
local out = {}
for i = 1, #arg do
  local f = {}
  for name in arg[i]:gmatch("[^+]+") do f[name] = true end
  out[#out + 1] = tostring(M.mayArm(f))
end
io.write(table.concat(out, " "))
EOF_LUA
    }
    check "right option arms alone or with Left Option, not with ctrl, cmd, shift or fn held" "true true false false false false" "$(mayarm none alt ctrl cmd shift fn)"
    check "right option: start happens once" "- start - stop" "$(rightopt down@0 tick@0.35 tick@0.5 up@0.6)"
    toggles() { "$lua_bin" - << 'EOF_LUA'
hs = {}
local M = dofile("dot_hammerspoon/dictation.lua")
-- Left Option held throughout (alt stays set). Each step: isDown, alt, raw flags.
local out = {}
local function step(isDown, alt, raw) local kind, st = M.rightEvent(isDown, alt, raw) out[#out + 1] = kind .. "/" .. tostring(st) end
step(false, true, nil)   -- toggle: Right down
step(true, true, nil)    -- toggle: Right up
step(false, false, nil)  -- stale state, alt unset: up
step(true, false, nil)   -- alt unset: up
step(false, true, 0x40)  -- raw flag: down
step(true, true, 0)      -- raw flag clear (Left still held): up
step(true, true, 0x40)   -- raw flag wins over a stale state
io.write(table.concat(out, " "))
EOF_LUA
    }
    check "right option: Left held, missed events and alt unset all self-correct" "down/true up/false up/false up/false down/true up/false down/true" "$(toggles)"
    cmds() { "$lua_bin" - "$@" << 'EOF_LUA'
hs = {}
local M = dofile("dot_hammerspoon/dictation.lua")
io.write(table.concat(M.commands(arg[1], arg[2]), " "))
EOF_LUA
    }
    check "dictation commands: Superwhisper's own links, opened in the background (-g), never its CLI (it brings the app forward)" \
        "/usr/bin/open -g superwhisper://record|/usr/bin/open -g superwhisper://record/start|/usr/bin/open -g superwhisper://record/stop" \
        "$(cmds superwhisper toggle)|$(cmds superwhisper start)|$(cmds superwhisper stop)"
    check "dictation module never runs the Superwhisper CLI" "0" "$(grep -c 'local/bin/superwhisper' dot_hammerspoon/dictation.lua)"
    check "dictation commands: apple is the menu action" "menu|menu|menu" "$(cmds apple toggle)|$(cmds apple start)|$(cmds apple stop)"
fi
# check_ocr_image (darwin): a note only when ocr-image is missing and CleanShot X (which reads text itself) is not there.
render darwin run_after_99_assert_requirements.sh.tmpl | sed -n '/^check_ocr_image() {/,/^}/p' > "$work/ocr-check.sh"
check "only the Macs check ocr-image" "1 0" \
    "$(render darwin run_after_99_assert_requirements.sh.tmpl | grep -cx 'check_ocr_image') $(render omarchy run_after_99_assert_requirements.sh.tmpl | grep -c 'check_ocr_image')"
oc="$work/oc"
mkdir -p "$oc/home/.local/bin" "$oc/apps"
ocr_check() { HOME="$oc/home" CLEANSHOT_APPS_DIR="$oc/apps" bash -c 'note() { echo "NOTE: $1"; todo "$1"; }; todo() { echo "TODO: $1"; }; source "$0"; check_ocr_image' "$work/ocr-check.sh" 2>&1 | paste -sd'|' -; }
check "ocr-image missing, no CleanShot: a note and a to-do with the fix" "2" "$(ocr_check | tr '|' '\n' | grep -c 'xcode-select --install (tools missing) or sudo xcodebuild -license accept')"
mkdir -p "$oc/apps/Setapp/CleanShot X.app"
check "ocr-image missing but CleanShot X from Setapp: silent" "" "$(ocr_check)"
rm -rf "$oc/apps/Setapp"; printf '#!/bin/sh\n' > "$oc/home/.local/bin/ocr-image"; chmod +x "$oc/home/.local/bin/ocr-image"
check "ocr-image built: silent" "" "$(ocr_check)"
# screen-text and ocr-image (Caps+X without CleanShot X): Macs only. screen-text with stub screencapture, ocr-image
# and pbcopy; run_after_93 builds ocr-image only when it is missing or its source changed.
check "screen-text and the ocr-image source on the Macs only" "yes yes yes yes no no no no" \
    "$(manages darwin .local/bin/screen-text) $(manages intel .local/bin/screen-text) $(manages darwin .local/share/ocr-image/main.swift) $(manages intel .local/share/ocr-image/main.swift) $(manages omarchy .local/bin/screen-text) $(manages ubuntu .local/bin/screen-text) $(manages omarchy .local/share/ocr-image/main.swift) $(manages arch .local/share/ocr-image/main.swift)"
st="$work/st"
mkdir -p "$st/bin"
printf '#!/bin/sh\necho "pbcopy" >> "$ST/log"; cat > "$ST/clip"\n' > "$st/bin/pbcopy"
printf '#!/bin/sh\necho "screencapture $*" >> "$ST/log"; [ -e "$ST/select" ] && echo png > "$3"; exit 0\n' > "$st/bin/screencapture"
printf '#!/bin/sh\necho "ocr $1" >> "$ST/log"; cat "$ST/text" 2> /dev/null\n' > "$st/bin/ocr-image"
chmod +x "$st/bin/"*
stx() { rm -f "$st/log" "$st/clip"; ST="$st" PATH="$st/bin:$PATH" OCR_IMAGE="$st/bin/ocr-image" SCREENCAPTURE="$st/bin/screencapture" bash dot_local/bin/executable_screen-text "$@" 2>&1; }
check "screen-text: Esc (no image) says Cancelled, copies nothing, prints only the capture" "Cancelled|no|1" "$(stx | tail -1)|$([[ -e "$st/clip" ]] && echo yes || echo no)|$(stx | grep -c '^+ ')"
check "screen-text: a capture that fails (exit not 0, no image) is named, not Cancelled" "No capture (screencapture exit 3: Screen Recording not allowed?)" \
    "$(printf '#!/bin/sh\nexit 3\n' > "$st/fail-capture"; chmod +x "$st/fail-capture"; ST="$st" PATH="$st/bin:$PATH" OCR_IMAGE="$st/bin/ocr-image" SCREENCAPTURE="$st/fail-capture" bash dot_local/bin/executable_screen-text 2>&1 | tail -1)"
touch "$st/select"; printf 'hello\nworld\n' > "$st/text"
check "screen-text: the text goes to the clipboard and the count is the last line" "Copied 11 characters|hello
world" "$(stx | tail -1)|$(cat "$st/clip")"
check "screen-text prints each command first, the capture with -i -x into a scratch file" "3 1" \
    "$(stx | grep -c '^+ ') $(stx | grep -c "^+ $st/bin/screencapture -i -x .*/screen-text\.[A-Za-z0-9]*/area\.png$")"
: > "$st/text"
check "screen-text: an area without text says so; pbcopy is never printed" "No text found|0" "$(stx | tail -1)|$(stx | grep -c 'pbcopy')"
check "screen-text --dry-run runs nothing" "3 no" "$(stx --dry-run | grep -c '^+ ') $([[ -e "$st/log" ]] && echo yes || echo no)"
# mac-permissions (macOS privacy permissions, [[macos_permissions]] in macos.toml): Macs only. Rendered for a Mac, run
# with a stub sqlite3 (rows from $mp/rows; $mp/unreadable makes it fail like a shell without Full Disk Access), apps
# under MAC_PERMISSIONS_ROOT, and stub open and tccutil that log.
check "mac-permissions on the Macs only" "yes yes no no no" \
    "$(manages darwin .local/bin/mac-permissions) $(manages intel .local/bin/mac-permissions) $(manages omarchy .local/bin/mac-permissions) $(manages ubuntu .local/bin/mac-permissions) $(manages arch .local/bin/mac-permissions)"
mp="$work/mp"
mkdir -p "$mp/bin" "$mp/root/Applications/Hammerspoon.app" "$mp/root/Applications/Setapp/CleanShot X.app" "$mp/root/Applications/1Password.app"
render darwin dot_local/bin/executable_mac-permissions.tmpl > "$mp/mac-permissions"
printf '#!/bin/sh\n[ -e "$MP/unreadable" ] && { echo "Error: authorization denied" >&2; exit 1; }\necho "sqlite3 $*" >> "$MP/log"; cat "$MP/rows"\n' > "$mp/bin/sqlite3"
printf '#!/bin/sh\necho "open $*" >> "$MP/log"\n' > "$mp/bin/open"
printf '#!/bin/sh\necho "tccutil $*" >> "$MP/log"\n' > "$mp/bin/tccutil"
chmod +x "$mp/bin/"*
mpx() { # mpx [VAR=VALUE...] -- ARGS: the script's output, then exit=<code>
    local env=()
    rm -f "$mp/log"
    while [[ $# -gt 0 && "$1" != -- ]]; do env+=("$1"); shift; done
    [[ "${1:-}" == -- ]] && shift
    env MP="$mp" MAC_PERMISSIONS_DB="$mp/TCC.db" SQLITE3="$mp/bin/sqlite3" OPEN="$mp/bin/open" TCCUTIL="$mp/bin/tccutil" \
        MAC_PERMISSIONS_ROOT="$mp/root" MACOS_VERSION=27.2.1 MACOS_BUILD=25C56 XDG_STATE_HOME="$mp/state" SSH_CONNECTION= ${env[@]+"${env[@]}"} \
        bash "$mp/mac-permissions" "$@" 2>&1
    echo "exit=$?"
}
mp_rows() { printf '%s\n' "$@" > "$mp/rows"; }
mp_rows 'kTCCServiceAccessibility|org.hammerspoon.Hammerspoon|2' 'kTCCServiceScreenCapture|org.hammerspoon.Hammerspoon|2' \
    'kTCCServiceScreenCapture|com.getcleanshot.app-setapp|2' 'kTCCServiceAccessibility|com.1password.1password|2' \
    'kTCCServiceAccessibility|com.superduper.superwhisper|0'
check "mac-permissions: all allowed, one line each, apps not installed left out, exit 0" \
    "OK:        Hammerspoon: Device Control and Data Access|OK:        Hammerspoon: Screen & System Audio Recording|OK:        CleanShot X: Screen & System Audio Recording|OK:        1Password: Device Control and Data Access|All 4 permissions are allowed.|exit=0" \
    "$(mpx | paste -sd'|' -)"
check "mac-permissions: reads macOS's list read-only, bundle IDs only" \
    "sqlite3 -readonly -separator | $mp/TCC.db select service, client, auth_value from access where client_type = 0" "$(cat "$mp/log")"
check "mac-permissions --brief: nothing when all are allowed" "exit=0" "$(mpx -- --brief)"
check "mac-permissions: before macOS 27 the list is called Accessibility" 2 "$(mpx MACOS_VERSION=15.5 | grep -c ': Accessibility$')"
mp_rows 'kTCCServiceAccessibility|org.hammerspoon.Hammerspoon|2' 'kTCCServiceScreenCapture|pl.maketheweb.cleanshotx|2' \
    'kTCCServiceAccessibility|com.1password.1password|0'
out="$(mpx)"
check "mac-permissions: a denied one and one never asked, each with its fix, exit 1" "1 1 1 1|exit=1" \
    "$(grep -c '^DENIED:    1Password: Device Control and Data Access (filling passwords into apps with Universal Autofill). Fix: switch 1Password on there (mac-permissions --open at the Mac)$' <<< "$out") $(grep -c '^NOT ASKED: Hammerspoon: Screen & System Audio Recording (.*). Fix: press Caps+V once and choose Allow, or add it with + on that page$' <<< "$out") $(grep -c '^OK:        CleanShot X' <<< "$out") $(grep -c '^2 need a hand' <<< "$out")|$(tail -1 <<< "$out")"
check "mac-permissions --brief: one line per permission that needs a hand" \
    "Hammerspoon: Screen & System Audio Recording not asked yet (Caps+V recording, and Caps+C and Caps+X without CleanShot X): press Caps+V once and choose Allow|1Password: Device Control and Data Access denied (filling passwords into apps with Universal Autofill)|exit=1" \
    "$(mpx -- --brief | paste -sd'|' -)"
check "mac-permissions --open over SSH: refuses, opens nothing" "1 1 no" \
    "$(mpx SSH_CONNECTION='1 2 3 4' -- --open | grep -c 'run it at the Mac') $(mpx SSH_CONNECTION='1 2 3 4' -- --open | grep -c '^exit=1$') $(grep -q '^open' "$mp/log" && echo yes || echo no)"
check "mac-permissions --open: each page once, printed first, what to switch on, exit 0" \
    "+ $mp/bin/open 'x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture'|  Screen & System Audio Recording: switch Hammerspoon on (not asked; not listed? + and pick /Applications/Hammerspoon.app)|+ $mp/bin/open 'x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility'|  Device Control and Data Access: switch 1Password on (denied; not listed? + and pick /Applications/1Password.app)|exit=0|open x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture,open x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility" \
    "$(mpx -- --open | paste -sd'|' -)|$(grep '^open' "$mp/log" | paste -sd, -)"
check "mac-permissions --open --dry-run: prints, opens nothing (also over SSH)" "2 no" \
    "$(mpx SSH_CONNECTION='1 2 3 4' -- --open --dry-run | grep -c '^+ ') $(grep -q '^open' "$mp/log" && echo yes || echo no)"
check "mac-permissions --reset: only the denied one, printed first, by the bundle ID macOS has" \
    "+ $mp/bin/tccutil reset Accessibility com.1password.1password|Each app asks again the next time it needs the permission.|exit=0|tccutil reset Accessibility com.1password.1password" \
    "$(mpx -- --reset | paste -sd'|' -)|$(grep '^tccutil' "$mp/log")"
check "mac-permissions --reset --dry-run: prints, resets nothing" "1 no" \
    "$(mpx -- --reset --dry-run | grep -c '^+ ') $(grep -q '^tccutil' "$mp/log" && echo yes || echo no)"
check "mac-permissions: each read is saved whole (time and macOS build first), nothing left behind" "4 1 rows" \
    "$(wc -l < "$mp/state/mac-permissions/rows" | tr -d ' ') $(grep -c '^# read [0-9-]* [0-9:]* on macOS build 25C56$' "$mp/state/mac-permissions/rows") $(ls "$mp/state/mac-permissions")"
touch "$mp/unreadable"
out="$(mpx)"
check "mac-permissions without Full Disk Access: the saved check, said so, same findings" "1 1 exit=1" \
    "$(grep -c "^(From the check saved .*: this shell cannot read macOS's list, it has no Full Disk Access.)$" <<< "$out") $(grep -c '^DENIED:    1Password' <<< "$out") $(tail -1 <<< "$out")"
check "mac-permissions --brief without Full Disk Access: the findings, then their time" "3 1" \
    "$(mpx -- --brief | grep -vc '^exit=') $(mpx -- --brief | grep -c '^(as of the check saved [0-9-]* [0-9:]*)$')"
# A macOS update can reset permissions: a check saved on another build is not used.
check "mac-permissions without Full Disk Access after a macOS update: the saved check is not used, says why, exit 2" "1|exit=2" \
    "$(mpx MACOS_BUILD=25C60 | grep -c '^mac-permissions: the saved check (read [0-9-]* [0-9:]*, macOS build 25C56) is from before this macOS (build 25C60), and this shell cannot read macOS.s list')|$(mpx MACOS_BUILD=25C60 | tail -1)"
rm -rf "$mp/state"
check "mac-permissions without Full Disk Access and no saved check: says why, exit 2" "1|exit=2" \
    "$(mpx | grep -c '^mac-permissions: cannot read macOS.s permission list here: it needs Full Disk Access')|$(mpx | tail -1)"
rm -f "$mp/unreadable"
# The apply's to-do list: one to-do for everything mac-permissions --brief lists; nothing when all are allowed; only a
# NOTE (not a to-do) where it cannot read the list.
render darwin run_after_99_assert_requirements.sh.tmpl | sed -n '/^check_permissions() {/,/^}/p' > "$work/perm-check.sh"
check "only the Macs check privacy permissions" "1 0" \
    "$(render darwin run_after_99_assert_requirements.sh.tmpl | grep -cx 'check_permissions') $(render omarchy run_after_99_assert_requirements.sh.tmpl | grep -c 'check_permissions')"
perm_check() { # perm_check EXIT LINE...: check_permissions with a stub mac-permissions that prints the lines
    local rc="$1"; shift
    { echo '#!/bin/sh'; for l in "$@"; do printf 'echo %q\n' "$l"; done; echo "exit $rc"; } > "$mp/bin/mac-permissions"
    chmod +x "$mp/bin/mac-permissions"
    MAC_PERMISSIONS_BIN="$mp/bin/mac-permissions" bash -c 'note() { echo "NOTE: $1"; todo "$1"; }; todo() { echo "TODO: $1"; }; source "$0"; check_permissions' "$work/perm-check.sh" 2>&1 | paste -sd'|' -
}
check "apply: all allowed is one OK line, no to-do" "OK:   privacy permissions (mac-permissions)" "$(perm_check 0)"
check "apply: what needs a hand is one to-do, joined, with the fix" \
    "TODO: Privacy permissions to allow: A: x denied; B: y not asked yet. Fix: at the Mac, mac-permissions --open opens each page" \
    "$(perm_check 1 'A: x denied' 'B: y not asked yet' | tr '|' '\n' | grep '^TODO')"
check "apply: a list it cannot read is a NOTE, never a to-do" "NOTE: privacy permissions not checked here: cannot read" \
    "$(perm_check 2 'mac-permissions: cannot read')"
check "apply: no mac-permissions installed, silent" "" \
    "$(MAC_PERMISSIONS_BIN="$mp/none" bash -c 'source "$0"; check_permissions' "$work/perm-check.sh" 2>&1)"
check "screen-text without ocr-image: names the fix, exits 1" "1 1" \
    "$(ST="$st" OCR_IMAGE="$st/none" bash dot_local/bin/executable_screen-text > "$work/st.out" 2>&1; echo $?) $(grep -c 'xcode-select --install' "$work/st.out")"
check "screen-text leaves no scratch folder behind" "0" "$(mkdir -p "$st/tmp" && TMPDIR="$st/tmp" stx > /dev/null; find "$st/tmp" -mindepth 1 | wc -l | tr -d ' ')"
check "run_after_93 (ocr-image build) renders on the Macs only, valid bash" "ok ok 0 0" \
    "$(render darwin run_after_93_macos_ocr_image.sh.tmpl | bash -n && echo ok) $(render intel run_after_93_macos_ocr_image.sh.tmpl | bash -n && echo ok) $(render omarchy run_after_93_macos_ocr_image.sh.tmpl | wc -c | tr -d ' ') $(render ubuntu run_after_93_macos_ocr_image.sh.tmpl | wc -c | tr -d ' ')"
ob="$work/ob"
mkdir -p "$ob/bin" "$ob/home/.local/share/ocr-image"
cp dot_local/share/ocr-image/main.swift "$ob/home/.local/share/ocr-image/"
printf '#!/bin/sh\necho "swiftc $*" >> "$OB/log"; out=""; while [ $# -gt 0 ]; do [ "$1" = -o ] && out="$2"; shift; done; printf "#!/bin/sh\\n" > "$out"; chmod +x "$out"\n' > "$ob/bin/swiftc"
printf '#!/bin/sh\n[ -e "$OB/no-clt" ] && exit 2; echo /Library/Developer/CommandLineTools\n' > "$ob/bin/xcode-select"
chmod +x "$ob/bin/"*
render darwin run_after_93_macos_ocr_image.sh.tmpl > "$work/ob.sh"
ocrb() { rm -f "$ob/log"; OB="$ob" HOME="$ob/home" PATH="$ob/bin:$PATH" bash "$work/ob.sh" 2>&1; }
touch "$ob/no-clt"
check "ocr-image build without the Xcode tools: says so, no swiftc, exit 0" "1 no 0" \
    "$(ocrb | grep -c 'xcode-select --install') $([[ -e "$ob/log" ]] && echo yes || echo no) $(ocrb > /dev/null; echo $?)"
rm -f "$ob/no-clt"
check "ocr-image build: swiftc into a scratch file, then chmod 755 and mv into ~/.local/bin, each printed" "1 1 yes" \
    "$(ocrb | grep -c '^+ swiftc -O -o .*/ocr-image\.[A-Za-z0-9]* .*/main\.swift$') $(grep -c '^+ mv ' <(ocrb; rm -f "$ob/home/.local/bin/ocr-image"; ocrb)) $([[ -x "$ob/home/.local/bin/ocr-image" ]] && echo yes || echo no)"
check "ocr-image build again with the same source: nothing runs" "" "$(ocrb)"
echo stale > "$ob/home/.local/bin/ocr-image.source-sha256"
check "ocr-image build after the source changed: built again" "1" "$(ocrb | grep -c '^+ swiftc')"
# dictation-switch: one template per OS. macOS writes the state file atomically and pokes Hammerspoon; Omarchy hands
# over to the guide's switch.sh. Stub HOME and stub `open`; --dry-run writes nothing.
render darwin dot_local/bin/executable_dictation-switch.tmpl > "$work/ds-darwin"
render omarchy dot_local/bin/executable_dictation-switch.tmpl > "$work/ds-omarchy"
check "dictation-switch renders to valid bash on darwin and omarchy" "ok ok" \
    "$(bash -n "$work/ds-darwin" && echo ok) $(bash -n "$work/ds-omarchy" && echo ok)"
check "dictation-switch is deployed on darwin and omarchy, not on other Linux" "yes yes no" \
    "$(manages darwin .local/bin/dictation-switch) $(manages omarchy .local/bin/dictation-switch) $(manages ubuntu .local/bin/dictation-switch)"
dsh="$work/dshome"
mkdir -p "$dsh/bin" "$dsh/guides/omarchy/dictation"
printf '#!/bin/sh\necho "open $*" >> "$HOME/open.log"\n' > "$dsh/bin/open"
chmod +x "$dsh/bin/open"
printf '#!/bin/sh\necho "switch.sh $*" >> "$HOME/switch.log"\n' > "$dsh/guides/omarchy/dictation/switch.sh"
chmod +x "$dsh/guides/omarchy/dictation/switch.sh"
ds() { # ds darwin|omarchy ARGS...
    local f="$work/ds-$1"; shift
    HOME="$dsh" XDG_STATE_HOME="$dsh/state" PATH="$dsh/bin:$PATH" bash "$f" "$@" 2>&1 | sed "s#$dsh#HOME#g" | paste -sd'|' -
}
check "darwin dry-run apple prints every command exactly as it would run, and runs none (not even mktemp)" \
    "+ mkdir -p HOME/state/dictation|+ tmp=\$(mktemp HOME/state/dictation/backend.XXXXXX)|+ printf '%s\\n' apple > HOME/state/dictation/backend.XXXXXX|+ mv HOME/state/dictation/backend.XXXXXX HOME/state/dictation/backend|+ open -g hammerspoon://dictation-changed > /dev/null 2>&1 || echo Hammerspoon\\ is\\ not\\ running:\\ the\\ menu\\ bar\\ item\\ refreshes\\ at\\ its\\ next\\ start. >&2" \
    "$(ds darwin --dry-run apple)"
check "darwin dry-run leaves no state and no open call" "no no" \
    "$([[ -e "$dsh/state" ]] && echo yes || echo no) $([[ -e "$dsh/open.log" ]] && echo yes || echo no)"
ds darwin superwhisper > /dev/null
# shellcheck disable=SC2012 # a scratch folder of fixed names: ls lists it plainly
check "darwin superwhisper writes the state file (no temp file left) and opens the Hammerspoon URL" "superwhisper|backend|open -g hammerspoon://dictation-changed" \
    "$(cat "$dsh/state/dictation/backend")|$(ls "$dsh/state/dictation" | paste -sd, -)|$(cat "$dsh/open.log")"
check "darwin with no argument prints the current backend" "Dictation keys use: superwhisper" "$(ds darwin)"
ds darwin apple > /dev/null
check "darwin apple replaces the state file" "apple" "$(cat "$dsh/state/dictation/backend")"
check "darwin rejects voxtype and junk with exit 2" "2 2" \
    "$(HOME="$dsh" bash "$work/ds-darwin" voxtype > /dev/null 2>&1; echo $?) $(HOME="$dsh" bash "$work/ds-darwin" nonsense > /dev/null 2>&1; echo $?)"
check "omarchy dry-run superwhisper prints the switch.sh line and runs nothing" "+ exec HOME/guides/omarchy/dictation/switch.sh superwhisper|no" \
    "$(ds omarchy --dry-run superwhisper)|$([[ -e "$dsh/switch.log" ]] && echo yes || echo no)"
ds omarchy voxtype > /dev/null
check "omarchy voxtype runs switch.sh voxtype; no argument runs it bare" "switch.sh voxtype" "$(cat "$dsh/switch.log")"
rm -f "$dsh/switch.log"; ds omarchy > /dev/null
check "omarchy with no argument runs switch.sh with none" "switch.sh " "$(cat "$dsh/switch.log")"
rm -f "$dsh/switch.log"
check "omarchy dry-run with no argument prints the exec line and runs nothing" "+ exec HOME/guides/omarchy/dictation/switch.sh|no" \
    "$(ds omarchy --dry-run)|$([[ -e "$dsh/switch.log" ]] && echo yes || echo no)"
check "omarchy rejects apple with exit 2" "2" "$(HOME="$dsh" bash "$work/ds-omarchy" apple > /dev/null 2>&1; echo $?)"
rm -f "$dsh/guides/omarchy/dictation/switch.sh"
check "omarchy without the guide: a message and exit 1" "1" "$(HOME="$dsh" bash "$work/ds-omarchy" voxtype > /dev/null 2>&1; echo $?)"
check "Superwhisper is a cask, its app named in cask_apps" "yes yes" \
    "$(grep -q '^    "superwhisper",' .chezmoidata/packages.toml && echo yes || echo no) $(grep -qx 'superwhisper = "superwhisper.app"' .chezmoidata/packages.toml && echo yes || echo no)"

# check_dictation (darwin, read-only): Superwhisper CLI and first-launch notes; Apple's keys from stubbed `defaults`.
render darwin run_after_99_assert_requirements.sh.tmpl | sed -n '/^check_dictation() {/,/^}/p' > "$work/dict.sh"
check "only the Macs have the dictation check" "yes no" \
    "$(render darwin run_after_99_assert_requirements.sh.tmpl | grep -q '^check_dictation$' && echo yes || echo no) $(render omarchy run_after_99_assert_requirements.sh.tmpl | grep -q 'check_dictation' && echo yes || echo no)"
dk="$work/dk"
mkdir -p "$dk/bin" "$dk/home/.local/bin" "$dk/app"
cat > "$dk/bin/defaults" << 'EOF_DEFAULTS'
#!/bin/sh
case "$3" in
    AppleSymbolicHotKeys) [ -e "$DK/hotkeys" ] && cat "$DK/hotkeys" || exit 1 ;;
    AppleFnUsageType) [ -e "$DK/fn" ] && cat "$DK/fn" || exit 1 ;;
    completedOnboarding) [ "$2" = com.superduper.superwhisper ] && [ -e "$DK/onboarded" ] && echo 1 || exit 1 ;;
    *) exit 1 ;;
esac
EOF_DEFAULTS
chmod +x "$dk/bin/defaults"
hotkeys() { # hotkeys ENABLED TYPE PARAM...: the real shape (4-space indent at the 164 line), others around it
    local enabled="$1" type="$2" params="" p; shift 2
    for p in "$@"; do params="$params                $p,
"; done
    params="${params%,
}"
    cat > "$dk/hotkeys" << EOF_HK
{
    163 =     {
        enabled = 0;
        value =         {
            parameters =             (
                65535,
                96,
                8388608
            );
            type = standard;
        };
    };
    164 =     {
        enabled = $enabled;
        value =         {
            parameters =             (
$params
            );
            type = $type;
        };
    };
    165 =     {
        enabled = 1;
        value =         {
            parameters =             (
                65535,
                1,
                8388608
            );
            type = standard;
        };
    };
}
EOF_HK
}
dict() { DK="$dk" HOME="$dk/home" SUPERWHISPER_APP="$dk/app/superwhisper.app" PATH="$dk/bin:$PATH" bash -c 'note() { echo "NOTE: $1"; todo "$1"; }; todo() { echo "TODO: $1"; }; source "$0"; check_dictation' "$work/dict.sh" 2>&1 | paste -sd'|' -; }
check "no Superwhisper, no Apple keys readable: only the info line, no to-do (Apple's dictation stays as macOS has it)" "INFO: Apple dictation keys: none detected" "$(dict)"
mkdir -p "$dk/app/superwhisper.app"
check "Superwhisper without CLI and setup: two notes (CLI install command for the vocabulary, first launch)" "2 1 1 1" \
    "$(dict | tr '|' '\n' | grep -c '^NOTE:') $(dict | grep -c 'install-cli.sh | SUPERWHISPER_BINDIR=\$HOME/.local/bin bash') $(dict | grep -c 'shared vocabulary') $(dict | grep -c 'open Superwhisper once and finish its setup (microphone and Accessibility permissions)')"
check "over SSH the same notes (read from defaults, not ~/Documents)" "2" "$(SSH_CONNECTION='1 2 3 4' SSH_TTY=/dev/ttys001 dict | tr '|' '\n' | grep -c '^NOTE:')"
printf '#!/bin/sh\n' > "$dk/home/.local/bin/superwhisper"; chmod +x "$dk/home/.local/bin/superwhisper"
check "CLI present, setup not done: only the first-launch note" "1 0" \
    "$(dict | tr '|' '\n' | grep -c '^NOTE: open Superwhisper once') $(dict | grep -c 'install-cli.sh')"
mkdir -p "$dk/home/Documents/superwhisper/settings"; echo '{}' > "$dk/home/Documents/superwhisper/settings/settings.json"
check "a settings file alone does not count as the setup done" "1" "$(dict | tr '|' '\n' | grep -c '^NOTE: open Superwhisper once')"
touch "$dk/onboarded"
check "CLI present and setup done (completedOnboarding = 1): no Superwhisper note" "0 1" \
    "$(dict | tr '|' '\n' | grep -c '^NOTE:') $(dict | grep -c 'OK:   Superwhisper has been opened')"
hotkeys 1 modifier 262144 4294705151
check "Control twice only: reported, no to-do" "INFO: Apple dictation keys: Control twice|0" "$(dict | tr '|' '\n' | grep INFO)|$(dict | tr '|' '\n' | grep -c '^TODO:')"
echo 3 > "$dk/fn"
check "Control twice and Globe (AppleFnUsageType 3): both reported, no to-do" "INFO: Apple dictation keys: Control twice, Globe twice|0" \
    "$(dict | tr '|' '\n' | grep INFO)|$(dict | tr '|' '\n' | grep -c '^TODO:')"
hotkeys 0 modifier 262144 4294705151; rm -f "$dk/fn"
check "dictation shortcut disabled: none detected" "INFO: Apple dictation keys: none detected" "$(dict | tr '|' '\n' | grep INFO)"
hotkeys 1 modifier 8388608 4286578687
check "Globe twice in the shortcut: reported as Globe twice" "INFO: Apple dictation keys: Globe twice" "$(dict | tr '|' '\n' | grep INFO)"
hotkeys 1 modifier 1048576 4293918463
check "another modifier: reported with its number" "INFO: Apple dictation keys: modifier 1048576" "$(dict | tr '|' '\n' | grep INFO)"
hotkeys 1 standard 65535 59 262144
check "164 as a standard key shortcut (three parameters) is not read as a modifier" "INFO: Apple dictation keys: none detected" "$(dict | tr '|' '\n' | grep INFO)"
if [[ -n "$luac_bin" ]]; then
    check "window keys render and compile" ok "$("$luac_bin" -p "$work/wk.lua" 2>&1 && echo ok)"
fi
if [[ -n "$lua_bin" ]]; then
    # globalDesktop: macOS numbers desktops across screens in Mission Control's order; full-screen apps (type 4) are
    # not desktops; the main display may be listed as "Main"; macOS has shortcuts for Desktop 1-16 only.
    check "window keys: hidden desktop keys (by key code) and modifiers come from macos.toml" "16|18 19 29 39|ctrl alt shift" "$("$lua_bin" - "$work/wk.lua" << 'EOF_LUA'
hs = {}
local M = dofile(arg[1])
io.write(#M.HIDDEN.keys, "|", M.HIDDEN.keys[1], " ", M.HIDDEN.keys[2], " ", M.HIDDEN.keys[10], " ", M.HIDDEN.keys[16], "|", table.concat(M.HIDDEN.mods, " "))
EOF_LUA
)"
    check "window keys: per-screen desktop N to macOS's global Desktop number" \
        "2 8 6|10 2 98|nil 2 nil|1 8 1|nil 8 nil|16 8 306" "$("$lua_bin" - "$work/wk.lua" << 'EOF_LUA'
hs = {}
local M = dofile(arg[1])
local function display(id, ids)
  local spaces = {}
  for _, x in ipairs(ids) do spaces[#spaces + 1] = { ManagedSpaceID = math.abs(x), type = x < 0 and 4 or 0 } end
  return { ["Display Identifier"] = id, Spaces = spaces }
end
local laptop = { 1, 6, 8, 4, 7, 5, 9, 10 }
local d = { display("A", laptop), display("B", { 89, -200, 98 }) }
local main = { display("Main", laptop), display("B", { 89, 98 }) }
local three = { display("A", laptop), display("B", { 89, 98 }), display("C", { 301, 302, 303, 304, 305, 306, 307, 308 }) }
local out = {}
local function add(...) local r = table.pack(...); out[#out + 1] = tostring(r[1]) .. " " .. tostring(r[2]) .. " " .. tostring(r[3]) end
add(M.globalDesktop(d, "A", true, 2))
add(M.globalDesktop(d, "B", false, 2))
add(M.globalDesktop(d, "B", false, 3))
add(M.globalDesktop(main, "A", true, 1))
add(M.globalDesktop(three, "C", false, 7))
add(M.globalDesktop(three, "C", false, 6))
io.write(table.concat(out, "|"))
EOF_LUA
)"
    # Caps Lock (F18) as a one-key prefix: M.capsKey(kind, key, shift, isRepeat, now) -> action, consume. Each step is
    # "kind:key[:shift][:repeat][@seconds]" (time defaults to 50 ms after the step before); the result lists each
    # step's action (or -) and c/p (consumed/passed).
    caps() { "$lua_bin" - "$work/wk.lua" "$@" << 'EOF_LUA'
hs = {}
local M = dofile(arg[1])
local out, t = {}, 0
for i = 2, #arg do
  local step, at = arg[i]:match("^([^@]+)@?(.*)$")
  t = at ~= "" and tonumber(at) or t + 0.05
  local kind, key, a, b = step:match("^(%a+):([^:]+):?(%a*):?(%a*)$")
  local action, consume = M.capsKey(kind, key, a == "shift" or b == "shift", a == "repeat" or b == "repeat", t)
  out[#out + 1] = (action or "-") .. "/" .. (consume and "c" or "p")
end
io.write(table.concat(out, " "))
EOF_LUA
    }
    caps_extra() { "$lua_bin" - "$work/wk.lua" "$@" << 'EOF_LUA'
hs = {}
local M = dofile(arg[1])
M.extra = { c = true, ["shift+c"] = true }
local out, t = {}, 0
for i = 2, #arg do
  local step, at = arg[i]:match("^([^@]+)@?(.*)$")
  t = at ~= "" and tonumber(at) or t + 0.05
  local kind, key, a, b = step:match("^(%a+):([^:]+):?(%a*):?(%a*)$")
  local action, consume = M.capsKey(kind, key, a == "shift" or b == "shift", a == "repeat" or b == "repeat", t)
  out[#out + 1] = (action or "-") .. "/" .. (consume and "c" or "p")
end
io.write(table.concat(out, " "))
EOF_LUA
    }
    check "caps: a lone tap toggles capitals" "-/c toggle-caps/c" "$(caps down:f18 up:f18)"
    check "caps: auto-repeat while held still toggles once" "-/c -/c -/c toggle-caps/c" "$(caps down:f18 down:f18:repeat down:f18:repeat up:f18)"
    check "caps: held with a window key focuses and never toggles" "-/c focus left/c -/c -/c" "$(caps down:f18 down:left up:left up:f18)"
    check "caps: Shift+arrow swaps, digits go and send, L tiles, U rescues" "-/c swap right/c go 3/c send 3/c tile/c rescue/c -/c -/c" \
        "$(caps down:f18 down:right:shift down:3 down:3:shift down:l down:u down:a up:f18)"
    check "caps: outside the layer nothing is touched" "-/p -/p" "$(caps down:left up:left)"
    check "caps: a held arrow's auto-repeat keeps moving focus" "-/c focus left/c focus left/c" "$(caps down:f18 down:left down:left:repeat)"
    check "caps: auto-repeat never repeats go, send, tile or rescue" "-/c go 3/c -/c send 3/c -/c tile/c -/c" \
        "$(caps down:f18 down:3 down:3:repeat down:3:shift down:3:shift:repeat down:l down:l:repeat)"
    check "caps: a key pressed before Caps is released normally" "-/p -/c -/p" "$(caps down:h down:f18 up:h)"
    check "caps: a window key held past Caps's release stays swallowed until it comes up" "-/c focus left/c -/c -/c -/c" \
        "$(caps down:f18 down:left up:f18 down:left:repeat up:left)"
    check "caps: rolling fast from Caps onto a letter is a Caps tap, and the letter is typed" "-/c toggle-caps/p -/c -/p" \
        "$(caps down:f18@0 down:n@0.1 up:f18@0.15 up:n@0.2)"
    check "caps: a letter while Caps is really held does nothing" "-/c -/c -/c" "$(caps down:f18@0 down:a@0.5 up:a@0.6)"
    check "caps: a layer stuck after a missed Caps release lets typing through after 3 s" "-/c -/p" "$(caps down:f18@0 down:a@5)"
    check "caps: a registered key gives its extra action, Shift as its own key" "-/c extra c/c extra shift+c/c -/c" \
        "$(caps_extra down:f18@0 down:c@0.5 down:c:shift up:f18)"
    check "caps: an extra key's auto-repeat does not repeat it" "-/c extra c/c -/c" "$(caps_extra down:f18@0 down:c@0.5 down:c:repeat)"
    check "caps: an unregistered letter is still swallowed" "-/c -/c" "$(caps_extra down:f18@0 down:q@0.5)"
    check "caps: rolling fast onto a registered letter is still a Caps tap" "-/c toggle-caps/p" "$(caps_extra down:f18@0 down:c@0.1)"
    # Next-key mode: the step "arm" arms it as Caps+O's function would (3 s from that step); "O" is a registered key.
    caps_next() { "$lua_bin" - "$work/wk.lua" "$@" << 'EOF_LUA'
hs = {}
local M = dofile(arg[1])
M.extra = { o = true }
local out, t = {}, 0
for i = 2, #arg do
  local step, at = arg[i]:match("^([^@]+)@?(.*)$")
  t = at ~= "" and tonumber(at) or t + 0.05
  if step == "arm" then
    M.armAwait(t, 3)
    out[#out + 1] = "arm"
  else
    local kind, key, a, b = step:match("^(%a+):([^:]+):?(%a*):?(%a*)$")
    local action, consume = M.capsKey(kind, key, a == "shift" or b == "shift", a == "repeat" or b == "repeat", t)
    out[#out + 1] = (action or "-") .. "/" .. (consume and "c" or "p")
  end
end
io.write(table.concat(out, " "))
EOF_LUA
    }
    check "next key: Caps held through O and the letter" "-/c extra o/c arm -/c next c/c -/c -/c" \
        "$(caps_next down:f18@0 down:o@0.5 arm up:o down:c up:c up:f18)"
    check "next key: Caps released after O, the letter still picks, and Caps's release does not toggle" "-/c extra o/c arm -/c -/c next c/c -/c" \
        "$(caps_next down:f18@0 down:o@0.5 arm up:o up:f18 down:c up:c)"
    check "next key: Esc cancels" "-/c extra o/c arm next escape/c" "$(caps_next down:f18@0 down:o@0.5 arm down:escape)"
    check "next key: a later letter with Caps up passes (one-shot)" "arm next c/c -/c -/p" "$(caps_next arm down:c up:c down:a)"
    check "next key: wins over a built-in (1 is next 1, not desktop 1)" "-/c extra o/c arm next 1/c" "$(caps_next down:f18@0 down:o@0.5 arm down:1)"
    check "next key: past the deadline it disarms and typing passes" "arm -/p" "$(caps_next arm@0 down:c@3.5)"
    check "next key: O's own auto-repeat does not pick O" "-/c extra o/c arm -/c next c/c" "$(caps_next down:f18@0 down:o@0.5 arm down:o:repeat down:c)"
    check "next key: the pick's repeats and release are swallowed" "arm next c/c -/c -/c -/p" "$(caps_next arm down:c down:c:repeat up:c down:a)"
    check "caps: F is fill" "-/c fill/c" "$(caps down:f18@0 down:f@0.5)"
    check "caps: rolling fast Caps then F is a Caps tap and types F" "-/c toggle-caps/p" "$(caps down:f18@0 down:f@0.1)"
    check "next key: an auto-repeat while armed is not the pick" "-/c extra o/c arm -/c" "$(caps_next down:f18@0 down:o@0.5 arm down:o:repeat)"
    check "next key: a repeat of another key is not the pick either" "arm -/p" "$(caps_next arm@0 down:c:repeat@0.1)"
    rearm() { "$lua_bin" - "$work/wk.lua" << 'EOF_LUA'
local out = {}
hs = { timer = { secondsSinceEpoch = function() return 0 end, doAfter = function() return { stop = function() end } end },
  alert = { show = function(m) out[#out + 1] = "alert " .. m end } }
local M = dofile(arg[1])
M.awaitNext(function(k) out[#out + 1] = "first " .. tostring(k) end)
M.awaitNext(function(k) out[#out + 1] = "second " .. tostring(k) end)
local action = M.capsKey("down", "c", false, false, 0.5)
out[#out + 1] = action
io.write(table.concat(out, "|"))
EOF_LUA
    }
    check "awaitNext while armed cancels the earlier wait with nil, then the new one picks" "first nil|next c" "$(rearm)"
    fill_plan() { "$lua_bin" - "$work/wk.lua" << 'EOF_LUA'
hs = {}
local M = dofile(arg[1])
local rec = { from = { x = 10, y = 10, w = 500, h = 400 }, to = { x = 0, y = 25, w = 1440, h = 875 } }
io.write(table.concat({
  M.fillDecision(nil, rec.to),
  M.fillDecision(rec, { x = 0, y = 25, w = 1440, h = 875 }),
  M.fillDecision(rec, { x = 100, y = 25, w = 1440, h = 875 }),
  M.fillDecision(rec, { x = 10, y = 10, w = 500, h = 400 }),
}, " "))
EOF_LUA
    }
    check "fill: first press fills, again on the filled frame restores, a moved or restored window fills again" "fill restore fill fill" "$(fill_plan)"
    # addKey and postPrefixKey (window_keys), under a minimal hs: a failing bind leaves nothing registered, a failing
    # key function alerts, an unknown key code is an assertion with a clear message.
    keys_api() { "$lua_bin" - "$work/wk.lua" "$1" << 'EOF_LUA'
local failBind = arg[2] == "bind-fails"
local nilBind = arg[2] == "bind-nil"
local alerts, binds = {}, 0
hs = {
  hotkey = { bind = function(_, key, fn) if failBind then error("hotkey " .. key .. " taken") end if nilBind then return nil end binds = binds + 1 hs.pressed = fn return {} end },
  alert = { show = function(m) alerts[#alerts + 1] = m end },
  keycodes = { map = {} },
  eventtap = { event = { properties = {} } },
}
local M = dofile(arg[1])
local out = {}
if arg[2] == "bind-fails" or arg[2] == "bind-nil" then
  local ok, err = M.addKey("c", false, function() end)
  out[#out + 1] = tostring(ok) .. " " .. tostring(err) .. " extra=" .. tostring(M.extra.c) .. " hotkeys=" .. #(M.hotkeys or {})
elseif arg[2] == "hotkey-errors" or arg[2] == "caps-errors" then
  M.addKey("c", false, function() error("boom") end)
  if arg[2] == "hotkey-errors" then hs.pressed() else
    local action = M.capsKey("down", "f18", false, false, 0) or M.capsKey("down", "c", false, false, 1)
    M.capsKey("down", "c", false, false, 1)
  end
  out[#out + 1] = alerts[1] and alerts[1]:gsub("^(Caps key c: ).-: ", "%1") or "no alert"
elseif arg[2] == "no-hotkey" then
  out[#out + 1] = tostring(M.addKey("v", false, function() end, { hotkey = false })) .. " binds=" .. binds .. " extra=" .. type(M.extra.v)
elseif arg[2] == "own-key" then
  local ok, err = pcall(M.addKey, "l", false, function() end)
  out[#out + 1] = tostring(ok) .. " " .. tostring(err):gsub("^.-: ", "")
elseif arg[2] == "unknown-code" then
  local ok, err = pcall(M.postPrefixKey, "nope")
  out[#out + 1] = tostring(ok) .. " " .. tostring(err):gsub("^.-:%d+: ", "")
end
io.write(table.concat(out, " "))
EOF_LUA
    }
    check "addKey: a failing hotkey bind returns nil and the error, and leaves no key registered" "nil hotkey c taken extra=nil hotkeys=0" "$(keys_api bind-fails | sed 's/^nil [^ ]*: /nil /')"
    check "addKey: a bind that returns nil (combination not enabled) returns nil and a message, and leaves no key registered" "nil hotkey could not be enabled extra=nil hotkeys=0" "$(keys_api bind-nil)"
    check "addKey: opts.hotkey = false binds nothing but registers the Caps key" "true binds=0 extra=function" "$(keys_api no-hotkey)"
    check "addKey: refuses a built-in window key" "false l is already a window key" "$(keys_api own-key)"
    check "addKey: an error in the function alerts from the hotkey" "Caps key c: boom" "$(keys_api hotkey-errors | sed 's/boom.*/boom/')"
    check "postPrefixKey: an unknown key is an assertion with a clear message" "false window_keys: no key code for nope" "$(keys_api unknown-code)"
    # Send and go to desktop under a stand-in Hammerspoon (tests/hammerspoon-stub.lua): key codes, never key names;
    # the mouse button always comes back up; nothing is clicked while keys are held or on a button.
    stub() { "$lua_bin" tests/hammerspoon-stub.lua "$work/wk.lua" "$1"; }
    check "showDesktop (window picker): presses Desktop 2, then releases the shortcut's modifiers, or they stay held" \
        "key-down 19 ctrl+alt+shift tagged | key-up 19 ctrl+alt+shift tagged | key-up 59  tagged | key-up 58  tagged | key-up 56  tagged" "$(stub show-desktop)"
    check "send: waits for released keys, holds the title bar, presses Desktop 2 by key code, lets go, mouse back" \
        "move | mouse-down | mouse-drag | key-down 19 ctrl+alt+shift tagged | key-up 19 ctrl+alt+shift tagged | mouse-up | move" "$(stub send)"
    check "send: keys still held after 2 s: refused, nothing clicked" "alert: Let go of the keys to send the window" "$(stub held)"
    check "send: the grab spot is a button: refused, nothing clicked" \
        "alert: No empty title-bar spot to hold this window by (hammerspoon://window-keys-probe)" "$(stub button)"
    check "send: a failing key press still lets go of the mouse button" "move | mouse-down | mouse-drag | mouse-up | move | alert: Could not press macOS's desktop shortcut" "$(stub key-fails)"
    remap='/usr/bin/hidutil property --set {"UserKeyMapping":[{"HIDKeyboardModifierMappingSrc":30064771129,"HIDKeyboardModifierMappingDst":30064771181}]}'
    clear='/usr/bin/hidutil property --set {"UserKeyMapping":[]}'
    check "Hammerspoon owns the Caps Lock remap: set at start, after a USB device, wake and unlock; cleared when it quits" \
        "$remap | $remap | $remap | $remap | $clear" "$(stub remap-watch)"
    check "go: presses Desktop 2 by key code at once, while the prefix is still held" "key-down 19 ctrl+alt+shift tagged | key-up 19 ctrl+alt+shift tagged" "$(stub go-held)"
    check "go: keys held for good: still presses, no refusal" "key-down 19 ctrl+alt+shift tagged | key-up 19 ctrl+alt+shift tagged" "$(stub go-held-long)"
fi
kv() { render "$1" "$2" > "$work/kv.sh"; printf '%b' "$3" | bash "$work/kv.sh" | grep -v '^# Set by chezmoi' | paste -sd'|' -; }
check "kitty on macOS: keeps the rest, sets copy on select and left Option as Alt" "include t.conf|font_size 11||copy_on_select clipboard|macos_option_as_alt left" \
    "$(kv darwin dot_config/kitty/modify_kitty.conf.tmpl 'include t.conf\ncopy_on_select no\nfont_size 11\n')"
check "kitty on Omarchy: copy on select only" "include t.conf||copy_on_select clipboard" "$(kv omarchy dot_config/kitty/modify_kitty.conf.tmpl 'include t.conf\n')"
check "Ghostty on macOS: copy on select and left Option as Alt, comments kept" "# copy-on-select = false|font-size = 11||copy-on-select = clipboard|macos-option-as-alt = left|confirm-close-surface = true" \
    "$(kv darwin dot_config/ghostty/modify_config.tmpl '# copy-on-select = false\ncopy-on-select = true\nfont-size = 11\n' | tr '|' '\n' | grep -vE '^keybind = (cmd\+b|term|chain=)' | paste -sd'|' -)"
render omarchy dot_config/ghostty/modify_config.tmpl > "$work/ghostty.sh"
check "Ghostty: second run changes nothing" "$(printf 'a = 1\n' | bash "$work/ghostty.sh")" "$(printf 'a = 1\n' | bash "$work/ghostty.sh" | bash "$work/ghostty.sh")"
# Ghostty on Omarchy gives Ctrl+Enter (Claude Code), Alt+1..9 and Ctrl+Alt+arrows (Herdr) to the program; a keybind
# line is matched by its trigger, so Omarchy's other bindings stay.
ghostty_out="$(printf 'keybind = shift+enter=csi:13;2u\nkeybind = ctrl+enter=toggle_fullscreen\n' | bash "$work/ghostty.sh")"
check "Ghostty on Omarchy: Omarchy's own key bindings kept" 1 "$(grep -cxF 'keybind = shift+enter=csi:13;2u' <<< "$ghostty_out")"
check "Ghostty on Omarchy: one Ctrl+Enter line, handed to the program" "keybind = ctrl+enter=unbind" "$(grep -F 'ctrl+enter' <<< "$ghostty_out")"
check "Ghostty on Omarchy: Alt+1..9 (both forms) and Ctrl+Alt+arrows handed to the program" "18 4" \
    "$(grep -cE '^keybind = alt\+(digit_)?[1-9]=unbind$' <<< "$ghostty_out") $(grep -cE '^keybind = ctrl\+alt\+arrow_(up|down|left|right)=unbind$' <<< "$ghostty_out")"
check "Ghostty on Omarchy: second run changes nothing, key bindings included" "$ghostty_out" "$(bash "$work/ghostty.sh" <<< "$ghostty_out")"
check "Ghostty on macOS: keys left to Ghostty (it uses Cmd)" 0 "$(render darwin dot_config/ghostty/modify_config.tmpl > "$work/ghostty-mac.sh"; printf 'a = 1\n' | bash "$work/ghostty-mac.sh" | grep -c '^keybind = [^t].*=unbind')"
# The terminal leader: Cmd-b (macOS) / Super-b (Omarchy), then tmux's letters for Ghostty's own tabs and splits.
ghostty_lead="$(printf 'config-file = ?"~/.local/state/omarchy/current/theme/ghostty.conf"\nconfirm-close-surface=false\nkeybind = shift+enter=csi:13;2u\n' | bash "$work/ghostty.sh")"
check "Ghostty on Omarchy: Super-b opens the term table" 1 "$(grep -cxF 'keybind = super+b=activate_key_table:term' <<< "$ghostty_lead")"
check "Ghostty on Omarchy: any other key after the leader closes it, swallowed" 1 "$(grep -cxF 'keybind = term/catch_all=deactivate_key_table' <<< "$ghostty_lead")"
# A bare Shift press is a key event too: it must not reach catch_all and close the table before Shift+5 (%) arrives.
check "Ghostty on Omarchy: bare Shift presses keep the leader open" 4 "$(grep -cxE 'keybind = term/(shift\+)?shift_(left|right)=ignore' <<< "$ghostty_lead")"
check "Ghostty on Omarchy: bare Alt / Option presses keep the leader open for Alt+arrows" 4 "$(grep -cxE 'keybind = term/(alt\+)?alt_(left|right)=ignore' <<< "$ghostty_lead")"
check "Ghostty on Omarchy: shifted tmux keys spelled with Shift (Ghostty matches modifiers exactly)" "4 0" \
    "$(grep -cE '^keybind = term/shift\+(digit_5|quote|digit_7|slash)=' <<< "$ghostty_lead") $(grep -cE '^keybind = term/[%"&?]=' <<< "$ghostty_lead")"
check "Ghostty on Omarchy: every leader action closes the table after it" "" \
    "$(awk '/^keybind = term\// && !/=(ignore|deactivate_key_table|deactivate_all_key_tables)$/ { getline nxt; if (nxt != "keybind = chain=deactivate_key_table") print }' <<< "$ghostty_lead")"
# Plan A (2026-11-21): r reloads, as after tmux's and Herdr's prefix; Alt+arrows resize a step and stay in resize mode
# (tmux and Herdr resize on prefix Alt+arrows); Shift+e equalizes (tmux E), = kept.
check "Ghostty on Omarchy: leader r reloads the config" "keybind = term/r=reload_config|keybind = chain=deactivate_key_table" \
    "$(grep -A1 -xF 'keybind = term/r=reload_config' <<< "$ghostty_lead" | paste -sd'|' -)"
check "Ghostty on Omarchy: leader Alt+arrows resize 40 px, then resize mode" 4 \
    "$(for d in left down up right; do grep -A2 -xF "keybind = term/alt+arrow_$d=resize_split:$d,40" <<< "$ghostty_lead" | paste -sd'|' -; done | grep -cxE 'keybind = term/alt\+arrow_[a-z]+=resize_split:[a-z]+,40\|keybind = chain=deactivate_key_table\|keybind = chain=activate_key_table:term_resize')"
check "Ghostty on Omarchy: resize mode keeps Alt+arrows at 40 px, h j k l at 20" "4 4" \
    "$(grep -cE '^keybind = term_resize/alt\+arrow_(left|down|up|right)=resize_split:(left|down|up|right),40$' <<< "$ghostty_lead") $(grep -cE '^keybind = term_resize/[hjkl]=resize_split:[a-z]+,20$' <<< "$ghostty_lead")"
check "Ghostty on Omarchy: leader Shift+e and = equalize" "2" "$(grep -cE '^keybind = term/(shift\+e|equal)=equalize_splits$' <<< "$ghostty_lead")"
check "Ghostty on Omarchy: resize table swallows the rest too" 1 "$(grep -cxF 'keybind = term_resize/catch_all=ignore' <<< "$ghostty_lead")"
check "Ghostty on Omarchy: Omarchy's theme include and own keys kept" "1 1" "$(grep -cF 'config-file = ?' <<< "$ghostty_lead") $(grep -cxF 'keybind = shift+enter=csi:13;2u' <<< "$ghostty_lead")"
check "Ghostty on Omarchy: closing asks first, one line" "confirm-close-surface = true" "$(grep -E '^confirm-close-surface' <<< "$ghostty_lead")"
check "Ghostty on Omarchy: leader block is idempotent" "$ghostty_lead" "$(bash "$work/ghostty.sh" <<< "$ghostty_lead")"
check "Ghostty on Omarchy: tmux's letters after the leader" "new_tab new_split:right new_split:down goto_split:left toggle_split_zoom goto_tab:9 close_tab" \
    "$(for t in c shift+digit_5 shift+quote h z digit_9 shift+digit_7; do grep -F "keybind = term/$t=" <<< "$ghostty_lead" | sed 's/^[^=]*=[^=]*=//'; done | xargs)"
check "Ghostty on Omarchy: every leader binding is distinct (awk kept all)" \
    "$(grep -cE '^keybind = (term|term_resize)/' <<< "$ghostty_lead")" "$(grep -E '^keybind = (term|term_resize)/' <<< "$ghostty_lead" | sort -u | wc -l | tr -d ' ')"
ghostty_mac_lead="$(printf 'a = 1\n' | bash "$work/ghostty-mac.sh")"
check "Ghostty on macOS: Cmd-b opens the term table, no Super-b" "1 0" \
    "$(grep -cxF 'keybind = cmd+b=activate_key_table:term' <<< "$ghostty_mac_lead") $(grep -c 'super+b' <<< "$ghostty_mac_lead")"
# chain= lines belong to the binding above them: the awk keeps a user's own chain with its binding, drops an old block's
# chains with their bindings, and never merges two chain lines into one setting.
ghostty_chain="$(printf 'keybind = ctrl+x=new_tab\nkeybind = chain=goto_tab:1\nfont-size = 11\n' | bash "$work/ghostty.sh")"
check "Ghostty: a user's chain line stays right after its binding" "keybind = chain=goto_tab:1" "$(grep -A1 -xF 'keybind = ctrl+x=new_tab' <<< "$ghostty_chain" | tail -1)"
check "Ghostty: chain lines survive a second run unchanged" "$ghostty_chain" "$(bash "$work/ghostty.sh" <<< "$ghostty_chain")"
check "Ghostty: an old block's chains go with their bindings" 0 \
    "$(printf 'keybind = term/c=new_window\nkeybind = chain=toggle_fullscreen\n' | bash "$work/ghostty.sh" | grep -cE 'new_window|toggle_fullscreen')"
check "Ghostty on macOS: closing asks first" 1 "$(grep -cxF 'confirm-close-surface = true' <<< "$ghostty_mac_lead")"
check "Ghostty: both platforms bind the same term letters" \
    "$(grep -E '^keybind = term' <<< "$ghostty_lead")" "$(grep -E '^keybind = term' <<< "$ghostty_mac_lead")"
if command -v jq > /dev/null 2>&1; then
    check "Herdr app on macOS: left Option as Alt, rest kept" '{"x":1,"option_as_alt":"left"}' "$(printf '{"x":1}' | bash dot_config/herdr-app/modify_settings.json | jq -c .)"
fi
check "darwin casks include kitty, Ghostty and the Herdr app" 3 "$(render darwin run_onchange_before_00_install_packages.sh.tmpl | grep -cE '^cask "(kitty|ghostty|herdr-app)"$')"
check "omarchy packages include kitty, Ghostty and the Herdr app" 3 "$(render omarchy run_onchange_before_00_install_packages.sh.tmpl | grep -oE '"(kitty|ghostty|herdr-app)"' | sort -u | wc -l | tr -d ' ')"

# ls: the system's own ls with colour only, on every host (replaces Omarchy's eza ls on purpose).
check "every host's ~/.aliases sets ls only to ls --color=auto" "alias ls='ls --color=auto'" "$(grep -E '^ *alias ls=' dot_aliases | xargs -0 | sed 's/^ *//' | tr -d '\n')"
for host in $hosts; do
    check "$host requirement check is valid bash" "" "$(render "$host" run_after_99_assert_requirements.sh.tmpl | bash -n 2>&1)"
done
check "omarchy requirement check leaves the zsh plugins to the package check" 0 \
    "$(render omarchy run_after_99_assert_requirements.sh.tmpl | grep -c 'for zsh_plugin in')"
check "darwin requirement check warns about missing zsh plugins" 1 \
    "$(render darwin run_after_99_assert_requirements.sh.tmpl | grep -c 'for zsh_plugin in zsh-autosuggestions zsh-syntax-highlighting')"

# ssh: the public config names no own machine. They come from ~/.ssh/config.d/*.conf in the private ~/.cfg repo
# (checked there by ~/guides/ssh-reachability/check.sh); this one only includes that folder, first.
for host in $hosts; do
    render "$host" private_dot_ssh/private_config.tmpl > "$work/$host.ssh_config"
    cfg="$work/$host.ssh_config.resolve"
    grep -v 'UseKeychain' "$work/$host.ssh_config" > "$cfg" # ssh -G here may not know macOS's UseKeychain
    check "$host ~/.ssh/config includes config.d/*.conf before any Host block" "Include config.d/*.conf" \
        "$(grep -m1 -E '^(Include|Host) ' "$work/$host.ssh_config")"
    check "$host ~/.ssh/config names no own machine, tailnet, DDNS name or home address" 0 \
        "$(grep -ciE 'ts\.net|ddns|tplinkdns|192\.168\.|\.local\b|HostKeyAlias|ProxyJump|^Host .*(works|mbp|macstudio)' "$work/$host.ssh_config")"
    check "$host ~/.ssh/config never forwards the agent" 0 "$(grep -ci 'ForwardAgent yes' "$work/$host.ssh_config")"
    check "$host ssh github.com goes to ssh.github.com:443 as git" "ssh.github.com 443 git" \
        "$(ssh -G -F "$cfg" github.com 2> /dev/null | awk '$1=="hostname"{h=$2} $1=="port"{p=$2} $1=="user"{u=$2} END{print h, p, u}')"
done
check "omarchy ~/.ssh/config has no work stanza" 0 "$(render omarchy private_dot_ssh/private_config.tmpl | grep -c 'internal')"

# tailscale wrapper: the Macs only (finds the CLI of whichever Tailscale variant is installed); Linux has the real one.
for host in darwin intel; do
    check "$host gets the tailscale wrapper" yes "$(manages "$host" .local/bin/tailscale)"
done
for host in omarchy arch ubuntu debian; do
    check "$host gets no tailscale wrapper (it would shadow /usr/bin/tailscale)" no "$(manages "$host" .local/bin/tailscale)"
done
check "tailscale wrapper is valid sh" "" "$(sh -n dot_local/bin/executable_tailscale 2>&1)"

# The requirement check suggests fixes from the host's own package manager, and leaves Omarchy's mise alone.
requirements=run_after_99_assert_requirements.sh.tmpl
for host in $hosts; do
    render "$host" "$requirements" > "$work/$host.requirements"
    check "$host requirement check is valid bash" "" "$(bash -n "$work/$host.requirements" 2>&1)"
done
for host in omarchy arch; do
    check "$host requirement check never suggests apt" 0 "$(grep -c 'apt-get' "$work/$host.requirements")"
done
check "arch requirement check suggests pacman for gitleaks" 1 "$(grep -c 'sudo pacman -S gitleaks' "$work/arch.requirements")"
# Omarchy installs packages only through its own command.
check "omarchy requirement check suggests omarchy pkg add for gitleaks" 1 "$(grep -c 'omarchy pkg add gitleaks' "$work/omarchy.requirements")"
check "omarchy requirement check never suggests pacman or sudo" 0 "$(grep -cE 'pacman|sudo' "$work/omarchy.requirements")"
check "omarchy requirement check reports missing listed packages" 1 "$(grep -c 'lists packages that are not installed. Fix: omarchy pkg add ' "$work/omarchy.requirements")"
# gh clones over SSH: the requirement check sets it (ensure_gh_ssh), printing the command; a stub gh keeps the setting
# in a file.
sed -n '/^ensure_gh_ssh() {/,/^}/p' "$work/omarchy.requirements" > "$work/gh_ssh.sh"
mkdir -p "$work/ghs/bin"
# The stub keeps the global value in proto and github.com's in hproto (get -h falls back to proto, as gh does).
cat > "$work/ghs/bin/gh" << 'EOF_GH'
#!/bin/sh
case "$1 $2 $3" in
    "config get -h") cat "$GHS/hproto" 2> /dev/null || cat "$GHS/proto" ;;
    "config set -h") echo "$6" > "$GHS/hproto"; echo "set-host" >> "$GHS/log" ;;
    "config get git_protocol") cat "$GHS/proto" ;;
    "config set git_protocol") echo "$4" > "$GHS/proto"; echo "set" >> "$GHS/log" ;;
esac
EOF_GH
chmod +x "$work/ghs/bin/gh"
gh_ssh() { GHS="$work/ghs" PATH="$work/ghs/bin:$PATH" bash -c 'note() { echo "NOTE: $1"; }; source "$0"; ensure_gh_ssh' "$work/gh_ssh.sh" 2>&1 | paste -sd'|' -; }
echo https > "$work/ghs/proto"; rm -f "$work/ghs/log" "$work/ghs/hproto"
check "gh on https everywhere: the apply sets both, printing the commands" \
    '$ gh config set git_protocol ssh|$ gh config set -h github.com git_protocol ssh|OK:   gh clones over SSH (set now)|ssh ssh|set set-host' \
    "$(gh_ssh)|$(cat "$work/ghs/proto") $(cat "$work/ghs/hproto")|$(paste -sd' ' "$work/ghs/log")"
rm -f "$work/ghs/log"
check "gh already on SSH: nothing set" "OK:   gh clones over SSH|no-set" "$(gh_ssh)|$([[ -e "$work/ghs/log" ]] && echo set || echo no-set)"
echo ssh > "$work/ghs/proto"; echo https > "$work/ghs/hproto"; rm -f "$work/ghs/log"
check "global ssh but github.com's own https (what gh auth login writes): only the host value is set" \
    '$ gh config set -h github.com git_protocol ssh|OK:   gh clones over SSH (set now)|ssh|set-host' \
    "$(gh_ssh)|$(cat "$work/ghs/hproto")|$(paste -sd' ' "$work/ghs/log")"
check "darwin requirement check uses the same gh step" 1 "$(render darwin run_after_99_assert_requirements.sh.tmpl | grep -c '^ensure_gh_ssh() {')"
# Ghostty's terminal leader on Omarchy needs Super+B free in Hyprland: the check warns when a SUPER-only B bind appears.
sed -n '/^check_super_b() {/,/^}/p' "$work/omarchy.requirements" > "$work/super_b.sh"
mkdir -p "$work/hypr-taken" "$work/hypr-free"
printf '#!/bin/sh\necho %s\n' "'[{\"modmask\":64,\"key\":\"B\",\"description\":\"Some app\"}]'" > "$work/hypr-taken/hyprctl"
printf '#!/bin/sh\necho %s\n' "'[{\"modmask\":65,\"key\":\"B\",\"description\":\"Browser\"}]'" > "$work/hypr-free/hyprctl"
chmod +x "$work/hypr-taken/hyprctl" "$work/hypr-free/hyprctl"
super_b() { PATH="$work/$1:$PATH" bash -c 'report() { echo "WARN: $2"; }; source "$0"; check_super_b' "$work/super_b.sh" 2>&1; }
check "omarchy requirement check warns when Hyprland takes Super+B" 1 "$(super_b hypr-taken | grep -c '^WARN: Hyprland binds Super+B (Some app)')"
mkdir -p "$work/hypr-undescribed"
printf '#!/bin/sh\necho %s\n' "'[{\"modmask\":64,\"key\":\"b\",\"description\":\"\",\"dispatcher\":\"exec\",\"arg\":\"foo\"}]'" > "$work/hypr-undescribed/hyprctl"
chmod +x "$work/hypr-undescribed/hyprctl"
check "omarchy requirement check warns about an undescribed Super+B bind, naming its dispatcher" 1 "$(super_b hypr-undescribed | grep -c '^WARN: Hyprland binds Super+B (exec foo)')"
check "omarchy requirement check: Super+Shift+B leaves Super+B free" "OK:   Super+B is free in Hyprland (terminal leader)" "$(super_b hypr-free)"
# A new Ghostty window joins the running Ghostty process, and on 2026-11-20 a reload (Ctrl+Shift+,) did not pick up new
# key bindings there: the hint says to quit Ghostty and start it again.
for host in darwin omarchy; do
    check "$host Ghostty reload hint says to quit and restart, not to open a window" "1 0" \
        "$(render "$host" run_after_99_assert_requirements.sh.tmpl | grep -F 'ghostty/config" ghostty' | grep -c 'quit Ghostty') $(render "$host" run_after_99_assert_requirements.sh.tmpl | grep -F 'ghostty/config" ghostty' | grep -c 'open a new window')"
done
check "darwin requirement check has no Hyprland check" 0 "$(render darwin run_after_99_assert_requirements.sh.tmpl | grep -c 'check_super_b')"
check "omarchy requirement check warns when another file overrides the version-file setting" 1 "$(grep -c 'not $want_idiomatic, so projects' "$work/omarchy.requirements")"
check "omarchy option A requirement check skips that warning" 0 "$(chezmoi --override-data "$omarchy_a" execute-template < "$requirements" | grep -c want_idiomatic)"
for host in darwin intel arch ubuntu; do
    check "$host requirement check has no Omarchy version-file check" 0 "$(grep -c want_idiomatic "$work/$host.requirements")"
done
check "omarchy requirement check never mentions mise-audit" 0 "$(grep -c 'mise-audit' "$work/omarchy.requirements")"
# ssh-key-remember --check on Linux: a locked login keyring is "cannot tell" (2), never "not saved" (1).
mkdir -p "$work/lockstub"
printf '#!/bin/sh\necho "b true"\n' > "$work/lockstub/busctl"
printf '#!/bin/sh\nexit 0\n' > "$work/lockstub/secret-tool"
printf '#!/bin/sh\nexit 0\n' > "$work/lockstub/systemctl"
chmod +x "$work/lockstub/"*
if [[ "$(uname -s)" == Linux ]]; then
    check "ssh-key-remember --check reports a locked keyring as cannot tell" 2 \
        "$(PATH="$work/lockstub:$PATH" bash dot_local/bin/executable_ssh-key-remember --check > /dev/null 2>&1; echo $?)"
fi
# ssh-key-remember: deployed everywhere, checked (warn only) after every apply; the old Mac-only run_once enrolment is gone.
for host in $hosts; do
    check "$host manages ssh-key-remember" yes "$(manages "$host" .local/bin/ssh-key-remember)"
    check "$host requirement check warns when the SSH passphrase is not saved" 1 "$(grep -c 'Fix: ssh-key-remember' "$work/$host.requirements")"
    check "$host has no run_once keychain enrolment" no "$(manages "$host" 10_ssh_keychain.sh)"
done
check "ssh-key-remember is valid bash" "" "$(bash -n dot_local/bin/executable_ssh-key-remember 2>&1)"
check "intel requirement check points to the Intel guide" yes "$(grep -q 'docs/INTEL_MACS.md' "$work/intel.requirements" && echo yes || echo no)"
for host in $hosts; do
    expected=1
    [[ "$host" == omarchy ]] && expected=0
    check "$host requirement check compares mise with this repository's version" "$expected" \
        "$(grep -c 'the release ~/.config/mise/config.toml was verified on' "$work/$host.requirements")"
done

if [[ -n "$base" ]]; then
    mkdir -p "$work/base"
    git archive "$base" | tar -x -C "$work/base"
    for script in run_onchange_*.tmpl; do
        [[ -f "$work/base/$script" ]] || continue
        for host in darwin ubuntu; do
            if ! cmp -s <(render "$host" "$script") <(render "$host" "$script" "$work/base"); then
                echo "NOTE $script renders differently on $host than at $base: such hosts re-run it on the next apply"
            fi
        done
    done
fi

# git-helper-check (every host): each credential helper must run a program that exists. A scratch HOME and global
# config (no system config), stub gh and git-credential-osxkeychain on PATH.
gh_dir="$work/ghc"
mkdir -p "$gh_dir/bin" "$gh_dir/home"
printf '#!/bin/sh\nexit 0\n' > "$gh_dir/bin/gh"; printf '#!/bin/sh\nexit 0\n' > "$gh_dir/bin/git-credential-osxkeychain"; printf '#!/bin/sh\n' > "$gh_dir/real"
chmod +x "$gh_dir/bin/"* "$gh_dir/real"
ghc() { HOME="$gh_dir/home" GIT_CONFIG_GLOBAL="$gh_dir/gitconfig" GIT_CONFIG_NOSYSTEM=1 PATH="$gh_dir/bin:$PATH" bash dot_local/bin/executable_git-helper-check "$@" 2>&1; echo "exit=$?"; }
printf '[credential "https://github.com"]\n\thelper =\n\thelper = !gh auth git-credential\n[credential]\n\thelper = osxkeychain\n\thelper = %s/real --flag\n\thelper = !f() { echo; }; f\n' "$gh_dir" > "$gh_dir/gitconfig"
check "git-helper-check: every program exists (on PATH, by name, by path; a snippet is skipped): silent, exit 0" "exit=0" "$(ghc)"
check "git-helper-check -v: one OK line per helper it can test" 3 "$(ghc -v | grep -c '^OK: ')"
printf '[credential "https://github.com"]\n\thelper =\n\thelper = !/gone/mise/installs/gh/2.1/bin/gh auth git-credential\n[credential]\n\thelper = nosuch\n' > "$gh_dir/gitconfig"
out="$(ghc)"
check "git-helper-check: a gh path that is gone gets the gh fix in its own file, the pattern escaped; exit 1" "1|exit=1" \
    "$(grep -cF "git credential helper credential.https://github.com.helper ($gh_dir/gitconfig) runs /gone/mise/installs/gh/2.1/bin/gh, which is missing, so HTTPS to that host fails. Fix: cp $gh_dir/gitconfig $gh_dir/gitconfig.bak.\$(date +%s) && git config --file $gh_dir/gitconfig --replace-all credential.https://github.com.helper '!gh auth git-credential' '/gone/mise/installs/gh/2\.1/bin/gh' (keep its empty helper = line; never gh auth setup-git)" <<< "$out")|$(tail -1 <<< "$out")"
check "git-helper-check: a helper name without its git-credential- program is named, matched by its name" 1 \
    "$(grep -cF "runs git-credential-nosuch, which is missing, so HTTPS to that host fails. Fix: cp $gh_dir/gitconfig $gh_dir/gitconfig.bak.\$(date +%s) && git config --file $gh_dir/gitconfig --replace-all credential.helper '<a helper that exists>' 'nosuch'" <<< "$out")"
render darwin run_after_99_assert_requirements.sh.tmpl | sed -n '/^check_git_helpers() {/,/^}/p' > "$work/ghc-check.sh"
check "every host's apply checks the git helpers" "1 1 1" \
    "$(render darwin run_after_99_assert_requirements.sh.tmpl | grep -cx check_git_helpers) $(render omarchy run_after_99_assert_requirements.sh.tmpl | grep -cx check_git_helpers) $(render ubuntu run_after_99_assert_requirements.sh.tmpl | grep -cx check_git_helpers)"
ghc_apply() { GIT_HELPER_CHECK="$gh_dir/stub" bash -c 'report() { echo "$1: $2"; }; source "$0"; check_git_helpers' "$work/ghc-check.sh" 2>&1 | paste -sd'|' -; }
printf '#!/bin/sh\nexit 0\n' > "$gh_dir/stub"; chmod +x "$gh_dir/stub"
check "apply: helpers fine is one OK line" "OK:   git credential helpers run programs that exist" "$(ghc_apply)"
printf '#!/bin/sh\necho one broken\necho two broken\nexit 1\n' > "$gh_dir/stub"
check "apply: each broken helper is a warning (and a to-do)" "warn: one broken|warn: two broken" "$(ghc_apply)"

# The "To do on this machine" list at the end of every apply (.chezmoitemplates/after-apply.sh): the run_after_ scripts
# add to it, run_after_99 prints it last. A stub pgrep says whether the app "runs" (PGREP_EXIT).
aa="$work/after-apply"
mkdir -p "$aa/bin" "$aa/home"
printf '#!/bin/sh\nexit "${PGREP_EXIT:-0}"\n' > "$aa/bin/pgrep"
chmod +x "$aa/bin/pgrep"
aa_run() { HOME="$aa/home" CHEZMOI_CACHE_DIR="$aa/cache" XDG_STATE_HOME="$aa/state" PATH="$aa/bin:$PATH" bash -c "source .chezmoitemplates/after-apply.sh; $1" | paste -sd'|' -; }
nothing="==> Nothing to do on this machine after this apply."
check "after apply: an empty list says so" "$nothing" "$(aa_run print_todo)"
check "after apply: items numbered, a repeated one listed once" "==> To do on this machine after this apply:|    1. a|    2. b" "$(aa_run 'todo a; todo b; todo a; print_todo')"
check "after apply: the list is removed once printed" 0 "$(find "$aa/cache" -name 'after-apply.*' | wc -l | tr -d ' ')"
# reload_record (run_before_00_reload_baselines.sh, before chezmoi writes anything) records each watched file;
# reload_hint (run_after_99) compares with that record and never writes it, so only a change this apply made counts,
# not one the app made itself since the last apply.
printf 'one\n' > "$aa/home/app.conf"
check "reload hint: no record (the before script did not run), nothing to do" "$nothing" "$(aa_run 'reload_hint "$HOME/app.conf" app "reload app"; print_todo')"
check "reload hint: unchanged by this apply, nothing to do" "$nothing" "$(aa_run 'reload_record "$HOME/app.conf"; reload_hint "$HOME/app.conf" app "reload app"; print_todo')"
check "reload record prints nothing" "" "$(aa_run 'reload_record "$HOME/app.conf"')"
printf 'two\n' > "$aa/home/app.conf"
check "reload hint: the app changed its file before this apply, nothing to do" "$nothing" "$(aa_run 'reload_record "$HOME/app.conf"; reload_hint "$HOME/app.conf" app "reload app"; print_todo')"
check "reload hint: this apply changed the file, app running" "==> To do on this machine after this apply:|    1. reload app" "$(aa_run 'reload_record "$HOME/app.conf"; printf "three\n" > "$HOME/app.conf"; reload_hint "$HOME/app.conf" app "reload app"; print_todo')"
check "reload hint: reading the record does not rewrite it" "==> To do on this machine after this apply:|    1. reload app" "$(aa_run 'reload_hint "$HOME/app.conf" app "reload app"; print_todo')"
check "reload hint: this apply changed the file, app not running" "$nothing" "$(PGREP_EXIT=1 aa_run 'reload_record "$HOME/app.conf"; printf "four\n" > "$HOME/app.conf"; reload_hint "$HOME/app.conf" app "reload app"; print_todo')"
check "reload hint: no process to test" "==> To do on this machine after this apply:|    1. reload shells" "$(PGREP_EXIT=1 aa_run 'reload_record "$HOME/app.conf"; printf "five\n" > "$HOME/app.conf"; reload_hint "$HOME/app.conf" "" "reload shells"; print_todo')"
check "reload record: a missing file is recorded as absent" "absent" "$(aa_run 'reload_record "$HOME/new.conf"' > /dev/null; cat "$aa/state/chezmoi-after-apply/new.conf")"
check "reload hint: this apply created the file" "==> To do on this machine after this apply:|    1. reload new" "$(aa_run 'reload_record "$HOME/new.conf"; printf "x\n" > "$HOME/new.conf"; reload_hint "$HOME/new.conf" app "reload new"; print_todo')"
check "reload hint: this apply removed the file, nothing to do" "$nothing" "$(aa_run 'reload_record "$HOME/new.conf"; rm "$HOME/new.conf"; reload_hint "$HOME/new.conf" app "reload new"; print_todo')"
# A JSON file its app also writes (Cursor's agent rewrites its caches at every start): with a jq filter only the picked
# keys count, in their own record (<file>@keys). A record kept without the filter is not compared with one.
printf '{"editor":{"vimMode":true},"cache":1}\n' > "$aa/home/cur.json"
# The JSON an apply writes comes from files made here: \" inside '...' inside "$(...)" is parsed differently by bash 3.2
# (the macOS CI runners), which wrote broken JSON.
printf '{"editor":{"vimMode":false}}\n' > "$aa/home/off.json"
printf '{"editor":{"vimMode":true},"cache":2}\n' > "$aa/home/on-cache2.json"
printf '{"editor":{"vimMode":false},"cache":2}\n' > "$aa/home/off-cache2.json"
check "reload hint with keys: a record without the filter does not count" "$nothing" "$(aa_run 'reload_record "$HOME/cur.json"; cat "$HOME/off.json" > "$HOME/cur.json"; reload_hint "$HOME/cur.json" app "restart cur" .editor.vimMode; print_todo')"
printf '{"editor":{"vimMode":true},"cache":1}\n' > "$aa/home/cur.json"
check "reload hint with keys: this apply changed only the app's own keys, nothing to do" "$nothing" "$(aa_run 'reload_record "$HOME/cur.json" .editor.vimMode; cat "$HOME/on-cache2.json" > "$HOME/cur.json"; reload_hint "$HOME/cur.json" app "restart cur" .editor.vimMode; print_todo')"
check "reload hint with keys: this apply changed a picked key, to do" "==> To do on this machine after this apply:|    1. restart cur" "$(aa_run 'reload_record "$HOME/cur.json" .editor.vimMode; cat "$HOME/off-cache2.json" > "$HOME/cur.json"; reload_hint "$HOME/cur.json" app "restart cur" .editor.vimMode; print_todo')"
# The before script records every file run_after_99 watches, with the same jq filter, on each platform.
for host in darwin omarchy; do
    before="$(render "$host" run_before_00_reload_baselines.sh.tmpl)"
    missing=""
    while IFS= read -r line; do
        args="${line#*reload_hint }"
        path="${args%% *}"
        want="reload_record $path"
        filter_re="\" ('\\.[^']*')\$"
        [[ ! "$line" =~ $filter_re ]] || want="$want ${BASH_REMATCH[1]}"
        grep -qF -- "$want" <<< "$before" || missing="$missing $path"
    done < <(render "$host" run_after_99_assert_requirements.sh.tmpl | grep -E '^ *reload_hint "')
    check "$host: the before script records every file the requirement check watches" "" "$missing"
    mkdir -p "$aa/before-$host/home/.claude"; printf '{}\n' > "$aa/before-$host/home/.claude/settings.json"
    check "$host: the before script runs silently and records each file" "|exit=0|absent|$(cksum < "$aa/before-$host/home/.claude/settings.json")" \
        "$(HOME="$aa/before-$host/home" XDG_STATE_HOME="$aa/before-$host/state" CHEZMOI_CACHE_DIR="$aa/before-$host/cache" bash -c "$before" 2>&1; echo "|exit=$?|$(cat "$aa/before-$host/state/chezmoi-after-apply/.codex_config.toml")|$(cat "$aa/before-$host/state/chezmoi-after-apply/.claude_settings.json")")"
done
before="$(render omarchy run_before_00_reload_baselines.sh.tmpl)"
for path in .claude/settings.json .copilot/settings.json .cursor/cli-config.json .gemini/antigravity-cli/settings.json .codex/config.toml; do
    check "omarchy before script records ~/$path" 1 "$(grep -cF "reload_record \"\$HOME/$path\"" <<< "$before")"
done
check "omarchy before script records Cursor's vimMode with its filter" 1 "$(grep -cF "reload_record \"\$HOME/.cursor/cli-config.json\" '.editor.vimMode'" <<< "$before")"
check "requirement check watches only Cursor's vimMode" 1 "$(render omarchy run_after_99_assert_requirements.sh.tmpl | grep -cF "reload_hint \"\$HOME/.cursor/cli-config.json\" cursor-agent \"Cursor's agent settings changed: restart open cursor-agent sessions to pick them up\" '.editor.vimMode'")"
# Antigravity's `agy` is a symlink to the binary `antigravity`, so the process may carry either name: run_after_99 passes
# an ERE alternation as PROCESS. A pgrep stand-in that matches like the real one (-x: whole name; -f: the command line)
# against the one process in $AA_PS ("name|command line") proves both names, and not another one, fire the hint.
check "requirement check watches Codex's config.toml for the codex process" 1 "$(render omarchy run_after_99_assert_requirements.sh.tmpl | grep -cF 'reload_hint "$HOME/.codex/config.toml" codex ')"
check "requirement check watches Antigravity as agy or antigravity" 1 "$(render omarchy run_after_99_assert_requirements.sh.tmpl | grep -cF "reload_hint \"\$HOME/.gemini/antigravity-cli/settings.json\" '(agy|antigravity)' ")"
mkdir -p "$aa/psbin"
cat > "$aa/psbin/pgrep" <<'PGREP'
#!/bin/bash
mode="$1"; pattern="$2"; name="${AA_PS%%|*}"; cmdline="${AA_PS#*|}"
if [[ "$mode" == -x ]]; then [[ "$name" =~ ^($pattern)$ ]]; else [[ "$cmdline" =~ $pattern ]]; fi
PGREP
chmod +x "$aa/psbin/pgrep"
ps_hint() { # ps_hint "name|command line": does the Antigravity hint fire with that process running?
    printf 'a\n' > "$aa/home/ag.json"
    AA_PS="$1" aa_run 'reload_record "$HOME/ag.json"' > /dev/null
    printf 'b\n' > "$aa/home/ag.json"
    AA_PS="$1" aa_run 'PATH="'"$aa"'/psbin:$PATH"; reload_hint "$HOME/ag.json" "(agy|antigravity)" "restart agy"; print_todo' | grep -c 'restart agy'
    rm -f "$aa/state/chezmoi-after-apply/ag.json"
}
check "reload hint: fires for a process named antigravity" 1 "$(ps_hint 'antigravity|/usr/bin/antigravity')"
check "reload hint: fires for a process named agy" 1 "$(ps_hint 'agy|agy')"
check "reload hint: fires when agy is the first word of the command line" 1 "$(ps_hint 'node|/home/x/bin/agy --flag')"
check "reload hint: fires when antigravity is the first word of the command line" 1 "$(ps_hint 'node|antigravity chat')"
check "reload hint: stays quiet for another process" 0 "$(ps_hint 'bash|bash -c agy-notes')"
for host in darwin omarchy arch; do
    check "$host requirement check prints the to-do list last" "print_todo" "$(render "$host" run_after_99_assert_requirements.sh.tmpl | grep -E '^[a-z_]' | tail -1)"
done
check "omarchy Ghostty reload key is Ctrl+Shift+," 1 "$(render omarchy run_after_99_assert_requirements.sh.tmpl | grep -c 'Ctrl+Shift+, reloads most settings')"
check "darwin Ghostty reload key is Cmd+Shift+," 1 "$(render darwin run_after_99_assert_requirements.sh.tmpl | grep -c 'Cmd+Shift+, reloads most settings')"
check "darwin checks the dotfiles-local links; omarchy does not" "1 0" \
    "$(render darwin run_after_99_assert_requirements.sh.tmpl | grep -c 'for local_file in zshrc.local aliases.local') $(render omarchy run_after_99_assert_requirements.sh.tmpl | grep -c 'for local_file in')"
check "darwin iTerm2 script checks the default profile and the Claude Code integration" 2 \
    "$(render darwin run_after_96_macos_iterm2.sh.tmpl | grep -cE 'defaults read com.googlecode.iterm2 "Default Bookmark Guid"|handle-agent-hook')"
check "omarchy stock-drift notes go on the to-do list" 2 "$(render omarchy run_after_95_omarchy_stock_drift.sh.tmpl | grep -c '^        todo ')"

# chezmoi init answers -> [data.work] (rendered as `chezmoi init` would, against throwaway configs, so this machine's
# own answers never leak in). Work names never appear in this repository: example-org and other-org stand in.
printf '' > "$work/cfg-empty.toml"
printf '[data]\n    email = "me@example.com"\n    name = "Test User"\n[data.work]\n    email = "work@example.com"\n    orgs = "example-org, other-org"\n    enabled = true\n    org_list = ["example-org", "other-org"]\n' > "$work/cfg-work.toml"
p_email='Work email for your work GitHub orgs (none if this machine has no work repositories)'
p_orgs='Work GitHub orgs (separate with commas)'
init_render() { # init_render CONFIG [--promptString K=V ...]: the config `chezmoi init` would write, or its error
    chezmoi --config "$1" --source "$repo" execute-template --init --no-tty "${@:2}" "$(cat "$repo/.chezmoi.toml.tmpl")" < /dev/null 2>&1
}
work_block() { sed -n '/^\[data\.work\]/,/^$/p' | grep . | sed 's/^ *//' | paste -sd'|' -; }
on='[data.work]|email = "work@example.com"|orgs = "example-org, other-org"|enabled = true|org_list = ["example-org", "other-org"]'
check "init: answers become [data.work]" "$on" \
    "$(init_render "$work/cfg-empty.toml" --promptString "$p_email=work@example.com" --promptString "$p_orgs=example-org, other-org" | work_block)"
check "init: a messy org list is cleaned" 'org_list = ["example-org", "other-org"]' \
    "$(init_render "$work/cfg-empty.toml" --promptString "$p_email=work@example.com" --promptString "$p_orgs= example-org ,, other-org, example-org " | work_block | tr '|' '\n' | grep '^org_list')"
check "init: none turns work off, without orgs" 'email = "none"|enabled = false' \
    "$(init_render "$work/cfg-empty.toml" --promptString "$p_email= NONE " | work_block | tr '|' '\n' | grep -E '^(email|enabled) ' | paste -sd'|' -)"
check "init: default answers (--promptDefaults) leave work unset" 'email = ""|enabled = false' \
    "$(init_render "$work/cfg-empty.toml" | work_block | tr '|' '\n' | grep -E '^(email|enabled) ' | paste -sd'|' -)"
check "init: existing answers are kept without a prompt" "$on" \
    "$(init_render "$work/cfg-work.toml" --promptString "$p_orgs=zzz" | work_block)"
# chezmoi takes file modes from the caller's umask unless its config pins one: agent shells run with 077, where an
# unpinned apply would make every file 600 and every folder 700, and status reports them all as changed.
check "init: the config pins umask 022" 1 "$(init_render "$work/cfg-work.toml" | grep -c '^umask = 0o022$')"
check "init: chezmoi keeps umask 022 under a 077 shell" 1 "$( (umask 077; chezmoi dump-config --format json) | grep -c '"umask": 18')"
check "init: an email without orgs fails" 1 \
    "$(init_render "$work/cfg-empty.toml" --promptString "$p_email=work@example.com" | grep -c 'list at least one work GitHub org')"
check "init: a bad org name fails" 1 \
    "$(init_render "$work/cfg-empty.toml" --promptString "$p_email=work@example.com" --promptString "$p_orgs=bad org!" | grep -c 'is not a GitHub org name')"
check "init: a non-address email fails" 1 \
    "$(init_render "$work/cfg-empty.toml" --promptString "$p_email=work" --promptString "$p_orgs=example-org" | grep -c 'is not an email address')"
# A stored answer is checked too, so a bad work email in the config file stops the next init. TOML literal strings
# ('…') carry the characters as they are.
for bad in 'a b@example.com' 'a"b@example.com' 'a#b@example.com' 'a;b@example.com' 'a\b@example.com' 'a@b@example.com' 'a@example'; do
    printf '[data]\n    email = "me@example.com"\n    name = "Test User"\n[data.work]\n    email = '"'%s'"'\n    orgs = "example-org"\n' "$bad" > "$work/cfg-bad.toml"
    check "init: rejects the work email [$bad]" 1 "$(init_render "$work/cfg-bad.toml" | grep -c 'is not an email address')"
done
check "init: no is_work any more" 0 "$(init_render "$work/cfg-empty.toml" | grep -c 'is_work')"
printf '[data]\n    email = "me@example.com"\n    name = "Test User"\n[data.work]\n    email = ""\n    orgs = ""\n    enabled = false\n    org_list = []\n' > "$work/cfg-blank-work.toml"
check "init: a blank stored by --promptDefaults is asked again" "$on" \
    "$(init_render "$work/cfg-blank-work.toml" --promptString "$p_email=work@example.com" --promptString "$p_orgs=example-org, other-org" | work_block)"

# Work rules: rendered with a throwaway config, then resolved by git itself in a throwaway HOME
wdata='{"email":"me@example.com","name":"Test User","work":{"enabled":true,"email":"work@example.com","org_list":["example-org","other-org"]}}'
odata='{"email":"me@example.com","name":"Test User","work":{"enabled":false,"email":"none","org_list":[]}}'
ndata='{"email":"me@example.com","name":"Test User"}'
render_cfg() { chezmoi --config "$work/cfg-empty.toml" --source "$repo" --override-data "$1" execute-template < "$repo/$2"; } # DATA FILE
check "gitconfig: three rules per work org, all to ~/.gitconfig.work" "6 6" \
    "$(render_cfg "$wdata" dot_gitconfig.tmpl | grep -c '^\[includeIf ') $(render_cfg "$wdata" dot_gitconfig.tmpl | grep -c '^    path = ~/.gitconfig.work$')"
check "gitconfig: work rules come before ~/.gitconfig.local" yes \
    "$(render_cfg "$wdata" dot_gitconfig.tmpl | awk '/^\[includeIf /{w=NR} /path = ~\/.gitconfig.local/{l=NR} END{print (w && w<l) ? "yes" : "no"}')"
check "gitconfig: no work rules when off or never answered" "0 0" \
    "$(render_cfg "$odata" dot_gitconfig.tmpl | grep -c includeIf) $(render_cfg "$ndata" dot_gitconfig.tmpl | grep -c includeIf)"
for d in wdata odata ndata; do
    case "$d" in wdata) data="$wdata" ;; odata) data="$odata" ;; *) data="$ndata" ;; esac
    managed_work="$(chezmoi --config "$work/cfg-empty.toml" --source "$repo" --override-data "$data" managed --include=files | grep -cx '.gitconfig.work')"
    check ".gitconfig.work managed only when work is on ($d)" "$([[ $d == wdata ]] && echo 1 || echo 0)" "$managed_work"
done
gh_home="$(cd "$work" && pwd -P)/githome" # the real path: gitdir: compares against it (macOS /var -> /private/var)
mkdir -p "$gh_home"
render_cfg "$wdata" dot_gitconfig.tmpl > "$gh_home/.gitconfig"
render_cfg "$wdata" dot_gitconfig.work.tmpl > "$gh_home/.gitconfig.work" 2> /dev/null
check ".gitconfig.work holds the work email" work@example.com "$(git config -f "$gh_home/.gitconfig.work" user.email)"
for odd in 'a#b@example.com' 'a;b@example.com' 'a"b@example.com' 'a\b@example.com'; do
    render_cfg "$(jq -cn --arg e "$odd" '{email: "me@example.com", name: "Test User", work: {enabled: true, email: $e, org_list: ["example-org"]}}')" \
        dot_gitconfig.work.tmpl > "$work/odd.gitconfig"
    check ".gitconfig.work quotes the email, so git reads [$odd] exactly" "$odd" "$(git config -f "$work/odd.gitconfig" user.email 2>&1)"
done
gitenv() { HOME="$gh_home" GIT_CONFIG_GLOBAL="$gh_home/.gitconfig" GIT_CONFIG_NOSYSTEM=1 git "$@"; }
email_in() { # email_in DIR ORIGIN: the user.email git resolves in a new repository at DIR with that origin
    mkdir -p "$1" && gitenv -C "$1" init -q && gitenv -C "$1" remote add origin "$2" && gitenv -C "$1" config user.email
}
check "git: ssh remote in a work org" work@example.com "$(email_in "$gh_home/src/a" git@github.com:example-org/a.git)"
check "git: https remote in a work org" work@example.com "$(email_in "$gh_home/src/b" https://github.com/other-org/b.git)"
check "git: fork under ~/example-org/" work@example.com "$(email_in "$gh_home/example-org/fork" git@github.com:someone/fork.git)"
check "git: personal repository" me@example.com "$(email_in "$gh_home/src/c" git@github.com:someone/c.git)"
check "git: a lookalike org is not a work org" me@example.com "$(email_in "$gh_home/src/d" git@github.com:example-org-two/d.git)"
printf '[user]\n    email = local@example.com\n' > "$gh_home/.gitconfig.local"
check "git: ~/.gitconfig.local still wins" local@example.com "$(email_in "$gh_home/src/e" git@github.com:example-org/e.git)"
rm -f "$gh_home/.gitconfig.local"

# The requirement check: a to-do while this machine has no work email answer
r99() { render_cfg "$1" run_after_99_assert_requirements.sh.tmpl; } # DATA
check "requirements: work on is OK" 1 "$(r99 "$wdata" | grep -c 'OK:   work email for 2 work GitHub orgs')"
check "requirements: one org reads \"1 work GitHub org\"" 1 \
    "$(r99 '{"email":"me@example.com","name":"Test User","work":{"enabled":true,"email":"work@example.com","org_list":["example-org"]}}' | grep -c 'OK:   work email for 1 work GitHub org (')"
check "requirements: none is OK and no to-do" "1 0" "$(r99 "$odata" | grep -c 'answered none at chezmoi init') $(r99 "$odata" | grep -c 'chezmoi has no work email')"
check "requirements: never answered is a to-do that claims no more than chezmoi knows" 1 \
    "$(r99 "$ndata" | grep -c '^note "chezmoi has no work email for this machine, so work repositories get your personal email unless a repository or ~/.gitconfig.local sets one\.')"
for d in wdata odata ndata; do
    case "$d" in wdata) data="$wdata" ;; odata) data="$odata" ;; *) data="$ndata" ;; esac
    check "requirements with work data ($d) is valid bash" "" "$(r99 "$data" | bash -n 2>&1)"
done

# run_after_98_ai_tooling.sh (every host): chezmoi runs ai-tooling's deploy where ~/ai-tooling exists. It always exits 0;
# a failed deploy becomes one to-do line. Behaviour runs use stub Makefiles in a scratch HOME (never the real deploy).
at98=run_after_98_ai_tooling.sh.tmpl
for host in $hosts; do
    check "$host manages the ai-tooling deploy script" yes "$(manages "$host" 98_ai_tooling.sh)"
done
for host in omarchy darwin; do
    check "$host ai-tooling deploy script is valid bash" "" "$(render "$host" "$at98" | bash -n 2>&1)"
    check "$host ai-tooling deploy script starts with set -u and the after-apply include" "set -u todo" \
        "$(render "$host" "$at98" | awk '/^set -u$/ {u="set -u"} /^todo\(\) \{/ {t="todo"} END {print u, t}')"
done
if command -v make > /dev/null 2>&1; then
    at="$work/ai-tooling-run"
    mkdir -p "$at"
    render omarchy "$at98" > "$at/script.sh"
    render darwin "$at98" > "$at/script-darwin.sh"
    # at_run MAKEFILE [PATH [SCRIPT]]: run a rendered script in a fresh scratch HOME with data on stdin (a deploy that
    # reads it would see "leaked"); prints "EXIT|output". Arguments, not variables, so nothing leaks into the next case.
    at_run() {
        local out rc
        rm -rf "${at:?}/home" "${at:?}/cache" "${at:?}/tmp"
        mkdir -p "$at/home" "$at/cache" "$at/tmp"
        [[ -z "$1" ]] || { mkdir -p "$at/home/ai-tooling" && printf '%b' "$1" > "$at/home/ai-tooling/Makefile"; }
        out="$(printf 'leaked\n' | HOME="$at/home" TMPDIR="$at/tmp" CHEZMOI_CACHE_DIR="$at/cache" PATH="${2:-$PATH}" bash "${3:-$at/script.sh}" 2>&1)"
        rc=$?
        printf '%s|%s' "$rc" "$out"
    }
    at_todo() { cat "$at/cache"/after-apply.* 2> /dev/null; }

    # (a) no ~/ai-tooling
    res="$(at_run '')"
    check "ai-tooling deploy: no ~/ai-tooling is silent, exit 0" "0|" "$res"
    check "ai-tooling deploy: no ~/ai-tooling adds no to-do" "" "$(at_todo)"

    # (b) a deploy that succeeds; its stdin must be /dev/null (the stub reports what it can read)
    res="$(at_run 'deploy:\n\t@if read -r x; then echo "READ:$$x"; else echo noinput; fi; echo deployed\n')"
    first="$(printf '%s' "${res#*|}" | head -1)"
    sfile="${first#+ AI_DEPLOY_STATUS_FILE=}"; sfile="${sfile%% make -C *}"
    shown="+ AI_DEPLOY_STATUS_FILE=$sfile make -C $(printf '%q' "$at/home/ai-tooling") --no-print-directory deploy ARGS= < /dev/null"
    check "ai-tooling deploy: prints the real command first, status file and redirect included" "$shown" "$first"
    check "ai-tooling deploy: the status file is a mktemp file in TMPDIR" "$at/tmp/ai-tooling-deploy." "${sfile%.*}."
    check "ai-tooling deploy: lets the deploy's output through" 1 "$(printf '%s\n' "$res" | grep -c '^deployed$')"
    check "ai-tooling deploy: the deploy's stdin is /dev/null, not the apply's" "1 0" \
        "$(printf '%s\n' "$res" | grep -c '^noinput$') $(printf '%s\n' "$res" | grep -c '^READ:')"
    check "ai-tooling deploy: success exits 0" 0 "${res%%|*}"
    check "ai-tooling deploy: success adds no to-do" "" "$(at_todo)"

    # (b1) the deploy reports through a status file named in AI_DEPLOY_STATUS_FILE (the printed command is the real one:
    # the stub records the path it was given). Its warnings become one to-do; the file is removed when the script ends.
    wmk='deploy:\n\t@echo "$$AI_DEPLOY_STATUS_FILE" > "$$HOME/status-path"; echo "warnings: skills" > "$$AI_DEPLOY_STATUS_FILE"; echo "  ⚠ check me"\n'
    res="$(at_run "$wmk")"
    given="$(cat "$at/home/status-path")"
    first="$(printf '%s' "${res#*|}" | head -1)"
    check "ai-tooling deploy: a deploy warning still exits 0" 0 "${res%%|*}"
    check "ai-tooling deploy: a deploy warning adds exactly the warning to-do" "ai-tooling's deploy warned (see the ⚠ lines above): fix what they name, then run make -C ~/ai-tooling deploy" "$(at_todo)"
    check "ai-tooling deploy: the printed + line starts with the status file assignment" "+ AI_DEPLOY_STATUS_FILE=" "${first:0:24}"
    check "ai-tooling deploy: the deploy got the path the + line printed" "$(printf '%q' "$given")" "$(sfile="${first#+ AI_DEPLOY_STATUS_FILE=}"; printf '%s' "${sfile%% make -C *}")"
    check "ai-tooling deploy: the status file is gone afterwards" "no" "$([[ -e "$given" ]] && echo yes || echo no)"
    check "ai-tooling deploy: no status file is left in TMPDIR" "" "$(ls -A "$at/tmp")"
    res="$(at_run 'deploy:\n\t@echo "ok" > "$$AI_DEPLOY_STATUS_FILE"\n')"
    check "ai-tooling deploy: a status of ok adds no to-do" "0 " "${res%%|*} $(at_todo)"
    res="$(at_run 'deploy:\n\t@echo "warnings: skills agents" > "$$AI_DEPLOY_STATUS_FILE"\n')"
    check "ai-tooling deploy: several warned steps are still one to-do" 1 "$(at_todo | wc -l | tr -d ' ')"
    res="$(at_run 'deploy:\n\t@echo "failed: cursor" > "$$AI_DEPLOY_STATUS_FILE"; exit 1\n')"
    check "ai-tooling deploy: a failed deploy with a failed status is only the failure to-do" "1 1" \
        "$(at_todo | wc -l | tr -d ' ') $(at_todo | grep -c "^ai-tooling's deploy failed")"
    res="$(at_run 'deploy:\n\t@echo "warnings: skills" > "$$AI_DEPLOY_STATUS_FILE"; exit 2\n')"
    check "ai-tooling deploy: a failed deploy that also wrote warnings adds only the failure to-do" "1 1" \
        "$(at_todo | wc -l | tr -d ' ') $(at_todo | grep -c "^ai-tooling's deploy failed")"
    check "ai-tooling deploy: the status file is gone after a failed deploy" "" "$(ls -A "$at/tmp")"

    # (b2) ARGS exported in the user's shell must not reach the deploy (the Makefile exports ARGS and hands it to
    # deploy.sh, so ARGS=--dry-run would turn every apply into a silent dry run): the script pins it empty
    res="$(ARGS=--dry-run at_run 'deploy:\n\t@echo "args=[$(ARGS)]"\n')"
    check "ai-tooling deploy: an exported ARGS=--dry-run is pinned empty" 1 "$(printf '%s\n' "$res" | grep -c '^args=\[\]$')"
    check "ai-tooling deploy: an exported ARGS=--dry-run never reaches the deploy" 0 "$(printf '%s\n' "$res" | grep -c 'dry-run')"
    # the same stub without the pin, to show the test can fail: make takes ARGS from the environment
    printf 'deploy:\n\t@echo "args=[$(ARGS)]"\n' > "$at/home/ai-tooling/Makefile"
    check "ai-tooling deploy: without the pin the environment's ARGS reaches the Makefile" "args=[--dry-run]" \
        "$(ARGS=--dry-run make -C "$at/home/ai-tooling" --no-print-directory deploy < /dev/null)"

    # (b3) Homebrew is on PATH for the deploy (a thin PATH over ssh or launchd lacks it), on both renders
    mkdir -p "$at/xcs"
    printf '#!/bin/sh\nexit 0\n' > "$at/xcs/xcode-select"
    chmod +x "$at/xcs/xcode-select"
    for script in script.sh script-darwin.sh; do
        res="$(at_run 'deploy:\n\t@echo "path=$$PATH"\n' "$at/xcs:$PATH" "$at/$script")"
        check "ai-tooling deploy ($script): the deploy runs with Homebrew on PATH" 1 \
            "$(printf '%s\n' "$res" | grep -c '^path=.*/opt/homebrew/bin')"
    done

    # (c) a deploy that fails
    res="$(at_run 'deploy:\n\t@echo deploy-output-here; echo "ai-tooling deploy: failed: x" >&2; exit 1\n')"
    check "ai-tooling deploy: a failed deploy still exits 0" 0 "${res%%|*}"
    check "ai-tooling deploy: a failed deploy shows its output and stderr" "1 1" \
        "$(printf '%s\n' "$res" | grep -c '^deploy-output-here$') $(printf '%s\n' "$res" | grep -c '^ai-tooling deploy: failed: x$')"
    check "ai-tooling deploy: a failed deploy adds exactly one to-do line" 1 "$(at_todo | wc -l | tr -d ' ')"
    check "ai-tooling deploy: the failure to-do" "ai-tooling's deploy failed (see above): run make -C ~/ai-tooling deploy. If it says there is no rule for deploy, pull ~/.cfg first (config pull --rebase origin main)" "$(at_todo)"

    # (d) a Makefile without a deploy target (ai-tooling not yet pulled)
    res="$(at_run 'setup:\n\t@echo setup\n')"
    check "ai-tooling deploy: no deploy target still exits 0" 0 "${res%%|*}"
    check "ai-tooling deploy: no deploy target adds the pull hint" 1 "$(at_todo | grep -c "^ai-tooling's deploy failed.*config pull")"

    # (e) make missing: a PATH of symlinks to only the tools the script and the include need
    mkdir -p "$at/nomake"
    for tool in bash mkdir cat cksum dirname; do
        ln -sf "$(command -v "$tool")" "$at/nomake/$tool"
    done
    check "ai-tooling deploy: the no-make PATH really hides make" "" "$(PATH="$at/nomake" command -v make)"
    res="$(at_run 'deploy:\n\t@echo deployed\n' "$at/nomake")"
    check "ai-tooling deploy: make missing still exits 0" 0 "${res%%|*}"
    check "ai-tooling deploy: make missing prints the NOTE with the reworded text" 1 "$(printf '%s\n' "${res#*|}" | grep -cxF 'NOTE: ai-tooling was not deployed: make is missing or not usable (the Xcode command line tools on a Mac)')"
    check "ai-tooling deploy: make missing adds one to-do" "ai-tooling was not deployed: make is missing or not usable (the Xcode command line tools on a Mac)" "$(at_todo)"

    # (f) a Mac: /usr/bin/make exists but is a stub until the Xcode command line tools are installed. Stub xcode-select
    # and make (the stub make records that it ran) ahead of PATH, on the darwin render.
    mkdir -p "$at/mac-bad" "$at/mac-ok"
    for d in mac-bad mac-ok; do
        printf '#!/bin/sh\ntouch "$HOME/make-ran"\nexit 0\n' > "$at/$d/make"
        chmod +x "$at/$d/make"
    done
    printf '#!/bin/sh\nexit 1\n' > "$at/mac-bad/xcode-select"
    printf '#!/bin/sh\nexit 0\n' > "$at/mac-ok/xcode-select"
    chmod +x "$at/mac-bad/xcode-select" "$at/mac-ok/xcode-select"
    res="$(at_run 'deploy:\n\t@echo deployed\n' "$at/mac-bad:$PATH" "$at/script-darwin.sh")"
    check "ai-tooling deploy, Mac without the command line tools: exits 0" 0 "${res%%|*}"
    check "ai-tooling deploy, Mac without the command line tools: the NOTE says make is missing or not usable" 1 "$(printf '%s\n' "${res#*|}" | grep -cxF 'NOTE: ai-tooling was not deployed: make is missing or not usable (the Xcode command line tools on a Mac)')"
    check "ai-tooling deploy, Mac without the command line tools: the make-missing to-do" "ai-tooling was not deployed: make is missing or not usable (the Xcode command line tools on a Mac)" "$(at_todo)"
    check "ai-tooling deploy, Mac without the command line tools: make never ran" no "$([[ -e "$at/home/make-ran" ]] && echo yes || echo no)"
    res="$(at_run 'deploy:\n\t@echo deployed\n' "$at/mac-ok:$PATH" "$at/script-darwin.sh")"
    check "ai-tooling deploy, Mac with the command line tools: runs the deploy, exit 0, no to-do" "yes 0 " \
        "$([[ -e "$at/home/make-ran" ]] && echo yes || echo no) ${res%%|*} $(at_todo)"
    # the PATH line is the one run_after_99 uses, after set -u and the include, before the checks
    for script in script.sh script-darwin.sh; do
        check "ai-tooling deploy ($script): Homebrew PATH line sits after set -u and the include, before the checks" ordered \
            "$(awk '/^set -u$/ {u=NR} /^print_todo\(\) \{/ {t=NR} /^export PATH="\$HOME\/\.local\/bin:\/opt\/homebrew\/bin:\/usr\/local\/bin:\$PATH"$/ {p=NR} /^dir=/ {d=NR}
                END {print (u && t && p && d && u < t && t < p && p < d) ? "ordered" : "wrong"}' "$at/$script")"
    done
    check "ai-tooling deploy: only the Mac render asks xcode-select" "0 1" \
        "$(grep -c '^if .*xcode-select' "$at/script.sh") $(grep -c '^if ! command -v make.*xcode-select -p' "$at/script-darwin.sh")"
else
    echo "SKIP ai-tooling deploy behaviour checks: make not found"
fi

# run_after_94_dictation_vocab.sh (every host): the apply runs the private guide's `vocab.sh pull` where the guide and a
# Superwhisper CLI exist. Always exit 0; a failed pull is one to-do line. Stub guide, stub CLI and a scratch HOME.
dv94=run_after_94_dictation_vocab.sh.tmpl
for host in $hosts; do
    check "$host manages the dictation vocabulary script" yes "$(manages "$host" 94_dictation_vocab.sh)"
    check "$host dictation vocabulary script is valid bash" "" "$(render "$host" "$dv94" | bash -n 2>&1)"
done
dv="$work/dictvocab"
mkdir -p "$dv"
render omarchy "$dv94" > "$dv/script.sh"
render darwin "$dv94" > "$dv/script-darwin.sh"
# dv_run VOCAB_BODY CLI(yes|no) [SCRIPT]: scratch HOME; the stub vocab.sh runs VOCAB_BODY; prints "EXIT|output"
dv_run() {
    local out rc
    rm -rf "${dv:?}/home" "${dv:?}/cache" "${dv:?}/bin"
    mkdir -p "$dv/home/.local/bin" "$dv/cache" "$dv/bin"
    if [[ -n "$1" ]]; then
        mkdir -p "$dv/home/guides/dictation"
        printf '#!/bin/bash\n%s\n' "$1" > "$dv/home/guides/dictation/vocab.sh"
        chmod +x "$dv/home/guides/dictation/vocab.sh"
    fi
    if [[ "$2" == yes ]]; then
        printf '#!/bin/sh\nexit 0\n' > "$dv/home/.local/bin/superwhisper"
        printf '#!/bin/sh\nexit 0\n' > "$dv/bin/superwhisper"
        chmod +x "$dv/home/.local/bin/superwhisper" "$dv/bin/superwhisper"
    fi
    out="$(printf 'leaked\n' | HOME="$dv/home" CHEZMOI_CACHE_DIR="$dv/cache" PATH="$dv/bin:$PATH" bash "${3:-$dv/script.sh}" 2>&1)"
    rc=$?
    printf '%s|%s' "$rc" "$out"
}
dv_todo() { cat "$dv/cache"/after-apply.* 2> /dev/null; }
ok_body='echo "args=[$*]"; if read -r x; then echo "READ:$x"; else echo noinput; fi; echo "+ superwhisper vocab add x"; echo "in sync"'
for script in script.sh script-darwin.sh; do
    res="$(dv_run "$ok_body" yes "$dv/$script")"
    check "dictation vocab ($script): runs pull, stdin /dev/null, exit 0" "0 1 1 0" \
        "${res%%|*} $(printf '%s\n' "$res" | grep -c 'args=\[pull\]') $(printf '%s\n' "$res" | grep -c 'noinput') $(printf '%s\n' "$res" | grep -c 'READ:')"
    check "dictation vocab ($script): output goes through" 2 "$(printf '%s\n' "$res" | grep -c 'in sync\|+ superwhisper vocab add x')"
    check "dictation vocab ($script): success adds no to-do" "" "$(dv_todo)"
done
res="$(dv_run "$ok_body" yes)"
check "dictation vocab: prints the command it runs" 1 "$(printf '%s\n' "$res" | grep -c '+ .*vocab.sh pull < /dev/null')"
res="$(dv_run 'echo "  only here: foo"; echo "run capture"' yes)"
check "dictation vocab: 'only here:' in the pull output adds one capture to-do" "0 1 1" "${res%%|*} $(dv_todo | wc -l | tr -d ' ') $(dv_todo | grep -c 'vocab.sh capture')"
res="$(dv_run 'echo boom; exit 1' yes)"
check "dictation vocab: a failing pull exits 0 and shows its output" "0 1" "${res%%|*} $(printf '%s\n' "$res" | grep -c 'boom')"
check "dictation vocab: a failing pull adds one to-do" "1 1" "$(dv_todo | wc -l | tr -d ' ') $(dv_todo | grep -c 'vocab.sh pull')"
res="$(dv_run 'echo ran' no "$dv/script-darwin.sh")"
check "dictation vocab (darwin): no ~/.local/bin/superwhisper is silent, nothing run, no to-do" "0| " "$res $(dv_todo)"
# Linux: a PATH holding only the tools the script uses (the real CLI is installed on some hosts)
dv_run 'echo ran' no > /dev/null
mkdir -p "$dv/minbin"
for t in mkdir sed; do ln -sf "$(command -v $t)" "$dv/minbin/$t"; done
res="$(HOME="$dv/home" CHEZMOI_CACHE_DIR="$dv/cache" PATH="$dv/minbin" "$BASH" "$dv/script.sh" < /dev/null 2>&1; printf '|%s' "$?")"
check "dictation vocab (linux): no superwhisper on PATH is silent, nothing run, no to-do" "|0 " "$res $(dv_todo)"
res="$(dv_run '' yes)"
check "dictation vocab: no guide is silent, exit 0, no to-do" "0| " "$res $(dv_todo)"
res="$(dv_run 'sleep 5; echo late' yes)"
check "dictation vocab: a hung pull is bounded when timeout exists (or just finishes)" 0 "${res%%|*}"

# The Herdr app's keys.json (shared chords) and its requirement check. Fixture: works' untouched 0.1.16 default file.
for host in darwin omarchy; do check "$host manages the Herdr app's keys.json" yes "$(manages "$host" .config/herdr-app/keys.json)"; done
check "darwin manages the Herdr app's settings.json" yes "$(manages darwin .config/herdr-app/settings.json)"
check "omarchy does not manage the Herdr app's settings.json" no "$(manages omarchy .config/herdr-app/settings.json)"
hk="$work/hk"; mkdir -p "$hk"
cp tests/fixtures/herdr-app-keys.json "$hk/in.json"
hk_run() { bash dot_config/herdr-app/modify_keys.json; }
check "herdr keys: empty stdin prints nothing" "" "$(hk_run < /dev/null | wc -c | tr -d ' ' | sed 's/^0$//')"
hk_run < "$hk/in.json" > "$hk/out.json"
check "herdr keys: chords set, alt-left/right gone, ctrl-shift-t kept" \
    "tab.select:1 tab.select:9 space.prev space.next agent.prev agent.next pane.split:down pane.split:right pane.close pane.go:left pane.go:right pane.go:up pane.go:down -1 1 null null tab.new" \
    "$(jq -r '.global | [.["alt-1"], .["alt-9"], .["alt-up"], .["alt-down"], .["alt-shift-up"], .["alt-shift-down"], .["alt-enter"], .["alt-shift-enter"], .["alt-escape"], .["ctrl-alt-left"], .["ctrl-alt-right"], .["ctrl-alt-up"], .["ctrl-alt-down"], .["alt-shift-left"].args.by, .["alt-shift-right"].args.by, .["alt-left"], .["alt-right"], .["ctrl-shift-t"]] | map(tostring) | join(" ")' "$hk/out.json")"
touched='["alt-1","alt-2","alt-3","alt-4","alt-5","alt-6","alt-7","alt-8","alt-9","alt-up","alt-down","alt-shift-up","alt-shift-down","alt-enter","alt-shift-enter","alt-escape","ctrl-alt-left","ctrl-alt-right","ctrl-alt-up","ctrl-alt-down","alt-shift-left","alt-shift-right","alt-left","alt-right"]'
check "herdr keys: the terminal section and every other global key are unchanged" "" \
    "$(diff <(jq -S --argjson t "$touched" '[.terminal, (.global | with_entries(select(.key as $k | $t | index($k) | not)))]' "$hk/in.json") <(jq -S --argjson t "$touched" '[.terminal, (.global | with_entries(select(.key as $k | $t | index($k) | not)))]' "$hk/out.json"))"
hk_run < "$hk/out.json" > "$hk/out2.json"
check "herdr keys: a second run on its own output is byte-identical" "" "$(cmp "$hk/out.json" "$hk/out2.json" 2>&1)"
for case_in in 'not json {' '{}' '{"global": 3}' '[1,2]' '{"terminal":{"a":"b"}}'; do
    check "herdr keys: input '$case_in' passes through unchanged" "ok" "$(printf '%s' "$case_in" | hk_run | cmp -s - <(printf '%s' "$case_in") && echo ok)"
done
# check_herdr_app_keys (scratch HOME, stubbed herdr-app)
render omarchy run_after_99_assert_requirements.sh.tmpl | sed -n '/^check_herdr_app_keys() {/,/^}/p' > "$work/hak.sh"
check "both OSes run the Herdr app keys check" "yes yes" \
    "$(render darwin run_after_99_assert_requirements.sh.tmpl | grep -q '^check_herdr_app_keys$' && echo yes || echo no) $(render omarchy run_after_99_assert_requirements.sh.tmpl | grep -q '^check_herdr_app_keys$' && echo yes || echo no)"
check "herdr app keys: Homebrew's folders are searched by default (an apply over SSH has a short PATH)" 1 \
    "$(grep -c 'HERDR_APP_SEARCH_PATH-/opt/homebrew/bin:/usr/local/bin' "$work/hak.sh")"
export HERDR_APP_SEARCH_PATH="" # the stand-in, never a real herdr-app on the Mac running the tests
ha="$work/ha"; mkdir -p "$ha/bin" "$ha/home" "$ha/nobundle" "$ha/empty"
printf '#!/bin/sh\necho "herdr-app $HA_VERSION"\n' > "$ha/bin/herdr-app"; chmod +x "$ha/bin/herdr-app"
ha_run() { HA_VERSION="$1" HOME="$ha/home" HERDR_APP_BUNDLE="$ha/nobundle/Herdr.app" PATH="$ha/bin:$PATH" bash -c 'note() { echo "NOTE: $1"; todo "$1"; }; todo() { echo "TODO: $1"; }; source "$0"; check_herdr_app_keys' "$work/hak.sh" 2>&1 | grep '^TODO' | paste -sd'|' -; }
check "herdr app keys: no keys.json gives the open-the-app todo; first run records the version silently" "1 0.1.16" \
    "$(ha_run 0.1.16 | grep -c 'open the Herdr app once (on a Mac it offers to install herdr-core, which runs its terminals: say yes), then chezmoi apply') $(cat "$ha/home/.local/state/chezmoi/herdr-app-keys-version")"
mkdir -p "$ha/home/.config/herdr-app"; echo '{}' > "$ha/home/.config/herdr-app/keys.json"
check "herdr app keys: same version, keys.json present: quiet" "" "$(ha_run 0.1.16)"
check "herdr app keys: a new version gives one todo and is recorded" "1 0.1.17" \
    "$(ha_run 0.1.17 | grep -c 'Herdr app is now 0.1.17') $(cat "$ha/home/.local/state/chezmoi/herdr-app-keys-version")"
check "herdr app keys: and none on the next apply" "" "$(ha_run 0.1.17)"
rm -rf "$ha/home/.local"
check "herdr app keys: prints the real mktemp, printf and mv lines" "1 1 1" \
    "$(HA_VERSION=0.1.18 HOME="$ha/home" HERDR_APP_BUNDLE="$ha/nobundle/Herdr.app" PATH="$ha/bin:$PATH" bash -c 'note() { :; }; todo() { :; }; source "$0"; check_herdr_app_keys' "$work/hak.sh" 2>&1 | grep -c '^[$] tmp=.*herdr-app-keys-version.XXXXXX') $(HA_VERSION=0.1.19 HOME="$ha/home" HERDR_APP_BUNDLE="$ha/nobundle/Herdr.app" PATH="$ha/bin:$PATH" bash -c 'note() { :; }; todo() { :; }; source "$0"; check_herdr_app_keys' "$work/hak.sh" 2>&1 | grep -c '^[$] printf ') $(HA_VERSION=0.1.20 HOME="$ha/home" HERDR_APP_BUNDLE="$ha/nobundle/Herdr.app" PATH="$ha/bin:$PATH" bash -c 'note() { :; }; todo() { :; }; source "$0"; check_herdr_app_keys' "$work/hak.sh" 2>&1 | grep -c '^[$] mv ')"
check "herdr app keys: --version runs under timeout or gtimeout when present" "1" \
    "$(grep -c 'limit="timeout 10"' "$work/hak.sh")"
rm -rf "$ha/home/.local"
check "herdr app keys: first ever run with keys.json present is silent" "" "$(ha_run 0.1.16)"
mkdir -p "$ha/app/Herdr.app"
check "herdr app keys: nothing installed is silent" "" "$(rm -rf "$ha/home/.config/herdr-app"; HOME="$ha/home" HERDR_APP_BUNDLE="$ha/nobundle/Herdr.app" PATH="$ha/empty" "$BASH" -c 'note() { echo "TODO: $1"; }; source "$0"; check_herdr_app_keys' "$work/hak.sh" 2>&1)"
check "herdr app keys: a bundle without a binary on PATH still gives the keys.json todo" "1" \
    "$(HOME="$ha/home" HERDR_APP_BUNDLE="$ha/app/Herdr.app" PATH="$ha/empty" "$BASH" -c 'note() { echo "TODO: $1"; }; source "$0"; check_herdr_app_keys' "$work/hak.sh" 2>&1 | grep -c 'open the Herdr app once')"

# Launcher apps (Caps+O): casks, and the read-only missing-app report on the Macs
check "darwin casks include antigravity (2.0) and antigravity-ide, each with its cask_apps line" "1 1 1 1" \
    "$(sed -n '/^casks = \[/,/^\]/p' .chezmoidata/packages.toml | grep -c '"antigravity"') $(grep -c '^antigravity = "Antigravity.app"$' .chezmoidata/packages.toml) $(sed -n '/^casks = \[/,/^\]/p' .chezmoidata/packages.toml | grep -c '"antigravity-ide"') $(grep -c '^"antigravity-ide" = "Antigravity IDE.app"$' .chezmoidata/packages.toml)"
check "omarchy AUR list includes antigravity and antigravity-ide" "1 1" "$(render omarchy run_onchange_before_00_install_packages.sh.tmpl | grep -c '"antigravity"') $(render omarchy run_onchange_before_00_install_packages.sh.tmpl | grep -c '"antigravity-ide"')"
render darwin run_after_99_assert_requirements.sh.tmpl | sed -n '/^check_launcher_apps() {/,/^}/p' > "$work/la.sh"
check "darwin runs the launcher apps check; omarchy and Intel do not" "yes no no" \
    "$(render darwin run_after_99_assert_requirements.sh.tmpl | grep -q '^check_launcher_apps$' && echo yes || echo no) $(render omarchy run_after_99_assert_requirements.sh.tmpl | grep -q '^check_launcher_apps$' && echo yes || echo no) $(render intel run_after_99_assert_requirements.sh.tmpl | grep -q '^check_launcher_apps$' && echo yes || echo no)"
la="$work/la"; mkdir -p "$la/apps"
for a in Claude "Google Chrome" Cursor "Visual Studio Code" Ghostty Herdr "Antigravity IDE" "Microsoft Outlook" 1Password Slack "Microsoft Teams (work or school)" zoom.us Gemini; do mkdir -p "$la/apps/$a.app"; done
la_run() { LAUNCHER_APPS_DIR="$la/apps" "$BASH" -c 'note() { echo "TODO: $1"; }; source "$0"; check_launcher_apps' "$work/la.sh" 2>&1; }
check "launcher apps: all present (Teams under its work name) is silent" "" "$(la_run)"
rm -rf "$la/apps/Microsoft Teams (work or school).app"; mkdir -p "$la/apps/Microsoft Teams.app"
check "launcher apps: Teams under its plain name is silent too" "" "$(la_run)"
rm -rf "$la/apps/Microsoft Outlook.app" "$la/apps/Gemini.app"
check "launcher apps: Outlook and Gemini missing give one todo naming ~/install.sh and both casks" "1 1 1 1" \
    "$(la_run | grep -c '^TODO') $(la_run | grep -c 'Open-or-switch apps missing: Gemini, Outlook\.') $(la_run | grep -c "[~]/install.sh at a terminal") $(la_run | grep -c 'brew install --cask google-gemini microsoft-outlook$')"
check "darwin casks include google-gemini (not the unrelated gemini cask) and its cask_apps line" "1 0 1" \
    "$(render darwin run_onchange_before_00_install_packages.sh.tmpl | grep -cx 'cask "google-gemini"') $(render darwin run_onchange_before_00_install_packages.sh.tmpl | grep -cx 'cask "gemini"') $(grep -c '^"google-gemini" = "Gemini.app"$' .chezmoidata/packages.toml)"
check "admin casks (pkg installers: Tailscale, Teams, Outlook, Zoom) stay out of brew bundle" 0 \
    "$(render darwin run_onchange_before_00_install_packages.sh.tmpl | grep -cE '^cask "(tailscale-app|microsoft-teams|microsoft-outlook|zoom)"$')"
check "admin casks list each cask with its app names, for ~/install.sh" \
    "tailscale-app|Tailscale.app microsoft-teams|Microsoft Teams.app:Microsoft Teams (work or school).app microsoft-outlook|Microsoft Outlook.app zoom|zoom.us.app" \
    "$(chezmoi execute-template --source "$PWD" '{{ range .darwin.brew.admin_casks }}{{ .cask }}|{{ join ":" .apps }}
{{ end }}' | paste -sd' ' -)"

# dotfiles-behind: the shell-start line when the chezmoi source or ~/.cfg is behind (or ahead of) GitHub.
for host in darwin intel omarchy ubuntu; do
    check "$host manages dotfiles-behind" yes "$(manages "$host" .local/bin/dotfiles-behind)"
done
check "zshrc runs dotfiles-behind in interactive shells, its fetch in the background" \
    'if [[ -o interactive ]] && (( $+commands[dotfiles-behind] )); then|    dotfiles-behind|    dotfiles-behind --fetch-if-stale < /dev/null > /dev/null 2>&1 &!' \
    "$(render darwin dot_zshrc.tmpl | grep -A2 -F '(( $+commands[dotfiles-behind] ))' | paste -sd'|' -)"
db="$work/db"; mkdir -p "$db"
(
    cd "$db" && git init -q --bare -b main origin.git && git init -q --bare -b main cfg-origin.git
    for r in origin cfg-origin; do
        git clone -q "$r.git" "$r-seed" 2> /dev/null && git -C "$r-seed" -c user.name=t -c user.email=t@e commit --no-verify -q --allow-empty -m one && git -C "$r-seed" push --no-verify -q origin main
    done
    git clone -q origin.git source && git clone -q --bare cfg-origin.git cfg
    git --git-dir=cfg config remote.origin.fetch '+refs/heads/*:refs/remotes/origin/*' && git --git-dir=cfg fetch -q origin
    git --git-dir=cfg config branch.main.remote origin && git --git-dir=cfg config branch.main.merge refs/heads/main
) > /dev/null 2>&1
db_run() { DOTFILES_BEHIND_SOURCE="$db/source" DOTFILES_BEHIND_CFG="$db/cfg" XDG_STATE_HOME="$db/state" bash dot_local/bin/executable_dotfiles-behind "$@" 2>&1; }
check "dotfiles-behind: in step is silent at shell start; --fetch says so" "|dotfiles and ~/.cfg: in step with GitHub" \
    "$(db_run)|$(db_run --fetch | grep -v '^+ ')"
git -C "$db/origin-seed" -c user.name=t -c user.email=t@e commit --no-verify -q --allow-empty -m two && git -C "$db/origin-seed" push --no-verify -q origin main 2> /dev/null
git -C "$db/cfg-origin-seed" -c user.name=t -c user.email=t@e commit --no-verify -q --allow-empty -m two && git -C "$db/cfg-origin-seed" push --no-verify -q origin main 2> /dev/null
check "dotfiles-behind: nothing new before a fetch (no network at shell start)" "" "$(db_run)"
check "dotfiles-behind --fetch prints each fetch, exactly as run, with no prompts possible" 2 \
    "$(db_run --fetch | grep -c '^+ env GIT_SSH_COMMAND=ssh\\ -o\\ BatchMode=yes\\ -o\\ ConnectTimeout=10\\ -o\\ ServerAliveInterval=15\\ -o\\ ServerAliveCountMax=2 git .* fetch --quiet origin$')"
check "dotfiles-behind: both behind, with the command for each" \
    "dotfiles: 1 new (chezmoi update) · ~/.cfg: 1 new (config pull --rebase origin main)" "$(db_run)"
git -C "$db/source" pull -q 2> /dev/null; git -C "$db/source" -c user.name=t -c user.email=t@e commit --no-verify -q --allow-empty -m mine
check "dotfiles-behind: after the pull, a local commit shows as not pushed" \
    "dotfiles: 1 not pushed · ~/.cfg: 1 new (config pull --rebase origin main)" "$(db_run)"
git -C "$db/source" reset -q --hard HEAD~2; mkdir -p "$db/state/dotfiles-behind"; touch "$db/state/dotfiles-behind/hold"
check "dotfiles-behind: a machine that holds changes back is told to pull without applying" 1 \
    "$(db_run | grep -c '^dotfiles: 1 new (this machine holds changes back: chezmoi git -- pull --ff-only, then review chezmoi diff)')"
check "dotfiles-behind --fetch-if-stale: no fetch within 6 hours of the last" "" "$(db_run --fetch-if-stale)"
# Stale by date, not by a 0-minute limit: BSD find -mmin -0 matches a file touched this minute, GNU find does not.
check "dotfiles-behind --fetch-if-stale: fetches once it is stale" 2 \
    "$(touch -t 202001010000 "$db/state/dotfiles-behind/last-fetch" "$db/state/dotfiles-behind/last-try"; db_run --fetch-if-stale | grep -c '^+ ')"
mv "$db/origin.git" "$db/origin-away.git"; rm -f "$db/state/dotfiles-behind/last-fetch" "$db/state/dotfiles-behind/last-try"
check "dotfiles-behind: a failed fetch is not a fresh one (no stamp), and is retried only after 30 minutes" "fetch failed|no-stamp|" \
    "$(db_run --fetch-if-stale | grep -o 'fetch failed' | head -1)|$([[ -e "$db/state/dotfiles-behind/last-fetch" ]] && echo stamp || echo no-stamp)|$(db_run --fetch-if-stale)"
mv "$db/origin-away.git" "$db/origin.git"
check "dotfiles-behind: another fetch running is left alone" "another fetch is running" \
    "$(mkdir "$db/state/dotfiles-behind/lock"; db_run --fetch | grep -o 'another fetch is running'; rm -rf "$db/state/dotfiles-behind/lock")"
check "dotfiles-behind: a fetch never removes a lock that is not its own" yes \
    "$(mkdir -p "$db/state/dotfiles-behind/lock"; echo 999999 > "$db/state/dotfiles-behind/lock/pid"; db_run --fetch > /dev/null; [[ -d "$db/state/dotfiles-behind/lock" ]] && echo yes; rm -rf "$db/state/dotfiles-behind/lock")"

# update-check (Omarchy and the Macs): one report after an OS update. Every program it calls is a stand-in in a scratch
# folder (setup-guides, hyprctl, chezmoi, systemctl, omarchy, notify-send, sw_vers, mac-permissions); git reads a
# scratch global config.
for host in arch ubuntu; do
    check "$host has no update-check or Omarchy hooks" "no no no" \
        "$(manages "$host" .local/bin/update-check) $(manages "$host" .config/omarchy/hooks/post-update.d/update-check.hook) $(manages "$host" .config/omarchy/hooks/post-boot.d/update-check.hook)"
done
for host in darwin intel; do
    check "$host manages update-check, without the Omarchy hooks" "yes no no" \
        "$(manages "$host" .local/bin/update-check) $(manages "$host" .config/omarchy/hooks/post-update.d/update-check.hook) $(manages "$host" .config/omarchy/hooks/post-boot.d/update-check.hook)"
done
check "omarchy manages update-check and its post-update and post-boot hooks" "yes yes yes" \
    "$(manages omarchy .local/bin/update-check) $(manages omarchy .config/omarchy/hooks/post-update.d/update-check.hook) $(manages omarchy .config/omarchy/hooks/post-boot.d/update-check.hook)"
check "the post-update hook runs update-check --hook, the post-boot one --if-changed, and neither can fail" "1 1 2" \
    "$(grep -c 'update-check" --hook || true$' dot_config/omarchy/hooks/post-update.d/update-check.hook) $(grep -c 'update-check" --if-changed > /dev/null 2>&1 || true$' dot_config/omarchy/hooks/post-boot.d/update-check.hook) $(cat dot_config/omarchy/hooks/*/update-check.hook | grep -c '^\[\[ -x \$HOME/.local/bin/update-check \]\] || exit 0$')"
check "Omarchy's and the Macs' zshrc show the update-check line; Linux without Omarchy has none" "1 1 0" \
    "$(render omarchy dot_zshrc.tmpl | grep -c '^    update-check --notice$') $(render darwin dot_zshrc.tmpl | grep -c '^    update-check --notice$') $(render arch dot_zshrc.tmpl | grep -c 'update-check')"
# A Mac has no update hook: its shells start the check in the background, which runs only when sw_vers changed.
check "only the Macs' zshrc starts update-check --if-changed in the background (Omarchy's hooks do it there)" "1 0" \
    "$(render darwin dot_zshrc.tmpl | grep -c '^    update-check --if-changed < /dev/null > /dev/null 2>&1 &!$') $(render omarchy dot_zshrc.tmpl | grep -c 'update-check --if-changed')"
if command -v jq > /dev/null 2>&1; then
    uc="$work/uc"
    mkdir -p "$uc/bin" "$uc/home/.local/bin" "$uc/home/.config/hypr" "$uc/omarchy/default/hypr/bindings" "$uc/etc" "$uc/src" "$uc/state"
    cat > "$uc/bin/setup-guides" << 'EOF_UC'
#!/bin/sh
cat "$UC/guides"
EOF_UC
    cat > "$uc/bin/hyprctl" << 'EOF_UC'
#!/bin/sh
case "$1" in configerrors) cat "$UC/errors" ;; binds) cat "$UC/binds.json" ;; esac
EOF_UC
    cat > "$uc/bin/chezmoi" << 'EOF_UC'
#!/bin/sh
case "$1" in
    status) cat "$UC/status" ;;
    managed) cat "$UC/managed" ;;
    source-path) if [ -n "${2:-}" ]; then awk -v t="$2" '$1 == t { print $2 }' "$UC/sources"; else echo "$UC/src"; fi ;;
    execute-template) cat ;;
esac
EOF_UC
    cat > "$uc/bin/systemctl" << 'EOF_UC'
#!/bin/sh
if [ "$1" = --user ]; then cat "$UC/failed-user" 2> /dev/null; else cat "$UC/failed-system" 2> /dev/null; fi
EOF_UC
    printf '#!/bin/sh\necho 4.6.0-1\n' > "$uc/bin/omarchy"
    printf '#!/bin/sh\necho "$*" >> "$UC/notified"\n' > "$uc/bin/notify-send"
    # gh for the clean helper fixture; git-helper-check from this checkout (update-check runs it).
    printf '#!/bin/sh\nexit 0\n' > "$uc/bin/gh"
    printf '#!/bin/sh\nexec bash "%s/dot_local/bin/executable_git-helper-check" "$@"\n' "$repo" > "$uc/bin/git-helper-check"
    chmod +x "$uc/bin/"*
    # Our block (two keys, one sharing Omarchy's description) and Omarchy's defaults.
    cat > "$uc/home/.config/hypr/bindings.lua" << 'EOF_UC'
-- >>> desktop-keys (test)
do
  local prefix = "SUPER + CTRL + ALT + "
  rebind(prefix .. "SHIFT + C", "Desktop keys: screenshot of the full screen", "shot")
  hl.unbind(table.concat(chord, " + "))
  o.rebind("SUPER + SHIFT + V", "Clipboard manager", { panel = "clip" })
  for n = 1, 9 do rebind(prefix .. key, "Window keys: workspace " .. n, o.workspaces.focus(n)) end
end
-- <<< desktop-keys
EOF_UC
    cat > "$uc/omarchy/default/hypr/bindings/utilities.lua" << 'EOF_UC'
o.bind("SUPER + SHIFT + CTRL + ALT + C", "Screenrecording with no audio", "omarchy-capture-screenrecording")
o.bind("SUPER + CTRL + V", "Clipboard manager", { panel = "omarchy.clipboard" })
EOF_UC
    # Live binds: ours on Caps+Shift+C (Omarchy's removed), Omarchy's own Clipboard manager on Super+Ctrl+V, and a
    # workspace key (key code) of ours.
    uc_binds() { printf '%s' "[{\"modmask\":77,\"key\":\"C\",\"keycode\":0,\"release\":false,\"mouse\":false,\"submap\":\"\",\"description\":\"Desktop keys: screenshot of the full screen\"},{\"modmask\":68,\"key\":\"V\",\"keycode\":0,\"release\":false,\"mouse\":false,\"submap\":\"\",\"description\":\"Clipboard manager\"},{\"modmask\":76,\"key\":\"\",\"keycode\":10,\"release\":false,\"mouse\":false,\"submap\":\"\",\"description\":\"Window keys: workspace 1\"}$1]" > "$uc/binds.json"; }
    uc_clean() {
        printf '  zsh   VERDICT: ACTIVE. New terminals open zsh.\n  desktop-keys   VERDICT: ACTIVE.\n' > "$uc/guides"
        : > "$uc/errors"; : > "$uc/status"; : > "$uc/failed-system"; : > "$uc/failed-user"; rm -f "$uc/notified"
        printf '%s\n' "$uc/home/.config/hypr/bindings.lua" > "$uc/managed"
        printf '[credential "https://github.com"]\n\thelper =\n\thelper = !gh auth git-credential\n' > "$uc/gitconfig"
        rm -f "$uc/src/run_after_95_omarchy_stock_drift.sh.tmpl" "$uc/etc/"* "$uc/home/.local/bin/"* "$uc/home/.config/hypr/"*.bak.*
        uc_binds ""
    }
    # UPDATE_CHECK_OS: Omarchy unless a test says otherwise (uc_mac), whatever OS runs the tests (the macOS CI runners).
    uc_run() { UPDATE_CHECK_OS="${UPDATE_CHECK_OS:-linux-gnu}" UC="$uc" HOME="$uc/home" PATH="$uc/bin:$PATH" XDG_STATE_HOME="$uc/state" XDG_CONFIG_HOME="$uc/home/.config" \
        OMARCHY_PATH="$uc/omarchy" UPDATE_CHECK_BINDINGS="$uc/home/.config/hypr/bindings.lua" UPDATE_CHECK_ETC="$uc/etc" \
        UPDATE_CHECK_PACMAN_LOG="$uc/pacman.log" GIT_CONFIG_GLOBAL="$uc/gitconfig" GIT_CONFIG_NOSYSTEM=1 HYPRLAND_INSTANCE_SIGNATURE="${UC_HYPR-test}" \
        bash dot_local/bin/executable_update-check "$@" 2>&1; }
    uc_clean; rm -rf "$uc/state"
    echo '[2026-11-29T01:03:19-0500] [ALPM] transaction completed' > "$uc/pacman.log"
    out="$(uc_run)"; rc=$?
    check "update-check, nothing wrong: exit 0, nothing to look at, the notice silent" "0 0 1 0 " \
        "$rc $(grep -c '^CHECK:' <<< "$out") $(grep -c '^==> Nothing to look at.$' <<< "$out") $(cat "$uc/state/update-check/open") $(uc_run --notice)"
    check "update-check: the Omarchy default our key replaces is INFO the first time; Omarchy's own bind sharing our description is not reported" "1 0" \
        "$(grep -c '^INFO:  SUPER SHIFT CTRL ALT + C: ours (Desktop keys: screenshot of the full screen) replaces Omarchy.s default "Screenrecording with no audio"$' <<< "$out") $(grep -c 'Clipboard manager' <<< "$out")"
    echo 'o.bind("SUPER + CTRL + ALT + code:10", "Omarchy thing", "x")' >> "$uc/omarchy/default/hypr/bindings/utilities.lua"
    out="$(uc_run)"
    check "update-check: an Omarchy default newly under one of our keys (a key code here) needs a look" 1 \
        "$(grep -c '^CHECK: new since the last report: SUPER CTRL ALT + code:10: ours (Window keys: workspace 1) replaces Omarchy.s default "Omarchy thing"' <<< "$out")"
    out="$(uc_run)"
    check "update-check: once reported, it is INFO" "0 1" "$(grep -c '^CHECK: new since' <<< "$out") $(grep -c '^INFO:  SUPER CTRL ALT + code:10' <<< "$out")"
    sed -i.bak '$d' "$uc/omarchy/default/hypr/bindings/utilities.lua" && rm -f "$uc/omarchy/default/hypr/bindings/utilities.lua.bak"
    uc_clean
    printf '  zsh   VERDICT: ACTIVE, REVIEW DRIFT. Mirror it.\n  desktop-keys   VERDICT: CONFLICT. Something else.\n' > "$uc/guides"
    echo 'error at line 3' > "$uc/errors"
    uc_binds ',{"modmask":77,"key":"C","keycode":0,"release":false,"mouse":false,"submap":"","description":"Screenrecording with no audio"}'
    printf 'MM .config/herdr/config.toml\n M .config/fine.toml\n' > "$uc/status"
    printf '%s\n' "$uc/home/.config/hypr/bindings.lua" > "$uc/managed"
    now=$(date +%s); cp "$uc/home/.config/hypr/bindings.lua" "$uc/home/.config/hypr/bindings.lua.bak.$((now + 5))"
    printf '[credential "https://github.com"]\n\thelper =\n\thelper = !/gone/mise/gh auth git-credential\n' > "$uc/gitconfig"
    ln -sfn "$uc/nowhere" "$uc/home/.local/bin/stale"
    echo 'broken.service loaded failed failed Broken' > "$uc/failed-user"
    touch "$uc/etc/pacman.conf.pacnew"
    printf '#!/bin/sh\necho "NOTE: Omarchy'"'"'s stock herdr config changed since it was last taken over. Merge"\necho "OK:   Omarchy'"'"'s stock tmux config is unchanged"\n' > "$uc/src/run_after_95_omarchy_stock_drift.sh.tmpl"
    out="$(uc_run)"; rc=$?
    check "update-check: guides not active (zsh drift, a conflict) need a look" 2 "$(grep -c '^CHECK: guide \(zsh\|desktop-keys\): ' <<< "$out")"
    check "update-check: Hyprland config errors and a key of ours bound twice need a look" "1 1" \
        "$(grep -c '^CHECK: Hyprland config errors' <<< "$out") $(grep -c '^CHECK: SUPER SHIFT CTRL ALT + C runs more than one action: ' <<< "$out")"
    check "update-check: a config Omarchy replaced, which chezmoi manages, names chezmoi diff, with a ~ path" 1 \
        "$(grep -c '^CHECK: Omarchy replaced ~/.config/hypr/bindings.lua (old copy bindings.lua.bak.[0-9]*): chezmoi manages it' <<< "$out")"
    check "update-check: a file changed outside chezmoi needs a look; one only waiting for an apply does not" "1 0" \
        "$(grep -c '^CHECK: changed outside chezmoi: ~/.config/herdr/config.toml' <<< "$out") $(grep -c 'fine.toml' <<< "$out")"
    check "update-check: a changed Omarchy stock file needs a look" 1 "$(grep -c "^CHECK: Omarchy's stock herdr config changed: merge it" <<< "$out")"
    check "update-check: a git helper and a link that point at nothing need a look" "1 1" \
        "$(grep -c "^CHECK: git credential helper credential.https://github.com.helper ($uc/gitconfig) runs /gone/mise/gh, which is missing, so HTTPS to that host fails. Fix: cp " <<< "$out") $(grep -c '^CHECK: broken link ~/.local/bin/stale' <<< "$out")"
    check "update-check: a failed service and a .pacnew need a look" "1 1" \
        "$(grep -c '^CHECK: user service broken.service failed (systemctl --user status broken.service)' <<< "$out") $(grep -c 'pacman.conf.pacnew: a package.s new config waits' <<< "$out")"
    check "update-check: exit 1 and the count saved for the notice" "1 11" "$rc $(cat "$uc/state/update-check/open")"
    check "update-check --notice: one line with the count" \
        "update-check: 11 thing(s) to look at; run update-check (it clears once fixed)" "$(uc_run --notice)"
    rm -f "$uc/notified"; uc_run --hook > /dev/null; rc=$?
    check "update-check --hook: never fails, and notifies when anything needs a look" "0 1" "$rc $(grep -c 'thing(s) to look at' "$uc/notified")"
    uc_clean; uc_run > /dev/null
    check "update-check after fixing: the notice goes" "" "$(uc_run --notice)"
    rm -f "$uc/state/update-check/report"
    check "update-check --if-changed: nothing when Omarchy and its packages are as at the last report" "no" \
        "$(uc_run --if-changed > /dev/null; [[ -e "$uc/state/update-check/report" ]] && echo yes || echo no)"
    echo '[2026-11-30T09:00:00-0500] [ALPM] transaction completed' >> "$uc/pacman.log"
    check "update-check --if-changed: runs after a new package transaction" "yes" \
        "$(uc_run --if-changed > /dev/null; [[ -e "$uc/state/update-check/report" ]] && echo yes || echo no)"
    check "update-check without Hyprland: key checks skipped, said so" 1 \
        "$(UC_HYPR='' XDG_RUNTIME_DIR="$uc/none" uc_run | grep -c '^INFO:  Hyprland is not running here; key checks skipped$')"
    # Each changed file names both ways out: keep yours (re-add a plain file, merge a template, edit a modify_ script)
    # or take ours (apply).
    uc_clean
    printf 'MM .gitmessage\nMM .zshrc\nMM .cursor/cli-config.json\n' > "$uc/status"
    printf '%s\n' "$uc/home/.gitmessage $uc/src/dot_gitmessage" "$uc/home/.zshrc $uc/src/dot_zshrc.tmpl" \
        "$uc/home/.cursor/cli-config.json $uc/src/dot_cursor/modify_cli-config.json.tmpl" > "$uc/sources"
    out="$(uc_run)"
    check "update-check: a changed plain file: keep yours with re-add, ours with apply" 1 \
        "$(grep -c '^CHECK: changed outside chezmoi: ~/.gitmessage (chezmoi diff ~/.gitmessage shows how; keep yours: chezmoi re-add ~/.gitmessage; ours: chezmoi apply ~/.gitmessage)$' <<< "$out")"
    check "update-check: a changed template: keep yours with merge" 1 \
        "$(grep -c '^CHECK: changed outside chezmoi: ~/.zshrc (.*keep yours: chezmoi merge ~/.zshrc; ours: chezmoi apply ~/.zshrc)$' <<< "$out")"
    check "update-check: a file a modify_ script edits: keep yours by changing that script" 1 \
        "$(grep -c '^CHECK: changed outside chezmoi: ~/.cursor/cli-config.json (.*keep yours: change the script that sets our keys (chezmoi edit ~/.cursor/cli-config.json); ours: chezmoi apply ~/.cursor/cli-config.json)$' <<< "$out")"
    # A Mac: no guides, Hyprland, services or .pacnew; privacy permissions instead; --if-changed follows sw_vers.
    printf '#!/bin/sh\ncase "$1" in -productVersion) cat "$UC/sw-version" ;; -buildVersion) cat "$UC/sw-build" ;; esac\n' > "$uc/bin/sw_vers"
    printf '#!/bin/sh\n[ -s "$UC/permissions" ] || exit 0\ncat "$UC/permissions"; exit 1\n' > "$uc/bin/mac-permissions"
    chmod +x "$uc/bin/sw_vers" "$uc/bin/mac-permissions"
    echo 27.2 > "$uc/sw-version"; echo 25C56 > "$uc/sw-build"
    uc_mac() { UPDATE_CHECK_OS=darwin25 uc_run "$@"; }
    uc_clean; : > "$uc/permissions"; rm -rf "$uc/state"
    printf '  zsh   VERDICT: CONFLICT. Not a Mac guide.\n' > "$uc/guides"; echo 'error' > "$uc/errors"
    echo 'broken.service loaded failed failed Broken' > "$uc/failed-user"; touch "$uc/etc/pacman.conf.pacnew"
    out="$(uc_mac)"; rc=$?
    check "update-check on a Mac: names macOS, checks no Omarchy things, nothing to look at" "1|0|1|0" \
        "$(grep -c '^update-check: macOS 27.2 (25C56), ' <<< "$out")|$(grep -ciE 'guide|hyprland|service|pacnew|omarchy' <<< "$out")|$(grep -c '^==> Nothing to look at.$' <<< "$out")|$rc"
    echo 'Hammerspoon: Screen Recording not asked yet (Caps+V): press Caps+V once' > "$uc/permissions"
    printf 'MM .gitmessage\n' > "$uc/status"
    out="$(uc_mac)"; rc=$?
    check "update-check on a Mac: a privacy permission and a changed file need a look; exit 1" "1 1 2 1" \
        "$(grep -c '^CHECK: privacy permission: Hammerspoon: Screen Recording not asked yet (Caps+V): press Caps+V once$' <<< "$out") $(grep -c '^CHECK: changed outside chezmoi: ~/.gitmessage ' <<< "$out") $(cat "$uc/state/update-check/open") $rc"
    check "update-check --notice on a Mac: the count and the command" \
        "update-check: 2 thing(s) to look at; run update-check (it clears once fixed)" "$(uc_mac --notice)"
    # macOS settings: the settings script's check-only run, from the chezmoi source (here a stand-in that prints).
    printf '%s\n' '#!/bin/sh' '[ "$MACOS_DEFAULTS_CHECK" = 1 ] || { echo "WROTE"; exit 0; }' \
        'echo "DIFFERS: com.apple.dock autohide is false here, true in the repo"' > "$uc/src/run_after_97_macos_defaults.sh.tmpl"
    out="$(uc_mac)"
    check "update-check on a Mac: a macOS setting that differs, with both ways out; nothing written" "1 0" \
        "$(grep -c '^CHECK: macOS setting com.apple.dock autohide is false here, true in the repo (keep yours: set it in .chezmoidata/macos.toml in the chezmoi source; ours: chezmoi apply)$' <<< "$out") $(grep -c WROTE <<< "$out")"
    printf '#!/bin/sh\n# MACOS_DEFAULTS_CHECK\nexit 0\n' > "$uc/src/run_after_97_macos_defaults.sh.tmpl"
    check "update-check on a Mac: settings as the repo has them is one OK line" 1 \
        "$(uc_mac | grep -c '^OK:    macOS settings match the repo$')"
    printf '#!/bin/sh\necho WROTE\n' > "$uc/src/run_after_97_macos_defaults.sh.tmpl"
    out="$(uc_mac)"
    check "update-check on a Mac: a settings script without the check-only mode is never run" "0 1" \
        "$(grep -c WROTE <<< "$out") $(grep -c '^INFO:  this chezmoi source has no check-only settings run' <<< "$out")"
    rm -f "$uc/src/run_after_97_macos_defaults.sh.tmpl"
    # The Mac guides (private ~/.cfg): remote-access's Baseline is for every Mac, always-on only for one that stays home.
    : > "$uc/permissions"; : > "$uc/status"
    mg="$uc/home/guides/macos"; mkdir -p "$mg/remote-access" "$mg/always-on"
    printf '%s\n' 'echo "Baseline (every Mac)"' 'echo "  [x] Remote Login (SSH) is on"' 'echo "  [ ] Touch ID for sudo is off: ./apply.sh"' \
        'echo' 'echo "Decide per Mac (apply.sh leaves these alone)"' 'echo "  [ ] Firewall is off (every Mac today)"' \
        'echo "VERDICT: NOT READY. Fix the [ ] lines under Baseline."' > "$mg/remote-access/status.sh"
    printf '%s\n' 'echo "  [ ] on AC: idle sleep after 1 min"' \
        'echo "VERDICT: REGULAR. It sleeps; at home on AC, ssh <mac> wakes it."' > "$mg/always-on/status.sh"
    out="$(uc_mac)"; rc=$?
    check "update-check on a Mac: remote access NOT READY is one check per Baseline gap; the per-Mac decisions are not; always-on is INFO" "1 0 1 1 1" \
        "$(grep -c '^CHECK: remote access: Touch ID for sudo is off: ./apply.sh (in ~/guides/macos/remote-access)$' <<< "$out") $(grep -c 'Firewall' <<< "$out") $(grep -c '^INFO:  always-on: REGULAR (~/guides/macos/always-on/status.sh)$' <<< "$out") $(grep -c '^CHECK:' <<< "$out") $rc"
    printf '%s\n' 'echo "VERDICT: READY. Remote Login, Screen Sharing and Touch ID for sudo are on."' > "$mg/remote-access/status.sh"
    out="$(uc_mac)"; rc=$?
    check "update-check on a Mac: remote access READY is one OK line, nothing to look at" "1 0 0" \
        "$(grep -c '^OK:    remote access: READY (~/guides/macos/remote-access)$' <<< "$out") $(grep -c '^CHECK:' <<< "$out") $rc"
    printf '%s\n' 'echo "VERDICT: NOT READY. Fix the [ ] lines under Baseline."' > "$mg/remote-access/status.sh"
    check "update-check on a Mac: NOT READY with no Baseline line it can name is still one check" 1 \
        "$(uc_mac | grep -c '^CHECK: remote access: NOT READY (bash ~/guides/macos/remote-access/status.sh)$')"
    printf 'echo nothing\n' > "$mg/remote-access/status.sh"; rm "$mg/always-on/status.sh"
    out="$(uc_mac)"
    check "update-check on a Mac: a guide that prints no verdict is INFO; a missing guide is silent" "1 0" \
        "$(grep -c '^INFO:  remote access: no verdict from ~/guides/macos/remote-access/status.sh$' <<< "$out") $(grep -c 'always-on' <<< "$out")"
    rm -rf "$uc/home/guides"
    : > "$uc/permissions"; : > "$uc/status"; rm -f "$uc/state/update-check/report"
    check "update-check --if-changed on a Mac: nothing while sw_vers is as at the last report" "no" \
        "$(uc_mac --if-changed > /dev/null; [[ -e "$uc/state/update-check/report" ]] && echo yes || echo no)"
    echo 25C60 > "$uc/sw-build"
    check "update-check --if-changed on a Mac: runs after a macOS update (new build), and the notice clears" "yes|" \
        "$(uc_mac --if-changed > /dev/null; [[ -e "$uc/state/update-check/report" ]] && echo yes || echo no)|$(uc_mac --notice)"
    # Drift made by hand or by an app between OS updates: a report older than a day is made again.
    rm -f "$uc/state/update-check/report"; echo $(( $(date +%s) - 90000 )) > "$uc/state/update-check/stamp"
    check "update-check --if-changed: runs when the last report is older than a day, OS unchanged" "yes" \
        "$(uc_mac --if-changed > /dev/null; [[ -e "$uc/state/update-check/report" ]] && echo yes || echo no)"
    rm -f "$uc/state/update-check/report"; echo $(( $(date +%s) - 3600 )) > "$uc/state/update-check/stamp"
    check "update-check --if-changed: not again within the day" "no" \
        "$(uc_mac --if-changed > /dev/null; [[ -e "$uc/state/update-check/report" ]] && echo yes || echo no)"
    # Many terminals opened at once (a restored window) start one run, not one each; a lock left by a killed run expires.
    rm -f "$uc/state/update-check/report" "$uc/state/update-check/stamp"; mkdir "$uc/state/update-check/lock"
    check "update-check --if-changed: nothing while another run holds the lock" "no" \
        "$(uc_mac --if-changed > /dev/null; [[ -e "$uc/state/update-check/report" ]] && echo yes || echo no)"
    touch -t 202001010000 "$uc/state/update-check/lock"
    check "update-check --if-changed: a lock older than 10 minutes is taken over, and released after the run" "yes|no" \
        "$(uc_mac --if-changed > /dev/null; [[ -e "$uc/state/update-check/report" ]] && echo yes || echo no)|$([[ -e "$uc/state/update-check/lock" ]] && echo yes || echo no)"
fi

# Window picker (Caps+J): every Mac, no Linux host; loaded after the app keys in a pcall.
for host in darwin intel; do
    check "$host manages the window picker" yes "$(manages "$host" .hammerspoon/window_picker.lua)"
done
for host in omarchy arch ubuntu debian; do
    check "$host has no window picker" no "$(manages "$host" .hammerspoon/window_picker.lua)"
done
check "init.lua loads window_picker inside a pcall that alerts" \
    'local pickerOk, pickerErr = pcall(function() require("window_picker").start() end)|if not pickerOk then hs.alert.show("window_picker failed: " .. tostring(pickerErr)) end' \
    "$(grep -A1 -F 'local pickerOk' dot_hammerspoon/init.lua | paste -sd'|' -)"
if [[ -n "$lua_bin" ]]; then
    # A stand-in Mac: screen A has desktops 1 (current), 2 and a full-screen space; screen B has one desktop.
    cat > "$work/picker.lua" << 'EOF_LUA'
local log, choices, chosen, switched, asked = {}, nil, nil, nil, {}
local current = { A = 11, B = 21 }
local onSpace = { [11] = { 1, 2 }, [12] = { 3, 4, 5 }, [13] = { 6 }, [21] = {} }
-- what CG_LIST returns: ordinary windows only, already filtered and trimmed (its filter is tested with node below)
local function cg(id, pid, name) return { id = id, pid = pid, name = name } end
local list = { cg(1, 100, "here"), cg(2, 100, "notes"), cg(3, 200, ""), cg(4, 300, "helper"), cg(6, 200, "movie") }
if arg[1] == "sticky" then -- one window that macOS has on every desktop of screen A
  list[#list + 1] = cg(7, 100, "pinned")
  for _, space in ipairs({ 11, 12, 13 }) do table.insert(onSpace[space], 7) end
end
if arg[1] == "unreported" then -- neither is reported by its app: a hidden panel on every desktop, and a window on one
  list[#list + 1] = cg(8, 100, "panel")
  list[#list + 1] = cg(9, 100, "quiet")
  for _, space in ipairs({ 11, 12, 13 }) do table.insert(onSpace[space], 8) end
  table.insert(onSpace[11], 9)
end
local slide = tonumber(arg[2] or "0") -- how many looks macOS takes to show the desktop asked for
local looks, waited = 0, 0
local function handle(id) return { id = function() return id end, title = function() return "" end,
  isMinimized = function() return false end, focus = function() log[#log + 1] = "focus " .. id end } end
-- as on a real Mac: an app only answers for its windows on a shown desktop
local function app(pid, name, kind) return { name = function() return name end, kind = function() return kind end,
  pid = function() return pid end, activate = function() log[#log + 1] = "activate " .. name end,
  allWindows = function()
    asked[name] = (asked[name] or 0) + 1
    local found = {}
    for _, w in ipairs(list) do
      local shown = false
      for _, space in pairs(current) do
        for _, id in ipairs(onSpace[space]) do shown = shown or id == w.id end
      end
      if w.pid == pid and shown and w.id < 8 then found[#found + 1] = handle(w.id) end
    end
    return found
  end } end
local apps = { [100] = app(100, "Chrome", 1), [200] = app(200, "Slack", 1), [300] = app(300, "Agent", 0) }
local function screen(id) return { getUUID = function() return id end, name = function() return "Screen " .. id end } end
hs = {
  -- as on a real Mac: hs.window.list has only what is on screen, the CoreGraphics list has every desktop,
  -- and hs.window.get only reaches windows on a shown desktop
  osascript = { javascript = function() return true, "json" end }, json = { decode = function() return list end },
  window = { list = function() return { list[1], list[2] } end,
    focusedWindow = function() return { id = function() return 1 end } end,
    -- hs.window.get asks every running app, each time: too slow to use
    get = function() error("hs.window.get") end },
  screen = { allScreens = function() return { screen("A"), screen("B") } end, primaryScreen = function() return screen("A") end },
  spaces = { windowsForSpace = function(s) return onSpace[s] end,
    activeSpaces = function()
      if switched then
        if looks >= slide then current.A = switched else looks = looks + 1 end
      end
      return current
    end,
    data_managedDisplaySpaces = function() return {
      { ["Display Identifier"] = "A", Spaces = { { ManagedSpaceID = 11, type = 0 }, { ManagedSpaceID = 12, type = 0 }, { ManagedSpaceID = 13, type = 4 } } },
      { ["Display Identifier"] = "B", Spaces = { { ManagedSpaceID = 21, type = 0 } } } } end },
  application = { applicationForPID = function(pid) return apps[pid] end },
  timer = { doAfter = function(s, fn) waited = waited + s; fn() return {} end },
  alert = { show = function(m) log[#log + 1] = "alert " .. m end },
  chooser = { new = function(fn) chosen = fn
    local c = {}
    function c.searchSubText(self) return self end
    function c.choices(self, t) choices = t return self end
    function c.query(self) return self end
    function c.show(self) return self end
    return c end },
}
package.loaded.window_keys = { showDesktop = function(g) switched = 10 + g; log[#log + 1] = "desktop " .. g end }
local M = dofile("dot_hammerspoon/window_picker.lua")
M.show()
if arg[1] == "asked" then
  io.write("Chrome ", asked.Chrome or 0, ", Slack ", asked.Slack or 0, ", Agent ", asked.Agent or 0)
elseif arg[1] == "rows" or arg[1] == "sticky" or arg[1] == "unreported" then
  for _, c in ipairs(choices) do io.write(c.text, " [", c.subText, "]|") end
else
  if arg[1] ~= "esc" then chosen(choices[tonumber(arg[1])]) else chosen(nil) end
  io.write(table.concat(log, "; "))
  if arg[2] then io.write(string.format(" after %.2f s", waited)) end
end
EOF_LUA
    picker() { "$lua_bin" "$work/picker.lua" "$@" 2>&1; }
    check "picker lists every desktop's app windows, grouped: the shown desktop first, its focused window last" \
        "notes [Desktop 1 · Chrome · Screen A]|here [Desktop 1 · Chrome · Screen A]|Slack [Desktop 2 · Slack · Screen A]|movie [Full screen · Slack · Screen A]|" \
        "$(picker rows)"
    check "picker lists a window that is on every desktop once, with the shown desktop, as All desktops" \
        "notes [Desktop 1 · Chrome · Screen A]|pinned [All desktops · Chrome · Screen A]|here [Desktop 1 · Chrome · Screen A]|Slack [Desktop 2 · Slack · Screen A]|movie [Full screen · Slack · Screen A]|" \
        "$(picker sticky)"
    check "picker leaves out a window on every desktop that its app doesn't report, never one on a single desktop" \
        "notes [Desktop 1 · Chrome · Screen A]|quiet [Desktop 1 · Chrome · Screen A]|here [Desktop 1 · Chrome · Screen A]|Slack [Desktop 2 · Slack · Screen A]|movie [Full screen · Slack · Screen A]|" \
        "$(picker unreported)"
    check "picker: a window on the current desktop is focused without switching" "focus 2" "$(picker 1)"
    check "picker: a window on another desktop switches there, then focuses it" "desktop 2; focus 3" "$(picker 3)"
    check "picker: a full-screen window with no handle activates its app" "activate Slack" "$(picker 4)"
    check "picker: Esc does nothing" "" "$(picker esc)"
    check "picker asks each listed app for its windows once, and no other app" "Chrome 1, Slack 1, Agent 0" "$(picker asked)"
    check "picker: a quick desktop switch is not waited out" "desktop 2; focus 3 after 0.15 s" "$(picker 3 0)"
    check "picker: a slow desktop switch is waited for" "desktop 2; focus 3 after 0.65 s" "$(picker 3 10)"
    check "picker: a desktop that never shows is given up on after 1.5 s" "desktop 2; activate Slack after 1.60 s" "$(picker 3 999)"
fi

# CoreGraphics lists every surface (1,614 on one Mac, 2 s to decode in Hammerspoon): the script sends only what is used.
if command -v node > /dev/null 2>&1; then
    cat > "$work/cg-list.js" << 'EOF_JS'
const src = require("fs").readFileSync("dot_hammerspoon/window_picker.lua", "utf8").match(/CG_LIST = \[\[\n([\s\S]*?)\]\]/)[1];
const w = (id, layer, width, height, name) => ({ kCGWindowNumber: id, kCGWindowOwnerPID: 100 + id, kCGWindowLayer: layer,
  kCGWindowName: name, kCGWindowBounds: { Width: width, Height: height }, kCGWindowSharingState: 1 });
const list = [w(1, 0, 800, 600, "one"), w(2, 25, 800, 600, "menu"), w(3, 0, 200, 600), w(4, 0, 800, 100), w(5, 0, 201, 101)];
const $ = { CGWindowListCopyWindowInfo: () => list };
const ObjC = { import: () => {}, deepUnwrap: (x) => x, castRefToObject: (x) => x };
process.stdout.write(new Function("ObjC", "$", "return eval(" + JSON.stringify(src) + ")")(ObjC, $));
EOF_JS
    check "picker's window list: ordinary windows of a real size, with only id, pid and name" \
        '[{"id":1,"pid":101,"name":"one"},{"id":5,"pid":105,"name":""}]' "$(node "$work/cg-list.js" 2>&1)"
fi

# The lint CI runs first (its own job there, so not repeated in the test matrix): a warning here stops every CI job.
if [[ -z "${CHEZMOI_CI:-}" ]]; then
    if command -v shellcheck > /dev/null 2>&1; then
        check "every shell script passes shellcheck, as CI's lint job runs it" 0 "$(bash tests/shellcheck.sh >&2; echo $?)"
    else
        echo "SKIP shellcheck is not installed: CI's lint job is not checked here"
    fi
fi

echo "$pass passed, $fail failed"
[[ "$fail" -eq 0 ]]
