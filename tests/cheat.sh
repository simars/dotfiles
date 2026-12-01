#!/usr/bin/env bash
#
# Tests for `cheat` (dot_local/bin/executable_cheat) and its parser (dot_local/share/cheat/cheat.awk), run against the
# small cheatsheet in tests/fixtures/cheat-repo, never this repository's own docs/CHEATSHEET.md.
#
# Usage: tests/cheat.sh
#   Prints FAIL lines and a summary "N passed, M failed"; exits 1 when anything failed. tests/host-profiles.sh runs it.
#
# Runs under bash 3.2, the macOS /bin/bash.

set -u

cd "$(dirname "$0")/.." || exit 1
repo="$(pwd -P)" # physical: cheat reports paths with links resolved (macOS /var is /private/var)
fx="$repo/tests/fixtures/cheat-repo"
cheat_script="$repo/dot_local/bin/executable_cheat"
cheat_awk="$repo/dot_local/share/cheat/cheat.awk"

# The caller's own settings must not leak in.
unset CHEATSHEET CHEAT_REPO CHEAT_AWK CHEAT_NESTED NO_COLOR COLUMNS

work="$(mktemp -d "${TMPDIR:-/tmp}/cheat-tests.XXXXXX")"
trap 'rm -rf "$work"' EXIT
# Physical too: on macOS $TMPDIR is under /var, a link to /private/var.
work="$(cd "$work" && pwd -P)"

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

# cheat ARGS...: runs the script on the fixture (unless CHEAT_REPO or CHEATSHEET says otherwise), stdout piped.
# Leaves stdout in $work/out, stderr in $work/err and the exit status in $rc.
rc=0
bash_bin="$(command -v bash)" # by its path, so a test may set a PATH without bash
cheat() {
    rc=0
    CHEAT_REPO="${CHEAT_REPO:-$fx}" "$bash_bin" "$cheat_script" "$@" > "$work/out" 2> "$work/err" || rc=$?
}
out() { cat "$work/out"; }
groups_list="Captures (3)
Window Keys (3)
Window (1)
Shell (4)"
err() { cat "$work/err"; }
lines() { grep -c '' "$work/out"; }

# Column offsets, counted in characters: UTF-8 continuation bytes removed, then the start of the second column (the
# first run of two or more spaces) and of the last one. Prints "DOES GROUP" per line.
offsets() {
    LC_ALL=C tr -d '\200-\277' < "$work/out" | LC_ALL=C awk '{
        match($0, /  +[^ ]/); does = RSTART + RLENGTH - 1
        last = 0; s = $0; base = 0
        while (match(s, /  +[^ ]/)) { last = base + RSTART + RLENGTH - 1; base = last; s = substr(s, RSTART + RLENGTH) }
        print does, last
    }'
}

# --- search ---
for word in ocr OCR; do
    cheat "$word"
    check "cheat $word: exit 0" 0 "$rc"
    check "cheat $word: one line" 1 "$(lines)"
    check "cheat $word: Caps+X, its Does and its group" 1 "$(grep -c 'Caps+X.*Text from the screen (OCR).*Captures$' "$work/out")"
done

cheat send workspace
check "cheat send workspace: two lines" 2 "$(lines)"
check "cheat send workspace: the mac row" 1 "$(grep -c ' mac  *Window Keys$' "$work/out")"
check "cheat send workspace: the omarchy row" 1 "$(grep -c ' omarchy  *Window Keys$' "$work/out")"
cheat send mac
check "cheat send mac: one line" 1 "$(lines)"

# Each argument is matched as a whole (a quoted phrase is one substring); separate arguments must all match.
cheat "the window to the"
check "cheat 'the window to the': the phrase matches one row" "0|1" "$rc|$(lines)"
check "cheat 'the window to the': the Focus row" 1 "$(grep -c '^Caps+←  *Focus the window to the left' "$work/out")"
cheat the window to the
check "cheat the window to the: the words match three rows" "0|3" "$rc|$(lines)"
cheat "send the window"
check "cheat 'send the window': both send rows" "0|2" "$rc|$(lines)"
cheat "window send"
check "cheat 'window send': no row holds that phrase" "1|0" "$rc|$(lines)"
cheat window send
check "cheat window send: the words match both send rows" "0|2" "$rc|$(lines)"
cheat " ocr "
check "cheat ' ocr ': spaces around a phrase are ignored" "0|1" "$rc|$(lines)"
# The printed command passes the arguments apart (joined by \037) and runs as printed.
cheat send workspace
check "cheat send workspace: the printed q holds both words apart" 1 "$(grep -cF -- "-v \$'q=send\\037workspace' " "$work/err")"
printed="$(sed -n 's/^+ //p' "$work/err")"
check "cheat send workspace: the printed command gives the same rows" "$(out)" "$(eval "$printed" 2> /dev/null)"

# Regex characters are plain text: no match and no awk error.
for word in 'c++' '*' '[' "\\" '.'; do
    cheat "$word"
    check "cheat $word: exit 1" 1 "$rc"
    check "cheat $word: nothing on stdout" "" "$(out)"
    check "cheat $word: no awk error" 0 "$(grep -c 'awk:' "$work/err")"
    check "cheat $word: says nothing matched" 1 "$(grep -cF "No entries match \"$word\"" "$work/err")"
done

# awk -v would read \b as a backspace: the script doubles each backslash, and the printed command shows it.
cheat 'a\b'
check "cheat 'a\\b': the backslash reaches awk doubled" 1 "$(grep -cF -- '-v q=a\\\\b ' "$work/err")"

cheat fx
check "cheat fx: the escaped pipe is restored and the backticks are gone" 1 "$(grep -c '^curl -s url | fx  ' "$work/out")"
check "cheat fx: no backticks" 0 "$(grep -c '`' "$work/out")"

cheat caps
check "cheat caps: four lines" 4 "$(lines)"
check "cheat caps: piped output has no colour" 0 "$(grep -c $'\033' "$work/out")"

# Columns line up by characters, not bytes: keys with – and ←, Does with →, Where with ·.
for words in send caps window; do
    cheat "$words"
    check "cheat $words: Does and Group columns line up" 1 "$(offsets | sort -u | grep -c '')"
done

