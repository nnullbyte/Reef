# shellcheck shell=bash
# reef install, update and uninstall in the terminal, full screen. bin/reef sources this.
#
# It's only a front: it asks everything first, then runs the same `reef <command> --yes` as a
# child (REEF_TUI=1), with its output in a log, and draws the steps from the lines that prints
# (◆ a step, ✓ done, ! a warning, ✗ what failed). So the plain command and this one do the same
# things, in the same order, with the same safety (bin/reef → "keeping the desktop whole").
#
# Plain bash and coreutils: a fresh Arch may have nothing else yet. Colors are the terminal's
# own sixteen, which kitty takes from Reef's scheme. Dim is only for what is still to come: on a light
# theme it is too faint to read.

TUI_LOG="${XDG_CACHE_HOME:-$HOME/.cache}/reef/last-$cmd.log"

# Can it be drawn here? Anything else (a pipe, --yes, --plain, a tiny window) gets the plain one.
tui_fits() {
    [ "$YES" = 0 ] && [ "$DRY" = 0 ] && [ "$PLAIN" = 0 ] && [ -z "${REEF_TUI:-}" ] || return 1
    [ -t 0 ] && [ -t 1 ] && [ "${TERM:-dumb}" != dumb ] || return 1
    local size; size="$(stty size 2>/dev/null)" || return 1
    [ "${size% *}" -ge 18 ] && [ "${size#* }" -ge 50 ]
}

# ── the screen ──────────────────────────────────────────────────
tui_open() {
    TUI_STTY="$(stty -g)"
    TUI_ON=1 TUI_STOP=0 TUI_FRAME="" TUI_TICK=0
    case "${LC_ALL:-${LC_CTYPE:-${LANG:-}}}" in
        *[Uu][Tt][Ff]*) TUI_SPIN=(⠋ ⠙ ⠹ ⠸ ⠼ ⠴ ⠦ ⠧ ⠇ ⠏) TUI_OK=✓ TUI_NO=✗ TUI_DOT=· TUI_AT=› TUI_FULL=━ TUI_EMPTY=─ ;;
        *) TUI_SPIN=('|' / - '\') TUI_OK=+ TUI_NO=x TUI_DOT=. TUI_AT='>' TUI_FULL='=' TUI_EMPTY=- ;;
    esac
    [ "$TERM" = linux ] && TUI_SPIN=('|' / - '\') TUI_OK=+ TUI_NO=x TUI_DOT=. TUI_AT='>' TUI_FULL='=' TUI_EMPTY=-
    trap tui_close EXIT
    trap 'TUI_STOP=1' TERM HUP
    trap : WINCH
    tui_catch
    tui_raw
    printf '\e[?1049h\e[?25l\e[2J'
}
# Ctrl+C is a key here (tui_key) and Ctrl+Z nothing, so they can't cut off what runs behind the
# screen. -isig isn't enough: bash's read turns the signals back on while it waits.
tui_catch() { TUI_INT=0; trap 'TUI_INT=1' INT; trap '' TSTP; }
tui_raw() { stty -echo -icanon -isig min 1 time 0; }
tui_close() {
    [ "${TUI_ON:-0}" = 1 ] || return 0
    TUI_ON=0
    trap - INT TSTP
    printf '\e[0m\e[?25h\e[?1049l'
    stty "$TUI_STTY" 2>/dev/null || true
}

# A frame is built whole, then written over the last one, so nothing flickers.
tui_begin() {   # tui_begin TITLE
    local size; size="$(stty size 2>/dev/null || echo 24 80)"
    TUI_ROWS="${size% *}" TUI_COLS="${size#* }"
    TUI_W=$(( TUI_COLS - 4 < 76 ? TUI_COLS - 4 : 76 ))
    printf -v TUI_PAD '%*s' $(( (TUI_COLS - TUI_W) / 2 )) ''
    TUI_FRAME="" TUI_LINES=0
    tui_line
    tui_line "${B}${TUI_C}" "Reef" "" "  $1"
    tui_line
}
tui_line() {    # tui_line [STYLE TEXT]…: one line, cut to the width
    local left="$TUI_W" out="" text
    [ "$TUI_LINES" -lt $(( TUI_ROWS - 1 )) ] || return 0
    while [ $# -gt 1 ]; do
        text="${2:0:left}"; left=$(( left - ${#text} ))
        out+="$1$text$R"; shift 2
    done
    TUI_FRAME+="$TUI_PAD$out"$'\e[K\n'
    TUI_LINES=$(( TUI_LINES + 1 ))
}
tui_end() {     # tui_end KEYS: the last line, at the bottom
    printf '\e[H%s\e[J\e[%s;1H%s%s%s\e[K' "$TUI_FRAME" "$TUI_ROWS" "$TUI_PAD" "${1:0:TUI_W}" "$R"
}
tui_wrap() {    # tui_wrap STYLE TEXT: as many lines as it takes
    local style="$1" word line=""
    set -f
    for word in $2; do
        if [ $(( ${#line} + ${#word} + 1 )) -gt "$TUI_W" ]; then tui_line "$style" "$line"; line=""; fi
        line+="${line:+ }$word"
    done
    set +f
    [ -z "$line" ] || tui_line "$style" "$line"
}

# The next key, or "" after a moment (a resize or a tick redraws).
tui_key() {
    local k rest=""
    KEY=""
    [ "$TUI_STOP" = 1 ] && { KEY=quit; return 0; }
    if [ "$TUI_INT" = 1 ] || ! IFS= read -rsn1 -t "${1:-0.5}" k; then
        if [ "$TUI_INT" = 1 ]; then TUI_INT=0 KEY=stop
        elif [ "$TUI_STOP" = 1 ]; then KEY=quit; fi
        return 0
    fi
    case "$k" in
        $'\e') IFS= read -rsn2 -t 0.05 rest || true
            case "$rest" in '[A'|OA) KEY=up ;; '[B'|OB) KEY=down ;; '[C'|OC) KEY=right ;; '[D'|OD) KEY=left ;; '') KEY=quit ;; esac ;;
        ''|$'\n'|$'\r') KEY=enter ;;
        ' ') KEY=space ;;
        k|K) KEY=up ;; j|J|$'\t') KEY=down ;; h|H) KEY=left ;; l|L) KEY=right ;;
        q|Q) KEY=quit ;;
        $'\x03') KEY=stop ;;
    esac
}

