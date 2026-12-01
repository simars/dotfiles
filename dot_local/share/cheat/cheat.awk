# cheat.awk: the parser behind `cheat` (~/.local/bin/cheat). Reads docs/CHEATSHEET.md, whose groups are a `## Name`
# heading, an intro line ending `More: [title](reference/topic.md)` and a `| Keys / Command | Does | Where |` table.
#
#   LC_ALL=C awk -f cheat.awk -v mode=MODE [-v q=WORDS] [-v g=NAME] [-v color=0|1] [-v width=N] CHEATSHEET.md
#
#   tsv     one line per entry: group<TAB>keys<TAB>does<TAB>where
#   pick    one line per entry for the fzf picker: group<TAB>the row as search shows it (KEYS  DOES  WHERE  GROUP,
#           aligned, coloured with color=1, never wrapped; the Keys column is aligned at most 32 wide, so a longer key
#           pushes only its own row, and is never cut)
#   search  the entries holding every term of q (any case) in group, keys, does or where: KEYS  DOES  WHERE  GROUP.
#           q's terms are separated by \037 (the script passes one per argument), so a term may be a phrase with
#           spaces. Exit 1, printing nothing, when none do
#   groups  `Name (N)` per group, in file order
#   group   group g: its name, its intro (More: cheat -r <name>; wrapped at spaces with width > 0), a blank line,
#           its rows (KEYS  DOES  WHERE)
#   ref     group g's More link target, as written (reference/captures.md)
#   check   lint the format: one `FILE:LINE: message` per problem, `FILE:LINE: warning: message` for a long Does
#           (> 80 characters; > 100 is an error). Exit 1 on any error. Checks every group after the first `## `:
#           an intro line ending `More: [title](reference/topic.md)`, the exact table header, three cells per row,
#           Where words, no <br>, unique group names. Whether the link target exists is for the caller: links
#   links   `LINE<TAB>target` per More link, for that check
#   keys    one raw KEYS cell per entry, as written (backticks kept, \| restored), for the coverage check
#
# g matches any case: the exact name, else the one name it starts, else the one name holding it; exit 2 when several
# do (Ambiguous group), 1 when none does. Words and names are plain text, never regular expressions.
# color=1: keys bold cyan, Where and Group dim, group names bold. width > 0 (search and group) wraps DOES under its own
# column to fit, but never narrower than 30 characters, and caps the Keys column at 35% of the width (at least 16, less
# when DOES would get under 30): a longer key wraps at its ", " separators, Does, Where and Group staying on its first
# line, and a piece with no ", " that is still too wide gets a line of its own, the columns starting on the next. With
# width 0 (piped) every entry is one line. Widths count characters: bytes less UTF-8 continuation bytes.
# Portable: gawk, mawk and BSD awk, always run as LC_ALL=C (bytes).

function trim(s) {
    sub(/^[ \t]+/, "", s)
    sub(/[ \t]+$/, "", s)
    return s
}