check "awk search color=1: keys in bold cyan" 1 \
    "$(LC_ALL=C awk -f "$cheat_awk" -v mode=search -v q=ocr -v color=1 "$fx/docs/CHEATSHEET.md" | grep -cF $'\033[1;36mCaps+X\033[0m')"
check "awk search color=1: Where and Group dimmed" 1 \
    "$(LC_ALL=C awk -f "$cheat_awk" -v mode=search -v q=ocr -v color=1 "$fx/docs/CHEATSHEET.md" | grep -cF $'\033[2mmac · omarchy\033[0m  \033[2mCaptures\033[0m')"

check "awk tsv: one line per entry, tab-separated" "Captures	curl -s url | fx	Explore JSON from a URL	all" \
    "$(LC_ALL=C awk -f "$cheat_awk" -v mode=tsv "$fx/docs/CHEATSHEET.md" | sed -n 3p)"

# --- wrapping ---
check "awk search width=40: a short Does is not wrapped" 1 \
    "$(LC_ALL=C awk -f "$cheat_awk" -v mode=search -v q=focus -v width=40 -v color=0 "$fx/docs/CHEATSHEET.md" | grep -c '')"
long="Sixty characters of Does text that cannot fit in forty cols."
cat > "$work/long.md" << EOF
## Long

A long row. More: [Long](reference/long.md)