# ── asking ──────────────────────────────────────────────────────
# A form: OPT_KEY, OPT_ON (1, 0, or - for one that can't be changed), OPT_NAME and OPT_WHY, then
# two buttons. Returns 0 for the first button.
tui_form() {    # tui_form TITLE INTRO GO STAY [first focus]
    local title="$1" intro="$2" go="$3" stay="$4" n=${#OPT_KEY[@]} i box mark
    local at="${5:-$n}"
    while :; do
        tui_begin "$title"
        [ -z "$intro" ] || { tui_wrap "" "$intro"; tui_line; }
        for ((i = 0; i < n; i++)); do
            mark="  "; [ "$at" = "$i" ] && mark="$TUI_AT "
            case "${OPT_ON[i]}" in 1) box="[$TUI_OK] " ;; 0) box="[ ] " ;; *) box="$TUI_DOT " ;; esac
            tui_line "$TUI_C" "$mark" "$TUI_C" "$box" "$([ "$at" = "$i" ] && printf %s "$B")" "${OPT_NAME[i]}"
            [ -z "${OPT_WHY[i]}" ] || tui_line "" "      ${OPT_WHY[i]}"
        done
        [ "$n" = 0 ] || tui_line
        tui_line "$([ "$at" = "$n" ] && printf %s "$TUI_ON_BUTTON" || printf %s "$TUI_C")" "  $go  " "" "   " \
            "$([ "$at" = $((n + 1)) ] && printf %s "$TUI_ON_BUTTON")" "  $stay  "
        tui_end "$([[ " ${OPT_ON[*]} " == *" "[01]" "* ]] && echo "arrows move $TUI_DOT space changes $TUI_DOT ")enter chooses $TUI_DOT q leaves"
        tui_key
        case "$KEY" in
            up) i=$(( (at > n ? n : at) - 1 )); if [ "$i" -ge 0 ] && [ "${OPT_ON[i]}" != - ]; then at=$i; fi ;;
            down) [ "$at" -ge "$n" ] || at=$(( at + 1 )) ;;
            left) [ "$at" -le "$n" ] || at=$n ;;
            right) [ "$at" -lt "$n" ] || at=$(( n + 1 )) ;;
            space|enter)
                if [ "$at" -lt "$n" ]; then
                    case "${OPT_ON[at]}" in 1) OPT_ON[at]=0 ;; 0) OPT_ON[at]=1 ;; esac
                elif [ "$at" = "$n" ]; then return 0
                else return 1; fi ;;
            quit|stop) return 1 ;;
        esac
    done
}
opt() { OPT_KEY+=("$1"); OPT_ON+=("$2"); OPT_NAME+=("$3"); OPT_WHY+=("${4:-}"); }
opt_clear() { OPT_KEY=() OPT_ON=() OPT_NAME=() OPT_WHY=(); }
chosen() { local i; for i in "${!OPT_KEY[@]}"; do [ "${OPT_KEY[i]}" = "$1" ] && [ "${OPT_ON[i]}" = 1 ] && return 0; done; return 1; }