# A cell for display: the escaped pipe back, backticks gone, trimmed.
function cell(s) {
    gsub("\001", "|", s)
    gsub(/`/, "", s)
    return trim(s)
}

# Display width: bytes less UTF-8 continuation bytes (\200-\277). Compared byte by byte, so an awk that counts
# characters itself (length and substr in UTF-8) gets the same answer.
function dw(s,   n, i, c) {
    n = length(s)
    for (i = length(s); i > 0; i--) {
        c = substr(s, i, 1)
        if (c >= "\200" && c <= "\277") n--
    }
    return n
}

function spaces(n,   s) {
    s = ""
    while (n-- > 0) s = s " "
    return s
}

function paint(code, s) {
    return (color && s != "") ? code s RESET : s
}

function add_row(line,   cells, k) {
    gsub(/\\\|/, "\001", line)
    sub(/^\|/, "", line)
    sub(/\|[ \t]*$/, "", line)
    k = split(line, cells, "|")
    nentries++
    egroup[nentries] = ngroups
    ekeys[nentries] = cell(cells[1])
    erkeys[nentries] = cells[1]
    gsub("\001", "|", erkeys[nentries])
    erkeys[nentries] = trim(erkeys[nentries])
    edoes[nentries] = k >= 2 ? cell(cells[2]) : ""
    ewhere[nentries] = k >= 3 ? cell(cells[3]) : ""
    gcount[ngroups]++
}

# Splits s into part[1..N] of at most w characters, at spaces (a longer word gets a line of its own). Returns N.
function wrap(s, w, part,   words, k, i, m, line) {
    split("", part)
    if (dw(s) <= w) {
        part[1] = s
        return 1
    }
    k = split(s, words, " ")
    m = 0
    line = ""
    for (i = 1; i <= k; i++) {
        if (line != "" && dw(line) + 1 + dw(words[i]) > w) {
            part[++m] = line
            line = words[i]
        } else {
            line = (line == "") ? words[i] : line " " words[i]
        }
    }
    part[++m] = line
    return m
}

# Splits the key s into part[1..N] of at most w characters at its ", " separators, each but the last keeping its comma.
# A piece wider than w on its own stays whole. Returns N.
function keywrap(s, w, part,   pieces, k, i, m, line, next_line) {
    split("", part)
    if (dw(s) <= w) {
        part[1] = s
        return 1
    }
    k = split(s, pieces, ", ")
    m = 0
    line = pieces[1]
    for (i = 2; i <= k; i++) {
        next_line = line ", " pieces[i]
        if (dw(next_line) + (i < k ? 1 : 0) > w) {
            part[++m] = line ","
            line = pieces[i]
        } else {
            line = next_line
        }
    }
    part[++m] = line
    return m
}

# Prints the entries list[1..m] as aligned columns, with the GROUP column when withgroup is 1. In pick mode each row
# follows its group name and a tab, and is never wrapped. See the header for the widths.
function show(list, m, withgroup,   i, e, kw, doesw, ww, gw, avail, cap, room, part, np, kpart, nk, j, d, first, k, line, fit) {
    kw = doesw = ww = gw = 0
    for (i = 1; i <= m; i++) {
        e = list[i]
        if (dw(ekeys[e]) > kw) kw = dw(ekeys[e])
        if (dw(edoes[e]) > doesw) doesw = dw(edoes[e])
        if (dw(ewhere[e]) > ww) ww = dw(ewhere[e])
        if (dw(gname[egroup[e]]) > gw) gw = dw(gname[egroup[e]])
    }
    fit = (width > 0 && mode != "pick")
    if (mode == "pick" && kw > 32) kw = 32
    if (fit) {
        cap = int(width * 0.35)
        room = width - 2 - (2 + ww) - (withgroup ? 2 + gw : 0) - 30
        if (room < cap) cap = room
        if (cap < 16) cap = 16
        if (kw > cap) kw = cap
        avail = width - (kw + 2) - (2 + ww) - (withgroup ? 2 + gw : 0)
        if (avail < 30) avail = 30
        if (avail < doesw) doesw = avail
    }
    for (i = 1; i <= m; i++) {
        e = list[i]
        np = wrap(edoes[e], doesw, part)
        if (fit) nk = keywrap(ekeys[e], kw, kpart)
        else {
            nk = 1
            kpart[1] = ekeys[e]
        }
        # Line by line: a key piece (if any left) and a Does piece (if any left); Where and Group on the first.
        j = d = first = 1
        while (first || j <= nk || d <= np) {
            k = (j <= nk) ? kpart[j] : ""
            j++
            if (fit && dw(k) > kw) {
                print paint(KEY, k)
                continue
            }
            line = paint(KEY, k) spaces(kw - dw(k)) "  "
            if (first) {
                line = line part[1] spaces(doesw - dw(part[1])) "  " paint(DIM, ewhere[e])
                if (withgroup) line = line spaces(ww - dw(ewhere[e])) "  " paint(DIM, gname[egroup[e]])
                first = 0
            } else if (d <= np) line = line part[d]
            d++
            sub(/ +$/, "", line)
            if (mode == "pick") line = gname[egroup[e]] "\t" line
            print line
        }
    }
}

# The group that name matches (see the header), or a message on stderr and exit 1 or 2.
function resolve(name,   want, i, m, hit, found, pass, at) {
    want = tolower(name)
    for (i = 1; i <= ngroups; i++)
        if (tolower(gname[i]) == want) return i
    for (pass = 1; pass <= 2; pass++) {
        m = 0
        found = ""
        for (i = 1; i <= ngroups; i++) {
            at = index(tolower(gname[i]), want)
            if (pass == 1 ? at == 1 : at > 0) {
                m++
                hit = i
                found = found (m > 1 ? ", " : "") gname[i]
            }
        }
        if (m == 1) return hit
        if (m > 1) {
            print "Ambiguous group \"" name "\": " found > "/dev/stderr"
            exit 2
        }
    }
    print "No group matches \"" name "\"" > "/dev/stderr"
    exit 1
}

function do_tsv(   e) {
    for (e = 1; e <= nentries; e++) print gname[egroup[e]] "\t" ekeys[e] "\t" edoes[e] "\t" ewhere[e]
}

function do_pick(   e, list) {
    for (e = 1; e <= nentries; e++) list[e] = e
    if (nentries) show(list, nentries, 1)
}

function do_keys(   e) {
    for (e = 1; e <= nentries; e++) print erkeys[e]
}

# Each \037-separated term of q, trimmed, must be in the entry (blank terms are skipped).
function do_search(   terms, nt, words, nw, t, e, w, hay, list, m) {
    nt = split(tolower(q), terms, "\037")
    nw = 0
    for (t = 1; t <= nt; t++) {
        terms[t] = trim(terms[t])
        if (terms[t] != "") words[++nw] = terms[t]
    }
    m = 0
    for (e = 1; e <= nentries; e++) {
        hay = tolower(gname[egroup[e]] " " ekeys[e] " " edoes[e] " " ewhere[e])
        for (w = 1; w <= nw; w++) if (!index(hay, words[w])) break
        if (w > nw) list[++m] = e
    }
    if (!m) exit 1
    show(list, m, 1)
}

function do_groups(   x) {
    for (x = 1; x <= ngroups; x++) print paint(BOLD, gname[x]) " (" gcount[x] ")"
}

# The intro's `More: [title](link)` becomes `More: cheat -r <name>`, quoted when the name needs it.
function do_group(   x, intro, at, ref, e, list, m, part, n, i) {
    x = resolve(g)
    intro = gintro[x]
    at = index(intro, "More: [")
    if (at) {
        ref = gname[x]
        if (ref ~ /[^A-Za-z0-9_.+-]/) ref = "\"" ref "\""
        intro = substr(intro, 1, at - 1) "More: cheat -r " ref
    }
    print paint(BOLD, gname[x])
    if (intro != "" && width > 0) {
        n = wrap(intro, width, part)
        for (i = 1; i <= n; i++) print part[i]
    } else if (intro != "") print intro
    print ""
    m = 0
    for (e = 1; e <= nentries; e++) if (egroup[e] == x) list[++m] = e
    show(list, m, 0)
}

# The target of the `More: [title](target)` in s, or "" when there is none. Found from "](", so a title may hold
# parentheses ([Runtimes (mise)]).
function more_target(s,   at, rest) {
    at = index(s, "More: [")
    rest = at ? substr(s, at) : ""
    at = index(rest, "](")
    rest = at ? substr(rest, at + 2) : ""
    at = index(rest, ")")
    return at ? substr(rest, 1, at - 1) : ""
}

function do_ref(   x, target) {
    x = resolve(g)
    target = more_target(gintro[x])
    if (target == "") {
        print "Group \"" gname[x] "\" has no More link" > "/dev/stderr"
        exit 1
    }
    print target
}

function problem(msg) {
    print FILENAME ":" FNR ": " msg
    nerr++
}

# A group's intro line is missing: reported at its heading.
function no_intro() {
    if (!want_intro) return
    if (mode == "check") {
        print FILENAME ":" intro_at ": group \"" cur "\" has no intro line ending More: [title](reference/topic.md)"
        nerr++
    }
    want_intro = 0
}

# Lints one line (mode check) or lists its More link (mode links); see the header.
function lint(line,   k, cells, where, w, nw, bad, does, target) {
    if (line ~ /^## /) {
        no_intro()
        cur = trim(substr(line, 4))
        if (cur in seen && mode == "check") problem("duplicate group \"" cur "\" (first at line " seen[cur] ")")
        else seen[cur] = FNR
        ingroup = 1
        want_intro = 1
        intro_at = FNR
        tbl = 0
        return
    }
    if (!ingroup) return
    if (mode == "check" && tolower(line) ~ /<br[ \t]*\/?>/) problem("<br> in a table cell or line")
    if (want_intro && line !~ /^[ \t]*$/) {
        want_intro = 0
        if (line ~ /^[|#]/) {
            if (mode == "check") {
                print FILENAME ":" intro_at ": group \"" cur "\" has no intro line ending More: [title](reference/topic.md)"
                nerr++
            }
        } else if (match(line, /More: \[[^]]+\]\([^)]+\)[ \t]*$/)) {
            target = more_target(substr(line, RSTART))
            if (mode == "links") print FNR "\t" target
            else if (target !~ /^reference\/[^\/]+\.md$/) problem("More link must be reference/<topic>.md, not " target)
        } else if (mode == "check") problem("intro line must end with More: [title](reference/topic.md)")
        return
    }
    if (mode != "check") return
    if (line !~ /^\|/) { tbl = 0; return }
    if (!tbl) {
        if (line ~ /^\|[ :|-]*$/ && index(line, "-")) { tbl = 1; return }
        sub(/[ \t]+$/, "", line)
        if (line != "| Keys / Command | Does | Where |") problem("table header must be exactly | Keys / Command | Does | Where |")
        return
    }
    gsub(/\\\|/, "\001", line)
    sub(/^\|/, "", line)
    sub(/\|[ \t]*$/, "", line)
    k = split(line, cells, "|")
    if (k != 3) {
        problem("row has " k " cells, expected 3")
        return
    }
    where = cell(cells[3])
    nw = split(where, w, " · ")
    bad = (where == "")
    for (k = 1; k <= nw; k++)
        if (w[k] != "mac" && w[k] != "omarchy" && w[k] != "linux" && w[k] != "all") bad = 1
    if (bad) problem("Where must be mac, omarchy, linux or all, joined by ' · ', not \"" where "\"")
    does = dw(cell(cells[2]))
    if (does > 100) problem("Does is " does " characters, over 100")
    else if (does > 80) {
        print FILENAME ":" FNR ": warning: Does is " does " characters, over 80"
    }
}

BEGIN {
    KEY = "\033[1;36m"
    DIM = "\033[2m"
    BOLD = "\033[1m"
    RESET = "\033[0m"
    width += 0
    ngroups = nentries = 0
    fence = intable = 0
    nerr = ingroup = want_intro = tbl = 0
}

/^```/ { fence = !fence; next }
fence { next }

mode == "check" || mode == "links" { lint($0) }

/^## / {
    gname[++ngroups] = trim(substr($0, 4))
    gcount[ngroups] = 0
    gintro[ngroups] = ""
    intable = 0
    next
}

/^\|/ {
    if (!ngroups) next
    if (!intable) {
        # The header row, then the separator row (| :--- | ...), which starts the rows.
        if ($0 ~ /^\|[ :|-]*$/ && index($0, "-")) intable = 1
        next
    }
    add_row($0)
    next
}

{ intable = 0 }

ngroups && gintro[ngroups] == "" && $0 !~ /^[ \t]*$/ && $0 !~ /^#/ { gintro[ngroups] = trim($0) }


END {
    if (mode == "tsv") do_tsv()
    else if (mode == "pick") do_pick()
    else if (mode == "keys") do_keys()
    else if (mode == "search") do_search()
    else if (mode == "groups") do_groups()
    else if (mode == "group") do_group()
    else if (mode == "ref") do_ref()
    else if (mode == "check") {
        no_intro()
        exit (nerr > 0)
    }
    else if (mode == "links") no_intro()
    else {
        print "cheat.awk: unknown mode \"" mode "\"" > "/dev/stderr"
        exit 2
    }
}