| Keys / Command | Does | Where |
| :--- | :--- | :--- |
| \`k\` | $long | all |
EOF
LC_ALL=C awk -f "$cheat_awk" -v mode=search -v q=sixty -v width=40 -v color=0 "$work/long.md" > "$work/out"
check "awk search width=40: the 60-character Does is 60 characters" 60 "${#long}"
check "awk search width=40: a 60-character Does wraps" 2 "$(lines)"
check "awk search width=40: the continuation starts at the Does column" "3 3" \
    "$(sed -n 1p "$work/out" | awk '{ print index($0, "Sixty") - 1 }') $(sed -n 2p "$work/out" | awk '{ match($0, /^ */); print RLENGTH }')"
check "awk search width=40: nothing is lost in the wrap" "$long" \
    "$(awk 'NR == 1 { sub(/^k +/, ""); sub(/  +all  +Long$/, "") } { sub(/^ +/, ""); printf "%s%s", sep, $0; sep = " " }' "$work/out")"

# A long Keys cell wraps at its ", " separators within a capped Keys column (35% of the width, at least 16); a
# comma-free key longer than the cap gets a line of its own. Piped (width 0): one line per entry, as before.
cat > "$work/keys.md" << 'EOF'
## Keys

Long keys. More: [Keys](reference/keys.md)

| Keys / Command | Does | Where |
| :--- | :--- | :--- |
| `Ctrl-b Shift-r`, `Ctrl-b $`, `Ctrl-b Shift-c`, `Ctrl-b Shift-k` | Rename, new, close or kill | all |
| `k` | Short | all |
| `averyveryverylongcommandwithoutcommas --flag` | Unbreakable | all |
EOF
LC_ALL=C awk -f "$cheat_awk" -v mode=group -v g=keys -v width=60 -v color=0 "$work/keys.md" > "$work/out"
check "awk group width=60: the long key wraps at its commas, Does on the first line" \
    "Ctrl-b Shift-r,        Rename, new, close or kill  all
Ctrl-b \$,
Ctrl-b Shift-c,
Ctrl-b Shift-k
k                      Short                       all
averyveryverylongcommandwithoutcommas --flag
                       Unbreakable                 all" "$(sed -n '4,$p' "$work/out")"
check "awk group width=60: no line is wider than 60" "" "$(LC_ALL=C tr -d '\200-\277' < "$work/out" | awk 'length($0) > 60')"
y70="$(printf '%070d' 0 | tr 0 y)"
# shellcheck disable=SC2016 # backticks for the Markdown
printf '| `%s` | Too long | all |\n' "$y70" >> "$work/keys.md"
LC_ALL=C awk -f "$cheat_awk" -v mode=group -v g=keys -v width=60 -v color=0 "$work/keys.md" > "$work/out"
check "awk group width=60: a 70-character key with no comma is the only wider line, alone" "$y70" \
    "$(LC_ALL=C tr -d '\200-\277' < "$work/out" | awk 'length($0) > 60')"
cat > "$work/intro.md" << 'EOF'
## Intro

A long intro line that goes on and on, well past the forty columns of this narrow terminal. More: [Intro](reference/i.md)

| Keys / Command | Does | Where |
| :--- | :--- | :--- |
| `k` | Short | all |
EOF
check "awk group width=40: the intro wraps at spaces" "0|3" "$(LC_ALL=C awk -f "$cheat_awk" -v mode=group -v g=intro -v width=40 "$work/intro.md" |
    sed -n '2,/^$/p' | awk 'length($0) > 40 { n++ } END { print n + 0 }')|$(LC_ALL=C awk -f "$cheat_awk" -v mode=group -v g=intro -v width=40 "$work/intro.md" | sed -n '2,/^$/p' | grep -c .)"
check "awk group width=0: one line per entry, unwrapped" 4 \
    "$(LC_ALL=C awk -f "$cheat_awk" -v mode=group -v g=keys -v width=0 "$work/keys.md" | sed -n '4,$p' | grep -c '')"

# The real cheatsheet at 100 columns: no line is wider, except a key with no ", " that is itself too long.
LC_ALL=C awk -f "$cheat_awk" -v mode=tsv "$repo/docs/CHEATSHEET.md" | cut -f2 |
    awk '{ n = split($0, p, ", "); for (i = 1; i <= n; i++) print p[i] }' > "$work/pieces"
too_wide() { # too_wide WIDTH: lines of $work/out wider than WIDTH that are not a lone key piece
    LC_ALL=C tr -d '\200-\277' < "$work/pieces" > "$work/pieces.w"
    LC_ALL=C tr -d '\200-\277' < "$work/out" | LC_ALL=C awk -v w="$1" 'NR == FNR { lone[$0] = 1; next }
        length($0) > w && !($0 in lone)' "$work/pieces.w" - | grep -c ''
}
LC_ALL=C awk -f "$cheat_awk" -v mode=search -v q=workspace -v width=100 -v color=0 "$repo/docs/CHEATSHEET.md" > "$work/out"
check "real repo: cheat workspace at 100 columns fits" 0 "$(too_wide 100)"
LC_ALL=C awk -f "$cheat_awk" -v mode=group -v g=tmux -v width=100 -v color=0 "$repo/docs/CHEATSHEET.md" > "$work/out"
check "real repo: cheat -g tmux at 100 columns fits" 0 "$(too_wide 100)"

# --- groups ---
cheat -g
check "cheat -g: groups with counts, in file order" "Captures (3)
Window Keys (3)
Window (1)
Shell (4)" "$(out)"

cheat -g capt
check "cheat -g capt: exit 0" 0 "$rc"
check "cheat -g capt: the name first" "Captures" "$(sed -n 1p "$work/out")"
check "cheat -g capt: the intro points at cheat -r" "Screenshots and OCR. More: cheat -r Captures" "$(sed -n 2p "$work/out")"
check "cheat -g capt: three rows after a blank line" "|3" "$(sed -n 3p "$work/out")|$(sed -n '4,$p' "$work/out" | grep -c .)"
check "cheat -g capt: rows have no group column" 0 "$(sed -n '4,$p' "$work/out" | grep -c 'Captures$')"
check "cheat -g capt: Caps+X row" 1 "$(grep -c '^Caps+X  *Text from the screen (OCR) → clipboard  *mac · omarchy$' "$work/out")"

cheat -g window
check "cheat -g window: the exact name wins over a prefix" "Window|0" "$(sed -n 1p "$work/out")|$rc"
cheat -g "window k"
check "cheat -g 'window k': the name with a space" "Window Keys|0" "$(sed -n 1p "$work/out")|$rc"
check "cheat -g 'window k': a name with spaces is quoted in the pointer" 1 "$(grep -cF 'More: cheat -r "Window Keys"' "$work/out")"
cheat -g WINDOW
check "cheat -g WINDOW: any case" "Window" "$(sed -n 1p "$work/out")"
cheat -g 'dow k'
check "cheat -g 'dow k': a unique substring" "Window Keys" "$(sed -n 1p "$work/out")"
cheat -g win
check "cheat -g win: ambiguous, exit 2" 2 "$rc"
check "cheat -g win: names the candidates" 1 "$(grep -cx 'Ambiguous group "win": Window Keys, Window' "$work/err")"
check "cheat -g win: nothing on stdout" "" "$(out)"
cheat -g nope
check "cheat -g nope: exit 1" 1 "$rc"
check "cheat -g nope: says so" 1 "$(grep -cx 'No group matches "nope"' "$work/err")"
cheat -g '('
check "cheat -g '(': no awk error" "1|0" "$rc|$(grep -c 'awk:' "$work/err")"

check "awk ref: the More link as written" "reference/windows.md" \
    "$(LC_ALL=C awk -f "$cheat_awk" -v mode=ref -v g='window keys' "$fx/docs/CHEATSHEET.md")"

# --- every command is printed first ---
for args in ocr -g "-g capt" "-g win" c++; do
    # shellcheck disable=SC2086 # split on purpose: each entry is a list of arguments
    cheat $args
    check "cheat $args: stderr starts with + " "+ " "$(head -c 2 "$work/err")"
done
cheat ocr
check "cheat ocr: the printed command is the awk run" 1 "$(grep -c '^+ env LC_ALL=C awk -f .*cheat\.awk -v mode=search -v q=ocr ' "$work/err")"
for args in ocr "-g capt"; do
    # shellcheck disable=SC2086 # split on purpose
    CHEAT_NESTED=1 cheat $args
    check "CHEAT_NESTED=1 cheat $args: nothing on stderr" "" "$(err)"
done

# --- source ---
mkdir "$work/empty-home"
CHEAT_REPO=/nonexistent HOME="$work/empty-home" cheat x
check "no cheatsheet: exit 1" 1 "$rc"
check "no cheatsheet: one clear line" "cheat: no cheatsheet (looked at /nonexistent/docs/CHEATSHEET.md and ~/.cheatsheet.md)" "$(err)"
cp "$fx/docs/CHEATSHEET.md" "$work/empty-home/.cheatsheet.md"
CHEAT_REPO=/nonexistent HOME="$work/empty-home" cheat ocr
check "no repo: ~/.cheatsheet.md is used" "0|1" "$rc|$(lines)"
CHEATSHEET=/nonexistent cheat x
check "CHEATSHEET missing: exit 1" 1 "$rc"
check "CHEATSHEET missing: says where it looked" "cheat: no cheatsheet at /nonexistent" "$(err)"
CHEATSHEET="$work/long.md" cheat sixty
check "CHEATSHEET wins over the repo" "0|1" "$rc|$(grep -c '^k  ' "$work/out")"

# --- usage ---
cheat -h
check "cheat -h: exit 0" 0 "$rc"
# Each usage line: the option, then two or more spaces and what it does; the synopsis names -g [name].
check "cheat -h: the synopsis" 1 "$(grep -cF 'usage: cheat [<words>... | -g [name] | -r <name> | -a | -h]' "$work/out")"
for opt in '' '<words>...' '-- <words>...' -g '-g <name>' '-r <name>' -a '--check [file]' --check-coverage \
    '--check-pointers [dir...]' -h; do
    check "cheat -h lists cheat $opt" 1 "$(sed -n 's/^  //p' "$work/out" | awk -v o="cheat${opt:+ }$opt  " 'index($0, o) == 1' | grep -c '')"
done
check "cheat -h: the synopsis names --check-pointers [dir...]" 1 "$(grep -cxF -- '       cheat --check [file] | --check-coverage | --check-pointers [dir...]' "$work/out")"
check "cheat -h: the -- line shows a search for a flag" 1 "$(grep -cF 'cheat -- --dry-run' "$work/out")"
cheat -- --dry-run
check "cheat -- --dry-run: a search, not a usage error" 1 "$rc"
# --- --check ---
bad="$repo/tests/fixtures/cheat-bad"
cheat --check "$fx/docs/CHEATSHEET.md"
check "--check: the fixture sheet is clean" "0||" "$rc|$(out)|$(err | grep -v '^+')"
check "--check: the fixture's Shell link title has parentheses" 1 "$(grep -cF 'More: [Shell (helpers)](reference/windows.md)' "$fx/docs/CHEATSHEET.md")"
check "awk links: a title with parentheses gives the target" "reference/windows.md" \
    "$(LC_ALL=C awk -f "$cheat_awk" -v mode=links "$fx/docs/CHEATSHEET.md" | sed -n 4p | cut -f2)"
check "awk ref: a title with parentheses gives the target" "reference/windows.md" \
    "$(LC_ALL=C awk -f "$cheat_awk" -v mode=ref -v g=shell "$fx/docs/CHEATSHEET.md")"
# An awk that fails while listing the More links is an error, never a pass.
awk_stub="$work/awk-stub"
mkdir -p "$awk_stub"
printf '#!/bin/sh\ncase "$*" in *mode=links*) exit 2 ;; esac\nexec %s "$@"\n' "$(command -v awk)" > "$awk_stub/awk"
chmod +x "$awk_stub/awk"
PATH="$awk_stub:$PATH" cheat --check "$fx/docs/CHEATSHEET.md"
check "--check: a failing links awk is an error" "1|1" "$rc|$(err | grep -c '^cheat: awk failed')"
# Each bad file: exit 1, one line, at the faulty line.
for pair in header:7 cells:9 where:9 br:9 long:9 dup:11 intro:3 link:5; do
    f="${pair%%:*}"
    cheat --check "$bad/$f.md"
    check "--check $f: exit 1, one problem, at line ${pair#*:}" "1|1|$bad/$f.md:${pair#*:}: " "$rc|$(lines)|$(out | sed -n 's/^\(.*\.md:[0-9]*: \).*/\1/p')"
done
cheat --check "$bad/warn.md"
check "--check: an 85-character Does only warns" "0|1|1" "$rc|$(lines)|$(grep -c ':9: warning: ' "$work/out")"
cheat --check "$bad/nonexistent.md"
check "--check: a missing file is exit 1" "1|cheat: no cheatsheet at $bad/nonexistent.md" "$rc|$(err | grep -v '^+')"
cheat --check a b
check "--check a b: usage error, exit 2" 2 "$rc"

# Repo mode: the fixture repo is clean; a file:/// link counts, except under docs/superpowers.
repo_copy="$work/check-repo"
mkdir -p "$repo_copy"
cp -R "$fx/." "$repo_copy/"
CHEAT_REPO="$repo_copy" cheat --check
check "--check (repo): the fixture repo is clean" "0|0" "$rc|$(lines)"
mkdir -p "$repo_copy/docs/superpowers"
printf 'see file:///Users/x/notes\n' > "$repo_copy/docs/superpowers/plan.md"
CHEAT_REPO="$repo_copy" cheat --check
check "--check (repo): file:/// under docs/superpowers is fine" "0|0" "$rc|$(lines)"
printf 'More text\nsee file:///Users/x/notes\n' >> "$repo_copy/docs/reference/captures.md"
CHEAT_REPO="$repo_copy" cheat --check
check "--check (repo): a file:/// link names its file and line" "1|$repo_copy/docs/reference/captures.md:9: file:/// link" "$rc|$(out)"

# A grep that fails is an error, not "no file:/// links".
stub="$work/stub-bin"
mkdir -p "$stub"
printf '#!/bin/sh\nexit 2\n' > "$stub/grep"
chmod +x "$stub/grep"
PATH="$stub:$PATH" CHEAT_REPO="$repo_copy" cheat --check
check "--check (repo): a failing grep is an error" "1|1" "$rc|$(err | grep -c '^cheat: grep failed')"

# <branch> is not <br>.
mkdir -p "$work/branch/reference"
cp "$fx"/docs/reference/*.md "$work/branch/reference/"
# shellcheck disable=SC2016
sed 's/`Caps+C`/`git switch <branch>`/' "$fx/docs/CHEATSHEET.md" > "$work/branch/CHEATSHEET.md"
cheat --check "$work/branch/CHEATSHEET.md"
check "--check: <branch> in Keys is not a <br>" "0|0" "$rc|$(lines)"
# shellcheck disable=SC2016
printf '| `x` | a<br/>b | mac |\n| `y` | a<BR >b | mac |\n' > "$work/br-rows"
# shellcheck disable=SC2016
sed '/^| `Caps+U`/r '"$work/br-rows" "$fx/docs/CHEATSHEET.md" > "$work/branch/br.md"
cheat --check "$work/branch/br.md"
check "--check: <br/> and <BR > still fail" "1|2" "$rc|$(lines)"

# --- --check-coverage and --check-pointers ---
cheat --check-coverage
miss="not in the cheatsheet: undocumented (dot_aliases): add an entry, or list it in docs/cheatsheet-coverage-ignore.txt with a reason
not in the cheatsheet: helper (dot_aliases): add an entry, or list it in docs/cheatsheet-coverage-ignore.txt with a reason"
check "--check-coverage: the fixture misses undocumented and helper, nothing else" "1|$miss" "$rc|$(out)"
cov="$work/cov-repo"
mkdir -p "$cov"
cp -R "$fx/." "$cov/"
# shellcheck disable=SC2016
printf '| `helper` | Help out | all |\n' >> "$cov/docs/CHEATSHEET.md"
CHEAT_REPO="$cov" cheat --check-coverage
check "--check-coverage: a helper row leaves undocumented only" "1|1|1" \
    "$rc|$(lines)|$(grep -c '^not in the cheatsheet: undocumented (dot_aliases): ' "$work/out")"
printf 'ghost  # x\n' >> "$cov/docs/cheatsheet-coverage-ignore.txt"
CHEAT_REPO="$cov" cheat --check-coverage
check "--check-coverage: a stale ignore line is reported" 1 \
    "$(grep -cx 'ignored but not defined: ghost (docs/cheatsheet-coverage-ignore.txt:2)' "$work/out")"
printf 'noreason\nundocumented  #\n' >> "$cov/docs/cheatsheet-coverage-ignore.txt"
CHEAT_REPO="$cov" cheat --check-coverage
check "--check-coverage: an ignore line without a reason is reported" "1|1" \
    "$rc|$(grep -c 'cheatsheet-coverage-ignore.txt:3: ignore line needs a reason' "$work/out")"
check "--check-coverage: an empty reason too" 1 "$(grep -c 'cheatsheet-coverage-ignore.txt:4: ignore line needs a reason' "$work/out")"
cheat --check-coverage x
check "--check-coverage x: usage error, exit 2" 2 "$rc"
# Coverage and repo-mode pointers read the repo's own sheet, and a folder that is no dotfiles source is an error.
CHEATSHEET="$work/long.md" cheat --check-coverage
check "--check-coverage: reads the repo's sheet, not \$CHEATSHEET" "1|$miss" "$rc|$(out)"
mkdir -p "$work/empty-repo"
for r in /nonexistent "$work/empty-repo"; do
    for m in --check-coverage --check-pointers; do
        CHEAT_REPO="$r" HOME="$work/empty-home" cheat "$m"
        check "CHEAT_REPO=$r cheat $m: not a dotfiles source, exit 1" "1|1" \
            "$rc|$(err | grep -c "^cheat: $r is not a dotfiles source")"
    done
done

cheat --check-pointers "$fx/src"
check "--check-pointers: only the missing section is named" \
    "1|$fx/src/notes.txt:3: cheatsheet \"Gone Section\" names no group or reference heading" "$rc|$(out)"
check "--check-pointers: a path ending .cheatsheet before quoted words is no pointer" 0 "$(grep -c 'notes.txt:5:' "$work/out")"
check "--check-pointers: mycheatsheet \"Nope\" is no pointer" 0 "$(grep -c 'Nope' "$work/out")"
ptr="$work/ptr-repo"
mkdir -p "$ptr"
cp -R "$fx/." "$ptr/"
printf 'cheatsheet "window rescue details"\ncheatsheet "Text From The Screen"\n' > "$ptr/src/notes.txt"
CHEAT_REPO="$ptr" cheat --check-pointers "$ptr/src"
check "--check-pointers: ### and ## reference headings: only the one not there yet is named" "1|1" "$rc|$(lines)"
printf '\n## Window Rescue Details\n' >> "$ptr/docs/reference/windows.md"
CHEAT_REPO="$ptr" cheat --check-pointers "$ptr/src"
check "--check-pointers: a ## reference heading resolves, any case" "0|0" "$rc|$(lines)"
printf 'cheatsheet "Gone Section"\n' > "$ptr/src/notes.txt"
CHEAT_REPO="$ptr" cheat --check-pointers
check "--check-pointers (repo default): the fixture's src is scanned" "1|1" "$rc|$(lines)"
mkdir -p "$ptr/tests" "$ptr/docs/superpowers" "$ptr/.git"
for d in tests docs/superpowers .git; do printf 'cheatsheet "Nowhere At All"\n' > "$ptr/$d/x.txt"; done
CHEAT_REPO="$ptr" cheat --check-pointers
check "--check-pointers (repo default): tests, docs/superpowers and .git are skipped" "1|0" \
    "$rc|$(grep -c 'Nowhere At All' "$work/out")"
CHEAT_REPO="$ptr" cheat --check-pointers "$ptr/tests"
check "--check-pointers DIR: tests is scanned when named" "1|1" "$rc|$(grep -c 'Nowhere At All' "$work/out")"
cheat --check-pointers "$work/nonexistent"
check "--check-pointers: a missing folder is an error" "1|cheat: no such folder $work/nonexistent" "$rc|$(err | grep -v '^+')"
printf '#!/bin/sh\nexit 2\n' > "$stub/grep"
PATH="$stub:$PATH" CHEAT_REPO="$ptr" cheat --check-pointers "$ptr/src"
check "--check-pointers: a failing grep is an error" "1|1" "$rc|$(err | grep -c '^cheat: grep failed')"
printf '#!/bin/sh\nexit 2\n' > "$stub/find"
chmod +x "$stub/find"
PATH="$stub:$PATH" CHEAT_REPO="$ptr" cheat --check-pointers "$ptr/src"
check "--check-pointers: a failing find is an error" "1|1" "$rc|$(err | grep -c '^cheat: find failed')"
PATH="$stub:$PATH" CHEAT_REPO="$ptr" cheat --check-coverage
check "--check-coverage: a failing find is an error" "1|1" "$rc|$(err | grep -c '^cheat: find failed')"
rm -f "$stub/find" "$stub/grep"

# Alias forms in dot_aliases: guarded one-liners, a second name, after ; and then, quoted values; not comments or
# unalias or the query form.
ali="$work/ali-repo"
mkdir -p "$ali"
cp -R "$fx/." "$ali/"
cat >> "$ali/dot_aliases" << 'EOT'
alias g1 > /dev/null 2>&1 || alias g1='cd ..'
alias g2 > /dev/null 2>&1 && alias g3="eza --level=2 --git"
alias m1=a m2="b c" m3='d e=f'
if true; then alias t1=x; fi
true; alias s1=y
# alias commented=z
unalias notme=1
alias queryonly
    alias fp="fzf --preview 'bat --style=numbers {}'"
EOT
CHEAT_REPO="$ali" cheat --check-coverage
check "--check-coverage: guarded, chained and multi-name aliases are found, others are not" \
    "g1 g3 m1 m2 m3 t1 s1 fp" \
    "$(out | sed -n 's/^not in the cheatsheet: \([^ ]*\) (dot_aliases).*/\1/p' | grep -v -x -e undocumented -e helper | tr '\n' ' ' | sed 's/ $//')"
check "--check-coverage: no false names" 0 "$(grep -c -e 'commented' -e 'notme' -e 'queryonly' -e '--style' -e 'e=f' "$work/out")"

# Repo mode: .superpowers is scratch; the repo path may be spelled with a slash or relatively.
sp="$work/sp-repo"
mkdir -p "$sp"
cp -R "$fx/." "$sp/"
printf 'ok\n' > "$sp/src/notes.txt"
mkdir -p "$sp/.superpowers" "$sp/docs/superpowers"
printf 'cheatsheet "Broken Scratch"\n' > "$sp/.superpowers/x.md"
printf 'cheatsheet "Broken Plan"\n' > "$sp/docs/superpowers/p.md"
CHEAT_REPO="$sp" cheat --check-pointers
check "--check-pointers (repo default): .superpowers is not scanned" "0|0" "$rc|$(lines)"
CHEAT_REPO="$sp/" cheat --check-pointers
check "--check-pointers: CHEAT_REPO with a trailing slash" "0|0" "$rc|$(lines)"
CHEAT_REPO="$sp/docs/.." cheat --check-pointers
check "--check-pointers: CHEAT_REPO spelled with .." "0|0" "$rc|$(lines)"
( cd "$sp" && CHEAT_REPO=. bash "$cheat_script" --check-pointers > "$work/out" 2> "$work/err" ); rc=$?
check "--check-pointers: relative CHEAT_REPO ." "0|0" "$rc|$(lines)"
( cd "$sp" && CHEAT_REPO=. bash "$cheat_script" --check-pointers . > "$work/out" 2> "$work/err" ); rc=$?
check "--check-pointers: relative DIR . still skips docs/superpowers (.superpowers is scanned: named DIR)" "1|1" "$rc|$(lines)"
( cd "$sp" && CHEAT_REPO=. bash "$cheat_script" --check-pointers "$sp/" > "$work/out" 2> "$work/err" ); rc=$?
check "--check-pointers: DIR with a trailing slash skips docs/superpowers" "1|0" "$rc|$(grep -c 'Broken Plan' "$work/out")"

# The usage text must not hold a pointer of its own that names nothing.
cheat -h
check "cheat -h: no cheatsheet \"Group\" pointer" 0 "$(grep -c 'cheatsheet "Group"' "$work/out")"

cheat -z
check "cheat -z: usage error, exit 2" "2|0" "$rc|$(out | grep -c '')"
check "cheat -z: usage on stderr" 1 "$(grep -c '^usage: cheat' "$work/err")"
cheat -g a b
check "cheat -g a b: usage error, exit 2" 2 "$rc"

# --- terminal checks ---
# on_tty (as in tests/host-profiles.sh) runs a command with stdin, stdout and stderr on a pseudo-terminal (script(1))
# and prints its output with the carriage returns removed. util-linux script takes the command as one string (-c);
# BSD/macOS script takes it as arguments after the typescript file.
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
# tty_cheat [VAR=VALUE...] -- ARGS...: cheat on the fixture on a terminal (stdout and stderr together in $work/tty),
# with the exit status as the last line, "rc=N". Does nothing without a terminal: check those results with tty_check.
tty_cheat() {
    local -a vars=()
    while [[ $# -gt 0 && "$1" != -- ]]; do vars+=("$1"); shift; done
    shift
    : > "$work/tty"
    [[ "$tty_ok" == yes ]] || return 0
    on_tty env CHEAT_REPO="$fx" ${vars[@]+"${vars[@]}"} sh -c '"$@"; echo "rc=$?"' sh "$bash_bin" "$cheat_script" "$@" \
        > "$work/tty" 2>&1
}
tty_check() { # tty_check NAME EXPECTED ACTUAL: a check that is skipped without a terminal
    [[ "$tty_ok" == yes ]] || return 0
    check "$@"
}
tty_has() { grep -cxF -- "$1" "$work/tty"; } # tty_has LINE: how many times that exact line is in $work/tty

# A PATH with only what cheat needs to read and print: no fzf, glow, bat or less. Stubs go in front of it.
limited="$work/limited-bin"
mkdir -p "$limited"
for t in env awk cat tput sh; do
    p="$(command -v "$t")" && ln -s "$p" "$limited/$t"
done
stubs="$work/pager-stubs"
mkdir -p "$stubs"
for t in glow bat less; do
    printf '#!/bin/sh\necho "%s ran: $*"\n' "$t" > "$stubs/$t"
    chmod +x "$stubs/$t"
done
sheet="$fx/docs/CHEATSHEET.md"
page="$fx/docs/reference/captures.md"
self="$cheat_script"
awk_used="$repo/dot_local/bin/../share/cheat/cheat.awk"

# Colour on a terminal, none with NO_COLOR (no-color.org).
tty_cheat -- ocr
tty_check "cheat ocr on a terminal: keys in colour" 1 "$(grep -cF $'\033[1;36mCaps+X' "$work/tty")"
tty_cheat NO_COLOR=1 -- ocr
tty_check "NO_COLOR=1 cheat ocr on a terminal: no escape codes" "0|1" \
    "$(grep -c $'\033' "$work/tty")|$(grep -c '^Caps+X  ' "$work/tty")"

# --- the picker ---
# Off a terminal, cheat never runs fzf (this one would exit 99): the group list instead.
fzf_stub="$work/fzf-stub"
mkdir -p "$fzf_stub"
printf '#!/bin/sh\necho "fzf ran" >&2\nexit 99\n' > "$fzf_stub/fzf"
chmod +x "$fzf_stub/fzf"
PATH="$fzf_stub:$PATH" cheat < /dev/null
check "cheat off a terminal: the group list, fzf never runs" "0|$groups_list|0" "$rc|$(out)|$(grep -c fzf "$work/err")"
if [[ "$tty_ok" == yes ]]; then
    # stdin a terminal, stdout a pipe: still no fzf.
    on_tty env PATH="$fzf_stub:$PATH" CHEAT_REPO="$fx" sh -c '"$@" | cat; echo "rc=$?"' sh "$bash_bin" "$cheat_script" \
        > "$work/tty" 2>&1
fi
tty_check "cheat on a terminal, piped: the group list, fzf never runs" "1|0" "$(tty_has 'Shell (4)')|$(grep -c fzf "$work/tty")"
tty_cheat PATH="$limited" NO_COLOR=1 -- # no fzf
tty_check "cheat on a terminal without fzf: the group list" "1|1|rc=0" \
    "$(tty_has 'Captures (3)')|$(tty_has 'Shell (4)')|$(tail -1 "$work/tty")"

# On a terminal with fzf: the printed pipeline is the one that runs, and Enter shows the chosen entry's group.
# The stub saves its arguments and its input, then picks the Caps+X row.
printf '#!/bin/sh\nprintf "%%s\\n" "$@" > "%s/fzf-args"\ncat > "%s/fzf-input"\nprintf "Captures\\tCaps+X\\tText from the screen (OCR)\\tmac\\n"\n' \
    "$work" "$work" > "$fzf_stub/fzf"
pipeline="+ env LC_ALL=C awk -f $awk_used -v mode=pick -v color=0 $sheet | fzf --height=80% --layout=reverse --delimiter='\\t' --with-nth=2 --ansi --ignore-case --preview='CHEAT_NESTED=1 $self -g {1}' --preview-window=down,60% --bind='ctrl-o:execute($self -r {1})'"
fzf_args="--height=80%
--layout=reverse
--delimiter=\\t
--with-nth=2
--ansi
--ignore-case
--preview=CHEAT_NESTED=1 $self -g {1}
--preview-window=down,60%
--bind=ctrl-o:execute($self -r {1})"
tty_cheat PATH="$fzf_stub:$PATH" NO_COLOR=1 --
tty_check "picker: the pipeline is printed as one line" 1 "$(tty_has "$pipeline")"
tty_check "picker: fzf gets the printed arguments" "$fzf_args" "$(cat "$work/fzf-args" 2> /dev/null)"
tty_check "picker: fzf reads every entry as a pick line" "$(LC_ALL=C awk -f "$cheat_awk" -v mode=pick -v color=0 "$sheet")" \
    "$(cat "$work/fzf-input" 2> /dev/null)"
tty_check "picker: Enter shows the chosen group" "1|1|rc=0" \
    "$(tty_has 'Captures')|$(tty_has 'Screenshots and OCR. More: cheat -r Captures')|$(tail -1 "$work/tty")"
printf '#!/bin/sh\ncat > /dev/null\nexit 130\n' > "$fzf_stub/fzf"
tty_cheat PATH="$fzf_stub:$PATH" NO_COLOR=1 --
tty_check "picker: Esc prints nothing more and exits 1" "rc=1|0" "$(tail -1 "$work/tty")|$(grep -c 'Captures' "$work/tty")"
printf '#!/bin/sh\ncat > /dev/null\necho "fzf: bad option" >&2\nexit 2\n' > "$fzf_stub/fzf"
tty_cheat PATH="$fzf_stub:$PATH" NO_COLOR=1 --
tty_check "picker: a failing fzf is an error" "rc=2|1" "$(tail -1 "$work/tty")|$(tty_has 'cheat: fzf failed (status 2)')"

# The picker's lines: the group, a tab, then the row as search shows it (KEYS  DOES  WHERE  GROUP), every row aligned.
LC_ALL=C awk -f "$cheat_awk" -v mode=pick -v color=0 "$sheet" > "$work/pick"
check "awk pick: one line per entry" "$(LC_ALL=C awk -f "$cheat_awk" -v mode=tsv "$sheet" | grep -c '')" "$(grep -c '' "$work/pick")"
check "awk pick: the group, then a tab" "Captures" "$(grep 'Caps+X' "$work/pick" | cut -f1)"
check "awk pick: the Caps+X row has its Where and Group apart" 1 \
    "$(grep 'Caps+X' "$work/pick" | cut -f2 | grep -c '^Caps+X  *Text from the screen (OCR) → clipboard  *mac · omarchy  *Captures$')"
cut -f2 "$work/pick" > "$work/out"
check "awk pick: Does and Group columns line up across every row" 1 "$(offsets | sort -u | grep -c '')"
check "awk pick: the row is the search row" "$(cat "$work/out")" \
    "$(LC_ALL=C awk -f "$cheat_awk" -v mode=search -v q='' -v color=0 "$sheet")"
check "awk pick: never wrapped" 1 "$(LC_ALL=C awk -f "$cheat_awk" -v mode=pick -v width=40 -v color=0 "$work/long.md" | grep -c '')"
# A 100-character key pushes only its own row: the Keys column is aligned at most 32 wide, and nothing is cut.
longkey="$(printf '%0100d' 0 | tr 0 x)"
cp "$sheet" "$work/pick-long.md"
# shellcheck disable=SC2016 # backticks for the Markdown
printf '| `%s` | Very long key | all |\n' "$longkey" >> "$work/pick-long.md"
LC_ALL=C awk -f "$cheat_awk" -v mode=pick -v color=0 "$work/pick-long.md" | cut -f2 > "$work/out"
check "awk pick: a 100-character key is kept whole, on one line" 1 "$(grep -c "^$longkey  Very long key  " "$work/out")"
grep -v "^$longkey" "$work/out" > "$work/out.short"
mv "$work/out.short" "$work/out"
check "awk pick: the other rows' Does column stays at 35 (Keys at most 32 wide)" "35" "$(offsets | cut -d' ' -f1 | sort -u | tr '\n' ' ' | sed 's/ $//')"
check "awk pick color=1: the keys coloured, the group field plain" "1|Captures" \
    "$(LC_ALL=C awk -f "$cheat_awk" -v mode=pick -v color=1 "$sheet" | grep -cF $'Captures\t\033[1;36mCaps+X\033[0m')|$(LC_ALL=C awk -f "$cheat_awk" -v mode=pick -v color=1 "$sheet" | sed -n 2p | cut -f1)"
tty_cheat PATH="$fzf_stub:$PATH" --
tty_check "picker on a terminal: coloured rows unless NO_COLOR" 1 "$(grep -c -- '-v mode=pick -v color=1 ' "$work/tty")"

# --- blank words ---
for args in "''" "' '"; do
    eval "cheat $args"
    check "cheat $args: the group list" "0|$groups_list" "$rc|$(out)"
done
cheat -g ''
check "cheat -g '': usage error, exit 2" "2|0" "$rc|$(lines)"

# --- reference pages: cheat -r ---
PATH="$limited" cheat -r capt
check "cheat -r capt: the page, exit 0" "0|$(cat "$page")" "$rc|$(out)"
check "cheat -r capt: the ref lookup, then cat, are printed" "+ cat $page" "$(err | grep -v '^+ env LC_ALL=C awk ')"
check "cheat -r capt: the lookup is printed first" 1 "$(sed -n 1p "$work/err" | grep -c '^+ env LC_ALL=C awk .* -v mode=ref -v g=capt ')"
PATH="$stubs:$limited" cheat -r capt
check "cheat -r capt piped: no pager or renderer off a terminal" "0|+ cat $page" "$rc|$(err | grep -v '^+ env')"
tty_cheat PATH="$limited" NO_COLOR=1 -- -r capt
tty_check "cheat -r capt on a terminal without glow, bat or less: cat" "1|1|rc=0" \
    "$(tty_has "+ cat $page")|$(tty_has 'Caps+X selects an area and copies its text.')|$(tail -1 "$work/tty")"
tty_cheat PATH="$stubs:$limited" -- -r capt
tty_check "cheat -r capt on a terminal: glow -p first" "1|1" "$(tty_has "+ glow -p $page")|$(tty_has "glow ran: -p $page")"
rm "$stubs/glow"
tty_cheat PATH="$stubs:$limited" -- -r capt
tty_check "cheat -r capt on a terminal without glow: bat as Markdown" 1 \
    "$(tty_has "+ bat --style=plain --paging=auto -l md $page")"
rm "$stubs/bat"
tty_cheat PATH="$stubs:$limited" -- -r capt
tty_check "cheat -r capt on a terminal without glow or bat: less" 1 "$(tty_has "+ less -RF $page")"

nopage="$work/nopage-repo"
mkdir -p "$nopage"
cp -R "$fx/." "$nopage/"
rm "$nopage/docs/reference/windows.md"
CHEAT_REPO="$nopage" cheat -r window
check "cheat -r window without the page: its GitHub URL, exit 0" \
    "0|https://github.com/simars/dotfiles/blob/main/docs/reference/windows.md" "$rc|$(out)"
check "cheat -r window without the page: says where it looked" 1 \
    "$(grep -cF "$nopage/docs/reference/windows.md" "$work/err")"
# A cheatsheet outside a docs folder (~/.cheatsheet.md): the page comes from the repo's docs.
mkdir -p "$work/elsewhere"
cp "$sheet" "$work/elsewhere/sheet.md"
CHEATSHEET="$work/elsewhere/sheet.md" cheat -r capt
check "cheat -r with a cheatsheet outside docs: the repo's page" "0|+ cat $page" "$rc|$(err | grep -v '^+ env')"
cheat -r win
check "cheat -r win: ambiguous, exit 2" "2|1|" "$rc|$(grep -c '^Ambiguous group "win"' "$work/err")|$(out)"
cheat -r nope
check "cheat -r nope: exit 1" "1|1" "$rc|$(grep -cx 'No group matches "nope"' "$work/err")"
for args in "-r" "-r a b" "-r ''" "-a x"; do
    eval "cheat $args"
    check "cheat $args: usage error, exit 2" "2|0" "$rc|$(lines)"
done

# --- the whole file: cheat -a ---
cheat -a
check "cheat -a: the whole file, first line first" "0|# Cheatsheet (test fixture)" "$rc|$(sed -n 1p "$work/out")"
check "cheat -a: all of it" "$(cat "$sheet")" "$(out)"
check "cheat -a piped: cat is printed" "+ cat $sheet" "$(err)"
printf '#!/bin/sh\necho "bat ran: $*"\n' > "$stubs/bat"
chmod +x "$stubs/bat"
tty_cheat PATH="$stubs:$limited" -- -a
tty_check "cheat -a on a terminal: bat" 1 "$(tty_has "+ bat --style=plain --paging=auto $sheet")"

# --- installed: the cheatsheet link and the parser beside it ---
inst="$work/inst"
mkdir -p "$inst/bin" "$inst/share/cheat"
cp "$cheat_script" "$inst/bin/cheat"
chmod +x "$inst/bin/cheat"
cp "$cheat_awk" "$inst/share/cheat/cheat.awk"
ln -s cheat "$inst/bin/cheatsheet"
rc=0
CHEAT_REPO="$fx" "$inst/bin/cheatsheet" ocr > "$work/out" 2> "$work/err" || rc=$?
check "cheatsheet (the link) finds its parser" "0|1" "$rc|$(lines)"

# --- the old shell functions are gone ---
check "bash: cheat is not a function in dot_aliases" 0 \
    "$(bash -c 'source "$1" > /dev/null 2>&1; type cheat cheatsheet 2>&1' sh "$repo/dot_aliases" | grep -c function)"
if command -v zsh > /dev/null 2>&1; then
    check "zsh: cheat is not a function in dot_aliases" 0 \
        "$(zsh -c 'source "$1" > /dev/null 2>&1; whence -w cheat cheatsheet 2>&1' sh "$repo/dot_aliases" | grep -c function)"
fi

# --- the real repo: the checks CI runs on docs/CHEATSHEET.md ---
for mode in --check --check-coverage --check-pointers; do
    rc=0
    CHEAT_REPO="$repo" "$cheat_script" "$mode" > "$work/out" 2> "$work/err" || rc=$?
    check "real repo: cheat $mode exits 0" "0" "$rc$( [[ "$rc" -eq 0 ]] || head -n 5 "$work/out" )"
done
CHEAT_REPO="$repo" "$cheat_script" ocr > "$work/out" 2> /dev/null || true
check "real repo: cheat ocr has a Caps+X line" 1 "$(grep -c 'Caps+X' "$work/out" | sed 's/^[1-9][0-9]*$/1/')"
CHEAT_REPO="$repo" "$cheat_script" workspace > "$work/out" 2> /dev/null || true
check "real repo: cheat workspace has the send-to-desktop rows for mac and omarchy" "1|1" \
    "$(grep -c '^Ctrl+Option+Cmd+Shift+1–9.*Send.*desktop.*  mac  *Window Keys$' "$work/out")|$(grep -c '^Ctrl+Alt+Super+Shift+1–9.*Send.*desktop.*  omarchy  *Window Keys$' "$work/out")"
CHEAT_REPO="$repo" "$cheat_script" "ctrl-b k" > "$work/out" 2> /dev/null || true
check "real repo: cheat \"ctrl-b k\" lists only rows holding that phrase" "yes|0" \
    "$( [[ "$(lines)" -ge 1 ]] && echo yes)|$(grep -vic 'ctrl-b k' "$work/out")"

echo "$pass passed, $fail failed"
[[ "$fail" -eq 0 ]]