# sudo asks for the password itself, on this screen: Reef never sees it.
tui_sudo() {    # tui_sudo TITLE → 1 when it wasn't given
    [ -n "$ROOTDIR" ] || [ "$(id -u)" = 0 ] && return 0
    have sudo || die "sudo isn't installed: Reef needs it to put its files in /usr and /etc"
    sudo -n true 2>/dev/null && return 0
    tui_begin "$1"
    tui_wrap "" "Reef's files, its session and the login screen live in /usr and /etc. sudo asks for your password once, now."
    tui_line
    tui_end ""
    printf '\e[%s;1H\e[?25h' $((TUI_LINES + 1))
    stty "$TUI_STTY"
    trap : INT                      # Ctrl+C here only leaves sudo's prompt
    local ok=0
    sudo -p "$TUI_PAD""Password: " -v </dev/tty || ok=1
    tui_catch
    tui_raw
    printf '\e[?25l\e[2J'
    [ "$ok" = 0 ] || return 1
    # Some setups ask every single time. The plain command can do that; a screen can't.
    if ! sudo -n true 2>/dev/null; then
        tui_close
        info "your sudo asks for the password every time, so this goes on as plain text"
        exec env REEF_PLAIN=1 "$SELF" "${ARGS[@]}"
    fi
}

