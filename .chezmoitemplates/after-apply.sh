# shellcheck shell=bash
# Shared by the run_after_ scripts (included by their templates): the "To do on this machine" list printed at the end
# of every apply, so what needs a hand never scrolls away among the OK lines.
#   todo MESSAGE                     add one line to the list
#   reload_record FILE [JQ]          record FILE's checksum (or "absent") before chezmoi writes anything; called by
#                                    run_before_00_reload_baselines.sh for each file reload_hint watches, with the same JQ
#   reload_hint FILE PROCESS MESSAGE [JQ]
#                                    add MESSAGE when this apply changed FILE (it differs from its reload_record) and
#                                    PROCESS is running (an app that reads its config only at start or on a reload key);
#                                    PROCESS "" skips that test. A change the app made itself between applies is not
#                                    this apply's, so it never counts. No record (the before script did not run): nothing.
#                                    JQ: only what this jq filter picks counts as a change, for a JSON file its app
#                                    also writes itself (Cursor's agent rewrites its caches at every start); without jq
#                                    the whole file counts.
#                                    PROCESS matches the process name, or the first word of its command line (Copilot
#                                    CLI's process is named MainThread but started as copilot). PROCESS is spliced into
#                                    an ERE, so it may be an alternation in parentheses such as (agy|antigravity)
#   print_todo                       print the list (or "Nothing to do"), then forget it; run_after_99 calls it last
# The scripts of one apply share chezmoi's process ID, so the list file is per apply. Checksums of the watched files
# live in ~/.local/state/chezmoi-after-apply, one record per file (<file>@keys with a jq filter).
after_apply_list="${CHEZMOI_CACHE_DIR:-${XDG_CACHE_HOME:-$HOME/.cache}/chezmoi}/after-apply.$PPID"
after_apply_state="${XDG_STATE_HOME:-$HOME/.local/state}/chezmoi-after-apply"

todo() {
    mkdir -p "${after_apply_list%/*}" 2> /dev/null && printf '%s\n' "$1" >> "$after_apply_list"
}

# reload_sum FILE [JQ]: set the caller's record (the state file) and sum (the checksum, or "absent").
reload_sum() {
    local file="$1" filter="${2:-}"
    record="$after_apply_state/$(printf '%s' "${file#"$HOME"/}" | tr '/' '_')"
    if [[ -n "$filter" ]] && command -v jq > /dev/null 2>&1; then
        record="$record@keys" # its own record: a record kept without the filter is never compared with one
        if [[ ! -f "$file" ]]; then
            sum=absent
        elif ! sum="$(jq -c "$filter" "$file" 2> /dev/null | cksum)" || [[ -z "$sum" ]]; then
            sum="$(cksum < "$file")" # not JSON (yet): the whole file
        fi
    elif [[ -f "$file" ]]; then
        sum="$(cksum < "$file")"
    else
        sum=absent
    fi
}

reload_record() {
    local record sum
    reload_sum "$1" "${2:-}"
    mkdir -p "$after_apply_state" 2> /dev/null && printf '%s\n' "$sum" > "$record" 2> /dev/null
    return 0
}

reload_hint() {
    local file="$1" process="$2" message="$3" filter="${4:-}" sum record old
    [[ -f "$file" ]] || return 0
    reload_sum "$file" "$filter"
    old="$(cat "$record" 2> /dev/null)"
    [[ -n "$old" && "$old" != "$sum" ]] || return 0
    [[ -z "$process" ]] || pgrep -x "$process" > /dev/null 2>&1 \
        || pgrep -f "^([^ ]*/)?$process( |\$)" > /dev/null 2>&1 || return 0
    todo "$message"
}

print_todo() {
    local line n=0
    if [[ -s "$after_apply_list" ]]; then
        echo "==> To do on this machine after this apply:"
        while IFS= read -r line; do
            n=$((n + 1))
            printf '    %d. %s\n' "$n" "$line"
        done < <(awk '!seen[$0]++' "$after_apply_list")
    else
        echo "==> Nothing to do on this machine after this apply."
    fi
    rm -f "$after_apply_list"
    # Lists left by an apply that stopped before this script ran.
    find "${after_apply_list%/*}" -maxdepth 1 -name 'after-apply.*' -mmin +60 -delete 2> /dev/null || true
}
