#!/bin/bash
#
# LightDM hardening for Linux Mint (Cinnamon / slick-greeter).
#
#   sudo ./harden-lightdm.sh            apply, then verify the EFFECTIVE config
#   sudo ./harden-lightdm.sh --check    audit only, change nothing
#   sudo ./harden-lightdm.sh --revert   undo: restore the oldest backup, remove the drop-in
#
# How it works (all verified against `lightdm --show-config` output):
#   * Settings go in a drop-in: /etc/lightdm/lightdm.conf.d/99-hardening.conf
#   * LightDM reads /etc/lightdm/lightdm.conf LAST, so that file (and any later /etc file)
#     can override the drop-in. After writing it, the script reads the MERGED config, finds
#     the file that still wins for each key, and edits that /etc file (old line is commented).
#   * It never overwrites lightdm.conf and never sets greeter-session / user-session /
#     autologin-user itself. It only REPAIRS them when they point at something that does not exist.
#   * It never restarts lightdm (that would end your session). Reboot to apply.

set -uo pipefail

MODE=apply
for a in "$@"; do
    case "$a" in
        --check)  MODE=check ;;
        --revert) MODE=revert ;;
        -h|--help) sed -n '2,19p' "$0"; exit 0 ;;
        *) echo "Unknown option: $a"; exit 1 ;;
    esac
done
[ "$EUID" -eq 0 ] || exec sudo "$0" "$@"
command -v lightdm >/dev/null || { echo "lightdm not installed; nothing to do."; exit 0; }

DROPIN=/etc/lightdm/lightdm.conf.d/99-hardening.conf
BAK="/root/lightdm-backup-$(date +%F_%H%M%S)"
LOG=/root/lightdm-hardening.log
say() { echo "$*" | tee -a "$LOG"; }

# section|key|required value
DESIRED=(
    "LightDM|minimum-vt|7"
    "Seat:*|allow-guest|false"
    "Seat:*|autologin-guest|false"
    "Seat:*|greeter-hide-users|true"
    "Seat:*|greeter-show-manual-login|true"
    "Seat:*|greeter-show-remote-login|false"
    "XDMCPServer|enabled|false"
    "VNCServer|enabled|false"
)

# ---------------- parse `lightdm --show-config` ----------------
# Output looks like:   "   [Seat:*]"  /  "G  allow-guest=false"  /  "Sources:"  /  "G  /etc/.../99-hardening.conf"
# Legacy [SeatDefaults] keys are already folded into [Seat:*] by LightDM.
declare -A EFF SRC LET FILES
load_cfg() {
    EFF=(); SRC=(); LET=(); FILES=()
    local out line sec="" insrc=0 k
    out="$(lightdm --show-config 2>&1)" || { echo "$out" >&2; return 1; }
    while IFS= read -r line; do
        if [ "$line" = "Sources:" ]; then insrc=1; continue; fi
        if [ "$insrc" = 1 ]; then
            [[ "$line" =~ ^([A-Z]+)[[:space:]]+(/.*)$ ]] && FILES["${BASH_REMATCH[1]}"]="${BASH_REMATCH[2]}"
            continue
        fi
        if [[ "$line" =~ ^[[:space:]]+\[(.*)\]$ ]]; then sec="${BASH_REMATCH[1]}"; continue; fi
        if [[ "$line" =~ ^[[:space:]]*\[(.*)\][[:space:]]*$ ]]; then
            EFF["$sec|${BASH_REMATCH[2]}"]="${BASH_REMATCH[3]}"
            LET["$sec|${BASH_REMATCH[2]}"]="${BASH_REMATCH[1]}"
        fi
    done <<< "$out"
    for k in "${!LET[@]}"; do SRC["$k"]="${FILES[${LET[$k]}]:-unknown}"; done
}
get() { echo "${EFF["$1|$2"]:-}"; }
src_of() { echo "${SRC["$1|$2"]:-}"; }

session_exists() {
    local d
    for d in /usr/share/xsessions /usr/share/wayland-sessions /usr/share/lightdm/sessions /usr/local/share/xsessions; do
        [ -e "$d/$1.desktop" ] && return 0
    done
    return 1
}