# ── running ─────────────────────────────────────────────────────
# tui_run TITLE STEPS ARGS…: `reef ARGS --yes` with its steps on screen. Sets TUI_NOTES.
tui_run() {
    local title="$1" pid rc=0 i line done_=0 total width tail_ rows shown asked=0 now=""
    local -a steps past notes last
    IFS='|' read -ra steps <<<"$2"
    shift 2
    mkdir -p "$(dirname "$TUI_LOG")"
    : > "$TUI_LOG"
    TUI_RUN="$(mktemp -d)"
    REEF_TUI=1 REEF_CANCEL="$TUI_RUN/cancel" "$SELF" "$@" --yes </dev/null >"$TUI_LOG" 2>&1 &
    pid=$!
    while :; do
        shown=0; kill -0 "$pid" 2>/dev/null || shown=1       # ended: draw what it said last, then stop
        past=() notes=() last=()
        while IFS= read -r line; do
            line="${line//$'\r'/}"
            case "$line" in
                '◆ '*) past+=("${line#◆ }"); last=() ;;
                '  ! '*) notes+=("${line#  ! }"); last+=("$line") ;;
                *[![:space:]]*) last+=("$line") ;;
            esac
        done < <(sed 's/\x1b\[[0-9;?]*[A-Za-z]//g' "$TUI_LOG")
        # Steps it takes that weren't foreseen are shown all the same.
        now="${past[-1]:-}"
        tui_begin "$title"
        done_=$(( ${#past[@]} > 0 ? ${#past[@]} - 1 : 0 ))
        for ((i = 0; i < done_; i++)); do tui_line "$G" "  $TUI_OK " "" "${past[i]}"; done
        if [ -n "$now" ]; then
            tui_line "$TUI_C" "  ${TUI_SPIN[TUI_TICK % ${#TUI_SPIN[@]}]} " "$B" "$now"
        else
            tui_line "$TUI_C" "  ${TUI_SPIN[TUI_TICK % ${#TUI_SPIN[@]}]} " "$B" "Starting"
        fi
        total=${#past[@]}
        for line in "${steps[@]}"; do
            for i in "${past[@]}"; do [ "$i" = "$line" ] && continue 2; done
            tui_line "$D" "    $line"; total=$(( total + 1 ))
        done
        [ "$total" -gt 0 ] || total=1
        width=$(( TUI_W * done_ / total ))
        tui_line
        printf -v line '%*s' "$width" ''; printf -v tail_ '%*s' $(( TUI_W - width )) ''
        tui_line "$TUI_C" "${line// /$TUI_FULL}" "$D" "${tail_// /$TUI_EMPTY}"
        tui_line
        rows=$(( TUI_ROWS - TUI_LINES - 3 ))
        [ "$rows" -gt 8 ] && rows=8
        i=$(( ${#last[@]} > rows ? ${#last[@]} - rows : 0 ))
        for ((; i < ${#last[@]} && rows > 0; i++)); do tui_line "" "${last[i]}"; done
        if [ "$asked" = 1 ]; then tui_end "stopping as soon as it's safe to"; else tui_end "ctrl+c stops it safely"; fi
        [ "$shown" = 1 ] && break
        TUI_TICK=$(( TUI_TICK + 1 ))
        tui_key 0.12
        # It's never cut off halfway: the child looks for this between steps.
        if [ "$KEY" = stop ] || [ "$TUI_STOP" = 1 ]; then TUI_STOP=0; asked=1; : > "$TUI_RUN/cancel"; fi
    done
    wait "$pid" || rc=$?
    rm -r "$TUI_RUN"
    TUI_NOTES=("${notes[@]}")
    TUI_FAIL=("${last[@]}")
    return "$rc"
}

# The end: what happened, what to know, one button. The same goes on the terminal after.
tui_result() {  # tui_result CODE TITLE GOOD
    local code="$1" title="$2" good="$3" head line i
    case "$code" in
        0) head="$good" ;;
        130) head="Stopped. Nothing was left half done." ;;
        *) head="It didn't work." ;;
    esac
    while :; do
        tui_begin "$title"
        if [ "$code" = 0 ]; then tui_line "$G" "$TUI_OK " "$B" "$head"
        elif [ "$code" = 130 ]; then tui_line "$Y" "! " "$B" "$head"
        else tui_line "$E" "$TUI_NO " "$B" "$head"; fi
        tui_line
        if [ "$code" = 0 ]; then
            for line in "${TUI_NOTES[@]}"; do tui_wrap "$Y" "$line"; done
        elif [ "$code" != 130 ]; then
            i=$(( ${#TUI_FAIL[@]} > 12 ? ${#TUI_FAIL[@]} - 12 : 0 ))
            for ((; i < ${#TUI_FAIL[@]}; i++)); do tui_wrap "" "${TUI_FAIL[i]}"; done
        fi
        [ "$code" = 0 ] && [ ${#TUI_NOTES[@]} -eq 0 ] || tui_line
        tui_line "" "Everything it did: ${TUI_LOG/#$HOME/\~}"
        tui_line
        tui_line "$TUI_ON_BUTTON" "  Close  "
        tui_end "enter closes"
        tui_key
        case "$KEY" in enter|space|quit|stop) break ;; esac
    done
    tui_close
    if [ "$code" = 0 ]; then ok "$head"; for line in "${TUI_NOTES[@]}"; do warn "$line"; done
    elif [ "$code" = 130 ]; then warn "$head"
    else fail "$head"; for line in "${TUI_FAIL[@]}"; do printf '%s\n' "$line"; done; fi
    info "${D}log: ${TUI_LOG/#$HOME/\~}$R"
    exit "$code"
}
tui_leave() { tui_close; info "nothing changed"; exit 0; }

# ── the three ───────────────────────────────────────────────────
TUI_C=$'\e[34m' TUI_ON_BUTTON=$'\e[7m\e[1m'

tui_install() {
    local args=(install) steps="" dm
    as_user
    tui_open
    opt_clear
    opt packages "$PACKAGES" "The packages Reef runs on" "whatever is missing, with pacman and paru or yay"
    opt hypr $((1 - KEEP_HYPR)) "Hyprland's config" "yours is kept beside it, and your keyboard and monitors carry over"
    opt apps "$APPS" "Terminal, prompt and greeting" "kitty, starship, fastfetch and GTK colors"
    dm="$(other_dm)"
    opt greeter $([ "$GREETER" = no ] && echo 0 || echo 1) "Login screen" "SDDM, looking like Reef's lock screen${dm:+ (in place of $dm, which stays installed)}"
    [ -d "$SRC/.git" ] && opt link "$LINK" "Run from this folder" "for working on Reef: what you edit in ${SRC/#$HOME/\~} applies live"
    tui_form "install $VERSION" "Reef checks everything first and only then changes your desktop, in one go. If the new shell doesn't start, it all goes back." "Install" "Cancel" || tui_leave
    tui_sudo "install $VERSION" || tui_leave
    chosen packages && steps+="Packages|" || args+=(--no-packages)
    steps+="Checking the new files|Putting them in place|"
    chosen hypr || args+=(--keep-hypr)
    chosen apps && steps+="Terminal, prompt and greeting|" || args+=(--no-apps)
    steps+="Services|"
    if chosen greeter; then args+=(--greeter); steps+="Login screen|"; else args+=(--no-greeter); fi
    chosen link && args+=(--link)
    local rc=0
    tui_run "install $VERSION" "${steps}Done" "${args[@]}" || rc=$?
    tui_result "$rc" "install $VERSION" "Reef $VERSION is installed.$(up_note)"
}
up_note() { shell_up && echo " It's running." || echo " Log out and choose the Reef session."; }

tui_update() {
    local args=("$@") installed next="" news="" src log="" title intro go=Update rc=0
    as_user
    tui_open
    installed="$(cat "$SYS/reef/VERSION" 2>/dev/null || echo "$VERSION")"
    src="$(update_source)"
    if [ "${args[0]}" = update ] && [ -d "$src/.git" ]; then
        tui_begin update; tui_line "" "Looking for a new version…"; tui_end ""
        if update_fetch "$src" 2>/dev/null; then
            next="$(git -C "$src" show '@{u}:reef/VERSION' 2>/dev/null || true)"
            news="$(git -C "$src" rev-list --count 'HEAD..@{u}' 2>/dev/null || echo 0)"
            log="$(git -C "$src" log --format=%s 'HEAD..@{u}' 2>/dev/null | head -8)"
        else
            log=""; news=offline
        fi
    fi
    next="${next:-$(cat "$src/reef/VERSION" 2>/dev/null || echo "$VERSION")}"
    title="update"
    case "$news" in
        offline) intro="Couldn't reach GitHub, so this puts in place what ${src/#$HOME/\~} has now (Reef $next)." ;;
        0) if [ "$installed" = "$next" ]; then intro="You have the latest, Reef $next. Its files can be put in place again."; go="Do it again"
           else intro="Reef $installed is installed; $next is ready."; fi ;;
        '') intro="Reef $installed is installed; $next is ready." ;;
        *) intro="$([ "$installed" = "$next" ] && echo "Reef $next, with $news new changes." || echo "From Reef $installed to $next.")" ;;
    esac
    opt_clear
    while IFS= read -r line; do [ -z "$line" ] || opt news - "$line"; done <<<"$log"
    tui_form "$title" "$intro Files you changed stay as they are, and if the new version doesn't start, this one comes back." "$go" "Not now" || tui_leave
    tui_sudo "$title" || tui_leave
    local steps="Packages|Checking the new files|Putting them in place|"
    [ "$news" = "" ] || [ "$news" = offline ] || steps="Getting the new version|$steps"
    [ "$APPS" = 1 ] && steps+="Terminal, prompt and greeting|" || args+=(--no-apps)
    [ "$KEEP_HYPR" = 1 ] && args+=(--keep-hypr)
    reef_theme_on && steps+="Login screen|"
    [ "$news" = offline ] && args+=(--no-fetch)
    tui_run "$title" "${steps}Done" "${args[@]}" || rc=$?
    tui_result "$rc" "$title" "Reef $(cat "$SYS/reef/VERSION" 2>/dev/null || echo "$next") is in place.$(shell_up && echo " It's running.")"
}

tui_uninstall() {
    local args=(uninstall) steps="Closing the shell|" b n=0 names="" rc=0
    as_user
    tui_open
    while read -r b; do
        n=$((n + 1)); b="${b%.reef-bak.*}"; names+="${names:+, }${b/#$HOME/\~}"
    done < <(backups_newest)
    opt_clear
    [ "$n" = 0 ] || opt restore 1 "Put back what Reef replaced ($n)" "$names"
    opt system 1 "Remove the session and the login screen" "$SYS and the reef and coral commands"
    tui_form "uninstall" "This takes Reef off this computer. Your settings, mods and packages stay." "Uninstall" "Cancel" "$(( ${#OPT_KEY[@]} + 1 ))" || tui_leave
    if chosen system; then tui_sudo uninstall || tui_leave; else args+=(--keep-system); fi
    { [ "$n" = 0 ] || chosen restore; } || args+=(--no-restore)
    steps+="Putting your files back|"
    chosen system && steps+="Removing the system files|"
    tui_run "uninstall" "${steps}Done" "${args[@]}" || rc=$?
    tui_result "$rc" "uninstall" "Reef is gone. Your settings stay in ${CONFIG_HOME/#$HOME/\~}/reef."
}