EDITS=0
# Comment out the key in [sec] of file $1 and (if $4 non-empty) add key=value in its place.
edit_file() {
    local f="$1" sec="$2" key="$3" val="$4" tmp
    tmp="$(mktemp)"
    awk -v sec="$sec" -v key="$key" -v val="$val" '
        /^[[:space:]]*\[/ { cur=$0; sub(/^[[:space:]]*\[/,"",cur); sub(/\][[:space:]]*$/,"",cur); if (cur=="SeatDefaults") cur="Seat:*" }
        cur==sec && $0 ~ ("^[[:space:]]*" key "[[:space:]]*=") {
            print "# DISABLED by hardening: " $0
            if (val != "") print key "=" val
            next
        }
        { print }' "$f" > "$tmp"
    if cmp -s "$f" "$tmp"; then rm -f "$tmp"; return 1; fi
    cat "$tmp" > "$f"; rm -f "$tmp"
    EDITS=$((EDITS + 1))
    say "  edited $f: [$sec] $key -> ${val:-<removed>}"
}

# Fix one key that an /etc file (other than our drop-in) still overrides.
fix_key() {
    local sec="$1" key="$2" val="$3" src
    src="$(src_of "$sec" "$key")"
    if [[ "$src" == /etc/* && "$src" != "$DROPIN" ]]; then
        edit_file "$src" "$sec" "$key" "$val" || say "  could not edit $src for [$sec] $key (unusual formatting); fix by hand"
    else
        say "  cannot auto-fix [$sec] $key: set by ${src:-unknown} (outside /etc, or not found)"
    fi
}

write_dropin() {
    local xs
    xs="$(get 'Seat:*' xserver-command)"; xs="${xs:-X}"
    [[ "$xs" == *"-nolisten tcp"* ]] || xs="$xs -nolisten tcp"   # keep vendor flags such as -core
    cat > "$DROPIN" <<EOF
[LightDM]
minimum-vt=7

[Seat:*]
allow-guest=false
autologin-guest=false
greeter-hide-users=true
greeter-show-manual-login=true
greeter-show-remote-login=false
xserver-command=$xs

[XDMCPServer]
enabled=false

[VNCServer]
enabled=false
EOF
    chmod 644 "$DROPIN"
}

fix_conflicts() {
    local d sec key val cur g s repl
    for d in "${DESIRED[@]}"; do
        IFS='|' read -r sec key val <<< "$d"
        cur="$(get "$sec" "$key")"
        [ "$cur" = "$val" ] && continue
        fix_key "$sec" "$key" "$val"
    done

    # X server must not listen on TCP
    cur="$(get 'Seat:*' xserver-command)"
    if [[ "$cur" != *"-nolisten tcp"* ]]; then fix_key 'Seat:*' xserver-command "${cur:-X} -nolisten tcp"; fi

    # autologin must be off
    cur="$(get 'Seat:*' autologin-user)"
    [ -n "$cur" ] && fix_key 'Seat:*' autologin-user ""

    # repair a greeter that does not exist (this is what stops lightdm from starting)
    g="$(get 'Seat:*' greeter-session)"
    if [ -n "$g" ] && [ ! -e "/usr/share/xgreeters/$g.desktop" ]; then
        repl=""
        for s in lightdm-slick-greeter lightdm-gtk-greeter; do
            [ -e "/usr/share/xgreeters/$s.desktop" ] && { repl="$s"; break; }
        done
        if [ -n "$repl" ]; then fix_key 'Seat:*' greeter-session "$repl"
        else say "  greeter '$g' is missing and no known greeter is installed: install lightdm-slick-greeter"; fi
    fi

    # repair user-session=default when no such session exists (Mint uses cinnamon)
    s="$(get 'Seat:*' user-session)"
    if [ "$s" = "default" ] && ! session_exists default; then
        if session_exists cinnamon; then fix_key 'Seat:*' user-session cinnamon
        else fix_key 'Seat:*' user-session ""; fi
    fi
}

harden_perms() {
    local d
    for d in /etc/lightdm /etc/xdg/lightdm; do
        [ -d "$d" ] || continue
        find "$d" ! -type l ! -user root -exec chown root:root {} + 2>/dev/null
        find "$d" ! -type l -perm /022 -exec chmod go-w {} + 2>/dev/null
    done
    [ -f /etc/lightdm/keys.conf ] && chmod 600 /etc/lightdm/keys.conf
}

perms_report() {
    local d bad
    for d in /etc/lightdm /etc/xdg/lightdm; do
        [ -d "$d" ] || continue
        bad="$(find "$d" ! -type l \( ! -user root -o -perm /022 \) 2>/dev/null)"
        if [ -n "$bad" ]; then FAILS=$((FAILS + 1)); echo "  FAIL permissions/ownership under $d:"; echo "$bad" | sed 's/^/        /'
        else echo "  PASS permissions/ownership under $d"; fi
    done
}

FAILS=0
verify() {
    local d sec key val cur src g s
    FAILS=0
    for d in "${DESIRED[@]}"; do
        IFS='|' read -r sec key val <<< "$d"
        cur="$(get "$sec" "$key")"; src="$(src_of "$sec" "$key")"
        if [ "$cur" = "$val" ]; then printf '  PASS [%s] %s=%s\n' "$sec" "$key" "$cur"
        else FAILS=$((FAILS + 1)); printf '  FAIL [%s] %s=%s (want %s) set by %s\n' "$sec" "$key" "${cur:-<unset>}" "$val" "${src:-vendor default}"; fi
    done
    cur="$(get 'Seat:*' xserver-command)"
    if [[ "$cur" == *"-nolisten tcp"* ]]; then printf '  PASS xserver-command=%s\n' "$cur"
    else FAILS=$((FAILS + 1)); printf '  FAIL xserver-command=%s (no -nolisten tcp) set by %s\n' "${cur:-<unset>}" "$(src_of 'Seat:*' xserver-command)"; fi
    cur="$(get 'Seat:*' autologin-user)"
    if [ -z "$cur" ]; then echo "  PASS autologin-user is not set"
    else FAILS=$((FAILS + 1)); printf '  FAIL autologin-user=%s set by %s\n' "$cur" "$(src_of 'Seat:*' autologin-user)"; fi
    g="$(get 'Seat:*' greeter-session)"
    if [ -z "$g" ] || [ -e "/usr/share/xgreeters/$g.desktop" ]; then printf '  PASS greeter-session=%s exists\n' "${g:-<default>}"
    else FAILS=$((FAILS + 1)); printf '  FAIL greeter-session=%s but /usr/share/xgreeters/%s.desktop is missing (lightdm will not start)\n' "$g" "$g"; fi
    s="$(get 'Seat:*' user-session)"
    if [ -z "$s" ] || session_exists "$s"; then printf '  PASS user-session=%s\n' "${s:-<default>}"
    else FAILS=$((FAILS + 1)); printf '  FAIL user-session=%s but no %s.desktop session file exists (login would fail)\n' "$s" "$s"; fi
    perms_report
}

restore_backup() {   # $1 = backup dir
    cp -a "$1/lightdm/." /etc/lightdm/
    [ -d "$1/xdg-lightdm" ] && cp -a "$1/xdg-lightdm/." /etc/xdg/lightdm/
    rm -f "$DROPIN"
}

rollback() {
    say "lightdm --show-config FAILED after changes; rolling back from $BAK"
    restore_backup "$BAK"
    exit 1
}

# ============================== main ==============================
if [ "$MODE" = revert ]; then
    first="$(ls -d /root/lightdm-backup-* 2>/dev/null | head -1)"
    [ -n "$first" ] || { echo "No backup found in /root/lightdm-backup-*"; exit 1; }
    restore_backup "$first"
    say "Reverted /etc/lightdm from the oldest backup ($first) and removed $DROPIN. Reboot to apply."
    exit 0
fi

load_cfg || { say "lightdm --show-config FAILED before any change; aborting (fix the config first)."; exit 1; }

if [ "$MODE" = check ]; then
    echo "== Effective LightDM config (audit only, nothing changed) =="
    verify
    echo; echo "$FAILS check(s) failed."
    [ "$FAILS" -eq 0 ] && exit 0 || exit 2
fi

mkdir -p "$BAK" /etc/lightdm/lightdm.conf.d
cp -a /etc/lightdm "$BAK/"
[ -d /etc/xdg/lightdm ] && cp -a /etc/xdg/lightdm "$BAK/xdg-lightdm"
say "Backup: $BAK"

write_dropin
load_cfg || rollback
# Repeat: fixing one overriding file can expose another one underneath it
# (e.g. lightdm.conf masking autologin-user in 70-linuxmint.conf).
for pass in 1 2 3 4 5; do
    EDITS=0
    fix_conflicts
    [ "$EDITS" -eq 0 ] && break
    load_cfg || rollback
done
load_cfg || rollback
harden_perms

echo; echo "== Effective LightDM config after changes =="
verify
echo
if [ "$FAILS" -eq 0 ]; then say "All checks passed."; else say "$FAILS check(s) FAILED; see above."; fi
echo "lightdm was NOT restarted (that would end your session). Reboot to apply."
echo "Recovery from a text console (Ctrl+Alt+F3):  sudo $(readlink -f "$0") --revert && sudo systemctl reset-failed lightdm && sudo systemctl restart lightdm"
[ "$FAILS" -eq 0 ] && exit 0 || exit 2
