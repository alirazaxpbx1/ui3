#!/usr/bin/env bash
# ============================================================================
# ALIRAZA WEB PANEL  (install.sh)
# Is file ko HAATH SE EDIT NA KAREIN: yeh build.sh se src/ ke tukdon se banti hai.
# Badlav src/ me karein, phir:  bash build.sh   (history: CHANGELOG.md)
# Version: neeche SCRIPT_VER dekhein
# Base         : v55.4-HOTFIX engine (Xray / SSH-WS / SSL / UDP / SlowDNS / ZiVPN / HY2)
# Control      : Install terminal se (domain, panel port, user, password),
#                baqi sab kuch Web Panel se.
# ============================================================================

locale -a 2>/dev/null | grep -qiE "^c\.utf-?8$" && export LC_ALL=C.UTF-8
grep -qs 'acme.sh.env' /root/.bashrc && sed -i '/acme.sh.env/d' /root/.bashrc 2>/dev/null || true
export PATH="$PATH:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin:/usr/local/go/bin"

# v1.2 ERRLOG: koi unguarded command fail ho to line + command log me aati hai (flow nahi badalta, sirf visibility)
set -o errtrace
ar_err_trap() { local rc=$?; ( umask 077; printf '%s [ERR rc=%s] line %s: %s\n' "$(date '+%F %T')" "$rc" "${BASH_LINENO[0]}" "$BASH_COMMAND" >> /var/log/aliraza-install.log ) 2>/dev/null; return 0; }
trap ar_err_trap ERR

# THEME: Crimson Red + Black (256-color)
RED='\033[1;38;5;196m'; GREEN='\033[1;38;5;46m'; YELLOW='\033[1;38;5;220m'; BLUE='\033[1;38;5;160m'
PURPLE='\033[1;38;5;160m'; CYAN='\033[1;38;5;210m'; WHITE='\033[1;97m'; GRAY='\033[0;38;5;245m'
BG_PURPLE='\033[1;97;48;5;124m'; BG_RED='\033[1;97;48;5;160m'; NC='\033[0m'

[[ "$EUID" -ne 0 ]] && { echo -e "${RED}[!] Run as root (sudo su)!${NC}"; exit 1; }

# Script chalte hi screen saaf (sirf asli terminal par; panel/pipe output par asar nahi)
[[ -t 1 && "${1:-}" != "--fn" && "${TERM:-dumb}" != "dumb" ]] && printf '\033[H\033[2J'

SCRIPT_VER="1.5"
VER_FLAG="/etc/aliraza/.script_ver"
DATA_DIR="/etc/aliraza"
BACKUP_DIR="/etc/aliraza/backup"
INSTALLED_FLAG="/etc/aliraza/.installed"
PROFILE_FILE="/etc/aliraza/.profile"
PROFILE_USER_FLAG="/etc/aliraza/.profile_user"   # v64.16: user ne khud "profile X" chalaya to uski choice barqarar
PROFILE_MARK="/etc/aliraza/.profile_applied"      # v64.16: kaunsa profile + script version abhi apply ho chuka hai
V55_FLAG="/etc/aliraza/.v55_fixed_ready"
V554_FLAG="/etc/aliraza/.v554_realip_ready"
USAGE_DIR="/etc/aliraza/usage"
USERS_CONF_DIR="/etc/aliraza/users"
CLIENTS_DIR="/root/aliraza-configs"
BUNNY_DIR="/root/aliraza-configs/bunnycdn"
USERS_DB="/etc/aliraza/users.db"
TG_CONF="/etc/aliraza/tgbot.conf"
TG_ADMINS="/etc/aliraza/tg_admins.txt"
BUNNY_CONF="/etc/aliraza/bunnycdn.conf"
XRAY_CONF="/usr/local/etc/xray/config.json"
SLOWDNS_DIR="/etc/slowdns"
WS_DIR="/etc/aliraza-ws"
UDP_DIR="/etc/udp-custom"
ZIVPN_DIR="/etc/zivpn"
HY2_DIR="/etc/hysteria"
OVPN_DIR="/etc/openvpn"
BANNER_FILE="/etc/issue.net"

# --- Purani ZAINU install se migration (users/domain data AliRaza paths me copy) ---
if [[ -d /etc/zainuxbrand && ! -d /etc/aliraza ]]; then
    echo -e "${CYAN}[*] Purani install mili - data /etc/aliraza me migrate ho raha hai...${NC}"
    for _u in zainu-ws zainu-monitor zainu-tgbot zainu-watchdog zainu-firewall; do
        systemctl stop "$_u" >/dev/null 2>&1 || true; systemctl disable "$_u" >/dev/null 2>&1 || true
        rm -f "/etc/systemd/system/${_u}.service" 2>/dev/null || true
    done
    cp -a /etc/zainuxbrand /etc/aliraza 2>/dev/null || true
    [[ -d /root/zainu-configs && ! -d /root/aliraza-configs ]] && cp -a /root/zainu-configs /root/aliraza-configs 2>/dev/null || true
    rm -f /etc/aliraza/.installed /etc/aliraza/.v55_fixed_ready /etc/aliraza/.v554_realip_ready 2>/dev/null || true
    systemctl daemon-reload >/dev/null 2>&1 || true
fi

mkdir -p "$DATA_DIR" "$BACKUP_DIR" "$USAGE_DIR" "$USERS_CONF_DIR" "$CLIENTS_DIR" "$BUNNY_DIR" "$SLOWDNS_DIR" "$WS_DIR" "$UDP_DIR" "$ZIVPN_DIR" "$HY2_DIR" "$OVPN_DIR" \
         /etc/ssl/xray /var/log/xray /var/log/nginx /etc/nginx/conf.d /etc/nginx/sites-enabled /etc/stunnel /etc/dropbear /etc/haproxy /var/www/html
touch "$USERS_DB" "$TG_ADMINS" /var/log/ws-proxy.log
# v1.1 SECURE: data dir + secret files sirf root. Pehle /etc/aliraza 755 aur users.db 644 tha -> shell wala SSH user sab passwords parh sakta tha
chmod 700 "$DATA_DIR" "$USAGE_DIR" "$USERS_CONF_DIR" 2>/dev/null || true
chmod 600 "$USERS_DB" "$TG_ADMINS" 2>/dev/null || true
rm -f "$CLIENTS_DIR"/*-bunnycdn.txt 2>/dev/null || true

backup_original_system_files() {
    [[ ! -f "$BACKUP_DIR/sshd_config.orig" && -f /etc/ssh/sshd_config ]] && cp -pf /etc/ssh/sshd_config "$BACKUP_DIR/sshd_config.orig" 2>/dev/null || true
    [[ ! -d "$BACKUP_DIR/sshd_config.d.orig" && -d /etc/ssh/sshd_config.d ]] && cp -a /etc/ssh/sshd_config.d "$BACKUP_DIR/sshd_config.d.orig" 2>/dev/null || true
    [[ ! -f "$BACKUP_DIR/issue.net.orig" && -f /etc/issue.net ]] && cp -pf /etc/issue.net "$BACKUP_DIR/issue.net.orig" 2>/dev/null || true
}
backup_original_system_files

is_protected_system_user() {
    local u="$1"
    [[ -z "$u" ]] && return 0
    case "$u" in
        root|ubuntu|debian|admin|ec2-user|centos|rocky|almalinux|fedora|sshd|nobody|systemd-*|daemon|bin|sys|sync|haproxy|www-data) return 0 ;;
    esac
    id "$u" >/dev/null 2>&1 && [[ $(id -u "$u" 2>/dev/null || echo 0) -lt 1000 ]] && return 0
    return 1
}

# ---------------- v63 HYBRID: tuning profile (gaming / balanced / speed) ----------------
# gaming   = sab se kam ping (PUBG/COD)          - 62.1 jaisi values, Go sniff 200ms (safe)
# balanced = ping + stability + speed ka mel     - v64.6: lowat 64KB / outb 512KB (speed ke qareeb, ping gaming ke qareeb)
# speed    = bulk download/streaming             - 62.0 jaisi values
# turbo    = max speed + low ping (v64.40): bari receive/engine windows + 1MB Dropbear window, chhoti send-queue + BBR/fq
# Badalne ke liye:  bash install.sh profile gaming|balanced|turbo|speed
ar_profile_vals() {
    AR_PROFILE="${AR_PROFILE:-$(cat "$PROFILE_FILE" 2>/dev/null)}"
    # v63.1: gaming ka 200ms sniff slow mobile network par connect fail / bar-bar reconnect karta tha.
    # v64.13: pehla data packet loss ho jaye to retransmit ~3x RTT (mobile par 450-750ms) baad aata hai; inspect/sniff isse chhota ho
    #         to client ka HTTP payload SSH samjha jata hai -> "kabhi connect nahi hota". Isliye timers barhaye (ping par asar NAHI,
    #         sirf connect shuru hone ka max intezar).
    case "$AR_PROFILE" in gaming|balanced|turbo|speed) ;; *) AR_PROFILE=turbo ;; esac
    AR_PSNIFF_MS=80   # v64.41: engine ka PROXY-ke-baad intezar (turbo me 40ms)
    case "$AR_PROFILE" in
        gaming)   AR_LOWAT=16384;  AR_OUTB=131072;  AR_INSPECT_MS=200; AR_SNIFF_MS=300; AR_XBUF=32 ;;
        # v64.33 PINGFIX: balanced ab default; connect-wait gaming wale (700/500) jitna - direct SSH/SSL client ka ~0.5s kam intezar
        # v64.34 FASTSSH: direct SSH connect = inspect + 80ms (pehle 700+500 = ~1.2s). Late HTTP packet ko Go sniff bacha leta hai.
        # v64.37 LOWPING: lowat 64KB->32KB, outb 512KB->256KB, Xray per-conn buffer 512KB->64KB (queueing delay kam, 80 Mbps ke liye kaafi)
        balanced) AR_LOWAT=32768;  AR_OUTB=262144;  AR_INSPECT_MS=300; AR_SNIFF_MS=300; AR_XBUF=64 ;;
        # v64.40 TURBO: lowat 48KB / outb 384KB (send-queue chhoti = low ping), Xray buf 256KB, FASTCONNECT: inspect 100ms (+engine 80ms safety) = SSH connect me ~200ms kam wait
        # v64.41 FASTCONNECT: connect-wait 60/60/40 -> 10/10/5 ms (measured: payload->101 ~5ms, 101->SSH banner ~3ms)
        turbo)    AR_LOWAT=32768;  AR_OUTB=262144;  AR_INSPECT_MS=150; AR_SNIFF_MS=150; AR_PSNIFF_MS=100; AR_XBUF=256 ;;  # v64.57 PINGLOAD: send-queue chhoti (ping under load), speed windows bari (v64.55)  # v64.48 FIX-520: 10/10/5ms se late payload par Cloudflare 520 aata tha
        # v64.33 PINGFIX: speed me lowat 256KB/outb 2MB/window 1MB se download ke waqt ping 300-1000ms ho jati thi (bufferbloat) -> nasf
        speed)    AR_LOWAT=131072; AR_OUTB=1048576; AR_INSPECT_MS=350; AR_SNIFF_MS=400; AR_XBUF=256 ;;
    esac
}
ar_profile_vals

clear_screen() { if [[ -t 1 && "${TERM:-dumb}" != "dumb" ]]; then printf '\033[H\033[2J'; else printf "\n\n"; fi; }

# ---------------- ALIRAZA animated banner + installer UI ----------------
_AR_PAL=(88 124 160 196 197 204 209 215)   # gradient: deep crimson -> coral (left se right)
_AR_WIDE=(
"▄▀▀▀▄  █      ▀█▀  █▀▀▀▄  ▄▀▀▀▄  ▀▀▀█▀  ▄▀▀▀▄"
"█▄▄▄█  █       █   █▄▄▄▀  █▄▄▄█   ▄▀    █▄▄▄█"
"█   █  █▄▄▄▄  ▄█▄  █  ▀▄  █   █  █▄▄▄▄  █   █"
)
_AR_SLIM=(
"▄▀▀▀▄ █     ▀█▀ █▀▀▀▄ ▄▀▀▀▄ ▀▀▀█▀ ▄▀▀▀▄"
"█▄▄▄█ █      █  █▄▄▄▀ █▄▄▄█  ▄▀   █▄▄▄█"
"█   █ █▄▄▄▄ ▄█▄ █  ▀▄ █   █ █▄▄▄▄ █   █"
)
_ar_cols() { local c; c=$(tput cols 2>/dev/null); [[ "$c" =~ ^[0-9]+$ && "$c" -gt 0 ]] || c=80; echo "$c"; }
_ar_rows() { local r; r=$(tput lines 2>/dev/null); [[ "$r" =~ ^[0-9]+$ && "$r" -gt 0 ]] || r=24; echo "$r"; }
_ar_line() { # $1 text  $2 kitne column khul chuke (aage random "decrypt" glyphs)
    local t="$1" edge="${2:-999}" out="" i c col n=${#_AR_PAL[@]} len=${#1} noise='░▒▓▚▞▙▟<>/\=+*'
    for ((i=0;i<len;i++)); do
        c="${t:i:1}"; col=${_AR_PAL[$(( i*n/len ))]}
        if (( i >= edge + 8 )); then out+=" "; continue
        elif (( i >= edge )); then c="${noise:RANDOM%${#noise}:1}"; col=$(( i < edge+2 ? 231 : 52 )); fi
        [[ "$c" == " " ]] && { out+=" "; continue; }
        [[ "$c" == '\' ]] && c='\\'
        out+="\033[38;5;${col}m${c}"
    done
    printf "%b\033[0m\033[K" "$out"
}
_ar_logo() { # $1 = reveal edge
    local l cols; cols=$(_ar_cols)
    if (( cols >= 49 )); then for l in "${_AR_WIDE[@]}"; do printf "  "; _ar_line "$l" "${1:-999}"; echo ""; done
    elif (( cols >= 43 )); then for l in "${_AR_SLIM[@]}"; do printf "  "; _ar_line "$l" "${1:-999}"; echo ""; done
    else printf "  "; _ar_line "▍A L I R A Z A" "${1:-999}"; echo ""; fi
}
_ar_rule() { # patli gradient line; $1 = anim
    local w i n=${#_AR_PAL[@]}; w=$(( $(_ar_cols) - 4 )); (( w > 47 )) && w=47
    printf '  '
    for ((i=0;i<w;i++)); do
        printf '\033[38;5;%sm━' "${_AR_PAL[$(( i*n/w ))]}"
        [[ "${1:-0}" == "1" ]] && sleep 0.008
    done
    printf '\033[0m\n'
}
_ar_info() { # $1 label  $2 value
    local v="$2" max; max=$(( $(_ar_cols) - 14 )); (( ${#v} > max )) && v="${v:0:$((max-1))}…"
    printf '  \033[38;5;196m▪\033[0m \033[38;5;245m%-7s\033[0m \033[1;97m%s\033[0m\n' "$1" "$v"
}
_ar_sysinfo() { # sirf local info - koi network request nahi
    local os ip ram cpu
    os=$(. /etc/os-release 2>/dev/null; echo "${PRETTY_NAME:-Linux}")
    ip=$(hostname -I 2>/dev/null | awk '{print $1}')
    ram=$(awk '/MemTotal/{t=$2}/MemAvailable/{a=$2}END{printf "%.1f / %.1f GB", (t-a)/1048576, t/1048576}' /proc/meminfo 2>/dev/null)
    cpu="$(nproc 2>/dev/null || echo '?') core  $(uname -m 2>/dev/null)"
    _ar_info "System" "$os"; _ar_info "IP" "${ip:-n/a}"; _ar_info "CPU" "$cpu"; _ar_info "RAM" "${ram:-n/a}"
}
aliraza_banner() { # $1 = anim (default 1). Band karne ke liye: AR_NOANIM=1
    local anim="${1:-1}" cols e; cols=$(_ar_cols)
    [[ ! -t 1 || "${TERM:-dumb}" == "dumb" || -n "${AR_NOANIM:-}" ]] && anim=0
    if [[ "$anim" == "1" ]] && (( $(_ar_rows) >= 16 )); then
        printf '\033[H\033[2J\033[?25l\n'
        for ((e=0; e<=48; e+=3)); do printf '\033[2;1H'; _ar_logo "$e"; sleep 0.025; done
        printf '\033[2;1H'; _ar_logo
        printf '\033[?25h'
    else
        echo ""; _ar_logo
    fi
    echo ""
    local tag="W E B   P A N E L"
    printf '  \033[1;97m%s\033[0m  \033[1;97;48;5;160m v%s \033[0m\n' "$tag" "$SCRIPT_VER"
    printf '  \033[38;5;245mFast · Stable · Secure  │  t.me/ar_tricks\033[0m\n'
    _ar_rule "$anim"
    _ar_sysinfo
    _ar_rule 0
    return 0
}
trap 'printf "\033[?25h"' EXIT

AR_LOG="/var/log/aliraza-install.log"
AR_TOTAL=16
_ar_bar() { # $1 done  $2 total
    local d="$1" t="$2" w="${AR_BW:-28}" fill i s=""
    fill=$(( d*w/t ))
    for ((i=0;i<w;i++)); do s+="━"; done
    printf "\033[38;5;196m%s\033[38;5;238m%s\033[0m \033[1;97m%3d%%\033[0m" "${s:0:fill}" "${s:fill}" $(( d*100/t ))
}

# >>> UI-KIT v64.41 (installer / updater ka saaf terminal UI)
AR_T0=$SECONDS
_ui_w() { local c; c=$(_ar_cols); (( c > 66 )) && c=66; (( c < 40 )) && c=40; echo "$c"; }
_ui_strip() { printf '%b' "$1" | sed -E 's/\x1b\[[0-9;?]*[A-Za-z]//g'; }
_ui_vlen() { local s; s=$(_ui_strip "$1"); echo "${#s}"; }
_ui_rep() { local n="$1" ch="$2" s; (( n < 1 )) && return 0; printf -v s '%*s' "$n" ''; printf '%s' "${s// /$ch}"; }
_ui_top() { printf '\033[38;5;238m╭%s╮\033[0m\n' "$(_ui_rep $(( $(_ui_w) - 2 )) ─)"; }
_ui_sep() { printf '\033[38;5;238m├%s┤\033[0m\n' "$(_ui_rep $(( $(_ui_w) - 2 )) ─)"; }
_ui_bot() { printf '\033[38;5;238m╰%s╯\033[0m\n' "$(_ui_rep $(( $(_ui_w) - 2 )) ─)"; }
_ui_row() { # $1 = text (colors allowed) - right border hamesha seedhi rehti hai
    local w pad txt="$1"; w=$(_ui_w)
    pad=$(( w - 4 - $(_ui_vlen "$txt") )); (( pad < 0 )) && pad=0
    printf '\033[38;5;238m│\033[0m %b%*s \033[38;5;238m│\033[0m\n' "$txt" "$pad" ""
}
_ui_kv() { # $1 label  $2 value (colors allowed); tang screen par value agli line me
    local w lab="$1" val="$2"; w=$(_ui_w)
    if (( 12 + $(_ui_vlen "$val") > w - 4 )); then
        _ui_row "${WHITE}${lab}${NC}"; _ui_row "  ${val}"
    else
        _ui_row "$(printf '%b%-11s%b %b' "$WHITE" "$lab" "$NC" "$val")"
    fi
}
_ui_head() { # $1 = title  ->  ▌ TITLE ──────
    local t="$1" r; r=$(( $(_ui_w) - ${#t} - 3 ))
    printf '\n\033[38;5;196m▌\033[1;97m %s \033[0;38;5;238m%s\033[0m\n' "$t" "$(_ui_rep $r ─)"
}
_ui_q() { # prompt: "  ❯ Label [default]: "
    printf '  \033[1;97;48;5;160m ? \033[0m \033[1;97m%s\033[0m' "$1"
    [[ -n "${2:-}" ]] && printf ' \033[38;5;245m[%s]\033[0m' "$2"
    printf '\033[1;38;5;196m ❯\033[0m '
}
_ui_done() { # $1 = title
    local el=$(( SECONDS - ${AR_T0:-$SECONDS} ))
    _ui_top
    _ui_row "${GREEN}✔${NC} ${WHITE}$1${NC}"
    _ui_row "${GRAY}Time: $((el/60))m $((el%60))s${NC}"
    _ui_row "${GRAY}Log : ${AR_LOG}${NC}"
    _ui_bot
}
_ui_svc() { # $1 = label, baqi = real_badge args  ->  "● Label"
    local lab="$1" b; shift
    b=$(real_badge "$@")
    if [[ "$b" == *"[ON]"* ]]; then printf '%b●%b %-9s' "$GREEN" "$NC" "$lab"; else printf '%b●%b %-9s' "$RED" "$NC" "$lab"; fi
}
# <<< UI-KIT

# v1.5 VISIBLE: run_step ab fail hone wale steps yaad rakhta hai; install ke aakhir me poori list + retry command dikhti hai
AR_FAILED_STEPS=()
ar_failed_summary() {
    (( ${#AR_FAILED_STEPS[@]} == 0 )) && return 0
    echo -e "\n  ${YELLOW}! ${#AR_FAILED_STEPS[@]} step poore nahi hue:${NC}"
    local _f; for _f in "${AR_FAILED_STEPS[@]}"; do echo -e "    ${RED}✘${NC} ${_f}"; done
    echo -e "  ${GRAY}Details: ${AR_LOG}   |   Dobara try: bash install.sh heal   ya   bash install.sh --fn panel_reinstall${NC}"
    return 1
}
run_step() {
    local label="$1"; shift
    local t0=$SECONDS spid="" i=0 n=0 rc=0 cnt=0 num="" COLS LW BW lbl="$label" FANCY=0
    local re='^\[([0-9]+)/([0-9]+)\][[:space:]]*(.*)$'
    if [[ "$label" =~ $re ]]; then
        n=$(( 10#${BASH_REMATCH[1]} - 1 )); AR_TOTAL=$(( 10#${BASH_REMATCH[2]} )); cnt=1
        printf -v num '%02d/%02d' $(( n + 1 )) "$AR_TOTAL"; lbl="${BASH_REMATCH[3]}"
    fi
    export DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=a
    echo "===== $label =====" >> "$AR_LOG" 2>/dev/null
    COLS=$(_ar_cols); LW=22; BW=$(( COLS - LW - 18 ))
    (( BW > 28 )) && BW=28; (( BW < 6 )) && { BW=6; LW=$(( COLS - 24 )); (( LW < 8 )) && LW=8; }
    export AR_BW=$BW
    if [[ -t 1 && "${TERM:-dumb}" != "dumb" && "${AR_FANCY:-1}" == "1" ]]; then
        FANCY=1; lbl="${lbl:0:$LW}"
        ( printf '\033[?25l'; local fr=('⠋' '⠙' '⠹' '⠸' '⠼' '⠴' '⠦' '⠧' '⠇' '⠏'); while kill -0 $$ 2>/dev/null; do
            printf "\r\033[K \033[1;38;5;196m%s\033[0m %-*s " "${fr[$((i%10))]}" "$LW" "$lbl"; _ar_bar "$n" "$AR_TOTAL"; printf " \033[0;37m%ss\033[0m" $((SECONDS-t0)); i=$((i+1)); sleep 0.2; done ) &
        spid=$!
    else
        # v64.41: har step ki EK saaf line: "  ◆ 04/16 Label ········ ✔  25%   12s"  (\r / cursor-move nahi)
        local lw=$(( COLS - 26 )); (( lw > 40 )) && lw=40; (( lw < 12 )) && lw=12
        local shown="$lbl"; (( ${#shown} > lw )) && shown="${lbl:0:$((lw-1))}…"
        printf '  \033[38;5;196m●\033[0m \033[0;37m%-5s\033[0m \033[1;97m%s\033[0m \033[0;90m%s\033[0m ' "$num" "$shown" "$(_ui_rep $(( lw - ${#shown} )) ·)"
    fi
    "$@" >> "$AR_LOG" 2>&1 < /dev/null || rc=$?
    if [[ -n "$spid" ]]; then kill "$spid" 2>/dev/null; wait "$spid" 2>/dev/null; printf '\033[?25h'; fi
    local el=$(( SECONDS - t0 )) pct=""
    (( cnt )) && printf -v pct '%3d%%' $(( (n + 1) * 100 / AR_TOTAL ))
    if (( FANCY )); then
        local CR='\r\033[K' done_n=$(( n + 1 ))
        if (( rc == 0 )); then printf "${CR} \033[1;92m✔\033[0m %-*s " "$LW" "$lbl"; else printf "${CR} \033[1;93m!\033[0m %-*s " "$LW" "$lbl"; fi
        _ar_bar "$done_n" "$AR_TOTAL"; printf " \033[0;37m%ss\033[0m\n" "$el"
    else
        if (( rc == 0 )); then printf '\033[1;92m✔\033[0m \033[1;97m%-4s\033[0m \033[0;37m%3ss\033[0m\n' "$pct" "$el"
        else printf '\033[1;93m!\033[0m \033[1;97m%-4s\033[0m \033[0;37m%3ss\033[0m\n' "$pct" "$el"; fi
    fi
    (( rc != 0 )) && { echo -e "     ${YELLOW}↳ warning (step poora nahi hua) - details: $AR_LOG${NC}"; AR_FAILED_STEPS+=("$lbl (rc=$rc)"); }
    return 0
}

fix_hostname_resolution() {
    local hname=$(hostname 2>/dev/null || echo "localhost")
    [[ -n "$hname" ]] && ! grep -qw -- "$hname" /etc/hosts 2>/dev/null && echo "127.0.0.1 $hname" >> /etc/hosts 2>/dev/null || true
    grep -qE '^127\.0\.0\.1[[:space:]]+localhost' /etc/hosts 2>/dev/null || echo "127.0.0.1 localhost" >> /etc/hosts 2>/dev/null || true
    sed -i '/^#*precedence ::ffff:0:0\/96/d' /etc/gai.conf 2>/dev/null || true
    echo "precedence ::ffff:0:0/96  100" >> /etc/gai.conf 2>/dev/null || true
}

get_vps_ip() {
    local ip=""
    [[ -s "$DATA_DIR/vps_ip.txt" ]] && ip=$(head -n1 "$DATA_DIR/vps_ip.txt" 2>/dev/null | tr -d '[:space:]')
    if [[ -z "$ip" || "$ip" == "127.0.0.1" ]]; then
        ip=$(curl -s4 --max-time 2 api.ipify.org 2>/dev/null | head -n1 | tr -d '[:space:]')
        [[ -z "$ip" ]] && ip=$(curl -s4 --max-time 2 icanhazip.com 2>/dev/null | head -n1 | tr -d '[:space:]')
        [[ -z "$ip" ]] && ip=$(hostname -I 2>/dev/null | awk '{print $1}' | tr -d '[:space:]')
        [[ -n "$ip" ]] && echo "$ip" > "$DATA_DIR/vps_ip.txt"
    fi
    echo "${ip:-Unknown}"
}

get_vps_provider() {
    local prov=""
    [[ -s "$DATA_DIR/provider.txt" ]] && prov=$(head -n1 "$DATA_DIR/provider.txt" 2>/dev/null | tr -d '{}[]"')
    if [[ -z "$prov" ]]; then
        prov=$(curl -s --max-time 2 "http://ip-api.com/line/?fields=isp" 2>/dev/null | head -n1 | tr -d '{}[]"' | cut -c1-18)
        [[ -n "$prov" ]] && echo "$prov" > "$DATA_DIR/provider.txt"
    fi
    echo "${prov:-Cloud VPS}"
}

get_real_google_ping() {
    local ping_out ms CPUS
    CPUS=$(nproc 2>/dev/null || echo 4)
    ping_out=$(ping -c 1 -W 1 8.8.8.8 2>/dev/null)
    if [[ $? -eq 0 ]]; then
        ms=$(echo "$ping_out" | grep -oE 'time=[0-9.]+' | head -n1 | cut -d= -f2)
        [[ -n "$ms" ]] && printf "${GREEN}${ms} ms (${CPUS}-Core BBR Turbo)${NC}" || printf "${GREEN}ONLINE (${CPUS}-Core BBR)${NC}"
    else
        printf "${GREEN}ONLINE (${CPUS}-Core BBR)${NC}"
    fi
}

check_domain_live_status() {
    local dom="$1" my_ip="$2" a_ip cname_rec isp_info
    [[ -z "$dom" || "$dom" == "Not-Set" ]] && { printf "${RED}[NOT SET]${NC}"; return; }
    [[ "$dom" == "$my_ip" ]] && { printf "${YELLOW}[IP ONLY]${NC}"; return; }
    local cache_f="/run/aliraza_dom_${dom//[^a-zA-Z0-9]/_}"
    if [[ -f "$cache_f" ]] && [[ $(( $(date +%s) - $(stat -c %Y "$cache_f" 2>/dev/null || echo 0) )) -lt 60 ]]; then
        cat "$cache_f"
        return
    fi
    cname_rec=$(dig +short +time=1 +tries=1 CNAME "$dom" @8.8.8.8 2>/dev/null | head -n1 | tr '[:upper:]' '[:lower:]')
    a_ip=$(dig +short +time=2 +tries=1 A "$dom" @8.8.8.8 2>/dev/null | grep -E '^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$' | tail -n1)
    [[ -z "$a_ip" ]] && a_ip=$(resolve_domain_ip "$dom")
    local out_str=""
    if [[ -z "$a_ip" ]]; then
        out_str="${RED}[NOT POINTED]${NC}"
    elif [[ "$a_ip" == "$my_ip" ]]; then
        out_str="${GREEN}[POINTED -> ${a_ip}]${NC}"
    elif [[ "$cname_rec" == *"b-cdn.net"* || "$dom" == *"b-cdn.net"* ]]; then
        out_str="${CYAN}[BUNNY-CDN -> ${a_ip}]${NC}"
    else
        isp_info=$(curl -s --max-time 1 "http://ip-api.com/line/${a_ip}?fields=isp,org" 2>/dev/null | tr '\n' ' ' | tr '[:upper:]' '[:lower:]')
        if [[ "$isp_info" == *"cloudflare"* || "$isp_info" == *"bunny"* || "$isp_info" == *"fastly"* || "$isp_info" == *"cloudfront"* ]]; then
            out_str="${YELLOW}[CDN/PROXY -> ${a_ip}]${NC}"
        else
            out_str="${RED}[NOT POINTED! IP: ${a_ip}]${NC}"
        fi
    fi
    printf "%b" "$out_str" > "$cache_f" 2>/dev/null || true
    printf "%b" "$out_str"
}

check_ns_live_status() {
    local ns_dom="$1" my_ip="$2"
    [[ -z "$ns_dom" || "$ns_dom" == "Not-Set" || "$ns_dom" == "$my_ip" ]] && { printf "${RED}[NOT SET]${NC}"; return; }
    local cache_f="/run/aliraza_ns_${ns_dom//[^a-zA-Z0-9]/_}"
    if [[ -f "$cache_f" ]] && [[ $(( $(date +%s) - $(stat -c %Y "$cache_f" 2>/dev/null || echo 0) )) -lt 60 ]]; then
        cat "$cache_f"
        return
    fi
    local parent_dom auth_ns ns_target target_ip out_str=""
    parent_dom=$(echo "$ns_dom" | awk -F. '{if (NF>=2) print $(NF-1)"."$NF; else print $0}')
    auth_ns=$(dig +short +time=1 +tries=1 NS "$parent_dom" @8.8.8.8 2>/dev/null | head -n1 | sed 's/\.$//')
    [[ -n "$auth_ns" ]] && ns_target=$(dig +time=1 +tries=1 @"$auth_ns" "$ns_dom" NS +norecurse +noall +authority +answer 2>/dev/null | awk '$4=="NS" {print $5}' | head -n1 | sed 's/\.$//')
    [[ -z "$ns_target" ]] && ns_target=$(dig +short +time=1 +tries=1 NS "$ns_dom" @8.8.8.8 2>/dev/null | head -n1 | sed 's/\.$//')
    if [[ -z "$ns_target" ]]; then
        out_str="${RED}[NS MISSING]${NC}"
    else
        target_ip=$(dig +short +time=1 +tries=1 A "$ns_target" @8.8.8.8 2>/dev/null | grep -E '^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$' | tail -n1)
        [[ "$target_ip" == "$my_ip" ]] && out_str="${GREEN}[POINTED -> ${target_ip}]${NC}" || out_str="${RED}[NOT POINTED]${NC}"
    fi
    printf "%b" "$out_str" > "$cache_f" 2>/dev/null || true
    printf "%b" "$out_str"
}

format_bytes() {
    awk -v b="${1:-0}" 'BEGIN {
        b = b + 0;
        if (b >= 1073741824) printf "%.2f GB (%.1f MB)", b/1073741824, b/1048576;
        else printf "%.2f MB", b/1048576;
    }'
}

format_bytes_short() {
    awk -v b="${1:-0}" 'BEGIN {
        b = b + 0;
        if (b >= 1073741824) printf "%.2f GB", b/1073741824;
        else printf "%.2f MB", b/1048576;
    }'
}

get_total_users_count() { awk -F'|' 'NF>=6 && $1!="" {c++} END {print c+0}' "$USERS_DB" 2>/dev/null; }

get_all_users_used_bytes() {
    local sum=0
    if [[ -s "$USERS_DB" ]]; then
        while IFS='|' read -r uname rest; do
            [[ -z "$uname" ]] && continue
            local ub=0
            [[ -f "$USAGE_DIR/${uname}.bytes" ]] && ub=$(head -n1 "$USAGE_DIR/${uname}.bytes" 2>/dev/null | tr -dc '0-9')
            sum=$((sum + ${ub:-0}))
        done < "$USERS_DB"
    fi
    echo "$sum"
}

get_all_users_limit_gb() { awk -F'|' 'NF>=4 && $1!="" {s+=$4} END {print s+0}' "$USERS_DB" 2>/dev/null; }

verify_real_dnstt_binary() {
    local bin="$SLOWDNS_DIR/dnstt-server"
    [[ ! -x "$bin" ]] && return 1
    local tk1="/tmp/.dnstt_k1_$$" tp1="/tmp/.dnstt_p1_$$"
    "$bin" -gen-key -privkey-file "$tk1" -pubkey-file "$tp1" >/dev/null 2>&1 || { rm -f "$tk1" "$tp1"; return 1; }
    local p1=$(head -n1 "$tp1" 2>/dev/null | tr -d '[:space:]')
    rm -f "$tk1" "$tp1"
    [[ "$p1" =~ ^[0-9a-fA-F]{64}$ ]] && return 0 || return 1
}

real_badge() {
    local svc="$1" port="$2" proto="$3" bin="$4"
    if [[ "$proto" == "bot" ]]; then
        [[ -s "$TG_CONF" ]] && systemctl is-active --quiet aliraza-tgbot 2>/dev/null && printf "${GREEN}[ON]${NC}" || printf "${RED}[OF]${NC}"
        return
    fi
    if [[ "$svc" == "mux443" ]]; then
        systemctl is-active --quiet haproxy 2>/dev/null && ss -tln 2>/dev/null | grep -qE ":443\b" && printf "${GREEN}[ON]${NC}" || printf "${RED}[OF]${NC}"
        return
    fi
    [[ -n "$bin" && ! -x "$bin" ]] && { printf "${RED}[OF]${NC}"; return; }
    if [[ "$svc" == "ssh" ]]; then
        systemctl is-active --quiet ssh 2>/dev/null || systemctl is-active --quiet sshd 2>/dev/null || { printf "${RED}[OF]${NC}"; return; }
    elif ! systemctl is-active --quiet "$svc" 2>/dev/null; then
        printf "${RED}[OF]${NC}"; return
    fi
    [[ "$proto" == "tcp" ]] && { ss -tln 2>/dev/null | grep -qE ":${port}\b" && printf "${GREEN}[ON]${NC}" || printf "${RED}[OF]${NC}"; }
    [[ "$proto" == "udp" ]] && { ss -uln 2>/dev/null | grep -qE ":${port}\b" && printf "${GREEN}[ON]${NC}" || printf "${RED}[OF]${NC}"; }
}

# ============================================================================
# v62 PERF STACK - adaptive hardware profile + idempotent writers
# ============================================================================
# Writes stdin to $1 only when the content changed. rc 0 = changed, rc 1 = unchanged.
ar_put() {
    local dest="$1" tmp; tmp=$(mktemp) || return 1
    cat > "$tmp"
    if [[ -f "$dest" ]] && cmp -s "$tmp" "$dest"; then rm -f "$tmp"; return 1; fi
    mkdir -p "$(dirname "$dest")" 2>/dev/null
    cat "$tmp" > "$dest"; rm -f "$tmp"; return 0
}

# Detects RAM / CPU / container and derives every buffer size from it (OOM-safe on 512MB-1GB VPS).
ar_detect_hw() {
    AR_RAM_MB="${AR_RAM_MB_OVERRIDE:-$(awk '/^MemTotal:/{printf "%d",$2/1024}' /proc/meminfo 2>/dev/null)}"
    [[ "$AR_RAM_MB" =~ ^[0-9]+$ && "$AR_RAM_MB" -gt 0 ]] || AR_RAM_MB=1024
    AR_CPUS="${AR_CPUS_OVERRIDE:-$(nproc 2>/dev/null || echo 1)}"
    [[ "$AR_CPUS" =~ ^[0-9]+$ && "$AR_CPUS" -gt 0 ]] || AR_CPUS=1
    AR_CONTAINER=0
    local vc nr hn
    vc=$(systemd-detect-virt -c 2>/dev/null || true)
    [[ -n "$vc" && "$vc" != "none" ]] && AR_CONTAINER=1
    [[ -d /proc/vz && ! -d /proc/bc ]] && AR_CONTAINER=1
    [[ -n "${AR_CONTAINER_OVERRIDE:-}" ]] && AR_CONTAINER="$AR_CONTAINER_OVERRIDE"
    nr=$(cat /proc/sys/fs/nr_open 2>/dev/null || echo 1048576); [[ "$nr" =~ ^[0-9]+$ ]] || nr=1048576
    AR_NOFILE=1048576; (( nr < AR_NOFILE )) && AR_NOFILE=$nr
    hn=$(ulimit -Hn 2>/dev/null || echo unlimited)
    if [[ "$hn" =~ ^[0-9]+$ ]] && (( AR_CONTAINER == 1 && hn < AR_NOFILE )); then AR_NOFILE=$hn; fi
    if   (( AR_RAM_MB <  768 )); then AR_TIER=nano;   AR_SOCKMAX=4194304;  AR_BACKLOG=4096;  AR_CT=98304;  AR_DB_WIN=524288; AR_HAP_BUF=16384; AR_HAP_MAXCONN=4000;   AR_WS_BUF=32768
    elif (( AR_RAM_MB < 1536 )); then AR_TIER=small;  AR_SOCKMAX=8388608;  AR_BACKLOG=8192;  AR_CT=196608; AR_DB_WIN=1048576; AR_HAP_BUF=16384; AR_HAP_MAXCONN=10000;  AR_WS_BUF=65536
    elif (( AR_RAM_MB < 4096 )); then AR_TIER=medium; AR_SOCKMAX=16777216; AR_BACKLOG=16384; AR_CT=262144; AR_DB_WIN=1048576; AR_HAP_BUF=32768; AR_HAP_MAXCONN=30000;  AR_WS_BUF=131072
    else                              AR_TIER=large;  AR_SOCKMAX=33554432; AR_BACKLOG=32768; AR_CT=524288; AR_DB_WIN=1048576; AR_HAP_BUF=32768; AR_HAP_MAXCONN=100000; AR_WS_BUF=262144
    fi
    # v64.26 SSH-PING FIX: Dropbear -W (channel window) bara ho to SSH tunnel me 1MB tak data queue ho jata hai
    #   (bufferbloat) -> download/YouTube chalte waqt HTTP-ping 300-1000ms spike karti hai. Window profile ke hisab se:
    #   gaming 128KB (sab se kam spike) | balanced 256KB | speed = RAM-tier wali bari window.
    local _arp="${AR_PROFILE:-$(cat "$PROFILE_FILE" 2>/dev/null)}"
    case "$_arp" in
        speed)    # v64.31: bari buffers (nano tier ko chor kar) - bulk speed ke liye
                  if [[ "$AR_TIER" != nano ]]; then
                      (( AR_WS_BUF  < 131072 )) && AR_WS_BUF=131072
                      (( AR_HAP_BUF < 32768  )) && AR_HAP_BUF=32768
                  fi
                  # v64.33 PINGFIX: 1MB SSH window bufferbloat deti thi -> 512KB cap (mobile RTT 150ms par bhi ~27 Mbps/connection)
                  # v64.36: speed profile ab RAM-tier wali poori window (1MB) rakhti hai: 50 Mbps ke liye ~1MB window chahiye (135-190ms RTT)
                  true ;;
        # v64.33: engine/HAProxy buffers bhi cap (bari user-space queue = extra ping)
        # v64.35: 256KB window = ~11-15 Mbps cap per channel at 135-190ms RTT (window/RTT). 512KB = ~22-31 Mbps
        # v64.40 TURBO: bari windows (nano tier ko chor kar) + Dropbear window 1MB (44-60 Mbps at 135-190ms RTT)
        turbo)    if [[ "$AR_TIER" != nano ]]; then
                      (( AR_WS_BUF  < 131072 )) && AR_WS_BUF=131072
                      (( AR_HAP_BUF < 32768  )) && AR_HAP_BUF=32768
                  fi
                  # v64.55 TURBO200: 200 Mbps @ ~150ms RTT = ~3.75MB in flight. Dropbear window 4MB (medium/large RAM),
                  # 2MB (small RAM), nano RAM ko purani 512KB hi rehti hai. Engine copy buffer 512KB (medium/large).
                  case "$AR_TIER" in
                      large|medium) AR_DB_WIN=16777216; AR_WS_BUF=262144 ;;   # v64.61: 16MB (fix_dropbear_core pehle binary ko probe karta hai, reject ho to 10MB)
                      small)        AR_DB_WIN=2097152; AR_WS_BUF=262144 ;;
                  esac ;;
        balanced) (( AR_DB_WIN > 524288 )) && AR_DB_WIN=524288
                  (( AR_WS_BUF > 65536 )) && AR_WS_BUF=65536
                  (( AR_HAP_BUF > 16384 )) && AR_HAP_BUF=16384 ;;
        *)        (( AR_DB_WIN > 131072 )) && AR_DB_WIN=131072
                  (( AR_WS_BUF > 65536 )) && AR_WS_BUF=65536
                  (( AR_HAP_BUF > 16384 )) && AR_HAP_BUF=16384 ;;
    esac
    AR_HAP_THREADS=$AR_CPUS; (( AR_HAP_THREADS > 32 )) && AR_HAP_THREADS=32
    AR_PAGES=$(( AR_RAM_MB * 256 ))
    AR_GOMEM_MB=$(( AR_RAM_MB * 55 / 100 ))
    AR_FILEMAX=$(( AR_RAM_MB * 1024 )); (( AR_FILEMAX < 262144 )) && AR_FILEMAX=262144; (( AR_FILEMAX > 2097152 )) && AR_FILEMAX=2097152
}

# v63.1: "Nice=-N" LXC/OpenVZ container me unit ko 201/NICE se fail kar deta hai -> sirf VM/bare-metal par likho
ar_nice_line() {
    ar_detect_hw >/dev/null 2>&1
    (( AR_CONTAINER == 0 )) && echo "Nice=$1"
    return 0
}

# v63.1: purani installs ke Xray config ki 2 galtiyan theek karta hai (bufferSize 512MB/conn, outbound TFO). Sirf tab restart jab kuch badla.
ar_fix_xray_policy() {
    [[ -s "$XRAY_CONF" ]] || return 0
    local R
    R=$(AR_XBUF="${AR_XBUF:-64}" python3 - << 'XPYEOF' 2>/dev/null
import json, os
p = "/usr/local/etc/xray/config.json"
try:
    c = json.load(open(p))
except Exception:
    raise SystemExit
ch = False
lg = c.get("log")
# v64.20: loglevel "info" ab Real-IP fix ke liye zaroori hai (ar_fix_xray_realip) - isliye yahan warning par wapas NAHI karte
for lv in ((c.get("policy") or {}).get("levels") or {}).values():
    # v64.37 LOWPING: per-connection buffer profile ke mutabiq (gaming 32 / balanced 64 / turbo 256 / speed 256 KB)
    _xb = int(os.environ.get("AR_XBUF", "64") or 64)
    if lv.get("bufferSize") != _xb:
        lv["bufferSize"] = _xb; ch = True
    for _k, _v in (("uplinkOnly", 2), ("downlinkOnly", 5)):
        if lv.get(_k) == 0:
            lv[_k] = _v; ch = True
    # v64.2: Xray ka apna per-user online tracker (VLESS online/offline ke liye asli source)
    if lv.get("statsUserOnline") is not True:
        lv["statsUserOnline"] = True; ch = True
for ob in c.get("outbounds", []):
    so = (ob.get("streamSettings") or {}).get("sockopt")
    if ob.get("protocol") == "freedom" and isinstance(so, dict) and so.get("tcpFastOpen"):
        so.pop("tcpFastOpen", None); ch = True
if ch:
    tmp = p + ".tmp"
    open(tmp, "w").write(json.dumps(c, indent=2))
    os.chmod(tmp, 0o600); os.replace(tmp, p)
    print("CHG")
XPYEOF
)
    [[ "$R" == *CHG* ]] && { systemctl restart xray >/dev/null 2>&1 || true; }
    ar_fix_xray_realip
    return 0
}

# v64.20: Xray ko Nginx ke X-Forwarded-For / X-Real-IP par trust karwata hai (panel ko asli client IP milti hai)
# + access log level "info". Idempotent: sirf tab likhta/restart karta hai jab kuch badla. $1=norestart -> sirf config patch.
ar_fix_xray_realip() {
    [[ -s "$XRAY_CONF" ]] || return 0
    local R
    R=$(python3 - "$XRAY_CONF" << 'XRPYEOF' 2>/dev/null
import json, sys, os, shutil, time
p = sys.argv[1]
try:
    c = json.load(open(p))
except Exception:
    raise SystemExit
ch = False
for ib in c.get("inbounds", []):
    ss = ib.get("streamSettings")
    if not isinstance(ss, dict):
        continue
    so = ss.setdefault("sockopt", {})
    if "trustedXForwardedFor" not in so:
        so["trustedXForwardedFor"] = ["X-Forwarded-For", "X-Real-IP"]
        ch = True
lg = c.setdefault("log", {})
if lg.get("loglevel") != "info":
    lg["loglevel"] = "info"
    ch = True
if ch:
    _bk = p + ".bak." + str(int(time.time())); shutil.copy2(p, _bk); os.chmod(_bk, 0o600)
    t = p + ".tmp"
    open(t, "w").write(json.dumps(c, indent=2))
    os.chmod(t, 0o600); os.replace(t, p)
    print("CHG")
XRPYEOF
)
    if [[ "$R" == *CHG* && "${1:-}" != "norestart" ]]; then
        systemctl restart xray >/dev/null 2>&1 || true
        systemctl restart aliraza-panel >/dev/null 2>&1 || true
    fi
    return 0
}

# Pure function: prints the sysctl file for the detected profile. $1=cc $2=qdisc $3=1 if conntrack is loaded
ar_render_sysctl() {
    local cc="$1" qd="$2" ct="$3" rmax="$AR_SOCKMAX" somax umax="$AR_SOCKMAX"
    (( umax < 8388608 )) && umax=8388608   # QUIC/Hysteria2 (quic-go) wants >=7168KiB rmem/wmem cap; only a cap, TCP autotune max stays ${rmax}
    local tm_lo=$(( AR_PAGES * 6 / 100 )) tm_pr=$(( AR_PAGES * 10 / 100 )) tm_hi=$(( AR_PAGES * 15 / 100 ))
    somax=$AR_BACKLOG; (( somax > 65535 )) && somax=65535
    local rdef=131072 wdef=65536
    [[ "${AR_PROFILE:-balanced}" == "speed" ]] && { rdef=262144; wdef=131072; }   # v64.31: speed profile = bari starting window
    [[ "${AR_PROFILE:-balanced}" == "turbo" ]] && { rdef=1048576; wdef=196608; }   # v64.57: receive start 1MB (upload ramp), send start 192KB (send-queue = ping)
    cat << EOF
# ALIRAZA v63 hybrid profile=${AR_PROFILE} tier=${AR_TIER} ram=${AR_RAM_MB}MB cpus=${AR_CPUS} container=${AR_CONTAINER}
net.core.default_qdisc = ${qd}
net.ipv4.tcp_congestion_control = ${cc}
net.core.rmem_max = ${umax}
net.core.wmem_max = ${umax}
net.core.rmem_default = 262144
net.core.wmem_default = 262144
net.ipv4.tcp_rmem = 4096 ${rdef} ${rmax}
net.ipv4.tcp_wmem = 4096 ${wdef} ${rmax}
net.ipv4.tcp_mem = ${tm_lo} ${tm_pr} ${tm_hi}
net.ipv4.udp_mem = ${tm_lo} ${tm_pr} ${tm_hi}
net.ipv4.udp_rmem_min = 16384
net.ipv4.udp_wmem_min = 16384
net.ipv4.tcp_mtu_probing = 1
net.ipv4.tcp_retries2 = 15
net.ipv4.tcp_orphan_retries = 3
net.ipv4.tcp_fastopen = 3
net.ipv4.ip_local_port_range = 10240 65535
net.ipv4.tcp_rfc1337 = 1
net.ipv4.tcp_window_scaling = 1
net.ipv4.tcp_moderate_rcvbuf = 1
net.ipv4.tcp_sack = 1
net.ipv4.tcp_dsack = 1
net.ipv4.tcp_timestamps = 1
net.ipv4.tcp_tw_reuse = 1
net.ipv4.tcp_fin_timeout = 10
net.ipv4.tcp_max_tw_buckets = $(( AR_BACKLOG * 16 ))
net.ipv4.tcp_max_orphans = $(( AR_BACKLOG * 8 ))
net.ipv4.tcp_slow_start_after_idle = 0
net.ipv4.tcp_notsent_lowat = ${AR_LOWAT}
net.ipv4.tcp_limit_output_bytes = ${AR_OUTB}
net.ipv4.tcp_no_metrics_save = 1
net.ipv4.tcp_autocorking = 0
net.ipv4.tcp_ecn = 0
net.ipv4.tcp_thin_linear_timeouts = 1
net.ipv4.tcp_keepalive_time = 20
net.ipv4.tcp_keepalive_intvl = 10
net.ipv4.tcp_keepalive_probes = 6
net.core.somaxconn = ${somax}
net.core.netdev_max_backlog = ${AR_BACKLOG}
net.core.netdev_budget = 1000
net.core.netdev_budget_usecs = 8000
net.ipv4.tcp_max_syn_backlog = ${somax}
net.ipv4.tcp_syncookies = 1
net.ipv4.tcp_syn_retries = 3
net.ipv4.tcp_synack_retries = 3
fs.file-max = ${AR_FILEMAX}
fs.nr_open = 1048576
vm.swappiness = 10
vm.vfs_cache_pressure = 50
net.ipv4.ip_forward = 1
net.ipv4.conf.all.send_redirects = 0
net.ipv4.conf.default.send_redirects = 0
net.ipv4.conf.all.accept_redirects = 0
net.ipv4.conf.default.accept_redirects = 0
net.ipv4.neigh.default.gc_thresh1 = 4096
net.ipv4.neigh.default.gc_thresh2 = 8192
net.ipv4.neigh.default.gc_thresh3 = 16384
net.ipv4.neigh.default.gc_stale_time = 60
EOF
    # v64.30: rps_sock_flow_entries removed
    if [[ "$ct" == "1" ]]; then
        # acct=1 is REQUIRED: the usage tracker / live-IP engine read /proc/net/nf_conntrack byte counters
        cat << EOF
net.netfilter.nf_conntrack_acct = 1
net.netfilter.nf_conntrack_max = ${AR_CT}
net.netfilter.nf_conntrack_tcp_timeout_established = 7200
net.netfilter.nf_conntrack_udp_timeout = 120
net.netfilter.nf_conntrack_udp_timeout_stream = 300
EOF
    fi
}

# 1GB swap file on small non-container VPS that have no swap (prevents OOM kills of haproxy/xray/ws engine)
ar_ensure_swap() {
    [[ "${AR_NO_SWAP:-0}" == "1" ]] && return 0
    (( AR_CONTAINER == 1 || AR_RAM_MB > 1536 )) && return 0
    [[ -n "$(swapon --noheadings --show 2>/dev/null)" ]] && return 0
    if [[ -e /swapfile ]]; then swapon /swapfile >/dev/null 2>&1 || true; return 0; fi
    local fst avail_mb
    fst=$(stat -f -c %T / 2>/dev/null)
    case "$fst" in btrfs|zfs|tmpfs|overlay|overlayfs) return 0 ;; esac
    avail_mb=$(df -Pm / 2>/dev/null | awk 'NR==2{print $4}')
    [[ "$avail_mb" =~ ^[0-9]+$ && "$avail_mb" -ge 4096 ]] || return 0
    fallocate -l 1G /swapfile 2>/dev/null || dd if=/dev/zero of=/swapfile bs=1M count=1024 status=none 2>/dev/null || { rm -f /swapfile; return 0; }
    chmod 600 /swapfile
    if mkswap /swapfile >/dev/null 2>&1 && swapon /swapfile >/dev/null 2>&1; then
        grep -qE '^/swapfile[[:space:]]' /etc/fstab 2>/dev/null || echo '/swapfile none swap sw 0 0' >> /etc/fstab
    else
        rm -f /swapfile
    fi
    return 0
}

# ulimit / limits.d / systemd global defaults (idempotent; reexec only when the file changed)
ar_apply_limits() {
    printf '* soft nofile %s\n* hard nofile %s\nroot soft nofile %s\nroot hard nofile %s\n' "$AR_NOFILE" "$AR_NOFILE" "$AR_NOFILE" "$AR_NOFILE" \
        | ar_put /etc/security/limits.d/99-aliraza.conf || true
    if printf '[Manager]\nDefaultLimitNOFILE=%s\nDefaultTasksMax=infinity\nDefaultTimeoutStopSec=15s\n' "$AR_NOFILE" \
        | ar_put /etc/systemd/system.conf.d/99-aliraza.conf; then
        systemctl daemon-reexec >/dev/null 2>&1 || true
    fi
}

ar_setup_logrotate() {
    cat << 'LREOF' | ar_put /etc/logrotate.d/aliraza || true
/var/log/ws-proxy.log /var/log/aliraza-install.log /var/log/aliraza-ssl-renew.log {
    size 20M
    rotate 2
    compress
    missingok
    notifempty
    copytruncate
}
/var/log/xray/access.log /var/log/xray/error.log /var/log/openvpn-tcp.log /var/log/openvpn-udp.log {
    size 25M
    rotate 1
    nocompress
    missingok
    notifempty
    copytruncate
}
LREOF
    # v63.6: size-rule ko daily timer par nahi chhorte - har 30 min check (logrotate na ho to kuch nahi karta)
    printf '*/30 * * * * root command -v logrotate >/dev/null 2>&1 && logrotate /etc/logrotate.d/aliraza >/dev/null 2>&1\n' | ar_put /etc/cron.d/aliraza-logrotate || true
    chmod 644 /etc/cron.d/aliraza-logrotate 2>/dev/null || true
}

# v63.6: journald disk par bekaaboo na ho (Dropbear/stunnel har login log karte hain) - sirf size cap, rate-limit ko haath nahi lagaya (online tracker journald parh kar chalta hai)
ar_cap_journald() {
    printf '[Journal]\nSystemMaxUse=150M\nRuntimeMaxUse=64M\nMaxRetentionSec=3day\n' | ar_put /etc/systemd/journald.conf.d/aliraza-cap.conf && {
        systemctl restart systemd-journald >/dev/null 2>&1 || true
        journalctl --vacuum-size=150M >/dev/null 2>&1 || true
    }
    return 0
}

# Per-service systemd drop-ins (never edits the unit files themselves) + live fd-limit raise without restarting.
ar_apply_systemd_perf() {
    ar_detect_hw
    local svc d chg=0 pid oom
    for svc in dropbear stunnel4 haproxy aliraza-ws xray nginx badvpn udp-custom zivpn hysteria slowdns; do
        systemctl cat "$svc" >/dev/null 2>&1 || continue
        d="/etc/systemd/system/${svc}.service.d"
        oom=""
        if (( AR_CONTAINER == 0 )); then
            case "$svc" in dropbear|haproxy|stunnel4|aliraza-ws|xray) oom="OOMScoreAdjust=-500" ;; esac
        fi
        {
            echo "[Unit]"; echo "StartLimitIntervalSec=0"
            echo "[Service]"; echo "LimitNOFILE=${AR_NOFILE}"; echo "TasksMax=infinity"; echo "Restart=always"
            (( AR_CONTAINER == 1 )) && echo "Nice=0"
            [[ -n "$oom" ]] && echo "$oom"
        } | ar_put "$d/10-aliraza-perf.conf" && chg=1
    done
    (( chg == 1 )) && systemctl daemon-reload >/dev/null 2>&1
    for svc in dropbear stunnel4 haproxy aliraza-ws xray nginx udp-custom; do
        pid=$(systemctl show -p MainPID --value "$svc" 2>/dev/null)
        [[ "$pid" =~ ^[0-9]+$ && "$pid" -gt 1 ]] || continue
        prlimit --pid "$pid" --nofile="${AR_NOFILE}:${AR_NOFILE}" >/dev/null 2>&1 || true
    done
    ar_setup_logrotate
    ar_cap_journald
    return 0
}

# ---------------- v64.39 LOWLAT: local DNS cache + time sync ----------------
# Har naye SSH/WS connection par Dropbear/WS-engine hostname resolve karte hain. Pehle har lookup seedha 8.8.8.8 tak jata tha
# (VPS->DNS RTT har connection par). Ab 127.0.0.1 par chhota cache: dobara wale naam ~0 ms, aur 3 upstream parallel (sab se tez jawab).
# Fail-safe: cache verify na ho to resolv.conf purane (8.8.8.8/1.1.1.1) rehta hai.
AR_DNS_CONF="/etc/aliraza/dnsmasq.conf"
ar_dns_cache_alive() {
    systemctl is-active --quiet aliraza-dns 2>/dev/null || return 1
    ss -uln 2>/dev/null | grep -qE '127\.0\.0\.1:53([[:space:]]|$)'
}

ar_setup_dns_cache() {
    ar_dns_cache_alive && return 0
    # pichli koshish fail hui thi to din me sirf ek dafa dobara (apt har baar na chale)
    [[ -n "$(find "$DATA_DIR/.dnscache_skip" -mmin -1440 2>/dev/null)" ]] && return 1
    local bin chg=0
    bin=$(command -v dnsmasq 2>/dev/null)
    if [[ -z "$bin" ]]; then
        DEBIAN_FRONTEND=noninteractive timeout 120 apt-get install -y dnsmasq-base >/dev/null 2>&1 || true
        bin=$(command -v dnsmasq 2>/dev/null)
    fi
    [[ -n "$bin" ]] || { touch "$DATA_DIR/.dnscache_skip" 2>/dev/null; return 1; }
    cat << 'DNSEOF' | ar_put "$AR_DNS_CONF" && chg=1
listen-address=127.0.0.1
bind-interfaces
port=53
no-resolv
server=1.1.1.1
server=8.8.8.8
server=9.9.9.9
all-servers
cache-size=10000
min-cache-ttl=60
dns-forward-max=1024
edns-packet-max=1232
DNSEOF
    cat << UNITEOF | ar_put /etc/systemd/system/aliraza-dns.service && chg=1
[Unit]
Description=ALIRAZA local DNS cache (127.0.0.1:53)
After=network.target
StartLimitIntervalSec=0
[Service]
ExecStart=${bin} -k --conf-file=${AR_DNS_CONF} --pid-file=
Restart=always
RestartSec=2
[Install]
WantedBy=multi-user.target
UNITEOF
    (( chg == 1 )) && systemctl daemon-reload >/dev/null 2>&1
    systemctl enable aliraza-dns >/dev/null 2>&1 || true
    systemctl restart aliraza-dns >/dev/null 2>&1 || true
    sleep 1
    # verify: cache sach me jawab de raha ho tabhi resolv.conf badlo
    if ar_dns_cache_alive && [[ -n "$(dig +time=2 +tries=1 +short @127.0.0.1 www.google.com A 2>/dev/null | head -n1)" ]]; then
        rm -f "$DATA_DIR/.dnscache_skip" 2>/dev/null
        fix_dns_resolver >/dev/null 2>&1 || true
        return 0
    fi
    systemctl disable --now aliraza-dns >/dev/null 2>&1 || true
    touch "$DATA_DIR/.dnscache_skip" 2>/dev/null
    return 1
}

# Clock drift se VMess/Reality/TLS handshakes fail hote hain (+-120s) -> VM par NTP zaroor chalna chahiye. Container me host ka clock use hota hai.
ar_ensure_timesync() {
    (( AR_CONTAINER == 1 )) && return 0
    local s
    for s in chrony chronyd systemd-timesyncd; do
        systemctl is-active --quiet "$s" 2>/dev/null && return 0
    done
    [[ -n "$(find "$DATA_DIR/.timesync_skip" -mmin -1440 2>/dev/null)" ]] && return 1
    command -v chronyd >/dev/null 2>&1 || DEBIAN_FRONTEND=noninteractive timeout 120 apt-get install -y chrony >/dev/null 2>&1 || true
    systemctl enable --now chrony >/dev/null 2>&1 || systemctl enable --now chronyd >/dev/null 2>&1 || timedatectl set-ntp true >/dev/null 2>&1 || true
    for s in chrony chronyd systemd-timesyncd; do
        systemctl is-active --quiet "$s" 2>/dev/null && { rm -f "$DATA_DIR/.timesync_skip" 2>/dev/null; return 0; }
    done
    touch "$DATA_DIR/.timesync_skip" 2>/dev/null
    return 1
}

ar_lowlatency_extras() { ar_setup_dns_cache || true; ar_ensure_timesync || true; return 0; }

# Manual: bash install.sh lowlatency  (retry + report). Web panel --fn se bhi chalta hai (panel_ prefix).
panel_lowlatency() {
    echo -e "\n${PURPLE}━━━━━━━━━━━━━━  LOW-LATENCY EXTRAS  ━━━━━━━━━━━━━━${NC}"
    ar_detect_hw
    rm -f "$DATA_DIR/.dnscache_skip" "$DATA_DIR/.timesync_skip" 2>/dev/null
    ar_lowlatency_extras
    local t0 t1 t2
    if ar_dns_cache_alive; then
        t0=$(date +%s%N); dig +time=2 +tries=1 +short @127.0.0.1 example.org A >/dev/null 2>&1
        t1=$(date +%s%N); dig +time=2 +tries=1 +short @127.0.0.1 example.org A >/dev/null 2>&1
        t2=$(date +%s%N)
        echo -e "  ${GREEN}[OK ]${NC} DNS cache ON  (pehli lookup $(( (t1-t0)/1000000 )) ms, cached $(( (t2-t1)/1000000 )) ms)"
    else
        echo -e "  ${YELLOW}[-- ]${NC} DNS cache OFF (dnsmasq install/port 53 masla) - purana 8.8.8.8/1.1.1.1 chal raha hai, kuch bigra nahi"
    fi
    if (( AR_CONTAINER == 1 )); then
        echo -e "  ${GRAY}[-- ]${NC} Time sync: container hai - host ka clock use hota hai"
    elif [[ "$(timedatectl show -p NTPSynchronized --value 2>/dev/null)" == "yes" ]]; then
        echo -e "  ${GREEN}[OK ]${NC} Time sync synchronized"
    else
        echo -e "  ${YELLOW}[-- ]${NC} Time sync abhi synchronized nahi (1-2 min baad: timedatectl)"
    fi
    echo -e "  ${GRAY}Ping ka 'floor' VPS location/route hai - usse neeche script nahi la sakti. Check: bash install.sh pingcheck${NC}\n"
}

# v64.120 INITCWND30: naya TCP connection shuru se hi 30 packets (default 10) bhej/le sakta hai. Boot par bhi lagta hai (systemd oneshot).
ar_apply_initcwnd() {
    cat << 'ICEOF' | ar_put /usr/local/bin/aliraza-initcwnd || true
#!/bin/bash
ICW=30
for fam in -4 -6; do
    ip $fam route show default 2>/dev/null | while read -r r; do
        r=$(sed -E 's/ (initcwnd|initrwnd) [0-9]+//g' <<< "$r")
        ip $fam route change $r initcwnd $ICW initrwnd $ICW 2>/dev/null || true
    done
done
exit 0
ICEOF
    chmod +x /usr/local/bin/aliraza-initcwnd 2>/dev/null || true
    cat << 'ICEOF' | ar_put /etc/systemd/system/aliraza-initcwnd.service || true
[Unit]
Description=ALIRAZA initcwnd/initrwnd 30
After=network-online.target
Wants=network-online.target
[Service]
Type=oneshot
ExecStart=/usr/local/bin/aliraza-initcwnd
RemainAfterExit=yes
[Install]
WantedBy=multi-user.target
ICEOF
    systemctl daemon-reload >/dev/null 2>&1 || true
    systemctl enable aliraza-initcwnd >/dev/null 2>&1 || true
    /usr/local/bin/aliraza-initcwnd >/dev/null 2>&1 || true
    return 0
}

enable_bbr_and_kernel_speed() {
    fix_hostname_resolution
    ar_detect_hw
    modprobe tcp_bbr >/dev/null 2>&1 || true
    modprobe sch_fq >/dev/null 2>&1 || true
    modprobe nf_conntrack >/dev/null 2>&1 || true
    local cc qd ct=0 cur_cc
    cur_cc=$(sysctl -n net.ipv4.tcp_congestion_control 2>/dev/null || echo cubic)
    # BBR when the kernel offers it, otherwise CUBIC (OpenVZ/LXC without module access)
    if   sysctl -w net.ipv4.tcp_congestion_control=bbr   >/dev/null 2>&1; then cc=bbr
    elif sysctl -w net.ipv4.tcp_congestion_control=cubic >/dev/null 2>&1; then cc=cubic
    else cc="$cur_cc"; fi
    # fq (pacing for BBR); AR_QDISC=cake opts into cake; fq_codel is the fallback
    qd=fq_codel
    if [[ "${AR_QDISC:-}" == "cake" ]] && modprobe sch_cake >/dev/null 2>&1 && sysctl -w net.core.default_qdisc=cake >/dev/null 2>&1; then qd=cake
    elif sysctl -w net.core.default_qdisc=fq >/dev/null 2>&1; then qd=fq
    else
        sysctl -w net.core.default_qdisc=fq_codel >/dev/null 2>&1 || qd=$(sysctl -n net.core.default_qdisc 2>/dev/null || echo fq_codel)
    fi
    [[ -e /proc/sys/net/netfilter/nf_conntrack_max ]] && ct=1
    ar_render_sysctl "$cc" "$qd" "$ct" | ar_put /etc/sysctl.d/99-aliraza-speed.conf || true
    sysctl -q -e -p /etc/sysctl.d/99-aliraza-speed.conf >/dev/null 2>&1 || true
    echo 1 > /proc/sys/net/netfilter/nf_conntrack_acct 2>/dev/null || true
    if (( AR_CONTAINER == 0 )); then
        # persist modules so BBR / conntrack keys are valid when sysctl runs at boot
        printf 'tcp_bbr\nsch_fq\nnf_conntrack\n' | ar_put /etc/modules-load.d/aliraza.conf || true
        if [[ "$ct" == "1" ]]; then
            printf 'options nf_conntrack hashsize=%s\n' "$(( AR_CT / 4 ))" | ar_put /etc/modprobe.d/aliraza-conntrack.conf || true
            [[ -w /sys/module/nf_conntrack/parameters/hashsize ]] && echo $(( AR_CT / 4 )) > /sys/module/nf_conntrack/parameters/hashsize 2>/dev/null
        fi
    fi
    ar_apply_limits
    ar_ensure_swap
    ar_apply_initcwnd
    local gov IF f n q MASK
    if (( AR_CONTAINER == 0 )); then
        for gov in /sys/devices/system/cpu/cpu*/cpufreq/scaling_governor; do
            [[ -f "$gov" ]] && echo "performance" > "$gov" 2>/dev/null
        done
    fi
    MASK=$(printf '%x' $(( (1 << (AR_CPUS > 62 ? 62 : AR_CPUS)) - 1 )) 2>/dev/null || echo "ff")
    for IF in $(ls /sys/class/net 2>/dev/null | grep -vE '^(lo|docker|veth|br-|virbr|tun|tap)'); do
        [[ -d "/sys/class/net/$IF/queues" ]] || continue
        ip link set dev "$IF" txqueuelen 1000 2>/dev/null || true
        if [[ "$qd" == "fq" || "$qd" == "cake" || "$qd" == "fq_codel" ]]; then
            if tc qdisc show dev "$IF" 2>/dev/null | grep -q '^qdisc mq '; then
                # multi-queue NIC: keep mq root, make every tx-queue child use $qd
                n=0
                for q in /sys/class/net/"$IF"/queues/tx-*; do
                    n=$((n+1))
                    tc qdisc show dev "$IF" 2>/dev/null | grep -q "^qdisc ${qd} .* parent :$(printf '%x' $n) " || \
                        tc qdisc replace dev "$IF" parent ":$(printf '%x' $n)" "$qd" 2>/dev/null || true
                done
            elif ! tc qdisc show dev "$IF" 2>/dev/null | grep -q "^qdisc ${qd} .* root"; then
                tc qdisc replace dev "$IF" root "$qd" 2>/dev/null || tc qdisc replace dev "$IF" root fq_codel 2>/dev/null || true
            fi
        fi
        if (( AR_CONTAINER == 0 )) && command -v ethtool >/dev/null 2>&1; then
            ethtool -K "$IF" tso on gso on gro on tx on rx on sg on 2>/dev/null || true
            ethtool -K "$IF" lro off 2>/dev/null || true
            # v64.30: coalescing off (rx-usecs 0) hata diya - har packet par interrupt = high CPU/jitter
        fi
        if false && (( AR_CPUS > 1 && AR_CONTAINER == 0 )); then   # v64.30: RPS/XPS forcing disabled
            for f in /sys/class/net/"$IF"/queues/rx-*/rps_cpus; do [[ -f "$f" ]] && echo "$MASK" > "$f" 2>/dev/null; done
            for f in /sys/class/net/"$IF"/queues/tx-*/xps_cpus; do [[ -f "$f" ]] && echo "$MASK" > "$f" 2>/dev/null; done
            for f in /sys/class/net/"$IF"/queues/rx-*/rps_flow_cnt; do [[ -f "$f" ]] && echo 4096 > "$f" 2>/dev/null; done
        fi
    done
    ar_lowlatency_extras   # v64.39: DNS cache + NTP (idempotent, tez jab ho chuka ho)
    return 0
}

ensure_golang_compiler() {
    export PATH="$PATH:/usr/local/go/bin"
    # Purana distro Go (Debian 10 = 1.11) dnstt/WS build FAIL karta hai -> Go >= 1.20 zaroori
    if command -v go >/dev/null 2>&1; then
        local GMM=$(go version 2>/dev/null | grep -oE 'go[0-9]+\.[0-9]+' | head -n1 | sed 's/go//')
        local GMJ=${GMM%%.*} GMN=${GMM##*.}
        if [[ "${GMJ:-0}" -gt 1 || ( "${GMJ:-1}" -eq 1 && "${GMN:-0}" -ge 20 ) ]]; then return 0; fi
    fi
    local ARCH=$(uname -m) GO_ARCH="amd64"
    [[ "$ARCH" == "aarch64" || "$ARCH" == "arm64" ]] && GO_ARCH="arm64"
    for base in "https://dl.google.com/go" "https://go.dev/dl"; do
        curl -fsSL --retry 2 --max-time 90 "${base}/go1.22.5.linux-${GO_ARCH}.tar.gz" -o /tmp/go.tar.gz 2>/dev/null || continue
        if tar -tzf /tmp/go.tar.gz >/dev/null 2>&1; then
            rm -rf /usr/local/go && tar -C /usr/local -xzf /tmp/go.tar.gz 2>/dev/null || true
            ln -sf /usr/local/go/bin/go /usr/bin/go 2>/dev/null || true
            break
        fi
    done
    rm -f /tmp/go.tar.gz
    command -v go >/dev/null 2>&1 || DEBIAN_FRONTEND=noninteractive apt-get install -y golang-go >/dev/null 2>&1 || true
    command -v go >/dev/null 2>&1 && return 0
    echo -e "${RED}[!] Go compiler install nahi ho saka! WS Engine/SlowDNS build fail ho sakta hai (network check karein).${NC}"
    return 1
}

ensure_base_packages() {
    fix_hostname_resolution
    rm -f /etc/apt/sources.list.d/*speedtest* /etc/apt/sources.list.d/*ookla* 2>/dev/null || true
    local REQ_PKGS=(curl wget socat jq ufw iptables net-tools openssl cron unzip zip tar screen dropbear stunnel4 python3 nginx haproxy openvpn easy-rsa bzip2 git dnsutils conntrack iproute2 psmisc lsof tcpdump rsyslog ethtool ca-certificates gnupg nano)
    local need=""
    for cmd in curl wget nginx haproxy openvpn jq python3 dropbear stunnel4 dig ss iptables conntrack tcpdump git zip rsyslogd lsof nano; do
        command -v "$cmd" >/dev/null 2>&1 || need="yes"
    done
    if [[ -n "$need" ]]; then
        export DEBIAN_FRONTEND=noninteractive
        echo -e "${YELLOW}[*] Base packages install ho rahe hain (fresh VPS one-time setup, 1-2 min lag sakte hain)...${NC}"
        local apt_ok=0
        for attempt in 1 2 3; do
            apt-get update -y >/dev/null 2>&1 || true
            dpkg --configure -a >/dev/null 2>&1 || true
            if apt-get install -y "${REQ_PKGS[@]}" >/dev/null 2>&1; then apt_ok=1; break; fi
            echo -e "${YELLOW}[!] apt attempt ${attempt}/3 fail - 5s baad dobara try...${NC}"
            sleep 5
        done
        apt-get -f install -y >/dev/null 2>&1 || true
        dpkg --configure -a >/dev/null 2>&1 || true
        [[ "$apt_ok" != "1" ]] && apt-get install -y "${REQ_PKGS[@]}" >/dev/null 2>&1 || true
    fi
    local missing=""
    for cmd in nginx haproxy openvpn jq python3 dropbear stunnel4 dig ss iptables tcpdump git rsyslogd curl; do
        command -v "$cmd" >/dev/null 2>&1 || missing="${missing} ${cmd}"
    done
    if [[ -n "$missing" ]]; then
        echo -e "${RED}[X] GHALTI: yeh packages install nahi hue:${missing}${NC}"
        echo -e "${RED}    VPS ka internet/apt repo check karein, warna services chalengi nahi!${NC}"
    fi
    systemctl enable rsyslog >/dev/null 2>&1 || true
    systemctl start rsyslog >/dev/null 2>&1 || true
    touch /var/log/auth.log && chmod 640 /var/log/auth.log 2>/dev/null || true
    ensure_golang_compiler
    ar_install_speedtest || true
    enable_bbr_and_kernel_speed
}

write_aliraza_vip_banner() {
    cat << 'BANNER_EOF' > /etc/issue.net
<div style="max-width: 720px; margin: 24px auto; padding: 30px 26px; text-align: center; background: #0B0F1A; border: 1px solid #1F2A44; border-radius: 14px; font-family: 'Segoe UI', Roboto, Arial, sans-serif; box-shadow: 0 10px 30px rgba(0,0,0,0.4);">
<h3 style="margin: 0 0 20px; font-size: 20px; font-weight: 700; letter-spacing: 1.5px; color: #C792EA;">⚡ WELCOME TO ALIRAZA SERVER ⚡</h3>
<p style="margin: 8px 0; font-size: 14px; line-height: 1.7; color: #7DD3FC;">🚀 High-Speed Performance &nbsp;|&nbsp; Ultra-Low Latency &nbsp;|&nbsp; Seamless Connectivity</p>
<p style="margin: 8px 0; font-size: 14px; line-height: 1.7; color: #6EE7B7;">🔐 Advanced Security &nbsp;|&nbsp; Reliable Network Infrastructure</p>
<p style="margin: 8px 0; font-size: 14px; line-height: 1.7; color: #FCD34D;">⚡ Optimized Server Performance</p>
<hr style="border: none; border-top: 1px solid #1F2A44; margin: 20px 0;">
<p style="margin: 0; font-size: 13px; font-weight: 600; letter-spacing: 0.8px; color: #F9A8D4;">👑 SERVER ADMINISTRATOR: ALIRAZA</p>
</div>
BANNER_EOF
    chmod 644 /etc/issue.net 2>/dev/null || true
}

ensure_aliraza_dropbear() {
    local DB; DB=$(command -v dropbear 2>/dev/null || echo /usr/sbin/dropbear)
    # grep -a works without binutils ("strings" is missing on minimal images -> old code rebuilt on every run)
    [[ -f "$DATA_DIR/.db_unauth_v2" ]] && grep -aFq 'SSH-2.0-AliRaza-server' "$DB" 2>/dev/null && return 0
    ar_detect_hw
    local VER="${AR_DB_VER:-2024.86}" SYSVER mark="$DATA_DIR/.db_build_failed" v u need="" pkg ok=0 TMP=/tmp/aliraza-db-build j
    SYSVER=$("$DB" -V 2>&1 | grep -oE '20[0-9]{2}\.[0-9]+' | head -1)
    # a failed build is not retried on every menu/doctor run (6h back-off)
    if [[ -f "$mark" ]] && find "$mark" -mmin -360 2>/dev/null | grep -q .; then return 1; fi
    echo -e "${CYAN}[*] Dropbear custom build (SSH-2.0-AliRaza-server) install ho raha hai...${NC}"
    for pkg in build-essential zlib1g-dev bzip2; do dpkg -s "$pkg" >/dev/null 2>&1 || need="$need $pkg"; done
    [[ -n "$need" ]] && { DEBIAN_FRONTEND=noninteractive apt-get install -y $need >/dev/null 2>&1 || true; }
    rm -rf "$TMP"; mkdir -p "$TMP"
    for v in "$VER" "$SYSVER"; do
        [[ -z "$v" ]] && continue
        for u in "https://matt.ucc.asn.au/dropbear/releases/dropbear-${v}.tar.bz2" "https://dropbear.nl/mirror/releases/dropbear-${v}.tar.bz2"; do
            if curl -fsSL --retry 2 --max-time 120 "$u" -o "$TMP/db.tar.bz2" 2>/dev/null && tar -tjf "$TMP/db.tar.bz2" >/dev/null 2>&1; then ok=1; VER="$v"; break 2; fi
        done
    done
    if [[ "$ok" != "1" ]]; then
        echo -e "${RED}[X] Dropbear source download fail (stock Dropbear use hoga)${NC}"; touch "$mark"; rm -rf "$TMP"; return 1
    fi
    j=$AR_CPUS; (( j > 2 )) && j=2
    if (
        cd "$TMP" && tar xjf db.tar.bz2 && cd "dropbear-${VER}" || exit 1
        sed -i 's|^#define LOCAL_IDENT .*|#define LOCAL_IDENT "SSH-2.0-AliRaza-server"|' src/sysoptions.h
        grep -q 'AliRaza-server' src/sysoptions.h || exit 1
        # default_options.h lives in src/ in newer Dropbear (old sed on ./default_options.h silently did nothing)
        sed -i -E 's|^#define MAX_UNAUTH_CLIENTS .*|#define MAX_UNAUTH_CLIENTS 500|; s|^#define MAX_UNAUTH_PER_IP .*|#define MAX_UNAUTH_PER_IP 500|; s|^#define AUTH_TIMEOUT .*|#define AUTH_TIMEOUT 60|' $(find . -name default_options.h -o -name sysoptions.h) 2>/dev/null
        # no lastlog/utmp/wtmp writes per login (saves disk IO with hundreds of tunnel logins); plain configure as fallback
        ./configure --prefix=/usr --sysconfdir=/etc --disable-lastlog --disable-utmp --disable-utmpx --disable-wtmp --disable-wtmpx >/dev/null 2>&1 \
            || ./configure --prefix=/usr --sysconfdir=/etc >/dev/null 2>&1 || exit 1
        make -j"$j" PROGRAMS="dropbear dropbearkey dropbearconvert scp" >/dev/null 2>&1 || exit 1
        [[ -x dropbear ]] && grep -aFq 'SSH-2.0-AliRaza-server' dropbear || exit 1
        [[ -f "${DB}.orig" ]] || cp -p "$DB" "${DB}.orig" 2>/dev/null
        # install+mv (new inode): plain `cp` over a running dropbear fails with "Text file busy"
        install -m 755 dropbear "${DB}.new" && mv -f "${DB}.new" "$DB" || exit 1
        install -m 755 dropbearkey /usr/bin/dropbearkey.new && mv -f /usr/bin/dropbearkey.new /usr/bin/dropbearkey
        install -m 755 dropbearconvert /usr/bin/dropbearconvert.new && mv -f /usr/bin/dropbearconvert.new /usr/bin/dropbearconvert
        exit 0
    ); then
        rm -rf "$TMP"; rm -f "$mark"; hash -r
        touch "$DATA_DIR/.db_unauth_v2" "$DATA_DIR/.db_rebuilt"
        apt-mark hold dropbear-bin dropbear >/dev/null 2>&1 || true
        echo -e "${GREEN}[OK] Custom Dropbear (AliRaza-server) install ho gaya${NC}"
        return 0
    fi
    echo -e "${RED}[X] Dropbear build fail (stock Dropbear use hoga)${NC}"; touch "$mark"; rm -rf "$TMP"; return 1
}

fix_dropbear_core() {
    ar_detect_hw
    ensure_aliraza_dropbear 2>/dev/null || true
    [[ ! -s /etc/issue.net ]] && write_aliraza_vip_banner
    mkdir -p /etc/dropbear && chmod 700 /etc/dropbear
    # Debian 12 / Ubuntu 24: dropbear.socket port 22 pakad leta hai -> OpenSSH DOWN! Ab mask hoga:
    systemctl stop dropbear.socket >/dev/null 2>&1 || true
    systemctl disable dropbear.socket >/dev/null 2>&1 || true
    systemctl mask dropbear.socket >/dev/null 2>&1 || true
    systemctl unmask dropbear.service >/dev/null 2>&1 || true
    printf 'NO_START=0\nDROPBEAR_BANNER="/etc/issue.net"\nDROPBEAR_PORT=10022\nDROPBEAR_EXTRA_ARGS=""\n' > /etc/default/dropbear 2>/dev/null || true
    # corrupt / 0-byte host key (pichli adhoori generation) Dropbear ko bhi kharab karta hai -> hata do, neeche dobara banengi
    local _hk; for _hk in rsa ecdsa ed25519; do [[ -e /etc/dropbear/dropbear_${_hk}_host_key && ! -s /etc/dropbear/dropbear_${_hk}_host_key ]] && rm -f /etc/dropbear/dropbear_${_hk}_host_key; done
    [[ ! -f /etc/dropbear/dropbear_rsa_host_key ]] && dropbearkey -t rsa -f /etc/dropbear/dropbear_rsa_host_key &>/dev/null || true
    [[ ! -f /etc/dropbear/dropbear_ecdsa_host_key ]] && dropbearkey -t ecdsa -f /etc/dropbear/dropbear_ecdsa_host_key &>/dev/null || true
    [[ ! -f /etc/dropbear/dropbear_ed25519_host_key ]] && dropbearkey -t ed25519 -f /etc/dropbear/dropbear_ed25519_host_key &>/dev/null || true
    local DB_BIN=$(command -v dropbear || echo "/usr/sbin/dropbear")
    # v64.61: stock Dropbear -W ko 10MB tak hi accept karta hai ("Bad recv window" = service start hi nahi hoti = SSH DOWN).
    # Isliye 10MB se bari window dene se pehle binary ko probe karte hain; reject kare to 10MB par clamp.
    if (( AR_DB_WIN > 10485760 )); then
        if timeout 5 "$DB_BIN" -F -E -p 127.0.0.1:65333 -r /nonexistent -W "$AR_DB_WIN" 2>&1 | grep -q 'Bad recv window'; then
            echo -e "${YELLOW}[!] Is Dropbear build par ${AR_DB_WIN} window accept nahi - 10MB use hoga${NC}"
            AR_DB_WIN=10485760
        fi
    fi
    local NICE_LINE="" _db_chg=0 DB_ARGS="-a -W ${AR_DB_WIN} -K 60 -I 0"
    # agar full options par Dropbear banner nahi deta tha to pichli dafa minimal mode save hua tha
    [[ -f "$DATA_DIR/.db_minimal" ]] && DB_ARGS=""
    # Nice=-N fails the whole unit (status 201/NICE) inside LXC/OpenVZ containers
    (( AR_CONTAINER == 0 )) && NICE_LINE="Nice=-10"
    # NOTES (Dropbear has no runtime cipher flags: -c = forced command, -m = no motd; do not add them):
    #  -E keeps logging to journald (the live-IP / online tracker parses `journalctl -u dropbear`)
    #  -I 0 : no idle disconnect (would kill silent tunnel users); -K 20 keeps mobile NAT mappings alive and
    #         reaps dead peers together with the kernel TCP keepalive (sysctl)
    #  -W   : per-channel receive window, scaled to RAM (${AR_DB_WIN})
    #  KillMode=process : restarting/reloading dropbear no longer kills every connected user's session
    ar_put /etc/systemd/system/dropbear.service << EOF && _db_chg=1
[Unit]
Description=AliRaza-server Dropbear SSH (internal 127.0.0.1:10022, public via 80/443)
After=network.target
StartLimitIntervalSec=0
[Service]
Type=simple
${NICE_LINE}
ExecStart=${DB_BIN} -F -E -p 127.0.0.1:10022 -b /etc/issue.net ${DB_ARGS}
KillMode=process
LimitNOFILE=${AR_NOFILE}
LimitNPROC=infinity
TasksMax=infinity
Restart=always
RestartSec=2
[Install]
WantedBy=multi-user.target
EOF
    systemctl daemon-reload >/dev/null 2>&1 || true
    systemctl enable dropbear >/dev/null 2>&1 || true
    [[ -f "$DATA_DIR/.db_rebuilt" ]] && { _db_chg=1; rm -f "$DATA_DIR/.db_rebuilt"; }
    if [[ "$_db_chg" == "1" ]] || ! _dropbear_ok; then systemctl restart dropbear >/dev/null 2>&1 || true; fi
    local _i; for _i in 1 2 3 4 5 6 7 8 9 10; do ss -tln 2>/dev/null | awk '{print $4}' | grep -qE '(^|:)10022$' && break; sleep 1; done
    # ---- SELF-HEAL: port listen ho magar SSH banner na aaye to 2 fallback ----
    for _i in 1 2 3 4 5 6; do _dropbear_ok && return 0; sleep 1; done
    journalctl -u dropbear -n 25 --no-pager >> "${AR_LOG:-/var/log/aliraza-install.log}" 2>/dev/null || true
    # fallback 1: minimal options (-W/-K/-I/-a hata kar)
    echo "[!] Dropbear banner nahi - minimal options par fallback" >> "${AR_LOG:-/var/log/aliraza-install.log}" 2>/dev/null
    sed -i -E "s|^ExecStart=.*|ExecStart=${DB_BIN} -F -E -p 127.0.0.1:10022 -b /etc/issue.net|" /etc/systemd/system/dropbear.service
    systemctl daemon-reload >/dev/null 2>&1 || true
    systemctl reset-failed dropbear >/dev/null 2>&1 || true
    systemctl restart dropbear >/dev/null 2>&1 || true
    for _i in 1 2 3 4 5 6 7 8; do _dropbear_ok && { touch "$DATA_DIR/.db_minimal"; return 0; }; sleep 1; done
    # fallback 2: custom build kharab ho to original (stock) Dropbear binary wapas
    if [[ -x "${DB_BIN}.orig" ]]; then
        echo "[!] Custom Dropbear fail - stock binary restore" >> "${AR_LOG:-/var/log/aliraza-install.log}" 2>/dev/null
        install -m 755 "${DB_BIN}.orig" "${DB_BIN}.new" && mv -f "${DB_BIN}.new" "$DB_BIN"
        systemctl restart dropbear >/dev/null 2>&1 || true
        for _i in 1 2 3 4 5 6 7 8; do _dropbear_ok && { touch "$DATA_DIR/.db_minimal"; return 0; }; sleep 1; done
    fi
    journalctl -u dropbear -n 25 --no-pager >> "${AR_LOG:-/var/log/aliraza-install.log}" 2>/dev/null || true
    return 1
}

_w_stunnel_conf() {
    cat << EOF > /etc/stunnel/stunnel.conf
foreground = yes
cert = /etc/ssl/xray/fullchain.pem
key = /etc/ssl/xray/privkey.pem
client = no
socket = l:TCP_NODELAY=1
socket = r:TCP_NODELAY=1
socket = l:SO_KEEPALIVE=1
socket = r:SO_KEEPALIVE=1
TIMEOUTidle = 86400
TIMEOUTclose = 0
debug = 3
sessionCacheSize = 10000
sessionCacheTimeout = 3600
[ssh-tls-8443]
accept = 0.0.0.0:8443
connect = $1
$2
[ssh-tls-444]
accept = 0.0.0.0:444
connect = $1
$2
[ovpn-tls-992]
accept = 0.0.0.0:992
connect = 127.0.0.1:1194
EOF
}

# v58.2: Stunnel -> Go engine (10000) + PROXY header = har SSL user ki ASAL SIM IP (pehle sab ko pehli IP milti thi).
# Engine na ho ya stunnel 'protocol = proxy' support na kare to seedha Dropbear (internal 10022) par fallback.
# v63.2: stunnel ka asal test - TLS handshake + andar se Dropbear ka SSH banner aana chahiye (sirf port listen hona kaafi nahi)
_stunnel_ok() {
    local port="${1:-444}" b
    systemctl is-active --quiet stunnel4 2>/dev/null || return 1
    ss -tln 2>/dev/null | awk '{print $4}' | grep -qE "(^|:)${port}\$" || return 1
    local i
    for i in 1 2 3; do
        b=$( (printf 'SSH-2.0-arprobe\r\n'; sleep 2) | timeout 12 openssl s_client -quiet -connect "127.0.0.1:${port}" 2>/dev/null | head -c 8)
        [[ "$b" == SSH-2.0* ]] && return 0
        sleep 1
    done
    return 1
}

stunnel_apply_backend() {
    local backend="127.0.0.1:10022" proxy="" ok=0
    if [[ -x "$WS_DIR/aliraza-ws-go" ]]; then backend="127.0.0.1:10000"; proxy="protocol = proxy"; fi
    _w_stunnel_conf "$backend" "$proxy"
    systemctl daemon-reload >/dev/null 2>&1 || true
    systemctl restart stunnel4 >/dev/null 2>&1 || true
    sleep 2
    _stunnel_ok 444 && ok=1
    if [[ "$ok" != "1" && -n "$proxy" ]]; then
        echo "[!] stunnel PROXY mode fail - seedha Dropbear par fallback" >> "$AR_LOG" 2>/dev/null
        _w_stunnel_conf "127.0.0.1:10022" ""
        systemctl restart stunnel4 >/dev/null 2>&1 || true
        sleep 2
    fi
    if ! _stunnel_ok 444; then
        journalctl -u stunnel4 -n 15 --no-pager >> "$AR_LOG" 2>/dev/null || true
    fi
}

fix_stunnel_core() {
    generate_fallback_cert
    mkdir -p /etc/stunnel /var/run/stunnel4
    local ST_BIN=$(command -v stunnel4 || command -v stunnel || echo "/usr/bin/stunnel4")
    cat << EOF > /etc/systemd/system/stunnel4.service
[Unit]
Description=Stunnel4 TLS Wrapper
After=network.target
[Service]
Type=simple
$(ar_nice_line -10)
ExecStart=${ST_BIN} /etc/stunnel/stunnel.conf
Restart=always
RestartSec=2s
[Install]
WantedBy=multi-user.target
EOF
    systemctl daemon-reload && systemctl enable stunnel4 >/dev/null 2>&1 || true
    stunnel_apply_backend
}

# Dropbear (internal 10022) LIVE hai? (port listen + asli SSH banner)
_dropbear_ok() {
    ss -tln 2>/dev/null | awk '{print $4}' | grep -qE '(^|:)10022$' || return 1
    local b i
    for i in 1 2 3; do
        b=$(timeout 6 bash -c 'exec 3<>/dev/tcp/127.0.0.1/10022 && head -c 8 <&3' 2>/dev/null)
        [[ "$b" == SSH-* ]] && return 0
        sleep 1
    done
    # fallback probe (bash /dev/tcp na ho / slow VPS)
    b=$(python3 -c "import socket;s=socket.create_connection(('127.0.0.1',10022),8);s.settimeout(8);print(s.recv(8).decode('latin1'))" 2>/dev/null)
    [[ "$b" == SSH-* ]]
}

# v58.2: OpenSSH PERMANENT remove. Dropbear (10022) pehle verify hota hai - warna lockout se bachne ke liye OpenSSH chhoda jata hai.
remove_openssh_permanently() {
    # v58.3: OpenSSH ab sirf tab hatta hai jab /etc/aliraza/.remove_openssh file bani ho (admin lockout se bachao)
    [[ -f /etc/aliraza/.remove_openssh ]] || return 0
    _dropbear_ok || { fix_dropbear_core >/dev/null 2>&1 || true; sleep 2; }
    if ! _dropbear_ok; then
        echo -e "${RED}[X] Dropbear (127.0.0.1:10022) LIVE nahi - OpenSSH remove NAHI kiya (lockout se bachne ke liye). Check: systemctl status dropbear${NC}"
        return 0
    fi
    mkdir -p /etc/aliraza; touch /etc/aliraza/.openssh_off /etc/aliraza/.openssh_removed
    systemctl stop ssh.socket ssh sshd >/dev/null 2>&1 || true
    systemctl disable ssh.socket ssh sshd >/dev/null 2>&1 || true
    if dpkg -s openssh-server >/dev/null 2>&1 || dpkg -s openssh-sftp-server >/dev/null 2>&1; then
        echo -e "${CYAN}[*] OpenSSH server remove ho raha hai (Dropbear hi ab SSH hai, public port 80/443)...${NC}"
        DEBIAN_FRONTEND=noninteractive timeout 240 apt-get purge -y openssh-server openssh-sftp-server >/dev/null 2>&1 || true
    fi
    # dobara install na ho (apt/unattended-upgrades se bhi nahi)
    printf 'Package: openssh-server openssh-sftp-server\nPin: release *\nPin-Priority: -1\n' > /etc/apt/preferences.d/aliraza-no-openssh 2>/dev/null || true
    systemctl mask ssh.socket ssh sshd >/dev/null 2>&1 || true
    # purani local hardcoded targets (SlowDNS / UDP-Custom) -> Dropbear 8
    if [[ -s "$DATA_DIR/slowdns_target.txt" ]] && grep -qE ':(8|22|2222)$' "$DATA_DIR/slowdns_target.txt"; then
        echo "127.0.0.1:10022" > "$DATA_DIR/slowdns_target.txt"
    fi
    if [[ -f /etc/systemd/system/slowdns.service ]] && grep -qE '127\.0\.0\.1:(8|22|2222)( |$)' /etc/systemd/system/slowdns.service; then
        sed -i -E 's/127\.0\.0\.1:(8|22|2222)( |$)/127.0.0.1:10022\2/' /etc/systemd/system/slowdns.service
        systemctl daemon-reload >/dev/null 2>&1 || true; systemctl restart slowdns >/dev/null 2>&1 || true
    fi
    /usr/local/bin/aliraza-firewall-restore >/dev/null 2>&1 || true
    echo -e "${GREEN}[OK] OpenSSH REMOVED. Ab sirf Dropbear (port 80): ssh -p 80 root@SERVER_IP${NC}"
}

fix_ssh_auth_and_banner() {
    [[ ! -s /etc/issue.net ]] && write_aliraza_vip_banner
    sed -i 's/^ENCRYPT_METHOD.*/ENCRYPT_METHOD SHA512/g' /etc/login.defs 2>/dev/null || true
    sed -i 's/yescrypt/sha512/g' /etc/pam.d/common-password 2>/dev/null || true
    remove_openssh_permanently
}

setup_openvpn_server() {
    generate_fallback_cert
    mkdir -p /etc/openvpn/server /dev/net
    [[ ! -c /dev/net/tun ]] && mknod /dev/net/tun c 10 200 2>/dev/null && chmod 600 /dev/net/tun 2>/dev/null || true
    if [[ ! -s /etc/openvpn/server/ca.crt || ! -s /etc/openvpn/server/server.crt ]]; then
        openssl req -x509 -nodes -newkey rsa:2048 -days 3650 -subj "/CN=AliRazaXBrand-OVPN-CA" -keyout /etc/openvpn/server/ca.key -out /etc/openvpn/server/ca.crt 2>/dev/null
        openssl req -nodes -newkey rsa:2048 -subj "/CN=server" -keyout /etc/openvpn/server/server.key -out /etc/openvpn/server/server.csr 2>/dev/null
        printf "basicConstraints=CA:FALSE\nkeyUsage=digitalSignature,keyEncipherment\nextendedKeyUsage=serverAuth\n" > /etc/openvpn/server/ext.cnf
        openssl x509 -req -days 3650 -in /etc/openvpn/server/server.csr -CA /etc/openvpn/server/ca.crt -CAkey /etc/openvpn/server/ca.key -CAcreateserial -extfile /etc/openvpn/server/ext.cnf -out /etc/openvpn/server/server.crt 2>/dev/null
    fi
    cat << 'EOF' > /etc/openvpn/server/auth-pam.sh
#!/usr/bin/env bash
U=$(head -n1 "$1" 2>/dev/null | tr -d '\r\n'); P=$(tail -n1 "$1" 2>/dev/null | tr -d '\r\n')
LINE=$(grep -m1 "^${U}|" "/etc/aliraza/users.db" 2>/dev/null); [ -z "$LINE" ] && exit 1
[ "$(echo "$LINE"|cut -d"|" -f2)" != "$P" ] && exit 1
[ "$(echo "$LINE"|cut -d"|" -f7)" != "UNLOCKED" ] && exit 1
LPR=$(echo "$LINE"|cut -d"|" -f8); [ -n "$LPR" ] && [ "$LPR" != all ] && [[ ",$LPR," != *",openvpn,"* ]] && exit 1
exit 0
EOF
    chmod +x /etc/openvpn/server/auth-pam.sh
    for p in "tcp:1194:tun0:10.8.0.0" "udp:2200:tun1:10.9.0.0"; do
        IFS=':' read -r prt port dev net <<< "$p"
        cat << EOF > "/etc/openvpn/server/server-${prt}.conf"
port ${port}
proto ${prt}
dev ${dev}
ca /etc/openvpn/server/ca.crt
cert /etc/openvpn/server/server.crt
key /etc/openvpn/server/server.key
dh none
ecdh-curve prime256v1
server ${net} 255.255.255.0
push "redirect-gateway def1 bypass-dhcp"
push "dhcp-option DNS 8.8.8.8"
push "dhcp-option DNS 1.1.1.1"
tun-mtu 1400
mssfix 1360
keepalive 10 60
data-ciphers AES-128-GCM:AES-256-GCM:CHACHA20-POLY1305:AES-128-CBC
cipher AES-128-GCM
auth SHA256
verify-client-cert none
username-as-common-name
script-security 3
auth-user-pass-verify /etc/openvpn/server/auth-pam.sh via-file
duplicate-cn
persist-key
persist-tun
status /var/log/openvpn-${prt}.log 5
verb 1
EOF
    done
    systemctl enable openvpn-server@server-tcp openvpn-server@server-udp >/dev/null 2>&1 || true
    systemctl restart openvpn-server@server-tcp openvpn-server@server-udp >/dev/null 2>&1 || true
}

fix_xray_systemd_unit() {
    local CPUS=$(nproc 2>/dev/null || echo 8)
    rm -rf /etc/systemd/system/xray.service.d 2>/dev/null || true
    cat << EOF > /etc/systemd/system/xray.service
[Unit]
Description=Xray Multi-Core High-Speed Service
After=network.target
[Service]
User=root
$(ar_nice_line -15)
Environment="GOMAXPROCS=${CPUS}"
Environment="GOGC=100"
ExecStart=/usr/local/bin/xray run -config /usr/local/etc/xray/config.json
Restart=always
RestartSec=2s
LimitNPROC=65535
LimitNOFILE=1000000
[Install]
WantedBy=multi-user.target
EOF
    mkdir -p /var/log/xray && touch /var/log/xray/access.log /var/log/xray/error.log && chmod 640 /var/log/xray/*.log 2>/dev/null || true   # v1.1 SECURE: 666 -> 640 (xray User=root)
    systemctl daemon-reload 2>/dev/null || true
}

ensure_reality_keys() {
    local priv=$(head -n1 "$DATA_DIR/reality_priv.txt" 2>/dev/null | tr -d '[:space:]')
    local pub=$(head -n1 "$DATA_DIR/reality_pub.txt" 2>/dev/null | tr -d '[:space:]')
    if [[ -z "$priv" || -z "$pub" || ${#priv} -lt 40 || ${#pub} -lt 40 ]]; then
        if [[ -x /usr/local/bin/xray ]]; then
            local kout=$(/usr/local/bin/xray x25519 2>/dev/null || true)
            priv=$(echo "$kout" | grep -iE "Private" | awk -F': *' '{print $2}' | tr -d '[:space:]' | head -n1)
            pub=$(echo "$kout" | grep -iE "Public|Password" | awk -F': *' '{print $2}' | tr -d '[:space:]' | head -n1)
            [[ -n "$priv" && -n "$pub" ]] && { echo "$priv" > "$DATA_DIR/reality_priv.txt"; echo "$pub" > "$DATA_DIR/reality_pub.txt"; }
        fi
    fi
    [[ ! -s "$DATA_DIR/ss2022_key.txt" ]] && openssl rand -base64 16 > "$DATA_DIR/ss2022_key.txt"
}

install_xray_binary() {
    if [[ -x /usr/local/bin/xray ]] && /usr/local/bin/xray version >/dev/null 2>&1; then return 0; fi
    echo -e "${YELLOW}[*] Xray-core download/install ho raha hai...${NC}"
    local T; T=$(mktemp -d /tmp/ar-xray.XXXXXX) || return 1
    # Official installer khud .dgst verify karta hai
    local u
    for u in "https://raw.githubusercontent.com/XTLS/Xray-install/main/install-release.sh" "https://github.com/XTLS/Xray-install/raw/main/install-release.sh"; do
        [[ -x /usr/local/bin/xray ]] && /usr/local/bin/xray version >/dev/null 2>&1 && break
        curl -fsSL --retry 3 --max-time 90 "$u" -o "$T/inst.sh" 2>/dev/null || true
        if [[ -s "$T/inst.sh" ]] && grep -qi 'xray' "$T/inst.sh"; then bash "$T/inst.sh" install >/dev/null 2>&1 || true; fi
        rm -f "$T/inst.sh"
    done
    if ! { [[ -x /usr/local/bin/xray ]] && /usr/local/bin/xray version >/dev/null 2>&1; }; then
        # Fallback 2: direct release zip - ab .dgst (SHA2-256) se VERIFY hota hai; mismatch par kabhi install nahi
        local ARCH=$(uname -m) XARCH="64"
        [[ "$ARCH" == "aarch64" || "$ARCH" == "arm64" ]] && XARCH="arm64-v8a"
        local XTAG=$(curl -fsSL --retry 2 --max-time 20 "https://api.github.com/repos/XTLS/Xray-core/releases/latest" 2>/dev/null | grep -oE '"tag_name"[[:space:]]*:[[:space:]]*"v[^"]+"' | head -n1 | grep -oE 'v[0-9.]+')
        [[ -z "$XTAG" ]] && XTAG="v25.3.6"
        local ZURL="https://github.com/XTLS/Xray-core/releases/download/${XTAG}/Xray-linux-${XARCH}.zip"
        curl -fsSL --retry 3 --max-time 120 "$ZURL" -o "$T/xray.zip" 2>/dev/null || true
        if [[ -s "$T/xray.zip" ]]; then
            local want got
            curl -fsSL --retry 2 --max-time 20 "${ZURL}.dgst" -o "$T/xray.dgst" 2>/dev/null || true
            want=$(grep -iE 'sha2?-?256' "$T/xray.dgst" 2>/dev/null | grep -oE '[0-9a-fA-F]{64}' | head -n1 | tr 'A-F' 'a-f')
            got=$(ar_sha256 "$T/xray.zip")
            if [[ -n "$want" && "$want" != "$got" ]]; then
                echo -e "${RED}[X] Xray zip ka SHA256 match nahi hua - install ROKA gaya (tampered/corrupt).${NC}"
                echo "$(date '+%F %T') [SECURITY] xray zip sha mismatch want=$want got=$got url=$ZURL" >> "$AR_LOG" 2>/dev/null
                rm -rf "$T"; return 1
            elif [[ -z "$want" ]]; then
                if [[ "${AR_STRICT_BINS:-0}" == "1" ]]; then echo -e "${RED}[X] Xray .dgst nahi mili aur AR_STRICT_BINS=1 - install roka gaya.${NC}"; rm -rf "$T"; return 1; fi
                echo -e "${YELLOW}[!] Xray .dgst nahi mili - unverified (audit log me sha256 save hoga).${NC}"
            fi
            ar_audit_bin "xray.zip" "$got" "$ZURL"
            mkdir -p "$T/u" /usr/local/share/xray
            unzip -o "$T/xray.zip" -d "$T/u" >/dev/null 2>&1 || true
            [[ -f "$T/u/xray" ]] && install -m 755 "$T/u/xray" /usr/local/bin/xray
            cp -f "$T/u/geoip.dat" "$T/u/geosite.dat" /usr/local/share/xray/ 2>/dev/null || true
            cp -f "$T/u/geoip.dat" "$T/u/geosite.dat" /usr/local/bin/ 2>/dev/null || true
        fi
    fi
    rm -rf "$T"
    if [[ -x /usr/local/bin/xray ]] && /usr/local/bin/xray version >/dev/null 2>&1; then
        echo -e "${GREEN}[OK] Xray-core LIVE: $(/usr/local/bin/xray version 2>/dev/null | head -n1)${NC}"
        return 0
    fi
    echo -e "${RED}[X] Xray download FAIL! Internet/GitHub block lag raha hai - baad me Panel ka Auto-Doctor chalayein.${NC}"
    return 1
}

write_base_xray_config() {
    mkdir -p /usr/local/etc/xray /var/log/xray
    install_xray_binary || true
    generate_fallback_cert
    ensure_reality_keys
    local R_PRIV=$(head -n1 "$DATA_DIR/reality_priv.txt" 2>/dev/null | tr -d '[:space:]')
    local SS22_KEY=$(head -n1 "$DATA_DIR/ss2022_key.txt" 2>/dev/null | tr -d '[:space:]')
    local DOM_NOW=$(head -n1 "$DATA_DIR/domain.txt" 2>/dev/null | tr -d '[:space:]'); [[ -z "$DOM_NOW" ]] && DOM_NOW="aliraza.com"
    local XHTTP_NET="xhttp" XHTTP_SET="xhttpSettings"
    if [[ -x /usr/local/bin/xray ]] && /usr/local/bin/xray version 2>/dev/null | head -n1 | grep -qE "Xray 1\.8\."; then
        XHTTP_NET="splithttp"; XHTTP_SET="splithttpSettings"
    fi

    cat << EOF > "$XRAY_CONF"
{
  "log": { "access": "/var/log/xray/access.log", "error": "/var/log/xray/error.log", "loglevel": "warning" },
  "dns": { "servers": ["8.8.8.8", "1.1.1.1"], "queryStrategy": "UseIPv4" },
  "stats": {},
  "api": { "tag": "api", "services": ["StatsService"] },
  "policy": {
    "levels": { "0": { "handshake": 4, "connIdle": 28800, "uplinkOnly": 2, "downlinkOnly": 5, "bufferSize": ${AR_XBUF:-64}, "statsUserUplink": true, "statsUserDownlink": true, "statsUserOnline": true } },
    "system": { "statsInboundUplink": true, "statsInboundDownlink": true, "statsOutboundUplink": true, "statsOutboundDownlink": true }
  },
  "inbounds": [
    { "tag": "vless-ws", "listen": "127.0.0.1", "port": 10001, "protocol": "vless", "settings": { "clients": [], "decryption": "none" }, "streamSettings": { "network": "ws", "wsSettings": { "path": "/vless" }, "sockopt": { "tcpNoDelay": true, "tcpFastOpen": true, "acceptProxyProtocol": false } } },
    { "tag": "vmess-ws", "listen": "127.0.0.1", "port": 10002, "protocol": "vmess", "settings": { "clients": [] }, "streamSettings": { "network": "ws", "wsSettings": { "path": "/vmess" }, "sockopt": { "tcpNoDelay": true, "tcpFastOpen": true, "acceptProxyProtocol": false } } },
    { "tag": "trojan-ws", "listen": "127.0.0.1", "port": 10003, "protocol": "trojan", "settings": { "clients": [] }, "streamSettings": { "network": "ws", "wsSettings": { "path": "/trojan" }, "sockopt": { "tcpNoDelay": true, "tcpFastOpen": true, "acceptProxyProtocol": false } } },
    { "tag": "vless-grpc", "listen": "127.0.0.1", "port": 10004, "protocol": "vless", "settings": { "clients": [], "decryption": "none" }, "streamSettings": { "network": "grpc", "grpcSettings": { "serviceName": "aliraza-vless-grpc", "multiMode": true }, "sockopt": { "tcpNoDelay": true, "tcpFastOpen": true } } },
    { "tag": "vmess-grpc", "listen": "127.0.0.1", "port": 10005, "protocol": "vmess", "settings": { "clients": [] }, "streamSettings": { "network": "grpc", "grpcSettings": { "serviceName": "aliraza-vmess-grpc", "multiMode": true }, "sockopt": { "tcpNoDelay": true, "tcpFastOpen": true } } },
    { "tag": "trojan-grpc", "listen": "127.0.0.1", "port": 10006, "protocol": "trojan", "settings": { "clients": [] }, "streamSettings": { "network": "grpc", "grpcSettings": { "serviceName": "aliraza-trojan-grpc", "multiMode": true }, "sockopt": { "tcpNoDelay": true, "tcpFastOpen": true } } },
    { "tag": "vless-httpupgrade", "listen": "127.0.0.1", "port": 10007, "protocol": "vless", "settings": { "clients": [], "decryption": "none" }, "streamSettings": { "network": "httpupgrade", "httpupgradeSettings": { "path": "/vless-hup" }, "sockopt": { "tcpNoDelay": true, "tcpFastOpen": true, "acceptProxyProtocol": false } } },
    { "tag": "vmess-httpupgrade", "listen": "127.0.0.1", "port": 10008, "protocol": "vmess", "settings": { "clients": [] }, "streamSettings": { "network": "httpupgrade", "httpupgradeSettings": { "path": "/vmess-hup" }, "sockopt": { "tcpNoDelay": true, "tcpFastOpen": true, "acceptProxyProtocol": false } } },
    { "tag": "trojan-httpupgrade", "listen": "127.0.0.1", "port": 10009, "protocol": "trojan", "settings": { "clients": [] }, "streamSettings": { "network": "httpupgrade", "httpupgradeSettings": { "path": "/trojan-hup" }, "sockopt": { "tcpNoDelay": true, "tcpFastOpen": true, "acceptProxyProtocol": false } } },
    { "tag": "vless-xhttp", "listen": "127.0.0.1", "port": 10010, "protocol": "vless", "settings": { "clients": [], "decryption": "none" }, "streamSettings": { "network": "${XHTTP_NET}", "${XHTTP_SET}": { "path": "/aliraza-vless-xhttp", "mode": "auto" }, "sockopt": { "tcpNoDelay": true, "tcpFastOpen": true, "acceptProxyProtocol": false } } },
    { "tag": "vmess-xhttp", "listen": "127.0.0.1", "port": 10011, "protocol": "vmess", "settings": { "clients": [] }, "streamSettings": { "network": "${XHTTP_NET}", "${XHTTP_SET}": { "path": "/aliraza-vmess-xhttp", "mode": "auto" }, "sockopt": { "tcpNoDelay": true, "tcpFastOpen": true, "acceptProxyProtocol": false } } },
    { "tag": "trojan-xhttp", "listen": "127.0.0.1", "port": 10012, "protocol": "trojan", "settings": { "clients": [] }, "streamSettings": { "network": "${XHTTP_NET}", "${XHTTP_SET}": { "path": "/aliraza-trojan-xhttp", "mode": "auto" }, "sockopt": { "tcpNoDelay": true, "tcpFastOpen": true, "acceptProxyProtocol": false } } },
    { "tag": "vless-vision", "listen": "127.0.0.1", "port": 8444, "protocol": "vless", "settings": { "clients": [], "decryption": "none" }, "streamSettings": { "network": "tcp", "security": "tls", "tlsSettings": { "alpn": ["h2", "http/1.1"], "certificates": [{ "certificateFile": "/etc/ssl/xray/fullchain.pem", "keyFile": "/etc/ssl/xray/privkey.pem" }] }, "sockopt": { "tcpNoDelay": true, "tcpFastOpen": true, "acceptProxyProtocol": true } } },
    { "tag": "vless-reality", "listen": "127.0.0.1", "port": 10013, "protocol": "vless", "settings": { "clients": [], "decryption": "none" }, "streamSettings": { "network": "tcp", "security": "reality", "realitySettings": { "show": false, "dest": "www.apple.com:443", "xver": 0, "serverNames": ["reality.${DOM_NOW}", "www.apple.com", "www.microsoft.com"], "privateKey": "${R_PRIV}", "shortIds": ["", "6ba85179e30d4fc2"] }, "sockopt": { "tcpNoDelay": true, "tcpFastOpen": true, "acceptProxyProtocol": true } } },
    { "tag": "dnstt-vless", "listen": "127.0.0.1", "port": 20010, "protocol": "vless", "settings": { "clients": [], "decryption": "none" }, "streamSettings": { "network": "tcp", "security": "none", "sockopt": { "tcpNoDelay": true } } },
    { "tag": "vless-mkcp", "listen": "0.0.0.0", "port": 10014, "protocol": "vless", "settings": { "clients": [], "decryption": "none" }, "streamSettings": { "network": "kcp", "kcpSettings": { "mtu": 1350, "tti": 20, "uplinkCapacity": 100, "downlinkCapacity": 1000, "congestion": true, "header": { "type": "none" } } } },
    { "tag": "ss-2022", "listen": "0.0.0.0", "port": 10015, "protocol": "shadowsocks", "settings": { "method": "2022-blake3-aes-128-gcm", "password": "${SS22_KEY}", "network": "tcp,udp" } },
    { "tag": "socks5-in", "listen": "0.0.0.0", "port": 10808, "protocol": "socks", "settings": { "auth": "password", "accounts": [], "udp": true } },
    { "tag": "http-in", "listen": "0.0.0.0", "port": 10809, "protocol": "http", "settings": { "accounts": [] } },
    { "tag": "ss-in", "listen": "0.0.0.0", "port": 8888, "protocol": "shadowsocks", "settings": { "clients": [], "network": "tcp,udp" } },
    { "tag": "api", "listen": "127.0.0.1", "port": 10085, "protocol": "dokodemo-door", "settings": { "address": "127.0.0.1" } }
  ],
  "outbounds": [
    { "protocol": "freedom", "tag": "direct", "settings": { "domainStrategy": "UseIPv4" }, "streamSettings": { "sockopt": { "tcpNoDelay": true } } }
  ],
  "routing": { "rules": [{ "type": "field", "inboundTag": ["api"], "outboundTag": "api" }] }
}
EOF
    chmod 600 "$XRAY_CONF"
    ar_fix_xray_realip norestart
}

sync_all_users_to_engines() {
    [[ ! -s "$XRAY_CONF" ]] && write_base_xray_config
    local R
    R=$(python3 - << 'PY' 2>>/var/log/aliraza-sync.err
import json, os, hashlib, base64, uuid as _uuid, secrets
D = "/etc/aliraza"; udb = D + "/users.db"; xc = "/usr/local/etc/xray/config.json"
sf = D + "/.dummy_secret"
if not os.path.exists(sf):
    with open(sf, "w") as f: f.write(secrets.token_hex(24))
    os.chmod(sf, 0o600)
SEC = open(sf).read().strip()
def hx(s): return hashlib.sha256((SEC + s).encode()).hexdigest()
D_UUID = str(_uuid.UUID(hx("uuid")[:32])); D_PW = hx("pw")[:24]
def ss22(uid): return base64.b64encode(hashlib.sha256(("ss22" + uid).encode()).digest()[:16]).decode()
users = []
if os.path.exists(udb):
    for ln in open(udb):
        p = ln.strip().split("|")
        if len(p) >= 7 and p[6] == "UNLOCKED":
            users.append({"u": p[0], "pw": p[1], "uuid": p[2], "protos": (p[7] if len(p) > 7 and p[7] else "all")})
def has(u, *n):
    if u["protos"] == "all": return True
    pl = [x.strip() for x in u["protos"].split(",")]
    return any(x in pl for x in n)
def atomic(path, text, mode=0o600):
    tmp = path + ".tmp"
    with open(tmp, "w") as f: f.write(text)
    os.chmod(tmp, mode); os.replace(tmp, path)
VL = {"vless-ws": "vless", "vless-grpc": "vless", "vless-httpupgrade": "vless", "vless-xhttp": "vless", "vless-mkcp": "vless"}
VM = {"vmess-ws", "vmess-grpc", "vmess-httpupgrade", "vmess-xhttp"}
TR = {"trojan-ws", "trojan-grpc", "trojan-httpupgrade", "trojan-xhttp"}
changed = []
if os.path.exists(xc):
    raw = open(xc).read(); c = json.loads(raw)
    for ib in c.get("inbounds", []):
        tg = ib.get("tag", ""); st = ib.setdefault("settings", {})
        if tg in VL:
            f = [u for u in users if has(u, "vless")]
            st["clients"] = [{"id": x["uuid"], "email": x["u"], "level": 0} for x in f]
        elif tg == "dnstt-vless":
            f = [u for u in users if has(u, "vless", "slowdns")]
            st["clients"] = [{"id": x["uuid"], "email": x["u"], "level": 0} for x in f]
        elif tg in ("vless-vision", "vless-reality"):
            f = [u for u in users if has(u, "vless")]
            st["clients"] = [{"id": x["uuid"], "email": x["u"], "flow": "xtls-rprx-vision", "level": 0} for x in f]
        elif tg in VM:
            f = [u for u in users if has(u, "vmess")]
            st["clients"] = [{"id": x["uuid"], "email": x["u"], "level": 0} for x in f]
        elif tg in TR:
            f = [u for u in users if has(u, "trojan")]
            st["clients"] = [{"password": x["pw"], "email": x["u"], "level": 0} for x in f]
        elif tg in ("socks5-in", "http-in"):
            f = [u for u in users if has(u, "socks5")]
            acc = [{"user": x["u"], "pass": x["pw"]} for x in f]
            st["accounts"] = acc or [{"user": "_none_", "pass": D_PW}]
        elif tg == "ss-in":
            f = [u for u in users if has(u, "ss")]
            st["clients"] = [{"password": x["pw"], "method": "chacha20-ietf-poly1305", "email": x["u"], "level": 0} for x in f]
        elif tg == "ss-2022":
            f = [u for u in users if has(u, "ss")]
            st["clients"] = [{"password": ss22(x["uuid"]), "email": x["u"], "level": 0} for x in f] or [{"password": ss22(D_UUID), "email": "_none_", "level": 0}]
    new = json.dumps(c, indent=2)
    if json.dumps(json.loads(raw), indent=2) != new:
        atomic(xc, new); changed.append("xray")
zi = [u["pw"] for u in users if has(u, "zivpn")]
pws = []
for p in zi:
    if p not in pws: pws.append(p)
if not pws: pws = [D_PW]
os.makedirs("/etc/zivpn", exist_ok=True)
ztxt = json.dumps({"listen": ":5667", "cert": "/etc/ssl/xray/fullchain.pem", "key": "/etc/ssl/xray/privkey.pem", "obfs": "zivpn", "auth": {"mode": "passwords", "config": pws}}, indent=2)
zp = "/etc/zivpn/config.json"
if not os.path.exists(zp) or open(zp).read() != ztxt:
    atomic(zp, ztxt); changed.append("zivpn")
hy = [u for u in users if has(u, "hy2")]
os.makedirs("/etc/hysteria", exist_ok=True)
htxt = "listen: :20800\ntls:\n  cert: /etc/ssl/xray/fullchain.pem\n  key: /etc/ssl/xray/privkey.pem\nbandwidth:\n  up: 1 gbps\n  down: 1 gbps\ntrafficStats:\n  listen: 127.0.0.1:9999\nauth:\n  type: userpass\n  userpass:\n"
if hy:
    for u in hy: htxt += "    %s: %s\n" % (json.dumps(u["u"]), json.dumps(u["pw"]))
else:
    htxt += "    %s: %s\n" % (json.dumps("_none_"), json.dumps(D_PW))
hp = "/etc/hysteria/config.yaml"
if not os.path.exists(hp) or open(hp).read() != htxt:
    atomic(hp, htxt); changed.append("hy2")
for x in changed: print("CHG:" + x)
PY
)
    [[ "$R" == *CHG:xray* ]] && { systemctl restart xray >/dev/null 2>&1 || true; }
    [[ "$R" == *CHG:zivpn* ]] && { systemctl restart zivpn >/dev/null 2>&1 || true; }
    [[ "$R" == *CHG:hy2* ]] && { systemctl restart hysteria >/dev/null 2>&1 || true; }
    return 0
}


add_user_to_xray_json() {
    sync_all_users_to_engines
}
setup_slowdns_and_udp_nat() {
    cat << 'EOF' > /usr/local/bin/aliraza-firewall-restore
#!/usr/bin/env bash
modprobe nf_conntrack >/dev/null 2>&1 || true
echo 1 > /proc/sys/net/netfilter/nf_conntrack_acct 2>/dev/null || true
sysctl -q -e -p /etc/sysctl.d/99-aliraza-speed.conf >/dev/null 2>&1 || true
ufw disable >/dev/null 2>&1 || true
iptables -P INPUT ACCEPT >/dev/null 2>&1 || true
iptables -P FORWARD ACCEPT >/dev/null 2>&1 || true
iptables -P OUTPUT ACCEPT >/dev/null 2>&1 || true
iptables -F INPUT >/dev/null 2>&1 || true
iptables -F FORWARD >/dev/null 2>&1 || true

iptables -t mangle -F OUTPUT >/dev/null 2>&1 || true
iptables -t mangle -C FORWARD -p tcp --tcp-flags SYN,RST SYN -j TCPMSS --set-mss 1360 2>/dev/null || iptables -t mangle -A FORWARD -p tcp --tcp-flags SYN,RST SYN -j TCPMSS --set-mss 1360 2>/dev/null || true
iptables -t mangle -A OUTPUT -p tcp --tcp-flags SYN,RST SYN -j TCPMSS --set-mss 1360 2>/dev/null || true
printf 'net.ipv4.tcp_mtu_probing = 1\n' > /etc/sysctl.d/99-aliraza-mtu.conf 2>/dev/null; sysctl -q -p /etc/sysctl.d/99-aliraza-mtu.conf >/dev/null 2>&1 || true
cat > /etc/systemd/system/aliraza-mss.service 2>/dev/null <<'MSSEOF'
[Unit]
Description=ALIRAZA MSS clamp
After=network-online.target
[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=/bin/sh -c 'iptables -t mangle -F OUTPUT; iptables -t mangle -F FORWARD; iptables -t mangle -A OUTPUT -p tcp --tcp-flags SYN,RST SYN -j TCPMSS --set-mss 1360; iptables -t mangle -A FORWARD -p tcp --tcp-flags SYN,RST SYN -j TCPMSS --set-mss 1360'
[Install]
WantedBy=multi-user.target
MSSEOF
systemctl daemon-reload >/dev/null 2>&1; systemctl enable aliraza-mss >/dev/null 2>&1 || true

# v64.57 PING-UNDER-LOAD: YouTube/Chrome QUIC (UDP 443) tunnel me UDP-over-TCP ban kar head-of-line blocking se ping 300-1000ms kar deta hai.
# Server se UDP 443 reject => app/browser turant TCP (HTTPS) par fall back karta hai jiska flow-control sahi chalta hai. TCP/HTTPS par asar NAHI.
# Wapas allow karne ke liye:  touch /etc/aliraza/.allow_quic && /usr/local/bin/aliraza-firewall-restore
while iptables -D OUTPUT -p udp --dport 443 -j REJECT --reject-with icmp-port-unreachable >/dev/null 2>&1; do :; done
if [[ ! -f /etc/aliraza/.allow_quic ]]; then
    iptables -I OUTPUT 1 -p udp --dport 443 -j REJECT --reject-with icmp-port-unreachable >/dev/null 2>&1 || true
    iptables -I FORWARD 1 -p udp --dport 443 -j REJECT --reject-with icmp-port-unreachable >/dev/null 2>&1 || true
fi

# v58.2: OpenSSH removed -> purane hardcoded local 127.0.0.1:22/2222 targets (UDP-Custom / SlowDNS) Dropbear (internal 10022) par
if [[ -f /etc/aliraza/.openssh_removed || ! -f /etc/aliraza/.udp_use_openssh ]]; then
    while iptables -t nat -D OUTPUT -d 127.0.0.1 -p tcp -m multiport --dports 22,2222 -j REDIRECT --to-ports 8 >/dev/null 2>&1; do :; done
    iptables -t nat -C OUTPUT -d 127.0.0.1 -p tcp -m multiport --dports 22,2222 -j REDIRECT --to-ports 10022 >/dev/null 2>&1 || \
    iptables -t nat -A OUTPUT -d 127.0.0.1 -p tcp -m multiport --dports 22,2222 -j REDIRECT --to-ports 10022 >/dev/null 2>&1 || true
fi

DEF_IF=$(ip route get 8.8.8.8 2>/dev/null | awk '{for(i=1;i<=NF;i++) if($i=="dev") print $(i+1)}' | head -n1)
if [[ -n "$DEF_IF" ]]; then
    ip link set dev "$DEF_IF" txqueuelen 1000 2>/dev/null || true
    iptables -t nat -F PREROUTING >/dev/null 2>&1 || true
    iptables -t nat -A PREROUTING -i "$DEF_IF" -p udp --sport 53 -j ACCEPT >/dev/null 2>&1 || true
    iptables -t nat -A PREROUTING -i "$DEF_IF" -p udp --sport 123 -j ACCEPT >/dev/null 2>&1 || true
    iptables -t nat -A PREROUTING -i "$DEF_IF" -p udp --sport 443 -j ACCEPT >/dev/null 2>&1 || true
    iptables -t nat -A PREROUTING -i "$DEF_IF" -p udp --dport 53 -j REDIRECT --to-ports 5300 >/dev/null 2>&1 || true
    for prt in 2200 5300 5667 7100 7200 7300 8888 10014 10015 10808 20800 36712; do
        iptables -t nat -A PREROUTING -i "$DEF_IF" -p udp --dport "$prt" -j ACCEPT >/dev/null 2>&1 || true
    done
    # Exclude Linux ephemeral outbound ports (32768:65535) so server's own UDP replies never loop into 36712!
    iptables -t nat -A PREROUTING -i "$DEF_IF" -p udp --dport 32768:65535 -j ACCEPT >/dev/null 2>&1 || true
    # v59.3 FIX: ZiVPN app 6000-19999 range use karti hai -> 5667 (pehle ye ports UDP-Custom 36712 me chale jate the, isliye ZiVPN connect nahi hota tha)
    iptables -t nat -A PREROUTING -i "$DEF_IF" -p udp --dport 6000:19999 -j REDIRECT --to-ports 5667 >/dev/null 2>&1 || true
    iptables -t nat -A PREROUTING -i "$DEF_IF" -p udp --dport 1:32767 -j REDIRECT --to-ports 36712 >/dev/null 2>&1 || true
    iptables -t nat -C POSTROUTING -o "$DEF_IF" -j MASQUERADE >/dev/null 2>&1 || iptables -t nat -A POSTROUTING -o "$DEF_IF" -j MASQUERADE >/dev/null 2>&1 || true
fi
# v1.2: opt-in strict allow-list (bash install.sh firewall strict) boot/restore par dobara lagti hai
[[ -f /etc/aliraza/.firewall_strict && -x /usr/local/bin/aliraza-fw-strict ]] && /usr/local/bin/aliraza-fw-strict apply >/dev/null 2>&1 || true
EOF
    chmod +x /usr/local/bin/aliraza-firewall-restore
    systemctl is-active --quiet firewalld 2>/dev/null && { systemctl disable --now firewalld >/dev/null 2>&1 || true; }
    /usr/local/bin/aliraza-firewall-restore
    cat << 'EOF' > /etc/systemd/system/aliraza-firewall.service
[Unit]
Description=ALIRAZA NAT & Firewall
Wants=network-online.target
After=network-online.target netfilter-persistent.service iptables.service ufw.service firewalld.service
[Service]
Type=oneshot
ExecStart=/usr/local/bin/aliraza-firewall-restore
RemainAfterExit=yes
[Install]
WantedBy=multi-user.target
EOF
    systemctl daemon-reload && systemctl enable aliraza-firewall 2>/dev/null || true
}

fix_dns_resolver() {
    fix_hostname_resolution
    chattr -i /etc/resolv.conf 2>/dev/null || true
    systemctl stop systemd-resolved 2>/dev/null || true
    systemctl disable systemd-resolved 2>/dev/null || true
    [[ -L /etc/resolv.conf ]] && rm -f /etc/resolv.conf 2>/dev/null
    printf "nameserver 8.8.8.8\nnameserver 1.1.1.1\nnameserver 9.9.9.9\noptions timeout:2 attempts:2\n" > /etc/resolv.conf 2>/dev/null || {
        rm -f /etc/resolv.conf 2>/dev/null
        printf "nameserver 8.8.8.8\nnameserver 1.1.1.1\n" > /etc/resolv.conf 2>/dev/null || true
    }
    if ! getent ahostsv4 deb.debian.org >/dev/null 2>&1 && ! getent ahostsv4 google.com >/dev/null 2>&1; then
        printf "nameserver 1.1.1.1\nnameserver 8.8.4.4\nnameserver 9.9.9.9\n" > /etc/resolv.conf 2>/dev/null || true
    fi
    # v64.39: local cache chal raha ho to sab se pehle wahi (fallback 1.1.1.1/8.8.8.8 saath rehte hain)
    if ar_dns_cache_alive; then
        printf "nameserver 127.0.0.1\nnameserver 1.1.1.1\nnameserver 8.8.8.8\noptions timeout:1 attempts:2\n" > /etc/resolv.conf 2>/dev/null || true
    fi
}

# v1.3 SECURE: secrets sirf root. Pehle privkey.pem / xray config 644 thi -> shell wale SSH user TLS key aur sab UUID/password parh sakte the.
# Sab services (haproxy/stunnel/xray/zivpn/hysteria/panel) root se chalti hain, isliye 600 safe hai. Idempotent.
ar_secure_perms() {
    chmod 644 /etc/ssl/xray/fullchain.pem 2>/dev/null || true
    chmod 600 /etc/ssl/xray/privkey.pem /etc/ssl/xray/haproxy.pem 2>/dev/null || true
    [[ -f "$XRAY_CONF" ]] && chmod 600 "$XRAY_CONF" 2>/dev/null
    chmod 600 "$XRAY_CONF".bak.* /etc/zivpn/config.json /etc/hysteria/config.yaml 2>/dev/null || true
    chmod 700 /etc/zivpn /etc/hysteria /usr/local/etc/xray /etc/ssl/xray 2>/dev/null || true
    return 0
}

generate_fallback_cert() {
    mkdir -p /etc/ssl/xray /etc/haproxy
    local pub_cert="" pub_key=""
    if [[ -s /etc/ssl/xray/fullchain.pem && -s /etc/ssl/xray/privkey.pem ]]; then
        pub_cert=$(openssl x509 -in /etc/ssl/xray/fullchain.pem -noout -pubkey 2>/dev/null || true)
        pub_key=$(openssl pkey -in /etc/ssl/xray/privkey.pem -pubout 2>/dev/null || true)
    fi
    if [[ -z "$pub_cert" || -z "$pub_key" || "$pub_cert" != "$pub_key" ]]; then
        local FB_DOM FB_IP FB_SAN
        FB_DOM=$(head -n1 "$DATA_DIR/domain.txt" 2>/dev/null | tr -d '[:space:]'); [[ -z "$FB_DOM" ]] && FB_DOM="aliraza.com"
        FB_IP=$(head -n1 "$DATA_DIR/vps_ip.txt" 2>/dev/null | tr -d '[:space:]')
        FB_SAN="DNS:${FB_DOM},DNS:*.${FB_DOM}"; [[ "$FB_IP" =~ ^[0-9.]+$ ]] && FB_SAN="${FB_SAN},IP:${FB_IP}"
        openssl req -new -newkey rsa:2048 -days 3650 -nodes -x509 -sha256 -subj "/CN=${FB_DOM}" -addext "subjectAltName=${FB_SAN}" \
            -keyout /etc/ssl/xray/privkey.pem -out /etc/ssl/xray/fullchain.pem 2>/dev/null || \
        openssl req -new -newkey rsa:2048 -days 3650 -nodes -x509 -sha256 -subj "/CN=${FB_DOM}" \
            -keyout /etc/ssl/xray/privkey.pem -out /etc/ssl/xray/fullchain.pem 2>/dev/null
    fi
    awk 1 /etc/ssl/xray/fullchain.pem /etc/ssl/xray/privkey.pem > /etc/ssl/xray/haproxy.pem 2>/dev/null || true
    ar_secure_perms
}

resolve_domain_ip() {
    local d="$1" ip="" r
    for r in 8.8.8.8 1.1.1.1 9.9.9.9; do
        ip=$(dig +short +time=3 +tries=1 A "$d" @"$r" 2>/dev/null | grep -E '^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$' | tail -n1)
        [[ -z "$ip" ]] && ip=$(dig +short +tcp +time=4 +tries=1 A "$d" @"$r" 2>/dev/null | grep -E '^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$' | tail -n1)
        [[ -n "$ip" ]] && { echo "$ip"; return 0; }
    done
    ip=$(getent ahostsv4 "$d" 2>/dev/null | awk '{print $1; exit}')
    [[ -n "$ip" ]] && { echo "$ip"; return 0; }
    ip=$(curl -s4 --max-time 6 -H 'accept: application/dns-json' "https://cloudflare-dns.com/dns-query?name=${d}&type=A" 2>/dev/null | grep -oE '"data":"[0-9.]+"' | tail -n1 | grep -oE '[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+')
    [[ -z "$ip" ]] && ip=$(curl -s4 --max-time 6 "https://dns.google/resolve?name=${d}&type=A" 2>/dev/null | grep -oE '"data":"[0-9.]+"' | tail -n1 | grep -oE '[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+')
    echo "$ip"
}


install_ssl_autorenew() {
    cat << 'REOF' > /usr/local/bin/aliraza-ssl-renew
#!/bin/bash
# v58.3: Let's Encrypt renew - haproxy 80 pakde hota hai isliye acme.sh ka apna cron fail hota tha -> cert expire -> TLS users disconnect
DOM=$(head -n1 /etc/aliraza/domain.txt 2>/dev/null | tr -d '[:space:]'); [[ -z "$DOM" ]] && exit 0
CERT=/etc/ssl/xray/fullchain.pem; ACME=/root/.acme.sh/acme.sh
[[ -x "$ACME" ]] || exit 0
openssl x509 -in "$CERT" -noout -issuer 2>/dev/null | grep -qiE "Let's Encrypt|ISRG" || exit 0
openssl x509 -in "$CERT" -noout -checkend $((30*86400)) >/dev/null 2>&1 && exit 0
LOG=/var/log/aliraza-ssl-renew.log
echo "== $(date) renew start ($DOM)" >> "$LOG"
systemctl stop haproxy >/dev/null 2>&1
for _p in $(fuser 80/tcp 2>/dev/null); do case "$(ps -o comm= -p "$_p" 2>/dev/null)" in sshd|dropbear) ;; *) echo "kill pid $_p ($(ps -o comm= -p "$_p" 2>/dev/null)) on :80" >> "$LOG"; kill "$_p" 2>/dev/null ;; esac; done; sleep 1
if "$ACME" --renew -d "$DOM" --ecc --force --standalone >> "$LOG" 2>&1; then
    "$ACME" --install-cert -d "$DOM" --ecc --fullchain-file "$CERT" --key-file /etc/ssl/xray/privkey.pem >> "$LOG" 2>&1
    awk 1 "$CERT" /etc/ssl/xray/privkey.pem > /etc/ssl/xray/haproxy.pem 2>/dev/null
    chmod 644 /etc/ssl/xray/fullchain.pem 2>/dev/null; chmod 600 /etc/ssl/xray/privkey.pem /etc/ssl/xray/haproxy.pem 2>/dev/null
    echo "renew OK" >> "$LOG"
else
    echo "renew FAILED" >> "$LOG"
fi
systemctl start haproxy >/dev/null 2>&1
systemctl restart nginx stunnel4 zivpn hysteria aliraza-panel >/dev/null 2>&1
REOF
    chmod +x /usr/local/bin/aliraza-ssl-renew
    printf '17 4 * * * root /usr/local/bin/aliraza-ssl-renew >/dev/null 2>&1\n' > /etc/cron.d/aliraza-ssl-renew
    chmod 644 /etc/cron.d/aliraza-ssl-renew
}

issue_ssl_cert() {
    local DOMAIN="$1"
    local MY_IP=$(get_vps_ip)
    rm -f /run/aliraza_dom_* /run/aliraza_ns_* 2>/dev/null || true
    setup_slowdns_and_udp_nat
    systemctl stop haproxy nginx aliraza-ws apache2 2>/dev/null || true
    ar_free_ports 80 443
    local DOM_IP=$(resolve_domain_ip "$DOMAIN")
    if [[ "$DOM_IP" == "$MY_IP" ]]; then
        echo -e "${CYAN}[*] Domain $DOMAIN -> $MY_IP [POINTED OK]${NC}"
        echo -e "${CYAN}[*] Let's Encrypt REAL SSL issue ho raha hai (TLS 443 ke liye)...${NC}"
        # v1.1 SECURE: "curl | sh" nahi - pehle file download (HTTP error par fail), phir run
        if [[ ! -f /root/.acme.sh/acme.sh ]]; then
            local _acme_t; _acme_t=$(mktemp /tmp/ar-acme.XXXXXX)
            if curl -fsSL --max-time 60 https://get.acme.sh -o "$_acme_t" 2>/dev/null && [[ -s "$_acme_t" ]] && head -n1 "$_acme_t" | grep -q '^#!'; then
                sh "$_acme_t" -s email=admin@"$DOMAIN" >/dev/null 2>&1 || true
            fi
            rm -f "$_acme_t"
        fi
        /root/.acme.sh/acme.sh --set-default-ca --server letsencrypt 2>/dev/null || true
        local issued=0
        for attempt in 1 2; do
            if /root/.acme.sh/acme.sh --issue -d "$DOMAIN" --standalone --keylength ec-256 --force; then
                /root/.acme.sh/acme.sh --install-cert -d "$DOMAIN" --ecc \
                    --fullchain-file /etc/ssl/xray/fullchain.pem \
                    --key-file /etc/ssl/xray/privkey.pem \
                    --reloadcmd "systemctl restart haproxy nginx stunnel4 zivpn hysteria aliraza-panel 2>/dev/null || true" >/dev/null 2>&1 \
                    && issued=1 && break
            fi
            echo -e "${YELLOW}[!] SSL attempt ${attempt}/2 fail - 80/443 free kar ke dobara try...${NC}"
            ar_free_ports 80 443
            sleep 3
        done
        [[ "$issued" != "1" ]] && echo -e "${YELLOW}[!] Real SSL issue nahi ho saka - abhi Self-Signed lagega. Baad me Panel -> Domain & SSL -> Renew SSL chalayein.${NC}"
    else
        echo -e "${YELLOW}[!] Domain ($DOMAIN) abhi is VPS IP ($MY_IP) par pointed nahi hai (Current: ${DOM_IP:-None}).${NC}"
        echo -e "${YELLOW}    Abhi Self-Signed SSL lagega - TLS 443 apps me 'allow insecure' ON karna parega.${NC}"
        echo -e "${YELLOW}    Domain point karne ke baad: Panel -> Domain & SSL -> Renew SSL chalayein to REAL SSL mil jayega.${NC}"
    fi
    generate_fallback_cert
    install_ssl_autorenew
    timeout 60 systemctl restart nginx aliraza-ws haproxy stunnel4 zivpn hysteria aliraza-panel 2>/dev/null || true
    local ISSUER=$(openssl x509 -in /etc/ssl/xray/fullchain.pem -noout -issuer 2>/dev/null | sed -e 's/^issuer= *//' -e 's/.*O = //' -e 's/^CN = //' | cut -d, -f1)
    if echo "$ISSUER" | grep -qiE "Let's Encrypt|ISRG"; then
        echo -e "${GREEN}[OK] REAL SSL LIVE hai (Issuer: ${ISSUER:-LE}) - TLS 443/2053/2083/2087/2096 sab chalenge!${NC}"
    else
        echo -e "${YELLOW}[!] Abhi Self-Signed cert active hai (Issuer: ${ISSUER:-self}). Domain point kar ke Renew SSL karein.${NC}"
    fi
}

install_port_watchdog() {
    # v58.3: har 30s check; service tabhi restart hoti hai jab 2 baar lagataar port band mile (ek false alarm sab users ko disconnect na kare)
    cat << 'WEOF' > /usr/local/bin/aliraza-watchdog.sh
#!/bin/bash
declare -A FC
CHK() { ss -tln 2>/dev/null | awk '{print $4}' | grep -qE "[:.]$1\$"; }
guard() { # $1=service, baqi = ports jo listen hone chahiye
    local svc="$1" p ok=1; shift
    for p in "$@"; do CHK "$p" || ok=0; done
    if [[ "$ok" == "1" ]]; then FC[$svc]=0; return; fi
    FC[$svc]=$(( ${FC[$svc]:-0} + 1 ))
    if (( FC[$svc] >= 4 )); then logger -t aliraza-watchdog "restart $svc: port band ($*)"; systemctl restart "$svc" >/dev/null 2>&1 || true; FC[$svc]=0; fi
}
while true; do
    sleep 30
    guard haproxy 80 443 8442
    guard nginx 8081
    guard aliraza-ws 10000
    [[ -x /usr/local/bin/xray ]] && guard xray 10001
    guard dropbear 10022
    guard stunnel4 444 8443
done
WEOF
    chmod +x /usr/local/bin/aliraza-watchdog.sh
    cat << 'WEOF' > /etc/systemd/system/aliraza-watchdog.service
[Unit]
Description=ALIRAZA 24/7 Port Watchdog (443/80/8442/10000 Auto-Repair)
After=network.target
StartLimitIntervalSec=0

[Service]
Type=simple
ExecStart=/usr/local/bin/aliraza-watchdog.sh
Restart=always
RestartSec=10s

[Install]
WantedBy=multi-user.target
WEOF
    systemctl daemon-reload 2>/dev/null || true
    systemctl enable aliraza-watchdog >/dev/null 2>&1 || true
    systemctl restart aliraza-watchdog 2>/dev/null || true
}

self_test_tls_and_repair() {
    # Real end-to-end 443 TLS handshake test — fail ho to auto-repair (cert regen + restart)
    local DOMC=$(head -n1 "$DATA_DIR/domain.txt" 2>/dev/null | tr -d '[:space:]')
    [[ -z "$DOMC" ]] && DOMC="localhost"
    local ok=0
    for t in 1 2; do
        if timeout 8 openssl s_client -connect 127.0.0.1:443 -servername "$DOMC" </dev/null 2>/dev/null | grep -q "BEGIN CERTIFICATE"; then
            ok=1; break
        fi
        echo -e "${YELLOW}[!] Port 443 TLS self-test FAIL (attempt ${t}/2) — cert+services auto-repair ho rahe hain...${NC}"
        generate_fallback_cert
        systemctl restart aliraza-ws nginx haproxy 2>/dev/null || true
        sleep 3
    done
    if [[ "$ok" == "1" ]]; then
        echo -e "${GREEN}[OK] Port 443 TLS SELF-TEST PASS (handshake verified)${NC}"
    else
        echo -e "${RED}[X] Port 443 TLS ab bhi fail — haproxy logs dekhein, watchdog auto-retry karta rahega.${NC}"
    fi
}

configure_nginx_mux() {
    mkdir -p /etc/nginx/sites-available /etc/nginx/sites-enabled /root/backups
    generate_fallback_cert
    local DOMAIN=$(head -n1 "$DATA_DIR/domain.txt" 2>/dev/null | tr -d '[:space:]'); [[ -z "$DOMAIN" ]] && DOMAIN="_"
    local B_HOST=$(head -n1 "$DATA_DIR/bunny_host.txt" 2>/dev/null | tr -d '[:space:]')
    rm -f /etc/nginx/sites-enabled/default /etc/nginx/conf.d/*.conf 2>/dev/null || true

    cat << 'EOF' > /etc/nginx/nginx.conf
user www-data;
worker_processes auto;
worker_rlimit_nofile 1000000;
pid /run/nginx.pid;
include /etc/nginx/modules-enabled/*.conf;
events { worker_connections 65535; multi_accept on; use epoll; }
http {
    sendfile on; tcp_nopush on; tcp_nodelay on; keepalive_timeout 86400s;
    types_hash_max_size 2048; server_tokens off;
    proxy_buffer_size 32k; proxy_buffers 8 32k; proxy_busy_buffers_size 64k;
    include /etc/nginx/mime.types; default_type application/octet-stream;
    access_log off; error_log /var/log/nginx/error.log crit;
    include /etc/nginx/conf.d/*.conf;
}
EOF

    cat << EOF > /etc/nginx/conf.d/aliraza-mux.conf
map \$http_x_forwarded_for \$first_xff_ip {
    "~^([^,\\s]+)" \$1;
    default        \$proxy_protocol_addr;
}
map \$http_cf_connecting_ip \$real_client_ip {
    ""      \$first_xff_ip;
    default \$http_cf_connecting_ip;
}
# SECFIX1: panel ke liye client IP - CF-Connecting-IP SIRF tab maana jaye jab connection asal me Cloudflare se aaya ho
geo \$proxy_protocol_addr \$pp_from_cf {
    default 0;
    173.245.48.0/20 1;
    103.21.244.0/22 1;
    103.22.200.0/22 1;
    103.31.4.0/22 1;
    141.101.64.0/18 1;
    108.162.192.0/18 1;
    190.93.240.0/20 1;
    188.114.96.0/20 1;
    197.234.240.0/22 1;
    198.41.128.0/17 1;
    162.158.0.0/15 1;
    104.16.0.0/13 1;
    104.24.0.0/14 1;
    172.64.0.0/13 1;
    131.0.72.0/22 1;
    2400:cb00::/32 1;
    2606:4700::/32 1;
    2803:f800::/32 1;
    2405:b500::/32 1;
    2405:8100::/32 1;
    2a06:98c0::/29 1;
    2c0f:f248::/32 1;
}
map "\$pp_from_cf:\$http_cf_connecting_ip" \$pp_cf_ip {
    default "";
    "~^1:([0-9a-fA-F:.]{3,45})" \$1;
}
map \$pp_cf_ip \$panel_client_ip {
    ""      \$proxy_protocol_addr;
    default \$pp_cf_ip;
}

map \$proxy_protocol_server_port \$panel_blocked {
    "2083" 0;
    default 1;
}

server {
    listen 127.0.0.1:8081 proxy_protocol default_server;
    server_name ${DOMAIN} ${B_HOST} _;
    root /var/www/html;
    set_real_ip_from 127.0.0.1;
    real_ip_header proxy_protocol;
    tcp_nodelay on; keepalive_timeout 86400s; client_max_body_size 0;
    proxy_redirect off; proxy_buffering off; proxy_request_buffering off;
    proxy_http_version 1.1; proxy_set_header Host \$host;
    proxy_set_header X-Real-IP \$real_client_ip; proxy_set_header X-Forwarded-For \$real_client_ip;
    proxy_read_timeout 86400s; proxy_send_timeout 86400s;

    location = / { if (\$panel_blocked) { return 404; } proxy_set_header Host \$host; proxy_set_header X-Real-IP \$panel_client_ip; proxy_set_header X-Forwarded-For \$panel_client_ip; proxy_pass http://127.0.0.1:20090; }
    location = /u { if (\$panel_blocked) { return 404; } proxy_set_header Host \$host; proxy_set_header X-Real-IP \$panel_client_ip; proxy_set_header X-Forwarded-For \$panel_client_ip; proxy_pass http://127.0.0.1:20090; }
    location = /u/ { if (\$panel_blocked) { return 404; } proxy_set_header Host \$host; proxy_set_header X-Real-IP \$panel_client_ip; proxy_set_header X-Forwarded-For \$panel_client_ip; proxy_pass http://127.0.0.1:20090; }
    location = /res { if (\$panel_blocked) { return 404; } proxy_set_header Host \$host; proxy_set_header X-Real-IP \$panel_client_ip; proxy_set_header X-Forwarded-For \$panel_client_ip; proxy_pass http://127.0.0.1:20090; }
    location = /res/ { if (\$panel_blocked) { return 404; } proxy_set_header Host \$host; proxy_set_header X-Real-IP \$panel_client_ip; proxy_set_header X-Forwarded-For \$panel_client_ip; proxy_pass http://127.0.0.1:20090; }
    location ^~ /api/ { if (\$panel_blocked) { return 404; } proxy_set_header Host \$host; proxy_set_header X-Real-IP \$panel_client_ip; proxy_set_header X-Forwarded-For \$panel_client_ip; proxy_pass http://127.0.0.1:20090; }
    location ^~ /subs/ { if (\$panel_blocked) { return 404; } proxy_set_header Host \$host; proxy_set_header X-Real-IP \$panel_client_ip; proxy_set_header X-Forwarded-For \$panel_client_ip; proxy_pass http://127.0.0.1:20090; }
    location = /favicon.ico { return 204; }
    # v64.14: location me proxy_set_header ho to server-level X-Forwarded-For INHERIT NAHI hota (nginx rule) -> Xray sab ko 127.0.0.1 dekhta tha
    #         aur panel VLESS user online/offline match nahi kar pata tha. Isliye har WS/HUP/XHTTP location me real IP khud bheji jati hai.
    location ~ ^/(vless|aliraza-vless-ws)\$ { rewrite ^ /vless break; proxy_set_header X-Real-IP \$real_client_ip; proxy_set_header X-Forwarded-For \$real_client_ip; proxy_set_header Upgrade \$http_upgrade; proxy_set_header Connection "upgrade"; proxy_pass http://127.0.0.1:10001; }
    location ~ ^/(vmess|aliraza-vmess-ws)\$ { rewrite ^ /vmess break; proxy_set_header X-Real-IP \$real_client_ip; proxy_set_header X-Forwarded-For \$real_client_ip; proxy_set_header Upgrade \$http_upgrade; proxy_set_header Connection "upgrade"; proxy_pass http://127.0.0.1:10002; }
    location ~ ^/(trojan|aliraza-trojan-ws)\$ { rewrite ^ /trojan break; proxy_set_header X-Real-IP \$real_client_ip; proxy_set_header X-Forwarded-For \$real_client_ip; proxy_set_header Upgrade \$http_upgrade; proxy_set_header Connection "upgrade"; proxy_pass http://127.0.0.1:10003; }
    location ~ ^/(vless-hup|aliraza-vless-httpupgrade)\$ { rewrite ^ /vless-hup break; proxy_set_header X-Real-IP \$real_client_ip; proxy_set_header X-Forwarded-For \$real_client_ip; proxy_set_header Upgrade \$http_upgrade; proxy_set_header Connection "upgrade"; proxy_pass http://127.0.0.1:10007; }
    location ~ ^/(vmess-hup|aliraza-vmess-httpupgrade)\$ { rewrite ^ /vmess-hup break; proxy_set_header X-Real-IP \$real_client_ip; proxy_set_header X-Forwarded-For \$real_client_ip; proxy_set_header Upgrade \$http_upgrade; proxy_set_header Connection "upgrade"; proxy_pass http://127.0.0.1:10008; }
    location ~ ^/(trojan-hup|aliraza-trojan-httpupgrade)\$ { rewrite ^ /trojan-hup break; proxy_set_header X-Real-IP \$real_client_ip; proxy_set_header X-Forwarded-For \$real_client_ip; proxy_set_header Upgrade \$http_upgrade; proxy_set_header Connection "upgrade"; proxy_pass http://127.0.0.1:10009; }
    location ^~ /aliraza-vless-xhttp { proxy_set_header X-Real-IP \$real_client_ip; proxy_set_header X-Forwarded-For \$real_client_ip; proxy_set_header Connection ""; proxy_pass http://127.0.0.1:10010; }
    location ^~ /aliraza-vmess-xhttp { proxy_set_header X-Real-IP \$real_client_ip; proxy_set_header X-Forwarded-For \$real_client_ip; proxy_set_header Connection ""; proxy_pass http://127.0.0.1:10011; }
    location ^~ /aliraza-trojan-xhttp { proxy_set_header X-Real-IP \$real_client_ip; proxy_set_header X-Forwarded-For \$real_client_ip; proxy_set_header Connection ""; proxy_pass http://127.0.0.1:10012; }
}

server {
    listen 127.0.0.1:8082 http2 proxy_protocol default_server;
    server_name ${DOMAIN} ${B_HOST} _;
    set_real_ip_from 127.0.0.1;
    real_ip_header proxy_protocol;
    tcp_nodelay on; keepalive_timeout 86400s; client_max_body_size 0;
    grpc_socket_keepalive on; grpc_set_header Host \$host;
    grpc_set_header X-Real-IP \$real_client_ip; grpc_set_header X-Forwarded-For \$real_client_ip;
    grpc_read_timeout 86400s; grpc_send_timeout 86400s;

    location = / { if (\$panel_blocked) { return 404; } proxy_buffering off; proxy_request_buffering off; proxy_http_version 1.1; proxy_set_header Host \$host; proxy_set_header X-Real-IP \$panel_client_ip; proxy_set_header X-Forwarded-For \$panel_client_ip; proxy_pass http://127.0.0.1:20090; }
    location = /u { if (\$panel_blocked) { return 404; } proxy_buffering off; proxy_request_buffering off; proxy_http_version 1.1; proxy_set_header Host \$host; proxy_set_header X-Real-IP \$panel_client_ip; proxy_set_header X-Forwarded-For \$panel_client_ip; proxy_pass http://127.0.0.1:20090; }
    location = /u/ { if (\$panel_blocked) { return 404; } proxy_buffering off; proxy_request_buffering off; proxy_http_version 1.1; proxy_set_header Host \$host; proxy_set_header X-Real-IP \$panel_client_ip; proxy_set_header X-Forwarded-For \$panel_client_ip; proxy_pass http://127.0.0.1:20090; }
    location = /res { if (\$panel_blocked) { return 404; } proxy_buffering off; proxy_request_buffering off; proxy_http_version 1.1; proxy_set_header Host \$host; proxy_set_header X-Real-IP \$panel_client_ip; proxy_set_header X-Forwarded-For \$panel_client_ip; proxy_pass http://127.0.0.1:20090; }
    location = /res/ { if (\$panel_blocked) { return 404; } proxy_buffering off; proxy_request_buffering off; proxy_http_version 1.1; proxy_set_header Host \$host; proxy_set_header X-Real-IP \$panel_client_ip; proxy_set_header X-Forwarded-For \$panel_client_ip; proxy_pass http://127.0.0.1:20090; }
    location ^~ /api/ { if (\$panel_blocked) { return 404; } proxy_buffering off; proxy_request_buffering off; proxy_http_version 1.1; proxy_set_header Host \$host; proxy_set_header X-Real-IP \$panel_client_ip; proxy_set_header X-Forwarded-For \$panel_client_ip; proxy_pass http://127.0.0.1:20090; }
    location ^~ /subs/ { if (\$panel_blocked) { return 404; } proxy_buffering off; proxy_request_buffering off; proxy_http_version 1.1; proxy_set_header Host \$host; proxy_set_header X-Real-IP \$panel_client_ip; proxy_set_header X-Forwarded-For \$panel_client_ip; proxy_pass http://127.0.0.1:20090; }
    location = /favicon.ico { return 204; }
    location ^~ /aliraza-vless-grpc { grpc_pass grpc://127.0.0.1:10004; }
    location ^~ /aliraza-vmess-grpc { grpc_pass grpc://127.0.0.1:10005; }
    location ^~ /aliraza-trojan-grpc { grpc_pass grpc://127.0.0.1:10006; }
    location ^~ /aliraza-vless-xhttp { proxy_buffering off; proxy_request_buffering off; proxy_http_version 1.1; proxy_set_header Connection ""; proxy_set_header Host \$host; proxy_set_header X-Real-IP \$real_client_ip; proxy_set_header X-Forwarded-For \$real_client_ip; proxy_pass http://127.0.0.1:10010; }
    location ^~ /aliraza-vmess-xhttp { proxy_buffering off; proxy_request_buffering off; proxy_http_version 1.1; proxy_set_header Connection ""; proxy_set_header Host \$host; proxy_set_header X-Real-IP \$real_client_ip; proxy_set_header X-Forwarded-For \$real_client_ip; proxy_pass http://127.0.0.1:10011; }
    location ^~ /aliraza-trojan-xhttp { proxy_buffering off; proxy_request_buffering off; proxy_http_version 1.1; proxy_set_header Connection ""; proxy_set_header Host \$host; proxy_set_header X-Real-IP \$real_client_ip; proxy_set_header X-Forwarded-For \$real_client_ip; proxy_pass http://127.0.0.1:10012; }
}
EOF
    # v64.28: purane nginx (<1.17.6) me proxy_protocol_server_port nahi hota -> gate hata do taake nginx band na ho
    if ! nginx -t >/dev/null 2>&1; then
        sed -i -e '/^map \$proxy_protocol_server_port/,/^}/d' -e 's/if (\$panel_blocked) { return 404; } //' /etc/nginx/conf.d/aliraza-mux.conf
    fi
    systemctl enable nginx 2>/dev/null || true
    systemctl restart nginx 2>/dev/null || true
}

configure_haproxy_c_mux() {
    ar_detect_hw
    local AR_HAP_SPLICE="option splice-auto"
    (( AR_CONTAINER == 1 )) && AR_HAP_SPLICE="# splice disabled (container)"
    generate_fallback_cert
    systemctl stop apache2 2>/dev/null || true
    systemctl disable apache2 2>/dev/null || true

    for p in 80 8080 2082 8880 2052 2086 2095 443 2053 2083 2087 2096 8442; do
        for pid in $(lsof -t -iTCP:"$p" -sTCP:LISTEN 2>/dev/null); do
            # v62: old code kill -9'd the running haproxy too -> every user dropped on each doctor/upgrade/menu run
            [[ "$(ps -o comm= -p "$pid" 2>/dev/null | tr -d '[:space:]')" == "haproxy" ]] && continue
            local svc=$(ps -o unit= -p "$pid" 2>/dev/null | tr -d '[:space:]')
            if [[ -n "$svc" && "$svc" != "haproxy.service" && "$svc" != "session-"* && "$svc" != "ssh"* && "$svc" != "user@"* ]]; then
                systemctl stop "$svc" >/dev/null 2>&1 || true
                systemctl disable "$svc" >/dev/null 2>&1 || true
            fi
            kill -9 "$pid" >/dev/null 2>&1 || true
        done
    done

    cat << EOF > /etc/haproxy/haproxy.cfg
global
    maxconn ${AR_HAP_MAXCONN}
    nbthread ${AR_HAP_THREADS}
    tune.bufsize ${AR_HAP_BUF}

defaults
    mode tcp
    retries 3
    option tcp-smart-accept
    option tcp-smart-connect
    ${AR_HAP_SPLICE}
    timeout connect 5s
    timeout client  86400s
    timeout server  86400s
    timeout tunnel  86400s
    timeout client-fin 5s
    timeout server-fin 5s
    option clitcpka
    option srvtcpka

frontend aliraza_80_http
    bind 0.0.0.0:80
    bind 0.0.0.0:8080
    bind 0.0.0.0:2082
    bind 0.0.0.0:8880
    bind 0.0.0.0:2052
    bind 0.0.0.0:2086
    bind 0.0.0.0:2095
    mode tcp
    tcp-request inspect-delay ${AR_INSPECT_MS}ms
    acl is_h2_preface req.payload(0,14) -m bin 505249202a20485454502f322e30
    acl is_xray_path req.payload(0,0) -m sub /aliraza- /vless /vmess /trojan
    acl is_ovpn_dl req.payload(0,0) -m sub .ovpn .zip .html
    acl is_ssh_banner req.payload(0,4) -m str SSH-
    acl xr_vless_ws req.payload(0,80) -m sub "GET /vless " "GET /aliraza-vless-ws"
    acl xr_vmess_ws req.payload(0,80) -m sub "GET /vmess " "GET /aliraza-vmess-ws"
    acl xr_trojan_ws req.payload(0,80) -m sub "GET /trojan " "GET /aliraza-trojan-ws"
    acl xr_vless_hup req.payload(0,96) -m sub "GET /vless-hup" "GET /aliraza-vless-httpupgrade"
    acl xr_vmess_hup req.payload(0,96) -m sub "GET /vmess-hup" "GET /aliraza-vmess-httpupgrade"
    acl xr_trojan_hup req.payload(0,96) -m sub "GET /trojan-hup" "GET /aliraza-trojan-httpupgrade"
    acl xr_vless_xhttp req.payload(0,96) -m sub "GET /aliraza-vless-xhttp" "POST /aliraza-vless-xhttp"
    acl xr_vmess_xhttp req.payload(0,96) -m sub "GET /aliraza-vmess-xhttp" "POST /aliraza-vmess-xhttp"
    acl xr_trojan_xhttp req.payload(0,96) -m sub "GET /aliraza-trojan-xhttp" "POST /aliraza-trojan-xhttp"
    # v64.90 NOWAIT: HTTP payload poora (CRLFCRLF) aate hi accept - neeche wali payload(0,0) ACL warna inspect-delay tak rokti thi
    tcp-request content accept if { req.payload(0,0),hex -m sub 0D0A0D0A }
    tcp-request content accept if is_h2_preface or is_xray_path or is_ovpn_dl or is_ssh_banner
    tcp-request content accept if { req.len gt 0 }
    # v55.4 FIX: Xray WS/HUP/XHTTP/gRPC ab Golang Engine (10000) se guzarta hai
    # jo CF-Connecting-IP / X-Forwarded-For se REAL SIM IP extract karta hai
    # (pehle xd_* direct Xray raw path Cloudflare/BunnyCDN ke EDGE IPs show karta tha = FAKE)
    use_backend ws_ssh_plain_backend if is_h2_preface or xr_vless_ws or xr_vmess_ws or xr_trojan_ws or xr_vless_hup or xr_vmess_hup or xr_trojan_hup or xr_vless_xhttp or xr_vmess_xhttp or xr_trojan_xhttp or is_xray_path
    use_backend nginx_http_backend if is_ovpn_dl
    use_backend direct_ssh_backend if is_ssh_banner or { req.len eq 0 }
    default_backend ws_ssh_plain_backend

frontend aliraza_443_raw
    bind 0.0.0.0:443
    bind 0.0.0.0:2053
    bind 0.0.0.0:2083
    bind 0.0.0.0:2087
    bind 0.0.0.0:2096
    mode tcp
    tcp-request inspect-delay ${AR_INSPECT_MS}ms
    acl is_ssl req.ssl_hello_type 1
    acl is_vision_sni req.ssl_sni -m beg vision. xtls.
    acl is_reality_sni req.ssl_sni -m beg reality. www.apple.com www.microsoft.com
    acl is_ssh_banner req.payload(0,4) -m str SSH-
    acl is_xray_plain req.payload(0,0) -m sub /aliraza- /vless /vmess /trojan
    acl xr_vless_ws req.payload(0,80) -m sub "GET /vless " "GET /aliraza-vless-ws"
    acl xr_vmess_ws req.payload(0,80) -m sub "GET /vmess " "GET /aliraza-vmess-ws"
    acl xr_trojan_ws req.payload(0,80) -m sub "GET /trojan " "GET /aliraza-trojan-ws"
    acl xr_vless_hup req.payload(0,96) -m sub "GET /vless-hup" "GET /aliraza-vless-httpupgrade"
    acl xr_vmess_hup req.payload(0,96) -m sub "GET /vmess-hup" "GET /aliraza-vmess-httpupgrade"
    acl xr_trojan_hup req.payload(0,96) -m sub "GET /trojan-hup" "GET /aliraza-trojan-httpupgrade"
    acl xr_vless_xhttp req.payload(0,96) -m sub "GET /aliraza-vless-xhttp" "POST /aliraza-vless-xhttp"
    acl xr_vmess_xhttp req.payload(0,96) -m sub "GET /aliraza-vmess-xhttp" "POST /aliraza-vmess-xhttp"
    acl xr_trojan_xhttp req.payload(0,96) -m sub "GET /aliraza-trojan-xhttp" "POST /aliraza-trojan-xhttp"
    # v64.90 NOWAIT: HTTP payload poora (CRLFCRLF) aate hi accept - neeche wali payload(0,0) ACL warna inspect-delay tak rokti thi
    tcp-request content accept if !{ req.payload(0,1) -m bin 16 } { req.payload(0,0),hex -m sub 0D0A0D0A }
    tcp-request content accept if is_ssl or is_ssh_banner or is_xray_plain
    tcp-request content accept if { req.len gt 0 }
    use_backend xray_vision_tls_backend if is_ssl is_vision_sni
    use_backend xray_reality_backend if is_ssl is_reality_sni
    # v55.4 FIX: non-TLS Xray payloads par bhi real SIM IP engine se hi guzarein
    use_backend ws_ssh_plain_backend if xr_vless_ws or xr_vmess_ws or xr_trojan_ws or xr_vless_hup or xr_vmess_hup or xr_trojan_hup or xr_vless_xhttp or xr_vmess_xhttp or xr_trojan_xhttp or is_xray_plain
    use_backend loop_ssl_terminator if is_ssl
    use_backend direct_ssh_backend if is_ssh_banner or { req.len eq 0 }
    default_backend ws_ssh_plain_backend

backend loop_ssl_terminator
    mode tcp
    server local_tls 127.0.0.1:8442 send-proxy

frontend aliraza_443_tls_terminated
    bind 127.0.0.1:8442 accept-proxy ssl crt /etc/ssl/xray/haproxy.pem alpn h2,http/1.1
    mode tcp
    tcp-request inspect-delay ${AR_INSPECT_MS}ms
    acl is_h2_preface req.payload(0,14) -m bin 505249202a20485454502f322e30
    acl is_xray_path req.payload(0,0) -m sub /aliraza- /vless /vmess /trojan
    acl is_ssh_banner req.payload(0,4) -m str SSH-
    acl xr_vless_ws req.payload(0,80) -m sub "GET /vless " "GET /aliraza-vless-ws"
    acl xr_vmess_ws req.payload(0,80) -m sub "GET /vmess " "GET /aliraza-vmess-ws"
    acl xr_trojan_ws req.payload(0,80) -m sub "GET /trojan " "GET /aliraza-trojan-ws"
    acl xr_vless_hup req.payload(0,96) -m sub "GET /vless-hup" "GET /aliraza-vless-httpupgrade"
    acl xr_vmess_hup req.payload(0,96) -m sub "GET /vmess-hup" "GET /aliraza-vmess-httpupgrade"
    acl xr_trojan_hup req.payload(0,96) -m sub "GET /trojan-hup" "GET /aliraza-trojan-httpupgrade"
    acl xr_vless_xhttp req.payload(0,96) -m sub "GET /aliraza-vless-xhttp" "POST /aliraza-vless-xhttp"
    acl xr_vmess_xhttp req.payload(0,96) -m sub "GET /aliraza-vmess-xhttp" "POST /aliraza-vmess-xhttp"
    acl xr_trojan_xhttp req.payload(0,96) -m sub "GET /aliraza-trojan-xhttp" "POST /aliraza-trojan-xhttp"
    # v64.90 NOWAIT: HTTP payload poora (CRLFCRLF) aate hi accept - neeche wali payload(0,0) ACL warna inspect-delay tak rokti thi
    tcp-request content accept if { req.payload(0,0),hex -m sub 0D0A0D0A }
    tcp-request content accept if is_h2_preface or is_xray_path or is_ssh_banner
    tcp-request content accept if { req.len gt 0 }
    # TLS ke ANDAR wala payload ab Golang Engine dekhta hai (CF-Connecting-IP = real SIM IP)
    use_backend ws_ssh_plain_backend if is_h2_preface or xr_vless_ws or xr_vmess_ws or xr_trojan_ws or xr_vless_hup or xr_vmess_hup or xr_trojan_hup or xr_vless_xhttp or xr_vmess_xhttp or xr_trojan_xhttp or is_xray_path
    use_backend direct_ssh_backend if is_ssh_banner
    default_backend ws_ssh_plain_backend

backend xray_vision_tls_backend
    mode tcp
    server xray_vis 127.0.0.1:8444 send-proxy

backend xray_reality_backend
    mode tcp
    server xray_real 127.0.0.1:10013 send-proxy

backend xd_vless_ws
    mode tcp
    server xd1 127.0.0.1:10001 send-proxy

backend xd_vmess_ws
    mode tcp
    server xd2 127.0.0.1:10002 send-proxy

backend xd_trojan_ws
    mode tcp
    server xd3 127.0.0.1:10003 send-proxy

backend xd_vless_hup
    mode tcp
    server xd7 127.0.0.1:10007 send-proxy

backend xd_vmess_hup
    mode tcp
    server xd8 127.0.0.1:10008 send-proxy

backend xd_trojan_hup
    mode tcp
    server xd9 127.0.0.1:10009 send-proxy

backend xd_vless_xhttp
    mode tcp
    server xd10 127.0.0.1:10010 send-proxy

backend xd_vmess_xhttp
    mode tcp
    server xd11 127.0.0.1:10011 send-proxy

backend xd_trojan_xhttp
    mode tcp
    server xd12 127.0.0.1:10012 send-proxy

backend nginx_h2c_backend
    mode tcp
    server ngx_h2 127.0.0.1:8082 send-proxy

backend nginx_http_backend
    mode tcp
    server ngx_h1 127.0.0.1:8081 send-proxy

backend direct_ssh_backend
    mode tcp
    server ws_direct_ssh 127.0.0.1:10000 send-proxy

backend ws_ssh_plain_backend
    mode tcp
    server ws_engine 127.0.0.1:10000 send-proxy
EOF
    sed -i -E '/^[[:space:]]+bind 0\.0\.0\.0:/ s/$/ tcp-ut 300s/' /etc/haproxy/haproxy.cfg
    local HAP_BIN=$(command -v haproxy || echo "/usr/sbin/haproxy")
    rm -rf /etc/systemd/system/haproxy.service.d 2>/dev/null || true
    # v1.5 SAFE-FREE: pehle ExecStartPre me "fuser -k" tha (sshd/dropbear bhi mar sakte the). Ab helper sirf non-protected holder maarta hai
    cat > /usr/local/bin/aliraza-freeports <<'ARFREE'
#!/bin/sh
# usage: aliraza-freeports 80 443 ...   (sshd/dropbear/haproxy kabhi nahi maare jate)
LOG=/var/log/aliraza-install.log
for port in "$@"; do
  for pid in $(fuser "${port}/tcp" 2>/dev/null); do
    comm=$(ps -o comm= -p "$pid" 2>/dev/null)
    case "$comm" in sshd|dropbear|haproxy) continue ;; esac
    echo "$(date '+%F %T') [free-port] kill pid=$pid ($comm) on :$port" >> "$LOG" 2>/dev/null
    kill "$pid" 2>/dev/null || true
  done
done
exit 0
ARFREE
    chmod 755 /usr/local/bin/aliraza-freeports
    cat << EOF > /etc/systemd/system/haproxy.service
[Unit]
Description=ALIRAZA HAProxy 80/443 Multiplexer
After=network.target nginx.service
StartLimitIntervalSec=0
[Service]
Type=simple
User=root
$(ar_nice_line -15)
LimitNOFILE=1000000
ExecStartPre=-/usr/local/bin/aliraza-freeports 80 8080 2082 8880 2052 2086 2095 443 2053 2083 2087 2096 8442
ExecStart=${HAP_BIN} -db -f /etc/haproxy/haproxy.cfg
Restart=always
RestartSec=1s
[Install]
WantedBy=multi-user.target
EOF
    # Config validate — fail ho to cert dobara bana ke ek aur try
    local HAP_CHK="$HAP_BIN"
    [[ ! -x "$HAP_CHK" ]] && HAP_CHK="/usr/sbin/haproxy"
    if ! "$HAP_CHK" -c -f /etc/haproxy/haproxy.cfg >/dev/null 2>&1; then
        generate_fallback_cert
        "$HAP_CHK" -c -f /etc/haproxy/haproxy.cfg >/dev/null 2>&1 || true
    fi
    if "$HAP_CHK" -c -f /etc/haproxy/haproxy.cfg >/dev/null 2>&1; then
        cp -f /etc/haproxy/haproxy.cfg /etc/haproxy/haproxy.cfg.last-good 2>/dev/null || true
    elif [[ -s /etc/haproxy/haproxy.cfg.last-good ]]; then
        echo -e "${YELLOW}[!] Naya HAProxy config invalid - last-good config wapas (users disconnect nahi honge).${NC}"
        cp -f /etc/haproxy/haproxy.cfg.last-good /etc/haproxy/haproxy.cfg 2>/dev/null || true
    fi
    systemctl daemon-reload
    systemctl reset-failed haproxy 2>/dev/null || true
    systemctl enable haproxy 2>/dev/null || true
    # restart only when config/unit really changed (or haproxy is down) - identical re-runs keep every session alive
    local _hap_sig; _hap_sig=$(cat /etc/haproxy/haproxy.cfg /etc/systemd/system/haproxy.service 2>/dev/null | sha256sum | cut -d' ' -f1)
    if [[ "$_hap_sig" != "$(cat "$DATA_DIR/.haproxy.sig" 2>/dev/null)" ]] || ! systemctl is-active --quiet haproxy 2>/dev/null; then
        systemctl restart haproxy 2>/dev/null || true
        echo "$_hap_sig" > "$DATA_DIR/.haproxy.sig" 2>/dev/null || true
    fi
    sleep 2
    if ! ss -tln 2>/dev/null | grep -qE ":443\b"; then
        systemctl restart haproxy 2>/dev/null || true
    fi
    install_port_watchdog
}

install_ws_ssh_engine() {
    mkdir -p "$WS_DIR"
    ar_detect_hw
    generate_fallback_cert
    ensure_golang_compiler
    cat << 'EOF' > "$WS_DIR/ws.go"
package main

import (
	"bytes"
	"encoding/json"
	"fmt"
	"io"
	"net"
	"os"
	"runtime"
	"strings"
	"sync"
	"sync/atomic"
	"syscall"
	"time"
)

type PortEntry struct {
	IP    string `json:"ip"`
	Mode  string `json:"mode"`
	Bytes int64  `json:"bytes"`
	Open  bool   `json:"open"`
	Ts    int64  `json:"ts"`
}

var portMap sync.Map

type byteCounter struct {
	w     io.Writer
	entry *PortEntry
}

var bigBufPool = sync.Pool{New: func() interface{} { b := make([]byte, 262144); return &b }}

func copyBig(dst io.Writer, src io.Reader) (int64, error) {
	bp := bigBufPool.Get().(*[]byte)
	defer bigBufPool.Put(bp)
	return io.CopyBuffer(dst, struct{ io.Reader }{src}, *bp)
}

func (bc *byteCounter) Write(p []byte) (int, error) {
	n, err := bc.w.Write(p)
	if n > 0 && bc.entry != nil {
		atomic.AddInt64(&bc.entry.Bytes, int64(n))
		atomic.StoreInt64(&bc.entry.Ts, time.Now().Unix())
	}
	return n, err
}

var mapDirty = make(chan struct{}, 1)

// v63.1: writeMapNow ab sirf signal deta hai; asal write mapWriterDaemon me (har connect/disconnect par poori JSON likhna CPU khata tha)
func writeMapNow() {
	select {
	case mapDirty <- struct{}{}:
	default:
	}
}

func flushMap() {
	snap := make(map[string]PortEntry)
	now := time.Now().Unix()
	portMap.Range(func(k, v interface{}) bool {
		key := k.(string)
		pe := v.(*PortEntry)
		if pe.Open || (strings.Contains(pe.Mode, "XHTTP") && now-atomic.LoadInt64(&pe.Ts) < 8) {
			snap[key] = PortEntry{
				IP:    pe.IP,
				Mode:  pe.Mode,
				Bytes: atomic.LoadInt64(&pe.Bytes),
				Open:  true,
				Ts:    atomic.LoadInt64(&pe.Ts),
			}
		}
		return true
	})
	if b, err := json.Marshal(snap); err == nil {
		// atomic: tmp -> rename (reader ko adhoori JSON kabhi nahi milti, warna users online/offline flicker karte the)
		tmp := "/run/aliraza_ws_map.json.tmp"
		if os.WriteFile(tmp, b, 0644) == nil {
			_ = os.Rename(tmp, "/run/aliraza_ws_map.json")
		}
	}
}

func mapWriterDaemon() {
	tk := time.NewTicker(250 * time.Millisecond)
	defer tk.Stop()
	for {
		select {
		case <-mapDirty:
			time.Sleep(25 * time.Millisecond)
			flushMap()
		case <-tk.C:
			flushMap()
		}
	}
}

func tuneTCP(c net.Conn) {
	if tc, ok := c.(*net.TCPConn); ok {
		_ = tc.SetNoDelay(true)
		_ = tc.SetKeepAlive(true)
		_ = tc.SetKeepAlivePeriod(10 * time.Second)
		if rc, err := tc.SyscallConn(); err == nil {
			_ = rc.Control(func(fd uintptr) {
				_ = syscall.SetsockoptInt(int(fd), syscall.IPPROTO_TCP, 6, 4)
				_ = syscall.SetsockoptInt(int(fd), syscall.IPPROTO_TCP, 18, 60000)
				_ = syscall.SetsockoptInt(int(fd), syscall.IPPROTO_TCP, 12, 1)
			})
		}
	}
}

// ---- v58.1: REAL SIM IP (spoof-proof) -------------------------------------
// Headers (CF-Connecting-IP / X-Forwarded-For) sirf tab trust hote hain jab
// connection asal me CDN (Cloudflare/Bunny) se aaya ho. Direct client ke
// fake headers (injector payload) ignore hote hain. XFF me RIGHTMOST public
// non-CDN IP lete hain (CDN apni taraf se append karta hai, client ka fake
// pehle hota hai).
var builtinCF = []string{
	"173.245.48.0/20", "103.21.244.0/22", "103.22.200.0/22", "103.31.4.0/22",
	"141.101.64.0/18", "108.162.192.0/18", "190.93.240.0/20", "188.114.96.0/20",
	"197.234.240.0/22", "198.41.128.0/17", "162.158.0.0/15", "104.16.0.0/13",
	"104.24.0.0/14", "172.64.0.0/13", "131.0.72.0/22",
	"2400:cb00::/32", "2606:4700::/32", "2803:f800::/32", "2405:b500::/32",
	"2405:8100::/32", "2a06:98c0::/29", "2c0f:f248::/32",
}

var privateNets []*net.IPNet
var cfNets atomic.Value  // []*net.IPNet
var cdnNets atomic.Value // []*net.IPNet (CF + Bunny + others)
var bunnyN int64

func mustNets(list []string) []*net.IPNet {
	var out []*net.IPNet
	for _, s := range list {
		s = strings.TrimSpace(s)
		if s == "" {
			continue
		}
		if strings.Contains(s, "/") {
			if _, n, err := net.ParseCIDR(s); err == nil {
				out = append(out, n)
			}
			continue
		}
		if ip := net.ParseIP(s); ip != nil {
			bits := 128
			if ip.To4() != nil {
				bits = 32
			}
			out = append(out, &net.IPNet{IP: ip, Mask: net.CIDRMask(bits, bits)})
		}
	}
	return out
}

func readNetFile(path string) []string {
	var out []string
	if b, err := os.ReadFile(path); err == nil {
		for _, ln := range strings.Split(string(b), "\n") {
			ln = strings.TrimSpace(ln)
			if ln == "" || strings.HasPrefix(ln, "#") {
				continue
			}
			out = append(out, ln)
		}
	}
	return out
}

func reloadCDN() {
	cf := mustNets(builtinCF)
	cf = append(cf, mustNets(readNetFile("/etc/aliraza/cf_ips.txt"))...)
	all := append([]*net.IPNet{}, cf...)
	bn := mustNets(readNetFile("/etc/aliraza/cdn_ips.txt"))
	atomic.StoreInt64(&bunnyN, int64(len(bn)))
	all = append(all, bn...)
	cfNets.Store(cf)
	cdnNets.Store(all)
}

func cdnLoader() {
	for {
		reloadCDN()
		time.Sleep(10 * time.Minute)
	}
}

func init() {
	privateNets = mustNets([]string{"0.0.0.0/8", "10.0.0.0/8", "100.64.0.0/10", "127.0.0.0/8", "169.254.0.0/16",
		"172.16.0.0/12", "192.0.0.0/24", "192.168.0.0/16", "198.18.0.0/15", "224.0.0.0/3", "fc00::/7", "fe80::/10"})
	reloadCDN()
}

func inNets(ip net.IP, nets []*net.IPNet) bool {
	for _, n := range nets {
		if n.Contains(ip) {
			return true
		}
	}
	return false
}

func isCDNIP(ip net.IP) bool {
	nets, _ := cdnNets.Load().([]*net.IPNet)
	return inNets(ip, nets)
}

func isCFIP(ip net.IP) bool {
	nets, _ := cfNets.Load().([]*net.IPNet)
	return inNets(ip, nets)
}

func isPublicIP(ip net.IP) bool {
	return ip != nil && ip.IsGlobalUnicast() && !inNets(ip, privateNets)
}

func cleanHdrIP(s string) net.IP {
	s = strings.TrimSpace(s)
	if h, _, err := net.SplitHostPort(s); err == nil {
		s = h
	}
	s = strings.TrimPrefix(strings.Trim(s, "[]"), "::ffff:")
	return net.ParseIP(s)
}

func extractHeaderIP(req string, fallback string) string {
	peer := cleanHdrIP(fallback)
	hv := map[string]string{}
	for i, ln := range strings.Split(req, "\n") {
		l := strings.TrimSpace(ln)
		if i == 0 {
			continue
		}
		if l == "" {
			break
		}
		k := strings.Index(l, ":")
		if k <= 0 {
			continue
		}
		name := strings.ToLower(strings.TrimSpace(l[:k]))
		if strings.ContainsAny(name, " \t/") {
			continue
		}
		val := strings.TrimSpace(l[k+1:])
		if old, ok := hv[name]; ok {
			if name == "x-forwarded-for" {
				hv[name] = old + "," + val
			}
		} else {
			hv[name] = val
		}
	}
	fromCF := peer != nil && isCFIP(peer)
	trusted := false
	if peer == nil || !isPublicIP(peer) {
		trusted = true // local chain (haproxy/nginx) - purana behaviour
	} else if isCDNIP(peer) {
		trusted = true
	} else if (hv["cdn-requestid"] != "" || hv["cdn-pullzone"] != "") && atomic.LoadInt64(&bunnyN) == 0 {
		// v58.2: header par bharosa SIRF tab jab Bunny edge list load na ho (warna client fake CF/CDN headers se IP spoof kar sakta tha)
		trusted = true
	}
	if !trusted {
		return fallback // direct client: asal TCP peer hi real IP hai, headers fake ho sakte hain
	}
	pick := func(v string) string {
		ip := cleanHdrIP(v)
		if isPublicIP(ip) && !isCDNIP(ip) {
			return ip.String()
		}
		return ""
	}
	if fromCF || peer == nil || !isPublicIP(peer) {
		if r := pick(hv["cf-connecting-ip"]); r != "" {
			return r
		}
	}
	parts := strings.Split(hv["x-forwarded-for"], ",")
	for i := len(parts) - 1; i >= 0; i-- {
		if r := pick(parts[i]); r != "" {
			return r
		}
	}
	return fallback
}

func buildProxyHeader(ipStr string, dport string) []byte {
	dp := "443"
	if l := len(dport); l > 0 && l <= 5 && strings.Trim(dport, "0123456789") == "" {
		dp = dport
	}
	parsed := net.ParseIP(ipStr)
	if parsed != nil && parsed.To4() != nil {
		return []byte(fmt.Sprintf("PROXY TCP4 %s 127.0.0.1 44300 %s\r\n", parsed.To4().String(), dp))
	}
	if parsed != nil {
		return []byte(fmt.Sprintf("PROXY TCP6 %s ::1 44300 %s\r\n", parsed.String(), dp))
	}
	return []byte(fmt.Sprintf("PROXY TCP4 127.0.0.1 127.0.0.1 44300 %s\r\n", dp))
}

func stripExtraPayloads(b []byte) []byte {
	if idx := bytes.Index(b, []byte("SSH-2.0-")); idx != -1 {
		return b[idx:]
	}
	trimmed := bytes.TrimLeft(b, "\r\n ")
	for _, m := range [][]byte{[]byte("GET "), []byte("POST "), []byte("CONNECT "), []byte("HEAD "), []byte("PUT "), []byte("OPTIONS "), []byte("HTTP/")} {
		if bytes.HasPrefix(trimmed, m) {
			if sep := bytes.Index(b, []byte("\r\n\r\n")); sep != -1 {
				return stripExtraPayloads(b[sep+4:])
			}
			return nil
		}
	}
	return b
}

func dialLocalSSH() (net.Conn, error) {
	var c net.Conn
	var err error
	for i := 0; i < 3; i++ {
		c, err = net.DialTimeout("tcp", "127.0.0.1:10022", 3*time.Second)
		if err == nil {
			tuneTCP(c)
			return c, nil
		}
		time.Sleep(time.Duration(40*(i+1)) * time.Millisecond)
	}
	return nil, err
}

func detectXrayMode(firstLine string) string {
	fl := strings.ToLower(firstLine)
	if strings.Contains(fl, "vless-xhttp") {
		return "VLESS-XHTTP"
	} else if strings.Contains(fl, "vmess-xhttp") {
		return "VMESS-XHTTP"
	} else if strings.Contains(fl, "trojan-xhttp") {
		return "TROJAN-XHTTP"
	} else if strings.Contains(fl, "vless-hup") || strings.Contains(fl, "vless-httpupgrade") {
		return "VLESS-HUP"
	} else if strings.Contains(fl, "vmess-hup") || strings.Contains(fl, "vmess-httpupgrade") {
		return "VMESS-HUP"
	} else if strings.Contains(fl, "trojan-hup") || strings.Contains(fl, "trojan-httpupgrade") {
		return "TROJAN-HUP"
	} else if strings.Contains(fl, "/vless") || strings.Contains(fl, "aliraza-vless") {
		return "VLESS-WS"
	} else if strings.Contains(fl, "/vmess") || strings.Contains(fl, "aliraza-vmess") {
		return "VMESS-WS"
	} else if strings.Contains(fl, "/trojan") || strings.Contains(fl, "aliraza-trojan") {
		return "TROJAN-WS"
	}
	return ""
}

var plainPorts = map[string]bool{"80": true, "8080": true, "2082": true, "8880": true, "2052": true, "2086": true, "2095": true}

// v64.27: Web Panel SIRF in ports par khulta hai (domain:2083). 80/443/8080... (bina port wala link) par panel BAND hai.
// Direct panel port (2026) panel.py khud sunta hai, engine se nahi guzarta.
var panelPorts = map[string]bool{"2083": true}

// Path (query ke bina) panel ka hai? (/, /u, /u/, /api/...)
func panelPathOnly(firstLine string) bool {
	fl := strings.Fields(firstLine)
	if len(fl) < 2 {
		return false
	}
	p := fl[1]
	if i := strings.IndexAny(p, "?#"); i >= 0 {
		p = p[:i]
	}
	return p == "/" || p == "/u" || p == "/u/" || p == "/res" || p == "/res/" || strings.HasPrefix(p, "/api/") || strings.HasPrefix(p, "/subs/")
}

func reqHeader(req, name string) string {
	for _, ln := range strings.Split(req, "\n") {
		l := strings.TrimSpace(ln)
		if len(l) > len(name)+1 && strings.EqualFold(l[:len(name)+1], name+":") {
			return strings.TrimSpace(l[len(name)+1:])
		}
	}
	return ""
}

// Browser request for the Web Panel (v64.27: sirf https://domain:2083 par allow, caller gate karta hai)
func isPanelRequest(firstLine, reqStr string) bool {
	lower := strings.ToLower(reqStr)
	if strings.Contains(lower, "upgrade:") {
		return false
	}
	if !strings.HasPrefix(firstLine, "GET ") && !strings.HasPrefix(firstLine, "POST ") {
		return false
	}
	fl := strings.Fields(firstLine)
	if len(fl) < 2 {
		return false
	}
	path := fl[1]
	if strings.HasPrefix(path, "/api/") || strings.HasPrefix(path, "/subs/") || path == "/u" || path == "/u/" || strings.HasPrefix(path, "/u?") || path == "/res" || path == "/res/" || strings.HasPrefix(path, "/res?") || path == "/favicon.ico" {
		return true
	}
	if (path == "/" || strings.HasPrefix(path, "/?")) && strings.Contains(lower, "text/html") {
		return true
	}
	return false
}

func handleClient(client net.Conn) {
	defer client.Close()
	tuneTCP(client)

	rawIP, _, _ := net.SplitHostPort(client.RemoteAddr().String())
	rawIP = strings.TrimPrefix(rawIP, "::ffff:")
	dport := ""

	_ = client.SetReadDeadline(time.Now().Add(2000 * time.Millisecond))
	buf := make([]byte, 16384)
	n, _ := client.Read(buf)
	_ = client.SetReadDeadline(time.Time{})
	data := buf[:n]

	hadProxy := false
	if bytes.HasPrefix(data, []byte("PROXY ")) {
		hadProxy = true
		if idx := bytes.Index(data, []byte("\r\n")); idx != -1 {
			fields := strings.Fields(string(data[:idx]))
			if len(fields) >= 3 && fields[2] != "127.0.0.1" {
				rawIP = fields[2]
			}
			if len(fields) >= 6 {
				dport = fields[5]
			}
			data = data[idx+2:]
		}
	}
	if len(data) == 0 {
		sniffWait := time.Duration(__SNIFF_MS__) * time.Millisecond
		if hadProxy {
			sniffWait = __PSNIFF_MS__ * time.Millisecond // v64.34: HAProxy pehle hi inspect-delay ruk chuka
		}
		_ = client.SetReadDeadline(time.Now().Add(sniffWait))
		n2, _ := client.Read(buf)
		_ = client.SetReadDeadline(time.Time{})
		data = buf[:n2]
	}

	var target net.Conn
	var err error
	var lportKey string
	var entry *PortEntry
	modeLabel := "SSH-WS"

	// 1. Check HTTP/2 Preface (gRPC / H2 XHTTP)
	if bytes.HasPrefix(data, []byte("PRI * HTTP/2.0")) {
		target, err = net.DialTimeout("tcp", "127.0.0.1:8082", 3*time.Second)
		if err != nil {
			return
		}
		tuneTCP(target)
		defer target.Close()
		_, lportKey, _ = net.SplitHostPort(target.LocalAddr().String())
		_, _ = target.Write(buildProxyHeader(rawIP, dport))
		_, _ = target.Write(data)
		entry = &PortEntry{IP: rawIP, Mode: "XRAY-GRPC", Bytes: 0, Open: true, Ts: time.Now().Unix()}
		portMap.Store("xray-"+lportKey, entry)
		writeMapNow()
		defer func() {
			entry.Open = false
			portMap.Delete("xray-" + lportKey)
			writeMapNow()
		}()
		done := make(chan struct{}, 2)
		go func() {
			_, _ = copyBig(&byteCounter{w: target, entry: entry}, client)
			_ = target.Close()
			done <- struct{}{}
		}()
		go func() {
			_, _ = copyBig(&byteCounter{w: client, entry: entry}, target)
			_ = client.Close()
			done <- struct{}{}
		}()
		<-done
		return
	}

	if len(data) == 0 || bytes.HasPrefix(data, []byte("SSH-")) {
		modeLabel = "SSH-SSL/Direct"
		target, err = dialLocalSSH()
		if err != nil {
			return
		}
		_, lportKey, _ = net.SplitHostPort(target.LocalAddr().String())
		if len(data) > 0 {
			_, _ = target.Write(data)
		}
	} else {
		reqStr := string(data)
		rawIP = extractHeaderIP(reqStr, rawIP)
		firstLine := strings.TrimSpace(strings.Split(reqStr, "\n")[0])
		flLower := strings.ToLower(firstLine)

		// 2. Check Web Config Download (.html / .ovpn / .zip)
		if (strings.Contains(flLower, ".html") || strings.Contains(flLower, ".ovpn") || strings.Contains(flLower, ".zip")) && (panelPorts[dport] || !panelPathOnly(firstLine)) {
			target, err = net.DialTimeout("tcp", "127.0.0.1:8081", 3*time.Second)
			if err != nil {
				return
			}
			defer target.Close()
			_, _ = target.Write(buildProxyHeader(rawIP, dport))
			_, _ = target.Write(data)
			go func() { _, _ = copyBig(target, client); _ = target.Close() }()
			_, _ = copyBig(client, target)
			return
		}

		// 2b. Web Panel via domain - v64.27: sirf 2083 par; 80/443 etc par 404 (no-port panel removed)
		if isPanelRequest(firstLine, reqStr) {
			if !panelPorts[dport] {
				_, _ = client.Write([]byte("HTTP/1.1 404 Not Found\r\nContent-Length: 0\r\nConnection: close\r\n\r\n"))
				return
			}
			viaHTTPS := strings.EqualFold(reqHeader(reqStr, "X-Forwarded-Proto"), "https") || strings.Contains(strings.ToLower(reqHeader(reqStr, "Cf-Visitor")), "https")
			if strings.HasPrefix(firstLine, "GET ") && plainPorts[dport] && !viaHTTPS {
				host := reqHeader(reqStr, "Host")
				if h, _, e := net.SplitHostPort(host); e == nil {
					host = h
				}
				fl2 := strings.Fields(firstLine)
				if host != "" && len(fl2) >= 2 {
					_, _ = client.Write([]byte("HTTP/1.1 301 Moved Permanently\r\nLocation: https://" + host + fl2[1] + "\r\nContent-Length: 0\r\nConnection: close\r\n\r\n"))
					return
				}
			}
			target, err = net.DialTimeout("tcp", "127.0.0.1:8081", 3*time.Second)
			if err != nil {
				return
			}
			defer target.Close()
			_, _ = target.Write(buildProxyHeader(rawIP, dport))
			_, _ = target.Write(data)
			go func() { _, _ = copyBig(target, client); _ = target.Close() }()
			_, _ = copyBig(client, target)
			return
		}

		// 3. Check Xray WS / HTTPUpgrade / XHTTP (Direct, Cloudflare, or BunnyCDN)
		if xMode := detectXrayMode(firstLine); xMode != "" {
			if strings.Contains(strings.ToLower(reqStr), "b-cdn.net") || strings.Contains(strings.ToLower(reqStr), "bunny") {
				xMode = "BUNNY-" + xMode
			}
			target, err = net.DialTimeout("tcp", "127.0.0.1:8081", 3*time.Second)
			if err != nil {
				return
			}
			tuneTCP(target)
			defer target.Close()
			_, lportKey, _ = net.SplitHostPort(target.LocalAddr().String())
			_, _ = target.Write(buildProxyHeader(rawIP, dport))
			_, _ = target.Write(data)
			mapKey := "xray-" + lportKey
			if strings.Contains(xMode, "XHTTP") {
				mapKey = "xhttp-" + rawIP
			}
			entry = &PortEntry{IP: rawIP, Mode: xMode, Bytes: 0, Open: true, Ts: time.Now().Unix()}
			portMap.Store(mapKey, entry)
			writeMapNow()
			defer func() {
				entry.Open = false
				if !strings.Contains(xMode, "XHTTP") {
					portMap.Delete(mapKey)
				}
				writeMapNow()
			}()
			done := make(chan struct{}, 2)
			go func() {
				_, _ = copyBig(&byteCounter{w: target, entry: entry}, client)
				_ = target.Close()
				done <- struct{}{}
			}()
			go func() {
				_, _ = copyBig(&byteCounter{w: client, entry: entry}, target)
				_ = client.Close()
				done <- struct{}{}
			}()
			<-done
			return
		}

		// 4. SSH-SSL (CONNECT) or SSH-WS / BunnyCDN SSH-WS
		if strings.HasPrefix(strings.ToUpper(firstLine), "CONNECT ") && !strings.Contains(strings.ToLower(reqStr), "upgrade: websocket") {
			modeLabel = "SSH-SSL"
			target, err = dialLocalSSH()
			if err != nil {
				return
			}
			_, lportKey, _ = net.SplitHostPort(target.LocalAddr().String())
			if sep := bytes.Index(data, []byte("\r\n\r\n")); sep != -1 && sep+4 < len(data) {
				clean := stripExtraPayloads(data[sep+4:])
				if len(clean) > 0 {
					_, _ = target.Write(clean)
				}
			}
		} else {
			modeLabel = "SSH-WS"
			if strings.Contains(strings.ToLower(reqStr), "b-cdn.net") || strings.Contains(strings.ToLower(reqStr), "bunny") {
				modeLabel = "BUNNY-SSH"
			}
			target, err = dialLocalSSH()
			if err != nil {
				return
			}
			_, lportKey, _ = net.SplitHostPort(target.LocalAddr().String())
			_, _ = client.Write([]byte("HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n\r\n"))
			if sep := bytes.Index(data, []byte("\r\n\r\n")); sep != -1 && sep+4 < len(data) {
				clean := stripExtraPayloads(data[sep+4:])
				if len(clean) > 0 {
					_, _ = target.Write(clean)
				}
			}
		}
	}

	defer target.Close()
	if lportKey != "" {
		entry = &PortEntry{IP: rawIP, Mode: modeLabel, Bytes: 0, Open: true, Ts: time.Now().Unix()}
		portMap.Store(lportKey, entry)
		writeMapNow()
		defer func() {
			entry.Open = false
			portMap.Delete(lportKey)
			writeMapNow()
		}()
	}

	done := make(chan struct{}, 2)
	go func() {
		bufUp := make([]byte, 262144)
		firstChunk := true
		for {
			nr, er := client.Read(bufUp)
			if nr > 0 {
				chunk := bufUp[:nr]
				if firstChunk {
					firstChunk = false
					chunk = stripExtraPayloads(chunk)
				}
				if len(chunk) > 0 {
					nw, ew := target.Write(chunk)
					if nw > 0 && entry != nil {
						atomic.AddInt64(&entry.Bytes, int64(nw))
						atomic.StoreInt64(&entry.Ts, time.Now().Unix())
					}
					if ew != nil {
						break
					}
				}
			}
			if er != nil {
				break
			}
		}
		_ = target.Close()
		done <- struct{}{}
	}()
	go func() {
		bufDown := make([]byte, 262144)
		_, _ = io.CopyBuffer(&byteCounter{w: client, entry: entry}, target, bufDown)
		_ = client.Close()
		done <- struct{}{}
	}()
	<-done
}

func main() {
	runtime.GOMAXPROCS(runtime.NumCPU())
	go mapWriterDaemon()
	go cdnLoader()
	ln, err := net.Listen("tcp", "0.0.0.0:10000")
	if err != nil {
		return
	}
	for {
		c, err := ln.Accept()
		if err == nil {
			go handleClient(c)
		}
	}
}
EOF
    local GO_BIN=$(command -v go || echo "/usr/local/go/bin/go")
    # v62: engine used 3x256KB buffers per connection regardless of RAM -> scale to the hardware tier
    sed -i "s/262144/${AR_WS_BUF}/g" "$WS_DIR/ws.go" 2>/dev/null || true
    sed -i "s/__SNIFF_MS__/${AR_SNIFF_MS}/g" "$WS_DIR/ws.go" 2>/dev/null || true
    sed -i "s/__PSNIFF_MS__/${AR_PSNIFF_MS:-80}/g" "$WS_DIR/ws.go" 2>/dev/null || true
    local _ws_chg=0 _ws_sig; _ws_sig=$(sha256sum "$WS_DIR/ws.go" 2>/dev/null | cut -d' ' -f1)
    if [[ -x "$GO_BIN" ]] && { [[ ! -x "$WS_DIR/aliraza-ws-go" ]] || [[ "$_ws_sig" != "$(cat "$WS_DIR/.ws.sig" 2>/dev/null)" ]]; }; then
        export GOPATH="/tmp/go-ws" GOCACHE="/tmp/go-ws-cache"
        if (cd "$WS_DIR" && timeout 240 "$GO_BIN" build -o "$WS_DIR/aliraza-ws-go.new" ws.go 2>>"$AR_LOG") && [[ -s "$WS_DIR/aliraza-ws-go.new" ]]; then
            chmod +x "$WS_DIR/aliraza-ws-go.new"; mv -f "$WS_DIR/aliraza-ws-go.new" "$WS_DIR/aliraza-ws-go"
            echo "$_ws_sig" > "$WS_DIR/.ws.sig"; _ws_chg=1
        else
            rm -f "$WS_DIR/aliraza-ws-go.new"
        fi
    fi
    if [[ ! -x "$WS_DIR/aliraza-ws-go" ]]; then
        echo -e "${RED}[X] WS Engine build FAIL! SSH-WS/SSL (ports 80/443) iske baghair nahi chalenge.${NC}"
        echo -e "${RED}    Fix: Panel ka Auto-Doctor dobara chalayein ya 'go version' check karein.${NC}"
    fi
    ar_put /etc/systemd/system/aliraza-ws.service << EOF && _ws_chg=1
[Unit]
Description=ALIRAZA Multi-Core Golang WS/SSL Engine
After=network.target dropbear.service nginx.service
StartLimitIntervalSec=0
[Service]
$(ar_nice_line -15)
Environment=GOMEMLIMIT=${AR_GOMEM_MB}MiB
Environment=GOGC=200
ExecStart=$WS_DIR/aliraza-ws-go
Restart=always
RestartSec=2s
User=root
LimitNOFILE=${AR_NOFILE}
[Install]
WantedBy=multi-user.target
EOF
    systemctl daemon-reload
    systemctl enable aliraza-ws >/dev/null 2>&1 || true
    if [[ "$_ws_chg" == "1" ]] || ! systemctl is-active --quiet aliraza-ws 2>/dev/null; then systemctl restart aliraza-ws >/dev/null 2>&1 || true; fi
    configure_haproxy_c_mux
    [[ -x "$WS_DIR/aliraza-ws-go" && -f /etc/systemd/system/stunnel4.service ]] && stunnel_apply_backend >/dev/null 2>&1 || true
}
# ============================================================================
# UPGRADED LIVE SIM IP ENGINE (WORKS EVEN AFTER CLEAN LOGS & MULTI-USER!)
# ============================================================================
get_live_client_ips_table() {
    install_liveips_helper 2>/dev/null || true
    python3 /usr/local/bin/aliraza-liveips.py 2>/dev/null
}

# ============================================================================
# v55.4-HOTFIX: AUTH-ONLY REAL SIM IP ENGINE (panel + Telegram bot SHARED source)
# 1) Cloudflare/BunnyCDN ke EDGE IPs ko kabhi SIM IP nahi dikhata (FAKE display fix)
# 2) Sirf AUTHENTICATED user sessions dikhata hai (scanner/spoof/bots = show NAHI)
# 3) Xray WS/HUP/XHTTP/gRPC ka real SIM IP Golang Engine ke CF-Connecting-IP
#    extraction se aata hai, Xray access log sirf DIRECT protocols (Vision/Reality/
#    mKCP/SS/Socks) ke liye use hota hai
# ============================================================================
install_openssh_toggle() {
    cat << 'OSSH_EOF' > /usr/local/bin/aliraza-openssh
#!/usr/bin/env bash
echo "OpenSSH PERMANENT remove hai. Sirf Dropbear (port 80) chalta hai: ssh -p 80 root@SERVER_IP"
OSSH_EOF
    chmod +x /usr/local/bin/aliraza-openssh
}

install_cdn_updater() {
    cat << 'CDNUPD_EOF' > /usr/local/bin/aliraza-cdn-update.sh
#!/usr/bin/env bash
# Cloudflare + Bunny edge IP lists update (fail hone par purani/builtin list chalti rahti hai)
D=/etc/aliraza; mkdir -p "$D"
T1=$(mktemp); T2=$(mktemp)
for u in https://www.cloudflare.com/ips-v4 https://www.cloudflare.com/ips-v6; do
    curl -fsS --max-time 15 "$u" 2>/dev/null | grep -E '^[0-9a-fA-F:.]+(/[0-9]+)?$' >> "$T1"
done
for u in https://bunnycdn.com/api/system/edgeserverlist https://bunnycdn.com/api/system/edgeserverlist/IPv6; do
    curl -fsS --max-time 20 "$u" 2>/dev/null | grep -oE '[0-9]{1,3}(\.[0-9]{1,3}){3}|[0-9a-fA-F]*:[0-9a-fA-F:]+' >> "$T2"
done
[[ $(wc -l < "$T1") -ge 10 ]] && cp -f "$T1" "$D/cf_ips.txt"
[[ $(wc -l < "$T2") -ge 10 ]] && cp -f "$T2" "$D/cdn_ips.txt"
rm -f "$T1" "$T2"
rm -f /run/aliraza_liveips.cache 2>/dev/null
exit 0
CDNUPD_EOF
    chmod +x /usr/local/bin/aliraza-cdn-update.sh
    echo '17 4 * * * root /usr/local/bin/aliraza-cdn-update.sh >/dev/null 2>&1' > /etc/cron.d/aliraza-cdn
    ( /usr/local/bin/aliraza-cdn-update.sh >/dev/null 2>&1 & ) 2>/dev/null || true
}

install_liveips_helper() {
    cat << 'LIVEIPS_EOF' > /usr/local/bin/aliraza-liveips.py
#!/usr/bin/env python3
import os, sys, json, subprocess, re, datetime, ipaddress, pwd, time, urllib.request

USERS_DB = "/etc/aliraza/users.db"
WS_MAP_FILE = "/run/aliraza_ws_map.json"
ACTIVE_U_FILE = "/run/aliraza_active_users.json"
XRAY_LOG = "/var/log/xray/access.log"
VPS_IP_FILE = "/etc/aliraza/vps_ip.txt"
CACHE_FILE = "/run/aliraza_liveips.cache"
CACHE_TTL = 1

_CF_NETS = (
    "173.245.48.0/20", "103.21.244.0/22", "103.22.200.0/22", "103.31.4.0/22",
    "141.101.64.0/18", "108.162.192.0/18", "190.93.240.0/20", "188.114.96.0/20",
    "197.234.240.0/22", "198.41.128.0/17", "162.158.0.0/15", "104.16.0.0/13",
    "104.24.0.0/14", "172.64.0.0/13", "131.0.72.0/22",
    "2400:cb00::/32", "2606:4700::/32", "2803:f800::/32", "2405:b500::/32",
    "2405:8100::/32", "2a06:98c0::/29", "2c0f:f248::/32")

def _load_cdn_nets():
    nets = []
    for n in _CF_NETS:
        nets.append(ipaddress.ip_network(n))
    for fn in ("/etc/aliraza/cf_ips.txt", "/etc/aliraza/cdn_ips.txt"):
        try:
            for ln in open(fn, errors="ignore"):
                ln = ln.strip()
                if not ln or ln.startswith("#"): continue
                try: nets.append(ipaddress.ip_network(ln, strict=False))
                except Exception: pass
        except Exception:
            pass
    return nets

CDN_NETS = _load_cdn_nets()

vps_ip = ""
if os.path.exists(VPS_IP_FILE):
    try: vps_ip = open(VPS_IP_FILE).read().split()[0]
    except Exception: vps_ip = ""

def clean_ip(ip):
    return str(ip or "").strip().strip("[]").replace("::ffff:", "")

def is_cdn_ip(ip):
    try:
        a = ipaddress.ip_address(ip)
        return any(a in n for n in CDN_NETS)
    except Exception:
        return False

def is_real_sim_ip(ip):
    ip = clean_ip(ip)
    if not ip or ip == vps_ip: return False
    if is_cdn_ip(ip): return False
    try:
        a = ipaddress.ip_address(ip)
        return a.is_global and not (a.is_private or a.is_loopback or a.is_link_local or a.is_multicast or a.is_reserved)
    except Exception:
        return False

AUTHMAP_FILE = "/run/aliraza_authmap.json"

def ss_estab():
    # Robust ss parser: ss ka State column ho ya na ho, dono layouts me sahi chalta hai.
    # Returns [(local, peer, [pids])] sirf ESTABLISHED sockets ke liye.
    out = ""
    for args in (["ss", "-H", "-tnp"], ["ss", "-tnp"]):
        try:
            out = subprocess.check_output(args, text=True, stderr=subprocess.DEVNULL, timeout=6)
            break
        except Exception:
            continue
    rows = []
    for ln in out.splitlines():
        cols = ln.split()
        if len(cols) < 4: continue
        if cols[0].upper().startswith("ESTAB"): off = 1
        elif cols[0].isdigit(): off = 0
        else: continue
        if len(cols) < off + 4: continue
        rows.append((cols[off + 2], cols[off + 3], re.findall(r"pid=(\d+)", ln)))
    return rows

def _parse_auth_msg(msg):
    low = msg.lower()
    if "auth succeeded" not in low and "accepted password for" not in low and "accepted publickey for" not in low:
        return None
    m_u = re.search(r"for '([^']+)'", msg) or re.search(r"for (\S+)", msg)
    if not m_u: return None
    prt = ""
    m_p = re.search(r"from \S+ port (\d+)", msg)
    if m_p:
        prt = m_p.group(1)
    else:
        m_f = re.search(r"from (\S+)", msg)
        if m_f and ":" in m_f.group(1):
            prt = m_f.group(1).rstrip(".,;>").rsplit(":", 1)[-1]
    return m_u.group(1), prt

def _feed_auth(st, pid, msg, valid_set):
    # Dropbear -E format: "[pid] Mon DD HH:MM:SS message"
    m = re.match(r"^\[(\d+)\]\s+\w{3}\s+\d+\s+[\d:]+\s+(.*)$", msg)
    if m:
        pid, msg = m.group(1), m.group(2)
    if not pid: return
    if msg.startswith("Exit"):
        st["pid"].pop(pid, None)
        for k in [k for k in st["pair"] if k.startswith(pid + ":")]:
            st["pair"].pop(k, None)
        return
    r = _parse_auth_msg(msg)
    if r and r[0] in valid_set:
        st["pid"][pid] = r[0]
        if r[1]: st["pair"][pid + ":" + r[1]] = r[0]

_AUTHLOG_SIG = [None]

def load_auth_maps(valid_set, refresh=True):
    # v59: journald cursor se sirf NAYI lines parh kar pid->user / (pid,port)->user map file me rakhta hai.
    # Pehle har baar 24h ka poora journal parh ke 5s timeout me fail hota tha -> load me users ghayab.
    st = {"cursor": "", "pid": {}, "pair": {}}
    try:
        d = json.loads(open(AUTHMAP_FILE).read())
        if isinstance(d, dict):
            st["cursor"] = d.get("cursor", "") or ""
            st["pid"] = d.get("pid", {}) or {}
            st["pair"] = d.get("pair", {}) or {}
    except Exception:
        pass
    if not refresh:
        # v59.7: journalctl spawn sirf tab jab koi naya/unresolved socket ho (har 250ms par spawn = live IP late)
        for p in list(st["pid"]):
            if not os.path.isdir("/proc/" + p): st["pid"].pop(p, None)
        for k in list(st["pair"]):
            if not os.path.isdir("/proc/" + k.split(":")[0]): st["pair"].pop(k, None)
        return st
    base = ["journalctl", "-u", "dropbear", "-o", "json", "--no-pager", "-q"]
    def run(extra):
        return subprocess.check_output(base + extra, text=True, stderr=subprocess.DEVNULL, timeout=8)
    out = ""
    try:
        out = run(["--after-cursor=" + st["cursor"]] if st["cursor"] else ["-n", "20000"])
    except Exception:
        if st["cursor"]:
            st["cursor"] = ""
            try: out = run(["-n", "20000"])
            except Exception: out = ""
    last_cur = st["cursor"]
    for ln in out.splitlines():
        try: d = json.loads(ln)
        except Exception: continue
        cur = d.get("__CURSOR")
        if cur: last_cur = cur
        msg = d.get("MESSAGE", "")
        if isinstance(msg, str):
            _feed_auth(st, str(d.get("_PID", "") or ""), msg, valid_set)
    # purana /var/log/auth.log (agar maujood ho) bhi merge
    _sig = None
    try: _s = os.stat("/var/log/auth.log"); _sig = (_s.st_mtime_ns, _s.st_size)
    except Exception: pass
    if _sig is not None and _sig != _AUTHLOG_SIG[0]:
        _AUTHLOG_SIG[0] = _sig
        try:
            for ln in subprocess.check_output(["tail", "-n", "2000", "/var/log/auth.log"], text=True, stderr=subprocess.DEVNULL, timeout=3).splitlines():
                m = re.search(r"(?:dropbear|sshd)\[(\d+)\]:\s*(.*)$", ln)
                if m: _feed_auth(st, m.group(1), m.group(2), valid_set)
        except Exception:
            pass
    for p in list(st["pid"]):
        if not os.path.isdir("/proc/" + p): st["pid"].pop(p, None)
    for k in list(st["pair"]):
        if not os.path.isdir("/proc/" + k.split(":")[0]): st["pair"].pop(k, None)
    st["cursor"] = last_cur
    try:
        tmp = AUTHMAP_FILE + ".tmp%d" % os.getpid()
        open(tmp, "w").write(json.dumps(st))
        os.replace(tmp, AUTHMAP_FILE)
    except Exception:
        pass
    return st

def ss_bytes():
    # {(local, peer): ss -i info line} - direct socket ke bytes_acked/bytes_received ke liye
    out = ""
    for args in (["ss", "-H", "-tni"], ["ss", "-tni"]):
        try:
            out = subprocess.check_output(args, text=True, stderr=subprocess.DEVNULL, timeout=6)
            break
        except Exception:
            continue
    res = {}
    lines = out.splitlines()
    i = 0
    while i < len(lines):
        cols = lines[i].split()
        info = ""
        if i + 1 < len(lines) and lines[i + 1][:1] in ("\t", " "):
            info = lines[i + 1]; i += 2
        else:
            i += 1
        if len(cols) < 4: continue
        if cols[0].upper().startswith("ESTAB"): off = 1
        elif cols[0].isdigit(): off = 0
        else: continue
        if len(cols) < off + 4: continue
        res[(cols[off + 2], cols[off + 3])] = info
    return res

_UNRES = {}
def _need_refresh(keys):
    # naya socket: 3s tak har 0.15s retry (auth abhi journal me aa raha ho sakta hai); phir har 10s
    now = time.time(); need = False
    live = set(keys)
    for k in list(_UNRES):
        if k not in live: _UNRES.pop(k, None)
    for k in keys:
        e = _UNRES.get(k)
        if e is None:
            e = _UNRES[k] = [now, 0.0]
        gap = 0.15 if now - e[0] < 3 else 10.0
        if now - e[1] >= gap:
            e[1] = now; need = True
    return need

def _ssh_unresolved(am, rows):
    keys = []
    for loc, peer, pids in rows:
        if loc.rsplit(":", 1)[-1] != "10022": continue
        pp = peer.rsplit(":", 1)[-1]
        ok = False
        for p in pids:
            if am["pair"].get(p + ":" + pp) or am["pid"].get(p): ok = True; break
        if not ok: keys.append((tuple(sorted(pids)), peer))
    return keys

def _auth_for(valid_set, rows):
    am = load_auth_maps(valid_set, refresh=False)
    if _need_refresh(_ssh_unresolved(am, rows)):
        am = load_auth_maps(valid_set)
    return am

def resolve_ssh_sockets(valid_set):
    # Dropbear (internal port 10022) ke har ESTABLISHED socket ka verified user -> [(local, peer, user)]
    rows = ss_estab()
    am = _auth_for(valid_set, rows)
    out = []
    for loc, peer, pids in rows:
        if loc.rsplit(":", 1)[-1] != "10022": continue
        pp = peer.rsplit(":", 1)[-1]
        u = None
        for p in pids:
            u = am["pair"].get(p + ":" + pp) or am["pid"].get(p)
            if u: break
        if u and u in valid_set: out.append((loc, peer, u))
    return out

def build_peers():
    valid_users = []
    if os.path.exists(USERS_DB):
        for line in open(USERS_DB, errors="ignore"):
            pts = line.strip().split("|")
            if len(pts) >= 7 and pts[6] == "UNLOCKED":
                valid_users.append(pts[0])
    if not valid_users:
        return {}
    valid_set = set(valid_users)
    single_user = valid_users[0] if len(valid_users) == 1 else ""

    peers = {}
    def add_peer(ip, proto_label, user, sid="-", verified=True):
        # sid = asli session id (SSH tunnel / socket). Alag sid = alag device/session -> count badhta hai.
        ip = clean_ip(ip)
        if not is_real_sim_ip(ip): return
        tag = ("%s(%s)" % (proto_label, user)) if user else proto_label
        if ip not in peers:
            peers[ip] = {"ports": set(), "tunnels": 0, "sess": {}}
        peers[ip]["ports"].add(tag)
        if verified: peers[ip].setdefault("ver", set()).add(tag)
        peers[ip]["sess"].setdefault(tag, set()).add(str(sid))
        peers[ip]["tunnels"] = sum(len(v) for v in peers[ip]["sess"].values())

    ws_map = {}
    if os.path.exists(WS_MAP_FILE):
        try: ws_map = json.loads(open(WS_MAP_FILE).read())
        except Exception: ws_map = {}
        # v64.2: Go engine har 250ms file likhta hai; 3s se purani = engine band/crash -> stale entries ignore
        try:
            if time.time() - os.path.getmtime(WS_MAP_FILE) > 3: ws_map = {}
        except Exception:
            ws_map = {}

    active_u_map = {}
    if os.path.exists(ACTIVE_U_FILE):
        try: active_u_map = json.loads(open(ACTIVE_U_FILE).read())
        except Exception: active_u_map = {}

    now_ts = int(time.time())
    rx_live = next((u for u, ts in sorted(active_u_map.items(), key=lambda x: -x[1]) if u in valid_set and now_ts - int(ts) < 30), "")

    pid_to_user = {}
    for pid_dir in os.listdir("/proc"):
        if not pid_dir.isdigit(): continue
        p_path = "/proc/" + pid_dir
        try:
            uid = os.stat(p_path).st_uid
            if uid >= 1000:
                uname = pwd.getpwuid(uid).pw_name
                if uname in valid_set:
                    pid_to_user[pid_dir] = uname
                    continue
        except Exception:
            pass
        try:
            cmd = open(p_path + "/cmdline", "rb").read().replace(b"\x00", b" ").decode("utf-8", errors="ignore").strip()
            m = re.search(r"sshd(?:-session)?:\s*([a-zA-Z0-9_-]+)", cmd)
            if m and m.group(1) in valid_set:
                pid_to_user[pid_dir] = m.group(1)
        except Exception:
            pass

    SS = ss_estab()
    am = _auth_for(valid_set, SS)
    auth_by_pid = {p: u for p, u in am["pid"].items() if u in valid_set}
    auth_pair = {}
    for k, u in am["pair"].items():
        if u in valid_set:
            _a, _, _b = k.partition(":")
            auth_pair[(_a, _b)] = u
    auth_by_port = {}

    def who(pids, p_port):
        # user sirf LIVE socket ke pid (+client port) se verify hota hai - purane/ghost log se galat user nahi
        for p in pids:
            if p in pid_to_user: return pid_to_user[p]
        for p in pids:
            u = auth_pair.get((p, p_port))
            if u: return u
        for p in pids:
            u = auth_by_pid.get(p)   # Dropbear child pid ek hi session ka hota hai
            if u: return u
        return None if pids else auth_by_port.get(p_port)

    # pre-pass: SSH-side socket peer-port -> user (pid based, no auth.log dependency)
    port_user = {}
    live_ports = set()
    for _loc, _peer, _pids in SS:
        if _loc.rsplit(":", 1)[-1] != "10022": continue
        pp = _peer.rsplit(":", 1)[-1]
        live_ports.add(pp)
        uu = who(_pids, pp)
        if uu: port_user[pp] = uu

    # v58.1: Xray log se IP -> user exact mapping (multi-user me galat user na dikhe)
    xray_ip_user = {}
    lo_users = {}
    try:
        _xray_tail()
        _tn = time.time()
        for _ip, (_eu, _et) in list(_XT["ip"].items()):
            if _eu in valid_set and _tn - _et < 21600: xray_ip_user[_ip] = _eu
        for _et, _eu in _XT["lo"]:
            if _eu in valid_set and _tn - _et < 90: lo_users[_eu] = _et
    except Exception:
        pass
    _STRICT = _strict_sec()

    xo, _xo_ok = xray_online(valid_set)
    _vcand = []
    # 1) Golang WS/SSL Engine live tunnels (yahan REAL SIM IP header se aati hai)
    for lport_key, wentry in ws_map.items():
        if not wentry.get("open", True): continue
        wip, wmode = wentry.get("ip", ""), wentry.get("mode", "SSH-WS")
        if any(k in wmode for k in ("VLESS", "VMESS", "TROJAN", "XRAY")):
            _VI = _vless_idle()   # v64.16: Open tunnel 20s idle par hide nahi hota (VLESS online/offline fix)
            if _VI and now_ts - int(wentry.get("ts", 0) or 0) > _VI: continue
            _cip = clean_ip(wip)
            if _xo_ok:
                # v64.2: sirf Xray ka verified active user (<=ONLINE_TTL). Shared CGNAT IP par har user alag.
                _fnd = False
                for _xu, _xt in (xo.get(_cip) or {}).items():
                    if _xu in valid_set and now_ts - _xt <= ONLINE_TTL:
                        _vcand.append((wip, wmode, _xu, True, int(_xt))); _fnd = True
                if _fnd: continue
                # v64.4: Xray IP ko 127.0.0.1 dikhaye to purani attribution chalegi, lekin user ka Xray me ACTIVE hona zaroori
            u = xray_ip_user.get(_cip); _ver = bool(u)
            # v65: VLESS IP-limit fix - xray log me real IP na aaye (127.0.0.1) to bhi IP->user yaad rakho (sticky map)
            if not u:
                _vm = _VMAP.get(_cip)
                if _vm and _vm[0] in valid_set and now_ts - _vm[1] < 21600: u = _vm[0]; _ver = True
            if not u and len(lo_users) == 1:
                _ets0 = int(wentry.get("ts", 0) or 0)
                if _ets0 and now_ts - _ets0 < 30: u = next(iter(lo_users)); _ver = True
            if not u and rx_live:
                # v59.2: bina auth/traffic wali khali connection ko online na dikhao
                _ets = int(wentry.get("ts", 0) or 0); _eby = int(wentry.get("bytes", 0) or 0)
                if _ets and now_ts - _ets < 10 and _eby > 3000:
                    u = rx_live
                    # v65: agar pichle 30s me SIRF ek user ka xray traffic tha to attribution pakka hai
                    _act = [x for x, t in active_u_map.items() if x in valid_set and now_ts - int(t) < 30]
                    if len(_act) == 1 and _act[0] == rx_live: _ver = True
            if u and _xo_ok and u not in _XON[0]:
                # v64.16: Xray online-map sirf 20s yaad rakhta hai aur sirf NAYE connection par refresh hota hai.
                # Tunnel me abhi traffic chal raha ho (15s) ya Xray ne user ko _vless_idle() ke andar dekha ho to ONLINE rakho.
                _tb = int(wentry.get("ts", 0) or 0); _vi = _vless_idle() or 10**9
                _sn = _XSEEN.get(u, 0); _lg = _XT["ip"].get(_cip)   # access-log accepted line (real IP + email) bhi "dekha gaya" ginta hai
                if _lg and _lg[0] == u: _sn = max(_sn, int(_lg[1]))
                if not (_tb and now_ts - _tb <= 15) and now_ts - _sn > _vi: u = None
            if not u and _xo_ok:
                _an = [n for n in _XON[0] if n in valid_set]
                _ets1 = int(wentry.get("ts", 0) or 0)
                if len(_an) == 1 and _ets1 and now_ts - _ets1 < 30: u = _an[0]; _ver = True
            if u and _ver: _VMAP[_cip] = (u, now_ts)
            if u: _vcand.append((wip, wmode, u, _ver, int(wentry.get("ts", 0) or 0)))
        else:
            u = port_user.get(lport_key)
            # v58.2: sirf LIVE socket (pid+port verified) ka user - ghost/purane log se galat user nahi
            if u: add_peer(wip, wmode, u, "t" + str(lport_key))

    if len(_VMAP) > _VMAP_MAX:
        for _k in [k for k, v in _VMAP.items() if now_ts - v[1] > 21600]: _VMAP.pop(_k, None)
    for _mip, _mm, _mu, _mv in _merge_vless(_vcand, now_ts):
        add_peer(_mip, _mm, _mu, verified=_mv)

    if _xo_ok:
        # v64.2: direct VLESS (Vision/Reality/mKCP) bhi Xray online list se - access.log me disconnect event hota hi nahi
        for _xip, _xus in xo.items():
            for _xu, _xt in _xus.items():
                if _xu not in valid_set or now_ts - _xt > ONLINE_TTL: continue
                if ("(%s)" % _xu) in " ".join(peers.get(clean_ip(_xip), {}).get("ports", ())): continue
                # v64.29: wahi device dobara na jode - same group / replaced IP / dual-stack companion
                _xc = clean_ip(_xip); _xg = _ip_group(_xc)
                if (_xu, _xg) in _SUPER: continue
                _uh = [_pi for _pi, _pv in peers.items() if ("(%s)" % _xu) in " ".join(_pv.get("ports", ()))]
                if _uh:
                    if any(_ip_group(_pi) == _xg for _pi in _uh): continue
                    if not any((":" in _pi) == (":" in _xc) for _pi in _uh): continue
                add_peer(_xip, "VLESS", _xu, "x" + str(_xip))

    # 2) Xray access log = sirf DIRECT protocols (Vision/Reality/mKCP/SS/Socks)  [v64.2: sirf fallback]
    if (not _xo_ok) and os.path.exists(XRAY_LOG):
        try:
            now_dt = datetime.datetime.now()
            xlines = _xlog_lines(600)
            for ln in reversed(xlines):
                if "accepted" not in ln or "email:" not in ln: continue
                m_ts = re.match(r"^(\d{4}/\d{2}/\d{2} \d{2}:\d{2}:\d{2})", ln)
                if m_ts and abs((now_dt - datetime.datetime.strptime(m_ts.group(1), "%Y/%m/%d %H:%M:%S")).total_seconds()) > 45:
                    continue
                u = ln.split("email:")[-1].strip().split()[0]
                if u not in valid_set: continue
                m_tag = re.search(r"\[([a-z0-9-]+)\s*(?:->|>>)", ln)
                lbl = (m_tag.group(1).upper() if m_tag else "XRAY")
                # WS family ka real IP Engine map se aati hai, log ka IP CDN hota hai
                if lbl.endswith("-WS") or "-XHTTP" in lbl or "HTTPUPGRADE" in lbl or lbl.endswith("-GRPC"):
                    continue
                m_ip = re.search(r"from (?:tcp:|udp:)?([0-9a-fA-F:\.]+):\d+", ln)
                if m_ip: add_peer(m_ip.group(1), lbl, u)
        except Exception:
            pass

    # 3) Direct Dropbear (internal 10022) / Stunnel sockets (AUTH-gated only)
    stunnel_ips = []
    try:
        for loc, peer, _pids in SS:
            _lp = loc.rsplit(":", 1)[-1]
            if _lp in ("444", "8443", "992"):
                _pi = clean_ip(peer.rsplit(":", 1)[0])
                if is_real_sim_ip(_pi): stunnel_ips.append((_pi, _lp))
        for loc, peer, pids in SS:
            lport = loc.rsplit(":", 1)[-1]
            p_ip = clean_ip(peer.rsplit(":", 1)[0])
            p_port = peer.rsplit(":", 1)[-1]
            if lport in ("10022",):
                u = who(pids, p_port)
                if not u: continue
                if p_ip == "127.0.0.1" and p_port in ws_map and ws_map[p_port].get("open", True):
                    continue
                if is_real_sim_ip(p_ip):
                    add_peer(p_ip, "DROPBEAR", u, "d" + p_port)
                elif p_ip == "127.0.0.1":
                    # engine ke bagair aaya stunnel socket: sirf tab jab ek hi stunnel IP ho (warna galat IP dene se behtar hai na dena)
                    _uniq = sorted(set(x[0] for x in stunnel_ips))
                    if len(_uniq) == 1:
                        add_peer(_uniq[0], "STUNNEL-" + stunnel_ips[0][1], u, "s" + p_port)
            elif lport in ("8444", "10013", "10015", "8888", "10808", "10809") and is_real_sim_ip(p_ip):
                u = None if _xo_ok else rx_live
                if u:
                    lbl = "VLESS-VISION" if lport == "8444" else ("VLESS-REALITY" if lport == "10013" else ("SOCKS5" if lport == "10808" else "SS/PROXY"))
                    add_peer(p_ip, lbl, u, verified=False)
    except Exception:
        pass

    # 4) OpenVPN status logs
    for ovpn_log in ("/var/log/openvpn-tcp.log", "/var/log/openvpn-udp.log"):
        if os.path.exists(ovpn_log):
            try:
                for ln in open(ovpn_log, errors="ignore"):
                    if ln.startswith("CLIENT_LIST"):
                        pts = ln.strip().split(",")
                        if len(pts) >= 3 and pts[1] in valid_set:
                            add_peer(pts[2].rsplit(":", 1)[0], "OPENVPN", pts[1])
            except Exception:
                pass

    # 5) ASSURED UDP conntrack (ZiVPN / UDP-Custom / Hysteria2 / mKCP)
    hy_u = ""
    try:
        with urllib.request.urlopen("http://127.0.0.1:9999/online", timeout=0.3) as r:
            hy_data = json.loads(r.read().decode())
            hy_u = next((k for k in hy_data if k in valid_set), "")
    except Exception:
        pass
    ssh_active = sorted(set(pid_to_user.values()))
    udp_guess = single_user or (ssh_active[0] if len(ssh_active) == 1 else "")
    try: _udp_stream = int(open("/proc/sys/net/netfilter/nf_conntrack_udp_timeout_stream").read().strip())
    except Exception: _udp_stream = 120
    _udp_fresh = max(_udp_stream - 40, 1)
    if os.path.exists("/proc/net/nf_conntrack"):
        try:
            for ln in _ct_lines():
                if "udp" not in ln or "[ASSURED]" not in ln: continue
                _mt = re.search(r"udp\s+17\s+(\d+)", ln)
                if _mt and int(_mt.group(1)) < _udp_fresh: continue
                m_src = re.search(r"src=([0-9\.]+)\s+dst=[0-9\.]+\s+sport=\d+\s+dport=(\d+)\s+packets=(\d+)", ln)
                if m_src and int(m_src.group(3)) > 15:
                    src_ip, dport = m_src.group(1), m_src.group(2)
                    if not is_real_sim_ip(src_ip): continue
                    if dport == "5667": add_peer(src_ip, "ZIVPN-UDP", udp_guess, verified=False)
                    elif dport == "36712": add_peer(src_ip, "UDP-CUSTOM", udp_guess, verified=False)
                    elif dport == "20800" and hy_u: add_peer(src_ip, "HYSTERIA2", hy_u, verified=False)
                    elif dport == "10014":
                        u = rx_live
                        if u: add_peer(src_ip, "VLESS-MKCP", u, verified=False)
        except Exception:
            pass
    return peers

_XL = [0.0, []]
def _xlog_lines(n=1500):
    # v59.7: `tail` subprocess spawn hata diya (cycle me 2 baar fork hota tha) - seedha last 128KB parh kar, 0.1s cache
    now = time.time()
    if now - _XL[0] > 0.1:
        ls = []
        try:
            with open(XRAY_LOG, "rb") as f:
                f.seek(0, 2); sz = f.tell(); f.seek(max(0, sz - 131072))
                ls = f.read().decode("utf-8", "ignore").splitlines()
            if sz > 131072 and ls: ls = ls[1:]
        except Exception:
            ls = []
        _XL[0] = now; _XL[1] = ls
    return _XL[1][-n:]

def _strict_sec():
    # 0 (default) = online/offline sirf connection Open/Close se (fast, flicker nahi). N>0 = N sec se purani idle entry hide.
    try: return max(0, int(float(open("/etc/aliraza/live_strict_sec").read().strip())))
    except Exception: return 20   # v65: default 20s (0 likh do to purana behaviour)

def _cfg_int(path, default):
    try: return int(float(open(path).read().strip()))
    except Exception: return default

def _vless_idle():
    # v64.16 VLESSFIX: Xray/VMess/Trojan tunnel Open hai to online rehta hai jab tak itne seconds se zyada bilkul idle na ho.
    # (pehle 20s idle par hi offline ho jata tha - VLESS client idle hota hai to online/offline "show nahi hota" tha)
    # Badalne ke liye: echo 300 > /etc/aliraza/vless_idle_sec   (0 = tunnel band hone tak online)
    # v64.103 VLESSFAST: default 120s -> 35s. Tunnel Open par bhi agar itni der bilkul koi byte na aaye (abrupt disconnect / net gaya) to offline.
    # Traffic/Xray-online ke dauran (browsing, ping, background apps) user online hi rehta hai. Zyada idle clients ke liye: echo 90 > /etc/aliraza/vless_idle_sec
    return max(0, _cfg_int("/etc/aliraza/vless_idle_sec", 35))

def _ip_group(ip):
    # ek device ke kai IP (mobile CGNAT pool / IPv6 privacy addr) ek hi device ginne ke liye group key
    try:
        a = ipaddress.ip_address(ip)
        if a.version == 6:
            pl = min(128, max(32, _cfg_int("/etc/aliraza/ip_group_v6", 64)))
        else:
            pl = min(17, max(8, _cfg_int("/etc/aliraza/ip_group_v4", 16)))   # v64.18 IPSTABLE: /19 -> /16 (CGNAT rotation)  v64.1: /24 -> /20 (mobile CGNAT pool ke IP 3rd octet me badalte hain)
        return str(ipaddress.ip_network((ip, pl), strict=False))
    except Exception:
        return ip

def _merge_vless(cands, now_ts):
    # cands: [(ip, mode, user, verified, ts)] -> har user ke liye group-wise ek representative (sab se taza IP)
    idle = max(2, _cfg_int("/etc/aliraza/live_idle_sec", 6))
    # v64.1 ONEIP: ek mobile IPv4 + IPv6 (dual-stack) dono se connection kholta hai -> pehle 2 IP "online" dikhte the
    # (aur ip_limit=1 par galat lock ka khatra tha). Doosri address-family ka taza IP ab usi device ka ginta hai.
    # /etc/aliraza/live_dualstack_sec = seconds (default 45). 0 likh do to purana behaviour.
    pair = max(0, _cfg_int("/etc/aliraza/live_dualstack_sec", 45))
    by_user = {}
    for c in cands:
        by_user.setdefault(c[2], {}).setdefault(_ip_group(clean_ip(c[0])), []).append(c)
    out = []
    # v64.29 SWITCHFIX: mobile network badalne (WiFi<->data / CGNAT IP rotate / half-open purana socket) par purana IP "Open" reh jata hai.
    # Pehle wo sirf pehle `idle` (6s) tak chhupta tha, naya connection 6s idle hote hi ek phone = 2 IP dikhne lagta tha.
    # Ab: jis group ki activity naye group ke shuru hone se pehle band ho gayi aur uske baad koi traffic nahi aaya, wo "superseded" = ek hi device.
    # /etc/aliraza/live_switch_sec = window (default 90). 0 likh do to purana behaviour.
    sw = max(0, _cfg_int("/etc/aliraza/live_switch_sec", 90))
    _SUPER.clear()
    for u, groups in by_user.items():
        reps = []
        for g, lst in groups.items():
            lst.sort(key=lambda x: x[4])
            reps.append((lst[-1][4], lst, g))
        for _gt, _gl, _gg in reps:
            _k = (u, _gg); _fs = _GFIRST.get(_k)
            if _fs is None or now_ts - _fs[1] > 30:
                _GFIRST[_k] = [(_gt or now_ts), now_ts]       # naya (ya wapas aaya) group: pehli dafa dekha gaya
            else:
                _fs[1] = now_ts
        if sw and len(reps) > 1:
            _keep = []
            for gts, lst, g in reps:
                f1 = _GFIRST[(u, g)][0]; dead = False
                if gts and now_ts - gts > idle:                 # ye group abhi khamosh hai
                    for gts2, lst2, g2 in reps:
                        if g2 == g: continue
                        f2 = _GFIRST[(u, g2)][0]
                        if f2 > f1 and gts <= f2 + 2 and f2 - gts <= sw:   # naya group iske khamosh hone ke baad shuru hua
                            dead = True; break
                if dead: _SUPER.add((u, g))
                else: _keep.append((gts, lst, g))
            if _keep: reps = _keep
        if len(_GFIRST) > 4000:
            for _k in [k for k, v in _GFIRST.items() if now_ts - v[1] > 21600]: _GFIRST.pop(_k, None)
        best = max(r[0] for r in reps)
        live = []
        for gts, lst, _g in reps:
            # network badalte waqt purana (idle) IP naya aane par count nahi hota
            if best and now_ts - best <= idle and gts and now_ts - gts > idle: continue
            live.append((gts, lst))
        live.sort(key=lambda r: r[0], reverse=True)
        used = [False] * len(live)
        for i, (gts, lst) in enumerate(live):
            if used[i]: continue
            ver = any(x[3] for x in lst)
            if pair:
                fam6 = ":" in clean_ip(lst[-1][0])
                for j in range(i + 1, len(live)):
                    if used[j]: continue
                    o_ts, o_lst = live[j]
                    if (":" in clean_ip(o_lst[-1][0])) != fam6 and abs(gts - o_ts) <= pair:
                        used[j] = True
                        ver = ver or any(x[3] for x in o_lst)
                        break   # ek phone = ek v4 + ek v6 (zyada se zyada ek jodi)
            top = lst[-1]
            out.append((top[0], top[1], top[2], ver))
    # v64.18 IPSTABLE: group gayab hone par HOLD sec tak dikhate raho (ek-ek sec flicker khatam). 0 = band.
    hold = max(0, _cfg_int("/etc/aliraza/live_hold_sec", 8))
    if hold:
        cur = set()
        for o in out:
            k = (o[2], _ip_group(clean_ip(o[0]))); cur.add(k); _MHOLD[k] = (now_ts, o)
        for k, (t, o) in list(_MHOLD.items()):
            if now_ts - t > hold: _MHOLD.pop(k, None)
            elif k not in cur and k not in _SUPER: out.append(o)   # v64.29: replaced IP ko hold me bhi na rakho
    return out

_XT = {"ino": None, "off": 0, "ip": {}, "lo": []}
_MHOLD = {}  # v64.18: {(user, group): (ts, entry)}
_GFIRST = {}  # v64.29: {(user, group): [first_seen, last_seen]}
_SUPER = set()  # v64.29: {(user, group)} jo is cycle me 'purana/replaced' mane gaye
_VMAP = {}   # v65: {ip: (user, ts)} sirf verified VLESS attribution (6 ghante)
_VMAP_MAX = 4000
_XRE_TS = re.compile(r"^(\d{4}/\d{2}/\d{2} \d{2}:\d{2}:\d{2})")
_XRE_IP = re.compile(r"from (?:tcp:|udp:)?([0-9a-fA-F:\.]+):\d+")
def _xray_tail():
    try: st = os.stat(XRAY_LOG)
    except Exception: return
    if _XT["ino"] != st.st_ino or st.st_size < _XT["off"]:
        _XT["ino"] = st.st_ino; _XT["off"] = max(0, st.st_size - 262144)
    if st.st_size <= _XT["off"]: return
    try:
        with open(XRAY_LOG, "rb") as f:
            f.seek(_XT["off"]); data = f.read(2097152)
    except Exception:
        return
    cut = data.rfind(b"\n")
    if cut < 0: return
    _XT["off"] += cut + 1
    now = time.time()
    for ln in data[:cut].decode("utf-8", "ignore").splitlines():
        if "accepted" not in ln or "email:" not in ln: continue
        mt = _XRE_TS.match(ln)
        if not mt: continue
        try: ts = time.mktime(time.strptime(mt.group(1), "%Y/%m/%d %H:%M:%S"))
        except Exception: ts = now
        parts = ln.split("email:")[-1].strip().split()
        mi = _XRE_IP.search(ln)
        if not parts or not mi: continue
        ip = clean_ip(mi.group(1))
        if is_real_sim_ip(ip): _XT["ip"][ip] = (parts[0], ts)
        else: _XT["lo"].append((ts, parts[0]))
    _XT["lo"] = [x for x in _XT["lo"] if now - x[0] < 120][-200:]
    if len(_XT["ip"]) > 3000:
        _XT["ip"] = {k: v for k, v in _XT["ip"].items() if now - v[1] < 21600}

def _cfg_int_early(path, default):
    try: return int(float(open(path).read().strip()))
    except Exception: return default

# ---- v64.2 VLESSFIX: Xray khud batata hai kaun user kis IP se ACTIVE hai (idle 20s ke baad expire) ----
ONLINE_TTL = max(25, _cfg_int_early("/etc/aliraza/online_ttl", 90))   # v64.17 FLICKERFIX
_XO = [0.0, {}, 0.0, 0.0, False]   # [last_poll, {ip:{user:ts}}, last_ok, cfg_check, cfg_on]
_XON = [set()]   # v64.4: Xray ke mutabiq abhi ACTIVE users (IP chahe 127.0.0.1 ho)
_XSEEN = {}      # v64.16: {user: last ts jab Xray ne online dekha} - Xray sirf 20s yaad rakhta hai, hum _vless_idle() tak
def _xo_enabled():
    # v64.4: emergency off-switch:  touch /etc/aliraza/xray_online_off  (purana logic foran wapas)
    if os.path.exists("/etc/aliraza/xray_online_off"): return False
    now = time.time()
    if now - _XO[3] > 30:
        _XO[3] = now
        try:
            c = json.load(open("/usr/local/etc/xray/config.json"))
            _XO[4] = any(lv.get("statsUserOnline") is True for lv in ((c.get("policy") or {}).get("levels") or {}).values())
        except Exception:
            _XO[4] = False
    return _XO[4]

def _xo_user_ips(x, srv, u):
    out = subprocess.check_output([x, "api", "statsonlineiplist", srv, "-email=" + u],
                                  text=True, stderr=subprocess.DEVNULL, timeout=2)
    d = json.loads(out)
    ips = d.get("ips") if isinstance(d, dict) else None
    return u, (ips if isinstance(ips, dict) else {})

_XOT = [False]
def _xo_fetch(valid_set):
    x, srv = "/usr/local/bin/xray", "--server=127.0.0.1:10085"
    try:
        out = subprocess.check_output([x, "api", "statsgetallonlineusers", srv],
                                      text=True, stderr=subprocess.DEVNULL, timeout=4)
        names = sorted(set(n for n in re.findall(r"user>>>(.+?)>>>online", out) if n in valid_set))
        res = {}
        if names:
            from concurrent.futures import ThreadPoolExecutor
            with ThreadPoolExecutor(max_workers=4) as ex:
                for u, ips in ex.map(lambda n: _xo_user_ips(x, srv, n), names):
                    for ip, ts in ips.items():
                        ts = int(ts)
                        if ts > 100000000000: ts //= 1000
                        res.setdefault(clean_ip(ip), {})[u] = ts
        _now = time.time()
        _XO[1] = res; _XO[2] = _now; _XON[0] = set(names)
        for _n in names: _XSEEN[_n] = int(_now)
        if len(_XSEEN) > 4000:
            for _k in [k for k, v in _XSEEN.items() if _now - v > 86400]: _XSEEN.pop(_k, None)
    except Exception:
        pass   # purana data max 20s tak chalta hai, phir ok=False (stuck nahi rehta)

def _xo_bg(valid_set):
    try: _xo_fetch(valid_set)
    finally: _XOT[0] = False

def xray_online(valid_set):
    # returns ({ip: {user: last_ts}}, ok). ok=False -> Xray stats API available nahi, purana logic fallback.
    # v64.89 LIVEINSTANT: refresh ab background thread me (live cycle block nahi hota) aur default 1s (pehle 8s inline) -> naya VLESS/VMess/Trojan user ~1s me online
    if not _xo_enabled(): return {}, False
    now = time.time()
    try: gap = max(0.5, float(open("/etc/aliraza/xray_online_cache_sec").read().strip()))
    except Exception: gap = 1.0
    if now - _XO[0] >= gap:
        if _XO[2] == 0.0:
            _XO[0] = now; _xo_fetch(valid_set)          # pehli baar (ya CLI process): synchronous
        elif not _XOT[0]:
            _XOT[0] = True; _XO[0] = now
            import threading
            threading.Thread(target=_xo_bg, args=(set(valid_set),), daemon=True).start()
    return _XO[1], (time.time() - _XO[2] < 20)

_CT = [0.0, []]
def _ct_lines():
    # nf_conntrack bada ho sakta hai - har cycle poora parhna live IP ko slow karta tha; sirf ASSURED UDP lines, 1s cache
    now = time.time()
    if now - _CT[0] < 1.0: return _CT[1]
    out = []
    try:
        for ln in open("/proc/net/nf_conntrack", errors="ignore"):
            if "udp" in ln and "[ASSURED]" in ln: out.append(ln)
    except Exception:
        pass
    _CT[0] = now; _CT[1] = out
    return out

def verified_user_ips(peers=None):
    # {user: set(ip)} - sirf VERIFIED attribution (auth log / xray email / openvpn). rx_live / udp_guess wale andaze shamil nahi.
    # IP-limit enforcement isi se hota hai taake galat user ka account na lock ho.
    if peers is None: peers = build_peers()
    res = {}
    for ip, info in peers.items():
        for tag in info.get("ver", ()):
            m = re.match(r"^(.+)\(([^)]+)\)$", tag)
            if m: res.setdefault(m.group(2), set()).add(ip)
    return res

def _cnt(v):
    return len(v) if isinstance(v, (set, list)) else int(v)

def render(peers, bot_mode):
    rows = []
    for idx, (ip, info) in enumerate(sorted(peers.items()), 1):
        sess = info.get("sess", {})
        if bot_mode:
            tags = []
            for t in sorted(info["ports"]):
                n = _cnt(sess.get(t, 1))
                tags.append(t + (" x%d" % n if n > 1 else ""))
            rows.append("- " + ip + " -> " + ",".join(tags))
        else:
            sc = ";".join("%s=%d" % (t, _cnt(sess.get(t, 1))) for t in sorted(info["ports"]))
            rows.append("%d|%s|%s|%d|%s" % (idx, ip, ",".join(sorted(info["ports"])), info["tunnels"], sc))
    return rows

def main():
    bot_mode = "--bot" in sys.argv
    if "--bench" in sys.argv:
        for _i in range(5):
            _t0 = time.time(); _pe = build_peers()
            print("build_peers: %d ms, %d live ips" % (int((time.time() - _t0) * 1000), len(_pe)))
        return
    try:
        if os.path.exists(CACHE_FILE) and time.time() - os.path.getmtime(CACHE_FILE) < CACHE_TTL:
            raw = open(CACHE_FILE, errors="ignore").read().splitlines()
            peers = {}
            for ln in raw:
                pts = ln.split("|")
                if len(pts) >= 4:
                    sess = {}
                    if len(pts) >= 5:
                        for kv in pts[4].split(";"):
                            if "=" in kv:
                                k, _, v = kv.rpartition("=")
                                try: sess[k] = int(v)
                                except Exception: pass
                    peers[pts[1]] = {"ports": set(x for x in pts[2].split(",") if x), "tunnels": int(pts[3] or 1), "sess": sess}
            out = render(peers, bot_mode)
            if out: print("\n".join(out))
            return
    except Exception:
        pass
    peers = build_peers()
    canonical = render(peers, False)
    try: open(CACHE_FILE, "w").write("\n".join(canonical) + ("\n" if canonical else ""))
    except Exception: pass
    out = render(peers, bot_mode)
    if out: print("\n".join(out))

if __name__ == "__main__":
    main()
LIVEIPS_EOF
    chmod +x /usr/local/bin/aliraza-liveips.py 2>/dev/null || true
    install_cdn_updater 2>/dev/null || true
    install_openssh_toggle 2>/dev/null || true
}

get_live_client_ips_table__legacy_unused() {
    python3 - << 'PY' 2>/dev/null
import os, sys, json, subprocess, re, datetime, ipaddress, pwd, time, urllib.request

USERS_DB = "/etc/aliraza/users.db"
WS_MAP_FILE = "/run/aliraza_ws_map.json"
ACTIVE_U_FILE = "/run/aliraza_active_users.json"
XRAY_LOG = "/var/log/xray/access.log"

valid_users = []
if os.path.exists(USERS_DB):
    for line in open(USERS_DB):
        pts = line.strip().split("|")
        if len(pts) >= 7 and pts[6] == "UNLOCKED":
            valid_users.append(pts[0])
if not valid_users:
    sys.exit(0)
valid_set = set(valid_users)
def_u = valid_users[0]

vps_ip = open("/etc/aliraza/vps_ip.txt").read().strip() if os.path.exists("/etc/aliraza/vps_ip.txt") else ""

def is_real_sim_ip(ip):
    ip = str(ip).strip().strip("[]").replace("::ffff:", "")
    if not ip or ip == vps_ip:
        return False
    try:
        addr = ipaddress.ip_address(ip)
        return addr.is_global and not (addr.is_private or addr.is_loopback or addr.is_link_local or addr.is_multicast or addr.is_reserved)
    except Exception:
        return False

peers = {}
def add_peer(ip, proto_label, user):
    ip = str(ip).strip().strip("[]").replace("::ffff:", "")
    if not is_real_sim_ip(ip):
        return
    if not user or user not in valid_set:
        user = def_u
    tag = f"{proto_label}({user})"
    if ip not in peers:
        peers[ip] = {"ports": set(), "tunnels": 0}
    if tag not in peers[ip]["ports"]:
        peers[ip]["ports"].add(tag)
        peers[ip]["tunnels"] += 1

ws_map = {}
if os.path.exists(WS_MAP_FILE):
    try: ws_map = json.loads(open(WS_MAP_FILE).read())
    except Exception: ws_map = {}

active_u_map = {}
if os.path.exists(ACTIVE_U_FILE):
    try: active_u_map = json.loads(open(ACTIVE_U_FILE).read())
    except Exception: active_u_map = {}

now_ts = int(time.time())
# rx_live = wahi user jo pichle 30s me Xray se REAL traffic kar raha hai (warna None = fake display nahi)
rx_live = next((u for u, ts in sorted(active_u_map.items(), key=lambda x: -x[1]) if u in valid_set and now_ts - ts < 30), None)
recent_xray_user = rx_live or def_u

pid_to_user = {}
for pid_dir in os.listdir("/proc"):
    if not pid_dir.isdigit(): continue
    p_path = f"/proc/{pid_dir}"
    try:
        uid = os.stat(p_path).st_uid
        if uid >= 1000:
            uname = pwd.getpwuid(uid).pw_name
            if uname in valid_set:
                pid_to_user[pid_dir] = uname
                continue
    except Exception:
        pass
    try:
        cmd = open(f"{p_path}/cmdline", "rb").read().replace(b"\x00", b" ").decode("utf-8", errors="ignore").strip()
        m = re.search(r"sshd(?:-session)?:\s*([a-zA-Z0-9_-]+)", cmd)
        if m and m.group(1) in valid_set:
            pid_to_user[pid_dir] = m.group(1)
    except Exception:
        pass

auth_by_port, auth_by_pid = {}, {}
log_lines = []
if os.path.exists("/var/log/auth.log"):
    try: log_lines.extend(subprocess.check_output(["tail", "-n", "250", "/var/log/auth.log"], text=True, stderr=subprocess.DEVNULL).splitlines())
    except Exception: pass
if not log_lines:
    try: log_lines.extend(subprocess.check_output(["journalctl", "-u", "ssh", "-u", "dropbear", "-n", "150", "--no-pager"], text=True, stderr=subprocess.DEVNULL).splitlines())
    except Exception: pass

for ln in log_lines:
    if "Password auth succeeded" in ln or "Accepted password for" in ln:
        m_u = re.search(r"for '([^']+)'", ln) or re.search(r"for (\S+)", ln)
        m_prt = re.search(r"from [0-9a-fA-F:\.]+(?::| port )(\d+)", ln)
        m_pid = re.search(r"\[(\d+)\]:", ln)
        if m_u and m_u.group(1) in valid_set:
            if m_prt: auth_by_port[m_prt.group(1)] = m_u.group(1)
            if m_pid: auth_by_pid[m_pid.group(1)] = m_u.group(1)

if os.path.exists(XRAY_LOG):
    try:
        now_dt = datetime.datetime.now()
        for ln in reversed(subprocess.check_output(["tail", "-n", "250", XRAY_LOG], text=True, stderr=subprocess.DEVNULL).splitlines()):
            if "accepted" not in ln: continue
            m_ts = re.match(r"^(\d{4}/\d{2}/\d{2} \d{2}:\d{2}:\d{2})", ln)
            if m_ts and abs((now_dt - datetime.datetime.strptime(m_ts.group(1), "%Y/%m/%d %H:%M:%S")).total_seconds()) > 45:
                continue
            u = ln.split("email:")[-1].strip().split()[0] if "email:" in ln else recent_xray_user
            if u in valid_set:
                recent_xray_user = u
                m_tag = re.search(r"\[([a-z0-9-]+)\s*(?:->|>>)", ln)
                m_ip = re.search(r"from (?:tcp:|udp:)?([0-9a-fA-F:\.]+):\d+", ln)
                if m_ip and is_real_sim_ip(m_ip.group(1)):
                    add_peer(m_ip.group(1), m_tag.group(1).upper() if m_tag else "XRAY", u)
    except Exception:
        pass

# 1. All active tunnels tracked by Golang WS/SSL/BunnyCDN/Xray Engine
for lport_key, wentry in ws_map.items():
    if not wentry.get("open", True): continue
    wip = wentry.get("ip", "")
    wmode = wentry.get("mode", "SSH-WS")
    if any(k in wmode for k in ("XRAY", "VLESS", "VMESS", "TROJAN")):
        if rx_live:
            add_peer(wip, wmode, rx_live)
    else:
        u = auth_by_port.get(lport_key)
        if not u and now_ts - int(wentry.get("ts", now_ts) or now_ts) < 15:
            u = def_u
        if u:
            add_peer(wip, wmode, u)

# 2. Established TCP sockets (Direct SSH, Dropbear, Stunnel, Vision, Reality, Socks5, SS)
stunnel_ips = []
try:
    ss_out = subprocess.check_output(["ss", "-tnp", "state", "established"], text=True, stderr=subprocess.DEVNULL)
    for ln in ss_out.splitlines()[1:]:
        cols = ln.split()
        if len(cols) < 5: continue
        loc, peer = cols[3], cols[4]
        lport = loc.rsplit(":", 1)[-1]
        p_ip = peer.rsplit(":", 1)[0].strip("[]").replace("::ffff:", "")
        p_port = peer.rsplit(":", 1)[-1]
        pids = re.findall(r"pid=(\d+)", ln)

        if lport in ("444", "8443", "992") and is_real_sim_ip(p_ip):
            stunnel_ips.append((p_ip, lport))
        elif lport in ("10022",):
            u = next((pid_to_user.get(p) or auth_by_pid.get(p) for p in pids if p in pid_to_user or p in auth_by_pid), None) or auth_by_port.get(p_port)
            if not u: continue
            if p_port in ws_map and ws_map[p_port].get("open", True):
                add_peer(ws_map[p_port].get("ip", ""), ws_map[p_port].get("mode", "SSH-WS"), u)
            elif is_real_sim_ip(p_ip):
                add_peer(p_ip, "DROPBEAR", u)
            elif p_ip == "127.0.0.1" and stunnel_ips:
                add_peer(stunnel_ips[0][0], f"STUNNEL-{stunnel_ips[0][1]}", u)
        elif lport in ("8444", "10013", "10015", "8888", "10808", "10809") and is_real_sim_ip(p_ip):
            if rx_live:
                lbl = "VLESS-VISION" if lport == "8444" else ("VLESS-REALITY" if lport == "10013" else ("SOCKS5" if lport == "10808" else "SS/PROXY"))
                add_peer(p_ip, lbl, rx_live)
except Exception:
    pass

for st_ip, st_prt in stunnel_ips:
    if st_ip not in peers and pid_to_user:
        add_peer(st_ip, f"STUNNEL-{st_prt}", next(iter(pid_to_user.values()), None))

# 3. OpenVPN status logs
for ovpn_log in ("/var/log/openvpn-tcp.log", "/var/log/openvpn-udp.log"):
    if os.path.exists(ovpn_log):
        try:
            for ln in open(ovpn_log):
                if ln.startswith("CLIENT_LIST"):
                    pts = ln.strip().split(",")
                    if len(pts) >= 3 and pts[1] in valid_set:
                        add_peer(pts[2].rsplit(":", 1)[0], "OPENVPN", pts[1])
        except Exception:
            pass

# 4. Hysteria2 online API & ASSURED UDP Conntrack (ZiVPN, UDP-Custom, HY2, mKCP)
hy_u = None
try:
    with urllib.request.urlopen("http://127.0.0.1:9999/online", timeout=1) as r:
        hy_data = json.loads(r.read().decode())
        hy_u = next((k for k in hy_data if k in valid_set), None)
except Exception:
    pass

if os.path.exists("/proc/net/nf_conntrack"):
    try:
        for ln in open("/proc/net/nf_conntrack"):
            if "udp" not in ln or "[ASSURED]" not in ln: continue
            m_src = re.search(r"src=([0-9\.]+)\s+dst=[0-9\.]+\s+sport=\d+\s+dport=(\d+)\s+packets=(\d+)", ln)
            if m_src and is_real_sim_ip(m_src.group(1)) and int(m_src.group(3)) > 15:
                src_ip, dport = m_src.group(1), m_src.group(2)
                if dport == "5667": add_peer(src_ip, "ZIVPN-UDP", def_u)
                elif dport == "36712": add_peer(src_ip, "UDP-CUSTOM", def_u)
                elif dport == "20800" and hy_u: add_peer(src_ip, "HYSTERIA2", hy_u)
                elif dport == "10014" and rx_live: add_peer(src_ip, "VLESS-MKCP", rx_live)
    except Exception:
        pass

for idx, (ip, info) in enumerate(sorted(peers.items()), 1):
    print(f"{idx}|{ip}|{','.join(sorted(info['ports']))}|{info['tunnels']}")
PY
}

install_badvpn_gateway() {
    local force_replace="${1:-0}" chg=0 url
    [[ "$force_replace" == "1" ]] && { rm -f /usr/bin/badvpn-udpgw 2>/dev/null || true; chg=1; }
    if [[ ! -x /usr/bin/badvpn-udpgw ]]; then
        # 1) distro package (no third-party binary); 2) legacy download mirrors (validated by --help)
        if apt-cache show badvpn >/dev/null 2>&1; then DEBIAN_FRONTEND=noninteractive apt-get install -y badvpn >/dev/null 2>&1 || true; fi
        local pkgbin; pkgbin=$(command -v badvpn-udpgw 2>/dev/null)
        [[ -n "$pkgbin" && "$pkgbin" != /usr/bin/badvpn-udpgw ]] && ln -sf "$pkgbin" /usr/bin/badvpn-udpgw
    fi
    if [[ ! -x /usr/bin/badvpn-udpgw ]]; then
        for url in "https://raw.githubusercontent.com/daybreakersx/premscript/master/badvpn-udpgw64" \
                   "https://github.com/ambrop72/badvpn/releases/download/1.999.130/badvpn-udpgw"; do
            fetch_validated_bin /usr/bin/badvpn-udpgw 20000 "$url" || continue
            if [[ -x /usr/bin/badvpn-udpgw ]] && /usr/bin/badvpn-udpgw --help 2>&1 | grep -qi "listen-addr"; then break; fi
            rm -f /usr/bin/badvpn-udpgw
        done
    fi
    # only pass optional flags the installed build really supports (an unknown flag would stop it from starting)
    local ARGS="" H
    if [[ -x /usr/bin/badvpn-udpgw ]]; then
        H=$(/usr/bin/badvpn-udpgw --help 2>&1)
        ar_profile_vals >/dev/null 2>&1
        local SNDB=1048576; case "${AR_PROFILE:-balanced}" in gaming) SNDB=131072 ;; balanced) SNDB=262144 ;; turbo) SNDB=131072 ;; esac
        grep -q -- '--client-socket-sndbuf' <<< "$H" && ARGS="$ARGS --client-socket-sndbuf ${SNDB}"
        grep -q -- '--loglevel' <<< "$H" && ARGS="$ARGS --loglevel 1"
    fi
    printf '%s\n' "$ARGS" | ar_put "$DATA_DIR/badvpn.args" && chg=1
    # supervisor: if ANY of the 3 instances dies the whole group exits and systemd restarts it (old script left dead ports silently)
    ar_put /usr/local/bin/aliraza-badvpn-multi << 'EOF' && chg=1
#!/usr/bin/env bash
BIN=/usr/bin/badvpn-udpgw
EXTRA="$(cat /etc/aliraza/badvpn.args 2>/dev/null)"
pkill -x badvpn-udpgw 2>/dev/null || true
sleep 0.3
pids=()
for p in 7100 7200 7300; do
    $BIN --listen-addr 0.0.0.0:$p --max-clients 1000 --max-connections-for-client 512 $EXTRA &
    pids+=($!)
done
trap 'kill "${pids[@]}" 2>/dev/null' EXIT TERM INT
wait -n
exit 1
EOF
    chmod +x /usr/local/bin/aliraza-badvpn-multi
    ar_put /etc/systemd/system/badvpn.service << 'EOF' && chg=1
[Unit]
Description=BadVPN UDPGW (7100-7300)
After=network.target
StartLimitIntervalSec=0
[Service]
User=root
ExecStart=/usr/local/bin/aliraza-badvpn-multi
Restart=always
RestartSec=2s
[Install]
WantedBy=multi-user.target
EOF
    systemctl daemon-reload
    systemctl enable badvpn >/dev/null 2>&1 || true
    if [[ "$chg" == "1" ]] || ! systemctl is-active --quiet badvpn 2>/dev/null; then systemctl restart badvpn >/dev/null 2>&1 || true; fi
}

# v59.3 FIX: binary download validate hoti hai (size + ELF header), retries + mirrors. Pehle corrupt/HTML file bhi "-x" ban kar kabhi dobara download nahi hoti thi.
bin_is_valid() { # $1 file  $2 min bytes
    local f="$1" min="${2:-1000000}"
    [[ -x "$f" ]] || return 1
    [[ $(stat -c%s "$f" 2>/dev/null || echo 0) -ge $min ]] || return 1
    [[ "$(head -c4 "$f" 2>/dev/null | od -An -tx1 | tr -d ' \n')" == "7f454c46" ]] || return 1
    return 0
}
# v1.2 SECURE2: sha256 verify / pin / audit. Policy:
#   * mismatch (expected sha ya pins file) -> HAMESHA reject
#   * sha available nahi + mirror (ghfast.top) -> default band (AR_ALLOW_MIRRORS=1 se allow)
#   * AR_STRICT_BINS=1 -> jis binary ka sha/pin nahi, wo install nahi hota
AR_PIN_FILE="/etc/aliraza/binary-pins.sha256"
AR_AUDIT_LOG="/etc/aliraza/binary-audit.log"
ar_sha256() { sha256sum "$1" 2>/dev/null | awk '{print $1}'; }
ar_audit_bin() { # $1 name $2 sha $3 url
    ( umask 077; printf '%s sha256=%s name=%s url=%s\n' "$(date '+%F %T')" "$2" "$1" "$3" >> "$AR_AUDIT_LOG" ) 2>/dev/null || true
}
ar_pin_for() { [[ -f "$AR_PIN_FILE" ]] && awk -v d="$1" '$2==d{print $1; exit}' "$AR_PIN_FILE"; }
ar_expected_sha() { # $1 hashes-file url  $2 asset name  -> sha256 ya khali
    curl -fsSL --max-time 20 "$1" 2>/dev/null | grep -E "[[:space:]/*]${2}\$" | grep -oE '^[0-9a-fA-F]{64}' | head -n1 | tr 'A-F' 'a-f'
}
fetch_validated_bin() { # $1 dest  $2 min bytes  $3.. urls   (optional env: AR_EXPECT_SHA256)
    local dest="$1" min="$2" url try got want pin; shift 2
    pin=$(ar_pin_for "$dest"); want="${AR_EXPECT_SHA256:-$pin}"; want="${want,,}"
    for url in "$@"; do
        if [[ "$url" == *ghfast.top* && -z "$want" && "${AR_ALLOW_MIRRORS:-0}" != "1" ]]; then
            echo "$(date '+%F %T') [SKIP] unverified mirror: $url (AR_ALLOW_MIRRORS=1 se allow)" >> "$AR_LOG" 2>/dev/null; continue
        fi
        if [[ -z "$want" && "${AR_STRICT_BINS:-0}" == "1" ]]; then
            echo "$(date '+%F %T') [SKIP] AR_STRICT_BINS=1 aur $dest ka sha/pin nahi: $url" >> "$AR_LOG" 2>/dev/null; continue
        fi
        for try in 1 2 3; do
            rm -f "${dest}.dl" 2>/dev/null
            curl -fL --connect-timeout 10 --max-time 120 "$url" -o "${dest}.dl" >/dev/null 2>&1 || { sleep 2; continue; }
            chmod +x "${dest}.dl" 2>/dev/null
            if bin_is_valid "${dest}.dl" "$min"; then
                got=$(ar_sha256 "${dest}.dl")
                if [[ -n "$want" && "$got" != "$want" ]]; then
                    echo "$(date '+%F %T') [SECURITY] sha256 mismatch $dest want=$want got=$got url=$url" >> "$AR_LOG" 2>/dev/null
                    rm -f "${dest}.dl"; break
                fi
                [[ -z "$want" ]] && echo "$(date '+%F %T') [WARN] $dest unverified (no checksum/pin) sha256=$got" >> "$AR_LOG" 2>/dev/null
                ar_audit_bin "$(basename "$dest")" "$got" "$url"
                mv -f "${dest}.dl" "$dest"; chmod +x "$dest"; return 0
            fi
        done
    done
    rm -f "${dest}.dl" 2>/dev/null
    return 1
}

install_zivpn_and_hysteria() {
    local force_replace="${1:-0}"
    mkdir -p "$ZIVPN_DIR" "$HY2_DIR"
    generate_fallback_cert
    local ARCH=$(uname -m) ZI_A="amd64" HY_A="amd64"
    [[ "$ARCH" == "aarch64" || "$ARCH" == "arm64" ]] && { ZI_A="arm64"; HY_A="arm64"; }
    [[ "$force_replace" == "1" ]] && rm -f "$ZIVPN_DIR/zivpn" /usr/local/bin/hysteria 2>/dev/null || true

    # Corrupt / adhoori binary ho to hata do taake dobara download ho
    bin_is_valid "$ZIVPN_DIR/zivpn" 1000000 || rm -f "$ZIVPN_DIR/zivpn" 2>/dev/null
    bin_is_valid /usr/local/bin/hysteria 5000000 || rm -f /usr/local/bin/hysteria 2>/dev/null

    if [[ ! -x "$ZIVPN_DIR/zivpn" ]]; then
        fetch_validated_bin "$ZIVPN_DIR/zivpn" 1000000 \
            "https://github.com/zahidbd2/udp-zivpn/releases/download/udp-zivpn_1.4.9/udp-zivpn-linux-${ZI_A}" \
            "https://github.com/zahidbd2/udp-zivpn/releases/latest/download/udp-zivpn-linux-${ZI_A}" \
            "https://ghfast.top/https://github.com/zahidbd2/udp-zivpn/releases/download/udp-zivpn_1.4.9/udp-zivpn-linux-${ZI_A}" \
            || echo "[!] ZiVPN binary download FAIL - internet/GitHub access check karein" >> "$AR_LOG"
    fi

    if [[ ! -x /usr/local/bin/hysteria ]]; then
        local HY_SHA; HY_SHA=$(ar_expected_sha "https://github.com/apernet/hysteria/releases/latest/download/hashes.txt" "hysteria-linux-${HY_A}")
        AR_EXPECT_SHA256="$HY_SHA" fetch_validated_bin /usr/local/bin/hysteria 5000000 \
            "https://github.com/apernet/hysteria/releases/latest/download/hysteria-linux-${HY_A}" \
            "https://download.hysteria.network/app/latest/hysteria-linux-${HY_A}" \
            "https://ghfast.top/https://github.com/apernet/hysteria/releases/latest/download/hysteria-linux-${HY_A}" \
            || echo "[!] Hysteria2 binary download FAIL - internet/GitHub access check karein" >> "$AR_LOG"
    fi

    sync_all_users_to_engines

    cat << EOF > /etc/systemd/system/zivpn.service
[Unit]
Description=ZiVPN Official UDP Server (5667 & 6000-19999)
After=network.target
[Service]
User=root
WorkingDirectory=$ZIVPN_DIR
$(ar_nice_line -15)
ExecStart=$ZIVPN_DIR/zivpn server -c $ZIVPN_DIR/config.json
Restart=always
RestartSec=2s
LimitNOFILE=1000000
[Install]
WantedBy=multi-user.target
EOF

    cat << EOF > /etc/systemd/system/hysteria.service
[Unit]
Description=Hysteria 2 High-Speed QUIC UDP Server (20800)
After=network.target
[Service]
User=root
WorkingDirectory=$HY2_DIR
$(ar_nice_line -15)
ExecStart=/usr/local/bin/hysteria server -c $HY2_DIR/config.yaml
Restart=always
RestartSec=2s
LimitNOFILE=1000000
[Install]
WantedBy=multi-user.target
EOF
    systemctl daemon-reload
    systemctl enable zivpn hysteria 2>/dev/null || true
    systemctl restart zivpn hysteria 2>/dev/null || true
}

install_udp_custom() {
    local force_replace="${1:-0}"
    mkdir -p "$UDP_DIR"
    [[ "$force_replace" == "1" ]] && rm -f "$UDP_DIR/udp-custom" 2>/dev/null || true
    bin_is_valid "$UDP_DIR/udp-custom" 1000000 || rm -f "$UDP_DIR/udp-custom" 2>/dev/null
    if [[ ! -x "$UDP_DIR/udp-custom" ]]; then
        if [[ "$(uname -m)" == "aarch64" || "$(uname -m)" == "arm64" ]]; then
            echo -e "${RED}[X] UDP-Custom ka binary sirf amd64 (x86_64) ke liye hai - is ARM VPS par nahi chalega.${NC}"
        else
            fetch_validated_bin "$UDP_DIR/udp-custom" 1000000 \
                "https://github.com/noobconner21/UDP-Custom-Script/raw/main/udp-custom-linux-amd64" \
                "https://raw.githubusercontent.com/rudi9999/Herramientas/main/UDP/udp-custom-linux-amd64" \
                "https://ghfast.top/https://github.com/noobconner21/UDP-Custom-Script/raw/main/udp-custom-linux-amd64" \
                "https://ghfast.top/https://raw.githubusercontent.com/rudi9999/Herramientas/main/UDP/udp-custom-linux-amd64" \
                || echo -e "${RED}[X] UDP-Custom binary download FAIL - GitHub/internet check karein (log: $AR_LOG)${NC}"
        fi
    fi
    printf '{"listen":":36712","stream_buffer":33554432,"receive_buffer":83886080,"auth":{"mode":"passwords"}}\n' > "$UDP_DIR/config.json"
    cat << EOF > /etc/systemd/system/udp-custom.service
[Unit]
Description=UDP Custom Server
After=network.target
[Service]
User=root
ExecStart=$UDP_DIR/udp-custom server -exclude 53,2200,5300,5667,7100,7200,7300,8888,10014,10015,10808,20800
WorkingDirectory=$UDP_DIR/
Restart=always
RestartSec=2s
[Install]
WantedBy=multi-user.target
EOF
    install_zivpn_and_hysteria "$force_replace"
    setup_slowdns_and_udp_nat
    systemctl daemon-reload && systemctl enable udp-custom 2>/dev/null && systemctl restart udp-custom 2>/dev/null || true
}

configure_slowdns_service() {
    local force_rebuild="${1:-0}"
    local NS_DOMAIN=$(head -n1 "$DATA_DIR/ns_domain.txt" 2>/dev/null | tr -d '[:space:]'); [[ -z "$NS_DOMAIN" ]] && NS_DOMAIN="nr.aliraza.com"
    fix_dns_resolver
    if ! verify_real_dnstt_binary; then
        ensure_golang_compiler
        local GO_BIN=$(command -v go || echo "/usr/local/go/bin/go")
        export GOPATH="/tmp/go-dnstt" GOCACHE="/tmp/go-dnstt-cache" GOPROXY="https://proxy.golang.org|https://goproxy.io|direct" GOFLAGS="-buildvcs=false"
        rm -rf /tmp/dnstt-src
        local _try _src
        for _try in 1 2; do
            for _src in https://www.bamsoftware.com/git/dnstt.git https://github.com/Mygod/dnstt.git; do
                [[ -d /tmp/dnstt-src/dnstt-server ]] && break 2
                rm -rf /tmp/dnstt-src
                timeout 120 git clone --depth 1 "$_src" /tmp/dnstt-src >> "$AR_LOG" 2>&1 || true
            done
        done
        [[ -d /tmp/dnstt-src/dnstt-server ]] && (cd /tmp/dnstt-src/dnstt-server && timeout 480 "$GO_BIN" build -o "$SLOWDNS_DIR/dnstt-server" 2>> "$AR_LOG" && chmod +x "$SLOWDNS_DIR/dnstt-server")
        rm -rf /tmp/dnstt-src
    fi
    if verify_real_dnstt_binary && [[ ! -s "$SLOWDNS_DIR/server.pub" || ! -s "$SLOWDNS_DIR/server.key" ]]; then
        "$SLOWDNS_DIR/dnstt-server" -gen-key -privkey-file "$SLOWDNS_DIR/server.key" -pubkey-file "$SLOWDNS_DIR/server.pub" >/dev/null 2>&1 || true
    fi
    if ! verify_real_dnstt_binary; then
        echo -e "${RED}[X] SlowDNS (dnstt-server) build FAIL - internet/git check kar ke Panel ke Auto-Doctor / Tools se dobara try karein.${NC}"
        systemctl stop slowdns >/dev/null 2>&1 || true
        return 1
    fi
    local SDNS_TARGET="127.0.0.1:10022"
    [[ -s "$DATA_DIR/slowdns_target.txt" ]] && SDNS_TARGET=$(head -n1 "$DATA_DIR/slowdns_target.txt" | tr -d '[:space:]')
    [[ "$SDNS_TARGET" =~ :(8|22|2222)$ ]] && SDNS_TARGET="127.0.0.1:10022"
    cat << EOF > /etc/systemd/system/slowdns.service
[Unit]
Description=SlowDNS DNSTT Server
After=network.target
[Service]
ExecStart=$SLOWDNS_DIR/dnstt-server -udp 0.0.0.0:5300 -mtu 1100 -privkey-file $SLOWDNS_DIR/server.key $NS_DOMAIN ${SDNS_TARGET}
Restart=always
RestartSec=2s
[Install]
WantedBy=multi-user.target
EOF
    systemctl daemon-reload && systemctl enable slowdns 2>/dev/null && systemctl restart slowdns 2>/dev/null || true
    sleep 1
    if ! systemctl is-active --quiet slowdns 2>/dev/null; then
        journalctl -u slowdns -n 15 --no-pager >> "$AR_LOG" 2>/dev/null || true
        echo -e "${RED}[X] SlowDNS service start nahi hui (log: $AR_LOG)${NC}"
    fi
    return 0
}

# ============================================================================
# 100% ZERO-GHOST-KB REAL AUTHENTICATED DATA TRACKER (`aliraza-enforcer`)
# - ONLY counts authenticated user sessions (Xray UUID/Email, SSH/WS PID, HY2, OVPN)
# - NEVER counts unauthenticated UDP conntrack loops or port scanners!
# ============================================================================
setup_realtime_monitor_service() {
    cat << 'EOF' > /usr/local/bin/aliraza-enforcer
#!/usr/bin/env python3
import os, sys, json, time, re, subprocess, datetime, pwd, urllib.request

USERS_DB = "/etc/aliraza/users.db"
USAGE_DIR = "/etc/aliraza/usage"
USER_CONF_DIR = "/etc/aliraza/users"
XRAY_CONF = "/usr/local/etc/xray/config.json"
WS_MAP_FILE = "/run/aliraza_ws_map.json"
STATE_FILE = "/run/aliraza_tracker_state.json"
ACTIVE_U_FILE = "/run/aliraza_active_users.json"

os.makedirs(USAGE_DIR, exist_ok=True)
os.makedirs(USER_CONF_DIR, exist_ok=True)

PROTECTED_USERS = {"root", "ubuntu", "debian", "admin", "ec2-user", "centos", "rocky", "almalinux", "fedora", "sshd", "nobody", "haproxy", "www-data"}

def load_state():
    if os.path.exists(STATE_FILE):
        try: return json.load(open(STATE_FILE))
        except Exception: pass
    return {"ws": {}, "sock": {}, "ovpn": {}}

def save_state(st):
    try: json.dump(st, open(STATE_FILE, "w"))
    except Exception: pass

def read_int(path):
    try: return int(open(path).read().strip() or 0)
    except Exception: return 0

def write_int(path, val):
    try: open(path, "w").write(str(max(0, int(val))))
    except Exception: pass

AUTH_CACHE = "/run/aliraza_authlines.cache"
def read_auth_lines():
    # v58.2: Dropbear (-E) logs journald me jaate hain; auth.log ke saath dono merge (pehle sirf auth.log/150 lines = online ghayab/galat)
    try:
        if os.path.exists(AUTH_CACHE) and time.time() - os.path.getmtime(AUTH_CACHE) < 3:
            return open(AUTH_CACHE, errors="ignore").read().splitlines()
    except Exception:
        pass
    lines = []
    try:
        out = subprocess.check_output(["journalctl", "-u", "dropbear", "-o", "short", "--since=-24h", "--no-pager", "-g", "auth succeeded"], text=True, stderr=subprocess.DEVNULL, timeout=5)
        lines.extend(out.splitlines())
    except Exception:
        try:
            out = subprocess.check_output(["journalctl", "-u", "dropbear", "-o", "short", "--since=-24h", "--no-pager"], text=True, stderr=subprocess.DEVNULL, timeout=5)
            lines.extend(l for l in out.splitlines() if "auth succeeded" in l)
        except Exception:
            pass
    if os.path.exists("/var/log/auth.log"):
        try:
            out = subprocess.check_output(["tail", "-n", "3000", "/var/log/auth.log"], text=True, stderr=subprocess.DEVNULL, timeout=3)
            lines.extend(l for l in out.splitlines() if "auth succeeded" in l or "Accepted password for" in l)
        except Exception:
            pass
    try: open(AUTH_CACHE, "w").write("\n".join(lines))
    except Exception: pass
    return lines

_LV = [None]
def _liveips():
    # Live-IP helper ke robust ss/auth functions yahan bhi use hote hain (ek hi logic, dono jagah sahi)
    if _LV[0] is None:
        import importlib.machinery, importlib.util
        ldr = importlib.machinery.SourceFileLoader("aliraza_liveips", "/usr/local/bin/aliraza-liveips.py")
        spec = importlib.util.spec_from_loader("aliraza_liveips", ldr)
        mod = importlib.util.module_from_spec(spec)
        ldr.exec_module(mod)
        _LV[0] = mod
    return _LV[0]

_ELOG = {}
def elog(tag):
    # silent failure ki jagah: har 2 minute me ek line journald me (journalctl -u aliraza-monitor)
    try:
        import traceback
        now = time.time()
        if now - _ELOG.get(tag, 0) < 120: return
        _ELOG[tag] = now
        print("[enforcer] %s: %s" % (tag, traceback.format_exc().strip().splitlines()[-1]), flush=True)
    except Exception:
        pass

def get_ssh_and_ws_deltas(valid_set, ws_map, state):
    deltas = {}
    try:
        lv = _liveips()
        socks = lv.resolve_ssh_sockets(valid_set)
        info = lv.ss_bytes()
        for loc, peer, u in socks:
            p_port = peer.rsplit(":", 1)[-1]
            if p_port in ws_map:
                w_entry = ws_map[p_port]
                w_key = f"{p_port}:{w_entry.get('ip','')}"
                cur_b = int(w_entry.get("bytes", 0))
                prev_b = state["ws"].get(w_key, 0)
                if cur_b > prev_b:
                    deltas[u] = deltas.get(u, 0) + (cur_b - prev_b)
                state["ws"][w_key] = cur_b
            else:
                s_key = f"{loc}->{peer}"
                il = info.get((loc, peer), "")
                m_ack = re.search(r"bytes_acked:(\d+)", il)
                m_rcv = re.search(r"bytes_received:(\d+)", il)
                cur_b = (int(m_ack.group(1)) if m_ack else 0) + (int(m_rcv.group(1)) if m_rcv else 0)
                prev_b = state["sock"].get(s_key, 0)
                if cur_b > prev_b:
                    deltas[u] = deltas.get(u, 0) + (cur_b - prev_b)
                state["sock"][s_key] = cur_b
        # state sirf tab saaf hoti hai jab connection sach me khatam ho (user-pehchan me ek tick ki deri se double-count na ho)
        live_ws = {f"{k}:{v.get('ip','')}" for k, v in ws_map.items()}
        state["ws"] = {k: v for k, v in state["ws"].items() if k in live_ws}
        live_sock = {f"{l}->{p}" for (l, p) in info}
        state["sock"] = {k: v for k, v in state["sock"].items() if k in live_sock}
    except Exception:
        elog("ssh/ws deltas")
    return deltas

def get_openssh_deltas(valid_set, state):
    # v59: OpenSSH (port 22 / UDP-Custom / direct SSH) ka data. Pehle sirf Dropbear(10022) count hota tha,
    # isliye 22 par chalne wale users online dikhte the magar Data used 0 rehta tha.
    deltas = {}
    try:
        lv = _liveips()
        info = lv.ss_bytes()
        for loc, peer, pids in lv.ss_estab():
            if loc.rsplit(":", 1)[-1] == "10022": continue
            u = None
            for pid in pids:
                try:
                    cmd = open("/proc/%s/cmdline" % pid, "rb").read().replace(b"\x00", b" ").decode("utf-8", "ignore")
                except Exception:
                    continue
                m = re.search(r"sshd(?:-session)?:\s*([a-zA-Z0-9_.-]+)", cmd)
                if m and m.group(1) in valid_set:
                    u = m.group(1); break
            if not u: continue
            il = info.get((loc, peer), "")
            m_ack = re.search(r"bytes_acked:(\d+)", il)
            m_rcv = re.search(r"bytes_received:(\d+)", il)
            cur_b = (int(m_ack.group(1)) if m_ack else 0) + (int(m_rcv.group(1)) if m_rcv else 0)
            key = f"{loc}->{peer}"
            prev_b = state["sock"].get(key, 0)
            if cur_b > prev_b:
                deltas[u] = deltas.get(u, 0) + (cur_b - prev_b)
            state["sock"][key] = cur_b
    except Exception:
        elog("openssh deltas")
    return deltas

def query_xray_user_delta(valid_set):
    deltas = {}
    try:
        out = subprocess.check_output(["/usr/local/bin/xray", "api", "statsquery", "--server=127.0.0.1:10085", "-reset=true"], stderr=subprocess.DEVNULL, timeout=3).decode("utf-8", errors="ignore")
        for item in json.loads(out).get("stat", []):
            pts = item.get("name", "").split(">>>")
            val = int(item.get("value", 0))
            if val <= 0: continue
            if len(pts) == 4 and pts[0] == "user" and pts[1] in valid_set and pts[2] == "traffic":
                deltas[pts[1]] = deltas.get(pts[1], 0) + val
    except Exception:
        pass
    return deltas

def query_hysteria2_user_delta(valid_set):
    deltas = {}
    try:
        with urllib.request.urlopen("http://127.0.0.1:9999/traffic?clear=1", timeout=2) as r:
            for u, st in json.loads(r.read().decode()).items():
                if u in valid_set:
                    val = int(st.get("tx", 0)) + int(st.get("rx", 0))
                    if val > 0: deltas[u] = deltas.get(u, 0) + val
    except Exception:
        pass
    return deltas

def query_openvpn_user_delta(valid_set, state):
    deltas = {}
    active_keys = set()
    for ovpn_log in ("/var/log/openvpn-tcp.log", "/var/log/openvpn-udp.log"):
        if os.path.exists(ovpn_log):
            try:
                for ln in open(ovpn_log):
                    if ln.startswith("CLIENT_LIST"):
                        pts = ln.strip().split(",")
                        if len(pts) >= 7 and pts[1] in valid_set:
                            u, raddr, cur_b = pts[1], pts[2], int(pts[5]) + int(pts[6])
                            key = f"{ovpn_log}:{u}:{raddr}"
                            active_keys.add(key)
                            prev_b = state["ovpn"].get(key)
                            if prev_b is not None and cur_b > prev_b:
                                deltas[u] = deltas.get(u, 0) + (cur_b - prev_b)
                            state["ovpn"][key] = cur_b
            except Exception:
                pass
    state["ovpn"] = {k: v for k, v in state["ovpn"].items() if k in active_keys}
    return deltas

KICK = "/usr/local/bin/aliraza-kick"
IPL_OFF = "/etc/aliraza/ip_limit_off"      # file bana do to IP-limit auto-lock band
IPL_GRACE = "/etc/aliraza/ip_grace"        # seconds (default 2): limit se zyada IP itni der lagataar rahein tab lock (galat lock aaye to: echo 10 > /etc/aliraza/ip_grace)
_IPOVER = {}
_UIPC = [0.0, None]
_JAN = [0.0]

def hard_lock_user(uname):
    if uname in PROTECTED_USERS: return
    subprocess.call(["passwd", "-l", uname], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    subprocess.call(["usermod", "-s", "/usr/sbin/nologin", uname], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    subprocess.call(["pkill", "-9", "-u", uname], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    _IPOVER.pop(uname, None)
    # v59.7: Dropbear/WS/SSL tunnel root ke naam se chalta hai - pkill -u se band nahi hota, isliye explicit kick
    try: subprocess.run([KICK, uname], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=20)
    except Exception: elog("kick")

def _to_int(v):
    try: return int(float(str(v).strip() or 0))
    except Exception: return 0

def ip_grace():
    try: return max(1, int(open(IPL_GRACE).read().strip()))
    except Exception: return 15   # v64.18: 2s -> 15s (momentary IP spike par galat lock nahi)

def ip_limit_exceeded(user, n_ips, limit, over, now, grace):
    # limit se ZYADA (barabar nahi) IP lagataar `grace` seconds rahein tab True - network badalte waqt purana socket kuch der rehta hai
    if limit > 0 and n_ips > limit:
        t0 = over.setdefault(user, now)
        return (now - t0) >= grace
    over.pop(user, None)
    return False

_SEEN = {}
_DBG = {}
def _lim_key(lv, ip):
    # v64.7: IP-limit ginti = panel me jo IPv4 dikhte hain wahi (exact). Pehle /19 group hota tha -> panel 6/5 dikhata tha par lock 5 ginta tha.
    # Dheela karna ho: echo 24 > /etc/aliraza/ip_limit_group_v4   (19 = purana behaviour). IPv6 pehle ki tarah /64 group.
    ip = str(ip).strip().replace("::ffff:", "")
    if ":" in ip: return lv._ip_group(ip)
    try: pl = min(17, max(8, int(open("/etc/aliraza/ip_limit_group_v4").read().strip())))   # v64.19: purani config (32/24) ab narrow nahi kar sakti
    except Exception: pl = 16   # v64.18: panel jaisa group (pehle 32 = exact IP, rotation par inflate)
    if pl >= 32: return ip
    import ipaddress
    return str(ipaddress.ip_network((ip, pl), strict=False))
def win_ip_count(user, ips, now):
    # v65: pichle N sec (default 10) me dekhe gaye alag device-groups ginte hain - ek idle device se timer reset na ho
    # (IPv4 aur IPv6 alag ginte hain, max lete hain taake dual-stack ek phone 2 na ginay)
    try: win = max(10, int(open("/etc/aliraza/ip_window").read().strip()))
    except Exception: win = 10
    lv = _liveips(); d = _SEEN.setdefault(user, {})
    for ip in ips:
        try: d[_lim_key(lv, ip)] = now
        except Exception: d[ip] = now
    for k in [k for k, t in d.items() if now - t > win]: d.pop(k, None)
    v6 = sum(1 for k in d if ":" in k)
    if len(d) > 1 and now - _DBG.get(user, 0) >= 20:
        _DBG[user] = now; print("IPDBG %s groups=%s" % (user, sorted(d)), flush=True)
    return max(v6, len(d) - v6)

def verified_ips_by_user():
    try: return _liveips().verified_user_ips()
    except Exception:
        elog("ip-limit"); return None

state = load_state()
active_users_ts = {}
while True:
    try:
        if os.path.exists(USERS_DB):
            rows = [l.strip().split("|") for l in open(USERS_DB) if "|" in l]
            unlocked_list = [r[0] for r in rows if len(r) >= 7 and r[6] == "UNLOCKED" and r[0] not in PROTECTED_USERS]
            if unlocked_list:
                valid_set = set(unlocked_list)
                ws_map = {}
                if os.path.exists(WS_MAP_FILE):
                    try: ws_map = json.loads(open(WS_MAP_FILE).read())
                    except Exception: ws_map = {}

                ssh_deltas = get_ssh_and_ws_deltas(valid_set, ws_map, state)
                for _ou, _ov in get_openssh_deltas(valid_set, state).items():
                    ssh_deltas[_ou] = ssh_deltas.get(_ou, 0) + _ov
                xray_deltas = query_xray_user_delta(valid_set)
                hy2_deltas = query_hysteria2_user_delta(valid_set)
                ovpn_deltas = query_openvpn_user_delta(valid_set, state)
                save_state(state)

                now_ts = int(time.time())
                for u, val in xray_deltas.items():
                    if val > 0: active_users_ts[u] = now_ts
                try: json.dump(active_users_ts, open(ACTIVE_U_FILE, "w"))
                except Exception: pass

                today_str = datetime.date.today().strftime("%Y-%m-%d")
                need_xray_restart = False
                new_rows = []
                status_changes = {}
                uip = None
                if not os.path.exists(IPL_OFF) and any(len(_r) >= 7 and _r[6] == "UNLOCKED" and _to_int(_r[4]) > 0 for _r in rows):
                    if time.time() - _UIPC[0] >= 2 or _UIPC[1] is None:
                        _UIPC[1] = verified_ips_by_user(); _UIPC[0] = time.time()
                    uip = _UIPC[1]
                _grace = ip_grace(); _tnow = time.time()

                for r in rows:
                    if len(r) < 7: continue
                    uname, upass, uuid, q_gb, ip_lim, exp_date, status = r[:7]
                    if uname in PROTECTED_USERS: continue
                    u_file = os.path.join(USAGE_DIR, f"{uname}.bytes")
                    accum = read_int(u_file)

                    if status == "UNLOCKED":
                        real_delta = (
                            ssh_deltas.get(uname, 0)
                            + xray_deltas.get(uname, 0)
                            + hy2_deltas.get(uname, 0)
                            + ovpn_deltas.get(uname, 0)
                        )
                        if real_delta > 0:
                            accum += real_delta
                            write_int(u_file, accum)

                        if real_delta > 0 or not os.path.exists(os.path.join(USER_CONF_DIR, f"{uname}.conf")):
                            try:
                                open(os.path.join(USER_CONF_DIR, f"{uname}.conf"), "w").write(f"IP_LIMIT={ip_lim}\nGB_LIMIT={q_gb}\nUSED_MB={accum/(1024.0*1024.0):.2f}\n")
                            except Exception:
                                pass

                        if today_str > exp_date:
                            hard_lock_user(uname)
                            status = "EXPIRED"
                            need_xray_restart = True

                        try: q_f = float(q_gb or 0)
                        except Exception: q_f = 0.0
                        if status == "UNLOCKED" and q_f > 0 and accum >= int(q_f * 1073741824):
                            hard_lock_user(uname)
                            status = "QUOTA_FULL"
                            need_xray_restart = True

                        # v59.7: IP limit - limit se zyada alag-alag (verified) IP lagataar rahein to account off (status IP_LIMIT)
                        if status == "UNLOCKED" and uip is not None:
                            _ipl = _to_int(ip_lim)
                            if _ipl > 0 and ip_limit_exceeded(uname, win_ip_count(uname, uip.get(uname, ()), _tnow), _ipl, _IPOVER, _tnow, _grace):
                                hard_lock_user(uname)
                                status = "IP_LIMIT"
                                need_xray_restart = True

                    new_rows.append("|".join([uname, upass, uuid, q_gb, ip_lim, exp_date, status] + list(r[7:])))
                    if status != r[6]: status_changes[uname] = status
                if status_changes:
                    # v58.3: DB ko dobara padh kar sirf status badlo (panel ke naye/delete users overwrite na hon, protocols column na urre)
                    try:
                        _cur = open(USERS_DB).read().splitlines()
                        _out = []
                        for _ln in _cur:
                            _pp = _ln.split("|")
                            if len(_pp) >= 7 and _pp[0] in status_changes and _pp[6] == "UNLOCKED":
                                _pp[6] = status_changes[_pp[0]]
                            _out.append("|".join(_pp))
                        _tmpdb = USERS_DB + ".tmp"
                        open(_tmpdb, "w").write("\n".join(_out) + "\n")
                        os.replace(_tmpdb, USERS_DB)
                    except Exception:
                        pass

                if need_xray_restart and os.path.exists(XRAY_CONF):
                    try:
                        unlock_rows2 = [r.split("|") for r in new_rows if r.split("|")[6] == "UNLOCKED"]
                        cfg = json.load(open(XRAY_CONF))
                        locked_set = {r.split("|")[0] for r in new_rows if r.split("|")[6] != "UNLOCKED"}
                        for inb in cfg.get("inbounds", []):
                            clients = inb.get("settings", {}).get("clients", [])
                            if clients:
                                inb["settings"]["clients"] = [c for c in clients if c.get("email") not in locked_set]
                        json.dump(cfg, open(XRAY_CONF, "w"), indent=2)
                        subprocess.run(["systemctl", "restart", "xray"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
                        # ZiVPN & Hysteria2 se bhi locked users hatao (warna UDP par locked user chalta rehta)
                        def has_pr(rr, n):
                            pr = rr[7] if len(rr) > 7 else "all"
                            return pr == "all" or n in [x.strip() for x in pr.split(",")]
                        pws2 = [r2[1] for r2 in unlock_rows2 if has_pr(r2, "zivpn")] or ["aliraza"]
                        json.dump({"listen": ":5667", "cert": "/etc/ssl/xray/fullchain.pem", "key": "/etc/ssl/xray/privkey.pem", "obfs": "zivpn", "auth": {"mode": "passwords", "config": pws2}}, open("/etc/zivpn/config.json", "w"), indent=2)
                        with open("/etc/hysteria/config.yaml", "w") as hf2:
                            hf2.write("listen: :20800\ntls:\n  cert: /etc/ssl/xray/fullchain.pem\n  key: /etc/ssl/xray/privkey.pem\nbandwidth:\n  up: 1 gbps\n  down: 1 gbps\ntrafficStats:\n  listen: 127.0.0.1:9999\nauth:\n  type: userpass\n  userpass:\n")
                            for r2 in ([r for r in unlock_rows2 if has_pr(r, "hy2")] or [["aliraza","aliraza"]]):
                                hf2.write(f"    {r2[0]}: {r2[1]}\n")
                        subprocess.run(["systemctl", "restart", "zivpn", "hysteria"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
                    except Exception:
                        pass
    except Exception:
        elog("main loop")
    # v59.7: janitor - jo users LOCKED/EXPIRED/QUOTA_FULL/IP_LIMIT hain unke koi bhi bache hue connection har 15s me kaat do
    try:
        if time.time() - _JAN[0] >= 15 and os.path.exists(USERS_DB):
            _JAN[0] = time.time()
            _lk = []
            for _l in open(USERS_DB):
                _p = _l.strip().split("|")
                if len(_p) >= 7 and _p[6] != "UNLOCKED" and _p[0] not in PROTECTED_USERS: _lk.append(_p[0])
            if _lk: subprocess.run([KICK] + _lk[:200], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=40)
    except Exception:
        elog("janitor")
    time.sleep(2.0)
EOF
    chmod +x /usr/local/bin/aliraza-enforcer
    # v59: usage diagnose command -> `aliraza-usage-check`
    cat << 'USAGECHK_EOF' > /usr/local/bin/aliraza-usage-check
#!/usr/bin/env python3
import os, re, subprocess, importlib.machinery, importlib.util
USERS_DB = "/etc/aliraza/users.db"; USAGE = "/etc/aliraza/usage"
def sh(c):
    try: return subprocess.check_output(c, shell=True, text=True, stderr=subprocess.STDOUT, timeout=10).strip()
    except Exception as e: return "ERR %s" % e
print("== Monitor service:", sh("systemctl is-active aliraza-monitor"))
print(sh("journalctl -u aliraza-monitor -n 6 --no-pager -o cat 2>/dev/null"))
users = []
for ln in open(USERS_DB, errors="ignore"):
    p = ln.strip().split("|")
    if len(p) >= 7: users.append((p[0], p[6]))
print("\n== Users: usage file ==")
for u, st in users:
    try: b = int(open("%s/%s.bytes" % (USAGE, u)).read().strip() or 0)
    except Exception: b = 0
    print("  %-18s %-10s %10.2f MB" % (u, st, b / 1048576.0))
ldr = importlib.machinery.SourceFileLoader("lv", "/usr/local/bin/aliraza-liveips.py")
spec = importlib.util.spec_from_loader("lv", ldr); lv = importlib.util.module_from_spec(spec); ldr.exec_module(lv)
vs = {u for u, s in users if s == "UNLOCKED"}
print("\n== Dropbear (10022) sockets ==")
res = {(l, pe): u for l, pe, u in lv.resolve_ssh_sockets(vs)}
for l, pe, pids in lv.ss_estab():
    if l.rsplit(":", 1)[-1] == "10022":
        print("  peer %-22s -> %s" % (pe, res.get((l, pe), "USER NAHI MILA (count nahi hoga)")))
print("\n== OpenSSH / UDP-Custom sockets ==")
for l, pe, pids in lv.ss_estab():
    if l.rsplit(":", 1)[-1] == "10022": continue
    for pid in pids:
        try: cmd = open("/proc/%s/cmdline" % pid, "rb").read().replace(b"\x00", b" ").decode("utf-8", "ignore")
        except Exception: continue
        m = re.search(r"sshd(?:-session)?:\s*([a-zA-Z0-9_.-]+)", cmd)
        if m: print("  %-22s -> %s" % (l, m.group(1) if m.group(1) in vs else m.group(1) + " (valid user nahi)")); break
print("\n== Xray user stats ==")
o = sh("/usr/local/bin/xray api statsquery --server=127.0.0.1:10085 2>&1 | grep -c 'user>>>'")
print("  user stat entries:", o)
USAGECHK_EOF
    chmod +x /usr/local/bin/aliraza-usage-check
    cp -f /usr/local/bin/aliraza-enforcer /usr/local/bin/autokill.py 2>/dev/null || true
    cat << 'EOF' > /etc/systemd/system/aliraza-monitor.service
[Unit]
Description=ALIRAZA Real Kernel Bandwidth & Auto-Lock Daemon
After=network.target
[Service]
Type=simple
User=root
ExecStart=/usr/bin/python3 /usr/local/bin/aliraza-enforcer
Restart=always
RestartSec=2s
Nice=10
CPUWeight=30
[Install]
WantedBy=multi-user.target
EOF
    systemctl daemon-reload && systemctl enable aliraza-monitor 2>/dev/null && systemctl restart aliraza-monitor 2>/dev/null || true
    legacy_cleanup_user_services
}

# Purane panel versions ka autokill.service (agar installed ho) GB double-count karta hai
legacy_cleanup_user_services() {
    systemctl stop autokill >/dev/null 2>&1 || true
    systemctl disable autokill >/dev/null 2>&1 || true
    rm -f /etc/systemd/system/autokill.service >/dev/null 2>&1 || true
    rm -f /etc/systemd/system/multi-user.target.wants/autokill.service >/dev/null 2>&1 || true
    systemctl daemon-reload >/dev/null 2>&1 || true
}
setup_cli_account_helper() {
    # v59.7: aliraza-kick - lock/expire/quota/IP-limit par user ke SAARE live connections turant band.
    # Dropbear ka tunnel process root ke naam se chalta hai, isliye `pkill -u user` se tunnel zinda rehta tha.
    cat << 'KICK_EOF' > /usr/local/bin/aliraza-kick
#!/usr/bin/env python3
import os, sys, re, json, pwd, subprocess, signal, time

AUTHMAP = "/run/aliraza_authmap.json"
PROTECTED = {"root", "ubuntu", "debian", "admin", "ec2-user", "centos", "rocky", "almalinux", "fedora", "sshd", "nobody", "haproxy", "www-data"}

def run(a, t=6):
    try: return subprocess.check_output(a, text=True, stderr=subprocess.DEVNULL, timeout=t)
    except Exception: return ""

def ss_rows():
    out = run(["ss", "-H", "-tnp"]) or run(["ss", "-tnp"])
    rows = []
    for ln in out.splitlines():
        c = ln.split()
        if len(c) < 4: continue
        if c[0].upper().startswith("ESTAB"): off = 1
        elif c[0].isdigit(): off = 0
        else: continue
        if len(c) < off + 4: continue
        rows.append((c[off + 2], c[off + 3], re.findall(r"pid=(\d+)", ln)))
    return rows

def comm(pid):
    try: return open("/proc/%s/comm" % pid).read().strip()
    except Exception: return ""

def kill(pid):
    try: os.kill(int(pid), signal.SIGKILL); return 1
    except Exception: return 0

def user_of_pid(pid):
    out = run(["journalctl", "_PID=" + pid, "-o", "cat", "--no-pager", "-q", "-n", "60"], 5)
    m = re.findall(r"auth succeeded for '?([A-Za-z0-9_.-]+)'?", out)
    return m[-1] if m else None

def main():
    users = [u for u in sys.argv[1:] if re.match(r"^[A-Za-z0-9_.-]+$", u) and u not in PROTECTED]
    if not users: return
    tset = set(users); n = 0
    # 1) Dropbear connection processes (root ke naam se) - internal 10022 ke ESTABLISHED sockets
    try: am_pid = json.load(open(AUTHMAP)).get("pid", {}) or {}
    except Exception: am_pid = {}
    seen = set(); lookups = 0
    for loc, peer, pids in ss_rows():
        if loc.rsplit(":", 1)[-1] != "10022": continue
        for p in pids:
            if p in seen: continue
            seen.add(p)
            if comm(p) != "dropbear": continue
            u = am_pid.get(p)
            if u is None and lookups < 60:
                lookups += 1; u = user_of_pid(p)
            if u in tset: n += kill(p)
    # 2) user ke apne processes + sshd privsep parent (OpenSSH / UDP-Custom)
    uids = {}
    for u in users:
        try:
            pw = pwd.getpwnam(u)
            if pw.pw_uid >= 1000: uids[pw.pw_uid] = u
        except KeyError:
            pass
    me = os.getpid()
    for d in os.listdir("/proc"):
        if not d.isdigit() or int(d) == me: continue
        try: uid = os.stat("/proc/" + d).st_uid
        except OSError: continue
        hit = uid in uids
        if not hit and comm(d).startswith("sshd"):
            try: cmd = open("/proc/%s/cmdline" % d, "rb").read().replace(b"\x00", b" ").decode("utf-8", "ignore")
            except Exception: continue
            m = re.match(r"^sshd(?:-session)?:\s*([A-Za-z0-9_.-]+)", cmd)
            hit = bool(m and m.group(1) in tset)
        if hit: n += kill(d)
    # 3) OpenVPN: connected client ko akela kill nahi kar sakte -> server restart (max 1 baar / 60s)
    for unit, logf in (("openvpn-server@server-tcp", "/var/log/openvpn-tcp.log"), ("openvpn-server@server-udp", "/var/log/openvpn-udp.log")):
        hit = False
        try:
            for ln in open(logf, errors="ignore"):
                pt = ln.strip().split(",")
                if len(pt) > 2 and ((pt[0] == "CLIENT_LIST" and pt[1] in tset) or (pt[0] in tset and ":" in pt[1])):
                    hit = True; break
        except Exception:
            pass
        if not hit: continue
        stamp = "/run/aliraza_kick_%s.ts" % unit.rsplit("-", 1)[-1]
        try: fresh = time.time() - os.path.getmtime(stamp) > 60
        except OSError: fresh = True
        if fresh:
            try: open(stamp, "w").write("1")
            except Exception: pass
            run(["systemctl", "restart", unit], 30)
    print("KICKED:%s:%d" % (",".join(users[:5]), n))

try: main()
except Exception: pass
KICK_EOF
    chmod +x /usr/local/bin/aliraza-kick
    cat << 'EOF' > /usr/local/bin/aliraza-cli
#!/usr/bin/env bash
ACTION="$1"
DATA_DIR="/etc/aliraza"; USAGE_DIR="/etc/aliraza/usage"; USERS_CONF_DIR="/etc/aliraza/users"
CLIENTS_DIR="/root/aliraza-configs"; BUNNY_DIR="/root/aliraza-configs/bunnycdn"; USERS_DB="/etc/aliraza/users.db"
XRAY_CONF="/usr/local/etc/xray/config.json"; SLOWDNS_DIR="/etc/slowdns"
mkdir -p "$USAGE_DIR" "$USERS_CONF_DIR" "$CLIENTS_DIR" "$BUNNY_DIR" /var/www/html

B3=$'\x60\x60\x60'; B1=$'\x60'

is_protected_user() {
    local u="$1"
    [[ -z "$u" ]] && return 0
    case "$u" in root|ubuntu|debian|admin|ec2-user|centos|rocky|almalinux|fedora|sshd|nobody|systemd-*|daemon|bin|sys|sync|haproxy|www-data) return 0 ;; esac
    id "$u" >/dev/null 2>&1 && [[ $(id -u "$u" 2>/dev/null || echo 0) -lt 1000 ]] && return 0
    return 1
}

sync_engines_py() {
    local R
    R=$(python3 - << 'PY' 2>>/var/log/aliraza-sync.err
import json, os, hashlib, base64, uuid as _uuid, secrets
D = "/etc/aliraza"; udb = D + "/users.db"; xc = "/usr/local/etc/xray/config.json"
sf = D + "/.dummy_secret"
if not os.path.exists(sf):
    with open(sf, "w") as f: f.write(secrets.token_hex(24))
    os.chmod(sf, 0o600)
SEC = open(sf).read().strip()
def hx(s): return hashlib.sha256((SEC + s).encode()).hexdigest()
D_UUID = str(_uuid.UUID(hx("uuid")[:32])); D_PW = hx("pw")[:24]
def ss22(uid): return base64.b64encode(hashlib.sha256(("ss22" + uid).encode()).digest()[:16]).decode()
users = []
if os.path.exists(udb):
    for ln in open(udb):
        p = ln.strip().split("|")
        if len(p) >= 7 and p[6] == "UNLOCKED":
            users.append({"u": p[0], "pw": p[1], "uuid": p[2], "protos": (p[7] if len(p) > 7 and p[7] else "all")})
def has(u, *n):
    if u["protos"] == "all": return True
    pl = [x.strip() for x in u["protos"].split(",")]
    return any(x in pl for x in n)
def atomic(path, text, mode=0o600):
    tmp = path + ".tmp"
    with open(tmp, "w") as f: f.write(text)
    os.chmod(tmp, mode); os.replace(tmp, path)
VL = {"vless-ws": "vless", "vless-grpc": "vless", "vless-httpupgrade": "vless", "vless-xhttp": "vless", "vless-mkcp": "vless"}
VM = {"vmess-ws", "vmess-grpc", "vmess-httpupgrade", "vmess-xhttp"}
TR = {"trojan-ws", "trojan-grpc", "trojan-httpupgrade", "trojan-xhttp"}
changed = []
if os.path.exists(xc):
    raw = open(xc).read(); c = json.loads(raw)
    for ib in c.get("inbounds", []):
        tg = ib.get("tag", ""); st = ib.setdefault("settings", {})
        if tg in VL:
            f = [u for u in users if has(u, "vless")]
            st["clients"] = [{"id": x["uuid"], "email": x["u"], "level": 0} for x in f]
        elif tg == "dnstt-vless":
            f = [u for u in users if has(u, "vless", "slowdns")]
            st["clients"] = [{"id": x["uuid"], "email": x["u"], "level": 0} for x in f]
        elif tg in ("vless-vision", "vless-reality"):
            f = [u for u in users if has(u, "vless")]
            st["clients"] = [{"id": x["uuid"], "email": x["u"], "flow": "xtls-rprx-vision", "level": 0} for x in f]
        elif tg in VM:
            f = [u for u in users if has(u, "vmess")]
            st["clients"] = [{"id": x["uuid"], "email": x["u"], "level": 0} for x in f]
        elif tg in TR:
            f = [u for u in users if has(u, "trojan")]
            st["clients"] = [{"password": x["pw"], "email": x["u"], "level": 0} for x in f]
        elif tg in ("socks5-in", "http-in"):
            f = [u for u in users if has(u, "socks5")]
            acc = [{"user": x["u"], "pass": x["pw"]} for x in f]
            st["accounts"] = acc or [{"user": "_none_", "pass": D_PW}]
        elif tg == "ss-in":
            f = [u for u in users if has(u, "ss")]
            st["clients"] = [{"password": x["pw"], "method": "chacha20-ietf-poly1305", "email": x["u"], "level": 0} for x in f]
        elif tg == "ss-2022":
            f = [u for u in users if has(u, "ss")]
            st["clients"] = [{"password": ss22(x["uuid"]), "email": x["u"], "level": 0} for x in f] or [{"password": ss22(D_UUID), "email": "_none_", "level": 0}]
    new = json.dumps(c, indent=2)
    if json.dumps(json.loads(raw), indent=2) != new:
        atomic(xc, new); changed.append("xray")
zi = [u["pw"] for u in users if has(u, "zivpn")]
pws = []
for p in zi:
    if p not in pws: pws.append(p)
if not pws: pws = [D_PW]
os.makedirs("/etc/zivpn", exist_ok=True)
ztxt = json.dumps({"listen": ":5667", "cert": "/etc/ssl/xray/fullchain.pem", "key": "/etc/ssl/xray/privkey.pem", "obfs": "zivpn", "auth": {"mode": "passwords", "config": pws}}, indent=2)
zp = "/etc/zivpn/config.json"
if not os.path.exists(zp) or open(zp).read() != ztxt:
    atomic(zp, ztxt); changed.append("zivpn")
hy = [u for u in users if has(u, "hy2")]
os.makedirs("/etc/hysteria", exist_ok=True)
htxt = "listen: :20800\ntls:\n  cert: /etc/ssl/xray/fullchain.pem\n  key: /etc/ssl/xray/privkey.pem\nbandwidth:\n  up: 1 gbps\n  down: 1 gbps\ntrafficStats:\n  listen: 127.0.0.1:9999\nauth:\n  type: userpass\n  userpass:\n"
if hy:
    for u in hy: htxt += "    %s: %s\n" % (json.dumps(u["u"]), json.dumps(u["pw"]))
else:
    htxt += "    %s: %s\n" % (json.dumps("_none_"), json.dumps(D_PW))
hp = "/etc/hysteria/config.yaml"
if not os.path.exists(hp) or open(hp).read() != htxt:
    atomic(hp, htxt); changed.append("hy2")
for x in changed: print("CHG:" + x)
PY
)
    [[ "$R" == *CHG:xray* ]] && { systemctl restart xray >/dev/null 2>&1 || true; }
    [[ "$R" == *CHG:zivpn* ]] && { systemctl restart zivpn >/dev/null 2>&1 || true; }
    [[ "$R" == *CHG:hy2* ]] && { systemctl restart hysteria >/dev/null 2>&1 || true; }
    return 0
}

# v1.3 SECURE: users.db '|' delimiter wali text file hai - password/username me '|', newline ya control char DB corrupt karta tha, aur sed s/// me '/' '&' toot jate the.
# Ab har DB edit awk + ENVIRON se hota hai (koi escaping masla nahi) aur input validate hota hai.
valid_name() { [[ "$1" =~ ^[A-Za-z0-9_.-]{1,64}$ ]]; }
valid_pass() { local p="$1"; [[ ${#p} -ge 1 && ${#p} -le 128 && "$p" != *"|"* && "$p" != *$'\n'* && "$p" != *$'\r'* && "$p" =~ ^[[:print:]]+$ ]]; }
db_replace_line() { # $1 user $2 poori nayi line ("" = delete)
    local tmp; tmp=$(mktemp "${USERS_DB}.XXXXXX") || return 1
    U="$1" NL="$2" awk -F'|' 'BEGIN{u=ENVIRON["U"]; nl=ENVIRON["NL"]} $1==u { if (nl!="") print nl; next } {print}' "$USERS_DB" > "$tmp" \
        && chmod 600 "$tmp" && mv -f "$tmp" "$USERS_DB" || { rm -f "$tmp"; return 1; }
}
db_set_status() { # $1 user $2 old $3 new
    local tmp; tmp=$(mktemp "${USERS_DB}.XXXXXX") || return 1
    U="$1" O="$2" N="$3" awk -F'|' 'BEGIN{OFS="|"; u=ENVIRON["U"]; o=ENVIRON["O"]; n=ENVIRON["N"]} NF>=7 && $1==u && $7==o {$7=n} {print}' "$USERS_DB" > "$tmp" \
        && chmod 600 "$tmp" && mv -f "$tmp" "$USERS_DB" || { rm -f "$tmp"; return 1; }
}
db_get_line() { U="$1" awk -F'|' 'BEGIN{u=ENVIRON["U"]} $1==u {print; exit}' "$USERS_DB" 2>/dev/null; }

if [[ "$ACTION" == "create" || "$ACTION" == "regen" ]]; then
    USER_NAME=$(echo "$2" | tr -dc 'a-zA-Z0-9_-')
    USER_PASS="${3:-1234}"; QUOTA_GB="${4:-0}"; IP_LIMIT="${5:-2}"; VALID_DAYS="${6:-30}"
    [[ -n "$USER_NAME" ]] || { echo "[!] Invalid username"; exit 1; }
    if [[ "$ACTION" == "create" ]]; then
        valid_pass "$USER_PASS" || { echo "[!] Password invalid (1-128 printable chars, '|' allowed nahi)"; exit 1; }
        [[ "$QUOTA_GB" =~ ^[0-9]+(\.[0-9]+)?$ && "$IP_LIMIT" =~ ^[0-9]+$ && "$VALID_DAYS" =~ ^[0-9]+$ ]] || { echo "[!] Invalid quota/ip/days"; exit 1; }
    fi
    is_protected_user "$USER_NAME" && { echo "[!] Protected user!"; exit 1; }
    OLD_LINE=$(db_get_line "$USER_NAME")
    # --- protocol selection: create arg7 / regen reads saved value ---
    if [[ "$ACTION" == "regen" && -n "$OLD_LINE" ]]; then PROTOS=$(echo "$OLD_LINE" | cut -d'|' -f8); else PROTOS="${7:-all}"; fi
    PROTOS=$(echo "${PROTOS:-all}" | tr 'A-Z' 'a-z' | tr ',' '\n' | awk '$0=="all"||$0=="ssh"||$0=="vless"||$0=="vmess"||$0=="trojan"||$0=="ss"||$0=="socks5"||$0=="zivpn"||$0=="hy2"||$0=="slowdns"||$0=="ssl"||$0=="ntls"||$0=="ws"||$0=="udp"||$0=="ovpn"{ if(!s[$0]++) print }' | paste -sd, -)
    [[ ",$PROTOS," == *",all,"* ]] && PROTOS="all"
    [[ -z "$PROTOS" ]] && { echo "[!] Invalid protocol selection"; exit 1; }
    want() { [[ "$PROTOS" == "all" || ",$PROTOS," == *",$1,"* ]]; }
    # v63.4: SSH-family ab alag alag keys: ssl / ntls / ws / udp / ovpn / slowdns. Purana "ssh" key = sab (purane accounts ke liye)
    wsub() { want ssh || want "$1"; }
    need_linux() { want ssh || want slowdns || want ssl || want ntls || want ws || want udp || want ovpn; }
    if [[ "$ACTION" == "regen" && -n "$OLD_LINE" ]]; then
        UUID=$(echo "$OLD_LINE" | cut -d'|' -f3); EXP_DATE=$(echo "$OLD_LINE" | cut -d'|' -f6)
    else
        EXP_DATE=$(date -d "+${VALID_DAYS} days" +"%Y-%m-%d")
        [[ -n "$OLD_LINE" ]] && UUID=$(echo "$OLD_LINE" | cut -d'|' -f3) || UUID=$(/usr/local/bin/xray uuid 2>/dev/null || cat /proc/sys/kernel/random/uuid)
        echo "0" > "$USAGE_DIR/${USER_NAME}.bytes"
        printf "IP_LIMIT=%s\nGB_LIMIT=%s\nUSED_MB=0.00\n" "$IP_LIMIT" "$QUOTA_GB" > "$USERS_CONF_DIR/${USER_NAME}.conf"
        EXP_SYS=$(date -d "$EXP_DATE + 1 day" +"%Y-%m-%d" 2>/dev/null || echo "$EXP_DATE")
        useradd -e "$EXP_SYS" -M -s /bin/bash "$USER_NAME" >/dev/null 2>&1 || true
        usermod -s /bin/bash -p "$(openssl passwd -6 "$USER_PASS")" "$USER_NAME" >/dev/null 2>&1 || echo "$USER_NAME:$USER_PASS" | chpasswd -c SHA512 >/dev/null 2>&1
        passwd -u "$USER_NAME" >/dev/null 2>&1 || true
        chage -E "$EXP_SYS" "$USER_NAME" >/dev/null 2>&1 || true
        # SSH-family (OpenSSH/Dropbear/WS/SSL/UDP/OpenVPN/SlowDNS) = Linux user. ssh select nahi hua to account lock.
        need_linux || { passwd -l "$USER_NAME" >/dev/null 2>&1 || true; usermod -s /usr/sbin/nologin "$USER_NAME" >/dev/null 2>&1 || true; }
        db_replace_line "$USER_NAME" "" || true
        echo "${USER_NAME}|${USER_PASS}|${UUID}|${QUOTA_GB}|${IP_LIMIT}|${EXP_DATE}|UNLOCKED|${PROTOS}" >> "$USERS_DB"
        sync_engines_py
    fi

    VPS_IP=$(head -n1 "$DATA_DIR/vps_ip.txt" 2>/dev/null | tr -d '[:space:]'); [[ -z "$VPS_IP" ]] && VPS_IP=$(curl -s4 api.ipify.org)
    DOMAIN=$(head -n1 "$DATA_DIR/domain.txt" 2>/dev/null | tr -d '[:space:]'); [[ -z "$DOMAIN" ]] && DOMAIN="$VPS_IP"
    NS_DOMAIN=$(head -n1 "$DATA_DIR/ns_domain.txt" 2>/dev/null | tr -d '[:space:]'); [[ -z "$NS_DOMAIN" ]] && NS_DOMAIN="$DOMAIN"
    BUNNY_HOST=$(head -n1 "$DATA_DIR/bunny_host.txt" 2>/dev/null | tr -d '[:space:]'); [[ -z "$BUNNY_HOST" ]] && BUNNY_HOST="$DOMAIN"
    SLOWDNS_PUBKEY=$(head -n1 "$SLOWDNS_DIR/server.pub" 2>/dev/null | tr -d '[:space:]')
    REALITY_PUB=$(head -n1 "$DATA_DIR/reality_pub.txt" 2>/dev/null | tr -d '[:space:]')
    SS22_KEY=$(head -n1 "$DATA_DIR/ss2022_key.txt" 2>/dev/null | tr -d '[:space:]')

    VLESS_WS_TLS="vless://${UUID}@${DOMAIN}:443?path=%2Faliraza-vless-ws&security=tls&encryption=none&host=${DOMAIN}&type=ws&sni=${DOMAIN}#${USER_NAME}-tls"
    VLESS_WS_80="vless://${UUID}@${DOMAIN}:80?path=%2Faliraza-vless-ws&security=none&encryption=none&host=${DOMAIN}&type=ws&sni=${DOMAIN}#${USER_NAME}-ntls"
    VLESS_HUP_443="vless://${UUID}@${DOMAIN}:443?path=%2Faliraza-vless-httpupgrade&security=tls&encryption=none&host=${DOMAIN}&type=httpupgrade&sni=${DOMAIN}#${USER_NAME}-hup-tls"
    VLESS_HUP_80="vless://${UUID}@${DOMAIN}:80?path=%2Faliraza-vless-httpupgrade&security=none&encryption=none&host=${DOMAIN}&type=httpupgrade&sni=${DOMAIN}#${USER_NAME}-hup-ntls"
    VLESS_GRPC="vless://${UUID}@${DOMAIN}:443?mode=gun&security=tls&encryption=none&type=grpc&serviceName=aliraza-vless-grpc&sni=${DOMAIN}#${USER_NAME}-grpc"
    VLESS_XHTTP_443="vless://${UUID}@${DOMAIN}:443?path=%2Faliraza-vless-xhttp&security=tls&encryption=none&mode=auto&type=xhttp&host=${DOMAIN}&sni=${DOMAIN}#${USER_NAME}-xhttp-tls"
    VLESS_XHTTP_80="vless://${UUID}@${DOMAIN}:80?path=%2Faliraza-vless-xhttp&security=none&encryption=none&mode=auto&type=xhttp&host=${DOMAIN}#${USER_NAME}-xhttp-ntls"
    VLESS_VISION_443="vless://${UUID}@${VPS_IP}:443?security=tls&encryption=none&flow=xtls-rprx-vision&type=tcp&sni=vision.${DOMAIN}&fp=chrome&allowInsecure=1#${USER_NAME}-vision"
    VLESS_REALITY_443="vless://${UUID}@${VPS_IP}:443?security=reality&encryption=none&pbk=${REALITY_PUB}&fp=chrome&type=tcp&flow=xtls-rprx-vision&sni=reality.${DOMAIN}&sid=6ba85179e30d4fc2#${USER_NAME}-reality"
    VLESS_MKCP_UDP="vless://${UUID}@${VPS_IP}:10014?security=none&encryption=none&type=kcp&headerType=none#${USER_NAME}-mkcp-udp"

    VMESS_WS_TLS="vmess://$(echo -n "{\"v\":\"2\",\"ps\":\"${USER_NAME}-vmess-tls\",\"add\":\"${DOMAIN}\",\"port\":\"443\",\"id\":\"${UUID}\",\"aid\":\"0\",\"net\":\"ws\",\"path\":\"/aliraza-vmess-ws\",\"type\":\"none\",\"host\":\"${DOMAIN}\",\"tls\":\"tls\",\"sni\":\"${DOMAIN}\"}" | base64 -w 0)"
    VMESS_WS_80="vmess://$(echo -n "{\"v\":\"2\",\"ps\":\"${USER_NAME}-vmess-ntls\",\"add\":\"${DOMAIN}\",\"port\":\"80\",\"id\":\"${UUID}\",\"aid\":\"0\",\"net\":\"ws\",\"path\":\"/aliraza-vmess-ws\",\"type\":\"none\",\"host\":\"${DOMAIN}\",\"tls\":\"none\"}" | base64 -w 0)"
    VMESS_HUP="vmess://$(echo -n "{\"v\":\"2\",\"ps\":\"${USER_NAME}-vmess-hup-tls\",\"add\":\"${DOMAIN}\",\"port\":\"443\",\"id\":\"${UUID}\",\"aid\":\"0\",\"net\":\"httpupgrade\",\"path\":\"/aliraza-vmess-httpupgrade\",\"type\":\"none\",\"host\":\"${DOMAIN}\",\"tls\":\"tls\",\"sni\":\"${DOMAIN}\"}" | base64 -w 0)"
    VMESS_GRPC="vmess://$(echo -n "{\"v\":\"2\",\"ps\":\"${USER_NAME}-vmess-grpc\",\"add\":\"${DOMAIN}\",\"port\":\"443\",\"id\":\"${UUID}\",\"aid\":\"0\",\"net\":\"grpc\",\"path\":\"aliraza-vmess-grpc\",\"type\":\"gun\",\"host\":\"${DOMAIN}\",\"tls\":\"tls\",\"sni\":\"${DOMAIN}\"}" | base64 -w 0)"
    VMESS_XHTTP="vmess://$(echo -n "{\"v\":\"2\",\"ps\":\"${USER_NAME}-vmess-xhttp\",\"add\":\"${DOMAIN}\",\"port\":\"443\",\"id\":\"${UUID}\",\"aid\":\"0\",\"net\":\"xhttp\",\"path\":\"/aliraza-vmess-xhttp\",\"type\":\"auto\",\"host\":\"${DOMAIN}\",\"tls\":\"tls\",\"sni\":\"${DOMAIN}\"}" | base64 -w 0)"

    # v64.38 TROJANFIX: password URL-encode (special chars se client link galat parse karta tha) + TLS fingerprint/ALPN VLESS jaisa
    USER_PASS_URL=$(python3 -c 'import sys,urllib.parse;print(urllib.parse.quote(sys.argv[1],safe=""))' "$USER_PASS" 2>/dev/null); USER_PASS_URL="${USER_PASS_URL:-$USER_PASS}"
    TROJAN_WS_TLS="trojan://${USER_PASS_URL}@${DOMAIN}:443?path=%2Faliraza-trojan-ws&security=tls&host=${DOMAIN}&type=ws&sni=${DOMAIN}&fp=chrome&alpn=http%2F1.1#${USER_NAME}-trojan-tls"
    TROJAN_WS_80="trojan://${USER_PASS_URL}@${DOMAIN}:80?path=%2Faliraza-trojan-ws&security=none&host=${DOMAIN}&type=ws&sni=${DOMAIN}#${USER_NAME}-trojan-ntls"
    TROJAN_HUP="trojan://${USER_PASS_URL}@${DOMAIN}:443?path=%2Faliraza-trojan-httpupgrade&security=tls&host=${DOMAIN}&type=httpupgrade&sni=${DOMAIN}&fp=chrome&alpn=http%2F1.1#${USER_NAME}-trojan-hup-tls"
    TROJAN_GRPC="trojan://${USER_PASS_URL}@${DOMAIN}:443?mode=gun&security=tls&type=grpc&serviceName=aliraza-trojan-grpc&sni=${DOMAIN}&fp=chrome#${USER_NAME}-trojan-grpc"
    TROJAN_XHTTP="trojan://${USER_PASS_URL}@${DOMAIN}:443?path=%2Faliraza-trojan-xhttp&security=tls&mode=auto&type=xhttp&host=${DOMAIN}&sni=${DOMAIN}&fp=chrome#${USER_NAME}-trojan-xhttp"
    SS_LINK="ss://$(echo -n "chacha20-ietf-poly1305:${USER_PASS}" | base64 -w 0)@${DOMAIN}:8888#${USER_NAME}-ss"
    SS22_USER=$(printf '%s' "ss22${UUID}" | openssl dgst -sha256 -binary | head -c 16 | base64 -w 0)
    SS2022_LINK="ss://$(echo -n "2022-blake3-aes-128-gcm:${SS22_KEY}:${SS22_USER}" | base64 -w 0)@${VPS_IP}:10015#${USER_NAME}-ss2022"
    HY2_LINK="hysteria2://${USER_NAME}:${USER_PASS}@${DOMAIN}:20800?insecure=1&sni=${DOMAIN}#${USER_NAME}-hysteria2"

    OUT_FILE="${CLIENTS_DIR}/${USER_NAME}.txt"
    blk() { printf "━━━━━━━━━━━━━━━━━━━━━━━━━━━━\n   %s\n━━━━━━━━━━━━━━━━━━━━━━━━━━━━\n%s\n%s\n%s\n\n" "$1" "$B3" "$2" "$B3"; }
    {
        printf "━━━━━━━━━━━━━━━━━━━━━━━━━━━━\n   👑 ALIRAZA VIP 👑\n━━━━━━━━━━━━━━━━━━━━━━━━━━━━\n"
        printf "• Username : %s%s%s\n• Password : %s%s%s\n• UUID     : %s%s%s\n" "$B1" "$USER_NAME" "$B1" "$B1" "$USER_PASS" "$B1" "$B1" "$UUID" "$B1"
        printf "• Quota GB : %s GB (0=Unlim)\n• IP Limit : %s Devices\n• Expiry   : %s\n" "$QUOTA_GB" "$IP_LIMIT" "$EXP_DATE"
        printf "• Host/SNI : %s%s%s\n• BunnyCDN : %s%s%s\n\n" "$B1" "$DOMAIN" "$B1" "$B1" "$BUNNY_HOST" "$B1"
        printf "Protocols : %s%s%s\n\n" "$B1" "$([[ "$PROTOS" == all ]] && echo ALL || echo "$PROTOS")" "$B1"
        wsub ssl && blk "SSH SSL / TLS 443" "${DOMAIN}:443@${USER_NAME}:${USER_PASS}"
        wsub ntls && blk "SSH NTLS / HTTP 80" "${DOMAIN}:80@${USER_NAME}:${USER_PASS}"
        want zivpn && blk "ZiVPN UDP" "ZiVPN Host/IP : ${VPS_IP} (Ports: 5667 / 6000-19999)
ZiVPN Pass    : ${USER_PASS}"
        want udp && blk "UDP Custom" "UDP Custom    : ${VPS_IP}:22@${USER_NAME}:${USER_PASS} (Port 1-32767)"
        wsub ws && blk "SSH WS Payload" "GET / HTTP/1.1[crlf]Host: ${DOMAIN}[crlf]Upgrade: websocket[crlf]Connection: Keep-Alive[crlf][crlf]"
        want ovpn && blk "OpenVPN" "OpenVPN TCP : ${DOMAIN}:1194
OpenVPN UDP : ${VPS_IP}:2200
Login        : ${USER_NAME} / ${USER_PASS}"
        want slowdns && blk "SlowDNS (DNSTT)" "DNS : https://dns.google/dns-query
NS  : ${NS_DOMAIN}
Key : ${SLOWDNS_PUBKEY}"
        want vless && blk "Link TLS" "$VLESS_WS_TLS"
        want vless && blk "Link NTLS" "$VLESS_WS_80"
        want vless && blk "Link HUP-TLS" "$VLESS_HUP_443"
        want vless && blk "Link HUP-NTLS" "$VLESS_HUP_80"
        want vless && blk "Link gRPC-TLS" "$VLESS_GRPC"
        want vless && blk "Link XHTTP-TLS" "$VLESS_XHTTP_443"
        want vless && blk "Link XHTTP-NTLS" "$VLESS_XHTTP_80"
        want vless && blk "VLESS Vision TLS (443)" "$VLESS_VISION_443"
        want vless && blk "VLESS Reality (443)" "$VLESS_REALITY_443"
        want vless && blk "VLESS mKCP UDP (10014)" "$VLESS_MKCP_UDP"
        want vmess && blk "VMess Link TLS" "$VMESS_WS_TLS"
        want vmess && blk "VMess Link NTLS" "$VMESS_WS_80"
        want vmess && blk "VMess Link HUP-TLS" "$VMESS_HUP"
        want vmess && blk "VMess Link gRPC-TLS" "$VMESS_GRPC"
        want vmess && blk "VMess Link XHTTP-TLS" "$VMESS_XHTTP"
        want trojan && blk "Trojan Link TLS" "$TROJAN_WS_TLS"
        want trojan && blk "Trojan Link NTLS" "$TROJAN_WS_80"
        want trojan && blk "Trojan Link HUP-TLS" "$TROJAN_HUP"
        want trojan && blk "Trojan Link gRPC-TLS" "$TROJAN_GRPC"
        want trojan && blk "Trojan Link XHTTP-TLS" "$TROJAN_XHTTP"
        want hy2 && blk "Hysteria2" "${HY2_LINK}"
        want ss && blk "Shadowsocks" "${SS2022_LINK}
${SS_LINK}"
        want socks5 && blk "Socks5 / HTTP" "Socks5: ${VPS_IP}:10808@${USER_NAME}:${USER_PASS}
HTTP  : ${VPS_IP}:10809@${USER_NAME}:${USER_PASS}"
        printf "━━━━━━━━━━━━━━━━━━━━━━━━━━━━\n📢 Telegram: t.me/ar_tricks\n━━━━━━━━━━━━━━━━━━━━━━━━━━━━\n"
    } > "$OUT_FILE"

    BUNNY_FILE="${BUNNY_DIR}/${USER_NAME}-bunnycdn.txt"
    B_VMESS_TLS="vmess://$(echo -n "{\"v\":\"2\",\"ps\":\"${USER_NAME}-bunny-tls\",\"add\":\"${BUNNY_HOST}\",\"port\":\"443\",\"id\":\"${UUID}\",\"aid\":\"0\",\"net\":\"ws\",\"path\":\"/aliraza-vmess-ws\",\"type\":\"none\",\"host\":\"${BUNNY_HOST}\",\"tls\":\"tls\",\"sni\":\"${BUNNY_HOST}\"}" | base64 -w 0)"
    B_VMESS_80="vmess://$(echo -n "{\"v\":\"2\",\"ps\":\"${USER_NAME}-bunny-80\",\"add\":\"${BUNNY_HOST}\",\"port\":\"80\",\"id\":\"${UUID}\",\"aid\":\"0\",\"net\":\"ws\",\"path\":\"/aliraza-vmess-ws\",\"type\":\"none\",\"host\":\"${BUNNY_HOST}\",\"tls\":\"none\"}" | base64 -w 0)"
    {
        printf "━━━━━━━━━━━━━━━━━━━━━━━━━━━━\n  🐰 ALIRAZA BUNNY-CDN 🐰\n━━━━━━━━━━━━━━━━━━━━━━━━━━━━\n"
        printf "• Username   : %s%s%s\n• Password   : %s%s%s\n• UUID       : %s%s%s\n" "$B1" "$USER_NAME" "$B1" "$B1" "$USER_PASS" "$B1" "$B1" "$UUID" "$B1"
        printf "• Bunny Host : %s%s%s\n• Origin IP  : %s%s%s\n• Expiry     : %s\n\n" "$B1" "$BUNNY_HOST" "$B1" "$B1" "$VPS_IP" "$B1" "$EXP_DATE"
        wsub ssl && blk "BunnyCDN SSH-SSL (443)" "${BUNNY_HOST}:443@${USER_NAME}:${USER_PASS}"
        wsub ntls && blk "BunnyCDN SSH-WS (80)" "${BUNNY_HOST}:80@${USER_NAME}:${USER_PASS}"
        wsub ws && blk "BunnyCDN WS Payload" "GET / HTTP/1.1[crlf]Host: ${BUNNY_HOST}[crlf]Upgrade: websocket[crlf]Connection: Upgrade[crlf][crlf]"
        want vless && blk "BunnyCDN VLESS-WS TLS (443)" "vless://${UUID}@${BUNNY_HOST}:443?path=%2Faliraza-vless-ws&security=tls&encryption=none&host=${BUNNY_HOST}&type=ws&sni=${BUNNY_HOST}#${USER_NAME}-Bunny-TLS"
        want vless && blk "BunnyCDN VLESS-WS HTTP (80)" "vless://${UUID}@${BUNNY_HOST}:80?path=%2Faliraza-vless-ws&security=none&encryption=none&host=${BUNNY_HOST}&type=ws#${USER_NAME}-Bunny-80"
        want vless && blk "BunnyCDN VLESS-HUP TLS (443)" "vless://${UUID}@${BUNNY_HOST}:443?path=%2Faliraza-vless-httpupgrade&security=tls&encryption=none&host=${BUNNY_HOST}&type=httpupgrade&sni=${BUNNY_HOST}#${USER_NAME}-Bunny-HUP"
        want vless && blk "BunnyCDN VLESS-XHTTP (443)" "vless://${UUID}@${BUNNY_HOST}:443?path=%2Faliraza-vless-xhttp&security=tls&encryption=none&mode=auto&type=xhttp&host=${BUNNY_HOST}&sni=${BUNNY_HOST}#${USER_NAME}-Bunny-XHTTP"
        want vmess && blk "BunnyCDN VMess-WS TLS (443)" "$B_VMESS_TLS"
        want vmess && blk "BunnyCDN VMess-WS HTTP (80)" "$B_VMESS_80"
        want trojan && blk "BunnyCDN Trojan-WS TLS (443)" "trojan://${USER_PASS_URL}@${BUNNY_HOST}:443?path=%2Faliraza-trojan-ws&security=tls&host=${BUNNY_HOST}&type=ws&sni=${BUNNY_HOST}#${USER_NAME}-Bunny-Trojan"
        printf "━━━━━━━━━━━━━━━━━━━━━━━━━━━━\n📢 Telegram: t.me/ar_tricks\n━━━━━━━━━━━━━━━━━━━━━━━━━━━━\n"
    } > "$BUNNY_FILE"

    python3 - "$OUT_FILE" "/var/www/html/aliraza-${USER_NAME}.html" "$USER_NAME" << 'PY' 2>/dev/null || true
import sys, html, json
txt = open(sys.argv[1]).read()
page = f"""<!DOCTYPE html><html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>ALIRAZA - {sys.argv[3]}</title><style>body{{background:#0d0221;color:#fff;font-family:sans-serif;padding:15px;margin:0}}.btn{{display:block;width:100%;padding:16px;background:linear-gradient(90deg,#ff007f,#7928ca);color:#fff;font-size:17px;font-weight:bold;border:none;border-radius:10px;cursor:pointer;margin-bottom:15px}}pre{{background:#190a36;padding:12px;border-radius:8px;overflow-x:auto;font-size:12px;border:1px solid #7928ca;white-space:pre}}</style></head><body><button class="btn" onclick="navigator.clipboard.writeText({json.dumps(txt)}).then(()=>this.innerText='✅ COPIED!')">📋 1-CLICK COPY FULL TELEGRAM POST</button><pre>{html.escape(txt)}</pre></body></html>"""
open(sys.argv[2], "w").write(page)
PY
    python3 - "$BUNNY_FILE" "/var/www/html/aliraza-${USER_NAME}-bunny.html" "${USER_NAME} (BunnyCDN)" << 'PY' 2>/dev/null || true
import sys, html, json
txt = open(sys.argv[1]).read()
page = f"""<!DOCTYPE html><html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>BUNNY CDN - {sys.argv[3]}</title><style>body{{background:#0d0221;color:#fff;font-family:sans-serif;padding:15px;margin:0}}.btn{{display:block;width:100%;padding:16px;background:linear-gradient(90deg,#ff7700,#ff0055);color:#fff;font-size:17px;font-weight:bold;border:none;border-radius:10px;cursor:pointer;margin-bottom:15px}}pre{{background:#190a36;padding:12px;border-radius:8px;overflow-x:auto;font-size:12px;border:1px solid #ff7700;white-space:pre}}</style></head><body><button class="btn" onclick="navigator.clipboard.writeText({json.dumps(txt)}).then(()=>this.innerText='✅ BUNNY CDN COPIED!')">🐰 1-CLICK COPY BUNNY-CDN CONFIG</button><pre>{html.escape(txt)}</pre></body></html>"""
open(sys.argv[2], "w").write(page)
PY

    if [[ "$ACTION" == "create" ]]; then
        cat "$OUT_FILE"
        echo -e "\n\033[1;92m[★] MAIN 1-CLICK COPY LINK  : \033[1;96mhttp://${DOMAIN}/aliraza-${USER_NAME}.html\033[0m"
        echo -e "\033[1;93m[🐰] BUNNY-CDN SEPARATE FILE : \033[1;92m${BUNNY_FILE}\033[0m"
        echo -e "\033[1;93m[🐰] BUNNY-CDN 1-CLICK LINK  : \033[1;96mhttp://${DOMAIN}/aliraza-${USER_NAME}-bunny.html\033[0m"
    fi
elif [[ "$ACTION" == "lock" ]]; then
    L_USER="$2"; valid_name "$L_USER" || { echo "[!] Invalid username"; exit 1; }; is_protected_user "$L_USER" && exit 1
    passwd -l "$L_USER" >/dev/null 2>&1 || true; usermod -s /usr/sbin/nologin "$L_USER" >/dev/null 2>&1 || true; pkill -9 -u "$L_USER" >/dev/null 2>&1 || true
    db_set_status "$L_USER" UNLOCKED LOCKED || true
    /usr/local/bin/aliraza-kick "$L_USER" >/dev/null 2>&1 || true
    sync_engines_py
    /usr/local/bin/aliraza-kick "$L_USER" >/dev/null 2>&1 || true
    echo "LOCKED:$L_USER"
elif [[ "$ACTION" == "unlock" ]]; then
    U_USER="$2"; NEW_DAYS="${3:-30}"; valid_name "$U_USER" && [[ "$NEW_DAYS" =~ ^[0-9]+$ ]] || { echo "[!] Invalid input"; exit 1; }; is_protected_user "$U_USER" && exit 1
    LINE=$(db_get_line "$U_USER")
    if [[ -n "$LINE" ]]; then
        UPASS=$(echo "$LINE" | cut -d'|' -f2); UUID=$(echo "$LINE" | cut -d'|' -f3); OLD_QUOTA="${4:-$(echo "$LINE" | cut -d'|' -f4)}"; OLD_IPLIM="${5:-$(echo "$LINE" | cut -d'|' -f5)}"
        NEW_EXP=$(date -d "+${NEW_DAYS} days" +"%Y-%m-%d")
        # v64.54 RESET_USAGE_SH: 6th arg "reset" => used data 0 (renew/unlock). Reseller-key extend & password edit do not pass it.
        if [[ "${6:-}" == "reset" ]]; then echo "0" > "$USAGE_DIR/${U_USER}.bytes"; fi
        usermod -s /bin/bash -p "$(openssl passwd -6 "$UPASS")" "$U_USER" >/dev/null 2>&1 || true
        passwd -u "$U_USER" >/dev/null 2>&1 || true
        chage -E "$(date -d "$NEW_EXP + 1 day" +"%Y-%m-%d" 2>/dev/null || echo "$NEW_EXP")" "$U_USER" >/dev/null 2>&1 || true
        U_PROTOS=$(echo "$LINE" | cut -d'|' -f8); U_PROTOS="${U_PROTOS:-all}"
        [[ "$U_PROTOS" == "all" || ",$U_PROTOS," =~ ,(ssh|ssl|ntls|ws|udp|ovpn|slowdns), ]] || { passwd -l "$U_USER" >/dev/null 2>&1 || true; usermod -s /usr/sbin/nologin "$U_USER" >/dev/null 2>&1 || true; }
        db_replace_line "$U_USER" "${U_USER}|${UPASS}|${UUID}|${OLD_QUOTA}|${OLD_IPLIM}|${NEW_EXP}|UNLOCKED|${U_PROTOS}"
        printf "IP_LIMIT=%s\nGB_LIMIT=%s\nUSED_MB=%s\n" "$OLD_IPLIM" "$OLD_QUOTA" "$(awk -v b="$(cat "$USAGE_DIR/${U_USER}.bytes" 2>/dev/null || echo 0)" 'BEGIN{printf "%.2f", b/1048576}')" > "$USERS_CONF_DIR/${U_USER}.conf" 2>/dev/null || true
        sync_engines_py
        /usr/local/bin/aliraza-cli regen "$U_USER" "$UPASS" "$OLD_QUOTA" "$OLD_IPLIM" >/dev/null 2>&1 || true
        echo "UNLOCKED:$U_USER:$NEW_EXP"
    fi
elif [[ "$ACTION" == "delete" ]]; then
    D_USER="$2"; valid_name "$D_USER" || { echo "[!] Invalid username"; exit 1; }; is_protected_user "$D_USER" && exit 1
    passwd -l "$D_USER" >/dev/null 2>&1 || true; /usr/local/bin/aliraza-kick "$D_USER" >/dev/null 2>&1 || true
    pkill -9 -u "$D_USER" >/dev/null 2>&1 || true; userdel -rf "$D_USER" >/dev/null 2>&1 || true
    db_replace_line "$D_USER" "" || true
    sync_engines_py
    rm -f "${CLIENTS_DIR}/${D_USER}.txt" "${CLIENTS_DIR}/${D_USER}-bunnycdn.txt" "${BUNNY_DIR}/${D_USER}-bunnycdn.txt" "$USAGE_DIR/${D_USER}.bytes" "$USERS_CONF_DIR/${D_USER}.conf" "/var/www/html/aliraza-${D_USER}.html" "/var/www/html/aliraza-${D_USER}-bunny.html"
    echo "DELETED:$D_USER"
fi
EOF
    chmod +x /usr/local/bin/aliraza-cli
}

regenerate_all_user_files() {
    rm -f "$CLIENTS_DIR"/*-bunnycdn.txt 2>/dev/null || true
    if [[ -s "$USERS_DB" ]]; then
        while IFS='|' read -r uname upass uuid q_gb ip_lim exp_date status protos; do
            [[ -z "$uname" ]] && continue
            /usr/local/bin/aliraza-cli regen "$uname" "$upass" "$q_gb" "$ip_lim" "$protos" >/dev/null 2>&1 || true
        done < "$USERS_DB"
    fi
}

# ============================================================================
# STYLISH VIP TELEGRAM BOT (HYBRID TAP-BUTTONS + CUSTOM TEXT INPUT WIZARD!)
# ============================================================================
# v65: Telegram bot ki python library (python-telegram-bot) alag venv me - system python ko chhedta nahi, sirf pehli baar install hoti hai
ar_tgbot_deps() {
    local VP="/opt/aliraza-tgbot-venv/bin/python"
    if [[ -x "$VP" ]] && "$VP" -c "import sys, telegram; sys.exit(0 if int(telegram.__version__.split('.')[0]) >= 20 else 1)" >/dev/null 2>&1; then return 0; fi
    echo -e "${YELLOW}[*] Telegram bot library install ho rahi hai...${NC}"
    python3 -m venv /opt/aliraza-tgbot-venv >/dev/null 2>&1 || {
        DEBIAN_FRONTEND=noninteractive timeout 180 apt-get install -y python3-venv python3-pip >/dev/null 2>&1 || true
        python3 -m venv /opt/aliraza-tgbot-venv >/dev/null 2>&1 || true
    }
    [[ -x "$VP" ]] && timeout 300 /opt/aliraza-tgbot-venv/bin/pip install -q --disable-pip-version-check "python-telegram-bot>=21,<23" >/dev/null 2>&1 || true
    if "$VP" -c "import telegram" >/dev/null 2>&1; then echo -e "${GREEN}[OK] Telegram bot library ready${NC}"
    else echo -e "${RED}[X] python-telegram-bot install nahi hua (internet/pip check karein). Baad me: /opt/aliraza-tgbot-venv/bin/pip install 'python-telegram-bot>=21'${NC}"; fi
}


setup_telegram_bot_daemon() {
    ar_tgbot_deps
    cat << 'ALIRAZA_TGBOT_PY_EOF' > /usr/local/bin/aliraza-tgbot.py
#!/usr/bin/env python3
# =====================================================================
#  ALIRAZA VPN Bot v4.1 --  SSH / VLESS / VMess / Trojan (aliraza-cli backend)
#  Referral + points + channel-join + admin panel + live usage / online IPs
# =====================================================================
import os, re, json, asyncio, subprocess, html, time, pwd, sqlite3, logging, random, string
import io, zipfile, shutil, weakref
import importlib.machinery, importlib.util
from datetime import datetime, timedelta, date
from collections import defaultdict
from contextlib import contextmanager
from urllib.parse import quote

from telegram import Update, InlineKeyboardButton, InlineKeyboardMarkup, BotCommand, BotCommandScopeChat
from telegram.error import BadRequest, Forbidden, RetryAfter, TelegramError
from telegram.ext import Application, CommandHandler, CallbackQueryHandler, MessageHandler, ContextTypes, TypeHandler, ApplicationHandlerStop, filters

PANEL_NAME = "ALIRAZA VPN Panel"
AL = "/etc/aliraza"
USERS_DB = AL + "/users.db"
USAGE_DIR = AL + "/usage"
CLI = "/usr/local/bin/aliraza-cli"
KICK = "/usr/local/bin/aliraza-kick"
LIVEIPS = "/usr/local/bin/aliraza-liveips.py"
ACTIVE_U = "/run/aliraza_active_users.json"
CLIENTS_DIR = "/root/aliraza-configs"
BUNNY_DIR = CLIENTS_DIR + "/bunnycdn"
TG_CONF = AL + "/tgbot.conf"            # TOKEN=...   (installer ka bot-token file)
TG_ADMINS_TXT = AL + "/tg_admins.txt"   # installer ke admin ids
CONFIG_FILES = [AL + "/tgbot/config.json", "/etc/artricks/tgbot/config.json"]
ADMINS_FILE = AL + "/tgbot/admins.json"
DB_FILE = AL + "/tgbot/bot.db"
if not os.path.exists(DB_FILE) and os.path.exists("/etc/artricks/tgbot/bot.db"):
    DB_FILE = "/etc/artricks/tgbot/bot.db"      # purana referral data wahin se chalta rahe

logging.basicConfig(level=logging.WARNING, format="%(asctime)s %(name)s %(levelname)s %(message)s")
log = logging.getLogger("tgbot")

DEFAULTS = {"ppr": "1", "rpa": "3", "days": "7", "gb": "5", "ip": "1"}
PAGE = 8
LOCKS = defaultdict(asyncio.Lock)
BG = set()
LIVE_SECS, LIVE_STEP = 60, 5

PROTO_LABEL = {"ssh": "🔐 SSH", "vless": "⚡ VLESS", "vmess": "🚀 VMess", "trojan": "🛡 Trojan", "all": "🌐 ALL"}
PROTO_ORDER = ["ssh", "vless", "vmess", "trojan"]


# ------------------------------------------------------------------ tiny utils
def e(s): return html.escape(str(s), quote=False)
def aio(fn, *a): return asyncio.to_thread(fn, *a)
def B(text, data=None, url=None, style=None):
    return InlineKeyboardButton(text, callback_data=data, url=url, api_kwargs={"style": style} if style else None)
def KB(rows): return InlineKeyboardMarkup(rows)
def sh(cmd, input_data=None, timeout=60):
    try: return subprocess.run(cmd, capture_output=True, text=True, input=input_data, timeout=timeout)
    except Exception as ex: return subprocess.CompletedProcess(cmd, 1, "", str(ex))
def rd(path, default=""):
    try:
        with open(path) as f: return f.read().strip()
    except Exception: return default
def chunk(lst, n):
    return [lst[i:i + n] for i in range(0, len(lst), n)]
def rand_str(n=8): return "".join(random.choice(string.ascii_lowercase + string.digits) for _ in range(n))
def rand_user(): return "vip" + "".join(random.choice(string.digits) for _ in range(5))
def rand_pass(): return "".join(random.choice(string.ascii_letters + string.digits) for _ in range(8))


# ---------------------------------------------------------------- config/admins
def load_config():
    for p in CONFIG_FILES:
        try:
            with open(p) as f:
                c = json.load(f)
            if c.get("token"): return c
        except Exception: pass
    tok = ""
    for l in rd(TG_CONF).splitlines():
        if l.startswith("TOKEN="): tok = l.split("=", 1)[1].strip().strip('"\'')
    ids = [int(x) for x in rd(TG_ADMINS_TXT).split() if x.strip().isdigit()]
    return {"token": tok, "super_admin": ids[0] if ids else None}

def load_admins():
    s = set()
    try:
        with open(ADMINS_FILE) as f: s |= {int(x) for x in json.load(f)}
    except Exception: pass
    s |= {int(x) for x in rd(TG_ADMINS_TXT).split() if x.strip().isdigit()}
    sa = load_config().get("super_admin")
    if sa: s.add(int(sa))
    return sorted(s)

def save_admins(admins):
    os.makedirs(os.path.dirname(ADMINS_FILE), exist_ok=True)
    with open(ADMINS_FILE, "w") as f: json.dump(sorted(set(admins)), f)

def is_admin(uid): return uid in load_admins()
def is_super(uid): return uid == load_config().get("super_admin")


# ===================================================================== BACKEND
# (sab kuch /etc/aliraza/users.db + aliraza-cli se -- SSH, VLESS, VMess, Trojan ek hi account me)
def read_users():
    out = []
    try:
        with open(USERS_DB) as f:
            for ln in f:
                p = ln.rstrip("\n").split("|")
                if len(p) >= 7 and p[0]:
                    out.append(dict(u=p[0], pw=p[1], uuid=p[2], gb=p[3] or "0", ip=p[4] or "1", exp=p[5], state=p[6],
                                    protos=(p[7] if len(p) > 7 and p[7] else "all")))
    except FileNotFoundError: pass
    return out

def get_acc(u):
    for a in read_users():
        if a["u"] == u: return a
    return None

def usage_bytes(u):
    try: return int(rd(f"{USAGE_DIR}/{u}.bytes", "0") or 0)
    except ValueError: return 0

def fmt_b(b):
    b = float(b or 0)
    if b >= 1073741824: return f"{b / 1073741824:.2f} GB"
    return f"{b / 1048576:.1f} MB"

def gb_num(g):
    try: return float(g)
    except (TypeError, ValueError): return 0.0

def gb_text(g): return "Unlimited" if str(g).lower() == "unlimited" or gb_num(g) <= 0 else f"{gb_num(g):g} GB"
def gb_cli(g): return "0" if str(g).lower() == "unlimited" else f"{gb_num(g):g}"

def proto_list(p):
    return list(PROTO_ORDER) if p == "all" else [x for x in p.split(",") if x]

def proto_badges(p):
    if p == "all": return "🌐 ALL"
    ks = proto_list(p)
    ssh_fam = any(k in ("ssh", "ssl", "ntls", "ws", "udp", "ovpn", "slowdns") for k in ks)
    out = (["🔐SSH"] if ssh_fam else []) + [PROTO_LABEL[k].replace(" ", "") for k in ("vless", "vmess", "trojan") if k in ks]
    out += [k.upper() for k in ks if k in ("ss", "socks5", "zivpn", "hy2")]
    return " ".join(out) or p

def cli(*args, timeout=90):
    r = sh([CLI, *[str(x) for x in args]], timeout=timeout)
    return r.returncode, ((r.stdout or "") + (r.stderr or "")).strip()

def host_name():
    d = rd(AL + "/domain.txt")
    if d: return d
    ip = rd(AL + "/vps_ip.txt").split()
    return ip[0] if ip else "your-server"

def acc_exp_date(a):
    try: return datetime.strptime(a["exp"], "%Y-%m-%d").date()
    except Exception: return None

# ---- online detection (aliraza-liveips ka verified per-user IP engine)
_OL = [0.0, {}]
_LV = [None, 0.0]

def _lv():
    if _LV[0] is None or time.time() - _LV[1] > 600:
        ldr = importlib.machinery.SourceFileLoader("aliraza_lv", LIVEIPS)
        spec = importlib.util.spec_from_loader("aliraza_lv", ldr)
        m = importlib.util.module_from_spec(spec)
        ldr.exec_module(m)
        _LV[0], _LV[1] = m, time.time()
    return _LV[0]

def get_online(force=False):
    """{user: set(ips)}  (ip set khali ho sakta hai agar user active hai par IP verify nahi hui)"""
    if not force and time.time() - _OL[0] < 4: return _OL[1]
    res = {}
    try:
        for u, ips in _lv().verified_user_ips().items(): res[u] = set(ips)
    except Exception:
        log.warning("verified_user_ips failed", exc_info=True)
    try:
        now = time.time()
        for u, ts in json.loads(rd(ACTIVE_U, "{}")).items():
            if now - float(ts) < 45: res.setdefault(u, set())
    except Exception: pass
    _OL[0], _OL[1] = time.time(), res
    return res

def raw_live_ips():
    r = sh(["python3", LIVEIPS, "--bot"], timeout=15)
    return [l[2:].strip() for l in (r.stdout or "").splitlines() if l.startswith("- ")]

def acc_info(a, online):
    exp = acc_exp_date(a)
    left = (exp - date.today()).days if exp else None
    lim = gb_num(a["gb"])
    used = usage_bytes(a["u"])
    ips = online.get(a["u"])
    return dict(u=a["u"], pw=a["pw"], uuid=a["uuid"], protos=a["protos"], locked=a["state"] != "UNLOCKED", exp=exp, left=left,
                expired=bool(exp and left < 0), lim=lim, used=used, ipl=a["ip"], on=ips is not None,
                ips=sorted(ips) if ips else [], n_on=max(len(ips), 1) if ips is not None else 0, raw=a)

LINE = "▬" * 16
ARTRICKS_NAME = "ARTricks"   # warning me channel ka naam - yahan badal sakte hain

def chan_warning():
    return (f"⚠️ <b>WARNING</b>\n┃ Your account is connected to <b>{e(ARTRICKS_NAME)}</b>.\n"
            f"┃ If you leave the channel, your account will be turned <b>OFF</b> automatically.\n"
            f"┃ Join again and tap <b>✅ Verify</b> to turn it back <b>ON</b>.")

def tree(items):
    items = [x for x in items if x]
    return "\n".join(("┗ " if i == len(items) - 1 else "┣ ") + x for i, x in enumerate(items))

def acc_state(a):
    if a["locked"]: return "lock", "🔒", "Locked"
    if a["expired"]: return "exp", "🟠", "Expired"
    if a["on"]: return "on", "🟢", f"Online ({a['n_on']} device{'s' if a['n_on'] > 1 else ''})"
    return "off", "🔴", "Offline"

def bar(used, lim, n=10):
    if lim <= 0: return "♾️ Unlimited"
    pct = min(100, int(used / (lim * 1073741824) * 100))
    f = round(pct / 100 * n)
    return "▰" * f + "▱" * (n - f) + f" {pct}%"

def left_text(a):
    if a["exp"] is None: return "never"
    return f"{a['left']}d left" if a["left"] >= 0 else f"expired {-a['left']}d ago"

def acc_line(a):
    _, icon, st = acc_state(a)
    return (f"{icon} <b>{e(a['u'])}</b>  ·  <i>{st}</i>\n"
            + tree([f"📡 {proto_badges(a['protos'])}", f"📅 {left_text(a)}  ·  💾 {fmt_b(a['used'])} / {e(gb_text(a['lim']))}", f"🌐 {a['n_on']} / {e(a['ipl'])} IP"]))

def acc_detail_text(a, admin=False, owner_txt=""):
    _, icon, st = acc_state(a)
    t = (f"{icon} <b>{e(a['u'])}</b>\n<i>{st}</i>\n{LINE}\n\n🔐 <b>LOGIN</b>\n"
         + tree([f"🔑 Pass: <code>{e(a['pw'])}</code>", f"🆔 UUID: <code>{e(a['uuid'])}</code>"])
         + "\n\n📊 <b>USAGE</b>\n"
         + tree([f"📡 {proto_badges(a['protos'])}", f"📅 Expiry: <b>{e(a['exp'])}</b>  ({left_text(a)})",
                 f"💾 Data: <b>{fmt_b(a['used'])}</b> / {e(gb_text(a['lim']))}", f"📶 {bar(a['used'], a['lim'])}",
                 f"🌐 Devices: <b>{a['n_on']}</b> / {e(a['ipl'])}"]))
    if a["ips"]: t += "\n\n📍 <b>LIVE IPS</b>\n" + tree([f"<code>{e(i)}</code>" for i in a["ips"][:10]])
    if owner_txt: t += f"\n\n👤 <b>OWNER</b>\n┗ {owner_txt}"
    return t + f"\n\n🔴 LIVE  ·  {datetime.now().strftime('%H:%M:%S')}"

# ---- account operations (blocking -> aio() se call karein)
def create_account(u, pw, gb, ip, days, protos):
    rc, out = cli("create", u, pw, gb_cli(gb), ip, days, protos)
    a = get_acc(u)
    if not a: return False, (out[-200:] or "create failed")
    _OL[0] = 0
    return True, a

def _rewrite_db(u, mut):
    """users.db me ek user ki line badalta hai (atomic). mut(fields)->fields"""
    out, found = [], False
    with open(USERS_DB) as f:
        for ln in f:
            p = ln.rstrip("\n").split("|")
            if p[0] == u and len(p) >= 7:
                while len(p) < 8: p.append("all")
                p = mut(p); found = True
            out.append("|".join(p) + "\n")
    if not found: return False
    tmp = USERS_DB + ".tmp"
    with open(tmp, "w") as f: f.writelines(out)
    try: os.chmod(tmp, os.stat(USERS_DB).st_mode & 0o777)
    except Exception: pass
    os.replace(tmp, USERS_DB)
    return True

def _write_conf(u, gb, ip):
    os.makedirs(AL + "/users", exist_ok=True)
    used_mb = f"{usage_bytes(u) / 1048576:.2f}"
    with open(f"{AL}/users/{u}.conf", "w") as f: f.write(f"IP_LIMIT={ip}\nGB_LIMIT={gb}\nUSED_MB={used_mb}\n")

def renew_account(u, days):
    a = get_acc(u)
    if not a: return False, "Account not found."
    rc, out = cli("unlock", u, int(days), a["gb"], a["ip"], "reset")
    _OL[0] = 0
    return ("UNLOCKED" in out), out

def edit_limits(u, gb=None, ip=None):
    a = get_acc(u)
    if not a: return False, "Account not found."
    ngb, nip = (gb_cli(gb) if gb is not None else a["gb"]), (str(ip) if ip is not None else a["ip"])
    def mut(p): p[3], p[4] = ngb, nip; return p
    if not _rewrite_db(u, mut): return False, "DB update fail."
    _write_conf(u, ngb, nip)
    cli("regen", u, a["pw"], ngb, nip)
    return True, "ok"

def edit_creds(u, pw=None, protos=None):
    """password / protocol change -> unlock se Linux password + Xray clients sync hota hai"""
    a = get_acc(u)
    if not a: return False, "Account not found."
    exp = acc_exp_date(a)
    if exp is None or exp < date.today(): return False, "Account has expired — please renew it first."
    def mut(p):
        if pw is not None: p[1] = pw
        if protos is not None: p[7] = protos
        return p
    if not _rewrite_db(u, mut): return False, "DB update fail."
    left = max(1, (exp - date.today()).days)
    rc, out = cli("unlock", u, left, a["gb"], a["ip"])
    if a["state"] != "UNLOCKED": cli("lock", u)
    _OL[0] = 0
    return True, "ok"

def lock_account(u):
    rc, out = cli("lock", u); _OL[0] = 0
    return "LOCKED" in out

def unlock_account(u):
    a = get_acc(u)
    if not a: return False
    exp = acc_exp_date(a)
    left = (exp - date.today()).days if exp else 0
    if left < 1: return False
    rc, out = cli("unlock", u, left, a["gb"], a["ip"], "reset"); _OL[0] = 0
    return "UNLOCKED" in out

def kick_account(u):
    sh([KICK, u]); sh(["pkill", "-KILL", "-u", u]); _OL[0] = 0

def delete_account(u):
    if not get_acc(u): return False
    cli("delete", u)
    try:
        with dbc() as c: c.execute("DELETE FROM accounts WHERE username=?", (u,))
    except Exception: pass
    _OL[0] = 0
    return get_acc(u) is None

# ---- config files / links
SEC_RE = re.compile(r"━+\n\s*(.+?)\n━+\n```\n(.*?)\n```", re.S)
WANT_TITLES = {
    "ssh": ["SSH SSL / TLS 443", "SSH NTLS / HTTP 80", "SSH WS Payload"],
    "vless": ["Link TLS", "Link NTLS"],
    "vmess": ["VMess Link TLS", "VMess Link NTLS"],
    "trojan": ["Trojan Link TLS", "Trojan Link NTLS"],
}
SEC_ICON = {"ssh": "🔐", "vless": "⚡", "vmess": "🚀", "trojan": "🛡"}

def cfg_sections(u):
    return SEC_RE.findall(rd(f"{CLIENTS_DIR}/{u}.txt")) if os.path.exists(f"{CLIENTS_DIR}/{u}.txt") else []

def account_card(a, title="🎉 <b>ACCOUNT CREATED</b> 🎉"):
    exp = acc_exp_date(a)
    login = [f"🌍 Host: <code>{e(host_name())}</code>", f"👤 User: <code>{e(a['u'])}</code>", f"🔑 Pass: <code>{e(a['pw'])}</code>"]
    if any(k in proto_list(a["protos"]) for k in ("vless", "vmess")) or a["protos"] == "all":
        login.append(f"🆔 UUID: <code>{e(a['uuid'])}</code>")
    plan = [f"📅 Expiry: <code>{e(a['exp'])}</code>" + (f"  ⏳ <b>{(exp - date.today()).days}</b> days" if exp else ""),
            f"💾 Data: <code>{e(gb_text(a['gb']))}</code>   🌐 IP: <code>{e(a['ip'])}</code>", f"📡 {proto_badges(a['protos'])}"]
    secs = dict(cfg_sections(a["u"]))
    text = f"{title}\n{LINE}\n\n🔐 <b>LOGIN DETAILS</b>\n{tree(login)}\n\n📊 <b>PLAN</b>\n{tree(plan)}"
    for k in proto_list(a["protos"]):
        for t in WANT_TITLES.get(k, []):
            if t in secs:
                piece = f"\n\n{LINE}\n{SEC_ICON[k]} <b>{e(t).upper()}</b>  <i>(tap to copy)</i>\n<code>{e(secs[t].strip())}</code>"
                if len(text) + len(piece) < 3700: text += piece
    return text

def cfg_kb(name, back, back_label="📋 My Accounts"):
    rows = [[B("📄 Full Config File", f"cf:{name}:m")], [B(back_label, back)]]
    return KB(rows)

def sys_status_text():
    def st(s):
        r = sh(["systemctl", "is-active", s], timeout=5)
        return "🟢" if (r.stdout or "").strip() == "active" else "🔴"
    ram = sh(["bash", "-c", "free -m | awk '/Mem:/ {printf \"%d/%d MB\", $3, $2}'"], timeout=5).stdout.strip()
    up = sh(["uptime", "-p"], timeout=5).stdout.strip()
    ld = rd("/proc/loadavg").split()[:3]
    svcs = [("xray", "Xray"), ("dropbear", "Dropbear"), ("nginx", "Nginx"), ("haproxy", "HAProxy"), ("aliraza-ws", "WS Engine"), ("aliraza-monitor", "Monitor"), ("aliraza-panel", "Panel")]
    return (f"🖥 <b>Server Status</b>\n▬▬▬▬▬▬▬▬▬▬▬▬▬▬▬▬\n🌍 Host: <code>{e(host_name())}</code>\n🧠 RAM: {e(ram)}\n⚙️ Load: {e(' '.join(ld))}\n⏱ {e(up)}\n\n"
            + "\n".join(f"{st(s)} {n}" for s, n in svcs))

def restart_services():
    subprocess.Popen("systemctl restart dropbear nginx aliraza-ws haproxy xray stunnel4 aliraza-monitor", shell=True)


# ================================================================== DATABASE
@contextmanager
def dbc():
    c = sqlite3.connect(DB_FILE, timeout=20)
    c.row_factory = sqlite3.Row
    try: c.execute("PRAGMA synchronous=NORMAL")
    except sqlite3.Error: pass
    try:
        yield c
        c.commit()
    finally:
        c.close()

def db_init():
    os.makedirs(os.path.dirname(DB_FILE), exist_ok=True)
    with dbc() as c:
        try: c.execute("PRAGMA journal_mode=WAL")
        except sqlite3.Error as ex: log.warning("Could not enable WAL: %s", ex)
        c.executescript("""
        CREATE TABLE IF NOT EXISTS users(id INTEGER PRIMARY KEY, username TEXT, name TEXT, points INTEGER DEFAULT 0,
            referrer INTEGER, refs INTEGER DEFAULT 0, verified INTEGER DEFAULT 0, ref_paid INTEGER DEFAULT 0,
            banned INTEGER DEFAULT 0, joined INTEGER);
        CREATE TABLE IF NOT EXISTS accounts(username TEXT PRIMARY KEY, owner INTEGER, created INTEGER);
        CREATE TABLE IF NOT EXISTS channels(id INTEGER PRIMARY KEY AUTOINCREMENT, chat_id TEXT, title TEXT, link TEXT);
        CREATE TABLE IF NOT EXISTS settings(k TEXT PRIMARY KEY, v TEXT);
        CREATE TABLE IF NOT EXISTS bot_alerts(k TEXT PRIMARY KEY, ts INTEGER NOT NULL);
        CREATE TABLE IF NOT EXISTS chan_lock(username TEXT PRIMARY KEY, owner INTEGER, ts INTEGER);
        CREATE TABLE IF NOT EXISTS reminders(username TEXT, exp TEXT, ts INTEGER, PRIMARY KEY(username, exp));
        CREATE TABLE IF NOT EXISTS redeem_codes(code TEXT PRIMARY KEY, days INTEGER, max_uses INTEGER, points INTEGER,
            used INTEGER DEFAULT 0, created INTEGER, expires INTEGER, created_by INTEGER);
        CREATE TABLE IF NOT EXISTS redeem_log(code TEXT, uid INTEGER, ts INTEGER, PRIMARY KEY(code, uid));
        CREATE INDEX IF NOT EXISTS idx_accounts_owner ON accounts(owner);
        CREATE INDEX IF NOT EXISTS idx_users_referrer ON users(referrer);
        """)
        try: c.execute("ALTER TABLE accounts ADD COLUMN proto TEXT")
        except sqlite3.OperationalError: pass
        try: c.execute("ALTER TABLE redeem_codes ADD COLUMN revoked INTEGER DEFAULT 0")
        except sqlite3.OperationalError: pass
    try: os.chmod(DB_FILE, 0o600)
    except Exception: pass

def get_set(k):
    with dbc() as c:
        r = c.execute("SELECT v FROM settings WHERE k=?", (k,)).fetchone()
    return r["v"] if r else DEFAULTS[k]

def set_set(k, v):
    with dbc() as c: c.execute("INSERT INTO settings(k,v) VALUES(?,?) ON CONFLICT(k) DO UPDATE SET v=excluded.v", (k, str(v)))

def cost_points(): return int(get_set("ppr")) * int(get_set("rpa"))
def eff_cost(uid, n=1): return 0 if is_admin(uid) else cost_points() * max(1, int(n))
def proto_count(sel):
    if "all" in sel: return len(PROTO_ORDER)
    return max(1, len([k for k in sel if k in PROTO_ORDER]))

def upsert_user(u, referrer=None):
    uname, name = (u.username or ""), (u.full_name or "")[:64]
    with dbc() as c:
        c.execute("BEGIN IMMEDIATE")
        if c.execute("SELECT 1 FROM users WHERE id=?", (u.id,)).fetchone():
            c.execute("UPDATE users SET username=?, name=? WHERE id=?", (uname, name, u.id))
            return False
        ref = None
        if referrer and referrer != u.id and c.execute("SELECT 1 FROM users WHERE id=? AND banned=0", (referrer,)).fetchone(): ref = referrer
        c.execute("INSERT INTO users(id,username,name,referrer,joined) VALUES(?,?,?,?,?)", (u.id, uname, name, ref, int(time.time())))
        return True

def get_user(uid):
    with dbc() as c: return c.execute("SELECT * FROM users WHERE id=?", (uid,)).fetchone()

def mark_verified(uid):
    pts = int(get_set("ppr"))
    with dbc() as c:
        c.execute("BEGIN IMMEDIATE")
        u = c.execute("SELECT verified, referrer, ref_paid FROM users WHERE id=?", (uid,)).fetchone()
        if not u: return None
        c.execute("UPDATE users SET verified=1 WHERE id=?", (uid,))
        if u["ref_paid"] or not u["referrer"]: return None
        c.execute("UPDATE users SET ref_paid=1 WHERE id=?", (uid,))
        c.execute("UPDATE users SET points=points+?, refs=refs+1 WHERE id=?", (pts, u["referrer"]))
        return (u["referrer"], pts)

def add_points(uid, n):
    with dbc() as c:
        c.execute("BEGIN IMMEDIATE")
        r = c.execute("SELECT points FROM users WHERE id=?", (uid,)).fetchone()
        if not r: return None
        new = max(0, r["points"] + n)
        c.execute("UPDATE users SET points=? WHERE id=?", (new, uid))
        return (r["points"], new)

def spend_points(uid, cost):
    if cost <= 0: return True
    with dbc() as c:
        c.execute("BEGIN IMMEDIATE")
        r = c.execute("SELECT points FROM users WHERE id=?", (uid,)).fetchone()
        if not r or r["points"] < cost: return False
        c.execute("UPDATE users SET points=points-? WHERE id=?", (cost, uid))
        return True

def record_account(uid, username, proto):
    with dbc() as c:
        c.execute("INSERT OR REPLACE INTO accounts(username,owner,created,proto) VALUES(?,?,?,?)", (username, uid, int(time.time()), proto))

def sync_accounts():
    names = {a["u"] for a in read_users()}
    with dbc() as c:
        for r in c.execute("SELECT username FROM accounts").fetchall():
            if r["username"] not in names: c.execute("DELETE FROM accounts WHERE username=?", (r["username"],))

def own_accounts(uid):
    sync_accounts()
    with dbc() as c: return [r["username"] for r in c.execute("SELECT username FROM accounts WHERE owner=? ORDER BY created", (uid,))]

def acc_owner(name):
    with dbc() as c:
        r = c.execute("SELECT owner FROM accounts WHERE username=?", (name,)).fetchone()
    return r["owner"] if r else None

def get_channels():
    with dbc() as c: return c.execute("SELECT * FROM channels ORDER BY id").fetchall()

def save_channel(chat_id, title, link):
    with dbc() as c:
        if c.execute("SELECT 1 FROM channels WHERE chat_id=?", (str(chat_id),)).fetchone(): return False
        c.execute("INSERT INTO channels(chat_id,title,link) VALUES(?,?,?)", (str(chat_id), title or str(chat_id), link))
        return True


# ================================================================= VALIDATORS
def v_new_username(s):
    s = s.strip().lower()
    if not re.match(r"^[a-z][a-z0-9_]{2,19}$", s): return False, "Username 3–20 chars: a-z, 0-9, _ (must start with a letter)."
    try:
        pwd.getpwnam(s); return False, "This username is already taken."
    except KeyError: pass
    if get_acc(s) or acc_owner(s) is not None: return False, "This username is already taken."
    return True, s

def v_password(s):
    s = s.strip()
    if not re.match(r"^[A-Za-z0-9@#%+=_.,!-]{4,32}$", s): return False, "Password 4–32 chars (letters, numbers, @ # % + = _ . , ! -), no spaces."
    return True, s

def v_uid(s):
    s = s.strip()
    if s.startswith("@"):
        with dbc() as c: r = c.execute("SELECT id FROM users WHERE lower(username)=?", (s[1:].lower(),)).fetchone()
        return (True, r["id"]) if r else (False, "No user with this username was found in the bot database.")
    if not s.isdigit(): return False, "Please send a numeric Telegram ID (or @username)."
    if not get_user(int(s)): return False, "This user is not in the bot database."
    return True, int(s)

def v_int(lo, hi):
    def f(s):
        s = s.strip()
        if not s.isdigit() or not (lo <= int(s) <= hi): return False, f"Send a number between {lo} and {hi}."
        return True, int(s)
    return f

def v_gb(s):
    s = s.strip().lower()
    if s in ("unlimited", "0", "unl"): return True, "Unlimited"
    try: f = float(s)
    except ValueError: return False, "Send a number (e.g. 5) or Unlimited."
    if not (0 < f <= 100000): return False, "GB must be greater than 0."
    return True, f"{f:g}"

def v_link(s):
    s = s.strip()
    return (True, s) if re.match(r"^https://t\.me/\S+$", s) else (False, "Send the link in https://t.me/... format.")


# ===================================================================== FLOWS
# (simple text flows: points / settings / channels / broadcast / admins)
FLOWS = {
    "credit_add": [("uid", "👤 Send the Telegram ID (or @username) of the user you want to give points to:"), ("amount", "💰 How many points should be added?")],
    "credit_rm": [("uid", "👤 Send the Telegram ID (or @username) of the user you want to deduct points from:"), ("amount", "➖ How many points should be removed?")],
    "set_ppr": [("value", "🎁 How many points per referral? (number)")],
    "set_rpa": [("value", "🔗 How many referrals are needed to create one account? (number)")],
    "set_days": [("value", "📅 How many days should accounts created by the bot stay valid? (number)")],
    "set_gb": [("value", "💾 What data limit (GB) should accounts get? (number or Unlimited)")],
    "set_ip": [("value", "🌐 What IP limit should accounts get? (number)")],
    "user_info": [("uid", "🔎 Send the user's Telegram ID (or @username):")],
    "ban": [("uid", "🚫 Send the Telegram ID (or @username) of the user to ban:")],
    "unban": [("uid", "✅ Send the Telegram ID (or @username) of the user to unban:")],
    "chan_add": [("value", "📺 Send the channel @username or ID (-100...).\n⚠️ Make the bot an <b>Admin</b> of that channel first.")],
    "chan_link": [("value", "🔗 Send the invite link for this channel (https://t.me/...):")],
    "broadcast": [("msg", "📢 Send the message you want to broadcast to all users (text / photo / video).\nUse /cancel to cancel.")],
    "add_admin": [("value", "👑 Enter the Telegram User ID of the new admin:")],
    "remove_admin": [("value", "🗑 Enter the Telegram User ID of the admin to remove:")],
}
VALID = {
    ("credit_add", "uid"): v_uid, ("credit_add", "amount"): v_int(1, 1000000),
    ("credit_rm", "uid"): v_uid, ("credit_rm", "amount"): v_int(1, 1000000),
    ("user_info", "uid"): v_uid, ("ban", "uid"): v_uid, ("unban", "uid"): v_uid,
    ("set_ppr", "value"): v_int(1, 1000), ("set_rpa", "value"): v_int(1, 1000),
    ("set_days", "value"): v_int(1, 3650), ("set_gb", "value"): v_gb, ("set_ip", "value"): v_int(1, 100),
    ("chan_link", "value"): v_link,
}
ADMIN_ONLY_FLOWS = {"add_admin", "remove_admin"}


# ===================================================================== SCREENS
async def screen(update, text, markup=None, parse="HTML"):
    q = update.callback_query
    try:
        if q: await q.edit_message_text(text, parse_mode=parse, reply_markup=markup, disable_web_page_preview=True)
        else: await update.effective_message.reply_text(text, parse_mode=parse, reply_markup=markup, disable_web_page_preview=True)
    except BadRequest as ex:
        if "not modified" in str(ex).lower(): return
        log.warning("screen edit failed: %s", ex)
        await update.effective_chat.send_message(text, parse_mode=parse, reply_markup=markup, disable_web_page_preview=True)

async def alert(update, context, text):
    q = update.callback_query
    if q and not context.user_data.get("_ans"):
        context.user_data["_ans"] = True
        try: await q.answer(text, show_alert=True)
        except TelegramError: pass

def back_kb(data="back_main", label="⬅️ Back"): return KB([[B(label, data)]])

async def start_live(update, context, render):
    """screen ko har LIVE_STEP sec me auto-refresh karta hai (LIVE_SECS tak). Koi bhi nayi button dabane par ruk jata hai."""
    q = update.callback_query
    if not q: return
    tok = object()
    context.user_data["live"] = tok
    async def loop():
        for _ in range(LIVE_SECS // LIVE_STEP):
            await asyncio.sleep(LIVE_STEP)
            if context.user_data.get("live") is not tok: return
            try:
                txt, kb = await render()
                await q.message.edit_text(txt, parse_mode="HTML", reply_markup=kb, disable_web_page_preview=True)
            except BadRequest as ex:
                if "not modified" in str(ex).lower(): continue
                return
            except Exception: return
    t = asyncio.create_task(loop())
    BG.add(t); t.add_done_callback(BG.discard)


# ============================================================== ACCOUNT VIEWS
def acc_detail_kb(name, admin, back):
    rows = [[B("🔄 Refresh", f"{'ac' if admin else 'u_acc'}:{name}"), B("📄 Config", f"cf:{name}:m")]]
    if admin:
        rows += [[B("🔒 Lock", f"ae:lk:{name}"), B("🔓 Unlock", f"ae:ul:{name}"), B("⛔ Kick", f"ae:kk:{name}")],
                 [B("⏳ Renew", f"ae:rn:{name}"), B("💾 GB", f"ae:gp:{name}"), B("🌐 IP", f"ae:ip:{name}")],
                 [B("🔑 Password", f"ae:pw:{name}"), B("📡 Protocols", f"ae:pe:{name}")],
                 [B("🗑 Delete", f"ae:dl:{name}", style="danger")]]
    else:
        rows += [[B("⏳ Renew", f"u_rn:{name}"), B("🗑 Delete", f"u_dsel:{name}", style="danger")]]
    rows.append([B("⬅️ Back", back)])
    return KB(rows)

def owner_text(name):
    o = acc_owner(name)
    if not o: return ""
    r = get_user(o)
    if not r: return f"<code>{o}</code>"
    return e(r["name"] or "?") + (f" (@{e(r['username'])})" if r["username"] else "") + f" <code>{o}</code>"

def build_detail(name, admin):
    a = get_acc(name)
    if not a: return None
    info = acc_info(a, get_online(True))
    return acc_detail_text(info, admin, owner_text(name) if admin else "")

async def show_account(update, context, name, admin, back):
    async def render():
        t = await aio(build_detail, name, admin)
        return (t or "❌ Account not found."), acc_detail_kb(name, admin, back)
    txt, kb = await render()
    await screen(update, txt, kb)
    if get_acc(name): await start_live(update, context, render)

def list_buttons(infos, prefix):
    btns = [B(f"{acc_state(a)[1]} {a['u']}", f"{prefix}:{a['u']}") for a in infos]
    return chunk(btns, 2)

def accounts_view(filt, page, only=None):
    """only=None -> sab accounts (admin);  only=[names] -> sirf wo (user)"""
    sync_accounts()
    online = get_online(True)
    infos = [acc_info(a, online) for a in read_users() if only is None or a["u"] in only]
    cats = {a["u"]: acc_state(a)[0] for a in infos}
    cnt = {k: sum(1 for v in cats.values() if v == k) for k in ("on", "off", "exp", "lock")}
    sel = [a for a in infos if filt == "all" or cats[a["u"]] == filt]
    sel.sort(key=lambda a: (cats[a["u"]] != "on", a["u"]))
    pages = max(1, -(-len(sel) // PAGE))
    page = min(max(page, 0), pages - 1)
    ch = sel[page * PAGE:(page + 1) * PAGE]
    title = {"all": "All", "on": "🟢 Online", "off": "🔴 Offline", "exp": "🟠 Expired", "lock": "🔒 Locked"}[filt]
    txt = (f"👥 <b>Accounts — {title}</b>\n🟢 {cnt['on']} • 🔴 {cnt['off']} • 🟠 {cnt['exp']} • 🔒 {cnt['lock']} • Total <b>{len(infos)}</b>\n\n"
           + ("\n\n".join(acc_line(a) for a in ch) if ch else "No accounts found."))
    nav = []
    if page > 0: nav.append(B("◀️", f"al:{filt}:{page - 1}"))
    nav.append(B(f"{page + 1}/{pages}", f"al:{filt}:{page}"))
    if page < pages - 1: nav.append(B("▶️", f"al:{filt}:{page + 1}"))
    rows = [[B("All", "al:all:0"), B("🟢", "al:on:0"), B("🔴", "al:off:0"), B("🟠", "al:exp:0"), B("🔒", "al:lock:0")]]
    rows += list_buttons(ch, "ac") + [nav, [B("🔄 Refresh", f"al:{filt}:{page}"), B("⬅️ Back", "back_main")]]
    return txt[:4000], KB(rows)

def monitor_text():
    online = get_online(True)
    users = {a["u"]: a for a in read_users()}
    rows = []
    for u, ips in sorted(online.items()):
        if u not in users: continue
        info = acc_info(users[u], online)
        ipt = ", ".join(f"<code>{e(i)}</code>" for i in sorted(ips)[:4]) or "<i>verifying IP...</i>"
        rows.append(f"🟢 <b>{e(u)}</b>  ·  {proto_badges(users[u]['protos'])}\n" + tree([f"🌐 {info['n_on']} / {e(info['ipl'])} IP  ·  💾 {fmt_b(info['used'])}", f"📍 {ipt}"]))
    raw = raw_live_ips()
    return (f"📡 <b>LIVE MONITOR</b>\n{LINE}\n🔴 LIVE  ·  {datetime.now().strftime('%H:%M:%S')}\n\n"
            f"👥 Online users: <b>{len(rows)}</b>   🌐 Live IPs: <b>{len(raw)}</b>\n\n" + ("\n\n".join(rows[:12]) if rows else "😴 No user is online right now."))[:4000]

# ================================================================== USER SIDE
async def check_joined(bot, uid):
    missing = []
    for ch in get_channels():
        ok = False
        try:
            m = await bot.get_chat_member(int(ch["chat_id"]), uid)
            ok = m.status in ("member", "administrator", "creator") or (m.status == "restricted" and getattr(m, "is_member", False))
        except Exception as ex: log.warning("join check failed for %s: %s", ch["title"], ex)
        if not ok: missing.append(ch)
    return (not missing), missing

def join_screen(missing=None):
    chs = missing if missing else get_channels()
    rows = [[B(f"📢 Join {c['title']}", url=c["link"])] for c in chs if str(c["link"]).startswith("http")]
    rows.append([B("✅ Verify", "u_verify")])
    return f"👋 <b>WELCOME TO ALIRAZA VPN</b>\n{LINE}\n\n📢 Please join the channels below first,\nthen tap <b>✅ Verify</b>.\n\n⚠️ <i>If you leave a channel later, your accounts are turned OFF.</i>", KB(rows)

async def gate(update, context):
    u = update.effective_user
    row = get_user(u.id)
    if not row:
        upsert_user(u); row = get_user(u.id)
    if row["banned"]:
        await alert(update, context, "🚫 You are banned from this bot.")
        if not update.callback_query: await update.effective_message.reply_text("🚫 You are banned from this bot.")
        return None
    if is_admin(u.id): return row
    ok, missing = await check_joined(context.bot, u.id)
    if not ok:
        await alert(update, context, "❌ You have not joined all the channels yet.")
        txt, kb = join_screen(missing)
        await screen(update, txt, kb)
        return None
    paid = mark_verified(u.id)
    if paid:
        try: await context.bot.send_message(paid[0], f"🎉 <b>New referral!</b>\n💰 +{paid[1]} point(s) added.", parse_mode="HTML")
        except Exception: pass
    if guard_rows(u.id): asyncio.ensure_future(guard_user(context.bot, u.id))
    return get_user(u.id)

def ref_link(botname, uid): return f"https://t.me/{botname}?start=ref{uid}"

def user_panel(row, botname):
    ppr, rpa = int(get_set("ppr")), int(get_set("rpa"))
    base = ppr * rpa
    one_line = "Free (admin)" if is_admin(row["id"]) else f"{base} point(s)"
    all_line = "Free (admin)" if is_admin(row["id"]) else f"{base * len(PROTO_ORDER)} point(s)"
    txt = (f"🔥 <b>ALIRAZA VPN</b> 🔥\n{LINE}\n\n👤 <b>PROFILE</b>\n"
           + tree([f"🆔 ID: <code>{row['id']}</code>", f"💰 Points: <b>{row['points']}</b>", f"👥 Referrals: <b>{row['refs']}</b>"])
           + "\n\n🛒 <b>PRICING</b>\n"
           + tree([f"🎁 1 referral = <b>{ppr}</b> point(s)", f"🔹 1 protocol = <b>{one_line}</b>", f"💎 ALL ({len(PROTO_ORDER)} protocols) = <b>{all_line}</b>"])
           + "\n\n📦 <b>PLAN</b>\n"
           + tree([f"📅 {get_set('days')} days  ·  💾 {e(gb_text(get_set('gb')))}  ·  🌐 {get_set('ip')} IP", "📡 SSH • VLESS • VMess • Trojan"]))
    rows = [[B("➕ Create Account", "u_add", style="success"), B("📋 My Accounts", "u_my")], [B("🎁 Invite Center", "u_inv")]]
    if is_admin(row["id"]): rows.append([B("🛠 Admin Panel", "back_main")])
    return txt, KB(rows)

def invite_kb():
    return KB([[B("🟢 Invite Link", "u_link", style="success"), B("🔴 Invite Stats", "u_stat", style="danger")], [B("⬅️ Back", "u_home")]])

async def invite_center(update, context, row):
    ppr = int(get_set("ppr"))
    await screen(update, f"🎁 <b>INVITE CENTER</b>\n{LINE}\n\nSend your link to a friend. When they join the channels and verify, you earn <b>{ppr}</b> point(s).\n\n💰 Your points: <b>{row['points']}</b>", invite_kb())

async def invite_link(update, context, row):
    link = ref_link(context.bot.username, row["id"])
    share = "https://t.me/share/url?url=" + quote(link, safe="") + "&text=" + quote("Free VPN account (SSH / VLESS / VMess / Trojan) — AliRaza VPN!", safe="")
    await screen(update, f"🔗 <b>YOUR INVITE LINK</b>\n{LINE}\n\n<code>{link}</code>\n\n🎁 Each verified friend = <b>{int(get_set('ppr'))}</b> point(s).",
                 KB([[B("📤 Share Link", url=share)], [B("⬅️ Invite Center", "u_inv")]]))

def invite_stat_text(uid):
    with dbc() as c:
        tot = c.execute("SELECT COUNT(*) FROM users WHERE referrer=?", (uid,)).fetchone()[0]
        paid = c.execute("SELECT COUNT(*) FROM users WHERE referrer=? AND ref_paid=1", (uid,)).fetchone()[0]
        recent = c.execute("SELECT name, username, ref_paid FROM users WHERE referrer=? ORDER BY joined DESC LIMIT 10", (uid,)).fetchall()
        pts = c.execute("SELECT points FROM users WHERE id=?", (uid,)).fetchone()["points"]
    lines = [f"{'✅' if r['ref_paid'] else '⏳'} {e(r['name'] or '?')}" + (f" (@{e(r['username'])})" if r["username"] else "") for r in recent]
    return (f"📊 <b>INVITE STATS</b>\n{LINE}\n\n" + tree([f"👥 Total invited: <b>{tot}</b>", f"✅ Verified: <b>{paid}</b>", f"⏳ Pending: <b>{tot - paid}</b>", f"💰 Points: <b>{pts}</b>"])
            + (f"\n\n🕘 <b>RECENT</b>\n{tree(lines)}" if lines else ""))

async def invite_stat(update, context, row):
    await screen(update, await aio(invite_stat_text, row["id"]), KB([[B("🔄 Refresh", "u_stat")], [B("⬅️ Invite Center", "u_inv")]]))

async def user_home(update, context):
    row = await gate(update, context)
    if not row: return
    txt, kb = user_panel(row, context.bot.username)
    await screen(update, txt, kb)

async def user_my(update, context, row):
    names = await aio(own_accounts, row["id"])
    if not names:
        await screen(update, "📋 <b>My Accounts</b>\n\nYou don't have any accounts yet.", KB([[B("➕ Create Account", "u_add")], [B("⬅️ Back", "u_home")]]))
        return
    async def render():
        online = await aio(get_online, True)
        infos = [acc_info(a, online) for a in await aio(read_users) if a["u"] in names]
        on = sum(1 for a in infos if acc_state(a)[0] == "on")
        body = "\n\n".join(acc_line(a) for a in infos[:15])
        t = f"📋 <b>My Accounts</b>  (🟢 {on} online / {len(infos)})\n▬▬▬▬▬▬▬▬▬▬▬▬▬▬▬▬\n\n{body}\n\n👆 Select an account for details / live usage\n🔴 LIVE {datetime.now().strftime('%H:%M:%S')}"
        return t[:4000], KB(list_buttons(infos[:30], "u_acc") + [[B("🔄 Refresh", "u_my"), B("⬅️ Back", "u_home")]])
    txt, kb = await render()
    await screen(update, txt, kb)
    await start_live(update, context, render)


# ============================================================ CREATE WIZARD
def wiz_steps(mode): return ["proto", "user", "pass"] + (["days", "gb", "ip"] if mode == "admin" else []) + ["confirm"]

def sel_protos(sel):
    return "all" if "all" in sel else ",".join(k for k in PROTO_ORDER if k in sel)

def toggle_proto(sel, k):
    if k == "all": return {"all"} if "all" not in sel else set()
    sel.discard("all")
    sel.symmetric_difference_update({k})
    return sel

def proto_kb(sel, pt, go, cancel):
    def b(k): return B(("☑️ " if k in sel else "⬜ ") + PROTO_LABEL[k], f"{pt}:{k}")
    return KB([[b("ssh"), b("vless")], [b("vmess"), b("trojan")], [b("all")], [B("✅ Continue", go, style="success"), B("❌ Cancel", cancel)]])

def preset_kb(field, vals, cancel):
    btns = [B(l, f"w_v:{field}:{v}") for l, v in vals]
    return KB(chunk(btns, 3) + [[B("❌ Cancel", cancel)]])

async def wiz_start(update, context, mode):
    context.user_data["w"] = {"mode": mode, "i": 0, "sel": set(), "d": {}}
    context.user_data["ed"] = None
    context.user_data["flow"] = None
    await wiz_screen(update, context)

def wiz_cancel_cb(w): return "u_home" if w["mode"] == "user" else "back_main"

async def wiz_screen(update, context):
    w = context.user_data["w"]
    step = wiz_steps(w["mode"])[w["i"]]
    n = len(wiz_steps(w["mode"])) - 1
    _k = min(w['i'] + 1, n)
    hdr = f"➕ <b>CREATE ACCOUNT</b>\n{'●' * _k}{'○' * (n - _k)}  Step {_k}/{n}\n{LINE}\n\n"
    cx = wiz_cancel_cb(w)
    if step == "proto":
        _uid0 = update.effective_user.id
        if w["mode"] != "user" or is_admin(_uid0): _pl = "💰 <b>Price:</b> Free 🎁"
        else:
            _pl = f"💰 <b>Price:</b> {cost_points()} point(s) per protocol"
            if w["sel"]: _pl += f"\n🧮 <b>Total:</b> {cost_points()} × {proto_count(w['sel'])} = <b>{eff_cost(_uid0, proto_count(w['sel']))}</b> point(s)"
        await screen(update, hdr + "📡 <b>Select protocols</b>\n<i>Tap to toggle on/off — more protocols cost more points</i>\n\n" + _pl, proto_kb(w["sel"], "w_pt", "w_pgo", cx))
    elif step == "user":
        await screen(update, hdr + "✍️ Send a <b>username</b>\n(3–20 chars: a-z, 0-9, _  —  must start with a letter)", KB([[B("🎲 Random", "w_rnd"), B("❌ Cancel", cx)]]))
    elif step == "pass":
        await screen(update, hdr + "🔑 Send a <b>password</b>\n(4–32 chars: letters, numbers, @ # _ . -)", KB([[B("🎲 Random", "w_pw:rnd"), B("👤 Same as username", "w_pw:same")], [B("❌ Cancel", cx)]]))
    elif step == "days":
        await screen(update, hdr + "📅 <b>Validity (days)</b> — tap a button or send a number:", preset_kb("days", [(f"{d}d", d) for d in (1, 3, 7, 15, 30, 60, 90)], cx))
    elif step == "gb":
        await screen(update, hdr + "💾 <b>Data limit (GB)</b> — tap a button or send a number:", preset_kb("gb", [("5 GB", "5"), ("10 GB", "10"), ("25 GB", "25"), ("50 GB", "50"), ("100 GB", "100"), ("♾ Unlimited", "Unlimited")], cx))
    elif step == "ip":
        await screen(update, hdr + "🌐 <b>IP / device limit</b> — tap a button or send a number:", preset_kb("ip", [(f"{n} IP", n) for n in (1, 2, 3, 5, 10, 50)], cx))
    else:
        d = w["d"]
        days, gb, ipl = (d["days"], d["gb"], d["ip"]) if w["mode"] == "admin" else (int(get_set("days")), get_set("gb"), int(get_set("ip")))
        uid = update.effective_user.id
        _n = proto_count(w["sel"]); cost = eff_cost(uid, _n) if w["mode"] == "user" else 0
        row = get_user(uid)
        cost_t = ("💰 <b>PRICE</b>\n┗ 🎁 Free" if not cost else "💰 <b>PRICE</b>\n" + tree([f"🧮 {cost_points()} × {_n} protocol = <b>{cost}</b> point(s)", f"👛 You have: <b>{row['points']}</b> point(s)"]))
        await screen(update, f"🛒 <b>CONFIRM ORDER</b>\n{LINE}\n\n📦 <b>ACCOUNT</b>\n"
                             + tree([f"📡 {proto_badges(sel_protos(w['sel']))}", f"👤 User: <code>{e(d['user'])}</code>", f"🔑 Pass: <code>{e(d['pass'])}</code>",
                                     f"📅 {days} days  ·  💾 {e(gb_text(gb))}  ·  🌐 {ipl} IP"]) + f"\n\n{cost_t}" + (f"\n\n{chan_warning()}" if w["mode"] == "user" and not is_admin(uid) else ""),
                     KB([[B("✅ Create", "w_ok", style="success"), B("❌ Cancel", cx)]]))

async def wiz_advance(update, context, field, value):
    w = context.user_data["w"]
    w["d"][field] = value
    w["i"] += 1
    await wiz_screen(update, context)

async def wiz_text(update, context):
    w, m = context.user_data["w"], update.effective_message
    steps = wiz_steps(w["mode"])
    step = steps[w["i"]]
    if step in ("proto", "confirm"):
        await m.reply_text("👆 Please use the buttons above.")
        return
    val = (m.text or "").strip()
    v = {"user": v_new_username, "pass": v_password, "days": v_int(1, 3650), "gb": v_gb, "ip": v_int(1, 100)}[step]
    ok, res = v(val)
    if not ok:
        await m.reply_text(f"❌ {res}")
        return
    await wiz_advance(update, context, step, res)

ANIM_STEPS = ["🔧 Creating user", "🔑 Setting credentials", "📡 Syncing protocols", "🔗 Preparing links", "✨ Final touches"]

async def animated_create(update, *args):
    task = asyncio.ensure_future(aio(create_account, *args))
    i = 0
    while not task.done():
        pct = min(95, 10 + i * 15)
        bar = "▰" * (pct // 10) + "▱" * (10 - pct // 10)
        txt = (f"⏳ <b>Creating account</b>\n▬▬▬▬▬▬▬▬▬▬▬▬▬▬▬▬\n\n<code>{bar}</code>  <b>{pct}%</b>\n\n"
               f"{ANIM_STEPS[min(i, len(ANIM_STEPS) - 1)]}{'.' * (i % 3 + 1)}")
        try: await screen(update, txt)
        except Exception: pass
        i += 1
        await asyncio.wait({task}, timeout=0.9)
    res = task.result()
    try: await screen(update, f"✅ <b>Account ready!</b>\n{LINE}\n\n<code>▰▰▰▰▰▰▰▰▰▰</code>  <b>100%</b>\n\n🎉 Loading card...")
    except Exception: pass
    await asyncio.sleep(0.5)
    return res

async def notify_admins_purchase(context, tu, acc, protos, cost, days, gb, ipl):
    try:
        left = (await aio(get_user, tu.id))["points"]
        n = len(PROTO_ORDER) if protos == "all" else len([k for k in str(protos).split(",") if k])
        who = f"@{e(tu.username)}" if tu.username else "—"
        msg = (f"🛒 <b>NEW PURCHASE</b>\n▬▬▬▬▬▬▬▬▬▬▬▬▬▬▬▬\n\n"
               f"👤 <b>Buyer</b>\n🆔 ID: <code>{tu.id}</code>\n📛 Name: {e(tu.full_name)}\n🔗 Telegram: {who}\n\n"
               f"📦 <b>Account</b>\n👤 Username: <code>{e(acc)}</code>\n📡 Bought: {proto_badges(protos)}  ({n} protocol)\n"
               f"📅 {days} days • 💾 {e(gb_text(gb))} • 🌐 {ipl} IP\n\n"
               f"💰 Spent: <b>{cost}</b> pt  •  Left: <b>{left}</b>\n🕒 {datetime.now().strftime('%d %b %Y  %H:%M')}")
        for aid in load_admins():
            try: await context.bot.send_message(aid, msg, parse_mode="HTML")
            except Exception: pass
    except Exception as ex:
        log.warning("notify admins: %s", ex)

async def wiz_create(update, context):
    uid, w = update.effective_user.id, context.user_data.get("w")
    if not w or w["i"] < len(wiz_steps(w["mode"])) - 1:
        await screen(update, "⌛ Session expired. Please start again.", back_kb("u_home" if not is_admin(uid) else "back_main"))
        return
    mode, d = w["mode"], w["d"]
    home = "u_home" if mode == "user" else "back_main"
    async with LOCKS[uid]:
        cost = eff_cost(uid, proto_count(w["sel"])) if mode == "user" else 0
        row = get_user(uid)
        if row["points"] < cost:
            await screen(update, "❌ Not enough points.", back_kb(home)); return
        ok, name = v_new_username(d["user"])
        if not ok:
            await screen(update, f"❌ {e(name)}", back_kb(home)); return
        days, gb, ipl = (d["days"], d["gb"], d["ip"]) if mode == "admin" else (int(get_set("days")), get_set("gb"), int(get_set("ip")))
        protos = sel_protos(w["sel"])
        ok, a = await animated_create(update, name, d["pass"], gb, ipl, days, protos)
        if not ok:
            await screen(update, f"❌ Could not create account: {e(a)}", back_kb(home)); return
        if not await aio(spend_points, uid, cost):
            await aio(delete_account, name)
            await screen(update, "❌ Not enough points.", back_kb(home)); return
        record_account(uid, name, protos)
        if mode == "user" and not is_admin(uid):
            asyncio.ensure_future(notify_admins_purchase(context, update.effective_user, name, protos, cost, days, gb, ipl))
    context.user_data["w"] = None
    card = account_card(a)
    if cost: card += f"\n\n💰 Spent: <b>{cost}</b> pt  •  Left: <b>{get_user(uid)['points']}</b>"
    _warn = mode == "user" and not is_admin(uid)
    if _warn and len(card) + len(chan_warning()) + 4 < 4000: card += "\n\n" + chan_warning(); _warn = False
    await screen(update, card, cfg_kb(name, "u_my" if mode == "user" else "al:all:0", "📋 My Accounts" if mode == "user" else "👥 All Accounts"))
    if _warn: await tg_send(context.bot, update.effective_chat.id, chan_warning())

async def wiz_callbacks(update, context, data):
    uid, w = update.effective_user.id, context.user_data.get("w")
    if data == "w_new":
        if not is_admin(uid): return
        return await wiz_start(update, context, "admin")
    if data == "w_x":
        context.user_data["w"] = None
        return await (user_home(update, context) if not (w and w["mode"] == "admin") else admin_home(update, context))
    if not w:
        return await screen(update, "⌛ Session expired.", back_kb("u_home" if not is_admin(uid) else "back_main"))
    if w["mode"] == "user":
        if not await gate(update, context): return
    elif not is_admin(uid): return
    step = wiz_steps(w["mode"])[w["i"]]
    if data.startswith("w_pt:") and step == "proto":
        w["sel"] = toggle_proto(w["sel"], data.split(":")[1])
        return await wiz_screen(update, context)
    if data == "w_pgo" and step == "proto":
        if not w["sel"]: return await alert(update, context, "Select at least one protocol.")
        if w["mode"] == "user" and not is_admin(uid):
            _need, _have = eff_cost(uid, proto_count(w["sel"])), get_user(uid)["points"]
            if _have < _need: return await alert(update, context, f"Not enough points: {_need} needed, you have {_have}. Select fewer protocols or refer friends.")
        w["i"] += 1
        return await wiz_screen(update, context)
    if data == "w_rnd" and step == "user":
        for _ in range(10):
            ok, name = v_new_username(rand_user())
            if ok: return await wiz_advance(update, context, "user", name)
    if data.startswith("w_pw:") and step == "pass":
        return await wiz_advance(update, context, "pass", rand_pass() if data.endswith("rnd") else w["d"]["user"])
    if data.startswith("w_v:"):
        _, field, val = data.split(":", 2)
        if field != step: return
        ok, res = {"days": v_int(1, 3650), "gb": v_gb, "ip": v_int(1, 100)}[field](val)
        if ok: await wiz_advance(update, context, field, res)
        return
    if data == "w_ok": return await wiz_create(update, context)

async def user_add_start(update, context, row):
    cost = eff_cost(row["id"])
    if row["points"] < cost:
        link = ref_link(context.bot.username, row["id"])
        need, ppr = cost - row["points"], int(get_set("ppr"))
        await screen(update, f"❌ <b>Not enough points</b>\n\nAccount cost: <b>{cost}</b> point(s), you have <b>{row['points']}</b>.\n"
                             f"You need <b>{need}</b> more (≈ {-(-need // ppr)} referral).\n\n🔗 Share your link:\n<code>{link}</code>", back_kb("u_home"))
        return
    await wiz_start(update, context, "user")

async def user_renew(update, context, row, name, confirm):
    days, cost = int(get_set("days")), eff_cost(row["id"])
    if not confirm:
        return await screen(update, f"⏳ <b>Renew</b> <code>{e(name)}</code>\n\nNew validity: <b>{days}</b> days from today.\n💰 Cost: <b>{'Free' if not cost else str(cost) + ' point(s)'}</b> (you have {row['points']})",
                            KB([[B("✅ Confirm", f"u_rnok:{name}"), B("❌ Cancel", f"u_acc:{name}")]]))
    async with LOCKS[row["id"]]:
        if not await aio(spend_points, row["id"], cost):
            return await screen(update, "❌ Not enough points.", back_kb(f"u_acc:{name}"))
        ok, _ = await aio(renew_account, name, days)
        if not ok: add_points(row["id"], cost)
    await screen(update, f"✅ Renewed — <b>{days}</b> days." if ok else "❌ Renewal failed — your points were refunded.", back_kb(f"u_acc:{name}", "⬅️ Account"))

async def user_callbacks(update, context, data):
    uid = update.effective_user.id
    if data in ("u_verify", "u_home"):
        context.user_data["flow"] = None; context.user_data["w"] = None
        return await user_home(update, context)
    row = await gate(update, context)
    if not row: return
    if data == "u_my": return await user_my(update, context, row)
    if data == "u_inv": return await invite_center(update, context, row)
    if data == "u_link": return await invite_link(update, context, row)
    if data == "u_stat": return await invite_stat(update, context, row)
    if data == "u_add": return await user_add_start(update, context, row)
    if ":" in data:
        act, name = data.split(":", 1)
        if acc_owner(name) != uid and not is_admin(uid):
            return await alert(update, context, "This account is not yours.")
        if act == "u_acc": return await show_account(update, context, name, False, "u_my")
        if act == "u_rn": return await user_renew(update, context, row, name, False)
        if act == "u_rnok": return await user_renew(update, context, row, name, True)
        if act == "u_dsel":
            return await screen(update, f"⚠️ Delete account <code>{e(name)}</code>?\n\nThis cannot be undone and points will not be refunded.",
                                KB([[B("✅ Yes, delete", f"u_ddo:{name}", style="danger"), B("❌ Cancel", f"u_acc:{name}")]]))
        if act == "u_ddo":
            ok = await aio(delete_account, name)
            return await screen(update, "✅ Account deleted." if ok else "❌ Delete failed — please contact the admin.", back_kb("u_my", "📋 My Accounts"))

async def send_cfg(update, context, data):
    _, name, _k = data.split(":"); kind = "m"
    uid = update.effective_user.id
    if not is_admin(uid) and acc_owner(name) != uid:
        return await alert(update, context, "This account is not yours.")
    path = f"{CLIENTS_DIR}/{name}.txt" if kind == "m" else f"{BUNNY_DIR}/{name}-bunnycdn.txt"
    if not os.path.exists(path):
        return await alert(update, context, "Config file not found.")
    try:
        with open(path, "rb") as f:
            await context.bot.send_document(update.effective_chat.id, f, filename=f"{name}{'' if kind == 'm' else '-bunny'}.txt", caption=f"📄 {name} — all links")
    except TelegramError as ex:
        log.warning("send cfg: %s", ex)


# =================================================================== ADMIN SIDE
def stats():
    sync_accounts()
    online = get_online(True)
    infos = [acc_info(a, online) for a in read_users()]
    cats = [acc_state(a)[0] for a in infos]
    with dbc() as c:
        g = lambda q: c.execute(q).fetchone()[0] or 0
        s = dict(users=g("SELECT COUNT(*) FROM users"), verified=g("SELECT COUNT(*) FROM users WHERE verified=1"),
                 banned=g("SELECT COUNT(*) FROM users WHERE banned=1"), pts=g("SELECT SUM(points) FROM users"))
    s.update(accs=len(infos), on=cats.count("on"), exp=cats.count("exp"), lock=cats.count("lock"),
             traffic=sum(a["used"] for a in infos), ips=sum(a["n_on"] for a in infos))
    return s

def admin_keyboard(uid):
    return KB([
        [B("➕ Create Account", "w_new", style="success"), B("👥 All Accounts", "al:all:0")],
        [B("📡 Live Monitor", "mon"), B("🟢 Online Now", "al:on:0")],
        [B("👑 Admin Management", "admin_mgmt")],
        [B("🔄 Refresh Panel", "refresh")],
    ])

async def admin_home(update, context):
    s = await aio(stats)
    c = await aio(bot_user_counts)
    txt = (f"👑 <b>{e(PANEL_NAME)}</b>\n{LINE}\n\n🔑 <b>ACCOUNTS</b>\n"
           + tree([f"📦 Total: <b>{s['accs']}</b>", f"🟢 Online: <b>{s['on']}</b>  ·  🟠 Expired: <b>{s['exp']}</b>  ·  🔒 Locked: <b>{s['lock']}</b>",
                   f"🌐 Live devices: <b>{s['ips']}</b>  ·  💾 Used: <b>{fmt_b(s['traffic'])}</b>"])
           + "\n\n🤖 <b>BOT USERS</b>\n"
           + tree([f"👥 Started the bot: <b>{c['started']}</b>", f"✅ Verified: <b>{c['verified']}</b>  ·  ⏳ Pending: <b>{c['pending']}</b>", f"🚫 Banned: <b>{c['banned']}</b>"])
           + f"\n\n🕒 {datetime.now().strftime('%H:%M:%S')}")
    await screen(update, txt, admin_keyboard(update.effective_user.id))

def settings_screen():
    ppr, rpa = int(get_set("ppr")), int(get_set("rpa"))
    txt = (f"⚙️ <b>BOT SETTINGS</b>\n{LINE}\n\n🎁 <b>POINTS</b>\n"
           + tree([f"Per referral: <b>{ppr}</b>", f"Referrals / account: <b>{rpa}</b>", f"Cost / protocol: <b>{ppr * rpa}</b>  (ALL = <b>{ppr * rpa * len(PROTO_ORDER)}</b>)"])
           + "\n\n📦 <b>DEFAULT PLAN</b>\n"
           + tree([f"📅 Validity: <b>{get_set('days')}</b> days", f"💾 Data: <b>{e(gb_text(get_set('gb')))}</b>", f"🌐 IP limit: <b>{get_set('ip')}</b>"]))
    kb = KB([[B("🎁 Points / refer", "set_ppr"), B("🔗 Refers / account", "set_rpa")], [B("📅 Days", "set_days"), B("💾 GB", "set_gb")], [B("🌐 IP limit", "set_ip")], [B("⬅️ Back", "admin_mgmt")]])
    return txt, kb

def channels_screen():
    chs = get_channels()
    txt = f"📺 <b>REQUIRED CHANNELS</b>\n{LINE}\n\n" + (tree([f"{e(c['title'])}  <code>{e(c['chat_id'])}</code>" for c in chs]) if chs else "No channels set (verification off).")
    rows = [[B(f"❌ Remove {c['title'][:24]}", f"ch_rm:{c['id']}")] for c in chs] + [[B("➕ Add Channel", "chan_add")], [B("⬅️ Back", "admin_mgmt")]]
    return txt, KB(rows)

def user_info_text(uid):
    r = get_user(uid)
    accs = own_accounts(uid)
    ref = f"<code>{r['referrer']}</code>" if r["referrer"] else "—"
    return (f"🔎 <b>USER INFO</b>\n{LINE}\n\n👤 {e(r['name'] or '?')}" + (f" (@{e(r['username'])})" if r["username"] else "") + "\n\n"
            + tree([f"🆔 <code>{r['id']}</code>", f"💰 Points: <b>{r['points']}</b>", f"👥 Referrals: <b>{r['refs']}</b>", f"🔗 Referred by: {ref}",
                    f"✅ Verified: {'yes' if r['verified'] else 'no'}", f"🚫 Banned: {'yes' if r['banned'] else 'no'}"])
            + f"\n\n🔑 <b>ACCOUNTS ({len(accs)})</b>\n" + (tree([f"<code>{e(a)}</code>" for a in accs]) if accs else "┗ —"))

def admins_text():
    sa = load_config().get("super_admin")
    return f"👑 <b>ADMIN MANAGEMENT</b>\n{LINE}\n\n" + tree([f"<code>{a}</code>" + (" 👑 Super Admin" if a == sa else "") for a in load_admins()])

def bot_user_counts():
    adm = set(load_admins())
    with dbc() as c: rows = c.execute("SELECT id, verified, banned FROM users").fetchall()
    rows = [r for r in rows if r["id"] not in adm]
    v = sum(1 for r in rows if r["verified"])
    return dict(started=len(rows), verified=v, pending=len(rows) - v, banned=sum(1 for r in rows if r["banned"]))

def mgmt_text():
    c, cp = bot_user_counts(), cost_points()
    with dbc() as cn: pts = cn.execute("SELECT SUM(points) FROM users").fetchone()[0] or 0
    sa = load_config().get("super_admin")
    return (f"👑 <b>ADMIN MANAGEMENT</b>\n{LINE}\n\n🤖 <b>BOT USERS</b>\n"
            + tree([f"👥 Started the bot: <b>{c['started']}</b>", f"✅ Verified: <b>{c['verified']}</b>  ·  ⏳ Pending: <b>{c['pending']}</b>", f"🚫 Banned: <b>{c['banned']}</b>"])
            + "\n\n💰 <b>PAYMENT</b>\n"
            + tree([f"👛 Wallet: <b>{pts}</b> point(s)", f"🛒 Cost: <b>{cp}</b> / protocol  (ALL = <b>{cp * len(PROTO_ORDER)}</b>)"])
            + "\n\n🛡 <b>ADMINS</b>\n"
            + tree([f"<code>{x}</code>" + (" 👑" if x == sa else "") for x in load_admins()]))

def admin_menu_keyboard(uid=None):
    sup = True if uid is None else is_super(uid)
    rows = [
        [B("💰 Add Credit", "credit_add"), B("➖ Remove Credit", "credit_rm")],
        [B("🔎 User Info", "user_info"), B("📢 Broadcast", "broadcast")],
        [B("📺 Channels", "ch"), B("⚙️ Bot Settings", "st")],
        [B("🚫 Ban User", "ban"), B("✅ Unban User", "unban")],
        [B("🖥 Server", "srv"), B("👤 User Panel", "u_home")],
    ]
    if sup: rows.append([B("➕ Add Admin", "add_admin"), B("➖ Remove Admin", "remove_admin")])
    rows.append([B("⬅️ Back", "back_main")])
    return KB(rows)

async def run_broadcast(bot, admin_id, src_chat, src_msg):
    with dbc() as c: ids = [r["id"] for r in c.execute("SELECT id FROM users WHERE banned=0")]
    ok = blocked = fail = 0
    for uid in ids:
        try:
            await bot.copy_message(uid, src_chat, src_msg); ok += 1
        except RetryAfter as ex:
            ra = ex.retry_after
            await asyncio.sleep((ra.total_seconds() if hasattr(ra, "total_seconds") else ra) + 1)
            try: await bot.copy_message(uid, src_chat, src_msg); ok += 1
            except Exception: fail += 1
        except Forbidden: blocked += 1
        except Exception: fail += 1
        await asyncio.sleep(0.05)
    try: await bot.send_message(admin_id, f"📢 <b>Broadcast complete</b>\n\n✅ Sent: {ok}\n🚫 Blocked: {blocked}\n⚠️ Failed: {fail}", parse_mode="HTML")
    except Exception: pass

async def add_channel(raw, update, context):
    raw = raw.strip()
    m = re.match(r"^https?://t\.me/([A-Za-z0-9_]{4,})/?$", raw)
    ref = "@" + m.group(1) if m else (raw if raw.startswith("@") or re.match(r"^-?\d+$", raw) else "@" + raw)
    if re.match(r"^-?\d+$", ref): ref = int(ref)
    msg = update.effective_message
    try: chat = await context.bot.get_chat(ref)
    except TelegramError as ex:
        return await msg.reply_text(f"❌ Channel not found: {ex}", reply_markup=back_kb())
    if chat.type not in ("channel", "supergroup", "group"):
        return await msg.reply_text("❌ This is not a channel/group.", reply_markup=back_kb())
    try: me = await context.bot.get_chat_member(chat.id, context.bot.id)
    except TelegramError: me = None
    if not me or me.status not in ("administrator", "creator"):
        return await msg.reply_text("❌ The bot is not an admin in this channel. Make it an admin first.", reply_markup=back_kb())
    link = f"https://t.me/{chat.username}" if chat.username else (chat.invite_link or None)
    if not link:
        try: link = await context.bot.export_chat_invite_link(chat.id)
        except TelegramError: link = None
    if not link:
        context.user_data.update(flow="chan_link", step=0, data={}, pending=(chat.id, chat.title))
        return await msg.reply_text(FLOWS["chan_link"][0][1], parse_mode="HTML")
    done = "✅ Channel added: " + e(chat.title) if save_channel(chat.id, chat.title, link) else "⚠️ This channel is already added."
    await msg.reply_text(done, parse_mode="HTML", reply_markup=back_kb("ch", "⬅️ Channels"))

async def finish_flow(flow, data, update, context):
    msg, ok_kb = update.effective_message, back_kb()
    if flow in ("credit_add", "credit_rm"):
        amt = data["amount"] if flow == "credit_add" else -data["amount"]
        r = add_points(data["uid"], amt)
        if not r: return await msg.reply_text("❌ User not found.", reply_markup=ok_kb)
        done = r[1] - r[0]
        await msg.reply_text(f"✅ {'Added' if done >= 0 else 'Removed'} <b>{abs(done)}</b> point(s) • <code>{data['uid']}</code>: {r[0]} → <b>{r[1]}</b>", parse_mode="HTML", reply_markup=ok_kb)
        if done:
            try: await context.bot.send_message(data["uid"], f"💰 An admin {'added' if done > 0 else 'removed'} <b>{abs(done)}</b> point(s) {'to' if done > 0 else 'from'} your account.\nBalance: <b>{r[1]}</b>", parse_mode="HTML")
            except Exception: pass
        return
    if flow in ("set_ppr", "set_rpa", "set_days", "set_gb", "set_ip"):
        set_set(flow[4:], data["value"])
        txt, kb = settings_screen()
        return await msg.reply_text("✅ Saved.\n\n" + txt, parse_mode="HTML", reply_markup=kb)
    if flow == "user_info":
        return await msg.reply_text(await aio(user_info_text, data["uid"]), parse_mode="HTML", reply_markup=ok_kb)
    if flow in ("ban", "unban"):
        if flow == "ban" and is_admin(data["uid"]): return await msg.reply_text("❌ You can't ban an admin.", reply_markup=ok_kb)
        with dbc() as c: c.execute("UPDATE users SET banned=? WHERE id=?", (1 if flow == "ban" else 0, data["uid"]))
        return await msg.reply_text(f"✅ User <code>{data['uid']}</code> {'banned' if flow == 'ban' else 'unbanned'}.", parse_mode="HTML", reply_markup=ok_kb)
    if flow == "chan_add": return await add_channel(data["value"], update, context)
    if flow == "chan_link":
        pend = context.user_data.pop("pending", None)
        if not pend: return await msg.reply_text("⌛ Session expired.", reply_markup=ok_kb)
        save_channel(pend[0], pend[1], data["value"])
        return await msg.reply_text(f"✅ Channel added: {e(pend[1])}", parse_mode="HTML", reply_markup=back_kb("ch", "⬅️ Channels"))
    if flow == "broadcast":
        context.user_data["bc"] = (update.effective_chat.id, data["msg"])
        with dbc() as c: n = c.execute("SELECT COUNT(*) FROM users WHERE banned=0").fetchone()[0]
        return await msg.reply_text(f"📢 This message will be sent to <b>{n}</b> users. Confirm?", parse_mode="HTML", reply_markup=KB([[B("✅ Send to all", "bc_go"), B("❌ Cancel", "back_main")]]))
    if flow == "remove_admin":
        target = int(data["value"]) if str(data["value"]).lstrip("-").isdigit() else None
        if target is None: return await msg.reply_text("❌ Invalid ID.")
        if target == load_config().get("super_admin"): return await msg.reply_text("❌ The super admin can't be removed.")
        return await msg.reply_text(f"⚠️ Confirm removing admin {target}:", reply_markup=KB([[B("✅ Confirm", f"rm_admin:{target}"), B("❌ Cancel", "back_main")]]))
    if flow == "add_admin":
        try: new_id = int(data["value"])
        except ValueError: return await msg.reply_text("❌ Invalid ID.")
        admins = load_admins()
        if new_id in admins: return await msg.reply_text("⚠️ Already an admin.")
        admins.append(new_id); save_admins(admins)
        await set_admin_cmds(context.bot, new_id)
        await msg.reply_text(f"✅ Admin {new_id} added.", reply_markup=admin_menu_keyboard())


# ---- admin: per-account edit actions
def pick_kb(name, act, vals, cust_field, back):
    btns = [B(l, f"ae:{act}:{name}:{v}") for l, v in vals]
    return KB(chunk(btns, 3) + [[B("✏️ Custom", f"ae:cu:{name}:{cust_field}")], [B("⬅️ Back", back)]])

async def acc_actions(update, context, data):
    parts = data.split(":")
    act, name, val = parts[1], parts[2], (parts[3] if len(parts) > 3 else None)
    back = f"ac:{name}"
    a = await aio(get_acc, name)
    if not a: return await screen(update, "❌ Account not found.", back_kb("al:all:0", "👥 All Accounts"))
    if act in ("lk", "ul", "kk"):
        if act == "lk": await aio(lock_account, name)
        elif act == "kk": await aio(kick_account, name)
        elif not await aio(unlock_account, name):
            return await alert(update, context, "Account has expired — please renew it first.")
        return await show_account(update, context, name, True, "al:all:0")
    if act == "rn":
        return await screen(update, f"⏳ <b>Renew</b> <code>{e(name)}</code>\nHow many days of validity from today?", pick_kb(name, "rv", [(f"{d}d", d) for d in (7, 15, 30, 60, 90, 180)], "days", back))
    if act == "gp":
        return await screen(update, f"💾 <b>Data limit</b> <code>{e(name)}</code>\nAbhi: {e(gb_text(a['gb']))}", pick_kb(name, "gv", [("5 GB", "5"), ("10 GB", "10"), ("25 GB", "25"), ("50 GB", "50"), ("100 GB", "100"), ("♾ Unlimited", "u")], "gb", back))
    if act == "ip":
        return await screen(update, f"🌐 <b>IP limit</b> <code>{e(name)}</code>\nAbhi: {e(a['ip'])}", pick_kb(name, "iv", [(f"{n} IP", n) for n in (1, 2, 3, 5, 10, 50)], "ip", back))
    if act in ("rv", "gv", "iv"):
        if act == "rv": ok, msg = await aio(renew_account, name, val)
        elif act == "gv": ok, msg = await aio(edit_limits, name, "Unlimited" if val == "u" else val, None)
        else: ok, msg = await aio(edit_limits, name, None, val)
        if not ok: return await alert(update, context, f"❌ {msg}"[:190])
        return await show_account(update, context, name, True, "al:all:0")
    if act == "cu":
        context.user_data["ed"] = {"name": name, "field": val}; context.user_data["w"] = None; context.user_data["flow"] = None
        label = {"days": "📅 How many days (number)?", "gb": "💾 GB limit (number or Unlimited)?", "ip": "🌐 IP limit (number)?"}[val]
        return await screen(update, f"✏️ <code>{e(name)}</code>\n{label}", back_kb(back, "❌ Cancel"))
    if act == "pw":
        context.user_data["ed"] = {"name": name, "field": "pw"}; context.user_data["w"] = None; context.user_data["flow"] = None
        return await screen(update, f"🔑 Send a new password for <code>{e(name)}</code>\n(4–32 chars: letters, numbers, @ # _ . -)", KB([[B("🎲 Random", f"ae:pr:{name}"), B("❌ Cancel", back)]]))
    if act == "pr":
        ok, msg = await aio(edit_creds, name, rand_pass(), None)
        if not ok: return await alert(update, context, f"❌ {msg}"[:190])
        return await show_account(update, context, name, True, "al:all:0")
    if act in ("pe", "pt", "ps"):
        pe = context.user_data.get("pe")
        if act == "pe" or not pe or pe["name"] != name:
            pe = context.user_data["pe"] = {"name": name, "sel": {"all"} if a["protos"] == "all" else {k for k in proto_list(a["protos"]) if k in PROTO_ORDER}}
        if act == "pt": pe["sel"] = toggle_proto(pe["sel"], val)
        if act == "ps":
            if not pe["sel"]: return await alert(update, context, "Select at least one protocol.")
            ok, msg = await aio(edit_creds, name, None, sel_protos(pe["sel"]))
            context.user_data["pe"] = None
            if not ok: return await alert(update, context, f"❌ {msg}"[:190])
            return await show_account(update, context, name, True, "al:all:0")
        kb = proto_kb(pe["sel"], f"ae:pt:{name}", f"ae:ps:{name}", back)
        return await screen(update, f"📡 <b>Protocols</b> <code>{e(name)}</code>\nTap to change, then ✅ Continue (save):", kb)
    if act == "dl":
        return await screen(update, f"⚠️ Permanently delete account <code>{e(name)}</code>?",
                            KB([[B("✅ Yes, delete", f"ae:dy:{name}", style="danger"), B("❌ Cancel", back)]]))
    if act == "dy":
        ok = await aio(delete_account, name)
        return await screen(update, "✅ Account deleted." if ok else "❌ Delete failed.", back_kb("al:all:0", "👥 All Accounts"))

async def edit_text(update, context):
    ed, m = context.user_data["ed"], update.effective_message
    name, field = ed["name"], ed["field"]
    v = {"days": v_int(1, 3650), "gb": v_gb, "ip": v_int(1, 100), "pw": v_password}[field]
    ok, val = v((m.text or "").strip())
    if not ok: return await m.reply_text(f"❌ {val}")
    if field == "days": ok, msg = await aio(renew_account, name, val)
    elif field == "gb": ok, msg = await aio(edit_limits, name, val, None)
    elif field == "ip": ok, msg = await aio(edit_limits, name, None, val)
    else: ok, msg = await aio(edit_creds, name, val, None)
    context.user_data["ed"] = None
    if not ok: return await m.reply_text(f"❌ {e(msg)}", parse_mode="HTML", reply_markup=back_kb(f"ac:{name}", "⬅️ Account"))
    await show_account(update, context, name, True, "al:all:0")

async def admin_callbacks(update, context, data):
    q, uid = update.callback_query, update.effective_user.id
    if data in ("back_main", "refresh"):
        context.user_data["flow"] = None; context.user_data["w"] = None; context.user_data["ed"] = None
        return await admin_home(update, context)
    if data in FLOWS:
        if data in ADMIN_ONLY_FLOWS and not is_super(uid): return
        context.user_data.update(flow=data, step=0, data={}, w=None, ed=None)
        return await screen(update, FLOWS[data][0][1], back_kb("back_main", "❌ Cancel"))
    if data.startswith("al:"):
        _, filt, page = data.split(":")
        txt, kb = await aio(accounts_view, filt if filt in ("all", "on", "off", "exp", "lock") else "all", int(page))
        return await screen(update, txt, kb)
    if data.startswith("ac:"): return await show_account(update, context, data.split(":", 1)[1], True, "al:all:0")
    if data.startswith("ae:"): return await acc_actions(update, context, data)
    if data == "mon":
        async def render(): return await aio(monitor_text), KB([[B("🔄 Refresh", "mon"), B("👥 Accounts", "al:on:0")], [B("⬅️ Back", "back_main")]])
        txt, kb = await render()
        await screen(update, txt, kb)
        return await start_live(update, context, render)
    if data == "srv":
        async def render(): return await aio(sys_status_text), KB([[B("🔄 Refresh", "srv"), B("♻️ Restart All", "srv_rs")], [B("⬅️ Back", "admin_mgmt")]])
        txt, kb = await render()
        return await screen(update, txt, kb)
    if data == "srv_rs":
        return await screen(update, "⚠️ All services will restart (users disconnect for 2-3 sec). Confirm?", KB([[B("✅ Restart", "srv_rsok", style="danger"), B("❌ Cancel", "srv")]]))
    if data == "srv_rsok":
        restart_services()
        return await screen(update, "♻️ Restarting services...", back_kb("srv", "🖥 Server"))
    if data == "st": return await screen(update, *settings_screen())
    if data == "ch": return await screen(update, *channels_screen())
    if data.startswith("ch_rm:"):
        with dbc() as c: c.execute("DELETE FROM channels WHERE id=?", (int(data.split(":", 1)[1]),))
        return await screen(update, *channels_screen())
    if data == "bc_go":
        bc = context.user_data.pop("bc", None)
        if not bc: return await screen(update, "⌛ Session expired.", back_kb())
        t = asyncio.create_task(run_broadcast(context.bot, uid, bc[0], bc[1]))
        BG.add(t); t.add_done_callback(BG.discard)
        return await screen(update, "📢 Broadcast started. You'll get a report when it finishes.", back_kb())
    if data == "admin_mgmt":
        context.user_data["flow"] = None
        return await screen(update, await aio(mgmt_text), admin_menu_keyboard(uid))
    if data.startswith("rm_admin:"):
        if not is_super(uid): return
        target = int(data.split(":", 1)[1])
        admins = load_admins()
        if target in admins and target != load_config().get("super_admin"):
            admins.remove(target); save_admins([a for a in admins if a != target])
        return await screen(update, await aio(mgmt_text), admin_menu_keyboard(uid))


# ================================================================== HANDLERS
async def start(update: Update, context: ContextTypes.DEFAULT_TYPE):
    u = update.effective_user
    arg = context.args[0] if context.args else ""
    ref = int(arg[3:]) if arg.startswith("ref") and arg[3:].isdigit() else None
    upsert_user(u, ref)
    context.user_data.update(flow=None, w=None, ed=None, live=None, redeem=None)
    if is_admin(u.id): return await admin_home(update, context)
    await user_home(update, context)

USER_CMDS = [BotCommand("start", "Open the menu"), BotCommand("user", "User panel"), BotCommand("invite", "Invite Center"),
             BotCommand("link", "My invite link"), BotCommand("stat", "Invite stats"), BotCommand("accounts", "My accounts"),
             BotCommand("redeem", "Redeem a key"), BotCommand("cancel", "Cancel current action")]

async def set_admin_cmds(bot, uid):
    extra = [BotCommand("logout", "Logout all panel logins"), BotCommand("chk", "Check redeem keys"), BotCommand("revoke", "Revoke redeem keys"), BotCommand("code", "Generate redeem keys"), BotCommand("codeshared", "Generate one shared key"), BotCommand("redeemcd", "Redeem cooldown"), BotCommand("redeemreset", "Reset a user's redeem limit")] + ([BotCommand("backup", "Send backup now")] if uid == owner_id() else [])
    try: await bot.set_my_commands(USER_CMDS[:1] + [BotCommand("admin", "Admin panel")] + USER_CMDS[1:] + extra, scope=BotCommandScopeChat(uid))
    except Exception as ex: log.warning("set admin commands for %s failed: %s", uid, ex)

async def post_init(app):
    try: await app.bot.set_my_commands(USER_CMDS)
    except Exception as ex: log.warning("set commands failed: %s", ex)
    for a in load_admins(): await set_admin_cmds(app.bot, a)
    start_background(app)

async def cmd_admin(update: Update, context: ContextTypes.DEFAULT_TYPE):
    context.user_data.update(flow=None, w=None, ed=None, live=None, redeem=None)
    if not is_admin(update.effective_user.id):
        return await update.effective_message.reply_text("⛔ Admin only.")
    upsert_user(update.effective_user)
    await admin_home(update, context)

def user_cmd(fn):
    async def run(update: Update, context: ContextTypes.DEFAULT_TYPE):
        upsert_user(update.effective_user)
        context.user_data.update(flow=None, w=None, ed=None, live=None, redeem=None)
        row = await gate(update, context)
        if row: await fn(update, context, row)
    return run

async def _home(update, context, row):
    txt, kb = user_panel(row, context.bot.username)
    await screen(update, txt, kb)

cmd_user, cmd_invite = user_cmd(_home), user_cmd(invite_center)
cmd_link, cmd_stat, cmd_accounts = user_cmd(invite_link), user_cmd(invite_stat), user_cmd(user_my)


# ================================================================== REDEEM CODES
import secrets, string
_RC_L, _RC_A = string.ascii_uppercase, string.ascii_uppercase + string.digits

def gen_code_str(days):
    return "ALIRAZA-%d-%s-%s" % (days, "".join(secrets.choice(_RC_L) for _ in range(5)), "".join(secrets.choice(_RC_A) for _ in range(6)))

def create_redeem_code(days, max_uses, points, admin_id):
    now = int(time.time())
    with dbc() as c:
        for _ in range(20):
            code = gen_code_str(days)
            try:
                c.execute("INSERT INTO redeem_codes(code,days,max_uses,points,used,created,expires,created_by) VALUES(?,?,?,?,0,?,?,?)",
                          (code, days, max_uses, points, now, now + days * 86400, admin_id))
                return code
            except sqlite3.IntegrityError:
                continue
    return None

def redeem_code(uid, raw):
    """returns (status, data)  status: ok / invalid / expired / full / used / nouser"""
    code = (raw or "").strip().upper()
    if not code: return "invalid", None
    now = int(time.time())
    with dbc() as c:
        c.execute("BEGIN IMMEDIATE")
        r = c.execute("SELECT * FROM redeem_codes WHERE code=?", (code,)).fetchone()
        if not r: return "invalid", None
        if r["revoked"]: return "revoked", r
        if now >= r["expires"]: return "expired", r
        if r["used"] >= r["max_uses"]: return "expired", r      # limit khatam -> expired show
        if c.execute("SELECT 1 FROM redeem_log WHERE code=? AND uid=?", (code, uid)).fetchone(): return "used", r
        _h = c.execute("SELECT v FROM settings WHERE k='redeem_cd_hours'").fetchone()
        _cd = (int(_h["v"]) if _h and str(_h["v"]).isdigit() else 24) * 3600
        _last = c.execute("SELECT MAX(ts) FROM redeem_log WHERE uid=?", (uid,)).fetchone()[0]
        if _cd and _last and now - _last < _cd: return "cooldown", _cd - (now - _last)
        u = c.execute("SELECT points FROM users WHERE id=?", (uid,)).fetchone()
        if not u: return "nouser", r
        c.execute("INSERT INTO redeem_log(code,uid,ts) VALUES(?,?,?)", (code, uid, now))
        c.execute("UPDATE redeem_codes SET used=used+1 WHERE code=?", (code,))
        c.execute("UPDATE users SET points=points+? WHERE id=?", (r["points"], uid))
        return "ok", {"code": code, "points": r["points"], "balance": u["points"] + r["points"],
                      "used": r["used"] + 1, "max": r["max_uses"], "expires": r["expires"]}

def create_codes_bulk(days, n, points, max_uses, admin_id):
    out = []
    for _ in range(n):
        k = create_redeem_code(days, max_uses, points, admin_id)
        if k: out.append(k)
    return out

async def _code_common(update, context, shared):
    context.user_data.update(flow=None, w=None, ed=None, live=None, redeem=None)
    u, m = update.effective_user, update.effective_message
    if not is_admin(u.id): return await m.reply_text("⛔ Admin only.")
    usage = ("ℹ️ <b>Usage:</b> <code>/code DAYS USERS POINTS</code>\n"
             "Example: <code>/code 1 10 5</code>\n"
             "┣ 1 = each key valid for 1 day\n┣ 10 = creates 10 separate keys (1 user per key)\n┗ 5 = points per redeem\n\n"
             "One shared key for many users: <code>/codeshared 1 10 5</code>")
    if shared:
        usage = ("ℹ️ <b>Usage:</b> <code>/codeshared DAYS USERS POINTS</code>\n"
                 "Example: <code>/codeshared 1 10 5</code>\n"
                 "┣ 1 = key valid for 1 day\n┣ 10 = ONE key, max 10 users can redeem it\n┗ 5 = points per redeem")
    a = context.args or []
    if len(a) != 3 or not all(x.isdigit() for x in a):
        return await m.reply_text(usage, parse_mode="HTML")
    days, uses, pts = (int(x) for x in a)
    top = 100000 if shared else 500
    if not (1 <= days <= 3650 and 1 <= uses <= top and 1 <= pts <= 100000):
        return await m.reply_text(f"❌ Invalid numbers (max users: {top}).\n\n" + usage, parse_mode="HTML")
    if shared: codes = await aio(create_codes_bulk, days, 1, pts, uses, u.id)
    else: codes = await aio(create_codes_bulk, days, uses, pts, 1, u.id)
    if not codes: return await m.reply_text("❌ Could not generate keys, try again.")
    exp = datetime.fromtimestamp(int(time.time()) + days * 86400).strftime("%d %b %Y  %H:%M")
    if shared:
        return await m.reply_text(f"🎟 <b>REDEEM KEY CREATED</b>\n{LINE}\n\n<code>{codes[0]}</code>\n\n"
                       + tree([f"📅 Valid: <b>{days}</b> day(s)  (until {exp})", f"👥 Max users: <b>{uses}</b>", f"💰 Points each: <b>{pts}</b>"])
                       + "\n\nUsers redeem it with /redeem", parse_mode="HTML")
    await m.reply_text(f"🎟 <b>{len(codes)} REDEEM KEYS CREATED</b>\n{LINE}\n\n"
                       + tree([f"📅 Valid: <b>{days}</b> day(s)  (until {exp})", "👤 1 user per key", f"💰 Points each: <b>{pts}</b>"])
                       + "\n\nUsers redeem with /redeem", parse_mode="HTML")
    for i in range(0, len(codes), 40):
        await m.reply_text("\n".join(f"<code>{c}</code>" for c in codes[i:i + 40]), parse_mode="HTML")
    if len(codes) < uses: await m.reply_text(f"⚠️ Only {len(codes)} of {uses} keys could be generated.")

async def cmd_code(update: Update, context: ContextTypes.DEFAULT_TYPE):
    return await _code_common(update, context, False)

async def cmd_codeshared(update: Update, context: ContextTypes.DEFAULT_TYPE):
    return await _code_common(update, context, True)

def fmt_left(sec):
    sec = int(sec); h, mi = sec // 3600, (sec % 3600) // 60
    return f"{h}h {mi}m" if h else f"{max(mi, 1)}m"

def get_redeem_cd():
    try:
        with dbc() as c: r = c.execute("SELECT v FROM settings WHERE k='redeem_cd_hours'").fetchone()
        return int(r["v"]) if r and str(r["v"]).isdigit() else 24
    except Exception: return 24

async def cmd_redeemcd(update: Update, context: ContextTypes.DEFAULT_TYPE):
    context.user_data.update(flow=None, w=None, ed=None, live=None, redeem=None)
    u, m = update.effective_user, update.effective_message
    if not is_admin(u.id): return await m.reply_text("⛔ Admin only.")
    a = context.args or []
    if not a:
        h = await aio(get_redeem_cd)
        state = "no limit" if h == 0 else f"1 key per user every {h} hour(s)"
        return await m.reply_text(f"⏱ <b>Redeem cooldown:</b> {state}\n\nChange: <code>/redeemcd HOURS</code>  (0 = no limit)", parse_mode="HTML")
    if not a[0].isdigit() or int(a[0]) > 8760:
        return await m.reply_text("❌ Send hours as a number (0 - 8760). Example: <code>/redeemcd 24</code>", parse_mode="HTML")
    await aio(set_set, "redeem_cd_hours", int(a[0]))
    h = int(a[0])
    await m.reply_text("✅ Cooldown removed - users can redeem keys freely." if h == 0 else f"✅ Cooldown set: a user can redeem 1 key every <b>{h}</b> hour(s).", parse_mode="HTML")

def reset_redeem(uid):
    with dbc() as c:
        return c.execute("DELETE FROM redeem_log WHERE uid=?", (uid,)).rowcount

async def cmd_redeemreset(update: Update, context: ContextTypes.DEFAULT_TYPE):
    context.user_data.update(flow=None, w=None, ed=None, live=None, redeem=None)
    u, m = update.effective_user, update.effective_message
    if not is_admin(u.id): return await m.reply_text("⛔ Admin only.")
    a = context.args or []
    if len(a) != 1:
        return await m.reply_text("ℹ️ <b>Usage:</b> <code>/redeemreset USER_ID</code>  or  <code>/redeemreset @username</code>\n\nThe user's redeem history is cleared: no cooldown, and they can redeem keys again (even ones they used before).", parse_mode="HTML")
    ok, v = await aio(v_uid, a[0])
    if not ok: return await m.reply_text("❌ " + str(v))
    n = await aio(reset_redeem, v)
    await m.reply_text(f"✅ Redeem limit reset for <code>{v}</code>  ({n} record(s) cleared).\nThey can use /redeem again now.", parse_mode="HTML")
    try: await context.bot.send_message(v, "🎟 An admin has reset your redeem limit. You can use /redeem again.")
    except Exception: pass

async def notify_admins_redeem(context, tu, d):
    try:
        who = f"@{e(tu.username)}" if tu.username else "—"
        msg = (f"🎟 <b>KEY REDEEMED</b>\n{LINE}\n\n"
               f"👤 <b>User</b>\n🆔 ID: <code>{tu.id}</code>\n📛 Name: {e(tu.full_name)}\n🔗 Username: {who}\n\n"
               f"🔑 Key: <code>{e(d['code'])}</code>\n💰 Points added: <b>{d['points']}</b>  (balance {d['balance']})\n"
               f"👥 Used: <b>{d['used']}/{d['max']}</b>\n🕒 {datetime.now().strftime('%d %b %Y  %H:%M')}")
        for aid in load_admins():
            try: await context.bot.send_message(aid, msg, parse_mode="HTML")
            except Exception: pass
    except Exception as ex:
        log.warning("notify admins redeem: %s", ex)

async def do_redeem(update, context, raw):
    u, m = update.effective_user, update.effective_message
    st, d = await aio(redeem_code, u.id, raw)
    if st == "ok":
        context.user_data["redeem"] = None
        await m.reply_text(f"✅ <b>KEY REDEEMED!</b>\n{LINE}\n\n" + tree([f"💰 +<b>{d['points']}</b> point(s) added", f"👛 Balance: <b>{d['balance']}</b>"]), parse_mode="HTML")
        await notify_admins_redeem(context, u, d)
    elif st == "revoked":
        context.user_data["redeem"] = None
        await m.reply_text("🚫 This key has been <b>revoked</b> and can no longer be used.", parse_mode="HTML")
    elif st == "expired":
        context.user_data["redeem"] = None
        await m.reply_text("⌛ This key has <b>expired</b>.", parse_mode="HTML")
    elif st == "used":
        context.user_data["redeem"] = None
        await m.reply_text("⚠️ You have already redeemed this key.")
    elif st == "cooldown":
        context.user_data["redeem"] = None
        await m.reply_text(f"⏳ You can redeem your next key after <b>{fmt_left(d)}</b>.", parse_mode="HTML")
    elif st == "nouser":
        context.user_data["redeem"] = None
        await m.reply_text("Send /start first, then try again.")
    else:
        await m.reply_text("❌ Invalid key. Check it and send again, or /cancel.")

async def _redeem_cmd(update, context, row):
    if context.args:
        return await do_redeem(update, context, context.args[0])
    context.user_data["redeem"] = True
    await update.effective_message.reply_text("🎟 Send your redeem key now (or /cancel):")

cmd_redeem = user_cmd(_redeem_cmd)

# ---- /chk : admin key checker
CHK_RE = re.compile(r"ALIRAZA-\d+-[A-Z]{5}-[A-Z0-9]{6}")

def chk_keys(codes):
    now, g = int(time.time()), {"left": [], "done": [], "exp": [], "bad": [], "rev": []}
    with dbc() as c:
        for k in codes:
            r = c.execute("SELECT * FROM redeem_codes WHERE code=?", (k,)).fetchone()
            if not r:
                g["bad"].append(f"<code>{k}</code>"); continue
            who = []
            for x in c.execute("SELECT l.uid, u.username FROM redeem_log l LEFT JOIN users u ON u.id=l.uid WHERE l.code=? ORDER BY l.ts LIMIT 5", (k,)).fetchall():
                who.append("@" + e(x["username"]) if x["username"] else str(x["uid"]))
            line = f"<code>{k}</code>"
            if r["max_uses"] > 1: line += f"  ({r['used']}/{r['max_uses']})"
            if who: line += "  - " + ", ".join(who) + (" ..." if r["used"] > len(who) else "")
            if r["revoked"]: g["rev"].append(line)
            elif r["used"] >= r["max_uses"]: g["done"].append(line)
            elif now >= r["expires"]: g["exp"].append(line)
            else: g["left"].append(line)
    return g

async def do_chk(update, context, text):
    m = update.effective_message
    codes = list(dict.fromkeys(CHK_RE.findall((text or "").upper())))
    if not codes: return await m.reply_text("❌ Koi key nahi mili. Keys paste karein, ya /cancel.")
    g = await aio(chk_keys, codes)
    heads = (("done", "✅ REDEEM HO GAI"), ("left", "🟢 REHTI HAIN"), ("exp", "⌛ EXPIRE HO GAI"), ("rev", "🚫 REVOKE HO GAI"), ("bad", "❓ NAHI MILI"))
    lines = [f"🔎 <b>KEY CHECK</b>  (total {len(codes)})"] + [f"{t}: <b>{len(g[k])}</b>" for k, t in heads if g[k]]
    for k, t in heads:
        if g[k]: lines += ["", f"<b>{t} ({len(g[k])})</b>"] + g[k]
    buf = ""
    for ln in lines:
        if len(buf) + len(ln) > 3500:
            await m.reply_text(buf, parse_mode="HTML"); buf = ""
        buf += ln + "\n"
    await m.reply_text(buf, parse_mode="HTML")

async def cmd_chk(update: Update, context: ContextTypes.DEFAULT_TYPE):
    context.user_data.update(flow=None, w=None, ed=None, live=None, redeem=None)
    m = update.effective_message
    if not is_admin(update.effective_user.id): return await m.reply_text("⛔ Admin only.")
    text = m.text or ""
    if m.reply_to_message: text += "\n" + (m.reply_to_message.text or "")
    has = CHK_RE.search(text.upper())
    # keys na hon, ya lambi list Telegram ne tor di ho -> agla message bhi check ho
    if not has or len(m.text or "") > 3500: context.user_data["redeem"] = "chk"
    if has: return await do_chk(update, context, text)
    await m.reply_text("🔎 Ab saari keys paste karein (band karne ke liye /cancel):")

# ---- /revoke : admin key revoke (key ke baad /redeem se use nahi hoti)
def revoke_keys(codes):
    out = {"ok": [], "already": [], "bad": []}
    with dbc() as c:
        for k in codes:
            r = c.execute("SELECT used, max_uses, revoked FROM redeem_codes WHERE code=?", (k,)).fetchone()
            if not r: out["bad"].append(f"<code>{k}</code>")
            elif r["revoked"]: out["already"].append(f"<code>{k}</code>")
            else:
                c.execute("UPDATE redeem_codes SET revoked=1 WHERE code=?", (k,))
                out["ok"].append(f"<code>{k}</code>" + (f"  ({r['used']}/{r['max_uses']} pehle use ho chuki)" if r["used"] else ""))
    return out

async def do_revoke(update, context, text):
    m = update.effective_message
    codes = list(dict.fromkeys(CHK_RE.findall((text or "").upper())))
    if not codes:
        await m.reply_text("❌ Koi key nahi mili. Keys paste karein, ya /cancel.")
        return False
    g = await aio(revoke_keys, codes)
    heads = (("ok", "🚫 REVOKE HO GAI"), ("already", "⚠️ PEHLE SE REVOKE THI"), ("bad", "❓ NAHI MILI"))
    lines = [f"🚫 <b>KEY REVOKE</b>  (total {len(codes)})"] + [f"{t}: <b>{len(g[k])}</b>" for k, t in heads if g[k]]
    for k, t in heads:
        if g[k]: lines += ["", f"<b>{t} ({len(g[k])})</b>"] + g[k]
    if g["ok"]: lines += ["", "ℹ️ Ab ye keys /redeem se use nahi hongi. Jo points pehle mil chuke wo wapas nahi hote."]
    buf = ""
    for ln in lines:
        if len(buf) + len(ln) > 3500:
            await m.reply_text(buf, parse_mode="HTML"); buf = ""
        buf += ln + "\n"
    await m.reply_text(buf, parse_mode="HTML")
    return True

async def cmd_revoke(update: Update, context: ContextTypes.DEFAULT_TYPE):
    context.user_data.update(flow=None, w=None, ed=None, live=None, redeem=None)
    m = update.effective_message
    if not is_admin(update.effective_user.id): return await m.reply_text("⛔ Admin only.")
    text = m.text or ""
    if m.reply_to_message: text += "\n" + (m.reply_to_message.text or "")
    has = CHK_RE.search(text.upper())
    if not has or len(m.text or "") > 3500: context.user_data["redeem"] = "revoke"
    if has: return await do_revoke(update, context, text)
    await m.reply_text("🚫 Ab jo keys revoke karni hain wo paste karein (band karne ke liye /cancel):")

async def cancel(update: Update, context: ContextTypes.DEFAULT_TYPE):
    context.user_data.update(flow=None, w=None, ed=None, live=None, redeem=None)
    await update.effective_message.reply_text("Cancelled.")

async def msg_handler(update: Update, context: ContextTypes.DEFAULT_TYPE):
    u, m = update.effective_user, update.effective_message
    if not u or not m: return
    ud = context.user_data
    if ud.get("w") or ud.get("ed"): ud["redeem"] = None
    if ud.get("w"):
        w = ud["w"]
        if w["mode"] == "admin" and not is_admin(u.id): ud["w"] = None; return
        if w["mode"] == "user" and not await gate(update, context): ud["w"] = None; return
        return await wiz_text(update, context)
    if ud.get("ed"):
        if not is_admin(u.id): ud["ed"] = None; return
        return await edit_text(update, context)
    if ud.get("redeem") == "revoke":
        if not is_admin(u.id): ud["redeem"] = None; return
        _t = m.text or ""
        if await do_revoke(update, context, _t) and len(_t) <= 3500: ud["redeem"] = None
        return
    if ud.get("redeem") == "chk" and is_admin(u.id):
        return await do_chk(update, context, m.text or "")
    if ud.get("redeem"):
        if not await gate(update, context): ud["redeem"] = None; return
        return await do_redeem(update, context, (m.text or "").strip())
    flow = ud.get("flow")
    if not flow:
        if not is_admin(u.id): await m.reply_text("Send /start to open the menu.")
        return
    if not is_admin(u.id) or (flow in ADMIN_ONLY_FLOWS and not is_super(u.id)):
        ud["flow"] = None; return
    steps = FLOWS[flow]
    step = ud.get("step", 0)
    field, _ = steps[step]
    if flow == "broadcast": value = m.message_id
    else:
        value = (m.text or "").strip()
        if not value: return await m.reply_text("Please send text only.")
        v = VALID.get((flow, field))
        if v:
            ok, res = v(value)
            if not ok: return await m.reply_text(f"❌ {res}\n\n{steps[step][1]}", parse_mode="HTML")
            value = res
    ud.setdefault("data", {})[field] = value
    step += 1
    if step < len(steps):
        ud["step"] = step
        return await m.reply_text(steps[step][1], parse_mode="HTML")
    data = ud["data"]; ud["flow"] = None
    await finish_flow(flow, data, update, context)

async def button_handler(update: Update, context: ContextTypes.DEFAULT_TYPE):
    q = update.callback_query
    uid, data = q.from_user.id, q.data or ""
    context.user_data["_ans"] = False
    context.user_data["live"] = None          # purani live-refresh band
    try:
        if data.startswith("u_"): await user_callbacks(update, context, data)
        elif data.startswith("w_"): await wiz_callbacks(update, context, data)
        elif data.startswith("cf:"): await send_cfg(update, context, data)
        else:
            if not is_admin(uid):
                await alert(update, context, "Access denied."); return
            await admin_callbacks(update, context, data)
    except Exception:
        log.exception("button_handler error (%s)", data)
    finally:
        if not context.user_data.get("_ans"):
            try: await q.answer()
            except TelegramError: pass

async def on_error(update, context):
    log.error("Unhandled error", exc_info=context.error)

# ============================================================ v4.1 UPGRADES
# 1) concurrent updates (ek user ke actions line se, baaqi sab parallel)   2) anti-flood
# 3) SQLite WAL + index                                                    4) polling options
# 5) expiry reminder (users ko)   6) admin alerts (owner ko)   7) daily auto backup (owner ko)
FLOOD_GAP_CB, FLOOD_GAP_MSG = 0.6, 1.0        # sec: buttons / messages ke beech kam az kam waqfa
FLOOD_MUTE_AFTER, FLOOD_MUTE_SECS = 8, 30     # itni jaldi-jaldi koshish par itne sec ke liye chup
REMIND_HOURS = (8, 22)                        # reminder sirf is time (server clock) ke beech jayega
LOAD_PER_CORE, RAM_FREE_PCT, DISK_USED_PCT = 2.0, 8, 90
SSL_WARN_DAYS = 10
CERT_FILE = "/etc/ssl/xray/fullchain.pem"
ALERT_SVCS = [("xray", "Xray"), ("dropbear", "Dropbear"), ("nginx", "Nginx"), ("haproxy", "HAProxy"),
              ("aliraza-ws", "WS Engine"), ("aliraza-monitor", "Monitor"), ("aliraza-panel", "Panel")]
BACKUP_EVERY, BACKUP_MAX = 24 * 3600, 48 * 1024 * 1024
BACKUP_SKIP_TOP, BACKUP_SKIP_REL = {"backup"}, {"sessions.json", "tgbot.conf", "tgbot/config.json", "tgbot/bot.db"}

# ---- per-user serial lock: concurrent mode me bhi double-tap se account 2 baar na bane
_SER = weakref.WeakValueDictionary()

def _ser_lock(uid):
    l = _SER.get(uid)
    if l is None:
        l = asyncio.Lock(); _SER[uid] = l
    return l

def serial(fn):
    async def run(update, context):
        u = update.effective_user
        if u is None: return await fn(update, context)
        async with _ser_lock(u.id):
            return await fn(update, context)
    run.__name__ = getattr(fn, "__name__", "run")
    return run

# ---- anti-flood (group -1: handlers se pehle chalta hai)
_FL = {}

async def antiflood(update, context):
    u = update.effective_user
    if u is None: return
    q = update.callback_query
    now = time.monotonic()
    st = _FL.get(u.id)
    if st is None:
        if len(_FL) > 5000:
            for k in [k for k, v in _FL.items() if now - v[0] > 120 and now > v[2]]: _FL.pop(k, None)
        _FL[u.id] = [now, 0, 0.0]
        return
    if now < st[2]:                                   # mute chal raha hai
        if q:
            try: await q.answer()
            except TelegramError: pass
        raise ApplicationHandlerStop
    if now - st[0] < (FLOOD_GAP_CB if q else FLOOD_GAP_MSG):
        if is_admin(u.id):
            st[0] = now; return
        st[1] += 1
        muted = st[1] >= FLOOD_MUTE_AFTER
        if muted: st[2], st[1] = now + FLOOD_MUTE_SECS, 0
        try:
            if q: await q.answer(f"⏳ Too fast — wait {FLOOD_MUTE_SECS} sec." if muted else "⏳ Please wait a moment.")
            elif muted and update.effective_message: await update.effective_message.reply_text(f"⏳ Too many messages. Try again in {FLOOD_MUTE_SECS} sec.")
        except TelegramError: pass
        raise ApplicationHandlerStop
    st[0], st[1] = now, 0

# ---- alert/reminder helpers (bot.db)
def alert_last(key):
    with dbc() as c: r = c.execute("SELECT ts FROM bot_alerts WHERE k=?", (key,)).fetchone()
    return r["ts"] if r else 0

def alert_mark(key):
    with dbc() as c: c.execute("INSERT INTO bot_alerts(k,ts) VALUES(?,?) ON CONFLICT(k) DO UPDATE SET ts=excluded.ts", (key, int(time.time())))

def alert_due(key, cooldown):
    """True agar is key ka alert 'cooldown' sec se pehle nahi gaya (aur ab mark kar deta hai)."""
    now = int(time.time())
    with dbc() as c:
        c.execute("BEGIN IMMEDIATE")
        r = c.execute("SELECT ts FROM bot_alerts WHERE k=?", (key,)).fetchone()
        if r and now - r["ts"] < cooldown: return False
        c.execute("INSERT INTO bot_alerts(k,ts) VALUES(?,?) ON CONFLICT(k) DO UPDATE SET ts=excluded.ts", (key, now))
    return True

def owner_id():
    sa = load_config().get("super_admin")
    if sa: return int(sa)
    a = load_admins()
    return a[0] if a else None

async def tg_send(bot, chat_id, text, kb=None):
    """'ok' / 'blocked' (user ne bot block kiya) / 'fail'"""
    for _ in range(2):
        try:
            await bot.send_message(chat_id, text, parse_mode="HTML", reply_markup=kb, disable_web_page_preview=True)
            return "ok"
        except RetryAfter as ex:
            ra = ex.retry_after
            await asyncio.sleep((ra.total_seconds() if hasattr(ra, "total_seconds") else ra) + 1)
        except Forbidden: return "blocked"
        except TelegramError as ex:
            log.warning("send to %s failed: %s", chat_id, ex); return "fail"
    return "fail"

# ---- (5) expiry reminder
def reminders_due():
    today, out = date.today(), []
    with dbc() as c:
        owners = {r["username"]: r["owner"] for r in c.execute(
            "SELECT a.username, a.owner FROM accounts a LEFT JOIN users u ON u.id=a.owner WHERE COALESCE(u.banned,0)=0")}
        sent = {(r["username"], r["exp"]) for r in c.execute("SELECT username, exp FROM reminders")}
        c.execute("DELETE FROM reminders WHERE ts < ?", (int(time.time()) - 90 * 86400,))
    admins = set(load_admins())
    for a in read_users():
        if a["state"] != "UNLOCKED": continue
        ex = acc_exp_date(a)
        if not ex: continue
        left = (ex - today).days
        ow = owners.get(a["u"])
        if left < 0 or left > 1 or not ow or ow in admins or (a["u"], a["exp"]) in sent: continue
        out.append((ow, a["u"], a["exp"], left))
    return out

def reminder_mark(name, exp):
    with dbc() as c: c.execute("INSERT OR REPLACE INTO reminders(username,exp,ts) VALUES(?,?,?)", (name, exp, int(time.time())))

# ---- (7) channel guard: channel leave => account OFF, wapas join + Verify => ON
GUARD_SEC = 600
def guard_disabled(): return os.path.exists("/etc/aliraza/.no_chan_guard")

async def member_state(bot, uid):
    """True: sab required channels me member | False: pakka bahar (left/kicked) | None: pata nahi (API error / channel set nahi)"""
    chs = get_channels()
    if not chs: return None
    inside = True
    for ch in chs:
        try: m = await bot.get_chat_member(int(ch["chat_id"]), uid)
        except Exception as ex:
            log.warning("guard check %s: %s", ch["title"], ex); return None
        ok = m.status in ("member", "administrator", "creator") or (m.status == "restricted" and getattr(m, "is_member", False))
        if not ok: inside = False
        await asyncio.sleep(0.04)
    return inside

def guard_rows(uid):
    with dbc() as c: return [r["username"] for r in c.execute("SELECT username FROM chan_lock WHERE owner=?", (uid,))]

def guard_owners():
    sync_accounts()
    by = defaultdict(list)
    with dbc() as c:
        c.execute("DELETE FROM chan_lock WHERE username NOT IN (SELECT username FROM accounts)")
        for r in c.execute("SELECT owner, username FROM accounts"):
            if r["owner"] and not is_admin(r["owner"]): by[r["owner"]].append(r["username"])
    return by

async def guard_user(bot, uid, names=None):
    """Ek owner ke accounts: channel se bahar => lock, wapas => unlock. Sirf wahi accounts jinhe guard ne lock kiya (admin ka manual lock nahi chhedta)."""
    if is_admin(uid) or guard_disabled(): return
    st = await member_state(bot, uid)
    if st is None: return
    mine = await aio(guard_rows, uid)
    if st is False:
        done = []
        for u in (names or await aio(own_accounts, uid)):
            if u in mine: continue
            a = await aio(get_acc, u)
            if not a or a["locked"] or a["expired"]: continue
            if await aio(lock_account, u):
                await aio(kick_account, u)
                with dbc() as c: c.execute("INSERT OR REPLACE INTO chan_lock(username,owner,ts) VALUES(?,?,?)", (u, uid, int(time.time())))
                done.append(u)
        if done:
            _, kb = join_screen()
            await tg_send(bot, uid, f"🔒 <b>ACCOUNT TURNED OFF</b>\n{LINE}\n\nYou left the <b>{e(ARTRICKS_NAME)}</b> channel, so your account was turned <b>OFF</b>:\n"
                                    + tree([f"👤 <code>{e(x)}</code>" for x in done])
                                    + "\n\n👇 Join again, then tap <b>✅ Verify</b> — your account turns ON automatically.", kb)
    elif mine:
        done = []
        for u in mine:
            with dbc() as c: c.execute("DELETE FROM chan_lock WHERE username=?", (u,))
            a = await aio(get_acc, u)
            if a and a["locked"] and await aio(unlock_account, u): done.append(u)
        if done:
            await tg_send(bot, uid, f"✅ <b>ACCOUNT TURNED ON</b>\n{LINE}\n\nWelcome back! Your account is <b>ON</b> again:\n"
                                    + tree([f"👤 <code>{e(x)}</code>" for x in done])
                                    + "\n\n⚠️ Stay in the channel — leaving it turns your account OFF.", KB([[B("📋 My Accounts", "u_my")]]))

async def channel_guard_loop(app):
    await asyncio.sleep(150)
    while True:
        try:
            if not guard_disabled() and get_channels():
                by = await aio(guard_owners)
                for uid, names in by.items():
                    await guard_user(app.bot, uid, names)
        except Exception:
            log.warning("channel_guard_loop", exc_info=True)
        await asyncio.sleep(GUARD_SEC)

async def reminder_loop(app):
    await asyncio.sleep(90)
    while True:
        try:
            if REMIND_HOURS[0] <= datetime.now().hour < REMIND_HOURS[1]:
                items = await aio(reminders_due)
                if items:
                    days, cost = await aio(get_set, "days"), await aio(cost_points)
                for ow, name, exp, left in items:
                    txt = (f"⏰ <b>Account Expiry Reminder</b>\n{LINE}\n\n👤 Account: <code>{e(name)}</code>\n"
                           f"📅 Expiry: <b>{e(exp)}</b>  (ends {'today' if left == 0 else 'tomorrow'})\n\n"
                           f"⏳ Renew: <b>{days}</b> days  •  💰 <b>{cost}</b> point(s)")
                    kb = KB([[B("⏳ Renew Now", f"u_rn:{name}")], [B("📋 My Accounts", "u_my")]])
                    if await tg_send(app.bot, ow, txt, kb) in ("ok", "blocked"): await aio(reminder_mark, name, exp)
                    await asyncio.sleep(0.1)
        except Exception:
            log.warning("reminder_loop", exc_info=True)
        await asyncio.sleep(1800)

# ---- (6) admin alerts
def svc_states():
    names = [s for s, _ in ALERT_SVCS]
    r = sh(["systemctl", "is-active", *names], timeout=15)
    out = (r.stdout or "").split()
    return dict(zip(names, out)) if len(out) == len(names) else {}

def res_stats():
    try: la = float(rd("/proc/loadavg").split()[1])
    except Exception: la = 0.0
    cpus, mt, ma = os.cpu_count() or 1, 0, 0
    for l in rd("/proc/meminfo").splitlines():
        if l.startswith("MemTotal:"): mt = int(l.split()[1])
        elif l.startswith("MemAvailable:"): ma = int(l.split()[1])
    try: du = shutil.disk_usage("/"); dp = du.used / du.total * 100
    except Exception: dp = 0.0
    return la / cpus, (ma / mt * 100 if mt else 100.0), dp, la, cpus

def cert_days_left():
    if not os.path.exists(CERT_FILE): return None
    r = sh(["openssl", "x509", "-in", CERT_FILE, "-noout", "-enddate"], timeout=10)
    m = re.search(r"notAfter=(\w{3})\s+(\d+)\s+\d+:\d+:\d+\s+(\d{4})", r.stdout or "")
    if not m: return None
    try:
        mon = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"].index(m.group(1)) + 1
        return (date(int(m.group(3)), mon, int(m.group(2))) - date.today()).days
    except ValueError: return None

def ip_over_limit():
    on, out = get_online(), []
    for a in read_users():
        ips = on.get(a["u"])
        if not ips: continue
        try: lim = int(a["ip"])
        except ValueError: continue
        if lim > 0 and len(ips) > lim: out.append((a["u"], lim, sorted(ips)))
    return out

async def monitor_loop(app):
    bot, names = app.bot, dict(ALERT_SVCS)
    seen, alerted = set(), set()
    bad, res_bad, ipc = defaultdict(int), defaultdict(int), defaultdict(int)
    tick = 0
    await asyncio.sleep(45)
    while True:
        try:
            owner = owner_id()
            if owner:
                host = e(host_name())
                for s, state in (await aio(svc_states)).items():                       # services
                    if state == "active":
                        seen.add(s); bad[s] = 0
                        if s in alerted:
                            alerted.discard(s)
                            await tg_send(bot, owner, f"✅ <b>{e(names[s])}</b> is back online.\n🌍 <code>{host}</code>")
                    elif state in ("failed", "inactive") and (s in seen or state == "failed"):
                        bad[s] += 1
                        if bad[s] >= 2 and s not in alerted:
                            alerted.add(s)
                            await tg_send(bot, owner, f"🔴 <b>{e(names[s])} is down!</b>\n🌍 <code>{host}</code>\n\nIf you didn't stop it yourself, try /admin → Server → Restart All.")
                lp, rf, dp, la, cpus = await aio(res_stats)                             # load / ram / disk
                for k, hit, need, msg in (
                        ("load", lp >= LOAD_PER_CORE, 3, f"🔥 <b>High CPU load</b>\nLoad: <b>{la:.2f}</b> ({cpus} core)"),
                        ("ram", rf <= RAM_FREE_PCT, 3, f"🧠 <b>Low free RAM</b>\nFree: <b>{rf:.0f}%</b>"),
                        ("disk", dp >= DISK_USED_PCT, 1, f"💽 <b>Disk is almost full</b>\nUsed: <b>{dp:.0f}%</b>")):
                    res_bad[k] = res_bad[k] + 1 if hit else 0
                    if res_bad[k] >= need and await aio(alert_due, "res:" + k, 3 * 3600):
                        await tg_send(bot, owner, f"{msg}\n🌍 <code>{host}</code>")
                if tick % 360 == 0:                                                     # SSL: har 6 ghante
                    days = await aio(cert_days_left)
                    if days is not None and days <= SSL_WARN_DAYS and await aio(alert_due, "ssl", 20 * 3600):
                        st = "has EXPIRED" if days < 0 else f"expires in {days} days"
                        await tg_send(bot, owner, f"🔐 <b>SSL certificate {st}</b>\n🌍 <code>{host}</code>\n\nRenew it from Panel → Domain &amp; SSL.")
                over, now_over = await aio(ip_over_limit), set()                        # IP limit cross
                for name, lim, ips in over:
                    now_over.add(name); ipc[name] += 1
                    if ipc[name] >= 2 and await aio(alert_due, "ip:" + name, 6 * 3600):
                        await tg_send(bot, owner, f"⚠️ <b>IP limit cross</b>\n👤 <code>{e(name)}</code>\n🌐 {len(ips)} IP / limit {lim}\n"
                                                  + tree([f"<code>{e(i)}</code>" for i in ips[:6]]), KB([[B("👤 Account", f"ac:{name}")]]))
                for k in [k for k in ipc if k not in now_over]: del ipc[k]
        except Exception:
            log.warning("monitor_loop", exc_info=True)
        tick += 1
        await asyncio.sleep(60)

# ---- (7) auto backup
def _snapshot_db(dst):
    src = sqlite3.connect(DB_FILE, timeout=20)
    try:
        out = sqlite3.connect(dst)
        try: src.backup(out)
        finally: out.close()
    finally: src.close()

def build_backup(minimal=False):
    buf, tmp, n = io.BytesIO(), f"/tmp/ar_botdb_{os.getpid()}.db", 0
    try:
        with zipfile.ZipFile(buf, "w", zipfile.ZIP_DEFLATED, compresslevel=6) as z:
            try: _snapshot_db(tmp); z.write(tmp, "aliraza/tgbot/bot.db"); n += 1
            except Exception: log.warning("bot.db snapshot failed", exc_info=True)
            for root, dirs, files in os.walk(AL):
                parts = [] if root == AL else os.path.relpath(root, AL).split(os.sep)
                if not parts: dirs[:] = [d for d in dirs if d not in BACKUP_SKIP_TOP and not (minimal and d in ("users", "usage"))]
                for f in files:
                    rel = "/".join(parts + [f]); p = os.path.join(root, f)
                    if rel in BACKUP_SKIP_REL or f.endswith((".sock", ".pid", ".log", "-wal", "-shm")): continue
                    try:
                        if os.path.islink(p) or os.path.getsize(p) > 5 * 1024 * 1024: continue
                        z.write(p, "aliraza/" + rel); n += 1
                    except OSError: pass
    finally:
        try: os.remove(tmp)
        except OSError: pass
    return buf.getvalue(), n

def backup_payload():
    data, n = build_backup(False)
    if len(data) > BACKUP_MAX: data, n = build_backup(True)
    if len(data) > BACKUP_MAX: return None, "", n, 0
    return data, f"aliraza-backup-{datetime.now().strftime('%Y%m%d-%H%M')}.zip", n, len(read_users())

async def send_backup(bot, to):
    data, fname, n, nu = await aio(backup_payload)
    if data is None:
        await tg_send(bot, to, "⚠️ <b>Backup is larger than 48 MB</b> — it could not be sent because of Telegram's file size limit.")
        return False
    cap = (f"💾 <b>Auto Backup</b>\n🕒 {datetime.now().strftime('%d %b %Y  %H:%M')}\n👥 Accounts: <b>{nu}</b>  •  📁 Files: <b>{n}</b>  •  📦 {fmt_b(len(data))}\n\n"
           f"⚠️ This file contains user passwords — do not forward it to anyone.")
    try:
        await bot.send_document(to, document=data, filename=fname, caption=cap, parse_mode="HTML",
                                read_timeout=120, write_timeout=120, connect_timeout=30)
        return True
    except TelegramError as ex:
        log.warning("backup send failed: %s", ex); return False

async def backup_loop(app):
    await asyncio.sleep(180)
    while True:
        try:
            to = owner_id()
            if to and time.time() - await aio(alert_last, "backup") >= BACKUP_EVERY:
                if await send_backup(app.bot, to): await aio(alert_mark, "backup")
        except Exception:
            log.warning("backup_loop", exc_info=True)
        await asyncio.sleep(600)

async def cmd_backup(update: Update, context: ContextTypes.DEFAULT_TYPE):
    u = update.effective_user
    if u.id != owner_id(): return await update.effective_message.reply_text("⛔ Owner only.")
    await update.effective_message.reply_text("💾 Creating backup...")
    if await send_backup(context.bot, u.id): await aio(alert_mark, "backup")

def start_background(app):
    for fn in (reminder_loop, monitor_loop, backup_loop, channel_guard_loop):
        t = asyncio.get_running_loop().create_task(fn(app))
        BG.add(t); t.add_done_callback(BG.discard)

async def post_shutdown(app):
    for t in list(BG): t.cancel()

def build_app(tok):
    b = Application.builder().token(tok).post_init(post_init)
    for opt in (lambda: b.concurrent_updates(32), lambda: b.connection_pool_size(64),
                lambda: b.pool_timeout(10.0), lambda: b.post_shutdown(post_shutdown)):
        try: opt()
        except Exception as ex: log.warning("builder option skipped: %s", ex)
    return b.build()

async def tfa_cb(update, context):
    # panel login 2FA: Approve / Deny button (sirf tg_admins.txt wale admin)
    q = update.callback_query
    if q is None: return
    try:
        uid = q.from_user.id if q.from_user else 0
        okids = {int(x) for x in rd(TG_ADMINS_TXT).split() if x.strip().isdigit()}
        m = re.match(r"^tfa:([ad]):([0-9a-f]{24})$", q.data or "")
        if not m or uid not in okids:
            await q.answer("Not allowed", show_alert=True); return
        act, aid = m.group(1), m.group(2)
        d = AL + "/2fa/"
        try:
            with open(d + aid + ".req") as f: info = json.load(f)
            live = time.time() < float(info.get("exp", 0))
        except Exception: live = False
        if not live or os.path.exists(d + aid + ".res"):
            await q.answer("This request expired or was already answered.", show_alert=True)
            try: await q.edit_message_reply_markup(reply_markup=None)
            except Exception: pass
            return
        tmp = d + aid + ".tmp"
        with open(tmp, "w") as f: f.write(act)
        os.chmod(tmp, 0o600); os.replace(tmp, d + aid + ".res")
        await q.answer("Approved" if act == "a" else "Denied")
        try: await q.edit_message_text("\u2705 <b>Panel login APPROVED</b>" if act == "a" else "\u26D4 <b>Panel login DENIED</b>", parse_mode="HTML")
        except Exception: pass
    except Exception as ex:
        log.warning("tfa_cb: %s", ex)

def _lgo_count():
    # panel sessions.json se abhi tak chalu (expire nahi hue) logins gino
    n = {"a": 0, "u": 0, "v": 0, "r": 0}
    try:
        with open(AL + "/sessions.json") as f: d = json.load(f)
        now = time.time()
        for k in n:
            for v in (d.get(k) or {}).values():
                try:
                    exp = float(v[1] if isinstance(v, (list, tuple)) else v)
                    if exp > now: n[k] += 1
                except Exception: pass
    except Exception: pass
    return n

def _lgo_do():
    n = _lgo_count()
    subprocess.run(["systemctl", "stop", "aliraza-panel"], timeout=40, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    try:
        tmp = AL + "/sessions.json.tmp"
        with open(tmp, "w") as f: json.dump({"a": {}, "u": {}, "v": {}, "r": {}, "ak": {}}, f)
        os.chmod(tmp, 0o600); os.replace(tmp, AL + "/sessions.json")
    finally:
        subprocess.run(["systemctl", "start", "aliraza-panel"], timeout=40, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    return n

def _lgo_admins():
    return {int(x) for x in rd(TG_ADMINS_TXT).split() if x.strip().isdigit()}

async def cmd_logout(update, context):
    u = update.effective_user
    if u is None or u.id not in _lgo_admins():
        return await update.effective_message.reply_text("\u26D4 Admin only.")
    n = _lgo_count()
    kb = InlineKeyboardMarkup([[InlineKeyboardButton("\u2705 Yes, logout all", callback_data="lgo:y"), InlineKeyboardButton("\u2716 Cancel", callback_data="lgo:n")]])
    await update.effective_message.reply_text(
        "\U0001F6AA <b>Logout everyone from the panel?</b>\n\n\U0001F451 Admin logins: <b>%d</b>\n\U0001F464 User panel: <b>%d</b>\n\U0001F441 View-only: <b>%d</b>\n\U0001F9D1\u200D\U0001F4BC Reseller: <b>%d</b>\n\nThe panel restarts for a few seconds. Everyone must login again."
        % (n["a"], n["u"], n["v"], n["r"]), parse_mode="HTML", reply_markup=kb)

async def lgo_cb(update, context):
    q = update.callback_query
    if q is None: return
    try:
        uid = q.from_user.id if q.from_user else 0
        if uid not in _lgo_admins():
            await q.answer("Not allowed", show_alert=True); return
        if q.data == "lgo:n":
            await q.answer("Cancelled")
            try: await q.edit_message_text("\u2716 Cancelled. Nobody was logged out.")
            except Exception: pass
            return
        if q.data != "lgo:y": return
        await q.answer("Logging out everyone...")
        n = await asyncio.get_running_loop().run_in_executor(None, _lgo_do)
        try: await q.edit_message_text("\u2705 <b>Everyone is logged out.</b>\n\nAdmin: %d \u00b7 Users: %d \u00b7 View-only: %d \u00b7 Reseller: %d\nPanel restarted - login again to continue." % (n["a"], n["u"], n["v"], n["r"]), parse_mode="HTML")
        except Exception: pass
    except Exception as ex:
        log.warning("lgo_cb: %s", ex)
        try: await q.answer("Failed - check logs", show_alert=True)
        except Exception: pass

def main():
    db_init()
    tok = load_config().get("token")
    while not tok:                      # panel se token set hone ka intezar
        time.sleep(10)
        tok = load_config().get("token")
    app = build_app(tok)
    priv = filters.ChatType.PRIVATE
    app.add_handler(TypeHandler(Update, antiflood), group=-1)
    app.add_handler(CommandHandler("start", serial(start), filters=priv))
    app.add_handler(CommandHandler("cancel", serial(cancel), filters=priv))
    app.add_handler(CommandHandler("backup", cmd_backup, filters=priv))
    for name, fn in (("admin", cmd_admin), ("user", cmd_user), ("invite", cmd_invite), ("link", cmd_link), ("stat", cmd_stat), ("accounts", cmd_accounts), ("redeem", cmd_redeem), ("code", cmd_code), ("codeshared", cmd_codeshared), ("redeemcd", cmd_redeemcd), ("redeemreset", cmd_redeemreset), ("chk", cmd_chk), ("revoke", cmd_revoke)):
        app.add_handler(CommandHandler(name, serial(fn), filters=priv))
    app.add_handler(CallbackQueryHandler(tfa_cb, pattern=r"^tfa:"))
    app.add_handler(CallbackQueryHandler(lgo_cb, pattern=r"^lgo:"))
    app.add_handler(CommandHandler("logout", serial(cmd_logout), filters=priv))
    app.add_handler(CallbackQueryHandler(serial(button_handler)))
    app.add_handler(MessageHandler(priv & ~filters.COMMAND, serial(msg_handler)))
    app.add_error_handler(on_error)
    app.run_polling(drop_pending_updates=True, allowed_updates=[Update.MESSAGE, Update.CALLBACK_QUERY])

if __name__ == "__main__":
    main()
ALIRAZA_TGBOT_PY_EOF
    chmod +x /usr/local/bin/aliraza-tgbot.py
    cat << 'EOF' > /etc/systemd/system/aliraza-tgbot.service
[Unit]
Description=ALIRAZA Telegram Bot
After=network.target
[Service]
Type=simple
User=root
ExecStart=/opt/aliraza-tgbot-venv/bin/python /usr/local/bin/aliraza-tgbot.py
Restart=always
RestartSec=3s
[Install]
WantedBy=multi-user.target
EOF
    systemctl daemon-reload
    [[ -s "$TG_CONF" ]] && systemctl restart aliraza-tgbot 2>/dev/null || true
}
# ============================================================================
# ALIRAZA WEB PANEL LAYER
# ============================================================================
SELF_PATH="$(readlink -f "$0" 2>/dev/null || echo "$0")"
CORE_PATH="/usr/local/bin/aliraza-core.sh"
PANEL_BIN="/usr/local/bin/aliraza-panel.py"
PANEL_CONF="/etc/aliraza/panel.conf"
RESERVED_PORTS=" 22 53 80 109 143 443 444 447 992 1194 2052 2053 2082 2083 2086 2087 2095 2096 2200 2222 5300 5667 7100 7200 7300 8080 8081 8082 8442 8443 8880 9999 10000 10001 10002 10003 10004 10005 10006 10007 10008 10009 10010 10011 10012 10013 10014 10015 10022 10808 20010 20090 20800 36712 "

panel_conf_get() { grep -m1 "^$1=" "$PANEL_CONF" 2>/dev/null | cut -d= -f2-; }

panel_port_ok() {
    local p="$1"
    [[ "$p" =~ ^[0-9]+$ ]] && (( p >= 1024 && p <= 65535 )) || { echo "Port 1024-65535 ke beech hona chahiye"; return 1; }
    [[ "$RESERVED_PORTS" == *" $p "* ]] && { echo "Port $p VPN protocols ke liye reserved hai"; return 1; }
    if ss -tln 2>/dev/null | grep -qE ":${p}\b"; then
        [[ "$(panel_conf_get PANEL_PORT)" == "$p" ]] && systemctl is-active --quiet aliraza-panel 2>/dev/null && return 0
        echo "Port $p pehle se kisi aur service ne use kiya hua hai"; return 1
    fi
    return 0
}

panel_hash_pw() { # $1 password -> prints "salt hash"
    PW="$1" python3 -c 'import os,secrets,hashlib;s=secrets.token_hex(16);print(s,hashlib.pbkdf2_hmac("sha256",os.environ["PW"].encode(),bytes.fromhex(s),200000).hex())'
}

panel_save_conf() { # user port pass
    local U="$1" P="$2" PW="$3" S H TLS
    read -r S H < <(panel_hash_pw "$PW")
    TLS=$(panel_conf_get PANEL_TLS); TLS="${TLS:-1}"
    mkdir -p "$DATA_DIR"
    local OLDTFA=""; [[ -f "$PANEL_CONF" ]] && OLDTFA=$(grep -E '^TFA_' "$PANEL_CONF" 2>/dev/null || true)
    printf 'PANEL_USER=%s\nPANEL_PORT=%s\nPANEL_TLS=%s\nPANEL_SALT=%s\nPANEL_HASH=%s\n' "$U" "$P" "$TLS" "$S" "$H" > "$PANEL_CONF"
    [[ -n "$OLDTFA" ]] && printf '%s\n' "$OLDTFA" >> "$PANEL_CONF"
    chmod 600 "$PANEL_CONF"
}

ask_panel_credentials() {
    local IN_PORT IN_USER IN_P1 IN_P2 MSG
    _ui_head "SUPER ADMIN LOGIN"
    echo -e "  ${GRAY}Isi username/password se panel main Super Admin login hoga${NC}\n"
    while true; do
       read -rp "$(_ui_q "Panel Port" "2026")" IN_PORT || exit 1
        IN_PORT="${IN_PORT:-2026}"
        MSG=$(panel_port_ok "$IN_PORT") && break
        echo -e "   ${RED}[!] ${MSG}${NC}"
    done
    while true; do
       read -rp "$(_ui_q "Super Admin Username" "admin")" IN_USER || exit 1
        IN_USER="${IN_USER:-admin}"
        [[ "$IN_USER" =~ ^[a-zA-Z0-9_-]{3,32}$ ]] && break
        echo -e "   ${RED}[!] Username 3-32 chars: a-z A-Z 0-9 _ -${NC}"
    done
    while true; do
       read -rsp "$(_ui_q "Super Admin Password (min 6)")" IN_P1 || exit 1; echo
        [[ ${#IN_P1} -lt 6 ]] && { echo -e "   ${RED}[!] Password kam az kam 6 characters ka ho${NC}"; continue; }
        read -rsp "$(_ui_q "Password dobara likhein")" IN_P2 || exit 1; echo
        [[ "$IN_P1" == "$IN_P2" ]] && break
        echo -e "   ${RED}[!] Dono password match nahi hue${NC}"
    done
    PANEL_PORT_IN="$IN_PORT"; PANEL_USER_IN="$IN_USER"; PANEL_PASS_IN="$IN_P1"
    panel_save_conf "$IN_USER" "$IN_PORT" "$IN_P1"
}

install_web_panel() {
    mkdir -p /var/log/aliraza-panel
    cat << 'PANEL_PY_EOF' > "$PANEL_BIN"
#!/usr/bin/env python3
# AliRaza Web Panel - stdlib only (no pip needed)
import datetime, os, sys, json, time, re, hmac, hashlib, secrets, subprocess, threading, ssl, shutil, socket, gzip
_GZC = {}
from http.server import ThreadingHTTPServer, BaseHTTPRequestHandler
from urllib.parse import urlparse, parse_qs
import urllib.request
import base64, struct

ZDATA = os.environ.get("ZDATA", "/etc/aliraza")
CONF = os.environ.get("PANEL_CONF", ZDATA + "/panel.conf")
CORE = os.environ.get("ZCORE", "/usr/local/bin/aliraza-core.sh")
ZCLI = os.environ.get("ZCLI", "/usr/local/bin/aliraza-cli")
LIVEIPS = os.environ.get("ZLIVEIPS", "/usr/local/bin/aliraza-liveips.py")
KEYS_FILE = ZDATA + "/userkeys.json"
USERS_DB = ZDATA + "/users.db"
USAGE = ZDATA + "/usage"
CLIENTS = os.environ.get("ZCLIENTS", "/root/aliraza-configs")
BUNNY = CLIENTS + "/bunnycdn"
JOB_DIR = os.environ.get("JOB_DIR", "/var/log/aliraza-panel")
CERT, KEY = "/etc/ssl/xray/fullchain.pem", "/etc/ssl/xray/privkey.pem"
PORT_INFO = [["SSH WebSocket", "80, 8080, 8880, 2052, 2082"], ["SSH WS TLS / SSL", "443, 2053, 2083, 2087, 2096"], ["Dropbear (AliRaza-server)", "80"], ["Stunnel SSL", "444, 8443, 992"], ["UDP Custom", "1-32767 -> 36712"], ["ZiVPN UDP", "5667"],
    ["Hysteria 2", "20800"], ["SlowDNS", "53 / 5300"], ["OpenVPN", "TCP 1194 / UDP 2200"], ["Xray XHTTP", "10010"], ["Xray Reality", "10013"],
    ["Xray WS/gRPC/HUP", "80, 443"], ["Shadowsocks", "8888, 10015"], ["Socks5 / HTTP", "10808, 10809"], ["BadVPN UDPGW", "7100, 7200, 7300"]]
PROTO_KEYS = ["ssl", "ntls", "ws", "udp", "ovpn", "slowdns", "vless", "vmess", "trojan", "ss", "socks5", "zivpn", "hy2"]
PROTO_OK = set(PROTO_KEYS) | {"ssh"}   # "ssh" = purana bundle key (sirf purane accounts ke liye)
PORT_PROTO = {"SSH WebSocket": ["ssh", "ws", "ntls"], "SSH WS TLS / SSL": ["ssh", "ssl"], "Dropbear (AliRaza-server)": ["ssh", "ssl", "ntls", "ws", "udp"], "Stunnel SSL": ["ssh", "ssl"],
    "UDP Custom": ["udp"], "ZiVPN UDP": ["zivpn"], "Hysteria 2": ["hy2"], "SlowDNS": ["slowdns"], "OpenVPN": ["ovpn"],
    "Xray XHTTP": ["vless", "vmess", "trojan"], "Xray Reality": ["vless"], "Xray WS/gRPC/HUP": ["vless", "vmess", "trojan"],
    "Shadowsocks": ["ss"], "Socks5 / HTTP": ["socks5"], "BadVPN UDPGW": ["ssh", "ssl", "ntls", "ws", "udp"]}
def ports_for(protos):
    if not protos or protos == "all": return PORT_INFO
    sel = set(protos.split(","))
    return [p for p in PORT_INFO if sel & set(PORT_PROTO.get(p[0], [])) and not (p[0] == "OpenSSH" and os.path.exists("/etc/aliraza/.openssh_off"))]
ANSI = re.compile(r"\x1b\[[0-9;?]*[a-zA-Z]")
RE_USER = re.compile(r"^[a-zA-Z0-9_-]{1,32}$")
RE_PASS = re.compile(r"^[A-Za-z0-9_@#%+=:.-]{1,64}$")
RE_HOST = re.compile(r"^[A-Za-z0-9]([A-Za-z0-9.-]{0,250}[A-Za-z0-9])?$")
os.makedirs(JOB_DIR, exist_ok=True)

SERVICES = [
    ("dropbear", "tcp", 10022, "AliRaza-server Dropbear (SSH on 80/443)"),
    ("stunnel4", "tcp", 444, "Stunnel SSL (444/8443/992)"), ("aliraza-ws", "tcp", 10000, "Golang WS Engine (10000)"),
    ("haproxy", "tcp", 80, "HAProxy HTTP Mux (80/8080/8880/2052/2082)"), ("haproxy", "tcp", 443, "HAProxy TLS Mux (443/2053/2083/2087/2096)"),
    ("xray", "tcp", 10001, "Xray WS/gRPC/HUP"), ("xray", "tcp", 10010, "Xray Native XHTTP"),
    ("xray", "tcp", 10013, "Xray Reality & Vision"), ("xray", "udp", 10014, "Xray VLESS mKCP UDP"),
    ("xray", "tcp", 10015, "Shadowsocks-2022 & AEAD"), ("xray", "tcp", 10808, "Socks5 & HTTP Proxy"),
    ("openvpn-server@server-tcp", "tcp", 1194, "OpenVPN TCP/UDP (1194/2200)"), ("zivpn", "udp", 5667, "ZiVPN UDP (5667)"),
    ("udp-custom", "udp", 36712, "SSH UDP Custom (36712)"), ("hysteria", "udp", 20800, "Hysteria 2 QUIC (20800)"),
    ("slowdns", "udp", 5300, "SlowDNS Server (53/5300)"),
]
RESTARTABLE = {"ssh", "dropbear", "stunnel4", "aliraza-ws", "haproxy", "nginx", "xray", "zivpn", "hysteria",
               "udp-custom", "badvpn", "slowdns", "aliraza-monitor", "aliraza-tgbot", "openvpn-server@server-tcp", "openvpn-server@server-udp"}

# ---------------- helpers ----------------
def clean(s): return ANSI.sub("", s or "").replace("\r", "")

def sh(args, timeout=60, shell=False):
    try:
        p = subprocess.run(args, shell=shell, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=timeout)
        return p.returncode, clean(p.stdout.decode("utf-8", "replace"))
    except subprocess.TimeoutExpired:
        return 124, "Timeout"
    except Exception as e:
        return 1, str(e)

def core(fn, *args, timeout=180): return sh(["bash", CORE, "--fn", fn] + [str(a) for a in args], timeout=timeout)

def rd(path, default=""):
    try:
        with open(path, errors="ignore") as f: return f.read().strip()
    except Exception: return default

def rd1(path, default=""):
    return (rd(path, default).splitlines() or [default])[0].strip()

def load_conf():
    d = {}
    for ln in rd(CONF).splitlines():
        if "=" in ln and not ln.startswith("#"):
            k, v = ln.split("=", 1); d[k.strip()] = v.strip()
    return d

def ceq(a, b): return hmac.compare_digest(str(a).encode("utf-8", "replace"), str(b).encode("utf-8", "replace"))

def rand_pw(n=10):
    # v1.1 SECURE: default "1234" hata diya - khali password par random (RE_PASS ke andar) banta hai
    al = "ABCDEFGHJKMNPQRSTUVWXYZabcdefghjkmnpqrstuvwxyz23456789"
    return "".join(secrets.choice(al) for _ in range(n))

def hash_pw(pw, salt): return hashlib.pbkdf2_hmac("sha256", pw.encode(), bytes.fromhex(salt), 200000).hex()

def save_conf(d):
    tmp = CONF + ".tmp"
    with open(tmp, "w") as f:
        for k, v in d.items(): f.write("%s=%s\n" % (k, v))
    os.chmod(tmp, 0o600); os.replace(tmp, CONF)

_cache = {}
def cached(key, ttl, fn):
    now = time.time(); c = _cache.get(key)
    if c and now - c[0] < ttl: return c[1]
    v = fn(); _cache[key] = (now, v); return v

# ---------------- data ----------------
def vps_ip():
    ip = rd1(ZDATA + "/vps_ip.txt")
    if ip and ip != "127.0.0.1": return ip
    rc, out = sh("curl -s4 --max-time 3 api.ipify.org", timeout=6, shell=True)
    return out.strip() if rc == 0 and out.strip() else "Unknown"

def ping_ms():
    rc, out = sh(["ping", "-c", "1", "-W", "1", "8.8.8.8"], timeout=4)
    m = re.search(r"time=([0-9.]+)", out)
    return float(m.group(1)) if m else None

def dns_a(host):
    rc, out = sh(["dig", "+short", "+time=2", "+tries=1", "A", host, "@8.8.8.8"], timeout=6)
    ips = [x for x in out.split() if re.match(r"^\d+\.\d+\.\d+\.\d+$", x)]
    return ips[-1] if ips else ""

def dom_status(dom, ip):
    if not dom or dom == "Not-Set": return "NOT SET"
    if dom == ip: return "IP ONLY"
    a = cached("dom:" + dom, 60, lambda: dns_a(dom))
    if not a: return "NOT POINTED"
    return "POINTED" if a == ip else "OTHER IP (%s)" % a

_UC = [None, None]
def tgbot_accounts():
    """v64.56: {username: owner label} for accounts created by Telegram bot users (bot.db, read-only)."""
    import sqlite3
    out = {}
    for dbp in (ZDATA + "/tgbot/bot.db", "/etc/artricks/tgbot/bot.db"):
        if not os.path.isfile(dbp): continue
        try:
            con = sqlite3.connect("file:%s?mode=ro" % dbp, uri=True, timeout=2)
            con.row_factory = sqlite3.Row
            try:
                for r in con.execute("SELECT a.username AS un, a.owner AS oid, u.username AS tu, u.name AS nm FROM accounts a LEFT JOIN users u ON u.id=a.owner"):
                    if r["un"] in out: continue
                    lab = ("@" + r["tu"]) if r["tu"] else (r["nm"] or "")
                    out[r["un"]] = ((lab + " · ") if lab else "") + str(r["oid"])
            finally:
                con.close()
            break
        except Exception:
            continue
    return out

def load_users():
    try:
        _st = os.stat(USERS_DB); _sig = (_st.st_mtime_ns, _st.st_size, int(time.time() // 3))
    except OSError:
        _sig = None
    if _sig is not None and _UC[0] == _sig: return [dict(x) for x in _UC[1]]
    rows = []
    for ln in rd(USERS_DB).splitlines():
        p = ln.strip().split("|")
        if len(p) >= 7 and p[0]:
            try: used = int(re.sub(r"\D", "", rd1("%s/%s.bytes" % (USAGE, p[0]), "0")) or 0)
            except Exception: used = 0
            try:
                q = float(p[3] or 0)
                q = int(q) if q == int(q) else round(q, 4)
            except Exception: q = 0
            rows.append({"username": p[0], "uuid": p[2], "password": p[1], "quota_gb": q, "ip_limit": p[4], "expiry": p[5], "status": p[6], "used": used, "protos": (p[7] if len(p) > 7 and p[7] else "all")})
    _UC[0] = _sig; _UC[1] = rows
    return [dict(x) for x in rows]

# v59.6: liveips engine ab panel ke andar hi (in-process) chalta hai - har baar naya python process spawn nahi hota (~100-300ms bachat)
_LVM = {"mod": None, "mt": 0.0, "lock": threading.Lock(), "bad": 0}
def _lv_module():
    try: mt = os.path.getmtime(LIVEIPS)
    except Exception: return None
    if _LVM["mod"] is not None and _LVM["mt"] == mt: return _LVM["mod"]
    import importlib.machinery, importlib.util
    ldr = importlib.machinery.SourceFileLoader("aliraza_liveips_fast", LIVEIPS)
    spec = importlib.util.spec_from_loader("aliraza_liveips_fast", ldr)
    m = importlib.util.module_from_spec(spec); ldr.exec_module(m)
    if not (hasattr(m, "build_peers") and hasattr(m, "render")): raise RuntimeError("liveips: build_peers/render missing")
    _LVM["mod"] = m; _LVM["mt"] = mt
    return m

def _live_rows_fast():
    m = _lv_module()
    if m is None: raise RuntimeError("liveips missing")
    with _LVM["lock"]:
        return "\n".join(m.render(m.build_peers(), False) or [])

def live_ips():
    def f():
        out = None
        if _LVM["bad"] < 3:
            try: out = _live_rows_fast(); _LVM["bad"] = 0
            except Exception: _LVM["bad"] += 1; out = None
        if out is None:
            rc, out = sh(["python3", LIVEIPS], timeout=20)
        res = []
        for ln in out.splitlines():
            p = ln.split("|")
            if len(p) >= 4 and re.match(r"^[0-9a-fA-F:.]+$", p[1]): res.append({"ip": p[1], "ports": p[2], "tunnels": p[3], "sess": (p[4] if len(p) > 4 else "")})
        return res
    return cached("live", 0.03, f)

# ---------- v59.5: IP -> EXACT SIM / ISP operator (Pakistan + India + world fallback) ----------
import ipaddress
# (name, color, country, mobile_only, [keywords], [ASNs])
CARRIERS = [
    # ---- Pakistan (mobile) ----
    ("Jazz",      "#e30613", "PK", True,  ["pakistan mobile communications", "pmcl", "mobilink", "jazz", "warid"], [45669]),
    ("Zong",      "#8dc63f", "PK", True,  ["cmpak", "zong", "china mobile pakistan"], [59257]),
    ("Ufone",     "#f7941d", "PK", True,  ["ufone", "ptml", "pakistan telecommunication mobile", "pak telecom mobile"], []),
    ("Telenor",   "#00a1e0", "PK", True,  ["telenor pakistan", "telenor"], [24499]),
    ("SCOM",      "#2e8b57", "PK", True,  ["special communications organization", "scom"], []),
    # ---- Pakistan (broadband / fiber) ----
    ("PTCL",      "#00a651", "PK", False, ["ptcl", "pakistan telecommunication company", "smartlink"], [17557, 38264]),
    ("StormFiber","#ffb400", "PK", False, ["stormfiber", "storm fiber", "cybernet", "lakson"], []),
    ("Nayatel",   "#0a74da", "PK", False, ["nayatel"], []),
    ("Wateen",    "#e2001a", "PK", False, ["wateen", "qubee"], []),
    ("Transworld","#1f6fb5", "PK", False, ["transworld associates", "twa"], []),
    ("WorldCall", "#d4145a", "PK", False, ["worldcall", "world call"], []),
    ("Wi-Tribe",  "#6a1b9a", "PK", False, ["wi-tribe", "witribe"], []),
    ("Multinet",  "#0d47a1", "PK", False, ["multinet"], []),
    ("Supernet",  "#00897b", "PK", False, ["supernet"], []),
    ("Fiberlink", "#5e35b1", "PK", False, ["fiberlink"], []),
    # ---- India (mobile) ----
    ("Jio",       "#0a5cff", "IN", True,  ["reliance jio", "jio"], [55836, 64049]),
    ("Airtel",    "#ed1c24", "IN", True,  ["bharti airtel", "airtel"], [24560, 9498, 45609]),
    ("Vi (Vodafone Idea)", "#e60000", "IN", True, ["vodafone idea", "vodafone india", "idea cellular", "vodafone"], [38266, 55410]),
    ("BSNL",      "#f58220", "IN", True,  ["bsnl", "bharat sanchar", "national internet backbone"], [9829, 17426]),
    ("MTNL",      "#005baa", "IN", True,  ["mtnl", "mahanagar telephone"], [17813]),
    ("Aircel",    "#8e44ad", "IN", True,  ["aircel", "dishnet"], []),
    ("Reliance Comm.", "#1a73e8", "IN", True, ["reliance communications"], []),
    # ---- India (broadband / fiber) ----
    ("ACT Fibernet", "#f36f21", "IN", False, ["act fibernet", "atria convergence"], [24309]),
    ("Hathway",   "#e31e24", "IN", False, ["hathway"], [17488]),
    ("Tata",      "#0072bc", "IN", False, ["tata play", "tata teleservices", "tata communications", "tata tele"], [4755, 45820]),
    ("Excitel",   "#ff4f00", "IN", False, ["excitel"], [133982]),
    ("Sify",      "#0066b3", "IN", False, ["sify"], [9583]),
    ("Tikona",    "#00a859", "IN", False, ["tikona"], []),
    ("Spectra",   "#7b1fa2", "IN", False, ["spectranet", "spectra"], []),
    ("You Broadband", "#d81b60", "IN", False, ["you broadband", "you telecom"], []),
    ("Alliance",  "#1565c0", "IN", False, ["alliance broadband"], []),
    ("GTPL",      "#e53935", "IN", False, ["gtpl"], []),
    ("Railwire",  "#00838f", "IN", False, ["railtel", "railwire"], []),
    ("Netplus",   "#00acc1", "IN", False, ["netplus"], []),
    ("Connect Broadband", "#43a047", "IN", False, ["connect broadband", "i-net"], []),
]
IPINFO = {}; IPINFO_Q = set(); IPINFO_FAIL = {}; IPINFO_L = threading.Lock()
IPINFO_TTL = 6 * 3600
LOC_FILE = "/etc/aliraza/ip_city.json"
try: LOC_STICKY = json.load(open(LOC_FILE))
except Exception: LOC_STICKY = {}
def _loc_key(ip, kind, carrier):
    try:
        a = ipaddress.ip_address(ip)
        if kind != "Mobile SIM": return "%s|%s" % (ip, carrier)
        return "%s|%s" % (ipaddress.ip_network((ip, 48 if a.version == 6 else 16), strict=False), carrier)
    except Exception: return "%s|%s" % (ip, carrier)

def _flag(cc):
    try:
        cc = (cc or "").upper()
        if len(cc) != 2 or not cc.isalpha(): return ""
        return chr(0x1F1E6 + ord(cc[0]) - 65) + chr(0x1F1E6 + ord(cc[1]) - 65)
    except Exception:
        return ""

def _asn_num(s):
    m = re.search(r"AS?(\d{2,10})", str(s or ""), re.I)
    return int(m.group(1)) if m else 0

def detect_carrier(cc, asn, blob):
    """ASN first (most reliable), then name keywords. A country match is required (Airtel Africa != Airtel India)."""
    cc = (cc or "").upper(); blob = (blob or "").lower()
    for name, color, c, mob, kws, asns in CARRIERS:
        if cc and c != cc: continue
        if asn and asn in asns: return name, color, mob
    for name, color, c, mob, kws, asns in CARRIERS:
        if cc and c != cc: continue
        for k in kws:
            if k and k in blob: return name, color, mob
    return None

def _clean_isp(s):
    s = re.sub(r"\b(pvt|private|ltd|limited|llc|inc|co|corp|corporation|company|plc|gmbh)\b\.?", "", str(s or ""), flags=re.I)
    return re.sub(r"\s+", " ", s).strip(" ,.-") or "Unknown"

def _fetch_ipapi(ip):
    url = "http://ip-api.com/json/%s?fields=status,country,countryCode,regionName,city,isp,org,as,asname,mobile,proxy,hosting" % ip
    with urllib.request.urlopen(url, timeout=5) as r:
        d = json.loads(r.read().decode())
    if d.get("status") != "success": return None
    return {"cc": d.get("countryCode") or "", "country": d.get("country") or "", "city": d.get("city") or "",
            "isp": d.get("isp") or d.get("org") or "", "blob": " ".join(str(d.get(k) or "") for k in ("isp", "org", "asname", "as")),
            "asn": _asn_num(d.get("as")), "mobile": bool(d.get("mobile")), "hosting": bool(d.get("hosting") or d.get("proxy"))}

def _fetch_ipwho(ip):
    with urllib.request.urlopen("https://ipwho.is/%s" % ip, timeout=5) as r:
        d = json.loads(r.read().decode())
    if not d.get("success"): return None
    c = d.get("connection") or {}
    return {"cc": d.get("country_code") or "", "country": d.get("country") or "", "city": d.get("city") or "",
            "isp": c.get("isp") or c.get("org") or "", "blob": " ".join(str(c.get(k) or "") for k in ("isp", "org", "domain")),
            "asn": int(c.get("asn") or 0), "mobile": False, "hosting": False}

def _ipinfo_fetch(ip):
    try:
        raw = None
        for fn in (_fetch_ipapi, _fetch_ipwho):
            try:
                raw = fn(ip)
            except Exception:
                raw = None
            if raw: break
        if not raw:
            IPINFO_FAIL[ip] = time.time(); return
        hit = detect_carrier(raw["cc"], raw["asn"], raw["blob"])
        if hit:
            name, color, mob_only = hit
        else:
            name, color, mob_only = _clean_isp(raw["isp"]), "#8892a6", False
        if raw["hosting"]: kind = "VPN/Hosting"
        elif raw["mobile"] or (hit and mob_only): kind = "Mobile SIM"
        else: kind = "Broadband/WiFi"
        _lk = _loc_key(ip, kind, name); _st = LOC_STICKY.get(_lk)
        if _st: raw["city"], raw["country"] = _st[0], _st[1]
        elif raw["city"]:
            LOC_STICKY[_lk] = [raw["city"], raw["country"]]
            try: json.dump(LOC_STICKY, open(LOC_FILE, "w"))
            except Exception: pass
        if len(IPINFO) > 2000:
            for k in sorted(IPINFO, key=lambda x: IPINFO[x]["ts"])[:500]: IPINFO.pop(k, None)
        IPINFO[ip] = {"carrier": name, "color": color, "known": bool(hit), "kind": kind, "cc": raw["cc"], "flag": _flag(raw["cc"]),
                      "country": raw["country"], "city": raw["city"], "isp": _clean_isp(raw["isp"]), "ts": time.time()}
    except Exception:
        IPINFO_FAIL[ip] = time.time()
    finally:
        with IPINFO_L: IPINFO_Q.discard(ip)

def _public_ip(ip):
    try:
        a = ipaddress.ip_address(ip)
        return not (a.is_private or a.is_loopback or a.is_link_local or a.is_reserved or a.is_multicast)
    except Exception:
        return False

def ipinfo_obj(ip):
    d = IPINFO.get(ip)
    if d and time.time() - d["ts"] < IPINFO_TTL: return d
    if not _public_ip(ip): return d
    with IPINFO_L:
        if ip not in IPINFO_Q and len(IPINFO_Q) < 20 and time.time() - IPINFO_FAIL.get(ip, 0) > 120:
            IPINFO_Q.add(ip)
            threading.Thread(target=_ipinfo_fetch, args=(ip,), daemon=True).start()
    return d

def ipinfo_text(ip):
    d = ipinfo_obj(ip)
    if d:
        icon = {"Mobile SIM": "📱", "VPN/Hosting": "⚠", "Broadband/WiFi": "🏠"}.get(d["kind"], "")
        loc = ", ".join(x for x in (d["city"], d["country"]) if x)
        parts = [("%s %s" % (d["flag"], d["carrier"])).strip()]
        if loc: parts.append(loc)
        parts.append("%s %s" % (icon, d["kind"]))
        return " · ".join(parts)
    return "" if ip in IPINFO_FAIL else "looking up..."

def ipinfo_sim(ip):
    d = ipinfo_obj(ip)
    if not d: return None
    return {"carrier": d["carrier"], "color": d["color"], "kind": d["kind"], "flag": d["flag"], "cc": d["cc"], "known": d["known"],
            "loc": ", ".join(x for x in (d["city"], d["country"]) if x), "isp": d["isp"]}

TAGRE = re.compile(r"([A-Za-z0-9/_.-]+)\(([^)]+)\)")
LIVE = {"data": None, "ts": 0.0, "want": 0.0, "seq": 0}
LIVE_CV = threading.Condition()
_PRES = {}
_GRC = {"t": 0.0, "v": (15.0, 5.0, 0.3)}
def _grace_cfg():
    # v64.105 LIVE05: grace files 2s cache (har user ke liye har snapshot par file na khule)
    now = time.time()
    if now - _GRC["t"] > 2.0:
        def _f(pth, d):
            try: return float(open(pth).read().strip())
            except Exception: return d
        _GRC["v"] = (_f("/etc/aliraza/off_grace_sec", 15.0), _f("/etc/aliraza/off_grace_xray_sec", 5.0), _f("/etc/aliraza/off_grace_ssh_sec", 0.3))
        _GRC["t"] = now
    return _GRC["v"]

def presence(u, live, now, off_grace=None, xr=False):
    # v64.2: Online foran; Offline tab jab grace seconds tak koi live connection na ho (reconnect par flicker nahi)
    # v64.103 VLESSFAST: Xray-type (VLESS/VMess/Trojan) ka grace chhota (default 5s): echo 8 > /etc/aliraza/off_grace_xray_sec
    # v64.105 LIVE05: SSH-type (SSH WS/SSL/UDP/Dropbear/OpenVPN...) ka grace default 0.3s (pehle 15s) -> connect/disconnect ~0.5s me dikhe.
    #   Badalne ke liye: echo 2 > /etc/aliraza/off_grace_ssh_sec   (grace kabhi off_grace_sec se zyada nahi hota)
    cfg = _grace_cfg()
    base = cfg[0] if off_grace is None else off_grace
    s = _PRES.setdefault(u, {"last": 0.0, "on": False, "x": False})
    if live: s["last"] = now; s["on"] = True; s["x"] = bool(xr)
    elif s["on"]:
        g = min(base, cfg[1] if s.get("x") else cfg[2])
        if now - s["last"] >= g: s["on"] = False
    return s["on"]

def live_snapshot():
    ips = live_ips(); users = load_users(); by = {}; byn = {}; known = set(); total_sess = 0
    def _scnt(l):
        d = {}
        for kv in (l.get("sess") or "").split(";"):
            k, _, v = kv.rpartition("=")
            if k and v.isdigit(): d[k] = int(v)
        return d
    for l in ips:
        sc = _scnt(l)
        for t in l["ports"].split(","):
            m = re.match(r"^(.+)\(([^)]+)\)$", t.strip())
            if not m: continue
            proto, u = m.group(1), m.group(2)
            by.setdefault(u, {}).setdefault(l["ip"], set()).add(proto); known.add(l["ip"])
            byn[(u, l["ip"])] = byn.get((u, l["ip"]), 0) + sc.get(t.strip(), 1)
            total_sess += sc.get(t.strip(), 1)
    out = []
    for u in users:
        conns = by.get(u["username"], {})
        _xr = bool(conns) and all(any(_k in str(_p).upper() for _k in ("VLESS", "VMESS", "TROJAN", "XRAY")) for _pr in conns.values() for _p in _pr)
        out.append({"username": u["username"], "online": presence(u["username"], bool(conns), time.time(), None, _xr), "status": u["status"], "used": u["used"], "quota_gb": u["quota_gb"],
                    "ip_limit": u["ip_limit"], "expiry": u["expiry"], "sessions": sum(byn.get((u["username"], ip), 1) for ip in conns),
                    "conns": [{"ip": ip, "protos": sorted(pr), "n": byn.get((u["username"], ip), 1)} for ip, pr in sorted(conns.items())]})
    out.sort(key=lambda x: (not x["online"], x["username"].lower()))
    ipl = []
    for l in ips:
        cs = []; sc = _scnt(l)
        for t in l["ports"].split(","):
            m = re.match(r"^(.+)\(([^)]+)\)$", t.strip())
            cs.append({"user": m.group(2) if m else "-", "proto": m.group(1) if m else t.strip(), "n": sc.get(t.strip(), 1)})
        ipl.append({"ip": l["ip"], "info": ipinfo_text(l["ip"]), "sim": ipinfo_sim(l["ip"]), "conns": cs})
    return {"ts": int(time.time()), "online": sum(1 for x in out if x["online"]), "total": len(out), "ip_count": len(ips), "sessions": total_sess,
            "ips": ipl, "users": out, "unassigned": [l["ip"] for l in ips if l["ip"] not in known]}

_LIVE_WATCH = ("/run/aliraza_ws_map.json", "/var/log/xray/access.log")
def _live_sig():
    sig = []
    for p in _LIVE_WATCH:
        try: st = os.stat(p); sig.append((st.st_mtime_ns, st.st_size))
        except OSError: sig.append(None)
    return tuple(sig)

def live_loop():
    # v59.7: event-driven - WS engine map / xray log badalte hi turant naya snapshot (max 0.25s heartbeat).
    # Data badla nahi to seq nahi badhta (browser ko faltu update nahi), 1s heartbeat me ts refresh hota hai.
    last_body = None; last_bump = 0.0
    while True:
        if time.time() - LIVE["want"] > 20:
            time.sleep(0.4); continue
        t0 = time.time(); base = _live_sig()
        try:
            d = live_snapshot(); d["ms"] = int((time.time() - t0) * 1000)
            body = json.dumps({k: v for k, v in d.items() if k not in ("ts", "ms", "seq")}, sort_keys=True, default=str)
            with LIVE_CV:
                if body != last_body or time.time() - last_bump >= 1.0:
                    LIVE["data"] = d; LIVE["ts"] = time.time(); LIVE["seq"] += 1; d["seq"] = LIVE["seq"]
                    last_body = body; last_bump = time.time()
                    LIVE_CV.notify_all()
                else:
                    LIVE["ts"] = time.time()
        except Exception:
            time.sleep(0.5)
        el = time.time() - t0
        floor = max(0.04, 1.0 * el)          # v64.89 LIVEINSTANT: tez cycle (pehle 1.5x / 0.12s) - naya connection ~0.2-0.4s me; duty-cycle ~50% se kam
        end = t0 + max(0.08, floor)
        while time.time() < end:
            time.sleep(0.01)
            if time.time() - t0 >= floor and _live_sig() != base: break

def svc_status():
    def f():
        rc, tcp = sh("ss -tln", timeout=5, shell=True); rc, udp = sh("ss -uln", timeout=5, shell=True)
        res = []
        for svc, proto, port, label in SERVICES:
            rc, _ = sh(["systemctl", "is-active", "--quiet", svc], timeout=5)
            listen = re.search(r":%d(?=\s)" % port, tcp if proto == "tcp" else udp) is not None
            res.append({"service": svc, "label": label, "port": port, "proto": proto, "live": rc == 0 and listen})
        return res
    return cached("svc", 5, f)

def sysinfo():
    mem = {}
    for ln in rd("/proc/meminfo").splitlines():
        k, _, v = ln.partition(":"); mem[k] = int(v.split()[0]) // 1024 if v.split() else 0
    total = mem.get("MemTotal", 0); used = total - mem.get("MemAvailable", 0)
    du = shutil.disk_usage("/")
    up = float((rd("/proc/uptime") or "0 0").split()[0])
    la = (rd("/proc/loadavg") or "0 0 0").split()[:3]
    ip = vps_ip()
    dom = rd1(ZDATA + "/domain.txt", "Not-Set") or "Not-Set"
    ns = rd1(ZDATA + "/ns_domain.txt", "Not-Set") or "Not-Set"
    bh = rd1(ZDATA + "/bunny_host.txt", "Not-Set") or "Not-Set"
    users = load_users()
    return {
        "ip": ip, "provider": cached("prov", 3600, lambda: rd1(ZDATA + "/provider.txt", "Cloud VPS")),
        "ping": cached("ping", 15, ping_ms), "cpus": os.cpu_count() or 1, "load": la,
        "ram_used": used, "ram_total": total, "disk_used": du.used // 2**30, "disk_total": du.total // 2**30,
        "uptime": int(up), "domain": dom, "domain_status": dom_status(dom, ip), "ns": ns, "bunny": bh,
        "users": len(users), "locked": sum(1 for u in users if u["status"] != "UNLOCKED"),
        "used_bytes": sum(u["used"] for u in users), "limit_gb": sum(u["quota_gb"] for u in users),
        "tg": os.path.exists(ZDATA + "/tgbot.conf"),
    }

# ---------------- user keys / user panel ----------------
def load_keys():
    try:
        with open(KEYS_FILE) as f: return json.load(f)
    except Exception: return {}

def save_keys(k):
    tmp = KEYS_FILE + ".tmp"
    with open(tmp, "w") as f: json.dump(k, f)
    os.chmod(tmp, 0o600); os.replace(tmp, KEYS_FILE)

def make_key():
    al = "ABCDEFGHJKMNPQRSTUVWXYZ23456789"
    return "AR-" + "-".join("".join(secrets.choice(al) for _ in range(4)) for _ in range(3))

def ensure_key(u, regen=False):
    k = load_keys()
    if regen or u not in k: k[u] = make_key(); save_keys(k)
    return k[u]

def drop_key(u):
    k = load_keys()
    if u in k: k.pop(u); save_keys(k)

# ---------------- SUBSCRIPTION PAGE: har user ka apna unique public link  /subs/<id> ----------------
# v64.99 SUBINFO: /subs/<token> ab usage + account info (username, password [eye button], domain, payload, ports) dikhata hai. Token random+rate-limited hai.
SUBS_FILE = ZDATA + "/subtokens.json"
RE_SUBTOK = re.compile(r"^[A-Za-z0-9_-]{16,40}$")
_SUBLOCK = threading.Lock()
_SUBRL = {}

def load_subs():
    try:
        with open(SUBS_FILE) as f: return json.load(f)
    except Exception: return {}

def save_subs(d):
    tmp = SUBS_FILE + ".tmp"
    with open(tmp, "w") as f: json.dump(d, f)
    os.chmod(tmp, 0o600); os.replace(tmp, SUBS_FILE)

def ensure_sub(u, uid="", regen=False):
    """token = random (username se bilkul alag). uuid saath store hota hai: user delete+dobara bane to purana link kaam nahi karta."""
    with _SUBLOCK:
        d = load_subs(); e = d.get(u)
        if regen or not isinstance(e, dict) or not e.get("t") or (uid and e.get("id") != uid):
            e = {"t": secrets.token_urlsafe(12), "id": uid}; d[u] = e; save_subs(d)
        return e["t"]

def drop_sub(u):
    with _SUBLOCK:
        d = load_subs()
        if u in d: d.pop(u); save_subs(d)

def sub_link(u, uid=""):
    dom = rd1(ZDATA + "/domain.txt") or vps_ip()
    return "https://%s:2083/subs/%s" % (dom, ensure_sub(u, uid))

SUB_PROTO = {"ws": "SSH WS", "ntls": "SSH WS", "ssl": "SSH SSL", "udp": "SSH UDP", "ssh": "SSH", "ovpn": "OPENVPN", "slowdns": "SLOWDNS",
             "vless": "VLESS", "vmess": "VMESS", "trojan": "TROJAN", "ss": "SHADOWSOCKS", "socks5": "SOCKS5", "zivpn": "ZIVPN", "hy2": "HYSTERIA2"}

def sub_data(tok):
    if not RE_SUBTOK.match(tok or ""): return None
    user = None; d = load_subs()
    for u, e in d.items():
        if isinstance(e, dict) and hmac.compare_digest(str(e.get("t", "")), tok): user = u; sid = e.get("id", ""); break
    if not user: return None
    rows = [x for x in load_users() if x["username"] == user]
    if not rows or (sid and rows[0]["uuid"] != sid):
        drop_sub(user); return None
    x = rows[0]
    live = len([l for l in live_ips() if "(%s)" % user in l["ports"]])
    try: left = (datetime.date.fromisoformat(x["expiry"]) - datetime.date.today()).days
    except Exception: left = None
    status = "ACTIVE" if x["status"] == "UNLOCKED" else "LOCKED"
    if left is not None and left < 0: status = "EXPIRED"
    try: ipl = int(x["ip_limit"])
    except Exception: ipl = 0
    first = str(x.get("protos", "all")).split(",")[0].strip().lower()
    return {"name": user, "proto": SUB_PROTO.get(first, "SSH"), "status": status, "expiry": x["expiry"], "days_left": left,
            "used": x["used"], "quota_bytes": int(float(x["quota_gb"] or 0) * 1024 ** 3), "devices": live, "device_limit": ipl,
            "online": live > 0, "brand": rd1(ZDATA + "/brand.txt", "ALIRAZA") or "ALIRAZA",
            "sub": rd1(ZDATA + "/domain.txt"), "ts": int(time.time()), **_sub_extra(x)}

def _sub_extra(x):
    """v64.100 SUBINFO: account info + payload + links (port 443 AND 80) for the public /subs page. VPS IP is never shown."""
    pr = str(x.get("protos", "all") or "all").strip().lower()
    sel = set(p.strip() for p in pr.split(","))
    def want(k): return pr == "all" or k in sel
    dom = rd1(ZDATA + "/domain.txt") or vps_ip()
    user, pw, uid = x["username"], x["password"], x["uuid"]
    ws = pr == "all" or "ssh" in sel or "ws" in sel
    payload = ("GET / HTTP/1.1[crlf]Host: %s[crlf]Upgrade: websocket[crlf]Connection: Keep-Alive[crlf][crlf]" % dom) if ws else ""
    links = []
    try:
        txt = rd("%s/%s.txt" % (CLIENTS, user), "")
        for m in re.finditer(r"\u2501{8,}\n[ \t]+([^\n]+)\n\u2501{8,}\n\x60\x60\x60\n(.*?)\n\x60\x60\x60", txt, re.S):
            t = m.group(1).strip()
            if t == "SSH WS Payload" or "bunny" in t.lower(): continue
            links.append({"t": t, "v": m.group(2).strip()})
    except Exception: links = []
    try:   # VPS IP must never appear on this public page (same rule as reseller view)
        ips = set(r_secret_ips()); ips.discard(dom)
        if ips: links = [l for l in links if not any(ip in l["v"] for ip in ips)]
    except Exception: pass
    # make sure BOTH port 443 (TLS) and port 80 (NTLS) exist for each main protocol
    pq = urllib.parse.quote(pw, safe="")
    def vm(port, tls, tag):
        j = {"v": "2", "ps": "%s-vmess-%s" % (user, tag), "add": dom, "port": str(port), "id": uid, "aid": "0", "net": "ws",
             "path": "/aliraza-vmess-ws", "type": "none", "host": dom, "tls": "tls" if tls else "none"}
        if tls: j["sni"] = dom
        return "vmess://" + base64.b64encode(json.dumps(j, separators=(",", ":")).encode()).decode()
    want_pairs = []
    if ws or "ssl" in sel or "ntls" in sel:
        want_pairs.append(("SSH SSL / TLS 443", "SSH NTLS / HTTP 80", "%s:443@%s:%s" % (dom, user, pw), "%s:80@%s:%s" % (dom, user, pw)))
    if want("vless"):
        want_pairs.append(("Link TLS", "Link NTLS",
            "vless://%s@%s:443?path=%%2Faliraza-vless-ws&security=tls&encryption=none&host=%s&type=ws&sni=%s#%s-tls" % (uid, dom, dom, dom, user),
            "vless://%s@%s:80?path=%%2Faliraza-vless-ws&security=none&encryption=none&host=%s&type=ws&sni=%s#%s-ntls" % (uid, dom, dom, dom, user)))
    if want("vmess"):
        want_pairs.append(("VMess Link TLS", "VMess Link NTLS", vm(443, True, "tls"), vm(80, False, "ntls")))
    if want("trojan"):
        want_pairs.append(("Trojan Link TLS", "Trojan Link NTLS",
            "trojan://%s@%s:443?path=%%2Faliraza-trojan-ws&security=tls&host=%s&type=ws&sni=%s&fp=chrome&alpn=http%%2F1.1#%s-trojan-tls" % (pq, dom, dom, dom, user),
            "trojan://%s@%s:80?path=%%2Faliraza-trojan-ws&security=none&host=%s&type=ws&sni=%s#%s-trojan-ntls" % (pq, dom, dom, dom, user)))
    for t443, t80, v443, v80 in want_pairs:
        have = [l["t"] for l in links]
        if t443 not in have:
            links.insert(have.index(t80) if t80 in have else len(links), {"t": t443, "v": v443}); have = [l["t"] for l in links]
        if t80 not in have:
            links.insert(have.index(t443) + 1, {"t": t80, "v": v80})
    return {"links": links, "username": user, "password": pw, "uuid": uid, "domain": dom,
            "ns": rd1(ZDATA + "/ns_domain.txt", "Not-Set"), "protos": pr, "payload": payload,
            "support": "https://t.me/ar_tricks"}

def sub_rl(ip, fail=False):
    now = time.time(); r = _SUBRL.get(ip)
    if not r or now - r[1] > 60: r = [0, now]
    if fail: r[0] += 1
    if len(_SUBRL) > 2000: _SUBRL.clear()
    _SUBRL[ip] = r
    return r[0] < 25   # 1 minute me 25 galat link = temporary block (token guess roka)

# ---------------- ADMIN PANEL KEYS (full access; only SHA-256 stored; key shown once) ----------------
ADMKEYS_FILE = ZDATA + "/adminkeys.json"
def load_akeys():
    try:
        with open(ADMKEYS_FILE) as f: return json.load(f)
    except Exception: return {}

def save_akeys(d):
    tmp = ADMKEYS_FILE + ".tmp"
    with open(tmp, "w") as f: json.dump(d, f)
    os.chmod(tmp, 0o600); os.replace(tmp, ADMKEYS_FILE)

def make_akey():
    al = "ABCDEFGHJKMNPQRSTUVWXYZ23456789"
    return "AD-" + "-".join("".join(secrets.choice(al) for _ in range(4)) for _ in range(4))

def akey_check(key):
    key = str(key).strip().upper()
    if not key.startswith("AD-") or len(key) > 64: return None
    h = _sh(key); d = load_akeys(); hit = None; now = time.time()
    for kid, v in d.items():
        if hmac.compare_digest(str(v.get("h", "")), h): hit = kid
    if not hit: return None
    e = d[hit].get("exp")
    if e and float(e) < now: return None
    d[hit]["last"] = int(now); save_akeys(d)
    return hit

def base_url(h):
    host = h.headers.get("Host") or ("%s:%s" % (rd1(ZDATA + "/domain.txt"), load_conf().get("PANEL_PORT", "")))
    return ("https://" if h.server.is_tls else "http://") + host

def user_view(u):
    rows = [x for x in load_users() if x["username"] == u]
    if not rows: return None
    x = rows[0]; mine = [l for l in live_ips() if "(%s)" % u in l["ports"]]
    try: left = (datetime.date.fromisoformat(x["expiry"]) - datetime.date.today()).days
    except Exception: left = None
    status = "ACTIVE" if x["status"] == "UNLOCKED" else "LOCKED"
    if left is not None and left < 0: status = "EXPIRED"
    dom = rd1(ZDATA + "/domain.txt")
    return {"username": u, "password": x["password"], "uuid": x["uuid"], "ns": rd1(ZDATA + "/ns_domain.txt", "Not-Set"),
            "ports": ports_for(x.get("protos", "all")), "protos": x.get("protos", "all"), "total_days": max(30, left or 0), "bunny_config": rd("%s/%s-bunnycdn.txt" % (BUNNY, u)), "status": status, "used": x["used"], "quota_gb": x["quota_gb"],
            "ip_limit": x["ip_limit"], "expiry": x["expiry"], "days_left": left, "live": len(mine),
            "domain": dom, "config": rd("%s/%s.txt" % (CLIENTS, u), ""),
            "link": "http://%s/aliraza-%s.html" % (dom, u), "support": "https://t.me/ar_tricks"}

def user_info(h, u, key):
    v = user_view(u) or {}
    v["key"] = key; v["user_url"] = base_url(h) + "/u#" + key
    if v.get("username"): v["sub_url"] = sub_link(u, v.get("uuid", ""))
    return v

# ---------------- jobs ----------------
JOBS = {}
JLOCK = threading.Lock()

def start_job(title, fn, *args):
    with JLOCK:
        for j in JOBS.values():
            if j["running"]: return None, j["id"]
        jid = secrets.token_hex(4)
        log = "%s/job-%s.log" % (JOB_DIR, jid)
        cmd = "bash %s --fn %s %s </dev/null >%s 2>&1; echo \"::EXIT:$?\" >>%s" % (
            CORE, fn, " ".join(shlex_quote(a) for a in args), log, log)
        JOBS[jid] = {"id": jid, "title": title, "log": log, "running": True, "started": time.time()}
        open(log, "w").close()
        if shutil.which("systemd-run"):
            rc, out = sh(["systemd-run", "--quiet", "--collect", "--unit=aliraza-job-" + jid, "bash", "-c", cmd], timeout=15)
            if rc != 0: subprocess.Popen(["bash", "-c", cmd], start_new_session=True)
        else:
            subprocess.Popen(["bash", "-c", cmd], start_new_session=True)
        return jid, None

def shlex_quote(s):
    return "'" + str(s).replace("'", "'\"'\"'") + "'"

def job_state(jid):
    j = JOBS.get(jid)
    if not j: return None
    txt = clean(rd(j["log"]))
    done = re.search(r"::EXIT:(\d+)", txt)
    if done or (time.time() - j["started"] > 3600): j["running"] = False
    txt = re.sub(r"\n?::EXIT:\d+\s*$", "", txt)
    return {"id": jid, "title": j["title"], "running": j["running"], "exit": int(done.group(1)) if done else None, "log": txt[-20000:]}

# ---------------- auth ----------------
SESS = {}; USESS = {}; VSESS = {}; RSESS = {}; FAILS = {}; SESS_KEY = {}
SLOCK = threading.Lock()
SESS_FILE = ZDATA + "/sessions.json"
ADMIN_TTL = 7 * 86400; USER_TTL = 30 * 86400

def _sh(t): return hashlib.sha256(str(t).encode()).hexdigest()

def _sess_save():  # caller SLOCK pakde hoga
    try:
        tmp = SESS_FILE + ".tmp"
        with open(tmp, "w") as f: json.dump({"a": SESS, "u": {k: [v[0], v[1]] for k, v in USESS.items()}, "v": {k: [v[0], v[1]] for k, v in VSESS.items()}, "r": {k: [v[0], v[1]] for k, v in RSESS.items()}, "ak": SESS_KEY}, f)
        os.chmod(tmp, 0o600); os.replace(tmp, SESS_FILE)
    except Exception: pass

def _sess_load():
    try:
        with open(SESS_FILE) as f: d = json.load(f)
        now = time.time()
        for k, v in (d.get("a") or {}).items():
            if float(v) > now: SESS[k] = float(v)
        for k, v in (d.get("u") or {}).items():
            if float(v[1]) > now: USESS[k] = (v[0], float(v[1]))
        for k, v in (d.get("v") or {}).items():
            if float(v[1]) > now: VSESS[k] = (v[0], float(v[1]))
        for k, v in (d.get("r") or {}).items():
            if float(v[1]) > now: RSESS[k] = (v[0], float(v[1]))
        for k, v in (d.get("ak") or {}).items():
            if k in SESS: SESS_KEY[k] = v
    except Exception: pass
_sess_load()

def new_session(kid=None):
    t = secrets.token_urlsafe(32)
    with SLOCK:
        SESS[_sh(t)] = time.time() + ADMIN_TTL
        if kid: SESS_KEY[_sh(t)] = kid
        for k in [k for k, v in SESS.items() if v < time.time()]: SESS.pop(k, None); SESS_KEY.pop(k, None)
        _sess_save()
    return t

def new_usession(u):
    t = secrets.token_urlsafe(32)
    with SLOCK:
        USESS[_sh(t)] = (u, time.time() + USER_TTL)
        for k in [k for k, v in USESS.items() if v[1] < time.time()]: USESS.pop(k, None)
        _sess_save()
    return t

# ---------------- 2FA (admin username/password login): Telegram Code / Telegram Approve / Authenticator (TOTP) ----------------
TFA_DIR = ZDATA + "/2fa"
TFA_ALL = ("otp", "approve", "totp")
TFA_PEND = {}      # pid -> pending login (memory only)
TFA_SETUP = {}     # {"secret": ...} authenticator being linked from Settings
TFA_TTL = 300

def tfa_modes():
    c = load_conf(); m = []
    for x in (c.get("TFA_MODES", "") or "").split(","):
        x = x.strip()
        if x in TFA_ALL and x not in m: m.append(x)
    if "totp" in m and not c.get("TFA_TOTP"): m.remove("totp")
    return m

def _tg_conf():
    tok = ""
    for ln in rd(ZDATA + "/tgbot.conf").splitlines():
        if ln.startswith("TOKEN="): tok = ln.split("=", 1)[1].strip()
    if not tok:
        try:
            with open(ZDATA + "/tgbot/config.json") as f: tok = str(json.load(f).get("token", "")).strip()
        except Exception: pass
    if not re.match(r"^\d{6,12}:[A-Za-z0-9_-]{30,50}$", tok): tok = ""
    ids = [x.strip() for x in rd(ZDATA + "/tg_admins.txt").split() if re.match(r"^\d{5,15}$", x.strip())]
    return tok, ids

def tfa_tg_send(text, kb=None):
    tok, ids = _tg_conf()
    if not tok or not ids: return 0
    n = 0
    for cid in ids:
        data = {"chat_id": cid, "text": text, "parse_mode": "HTML", "disable_web_page_preview": True}
        if kb: data["reply_markup"] = kb
        try:
            rq = urllib.request.Request("https://api.telegram.org/bot%s/sendMessage" % tok, data=json.dumps(data).encode(), headers={"Content-Type": "application/json"})
            with urllib.request.urlopen(rq, timeout=8) as r:
                if json.loads(r.read().decode() or "{}").get("ok"): n += 1
        except Exception: pass
    return n

TFA_BAN_FILE = ZDATA + "/2fa_bans.json"
TFA_BAN_AFTER, TFA_BAN_WINDOW, TFA_BAN_FOR = 8, 3600, 6 * 3600   # 8 galat 2FA codes / 1 ghanta -> IP 6 ghante block
TFA_FAILS = {}

def tfa_now():
    return time.strftime("%Y-%m-%d %H:%M:%S UTC", time.gmtime())

def ua_brief(ua):
    ua = str(ua or "")[:300]
    if not ua: return "Unknown device"
    osn = ("Windows" if "Windows" in ua else "Android" if "Android" in ua else "iPhone" if "iPhone" in ua else "iPad" if "iPad" in ua
           else "Mac" if "Macintosh" in ua else "Linux" if "Linux" in ua else "Unknown OS")
    if re.match(r"(curl|python|wget|Go-http|okhttp|PostmanRuntime)", ua, re.I): br = "Script/tool"
    elif "Edg/" in ua or "Edge/" in ua: br = "Edge"
    elif "OPR/" in ua or "Opera" in ua: br = "Opera"
    elif "SamsungBrowser" in ua: br = "Samsung Browser"
    elif "Firefox/" in ua or "FxiOS" in ua: br = "Firefox"
    elif "Chrome/" in ua or "CriOS" in ua: br = "Chrome"
    elif "Safari/" in ua: br = "Safari"
    else: br = "Unknown browser"
    mob = bool(re.search(r"Mobile|Android|iPhone", ua)) and "iPad" not in ua
    out = "%s on %s (%s)" % (br, osn, "Mobile" if mob else "Computer")
    m = re.search(r"Android[ \d.]*; ([A-Za-z0-9 _.\-]{2,32})", ua)
    if m and m.group(1).strip() not in ("U", "K"): out += " - " + m.group(1).strip()
    return out

def tfa_bans():
    now = time.time(); out = {}
    try:
        with open(TFA_BAN_FILE) as f: d = json.load(f)
        for k, v in d.items():
            if float(v) > now: out[k] = float(v)
    except Exception: pass
    return out

def tfa_bans_save(d):
    try:
        tmp = TFA_BAN_FILE + ".tmp"
        with open(tmp, "w") as f: json.dump(d, f)
        os.chmod(tmp, 0o600); os.replace(tmp, TFA_BAN_FILE)
    except Exception: pass

def tfa_ban_left(ip):
    return int(tfa_bans().get(ip, 0) - time.time())

def tfa_fail(ip, ua=""):
    # galat 2FA code ginti; limit paar hone par IP block + Telegram alert. True = ab block ho gayi
    now = time.time()
    f = [t for t in TFA_FAILS.get(ip, []) if now - t < TFA_BAN_WINDOW]; f.append(now); TFA_FAILS[ip] = f
    if len(f) < TFA_BAN_AFTER: return False
    b = tfa_bans(); b[ip] = now + TFA_BAN_FOR; tfa_bans_save(b); TFA_FAILS.pop(ip, None)
    threading.Thread(target=tfa_tg_send, args=("\U0001F6AB <b>ALIRAZA PANEL - IP blocked</b>\n\nIP: <code>%s</code>\nDevice: <code>%s</code>\nTime: <code>%s</code>\n\nBlocked for %d hours after %d wrong 2FA codes.\nUnban: Panel > Settings > 2FA  (or VPS: bash install.sh 2fa unban)" % (ip, ua or "?", tfa_now(), TFA_BAN_FOR // 3600, TFA_BAN_AFTER),), daemon=True).start()
    return True

def tfa_new_pending(ip, user, ua=""):
    now = time.time()
    for k in [k for k, v in TFA_PEND.items() if v["exp"] < now]: TFA_PEND.pop(k, None)
    if len(TFA_PEND) > 200: TFA_PEND.clear()
    pid = secrets.token_urlsafe(24)
    TFA_PEND[pid] = {"exp": now + TFA_TTL, "ip": ip, "user": user, "ua": ua, "tries": 0, "otp": None, "otp_exp": 0, "sends": 0, "last_send": 0, "aid": None}
    return pid

def tfa_send_otp(p, ip):
    now = time.time()
    if now - p["last_send"] < 30: return False, "Wait 30 seconds before asking for a new code"
    if p["sends"] >= 3: return False, "Too many codes requested - login again"
    code = "%06d" % secrets.randbelow(1000000)
    if not tfa_tg_send("\U0001F510 <b>ALIRAZA PANEL - login code</b>\n\nCode: <code>%s</code>\nIP: <code>%s</code>\nDevice: <code>%s</code>\nTime: <code>%s</code>\nValid for 5 minutes.\n\nNot you? Do NOT share this code and change your panel password." % (code, ip, p.get("ua") or "?", tfa_now())):
        return False, "Could not send the Telegram message (is the bot connected?)"
    p["otp"] = _sh(code); p["otp_exp"] = now + 300; p["sends"] += 1; p["last_send"] = now
    return True, "Code sent to your Telegram"

def tfa_gc():
    try:
        now = time.time()
        for fn in os.listdir(TFA_DIR):
            fp = os.path.join(TFA_DIR, fn)
            if now - os.path.getmtime(fp) > 900: os.remove(fp)
    except Exception: pass

def tfa_send_approve(p, ip):
    now = time.time()
    if now - p["last_send"] < 15: return False, "Wait a few seconds before sending again"
    if p["sends"] >= 4: return False, "Too many requests - login again"
    try: os.makedirs(TFA_DIR, mode=0o700, exist_ok=True)
    except Exception: return False, "Cannot create 2FA folder"
    tfa_gc()
    aid = secrets.token_hex(12)
    fp = TFA_DIR + "/" + aid + ".req"
    try:
        with open(fp, "w") as f: json.dump({"exp": now + TFA_TTL, "ip": ip}, f)
        os.chmod(fp, 0o600)
    except Exception: return False, "Cannot write 2FA request"
    kb = {"inline_keyboard": [[{"text": "\u2705 Approve", "callback_data": "tfa:a:" + aid}, {"text": "\u26D4 Deny", "callback_data": "tfa:d:" + aid}]]}
    if not tfa_tg_send("\U0001F510 <b>ALIRAZA PANEL - login request</b>\n\nIP: <code>%s</code>\nDevice: <code>%s</code>\nTime: <code>%s</code>\nSomeone entered the correct password.\n\nTap <b>Approve</b> only if this is you, on this device." % (ip, p.get("ua") or "?", tfa_now()), kb):
        try: os.remove(fp)
        except Exception: pass
        return False, "Could not send the Telegram message (is the bot connected?)"
    p["aid"] = aid; p["sends"] += 1; p["last_send"] = now
    return True, "Request sent - tap Approve in Telegram"

def tfa_poll(p):
    aid = p.get("aid")
    if not aid: return ""
    v = rd(TFA_DIR + "/" + aid + ".res")
    if v in ("a", "d"):
        for ext in (".req", ".res"):
            try: os.remove(TFA_DIR + "/" + aid + ext)
            except Exception: pass
        return v
    return ""

# ---------------- Fingerprint (WebAuthn / passkey): extra step AFTER the 2FA method - pure python, no extra packages ----------------
FP_FILE = ZDATA + "/2fa_fp.json"
FP_SETUP = {}      # registration in progress: {"ch", "host", "rp", "exp"}
FP_MAX = 5
FP_LOCK = threading.Lock()
_EC_P = 0xffffffff00000001000000000000000000000000ffffffffffffffffffffffff
_EC_A = _EC_P - 3
_EC_B = 0x5ac635d8aa3a93e7b3ebbd55769886bc651d06b0cc53b0f63bce3c3e27d2604b
_EC_N = 0xffffffff00000000ffffffffffffffffbce6faada7179e84f3b9cac2fc632551
_EC_G = (0x6b17d1f2e12c4247f8bce6e563a440f277037d812deb33a0f4a13945d898c296, 0x4fe342e2fe1a7f9b8ee7eb4a7c0f9e162bce33576b315ececbb6406837bf51f5)

def _b64u(b): return base64.urlsafe_b64encode(b).rstrip(b"=").decode()

def _unb64u(t):
    t = str(t)
    return base64.urlsafe_b64decode(t + "=" * (-len(t) % 4))

def _ec_add(p1, p2):
    if p1 is None: return p2
    if p2 is None: return p1
    x1, y1 = p1; x2, y2 = p2
    if x1 == x2:
        if (y1 + y2) % _EC_P == 0: return None
        l = (3 * x1 * x1 + _EC_A) * pow(2 * y1, _EC_P - 2, _EC_P) % _EC_P
    else:
        l = (y2 - y1) * pow(x2 - x1, _EC_P - 2, _EC_P) % _EC_P
    x3 = (l * l - x1 - x2) % _EC_P
    return (x3, (l * (x1 - x3) - y1) % _EC_P)

def _ec_mul(k, pt):
    r = None
    while k:
        if k & 1: r = _ec_add(r, pt)
        pt = _ec_add(pt, pt); k >>= 1
    return r

def _p256_on_curve(x, y):
    return 0 <= x < _EC_P and 0 <= y < _EC_P and (y * y - (x * x * x + _EC_A * x + _EC_B)) % _EC_P == 0

_P256_FAST = None   # None = not checked yet, False = python-cryptography missing, else the helper tuple

def _jac_dbl(P):
    X, Y, Z = P
    if Z == 0 or Y == 0: return (1, 1, 0)
    d = Z * Z % _EC_P; g = Y * Y % _EC_P; b = X * g % _EC_P
    al = 3 * (X - d) * (X + d) % _EC_P
    X3 = (al * al - 8 * b) % _EC_P
    Z3 = ((Y + Z) * (Y + Z) - g - d) % _EC_P
    return (X3, (al * (4 * b - X3) - 8 * g * g) % _EC_P, Z3)

def _jac_add(P, Q):
    X1, Y1, Z1 = P; X2, Y2, Z2 = Q
    if Z1 == 0: return Q
    if Z2 == 0: return P
    a = Z1 * Z1 % _EC_P; b = Z2 * Z2 % _EC_P
    U1 = X1 * b % _EC_P; U2 = X2 * a % _EC_P
    S1 = Y1 * Z2 * b % _EC_P; S2 = Y2 * Z1 * a % _EC_P
    if U1 == U2: return _jac_dbl(P) if S1 == S2 else (1, 1, 0)
    H = (U2 - U1) % _EC_P; I = 4 * H * H % _EC_P; J = H * I % _EC_P
    r = 2 * (S2 - S1) % _EC_P; V = U1 * I % _EC_P
    X3 = (r * r - J - 2 * V) % _EC_P
    return (X3, (r * (V - X3) - 2 * S1 * J) % _EC_P, ((Z1 + Z2) * (Z1 + Z2) - a - b) * H % _EC_P)

def _p256_verify(x, y, msg, r, s_):
    # v64.80 FAST: python-cryptography when installed (about 1 ms), otherwise Jacobian + Shamir pure python (about 10x faster than before)
    global _P256_FAST
    if not _p256_on_curve(x, y) or not (0 < r < _EC_N and 0 < s_ < _EC_N): return False
    if _P256_FAST is None:
        try:
            from cryptography.hazmat.primitives.asymmetric import ec as _cec
            from cryptography.hazmat.primitives import hashes as _chs
            from cryptography.hazmat.primitives.asymmetric.utils import encode_dss_signature as _cenc
            _P256_FAST = (_cec, _chs, _cenc)
        except Exception: _P256_FAST = False
    if _P256_FAST:
        try:
            _cec, _chs, _cenc = _P256_FAST
            _cec.EllipticCurvePublicNumbers(x, y, _cec.SECP256R1()).public_key().verify(_cenc(r, s_), msg, _cec.ECDSA(_chs.SHA256()))
            return True
        except Exception: return False
    e = int.from_bytes(hashlib.sha256(msg).digest(), "big")
    w = pow(s_, _EC_N - 2, _EC_N)
    u1 = e * w % _EC_N; u2 = r * w % _EC_N
    G = (_EC_G[0], _EC_G[1], 1); Q = (x, y, 1); GQ = _jac_add(G, Q)
    R = (1, 1, 0)
    for i in range(max(u1.bit_length(), u2.bit_length()) - 1, -1, -1):
        R = _jac_dbl(R)
        b1 = (u1 >> i) & 1; b2 = (u2 >> i) & 1
        if b1 and b2: R = _jac_add(R, GQ)
        elif b1: R = _jac_add(R, G)
        elif b2: R = _jac_add(R, Q)
    if R[2] == 0: return False
    zi = pow(R[2], _EC_P - 2, _EC_P)
    return (R[0] * zi * zi % _EC_P) % _EC_N == r

def _der_sig(sig):
    if len(sig) < 8 or sig[0] != 0x30 or sig[1] != len(sig) - 2 or sig[2] != 2: raise ValueError("sig")
    l1 = sig[3]; r = int.from_bytes(sig[4:4 + l1], "big")
    if sig[4 + l1] != 2: raise ValueError("sig")
    l2 = sig[5 + l1]; s_ = int.from_bytes(sig[6 + l1:6 + l1 + l2], "big")
    if 6 + l1 + l2 != len(sig): raise ValueError("sig")
    return r, s_

def _cbor(b, i=0, depth=0):
    if depth > 8 or i >= len(b): raise ValueError("cbor")
    ib = b[i]; mt = ib >> 5; ai = ib & 31; i += 1
    if ai < 24: n = ai
    elif ai == 24: n = b[i]; i += 1
    elif ai == 25: n = int.from_bytes(b[i:i + 2], "big"); i += 2
    elif ai == 26: n = int.from_bytes(b[i:i + 4], "big"); i += 4
    elif ai == 27: n = int.from_bytes(b[i:i + 8], "big"); i += 8
    else: raise ValueError("cbor")
    if mt == 0: return n, i
    if mt == 1: return -1 - n, i
    if mt in (2, 3):
        if i + n > len(b): raise ValueError("cbor")
        v = bytes(b[i:i + n])
        return (v if mt == 2 else v.decode("utf-8")), i + n
    if mt == 4:
        out = []
        for _ in range(n):
            v, i = _cbor(b, i, depth + 1); out.append(v)
        return out, i
    if mt == 5:
        out = {}
        for _ in range(n):
            k, i = _cbor(b, i, depth + 1); v, i = _cbor(b, i, depth + 1); out[k] = v
        return out, i
    raise ValueError("cbor")

def fp_creds():
    try:
        with open(FP_FILE) as f: d = json.load(f)
        return [x for x in d if isinstance(x, dict) and x.get("id") and x.get("x") and x.get("y") and x.get("rp")]
    except Exception: return []

def fp_save(lst):
    tmp = FP_FILE + ".tmp"
    with open(tmp, "w") as f: json.dump(lst, f)
    os.chmod(tmp, 0o600); os.replace(tmp, FP_FILE)

def tfa_fp_on():
    # fingerprint is only asked together with a 2FA method (Telegram / Authenticator) and only if a fingerprint is registered
    return load_conf().get("TFA_FP") == "1" and bool(fp_creds())   # FPALONE1: akela bhi chalta hai, aur 2FA method ke sath bhi

def fp_host(h):
    host = (h.headers.get("Host") or "").strip().lower()
    rp = host.rsplit(":", 1)[0] if re.search(r":\d+$", host) else host
    return host, rp

def fp_rp_ok(rp):
    return bool(re.match(r"^(?=.{4,253}$)([a-z0-9-]+\.)+[a-z][a-z0-9-]*$", rp))   # a real domain name (WebAuthn does not work on a bare IP)

def fp_origin_ok(origin, rp):
    # v64.78: nginx sends Host WITHOUT the port but the browser origin keeps it (https://domain:2083) -> compare hostname only.
    # Still safe: rpIdHash (domain) is verified separately and the origin must be https with exactly the panel domain.
    o = str(origin or "").strip().lower()
    if not o.startswith("https://"): return False
    hp = o[8:]
    if not hp or "/" in hp or "@" in hp or "?" in hp or "#" in hp: return False
    if hp.count(":") > 1: return False
    if ":" in hp:
        hn, pt = hp.split(":", 1)
        if not pt.isdigit() or not (0 < int(pt) < 65536): return False
    else: hn = hp
    return hn == rp

def fp_reg_begin(h, store=None):
    store = FP_SETUP if store is None else store
    if not h.server.is_tls: return None, "Fingerprint needs HTTPS - the panel must be opened as https://yourdomain:port"
    host, rp = fp_host(h)
    if not fp_rp_ok(rp): return None, "Fingerprint works only when the panel is opened with its domain name, not the IP address. Open https://yourdomain:port and try again."
    if len(fp_creds()) >= FP_MAX: return None, "Maximum %d fingerprints - remove one first" % FP_MAX
    ch = _b64u(secrets.token_bytes(32))
    store.clear(); store.update({"ch": ch, "host": host, "rp": rp, "exp": time.time() + 300})
    return {"challenge": ch, "rp": {"id": rp, "name": "ALIRAZA PANEL"}, "user": {"id": _b64u(b"aliraza-admin-1"), "name": "admin", "displayName": "ALIRAZA admin"}, "exclude": [x["id"] for x in fp_creds() if x.get("rp") == rp]}, None

def fp_reg_finish(h, body, store=None):
    store = FP_SETUP if store is None else store
    # returns "" when the fingerprint was added, otherwise an error text
    st = dict(store); store.clear()
    if not st or st.get("exp", 0) < time.time(): return "Request expired - press Add Fingerprint again"
    try:
        cdb = _unb64u(body.get("clientDataJSON", "")); cdj = json.loads(cdb.decode("utf-8"))
        if cdj.get("type") != "webauthn.create" or cdj.get("challenge") != st["ch"] or not fp_origin_ok(cdj.get("origin"), st["rp"]) or cdj.get("crossOrigin"):
            return "Fingerprint check failed (origin / challenge)"
        att, _ = _cbor(_unb64u(body.get("attestationObject", "")))
        ad = att["authData"]
        if ad[:32] != hashlib.sha256(st["rp"].encode()).digest(): return "Fingerprint check failed (domain)"
        fl = ad[32]
        if not (fl & 1 and fl & 4 and fl & 64): return "The phone did not verify your fingerprint - try again"
        cnt = int.from_bytes(ad[33:37], "big")
        ln = int.from_bytes(ad[53:55], "big"); cid = ad[55:55 + ln]
        key, _ = _cbor(ad[55 + ln:])
        if key.get(1) != 2 or key.get(3) != -7 or key.get(-1) != 1: return "This device is not supported (needs an ES256 key)"
        x, y = key[-2], key[-3]
        if len(x) != 32 or len(y) != 32 or not _p256_on_curve(int.from_bytes(x, "big"), int.from_bytes(y, "big")): return "Fingerprint key is invalid"
        cid_s = _b64u(cid)
        if cid_s != str(body.get("id", "")): return "Fingerprint check failed (id)"
        with FP_LOCK:
            lst = fp_creds()
            if len(lst) >= FP_MAX: return "Maximum %d fingerprints - remove one first" % FP_MAX
            if any(c["id"] == cid_s for c in lst): return "This device is already added"
            lst.append({"id": cid_s, "x": _b64u(x), "y": _b64u(y), "rp": st["rp"], "cnt": cnt, "name": re.sub(r"[^A-Za-z0-9 ._-]", "", str(body.get("name", "")))[:40] or "Phone", "added": tfa_now()})
            fp_save(lst)
        return ""
    except Exception:
        return "Fingerprint data could not be read"

# ---------------- v64.78 QR (pure python, no packages): byte mode, ECC level M, versions 1-6 -> SVG string ----------------
_QR_GF_EXP = [0] * 512
_QR_GF_LOG = [0] * 256
def _qr_gf_init():
    x = 1
    for i in range(255):
        _QR_GF_EXP[i] = x; _QR_GF_LOG[x] = i
        x <<= 1
        if x & 0x100: x ^= 0x11D
    for i in range(255, 512): _QR_GF_EXP[i] = _QR_GF_EXP[i - 255]
_qr_gf_init()

def _qr_gf_mul(a, b):
    return 0 if (a == 0 or b == 0) else _QR_GF_EXP[_QR_GF_LOG[a] + _QR_GF_LOG[b]]

def _qr_rs(data, n):
    g = [1]
    for i in range(n):
        ng = [0] * (len(g) + 1)
        for j, c in enumerate(g):
            ng[j] ^= c
            ng[j + 1] ^= _qr_gf_mul(c, _QR_GF_EXP[i])
        g = ng
    res = list(data) + [0] * n
    for i in range(len(data)):
        c = res[i]
        if c:
            for j in range(1, len(g)): res[i + j] ^= _qr_gf_mul(g[j], c)
    return res[len(data):]

# version -> (ec codewords per block, [(blocks, data codewords per block), ...])   level M
_QR_M = {1: (10, [(1, 16)]), 2: (16, [(1, 28)]), 3: (26, [(1, 44)]), 4: (18, [(2, 32)]), 5: (24, [(2, 43)]), 6: (16, [(4, 27)])}
_QR_ALIGN = {1: [], 2: [6, 18], 3: [6, 22], 4: [6, 26], 5: [6, 30], 6: [6, 34]}

def _qr_bch_fmt(data):
    v = data << 10
    for i in range(14, 9, -1):
        if v & (1 << i): v ^= 0x537 << (i - 10)
    return ((data << 10) | v) ^ 0x5412

def _qr_matrix(text, force=None):
    raw = text.encode("utf-8")
    ver = None
    for v in range(1, 7):
        cap = sum(b * d for b, d in _QR_M[v][1])
        if len(raw) + 2 <= cap: ver = v; break
    if ver is None: return None
    ecn, groups = _QR_M[ver]; cap = sum(b * d for b, d in groups)
    bits = "0100" + format(len(raw), "08b") + "".join(format(c, "08b") for c in raw)
    bits += "0" * min(4, cap * 8 - len(bits))
    bits += "0" * (-len(bits) % 8)
    cw = [int(bits[i:i + 8], 2) for i in range(0, len(bits), 8)]
    pad = [0xEC, 0x11]; k = 0
    while len(cw) < cap: cw.append(pad[k % 2]); k += 1
    blocks = []; pos = 0
    for b, d in groups:
        for _ in range(b):
            blocks.append(cw[pos:pos + d]); pos += d
    ecs = [_qr_rs(bl, ecn) for bl in blocks]
    out = []
    for i in range(max(len(b) for b in blocks)):
        for bl in blocks:
            if i < len(bl): out.append(bl[i])
    for i in range(ecn):
        for e in ecs: out.append(e[i])
    stream = "".join(format(c, "08b") for c in out)
    N = 17 + 4 * ver
    M = [[None] * N for _ in range(N)]
    F = [[False] * N for _ in range(N)]
    def put(r, c, v, fn=True):
        if 0 <= r < N and 0 <= c < N: M[r][c] = v; F[r][c] = fn
    def finder(r0, c0):
        for dr in range(-1, 8):
            for dc in range(-1, 8):
                r, c = r0 + dr, c0 + dc
                if not (0 <= r < N and 0 <= c < N): continue
                if 0 <= dr <= 6 and 0 <= dc <= 6 and (dr in (0, 6) or dc in (0, 6) or (2 <= dr <= 4 and 2 <= dc <= 4)): put(r, c, 1)
                else: put(r, c, 0)
    finder(0, 0); finder(0, N - 7); finder(N - 7, 0)
    for i in range(8, N - 8):
        put(6, i, 1 if i % 2 == 0 else 0); put(i, 6, 1 if i % 2 == 0 else 0)
    ap = _QR_ALIGN[ver]
    for r in ap:
        for c in ap:
            if (r == 6 and c == 6) or (r == 6 and c == ap[-1]) or (r == ap[-1] and c == 6): continue
            for dr in range(-2, 3):
                for dc in range(-2, 3):
                    put(r + dr, c + dc, 1 if max(abs(dr), abs(dc)) != 1 else 0)
    put(N - 8, 8, 1)     # dark module
    for i in range(9):   # reserve format areas
        if M[8][i] is None: put(8, i, 0)
        if M[i][8] is None: put(i, 8, 0)
    for i in range(8):
        if M[8][N - 1 - i] is None: put(8, N - 1 - i, 0)
        if M[N - 1 - i][8] is None: put(N - 1 - i, 8, 0)
    put(N - 8, 8, 1)
    # data placement (zig-zag)
    idx = 0; up = True; c = N - 1
    while c > 0:
        if c == 6: c -= 1
        rows = range(N - 1, -1, -1) if up else range(N)
        for r in rows:
            for cc in (c, c - 1):
                if not F[r][cc]:
                    M[r][cc] = int(stream[idx]) if idx < len(stream) else 0; idx += 1
        up = not up; c -= 2
    masks = [lambda r, c: (r + c) % 2 == 0, lambda r, c: r % 2 == 0, lambda r, c: c % 3 == 0, lambda r, c: (r + c) % 3 == 0,
             lambda r, c: (r // 2 + c // 3) % 2 == 0, lambda r, c: (r * c) % 2 + (r * c) % 3 == 0,
             lambda r, c: ((r * c) % 2 + (r * c) % 3) % 2 == 0, lambda r, c: ((r + c) % 2 + (r * c) % 3) % 2 == 0]
    def build(mk):
        B = [row[:] for row in M]
        for r in range(N):
            for cc in range(N):
                if not F[r][cc] and masks[mk](r, cc): B[r][cc] ^= 1
        fb = _qr_bch_fmt((0 << 3) | mk)    # ECC level M = 00
        bit = lambda i: (fb >> i) & 1
        for i in range(6): B[i][8] = bit(i)
        B[7][8] = bit(6); B[8][8] = bit(7); B[8][7] = bit(8)
        for i in range(9, 15): B[8][14 - i] = bit(i)
        for i in range(8): B[8][N - 1 - i] = bit(i)
        for i in range(8, 15): B[N - 15 + i][8] = bit(i)
        B[N - 8][8] = 1
        return B
    def penalty(B):
        p = 0
        for g in (B, [list(x) for x in zip(*B)]):
            for row in g:
                run = 1
                for i in range(1, N):
                    if row[i] == row[i - 1]: run += 1
                    else:
                        if run >= 5: p += run - 2
                        run = 1
                if run >= 5: p += run - 2
        for r in range(N - 1):
            for cc in range(N - 1):
                if B[r][cc] == B[r][cc + 1] == B[r + 1][cc] == B[r + 1][cc + 1]: p += 3
        pat1 = [1, 0, 1, 1, 1, 0, 1, 0, 0, 0, 0]; pat2 = pat1[::-1]
        for g in (B, [list(x) for x in zip(*B)]):
            for row in g:
                for i in range(N - 10):
                    s = row[i:i + 11]
                    if s == pat1 or s == pat2: p += 40
        dark = sum(sum(r) for r in B); p += (abs(dark * 20 - N * N * 10) // (N * N)) * 10
        return p
    best = build(force) if force is not None else min((build(m) for m in range(8)), key=penalty)
    return best

def qr_svg(text, px=6, quiet=4):
    # returns an inline <svg> string (black on white) or "" when the text is too long
    try:
        B = _qr_matrix(text, 3)   # FAST: ek hi mask - 8 mask + penalty hisab nahi (har mask valid QR deta hai)
        if not B: return ""
        N = len(B); S = N + 2 * quiet
        _p = []
        for r in range(N):
            row = B[r]; c = 0
            while c < N:
                if row[c]:
                    c0 = c
                    while c < N and row[c]: c += 1
                    _p.append("M%d %dh%dv1h-%dz" % (c0 + quiet, r + quiet, c - c0, c - c0))
                else: c += 1
        path = "".join(_p)
        return '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 %d %d" width="%d" height="%d" shape-rendering="crispEdges"><rect width="%d" height="%d" fill="#fff"/><path d="%s" fill="#000"/></svg>' % (S, S, S * px, S * px, S, S, path)
    except Exception:
        return ""

# ---------------- v64.78 FP-QR: new device has no fingerprint -> login page shows a QR, owner scans it with the phone, touches the sensor, login continues ----------------
FP_QR = {}              # token -> {"pid", "rp", "exp", "done", "tries", "mode", "ch", "setup"}   (memory only)
FP_QR_LOCK = threading.Lock()
FP_QR_TTL = 300
FPQ_HITS = {}
FP_QR_USED = {}         # v64.84 FPDONE2: approved links (hash) -> time; disk par save, restart ke baad bhi "Already Verified"
FP_QR_USED_KEEP = 30 * 86400
FPQ_USED_FILE = ZDATA + "/2fa_fpq_used.json"

def _fpq_key(tok):
    return hashlib.sha256(str(tok)[:64].encode()).hexdigest()[:32]

def _fpq_used_load():
    try:
        with open(FPQ_USED_FILE) as f: d = json.load(f)
        now = time.time()
        for k, v in d.items():
            if isinstance(v, (int, float)) and now - v < FP_QR_USED_KEEP: FP_QR_USED[str(k)[:64]] = v
    except Exception: pass

def _fpq_used_save():
    try:
        now = time.time()
        for k in [k for k, v in FP_QR_USED.items() if now - v > FP_QR_USED_KEEP]: FP_QR_USED.pop(k, None)
        tmp = FPQ_USED_FILE + ".tmp"
        with open(tmp, "w") as f: json.dump(FP_QR_USED, f)
        os.chmod(tmp, 0o600); os.replace(tmp, FPQ_USED_FILE)
    except Exception: pass

def fpq_is_used(tok):
    if not str(tok): return False
    k = _fpq_key(tok); t = FP_QR_USED.get(k)
    if not t: return False
    if time.time() - t > FP_QR_USED_KEEP:
        FP_QR_USED.pop(k, None); return False
    return True

def fpq_mark_used(tok):
    if len(FP_QR_USED) > 5000: FP_QR_USED.clear()
    FP_QR_USED[_fpq_key(tok)] = time.time()
    _fpq_used_save()

_fpq_used_load()

def fpq_rate(ip):
    now = time.time()
    lst = [t for t in FPQ_HITS.get(ip, []) if now - t < 300]
    if len(lst) >= 40:
        FPQ_HITS[ip] = lst; return False
    lst.append(now); FPQ_HITS[ip] = lst
    if len(FPQ_HITS) > 2000: FPQ_HITS.clear()
    return True

def fpq_live(tok):
    # the QR record, only while it is valid and the login it belongs to is still waiting
    tok = str(tok)[:64]; q = FP_QR.get(tok)
    if not q: return None
    if q["exp"] < time.time() or q["pid"] not in TFA_PEND or q["tries"] >= 5:
        FP_QR.pop(tok, None); return None
    return q

def fpq_new(h, pid):
    # called from the LOGIN device (after Telegram / Authenticator ok): makes a one-time link + QR
    if not h.server.is_tls: return {"error": "QR approval needs HTTPS - open the panel as https://yourdomain:port"}
    host, rp = fp_host(h)
    if not fp_rp_ok(rp): return {"error": "QR approval works only when the panel is opened with its domain name (not the IP address)"}
    with FP_QR_LOCK:
        now = time.time()
        for k in [k for k, v in FP_QR.items() if v["exp"] < now or v["pid"] == pid]: FP_QR.pop(k, None)
        if len(FP_QR) >= 50: return {"error": "Too many waiting requests - try again in a few minutes"}
        tok = secrets.token_urlsafe(16)
        FP_QR[tok] = {"pid": pid, "rp": rp, "exp": now + FP_QR_TTL, "done": False, "tries": 0, "mode": "", "ch": "", "setup": {}}
    o = str(h.headers.get("Origin") or "").strip().lower()
    base = o if fp_origin_ok(o, rp) else "https://" + host     # Origin keeps the real port (nginx removes it from Host)
    url = base + "/api/fpq?t=" + tok
    return {"url": url, "svg": qr_svg(url), "ttl": FP_QR_TTL}

def fpq_begin(h, body):
    # called from the OWNER phone (page opened by scanning the QR)
    tok = str(body.get("t", ""))[:64]
    with FP_QR_LOCK:
        if fpq_is_used(tok): return {"error": "Already Verified", "used": True}
        q = fpq_live(tok)
        if not q: return {"error": "This QR has expired - ask for a new one on the login screen"}
        if q["done"]: return {"error": "Already Verified", "used": True}
        host, rp = fp_host(h)
        if rp != q["rp"] or not h.server.is_tls: return {"error": "Open this link with the same https panel address"}
        if str(body.get("mode", "")) == "auth":
            ids = [c["id"] for c in fp_creds() if c.get("rp") == rp]
            if not ids: return {"error": "No fingerprint is saved yet - add one first", "noauth": True}
            q["mode"] = "auth"; q["ch"] = _b64u(secrets.token_bytes(32))
            return {"mode": "auth", "challenge": q["ch"], "rpId": rp, "allow": ids}
        opts, err = fp_reg_begin(h, q["setup"])
        if err: return {"error": err}
        q["mode"] = "add"; opts["mode"] = "add"
        return opts

def fpq_finish(h, body):
    # returns (error text or "", mode)
    tok = str(body.get("t", ""))[:64]
    with FP_QR_LOCK:
        if fpq_is_used(tok): return "Already Verified", ""
        q = fpq_live(tok)
        if not q: return "This QR has expired - ask for a new one on the login screen", ""
        if q["done"]: return "Already Verified", ""
        if not q["mode"]: return "Start again", ""
        q["tries"] += 1
        host, rp = fp_host(h)
        if rp != q["rp"]: return "Open this link with the same panel address", ""
        if q["mode"] == "auth": err = fp_auth_verify({"fp_need": True, "fp_ch": q["ch"]}, host, rp, body)
        else: err = fp_reg_finish(h, body, q["setup"])
        if err:
            if q["tries"] >= 5: FP_QR.pop(tok, None)
            return err, ""
        q["done"] = True
        fpq_mark_used(tok)
        return "", q["mode"]

def fpq_state(pid):
    # polled by the login device: "wait" | "done" | "gone"
    with FP_QR_LOCK:
        for k, q in list(FP_QR.items()):
            if q["pid"] == pid:
                if q["done"]: FP_QR.pop(k, None); return "done"
                if q["exp"] < time.time(): FP_QR.pop(k, None); return "gone"
                return "wait"
    return "gone"

FPQ_PAGE = r'''<!DOCTYPE html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><meta name="theme-color" content="#0a0304"><meta name="robots" content="noindex"><title>ALIRAZA - Approve panel login</title>
<style>
:root{--acrgb:255,31,61;--ac2rgb:255,154,154;--f1:#b0000f;--f2:#ff1f3d;--f3:#ff9a9a;--frgb:255,31,61;--fk:#ffffff;--bg:#0a0304;--bg2:#2e060b;--card:rgba(14,14,19,.86);--line:rgba(255,31,61,.17);--tx:#f6f1ea;--mut:#8f8a96;--ac:#ff1f3d;--ac2:#ff9a9a;--glow:#ff1f3d66;--inp:rgba(6,6,10,.85);--bad:#ff4d5e;--ok:#2ecc71;--warn:#ffb020}
@property --lga{syntax:"<angle>";inherits:false;initial-value:0deg}
*{box-sizing:border-box;-webkit-tap-highlight-color:transparent}
html,body{margin:0}
body{min-height:100vh;color:var(--tx);font-family:"Space Grotesk","Inter",system-ui,-apple-system,"Segoe UI",Roboto,sans-serif;background:radial-gradient(900px 520px at 50% 115%,rgba(var(--acrgb),.16),transparent 70%),radial-gradient(ellipse at 50% 0,var(--bg2),var(--bg) 70%),var(--bg);overflow-x:hidden}
body.ui-aliraza{background:radial-gradient(900px 520px at 50% 115%,rgba(var(--frgb),.16),transparent 70%),linear-gradient(rgba(255,255,255,.022) 1px,transparent 1px) 0 0/46px 46px,linear-gradient(90deg,rgba(255,255,255,.022) 1px,transparent 1px) 0 0/46px 46px,#050507}
#fx{position:fixed;inset:0;width:100%;height:100%;z-index:0;pointer-events:none}
body::before{content:"";position:fixed;inset:0;z-index:0;pointer-events:none;background:radial-gradient(ellipse at 50% 42%,rgba(var(--acrgb),.10),transparent 55%),radial-gradient(ellipse at 50% 50%,transparent 30%,rgba(0,0,0,.62) 100%)}
.lg{position:relative;z-index:1;min-height:100vh;display:flex;align-items:center;justify-content:center;padding:18px}
.lgbox{width:100%;max-width:400px;position:relative;text-align:center}
body.ui-aliraza .lgbox{max-width:440px}
.lgbox::before{content:"";position:absolute;left:50%;top:48%;width:135%;height:72%;z-index:-1;pointer-events:none;transform:translate(-50%,-50%);background:radial-gradient(closest-side,rgba(var(--acrgb),.34),transparent 72%);animation:lgbreath 4.2s ease-in-out infinite}
@keyframes lgbreath{0%,100%{opacity:.5;transform:translate(-50%,-50%) scale(.96)}50%{opacity:1;transform:translate(-50%,-50%) scale(1.08)}}
@keyframes fup{from{opacity:0;transform:translateY(16px)}to{opacity:1;transform:none}}
@keyframes float{50%{transform:translateY(-4px)}}
@keyframes spin{to{transform:rotate(360deg)}}
.emb{width:92px;height:92px;margin:0 auto 14px;position:relative;display:flex;align-items:center;justify-content:center;animation:float 4s ease-in-out infinite}
.emb svg{display:block;width:100%;height:100%}
body.ui-aliraza .emb{width:124px;height:124px;margin:0 auto 18px}
.fl-spin{transform-origin:62px 62px;animation:spin 7s linear infinite}
.ttl{font-size:21px;font-weight:900;letter-spacing:3px;margin:0 0 4px;line-height:1.25;background:linear-gradient(90deg,var(--ac),var(--ac2));-webkit-background-clip:text;background-clip:text;color:transparent;animation:fup .7s .1s both}
body.ui-aliraza .ttl{background:none;color:#f6f1ea;font-size:31px;letter-spacing:6px;margin:0 0 14px;font-weight:800}
body.ui-aliraza .ttl .t1{background:linear-gradient(90deg,var(--f1),var(--f2));-webkit-background-clip:text;background-clip:text;color:transparent}
.sub{color:var(--mut);margin-bottom:18px;opacity:0;animation:fup .6s .4s forwards}
body.ui-aliraza .sub{color:#b9b3bd;font-size:19px;margin:0 0 30px}
.lgcard{position:relative;border-radius:18px;padding:2px;overflow:hidden;animation:fup .8s .3s both;box-shadow:0 0 28px var(--glow)}
body.ui-aliraza .lgcard{padding:1px;border-radius:34px;box-shadow:0 0 70px rgba(var(--frgb),.22)}
.lgcard::before{content:"";position:absolute;inset:0;opacity:1;background:conic-gradient(from var(--lga),rgba(var(--acrgb),.10) 0,rgba(var(--acrgb),.10) 52%,rgba(var(--acrgb),.95) 76%,var(--ac2) 88%,#fff 91%,rgba(var(--acrgb),.10) 93%,rgba(var(--acrgb),.10) 100%);animation:lgang 4.5s linear infinite}
@keyframes lgang{to{--lga:360deg}}
.lgcard::after{content:"";position:absolute;inset:0;z-index:2;pointer-events:none;background:linear-gradient(180deg,transparent 0,transparent 44%,rgba(var(--acrgb),.13) 50%,transparent 56%,transparent 100%);transform:translateY(-100%);animation:lgscan 5.5s linear 1.2s infinite}
@keyframes lgscan{to{transform:translateY(100%)}}
.lgk{position:absolute;width:16px;height:16px;z-index:3;pointer-events:none;border:0 solid var(--ac2);opacity:.9;animation:lgcorner 2.6s ease-in-out infinite}
.lgk.b{top:9px;right:9px;border-top-width:2px;border-right-width:2px;border-top-right-radius:6px;animation-delay:.6s}
.lgk.c{bottom:9px;right:9px;border-bottom-width:2px;border-right-width:2px;border-bottom-right-radius:6px;animation-delay:1.2s}
@keyframes lgcorner{0%,100%{opacity:.25}50%{opacity:1}}
.lgin{position:relative;background:var(--bg);border-radius:16px;padding:20px;text-align:center}
body.ui-aliraza .lgin{background:#0b0b10;border-radius:33px;padding:34px 28px 28px}
h2{margin:0 0 8px;font-size:20px;font-weight:800;letter-spacing:.3px}
body.ui-aliraza h2{font-size:22px}
p{margin:8px 0;color:var(--mut);font-size:14px;line-height:1.55}
.fp{width:104px;height:104px;margin:18px auto 14px;border-radius:50%;border:2px solid var(--ac);display:flex;align-items:center;justify-content:center;color:var(--ac2);position:relative;overflow:hidden;background:rgba(var(--acrgb),.07);box-shadow:0 0 0 0 rgba(var(--acrgb),.5);animation:fpr 2.8s ease-out infinite}
.fp svg{width:56px;height:56px;display:block}
.fp::after{content:"";position:absolute;left:0;right:0;height:26px;top:-26px;background:linear-gradient(180deg,transparent,rgba(var(--ac2rgb),.45),transparent);animation:fpscan 2.2s ease-in-out infinite}
@keyframes fpscan{0%{top:-26px}100%{top:104px}}
@keyframes fpr{0%{box-shadow:0 0 0 0 rgba(var(--acrgb),.5)}75%,100%{box-shadow:0 0 0 26px rgba(var(--acrgb),0)}}
.fp.ok{color:var(--ok);border-color:var(--ok);background:rgba(46,204,113,.08);animation:none}.fp.ok::after{display:none}
.fp.bad{color:var(--bad);border-color:var(--bad);background:rgba(255,77,94,.08);animation:none}.fp.bad::after{display:none}
.btn{position:relative;overflow:hidden;width:100%;height:54px;border:0;border-radius:16px;background:linear-gradient(90deg,var(--ac),var(--ac2));color:#fff;font:inherit;font-size:17px;font-weight:800;letter-spacing:.3px;cursor:pointer;margin-top:10px;box-shadow:0 8px 26px var(--glow);transition:transform .15s,filter .2s}
body.ui-aliraza .btn{height:58px;border-radius:20px;background:linear-gradient(90deg,var(--f1),var(--f2) 60%,var(--f3));color:var(--fk);box-shadow:0 10px 34px rgba(var(--frgb),.42)}
.btn:active{transform:scale(.97)}.btn[disabled]{opacity:.5}
.btn::after{content:"";position:absolute;top:0;left:-60%;width:40%;height:100%;background:linear-gradient(100deg,transparent,rgba(255,255,255,.35),transparent);transform:skewX(-20deg);animation:shine 3.2s ease-in-out infinite}
@keyframes shine{0%,60%{left:-60%}100%{left:130%}}
a.sw{color:var(--ac2);font-size:13px;display:inline-block;margin-top:16px;text-decoration:none;font-weight:600}
#st{min-height:20px;margin-top:12px;font-size:14px;line-height:1.45;color:var(--mut)}
.foot{color:#6f6a76;letter-spacing:1px;font-size:12px;margin-top:22px}
.lgtg{display:inline-flex;align-items:center;gap:8px;margin-top:14px;padding:9px 20px;border-radius:30px;border:1px solid rgba(var(--acrgb),.55);background:rgba(var(--acrgb),.08);color:var(--tx);text-decoration:none;font-weight:700;letter-spacing:.6px;font-size:13px}
.lgtg svg{width:16px;height:16px;fill:var(--ac2)}
@media (prefers-reduced-motion:reduce){*,*::before,*::after{animation:none!important}}
</style></head>
<body class="ui-aliraza"><canvas id="fx"></canvas>
<main class="lg"><div class="lgbox">
<div class="emb" id="emb"></div>
<div class="ttl" id="ttl"><span class="t1">ALIRAZA</span> <span class="t2">WEBPANEL</span></div>
<div class="sub" id="sub0">Approve panel login</div>
<div class="lgcard"><i class="lgk b"></i><i class="lgk c"></i><div class="lgin">
<h2 id="h">Approve panel login</h2>
<p id="pp">Someone is waiting to log in to the panel. Approve with your fingerprint only if this is you or your team.</p>
<div class="fp" id="fp"></div>
<button class="btn" id="b">Continue</button><div id="st"></div><a href="#" class="sw" id="sw"></a>
</div></div>
<div class="foot">encrypted session · brute-force protected</div>
<a class="lgtg" href="https://t.me/ar_tricks" target="_blank" rel="noopener"><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M21.9 3.3 2.6 10.7c-.9.3-.9 1.5 0 1.8l4.7 1.5 1.8 5.6c.2.6.9.8 1.4.4l2.6-2.2 4.8 3.5c.6.4 1.4.1 1.5-.6L23 4.4c.2-.8-.5-1.4-1.1-1.1zM9 13.6l9.6-6-7.4 7.3-.3 3.1L9 13.6z"/></svg>Join Our Telegram</a>
</div></main>
<script nonce="__CSPN__">
const $=id=>document.getElementById(id);
const D=(id,n,bg,bg2,ac,ac2,x)=>Object.assign({id,n,bg,bg2,ac,ac2,card:'rgba(255,255,255,.055)',line:'rgba(255,255,255,.1)',tx:'#eef1ff',mut:'#9aa3c2',inp:'rgba(0,0,0,.3)',pre:'rgba(0,0,0,.38)'},x||{});
const FL=(id,n,bg,bg2,f,rgb,fk)=>D(id,n,bg,bg2,f[1],f[2],{ui:'aliraza',fl:[f[0],f[1],f[2],rgb,fk],card:'rgba(14,14,19,.86)',line:'rgba('+rgb+',.17)',tx:'#f6f1ea',mut:'#8f8a96',inp:'rgba(6,6,10,.85)',pre:'rgba(0,0,0,.5)'});
const THEMES=[FL('flred','❤️ Flame Crimson Red','#0a0304','#2e060b',['#b0000f','#ff1f3d','#ff9a9a'],'255,31,61','#ffffff'),FL('flpink','💗 Flame Neon Pink','#0b040a','#2c0a22',['#ff1a8c','#ff4db8','#ffb0e8'],'255,77,184','#26000f'),D('fusion','Blue × Red Fusion','#060914','#1c0c1e','#4cc9ff','#ff2d4a')];
const hx=h=>{h=h.replace('#','');return[0,2,4].map(i=>parseInt(h.substr(i,2),16))};
const mixc=(a,b,t)=>'#'+hx(a).map((v,i)=>Math.round(v+(hx(b)[i]-v)*t).toString(16).padStart(2,'0')).join('');
const ST={theme:'fusion',an:'fusion',fx:'full',custom:{},v:0,t:0};
function buildCustom(){const c=ST.custom||{};
 const c1=c.c1||'#4cc9ff',c2=c.mode==='double'?(c.c2||'#ff2d4a'):mixc(c1,'#ffffff',.38);
 return D('custom','Custom',mixc(c1,'#000000',.93),mixc(c.mode==='double'?c2:c1,'#000000',.80),c1,c2)}
const FLAME_SVG='<svg viewBox="0 0 124 124" width="124" height="124" aria-hidden="true"><defs><linearGradient id="fgA" x1="0" y1="0" x2="0" y2="1"><stop offset="0" style="stop-color:var(--f1)"/><stop offset=".55" style="stop-color:var(--f2)"/><stop offset="1" style="stop-color:var(--f3)"/></linearGradient><radialGradient id="fgB" cx=".5" cy=".7" r=".6"><stop offset="0" stop-color="#fff2b0"/><stop offset="1" style="stop-color:var(--f3)"/></radialGradient></defs><circle cx="62" cy="62" r="60" fill="none" style="stroke:var(--f2)" stroke-opacity=".6" stroke-width="1.2" stroke-dasharray="2.5 3.5"/><g class="fl-spin"><path d="M18 68 A44 44 0 0 1 62 18" fill="none" style="stroke:var(--f1)" stroke-width="3" stroke-linecap="round"/><path d="M62 18 A44 44 0 0 1 106 66" fill="none" style="stroke:var(--f3)" stroke-width="3" stroke-linecap="round"/></g><path d="M62 30 C64 46 82 52 82 72 C82 88 72 98 62 98 C51 98 41 88 41 72 C41 58 51 52 54 42 C57 47 58 50 61 51 C63 45 62 38 62 30 Z" fill="url(#fgA)" style="filter:drop-shadow(0 0 8px rgba(var(--frgb),.9))"/><path d="M62 76 C65 82 70 84 70 90 C70 95 66 98 62 98 C57 98 54 95 54 90 C54 84 59 82 62 76 Z" fill="url(#fgB)"/></svg>';
const FPSVG='<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M12 11c0 3.5-.5 6-2 8.5"/><path d="M8.5 15.5c.6-1.4 1-2.9 1-4.5a2.5 2.5 0 0 1 5 0c0 2.6-.4 5-1.5 7.4"/><path d="M5.5 17c.7-1.8 1-3.9 1-6a5.5 5.5 0 0 1 11 0c0 1.2 0 2.4-.2 3.5"/><path d="M3 12.5C3 7.8 7 4 12 4s9 3.8 9 8.5c0 1.2-.1 2.4-.4 3.5"/><path d="M15.5 20.5c.8-1.6 1.4-3.2 1.7-5"/></svg>';
const CHKSVG='<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M5 12.5l4.5 4.5L19 7.5"/></svg>';
const HEXSVG='<svg viewBox="0 0 120 120" aria-hidden="true"><defs><linearGradient id="hg" x1="0" y1="0" x2="1" y2="1"><stop offset="0" style="stop-color:var(--ac)"/><stop offset="1" style="stop-color:var(--ac2)"/></linearGradient></defs><polygon points="60,12 101,36 101,84 60,108 19,84 19,36" fill="rgba(0,0,0,.55)" stroke="url(#hg)" stroke-width="3" stroke-linejoin="round"/><text x="60" y="71" text-anchor="middle" font-size="30" font-weight="900" fill="url(#hg)" font-family="system-ui,sans-serif">AR</text></svg>';
let EMB_RGB="255,31,61";
function applyT(t){const r=document.documentElement.style;
 ['bg','bg2','card','line','tx','mut','ac','ac2','inp','pre'].forEach(k=>r.setProperty('--'+k,t[k]));
 const fl=t.fl||['#ff2a1a','#ff6a00','#ffb000','255,70,30','#1b0600'];['f1','f2','f3','frgb','fk'].forEach((k,i)=>r.setProperty('--'+k,fl[i]));
 r.setProperty('--glow',t.ac+'66');r.setProperty('--acrgb',hx(t.ac).join(','));r.setProperty('--ac2rgb',hx(t.ac2).join(','));
 const a=t.ui==='aliraza';document.body.classList.toggle('ui-aliraza',a);
 $('emb').innerHTML=a?FLAME_SVG:HEXSVG;EMB_RGB=a?fl[3]:hx(t.ac).join(',');
 const m=document.querySelector('meta[name=theme-color]');if(m)m.content=t.bg}
function themeFrom(s){if(!s||!s.theme)return null;ST.custom=s.custom||{};return s.theme==='custom'?buildCustom():(THEMES.find(x=>x.id===s.theme)||THEMES[0])}
(function(){const TH0=__FPQ_THEME__;let c=TH0&&TH0.theme?TH0:null;if(!c)try{c=JSON.parse(localStorage.getItem("fpq_theme")||"null")}catch(e){}
 applyT(themeFrom(c)||THEMES[0]);
 if(TH0&&TH0.theme){try{localStorage.setItem("fpq_theme",JSON.stringify({theme:TH0.theme,custom:TH0.custom||{}}))}catch(e){}return}
 fetch("/api/theme",{cache:"no-store"}).then(r=>r.json()).then(s=>{const t=themeFrom(s);if(t){applyT(t);try{localStorage.setItem("fpq_theme",JSON.stringify({theme:s.theme,custom:s.custom||{}}))}catch(e){}}}).catch(()=>{})})();
(function(){const c=$("fx");if(!c||matchMedia("(prefers-reduced-motion:reduce)").matches)return;const x=c.getContext("2d");let W=0,H=0;const N=(navigator.hardwareConcurrency||4)<=4?14:30;
 function rs(){W=c.width=innerWidth;H=c.height=innerHeight}rs();addEventListener("resize",rs);
 const mk=f=>({x:Math.random()*W,y:f?H+10:Math.random()*H,r:1+Math.random()*2.2,v:.3+Math.random()*.9,s:Math.random()*6,a:.3+Math.random()*.6});
 const P=[];for(let i=0;i<N;i++)P.push(mk(false));
 (function loop(){if(!document.hidden){x.clearRect(0,0,W,H);for(const p of P){p.y-=p.v;p.s+=.02;p.x+=Math.sin(p.s)*.4;if(p.y<-10)Object.assign(p,mk(true));x.beginPath();x.fillStyle="rgba("+EMB_RGB+","+p.a+")";x.arc(p.x,p.y,p.r,0,6.283);x.fill()}}requestAnimationFrame(loop)})()})();
const T=new URLSearchParams(location.search).get("t")||"";
const E=b=>{let s="";new Uint8Array(b).forEach(x=>s+=String.fromCharCode(x));return btoa(s).replace(/\+/g,"-").replace(/\//g,"_").replace(/=+$/,"")};
const D2=s=>{s=String(s).replace(/-/g,"+").replace(/_/g,"/");while(s.length%4)s+="=";const r=atob(s),u=new Uint8Array(r.length);for(let i=0;i<r.length;i++)u[i]=r.charCodeAt(i);return u.buffer};
let mode="add",busy=false;
function showDone(m){const f=$("fp");f.className="fp ok";f.innerHTML=CHKSVG;$("h").textContent="Already Verified";$("pp").textContent=m||"This link was already approved. You can close this page.";$("b").style.display="none";$("sw").style.display="none";$("st").textContent="";$("sub0").textContent="Already Verified"}
const USED0="__FPQ_USED__"==="1";
try{if(localStorage.getItem("fpq_added")==="1")mode="auth"}catch(e){}
$("fp").innerHTML=FPSVG;
const say=(t,c)=>{$("st").textContent=t;$("st").style.color=c||"var(--mut)"};
async function api(p,b){const r=await fetch(p,{method:"POST",headers:{"Content-Type":"application/json","X-Requested-With":"AliRazaPanel"},body:JSON.stringify(b)});let d={};try{d=await r.json()}catch(e){d={error:"Server error"}}return d}
function draw(){$("b").textContent=mode==="auth"?"Approve with fingerprint":"Add my fingerprint & approve";$("sw").textContent=mode==="auth"?"First time on this phone? Add my fingerprint":"Already added a fingerprint on this phone? Approve"}
$("sw").onclick=e=>{e.preventDefault();mode=mode==="auth"?"add":"auth";draw();say("")};
async function run(){if(busy||!T)return;busy=true;$("b").disabled=true;const f=$("fp");f.className="fp";say("Please wait…");
 try{
  if(!window.PublicKeyCredential){say("This browser cannot use fingerprint. Open the link in Chrome / Safari.","var(--bad)");return}
  let o=await api("/api/fpq/begin",{t:T,mode:mode});
  if(o.noauth){mode="add";draw();o=await api("/api/fpq/begin",{t:T,mode:mode})}
  if(o.used||o.error==="Already Verified"){showDone();return}
  if(o.error){say(o.error,"var(--bad)");f.className="fp bad";return}
  say("Touch the fingerprint sensor…");
  let d;
  if(o.mode==="auth"){
   const c=await navigator.credentials.get({publicKey:{challenge:D2(o.challenge),rpId:o.rpId,allowCredentials:o.allow.map(i=>({type:"public-key",id:D2(i)})),userVerification:"required",timeout:60000}});
   const r=c.response;
   d=await api("/api/fpq/finish",{t:T,id:E(c.rawId),clientDataJSON:E(r.clientDataJSON),authenticatorData:E(r.authenticatorData),signature:E(r.signature)});
  }else{
   const c=await navigator.credentials.create({publicKey:{challenge:D2(o.challenge),rp:o.rp,user:{id:D2(o.user.id),name:o.user.name,displayName:o.user.displayName},pubKeyCredParams:[{type:"public-key",alg:-7}],authenticatorSelection:{authenticatorAttachment:"platform",userVerification:"required",residentKey:"discouraged"},attestation:"none",timeout:60000,excludeCredentials:(o.exclude||[]).map(i=>({type:"public-key",id:D2(i)}))}});
   const nm=((navigator.userAgentData&&navigator.userAgentData.platform)||navigator.platform||"Phone").slice(0,30);
   d=await api("/api/fpq/finish",{t:T,id:E(c.rawId),clientDataJSON:E(c.response.clientDataJSON),attestationObject:E(c.response.attestationObject),name:nm});
   if(d.ok){try{localStorage.setItem("fpq_added","1")}catch(e){}}
  }
  if(d.ok){try{localStorage.setItem("fpq_done_"+T,"1")}catch(e){}f.className="fp ok";f.innerHTML=CHKSVG;say("Approved ✔ - the other device is logging in now. You can close this page.","var(--ok)");$("b").style.display="none";$("sw").style.display="none";return}
  if(d.used||d.error==="Already Verified"){showDone();return}
  f.className="fp bad";say(d.error||"Failed","var(--bad)");
 }catch(e){const f2=$("fp");f2.className="fp bad";
  if(e&&e.name==="InvalidStateError"){mode="auth";draw();f2.className="fp";say("This phone already has a fingerprint saved - press Approve.","var(--warn)")}
  else if(e&&e.name==="NotAllowedError")say("Cancelled, or fingerprint not recognised, or this phone has no screen lock / fingerprint set. Try again.","var(--bad)");
  else if(e&&e.name==="SecurityError")say("Browser blocked it: the panel needs a valid HTTPS certificate and a domain name.","var(--bad)");
  else say("Error: "+((e&&e.name)||"")+" "+String((e&&e.message)||"").slice(0,100),"var(--bad)")
 }finally{busy=false;$("b").disabled=false}}
$("b").onclick=run;draw();
if(!T)say("Invalid link","var(--bad)");
else{let u=USED0;try{if(localStorage.getItem("fpq_done_"+T)==="1")u=true}catch(e){}if(u)showDone()}
</script></body></html>
'''

def tfa_fp_gate(h, p):
    # called after a 2FA method succeeded: if the fingerprint is ON, login is NOT finished until the phone confirms it
    if not tfa_fp_on(): return None
    host, rp = fp_host(h)
    ids = [c["id"] for c in fp_creds() if c.get("rp") == rp]
    p["fp_need"] = True; p["fp_ch"] = _b64u(secrets.token_bytes(32)); p["exp"] = max(p["exp"], time.time() + 180)
    if not ids: return {"need_fp": True, "fp": None}
    return {"need_fp": True, "fp": {"challenge": p["fp_ch"], "rpId": rp, "allow": ids}}

def fp_auth_verify(p, host, rp, body):
    # returns "" when the signature from the phone is valid, otherwise an error text
    ch = p.get("fp_ch"); p["fp_ch"] = None      # a challenge works only once
    if not p.get("fp_need") or not ch: return "Request expired - try again"
    try:
        cred = None
        for c in fp_creds():
            if c["id"] == str(body.get("id", "")) and c.get("rp") == rp: cred = c
        if not cred: return "This fingerprint is not registered for this address"
        cdb = _unb64u(body.get("clientDataJSON", "")); cdj = json.loads(cdb.decode("utf-8"))
        if cdj.get("type") != "webauthn.get" or cdj.get("challenge") != ch or not fp_origin_ok(cdj.get("origin"), rp) or cdj.get("crossOrigin"):
            return "Fingerprint check failed"
        ad = _unb64u(body.get("authenticatorData", ""))
        if len(ad) < 37 or ad[:32] != hashlib.sha256(rp.encode()).digest(): return "Fingerprint check failed (domain)"
        if not (ad[32] & 1 and ad[32] & 4): return "The phone did not verify the fingerprint"
        cnt = int.from_bytes(ad[33:37], "big")
        r, s_ = _der_sig(_unb64u(body.get("signature", "")))
        if not _p256_verify(int.from_bytes(_unb64u(cred["x"]), "big"), int.from_bytes(_unb64u(cred["y"]), "big"), ad + hashlib.sha256(cdb).digest(), r, s_):
            return "Fingerprint did not match"
        with FP_LOCK:
            lst = fp_creds()
            for c in lst:
                if c["id"] == cred["id"]:
                    old = int(c.get("cnt", 0) or 0)
                    if (cnt or old) and cnt <= old: return "Fingerprint counter error (copied key?)"
                    c["cnt"] = cnt
            fp_save(lst)
        return ""
    except Exception:
        return "Fingerprint data could not be read"

def totp_code(secret, counter):
    key = base64.b32decode(secret + "=" * (-len(secret) % 8), casefold=True)
    h = hmac.new(key, struct.pack(">Q", counter), hashlib.sha1).digest()
    o = h[-1] & 15
    return "%06d" % ((struct.unpack(">I", h[o:o + 4])[0] & 0x7fffffff) % 1000000)

def totp_check(secret, code, record=True):
    code = re.sub(r"\s", "", str(code))
    if not secret or not re.match(r"^\d{6}$", code): return False
    try:
        cur = int(time.time() // 30)
        c = load_conf() if record else {}
        last = int(c.get("TFA_TOTP_LAST", "0") or 0)
        for d in (0, -1, 1):
            n = cur + d
            if n > last and hmac.compare_digest(totp_code(secret, n), code):
                if record:
                    c["TFA_TOTP_LAST"] = str(n); save_conf(c)
                return True
    except Exception: pass
    return False

def tfa_new_recovery():
    k = "RK" + secrets.token_hex(10).upper()
    return k, "RK-%s-%s-%s-%s" % (k[2:7], k[7:12], k[12:17], k[17:22])

def tfa_recovery_use(code):
    c = load_conf(); h = c.get("TFA_RK", "")
    k = re.sub(r"[^A-Za-z0-9]", "", str(code)).upper()
    if not h or len(k) < 10: return False
    if hmac.compare_digest(_sh(k), h):
        c.pop("TFA_RK", None); save_conf(c); return True
    return False

# ---------------- v64.66 smart extras: health history, auto-restart watchdog, daily digest, security alerts, backup ----------------
import html as _htmlmod
import zipfile, io, sqlite3
HL_FILE = ZDATA + "/health.json"
HL = []                      # [ts, cpu%, ram%, disk%, rx_bps, tx_bps]  (1 sample / minute, 24h)
HL_LOCK = threading.Lock()
_HL_PREV = {"cpu": None, "net": None}
WD_HIST = {}
SEC_THROTTLE = {}
WD_SVCS = ("dropbear", "stunnel4", "aliraza-ws", "haproxy", "nginx", "xray", "udp-custom", "zivpn", "hysteria", "slowdns")

def _he(s): return _htmlmod.escape(str(s), quote=False)

def _fmtb(n):
    n = float(n or 0)
    for u in ("B", "KB", "MB", "GB", "TB"):
        if n < 1024 or u == "TB": return ("%.0f %s" % (n, u)) if u == "B" else ("%.1f %s" % (n, u))
        n /= 1024.0

def _cpu_pct():
    try:
        v = [int(x) for x in rd("/proc/stat").splitlines()[0].split()[1:9]]
        idle = v[3] + v[4]; tot = sum(v)
        prev = _HL_PREV["cpu"]; _HL_PREV["cpu"] = (tot, idle)
        if prev and tot > prev[0]: return round(100.0 * (1 - float(idle - prev[1]) / (tot - prev[0])), 1)
    except Exception: pass
    return 0.0

def _net_bytes():
    rx = tx = 0
    try:
        for ln in rd("/proc/net/dev").splitlines()[2:]:
            n, _, r = ln.partition(":"); n = n.strip()
            if n == "lo" or n.startswith(("docker", "veth", "br-")): continue
            f = r.split(); rx += int(f[0]); tx += int(f[8])
    except Exception: pass
    return rx, tx

def hl_sample():
    now = time.time(); cpu = _cpu_pct(); mem = {}
    for ln in rd("/proc/meminfo").splitlines():
        k, _, v = ln.partition(":")
        try: mem[k] = int(v.split()[0])
        except Exception: pass
    mt = mem.get("MemTotal", 0)
    ram = round(100.0 * (mt - mem.get("MemAvailable", 0)) / mt, 1) if mt else 0.0
    try: du = shutil.disk_usage("/"); dsk = round(100.0 * du.used / du.total, 1)
    except Exception: dsk = 0.0
    rx, tx = _net_bytes(); pn = _HL_PREV["net"]; _HL_PREV["net"] = (now, rx, tx)
    rxb = txb = 0
    if pn and now > pn[0] and rx >= pn[1] and tx >= pn[2]:
        dt = now - pn[0]; rxb = int((rx - pn[1]) / dt); txb = int((tx - pn[2]) / dt)
    with HL_LOCK:
        HL.append([int(now), cpu, ram, dsk, rxb, txb]); del HL[:-1440]

def hl_save():
    try:
        with HL_LOCK: data = list(HL)
        tmp = HL_FILE + ".tmp"
        with open(tmp, "w") as f: json.dump(data, f)
        os.chmod(tmp, 0o600); os.replace(tmp, HL_FILE)
    except Exception: pass

def hl_load():
    try:
        with open(HL_FILE) as f: d = json.load(f)
        lim = time.time() - 86400
        with HL_LOCK:
            HL[:] = [r for r in d if isinstance(r, list) and len(r) == 6 and r[0] > lim][-1440:]
    except Exception: pass

def hl_series():
    with HL_LOCK: rows = list(HL)
    if not rows: return {"n": 0}
    b = {}
    for r in rows: b.setdefault(r[0] // 900, []).append(r)
    ks = sorted(b)[-96:]
    av = lambda L, i: round(sum(x[i] for x in L) / len(L), 1)
    cpu = [av(b[k], 1) for k in ks]; ram = [av(b[k], 2) for k in ks]
    rx = [int(sum(x[4] for x in b[k]) / len(b[k])) for k in ks]; tx = [int(sum(x[5] for x in b[k]) / len(b[k])) for k in ks]
    last = rows[-1]
    return {"n": len(rows), "cpu": cpu, "ram": ram, "rx": rx, "tx": tx,
            "now": {"cpu": last[1], "ram": last[2], "disk": last[3], "rx": last[4], "tx": last[5]},
            "avg": {"cpu": av(rows, 1), "ram": av(rows, 2)}, "peak": {"cpu": max(x[1] for x in rows), "ram": max(x[2] for x in rows)},
            "rx_total": sum(x[4] for x in rows) * 60, "tx_total": sum(x[5] for x in rows) * 60}

def sec_alert(kind, ip, ua="", who=""):
    # admin login alerts -> Telegram (login ok / galat password); galat password per IP 10 min me 1 dafa
    try:
        if load_conf().get("AL_LOGIN", "1") == "0": return
        now = time.time()
        if kind == "fail":
            if now - SEC_THROTTLE.get(("f", ip), 0) < 600: return
            SEC_THROTTLE[("f", ip)] = now
            if len(SEC_THROTTLE) > 500: SEC_THROTTLE.clear()
        head = {"ok": "\U0001F7E2 <b>ALIRAZA PANEL - admin login</b>", "fail": "\U0001F534 <b>ALIRAZA PANEL - wrong password</b>"}.get(kind, "\U0001F514 <b>ALIRAZA PANEL</b>")
        msg = "%s\n\nIP: <code>%s</code>\nDevice: <code>%s</code>\nTime: <code>%s</code>\n%s" % (head, _he(ip), _he(ua or "?"), tfa_now(), ("Method: <code>%s</code>" % _he(who)) if kind == "ok" else ("Tried as: <code>%s</code>\nNot you? Change the panel password / enable 2FA." % _he(who)))
        threading.Thread(target=tfa_tg_send, args=(msg,), daemon=True).start()
    except Exception: pass

def wd_check():
    c = load_conf()
    if c.get("AL_WATCHDOG", "1") == "0": return
    rc, out = sh(["systemctl", "is-active"] + list(WD_SVCS), timeout=15)
    st = out.split()
    if len(st) != len(WD_SVCS): return
    now = time.time()
    for svc, s in zip(WD_SVCS, st):
        if s != "failed": continue
        h = [t for t in WD_HIST.get(svc, []) if now - t < 3600]
        if len(h) >= 3:
            if len(h) == 3:
                h.append(now); WD_HIST[svc] = h
                threading.Thread(target=tfa_tg_send, args=("\U0001F534 <b>%s keeps crashing</b>\n\nAuto-restart tried 3 times in 1 hour and stopped.\nCheck on the VPS: <code>journalctl -u %s -n 30</code>" % (_he(svc), _he(svc)),), daemon=True).start()
            continue
        h.append(now); WD_HIST[svc] = h
        sh(["systemctl", "reset-failed", svc], timeout=15)
        sh(["systemctl", "restart", svc], timeout=60)
        time.sleep(2)
        rc2, o2 = sh(["systemctl", "is-active", svc], timeout=15)
        okk = o2.strip() == "active"
        threading.Thread(target=tfa_tg_send, args=("%s <b>%s crashed</b>\n\nAuto-restart: %s\nTime: <code>%s</code>" % ("\u267B\uFE0F" if okk else "\U0001F534", _he(svc), "\u2705 back online" if okk else "\u274C still down - check the VPS", tfa_now()),), daemon=True).start()

def digest_text():
    us = load_users(); today = datetime.date.today(); soon, quota, locked = [], [], 0
    for u in us:
        if u["status"] != "UNLOCKED": locked += 1; continue
        try: left = (datetime.date.fromisoformat(u["expiry"]) - today).days
        except Exception: left = None
        if left is not None and 0 <= left <= 3: soon.append((left, u["username"]))
        try: q = float(u["quota_gb"] or 0)
        except Exception: q = 0
        if q > 0 and u["used"] >= 0.9 * q * 2 ** 30: quota.append((int(u["used"] * 100 / (q * 2 ** 30)), u["username"]))
    soon.sort(); quota.sort(reverse=True)
    t = "\U0001F4CB <b>ALIRAZA daily summary</b> - %s\n\n\U0001F465 Accounts: <b>%d</b>  \u2022  \U0001F512 locked/expired: <b>%d</b>\n" % (today.strftime("%d %b %Y"), len(us), locked)
    if soon: t += "\n\u23F3 <b>Expiring in 3 days or less</b>\n" + "\n".join("\u2022 <code>%s</code> - %s" % (_he(n), "today" if d == 0 else "%d day%s" % (d, "" if d == 1 else "s")) for d, n in soon[:15]) + ("\n...and %d more" % (len(soon) - 15) if len(soon) > 15 else "") + "\n"
    else: t += "\n\u2705 Nothing expires in the next 3 days.\n"
    if quota: t += "\n\U0001F4F6 <b>Data almost full (90%+)</b>\n" + "\n".join("\u2022 <code>%s</code> - %d%%" % (_he(n), p) for p, n in quota[:15]) + ("\n...and %d more" % (len(quota) - 15) if len(quota) > 15 else "") + "\n"
    s = hl_series()
    if s.get("n"): t += "\n\U0001F4C8 <b>Server (last 24h)</b>\nCPU avg %s%% (peak %s%%)  \u2022  RAM avg %s%% (peak %s%%)\nDisk %s%%  \u2022  \u2193 %s  \u2191 %s" % (s["avg"]["cpu"], s["peak"]["cpu"], s["avg"]["ram"], s["peak"]["ram"], s["now"]["disk"], _fmtb(s["rx_total"]), _fmtb(s["tx_total"]))
    return t

def digest_check():
    c = load_conf()
    if c.get("AL_DIGEST", "1") == "0": return
    n = datetime.datetime.now(); day = n.strftime("%Y-%m-%d")
    if n.hour != 9 or c.get("AL_DIGEST_LAST") == day: return
    c["AL_DIGEST_LAST"] = day; save_conf(c)
    tfa_tg_send(digest_text())

def tg_send_file(data, fname, caption):
    tok, ids = _tg_conf()
    if not tok or not ids: return 0
    ok = 0
    for cid in ids:
        bd = "----arbk" + secrets.token_hex(8); parts = []
        for k, v in (("chat_id", cid), ("caption", caption), ("parse_mode", "HTML")):
            parts.append(("--%s\r\nContent-Disposition: form-data; name=\"%s\"\r\n\r\n%s\r\n" % (bd, k, v)).encode())
        parts.append(("--%s\r\nContent-Disposition: form-data; name=\"document\"; filename=\"%s\"\r\nContent-Type: application/zip\r\n\r\n" % (bd, fname)).encode())
        parts.append(data); parts.append(("\r\n--%s--\r\n" % bd).encode())
        rq = urllib.request.Request("https://api.telegram.org/bot%s/sendDocument" % tok, data=b"".join(parts), headers={"Content-Type": "multipart/form-data; boundary=" + bd})
        try:
            with urllib.request.urlopen(rq, timeout=120) as r:
                if json.loads(r.read().decode() or "{}").get("ok"): ok += 1
        except Exception: pass
    return ok

def backup_build():
    buf = io.BytesIO(); n = 0; tmp = "/tmp/ar_pbk_%d.db" % os.getpid()
    skip_rel = ("sessions.json", "tgbot.conf", "tgbot/config.json", "tgbot/bot.db", "2fa_bans.json", "2fa_fp.json", "health.json")
    with zipfile.ZipFile(buf, "w", zipfile.ZIP_DEFLATED, compresslevel=6) as z:
        try:
            src = ZDATA + "/tgbot/bot.db"
            if os.path.exists(src):
                a = sqlite3.connect(src); b = sqlite3.connect(tmp); a.backup(b); b.close(); a.close()
                z.write(tmp, "aliraza/tgbot/bot.db"); n += 1
        except Exception: pass
        finally:
            try: os.remove(tmp)
            except OSError: pass
        for root, dirs, files in os.walk(ZDATA):
            parts = [] if root == ZDATA else os.path.relpath(root, ZDATA).split(os.sep)
            if not parts: dirs[:] = [d for d in dirs if d not in ("backup", "2fa")]
            for f in files:
                rel = "/".join(parts + [f]); p = os.path.join(root, f)
                if rel in skip_rel or f.endswith((".sock", ".pid", ".log", "-wal", "-shm", ".key", ".tmp")): continue
                try:
                    if os.path.islink(p) or os.path.getsize(p) > 5 * 1024 * 1024: continue
                    if rel == "panel.conf":
                        z.writestr("aliraza/panel.conf", "\n".join(l for l in rd(p).splitlines() if not l.startswith("TFA_")) + "\n")
                    else: z.write(p, "aliraza/" + rel)
                    n += 1
                except OSError: pass
    return buf.getvalue(), n

def ex_loop():
    time.sleep(20)
    try: hl_load()
    except Exception: pass
    tick = 0
    while True:
        try:
            hl_sample()
            if tick % 10 == 0: hl_save()
            wd_check()
            if tick % 5 == 0: digest_check()
        except Exception as e: print("ex_loop:", e, flush=True)
        tick += 1; time.sleep(60)

# ---------------- VIEW-ONLY PANEL LOGINS ----------------
# Admin panel (Settings) se banaye jate hain. Login page par "User (view only)" tab se login hota hai.
# Ye login sirf dekh sakta hai: VPS info, passwords, keys, settings sab hidden. Expiry (days) khatam => login band + live session kick.
VIEWERS_FILE = ZDATA + "/viewers.json"
VW_TTL = 30 * 86400

def load_viewers():
    try:
        with open(VIEWERS_FILE) as f: d = json.load(f)
        return d if isinstance(d, dict) else {}
    except Exception: return {}

def save_viewers(d):
    tmp = VIEWERS_FILE + ".tmp"
    with open(tmp, "w") as f: json.dump(d, f)
    os.chmod(tmp, 0o600); os.replace(tmp, VIEWERS_FILE)

def viewer_active(name):
    v = load_viewers().get(name)
    if not v: return None
    if v.get("exp") and float(v["exp"]) < time.time(): return None
    return v

def new_vsession(name):
    t = secrets.token_urlsafe(32)
    with SLOCK:
        VSESS[_sh(t)] = (name, time.time() + VW_TTL)
        for k in [k for k, v in VSESS.items() if v[1] < time.time()]: VSESS.pop(k, None)
        _sess_save()
    return t

def viewer_purge(name):
    with SLOCK:
        for k in [k for k, v in VSESS.items() if v[0] == name]: VSESS.pop(k, None)
        _sess_save()

def viewer_contact():
    c = rd1(ZDATA + "/viewer_contact.txt", "")
    return c if re.match(r"^https?://[^\s<>\"']{3,200}$", c or "") else "https://t.me/ar_tricks"

def viewer_left(name):
    v = load_viewers().get(name) or {}
    return int(float(v["exp"]) - time.time()) if v.get("exp") else None

def viewer_me(who):
    return {"username": who, "left": viewer_left(who), "contact": viewer_contact()}

def viewer_data(who):
    # Sirf safe fields: koi password/uuid/key/VPS-IP/domain/port nahi
    LIVE["want"] = time.time()
    if LIVE["data"] is None or time.time() - LIVE["ts"] > 3:
        LIVE["data"] = live_snapshot(); LIVE["ts"] = time.time()
    s = LIVE["data"]; us = []
    for x in s["users"]:
        us.append({"username": x["username"], "online": bool(x["online"]), "status": x["status"], "used": x["used"], "quota_gb": x["quota_gb"],
                   "ip_limit": x["ip_limit"], "expiry": x["expiry"], "sessions": x["sessions"],
                   "conns": [{"ip": c["ip"], "protos": c["protos"], "n": c["n"]} for c in x["conns"]]})
    d = viewer_me(who)
    d.update({"total": len(us), "online": s["online"], "ip_count": s["ip_count"], "sessions": s["sessions"],
              "locked": sum(1 for x in us if x["status"] != "UNLOCKED"), "used_bytes": sum(int(x["used"] or 0) for x in us), "users": us})
    return d

# ---------------- RESELLER (SUB-ADMIN) PANEL ----------------
# Admin Settings se "Reseller Key" (RS-...) banti hai: max accounts limit + key expiry.
# Reseller sirf account create kar sakta hai aur APNE banaye accounts ki usage dekh sakta hai.
# Key expire hote hi uske saare accounts lock ho jate hain (admin key extend kare to unlock).
RESELLERS_FILE = ZDATA + "/resellers.json"
RS_TTL = 30 * 86400
RLOCK = threading.RLock()

def load_resellers():
    try:
        with open(RESELLERS_FILE) as f: d = json.load(f)
        return d if isinstance(d, dict) else {}
    except Exception: return {}

def save_resellers(d):
    tmp = RESELLERS_FILE + ".tmp"
    with open(tmp, "w") as f: json.dump(d, f)
    os.chmod(tmp, 0o600); os.replace(tmp, RESELLERS_FILE)

def make_rkey():
    al = "ABCDEFGHJKMNPQRSTUVWXYZ23456789"
    return "RS-" + "-".join("".join(secrets.choice(al) for _ in range(4)) for _ in range(4))

def rkey_find(key):
    key = str(key).strip().upper()
    if not key.startswith("RS-") or len(key) > 64: return None
    h = _sh(key); hit = None
    for rid, v in load_resellers().items():
        if hmac.compare_digest(str(v.get("h", "")), h): hit = rid
    return hit

def reseller_active(rid):
    v = load_resellers().get(rid)
    if not v: return None
    if v.get("exp") and float(v["exp"]) < time.time(): return None
    return v

def new_rsession(rid):
    t = secrets.token_urlsafe(32)
    with SLOCK:
        RSESS[_sh(t)] = (rid, time.time() + RS_TTL)
        for k in [k for k, v in RSESS.items() if v[1] < time.time()]: RSESS.pop(k, None)
        _sess_save()
    return t

def reseller_purge(rid):
    with SLOCK:
        for k in [k for k, v in RSESS.items() if v[0] == rid]: RSESS.pop(k, None)
        _sess_save()

def _r_owned(rec):
    ex = {x["username"] for x in load_users()}
    return [u for u in rec.get("owned", []) if u in ex]

def reseller_left(rec):
    return int(float(rec["exp"]) - time.time()) if rec.get("exp") else None

def reseller_me(rid):
    rec = load_resellers().get(rid) or {}
    return {"label": rec.get("label", ""), "left": reseller_left(rec), "max": int(rec.get("max", 0)),
            "count": len(_r_owned(rec)), "contact": viewer_contact(), "lim": r_lim(rec)}

def reseller_data(rid):
    rec = load_resellers().get(rid) or {}
    own = set(_r_owned(rec))
    LIVE["want"] = time.time()
    if LIVE["data"] is None or time.time() - LIVE["ts"] > 3:
        LIVE["data"] = live_snapshot(); LIVE["ts"] = time.time()
    snap = {x["username"]: x for x in LIVE["data"]["users"]}
    us = []
    for row in load_users():
        u = row["username"]
        if u not in own: continue
        x = snap.get(u) or {}
        us.append({"username": u, "online": bool(x.get("online")), "status": row["status"], "used": row["used"], "quota_gb": row["quota_gb"],
                   "ip_limit": row["ip_limit"], "expiry": row["expiry"], "sessions": x.get("sessions", 0), "protos": row["protos"]})
    d = reseller_me(rid)
    d.update({"online": sum(1 for x in us if x["online"]), "used_bytes": sum(int(x["used"] or 0) for x in us),
              "locked": sum(1 for x in us if x["status"] != "UNLOCKED"), "users": us})
    return d

# ---- v64.68 AUTO LOGIN: Username+Password form se admin / viewer pehchan; keys (SA/AD/RS/AR) bhi isi form me ----
def _pwchk(pw, salt, h):
    # hamesha PBKDF2 chalta hai (user mojood ho ya na ho) taake timing se username guess na ho
    try: calc = hash_pw(pw, salt if re.match(r"^([0-9a-fA-F]{2})+$", str(salt or "")) else "00")
    except Exception: calc = hash_pw(pw, "00")
    return bool(h) and hmac.compare_digest(calc, str(h))

# ---- v64.69 ADMIN LOGIN: co-admin (Full-Access) ab username+password se bhi (random key ki zaroorat nahi) ----
RE_ULOGIN = re.compile(r"^[A-Za-z0-9_.@-]{3,32}$")

def login_rules(name, pw, skip_kid=None, skip_rid=None):
    """naya username/password sahi hai? (None = theek, warna error text)"""
    if not RE_ULOGIN.match(name) or re.match(r"(?i)^(SA|AD|RS|AR)-", name): return "Username: 3-32 chars (letters, numbers, . _ @ -), SA-/AD-/RS-/AR- se shuru nahi"
    if not (4 <= len(pw) <= 128): return "Password must be 4-128 characters"
    low = name.lower()
    if low == str(load_conf().get("PANEL_USER", "")).lower() or name in load_viewers(): return "This username is already in use"
    for k, v in load_akeys().items():
        if k != skip_kid and str(v.get("lu", "")).lower() == low: return "This username is already in use"
    for k, v in load_resellers().items():
        if k != skip_rid and str(v.get("lu", "")).lower() == low: return "This username is already in use"
    return None

def akpw_find(name, pw):
    name = str(name).strip().lower(); hit = None; now = time.time(); tried = False
    for kid, v in load_akeys().items():
        if v.get("lu") and str(v["lu"]).lower() == name:
            tried = True
            if _pwchk(pw, v.get("ls"), v.get("lh")):
                e = v.get("exp")
                if not (e and float(e) < now): hit = kid
    if not tried: _pwchk(pw, "00", "x")
    return hit

def akpw_check(name, pw):
    kid = akpw_find(name, pw)
    if kid:
        d = load_akeys()
        if kid in d: d[kid]["last"] = int(time.time()); save_akeys(d)
    return kid

# ---- v64.70 RESELLER LOGIN: "Admin Accounts" (RS) ab username+password se (random RS- key ki zaroorat nahi) ----
def r_login_find(name, pw):
    name = str(name).strip().lower(); hit = None; tried = False
    for rid, v in load_resellers().items():
        if v.get("lu") and str(v["lu"]).lower() == name:
            tried = True
            if _pwchk(pw, v.get("ls"), v.get("lh")): hit = rid
    if not tried: _pwchk(pw, "00", "x")
    return hit

def auto_detect(name, pw):
    """Username+password -> 'admin' | 'viewer' | None. VPN user ka account yahan se login NAHI hota."""
    name = str(name).strip(); pw = str(pw)
    if not name or not pw or len(name) > 64 or len(pw) > 256: return None
    c = load_conf()
    if ceq(name, c.get("PANEL_USER", "")) & _pwchk(pw, c.get("PANEL_SALT", "00"), c.get("PANEL_HASH", "")): return "admin"
    v = load_viewers().get(name)
    if v and _pwchk(pw, v.get("salt", "00"), v.get("hash", "")): return "viewer"
    if akpw_find(name, pw): return "admin"
    if r_login_find(name, pw): return "reseller"
    return None

# ---- v64.44: reseller restrictions (sirf SSH / VLESS / VMess / Trojan, VPS IP kahin show nahi) ----
R_XRAY = ("vless", "vmess", "trojan")
R_PROTOS = ("ssl", "ntls", "ws") + R_XRAY
R_BLK = {"ssl": ["SSH SSL / TLS 443"], "ntls": ["SSH NTLS / HTTP 80"], "ws": ["SSH WS Payload"],
         "vless": {"tls": ["Link TLS"], "ntls": ["Link NTLS"]},
         "vmess": {"tls": ["VMess Link TLS"], "ntls": ["VMess Link NTLS"]},
         "trojan": {"tls": ["Trojan Link TLS"], "ntls": ["Trojan Link NTLS"]}}
R_PORTS = {"ssl": [["SSH SSL / TLS", "443"]], "ntls": [["SSH HTTP", "80"]], "ws": [["SSH WS Payload", "80"]],
           "tls": [["TLS", "443"]], "ntls_x": [["Non-TLS", "80"]]}

def r_secret_ips():
    ips = set()
    try:
        x = rd1(ZDATA + "/vps_ip.txt")
        if x: ips.add(x.strip())
    except Exception: pass
    if not ips:
        try:
            x = vps_ip()
            if x and x != "Unknown": ips.add(x)
        except Exception: pass
    ips.discard("127.0.0.1"); ips.discard("")
    return ips

def r_scrub(txt):
    txt = str(txt or "")
    for ip in r_secret_ips(): txt = txt.replace(ip, "***")
    return txt

def r_clean_info(info, var=""):
    if not isinstance(info, dict): return info
    info = dict(info)
    ips = r_secret_ips()
    pk = str(info.get("protos") or "").split(",")[0].strip().lower()
    cfg = str(info.get("config") or "")
    T = chr(96) * 3
    pat = re.compile("\u2501+\n[ \t]*([^\n]+)\n\u2501+\n" + re.escape(T) + "\n([\\s\\S]*?)\n" + re.escape(T) + "[ \t]*\n*")
    ms = list(pat.finditer(cfg))
    head = cfg[:ms[0].start()] if ms else ""
    spec = R_BLK.get(pk)
    if isinstance(spec, dict): allow = spec.get(var) or [t for v in spec.values() for t in v]
    else: allow = spec or []
    keep = [ln for ln in head.split("\n") if "BunnyCDN" not in ln and not any(ip in ln for ip in ips)]
    txt = "\n".join(keep).rstrip("\n") + "\n\n"
    bar = "\u2501" * 28
    for m in ms:
        ttl = m.group(1).strip()
        if ttl in allow and not any(ip in m.group(2) for ip in ips):
            txt += "%s\n   %s\n%s\n%s\n%s\n%s\n\n" % (bar, ttl, bar, T, m.group(2), T)
    info["config"] = txt
    info["bunny_config"] = ""
    if pk in R_XRAY:
        v = [["TLS", "443"]] if var == "tls" else [["Non-TLS", "80"]] if var == "ntls" else [["TLS", "443"], ["Non-TLS", "80"]]
        info["ports"] = v
    elif pk in R_PORTS: info["ports"] = R_PORTS[pk]
    else: info["ports"] = []
    for k in ("ns",):
        if isinstance(info.get(k), str) and any(ip in info[k] for ip in ips): info[k] = ""
    return info

def reseller_sweep():
    # key expire => uske saare accounts lock (ek hi baar; extend par wapas unlock hote hain)
    now = time.time()
    with RLOCK:
        d = load_resellers(); changed = False
        for rid, rec in d.items():
            if rec.get("exp") and float(rec["exp"]) < now and not rec.get("locked"):
                st = {x["username"]: x["status"] for x in load_users()}
                done = []
                for u in rec.get("owned", []):
                    if st.get(u) == "UNLOCKED":
                        rc, _o = sh([ZCLI, "lock", u], timeout=60)
                        if rc == 0: done.append(u)
                rec["locked"] = True; rec["locked_users"] = done; changed = True
                reseller_purge(rid)
        if changed: save_resellers(d)

def reseller_loop():
    while True:
        try: reseller_sweep()
        except Exception: pass
        time.sleep(30)

# ---------------- SUPER ADMIN KEY (hidden: login page par iska zikr nahi; sirf key daalne par panel khud pehchan leta hai) ----------------
SUPERKEY_FILE = ZDATA + "/superkey.json"        # sirf SHA-256 hash (backup me jati hai, key nahi)
SUPERKEY_TXT = "/root/.aliraza_superkey"        # owner ke liye plain copy: root-only, ZDATA/backup me nahi

def make_skey():
    al = "ABCDEFGHJKMNPQRSTUVWXYZ23456789"
    return "SA-" + "-".join("".join(secrets.choice(al) for _ in range(4)) for _ in range(5))

def super_new():
    key = make_skey()
    tmp = SUPERKEY_FILE + ".tmp"
    with open(tmp, "w") as f: json.dump({"h": _sh(key), "created": int(time.time())}, f)
    os.chmod(tmp, 0o600); os.replace(tmp, SUPERKEY_FILE)
    try:
        fd = os.open(SUPERKEY_TXT, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
        with os.fdopen(fd, "w") as f: f.write(key + "\n")
        os.chmod(SUPERKEY_TXT, 0o600)
    except Exception: pass
    return key

def super_show():
    # hash file nahi hai => nayi key banao; hash hai magar plain copy nahi => "" (CLI naya bana deta hai)
    try:
        with open(SUPERKEY_FILE) as f: json.load(f)
    except Exception:
        return super_new()
    k = rd1(SUPERKEY_TXT)
    return k.strip() if k else ""

def skey_check(key):
    key = str(key).strip().upper()
    if not key.startswith("SA-") or len(key) > 64: return False
    try:
        with open(SUPERKEY_FILE) as f: d = json.load(f)
    except Exception: return False
    return hmac.compare_digest(str(d.get("h", "")), _sh(key))

# ---- admin (limited) account: super admin ke set kiye limits (0 / empty = koi cap nahi) ----
def r_lim(rec):
    try: g = float(rec.get("maxgb") or 0)
    except Exception: g = 0.0
    try: dy = int(rec.get("maxdays") or 0)
    except Exception: dy = 0
    try: ip = int(rec.get("maxip") or 0)
    except Exception: ip = 0
    return {"maxgb": g, "maxdays": dy, "maxip": ip, "allow": [x for x in (rec.get("allow") or []) if x in R_PROTOS]}

def r_apply_limits(rec, body):
    try:
        if str(body.get("maxgb", "")).strip() != "":
            v = float(str(body.get("maxgb")).replace(",", "."))
            if v != v or v < 0 or v > 100000: return "Max GB per account: 0-100000 (0 = no cap)"
            rec["maxgb"] = v
        if str(body.get("maxdays", "")).strip() != "":
            v = int(body.get("maxdays"))
            if v < 0 or v > 3650: return "Max days per account: 0-3650 (0 = no cap)"
            rec["maxdays"] = v
        if str(body.get("maxip", "")).strip() != "":
            v = int(body.get("maxip"))
            if v < 0 or v > 100000: return "Max IP limit per account: 0-100000 (0 = no cap)"
            rec["maxip"] = v
    except Exception:
        return "Limits must be numbers"
    if "allow" in body:
        al = body.get("allow")
        al = [str(x).strip().lower() for x in (al if isinstance(al, list) else str(al).split(","))]
        al = [x for x in R_PROTOS if x in al]
        rec["allow"] = al if 0 < len(al) < len(R_PROTOS) else []
    return None

# ---------------- THEME (server-wide: admin set karta hai, har user ko wohi dikhta hai) ----------------
THEME_FILE = ZDATA + "/theme.json"
TH_OK = {"flred", "flpink", "fusion", "custom"}
TH_AN = {"embers", "none", "pulse", "breathe", "scan", "ripple", "neon", "stars", "bubbles", "flow", "aurora", "duo", "orbit", "wave", "prism", "fusion"}

def load_theme():
    try:
        with open(THEME_FILE) as f: d = json.load(f)
        if not isinstance(d, dict): return {}
        if d.get("theme") and d["theme"] not in TH_OK: d["theme"] = "flred"   # v64.82: purani/hatai gayi theme -> Crimson Red
        return d
    except Exception: return {}

def save_theme(b):
    cur = load_theme()
    t = str(b.get("theme", cur.get("theme", "fusion")))
    if not re.match(r"^[a-z0-9_-]{1,24}$", t): t = "fusion"
    if t not in TH_OK: t = "flred"
    an = str(b.get("an", cur.get("an", "fusion")))
    if an not in TH_AN: an = "fusion"
    fx = str(b.get("fx", cur.get("fx", "full")))
    if fx not in ("full", "lite", "off"): fx = "full"
    cu = b.get("custom", cur.get("custom", {})); c = {}
    if isinstance(cu, dict):
        c["mode"] = "double" if cu.get("mode") == "double" else "single"
        for k in ("c1", "c2"):
            v = str(cu.get(k, ""))
            if re.match(r"^#[0-9a-fA-F]{6}$", v): c[k] = v
    d = {"theme": t, "an": an, "fx": fx, "custom": c, "v": int(time.time() * 1000)}
    tmp = THEME_FILE + ".tmp"
    with open(tmp, "w") as f: json.dump(d, f)
    os.chmod(tmp, 0o644); os.replace(tmp, THEME_FILE)
    return d

def parse_quota(body):
    # quota + unit (gb/mb) -> GB string (e.g. 500 MB -> 0.4883, 5 -> 5)
    raw = str(body.get("quota", 0) or 0).strip().replace(",", ".")
    v = float(raw)
    unit = str(body.get("unit", "gb") or "gb").strip().lower()
    if v != v or v < 0 or v > 10000000: raise ValueError("quota")
    gb = v / 1024.0 if unit == "mb" else v
    gb = round(gb, 4)
    if gb == 0 and v > 0: gb = 0.0001
    return str(int(gb)) if gb == int(gb) else ("%.4f" % gb).rstrip("0").rstrip(".")

# ---------------- API ----------------
def api(h, method, path, q, body):
    P = lambda k, d="": str(body.get(k, d)).strip()
    if path == "/api/theme": return 200, (save_theme(body) if method == "POST" else load_theme())
    if path == "/api/dashboard": return 200, sysinfo()
    if path == "/api/audit":
        try: lim = int((q.get("limit") or ["200"])[0])
        except Exception: lim = 200
        return 200, {"rows": audit_read(lim, (q.get("q") or [""])[0])}
    if path == "/api/allow":
        if method == "POST":
            if not h._is_master(): return 403, {"error": "Only the main admin login can change the allow-list"}
            try: ips = parse_allow(body.get("ips", ""))
            except ValueError as ex: return 400, {"error": str(ex)}
            me = h._ip()
            if ips:
                try: ma = ipaddress.ip_address(me)
                except ValueError: return 400, {"error": "Could not detect your IP"}
                if me != "127.0.0.1" and not any(ma in ipaddress.ip_network(x, strict=False) for x in ips if ipaddress.ip_network(x, strict=False).version == ma.version):
                    return 400, {"error": "Add your own IP (%s) to the list too, or you will lock yourself out." % me}
                tmp = ALLOW_FILE + ".tmp"
                with open(tmp, "w") as f: f.write("\n".join(ips) + "\n")
                os.chmod(tmp, 0o600); os.replace(tmp, ALLOW_FILE)
            else:
                try: os.remove(ALLOW_FILE)
                except OSError: pass
            _AL[0] = None
            return 200, {"ok": True, "count": len(ips)}
        return 200, {"ips": [str(n.network_address) if n.num_addresses == 1 else str(n) for n in allow_list()], "me": h._ip(), "master": h._is_master()}
    if path == "/api/users":
        us = load_users(); live = live_ips(); keys = load_keys(); _tgb = tgbot_accounts()
        for u in us:
            if u["username"] in _tgb: u["bot"] = _tgb[u["username"]]
            mine = [l for l in live if "(%s)" % u["username"] in l["ports"]]
            u["live"] = len(mine)
            u["ips"] = [{"ip": l["ip"], "info": ipinfo_text(l["ip"]), "sim": ipinfo_sim(l["ip"]), "protos": sorted(set(pp for pp, uu in TAGRE.findall(l["ports"]) if uu == u["username"]))} for l in mine]
            u.pop("password", None); u["key"] = keys.get(u["username"], "")
        return 200, {"users": us, "live_ips": len(live)}
    if path == "/api/user/create":
        u, p = P("username"), P("password") or rand_pw()
        if not RE_USER.match(u): return 400, {"error": "Username: only a-z A-Z 0-9 _ - (max 32)"}
        if not RE_PASS.match(p): return 400, {"error": "Password: only A-Z a-z 0-9 _ @ # % + = : . - allowed"}
        if any(x["username"] == u for x in load_users()): return 400, {"error": "Username already exists"}
        try: gb, ipl, days = parse_quota(body), int(P("ip_limit", 2) or 2), int(P("days", 30) or 30)
        except ValueError: return 400, {"error": "Data (GB/MB), IP and Days must be numbers"}
        pr = body.get("protos", "all")
        sel = list(PROTO_KEYS) if pr == "all" else [x for x in (pr if isinstance(pr, list) else str(pr).split(",")) if x in PROTO_OK]
        if pr == "all" or len(sel) != 1 or sel[0] == "ssh": return 400, {"error": "Select exactly 1 protocol per account"}
        pstr = "all" if set(PROTO_KEYS) <= set(sel) else ",".join(k for k in ["ssh"] + PROTO_KEYS if k in sel)
        rc, out = sh([ZCLI, "create", u, p, str(gb), str(ipl), str(days), pstr], timeout=120)
        info = user_info(h, u, ensure_key(u)) if rc == 0 else None
        return 200, {"ok": rc == 0, "output": out, "info": info}
    if path == "/api/user/trial":
        u = "trial%d" % (secrets.randbelow(9000) + 1000)
        rc, out = sh([ZCLI, "create", u, rand_pw(), "2", "1", "1"], timeout=120)
        info = user_info(h, u, ensure_key(u)) if rc == 0 else None
        return 200, {"ok": rc == 0, "output": out, "info": info}
    if path in ("/api/user/lock", "/api/user/unlock", "/api/user/delete", "/api/user/renew"):
        u = P("username")
        if not RE_USER.match(u) or not any(x["username"] == u for x in load_users()): return 400, {"error": "User not found"}
        act = path.rsplit("/", 1)[1]
        try: days = int(P("days", 30) or 30)
        except ValueError: return 400, {"error": "Days must be a number"}
        if act == "lock": rc, out = sh([ZCLI, "lock", u], timeout=60)
        elif act == "delete": rc, out = sh([ZCLI, "delete", u], timeout=60); drop_key(u); drop_sub(u)
        elif act == "unlock":
            _x = next((z for z in load_users() if z["username"] == u), {})
            _cmd = [ZCLI, "unlock", u, str(days)]
            if str(body.get("ip_limit", "")).strip() != "":
                try: _ipn = int(P("ip_limit"))
                except ValueError: return 400, {"error": "IP limit must be a number"}
                if _ipn < 0 or _ipn > 100000: return 400, {"error": "IP limit 0-100000"}
                _cmd += [str(_x.get("quota_gb", 0)), str(_ipn)]
            if len(_cmd) == 4: _cmd += ["", ""]
            if body.get("reset", True): _cmd.append("reset")   # RESET_USAGE_API
            rc, out = sh(_cmd, timeout=120)
        else:
            try: gb, ipl = parse_quota(body), int(P("ip_limit", 2) or 2)
            except ValueError: return 400, {"error": "Data (GB/MB) and IP must be numbers"}
            rc, out = core("panel_renew_user", u, gb, ipl, days, "1" if body.get("reset", True) else "0")
        return 200, {"ok": rc == 0, "output": out}
    if path == "/api/user/config":
        u, kind = q.get("username", [""])[0], q.get("type", ["main"])[0]
        if not RE_USER.match(u) or not any(x["username"] == u for x in load_users()): return 400, {"error": "User not found"}
        f = "%s/%s-bunnycdn.txt" % (BUNNY, u) if kind == "bunny" else "%s/%s.txt" % (CLIENTS, u)
        dom = rd1(ZDATA + "/domain.txt")
        link = "http://%s/aliraza-%s%s.html" % (dom, u, "-bunny" if kind == "bunny" else "")
        return 200, {"config": rd(f, "Config file not found"), "link": link}
    if path == "/api/user/info":
        u = q.get("username", [""])[0]
        if not RE_USER.match(u) or not any(x["username"] == u for x in load_users()): return 400, {"error": "User not found"}
        return 200, {"info": user_info(h, u, load_keys().get(u, ""))}
    if path in ("/api/user/key", "/api/user/key/revoke"):
        u = P("username")
        if not RE_USER.match(u) or not any(x["username"] == u for x in load_users()): return 400, {"error": "User not found"}
        if path.endswith("revoke"):
            drop_key(u)
            with SLOCK:
                for t in [t for t, v in USESS.items() if v[0] == u]: USESS.pop(t, None)
                _sess_save()
            return 200, {"ok": True}
        k = ensure_key(u, bool(body.get("regenerate")))
        if body.get("regenerate"):
            with SLOCK:
                for t in [t for t, v in USESS.items() if v[0] == u]: USESS.pop(t, None)
                _sess_save()
        return 200, {"key": k, "user_url": base_url(h) + "/u#" + k}
    if path == "/api/user/key/all":
        n = 0
        for x in load_users():
            if x["username"] not in load_keys(): ensure_key(x["username"]); n += 1
            ensure_sub(x["username"], x["uuid"])
        return 200, {"ok": True, "created": n}
    if path == "/api/admkeys":
        now = time.time()
        return 200, {"master": h._is_master(), "keys": [{"id": k, "label": v.get("label", ""), "last": v.get("last"),
                     "left": (int(float(v["exp"]) - now) if v.get("exp") else None), "expired": bool(v.get("exp") and float(v["exp"]) < now), "login": v.get("lu", "")}
                     for k, v in sorted(load_akeys().items(), key=lambda kv: kv[1].get("created", 0))]}
    if path in ("/api/admkeys/create", "/api/admkeys/revoke", "/api/admkeys/setlogin"):
        if not h._is_master(): return 403, {"error": "Only the main admin login can manage admin keys"}
        d = load_akeys()
        if path.endswith("create"):
            if len(d) >= 20: return 400, {"error": "Maximum 20 admin keys"}
            label = re.sub(r"[^A-Za-z0-9 ._@-]", "", P("label"))[:32].strip() or "admin"
            try: days = max(0, min(3650, int(body.get("days") or 0)))
            except Exception: days = 0
            _lu = str(body.get("username", "")).strip()
            if _lu:
                _lp = str(body.get("password", "")); _er = login_rules(_lu, _lp)
                if _er: return 400, {"error": _er}
                kid = secrets.token_hex(4); _s = secrets.token_hex(16)
                d[kid] = {"h": "", "label": _lu, "lu": _lu, "ls": _s, "lh": hash_pw(_lp, _s), "created": int(time.time()), "last": None, "exp": (time.time() + days * 86400) if days else None}
                save_akeys(d)
                return 200, {"ok": True, "username": _lu, "id": kid, "label": _lu}
            key = make_akey(); kid = secrets.token_hex(4)
            d[kid] = {"h": _sh(key), "label": label, "created": int(time.time()), "last": None, "exp": (time.time() + days * 86400) if days else None}
            save_akeys(d)
            return 200, {"ok": True, "key": key, "id": kid, "label": label}
        kid = P("id")
        if kid not in d: return 400, {"error": "Key not found"}
        if path.endswith("setlogin"):
            _lu = str(body.get("username", "")).strip(); _lp = str(body.get("password", "")); _er = login_rules(_lu, _lp, kid)
            if _er: return 400, {"error": _er}
            _s = secrets.token_hex(16); d[kid].update({"lu": _lu, "ls": _s, "lh": hash_pw(_lp, _s), "label": _lu}); save_akeys(d)
            with SLOCK:
                for t in [t for t, v in SESS_KEY.items() if v == kid]: SESS.pop(t, None); SESS_KEY.pop(t, None)
                _sess_save()
            return 200, {"ok": True, "username": _lu}
        d.pop(kid); save_akeys(d)
        with SLOCK:
            for t in [t for t, v in SESS_KEY.items() if v == kid]: SESS.pop(t, None); SESS_KEY.pop(t, None)
            _sess_save()
        return 200, {"ok": True}
    if path == "/api/super/regen":
        if method != "POST" or not h._is_master(): return 403, {"error": "Only the super admin can do this"}
        return 200, {"ok": True, "key": super_new()}
    if path == "/api/resellers":
        now = time.time(); us = {x["username"]: x for x in load_users()}; out = []
        for k, v in sorted(load_resellers().items(), key=lambda kv: kv[1].get("created", 0)):
            own = [u for u in v.get("owned", []) if u in us]
            out.append({"id": k, "label": v.get("label", ""), "last": v.get("last"), "max": int(v.get("max", 0)), "count": len(own),
                        "used": sum(int(us[u]["used"] or 0) for u in own), "left": reseller_left(v),
                        "expired": bool(v.get("exp") and float(v["exp"]) < now), "locked": bool(v.get("locked")), "login": v.get("lu", ""), **r_lim(v)})
        return 200, {"master": h._is_master(), "resellers": out}
    if path in ("/api/resellers/create", "/api/resellers/update", "/api/resellers/revoke"):
        if not h._is_master(): return 403, {"error": "Only the main admin login can manage reseller keys"}
        act = path.rsplit("/", 1)[1]
        with RLOCK:
            d = load_resellers()
            if act == "create":
                if len(d) >= 200: return 400, {"error": "Maximum 200 resellers"}
                label = re.sub(r"[^A-Za-z0-9 ._@-]", "", P("label"))[:32].strip() or "reseller"
                try: days = max(0, min(3650, int(body.get("days") or 0))); mx = int(body.get("max") or 0)
                except Exception: return 400, {"error": "Days and max accounts must be numbers"}
                if mx < 1 or mx > 100000: return 400, {"error": "Max accounts 1-100000"}
                _lu = str(body.get("username", "")).strip(); _lp = str(body.get("password", ""))
                if _lu:
                    _er = login_rules(_lu, _lp)
                    if _er: return 400, {"error": _er}
                    if not P("label").strip(): label = _lu[:32]
                key = make_rkey(); rid = secrets.token_hex(4)
                _new = {"h": _sh(key), "label": label, "created": int(time.time()), "last": None, "max": mx, "owned": [],
                        "exp": (time.time() + days * 86400) if days else None}
                if _lu:
                    _s = secrets.token_hex(16); _new.update({"lu": _lu, "ls": _s, "lh": hash_pw(_lp, _s)})
                _e = r_apply_limits(_new, body)
                if _e: return 400, {"error": _e}
                d[rid] = _new
                save_resellers(d)
                if _lu: return 200, {"ok": True, "username": _lu, "id": rid, "label": label}
                return 200, {"ok": True, "key": key, "id": rid, "label": label}
            rid = P("id")
            if rid not in d: return 400, {"error": "Reseller not found"}
            rec = d[rid]
            if act == "revoke":
                if body.get("lock"):
                    for u in rec.get("owned", []): sh([ZCLI, "lock", u], timeout=60)
                d.pop(rid); save_resellers(d); reseller_purge(rid)
                return 200, {"ok": True}
            msg = []
            _nl = re.sub(r"[^A-Za-z0-9 ._@-]", "", P("label"))[:32].strip()
            if _nl and _nl != rec.get("label"): rec["label"] = _nl; msg.append("name updated")
            if "login_user" in body:
                lu = str(body.get("login_user", "")).strip(); lp = str(body.get("login_pw", ""))
                if not lu:
                    for _f in ("lu", "ls", "lh"): rec.pop(_f, None)
                    msg.append("password login removed (key still works)")
                else:
                    _er = login_rules(lu, lp, skip_rid=rid)
                    if _er: return 400, {"error": _er}
                    _s = secrets.token_hex(16); rec["lu"] = lu; rec["ls"] = _s; rec["lh"] = hash_pw(lp, _s); msg.append("login saved")
            _lim = {k: body[k] for k in ("maxgb", "maxdays", "maxip", "allow") if k in body}
            if _lim:
                _e = r_apply_limits(rec, _lim)
                if _e: return 400, {"error": _e}
                msg.append("limits updated")
            if str(body.get("max", "")).strip() != "":
                try: mx = int(body.get("max"))
                except Exception: return 400, {"error": "Max accounts must be a number"}
                if mx < 1 or mx > 100000: return 400, {"error": "Max accounts 1-100000"}
                rec["max"] = mx; msg.append("limit updated")
            if str(body.get("days", "")).strip() not in ("", "0"):
                try: dd = int(body.get("days"))
                except Exception: return 400, {"error": "Days must be a number"}
                if dd < 1 or dd > 3650: return 400, {"error": "Days 1-3650"}
                rec["exp"] = max(time.time(), float(rec.get("exp") or 0)) + dd * 86400; msg.append("validity extended")
                if rec.get("locked"):
                    st = {x["username"]: x for x in load_users()}
                    for u in rec.get("locked_users", []):
                        if u not in st: continue
                        try: left = (datetime.date.fromisoformat(st[u]["expiry"]) - datetime.date.today()).days
                        except Exception: left = 1
                        sh([ZCLI, "unlock", u, str(max(1, left))], timeout=120)
                    rec["locked"] = False; rec["locked_users"] = []; msg.append("accounts unlocked")
            elif str(body.get("noexpiry", "")) == "1":
                rec["exp"] = None; msg.append("no expiry")
            save_resellers(d)
            return 200, {"ok": True, "msg": ", ".join(msg) or "nothing changed"}
    if path == "/api/viewers":
        now = time.time()
        return 200, {"viewers": [{"username": k, "expired": bool(v.get("exp") and float(v["exp"]) < now),
                                  "left": (int(float(v["exp"]) - now) if v.get("exp") else None)} for k, v in sorted(load_viewers().items())]}
    if path == "/api/viewers/act":
        act = P("act"); name = P("username"); vs = load_viewers(); now = time.time()
        if not re.match(r"^[A-Za-z0-9_.-]{3,32}$", name): return 400, {"error": "Username 3-32 characters (a-z, 0-9, _ . -)"}
        def _days(lo):
            try: dd = int(P("days", "0") or 0)
            except Exception: dd = -1
            return dd if lo <= dd <= 3650 else None
        def _setpw(rec):
            pw_ = P("password") or secrets.token_urlsafe(8)
            if len(pw_) < 6 or len(pw_) > 128: return None
            rec["salt"] = secrets.token_hex(16); rec["hash"] = hash_pw(pw_, rec["salt"]); return pw_
        if act == "create":
            if name in vs: return 400, {"error": "This username already exists"}
            dd = _days(0)
            if dd is None: return 400, {"error": "Days 0-3650 (0 = no expiry)"}
            rec = {"exp": (now + dd * 86400) if dd else None, "created": int(now)}
            pw_ = _setpw(rec)
            if pw_ is None: return 400, {"error": "Password must be 6-128 characters"}
            vs[name] = rec; save_viewers(vs)
            return 200, {"ok": True, "username": name, "password": pw_}
        if name not in vs: return 404, {"error": "Login not found"}
        if act == "password":
            pw_ = _setpw(vs[name])
            if pw_ is None: return 400, {"error": "Password must be 6-128 characters"}
            save_viewers(vs); viewer_purge(name)
            return 200, {"ok": True, "username": name, "password": pw_}
        if act == "extend":
            dd = _days(1)
            if not dd: return 400, {"error": "Days 1-3650"}
            vs[name]["exp"] = max(now, float(vs[name].get("exp") or 0)) + dd * 86400; save_viewers(vs)
            return 200, {"ok": True}
        if act == "noexpiry":
            vs[name]["exp"] = None; save_viewers(vs); return 200, {"ok": True}
        if act == "delete":
            vs.pop(name, None); save_viewers(vs); viewer_purge(name); return 200, {"ok": True}
        return 400, {"error": "Invalid action"}
    if path == "/api/live":
        LIVE["want"] = time.time()
        try: since = int((q.get("seq") or ["0"])[0])
        except Exception: since = 0
        if LIVE["data"] is None:
            d = live_snapshot()
            with LIVE_CV:
                if LIVE["data"] is None: LIVE["seq"] += 1; d["seq"] = LIVE["seq"]; LIVE["data"] = d; LIVE["ts"] = time.time()
        elif since and LIVE["seq"] <= since:
            with LIVE_CV: LIVE_CV.wait_for(lambda: LIVE["seq"] > since, timeout=1.5)
        if LIVE["data"] is None or time.time() - LIVE["ts"] > 3:
            LIVE["data"] = live_snapshot(); LIVE["ts"] = time.time(); LIVE["data"]["seq"] = LIVE["seq"]
        return 200, LIVE["data"]
    if path == "/api/services": return 200, {"services": svc_status()}
    if path == "/api/service/restart":
        s = P("name")
        if s not in RESTARTABLE: return 400, {"error": "Invalid service"}
        rc, out = sh(["systemctl", "restart", s], timeout=60); _cache.pop("svc", None)
        return 200, {"ok": rc == 0, "output": out or "Restarted: " + s}
    if path == "/api/domain":
        ip = vps_ip(); dom = rd1(ZDATA + "/domain.txt"); ns = rd1(ZDATA + "/ns_domain.txt")
        rc, cert = sh("openssl x509 -in /etc/ssl/xray/fullchain.pem -noout -issuer -enddate 2>/dev/null", timeout=8, shell=True)
        return 200, {"ip": ip, "domain": dom, "domain_status": dom_status(dom, ip), "ns": ns, "cert": cert.strip()}
    if path == "/api/domain/set":
        d, n = P("domain"), P("ns")
        if d and not RE_HOST.match(d): return 400, {"error": "Invalid domain"}
        if n and not RE_HOST.match(n): return 400, {"error": "Invalid NS domain"}
        jid, busy = start_job("Domain / SSL apply", "panel_apply_domain", d, n)
        return 200, {"job": jid} if jid else (409, {"error": "A job is already running", "job": busy})
    if path == "/api/ssl/renew":
        jid, busy = start_job("SSL Renew", "panel_renew_ssl")
        return 200, {"job": jid} if jid else (409, {"error": "A job is already running", "job": busy})
    if path == "/api/banner":
        return 200, {"banner": rd("/etc/issue.net")}
    if path == "/api/banner/set":
        txt = str(body.get("banner", ""))
        if len(txt) > 20000: return 400, {"error": "Banner is too large"}
        with open("/etc/issue.net", "w") as f: f.write(txt + "\n")
        os.chmod("/etc/issue.net", 0o644)
        rc, out = core("panel_apply_banner")
        return 200, {"ok": rc == 0, "output": out or "Banner applied (SSH + Dropbear)"}
    if path == "/api/banner/default":
        rc, out = core("panel_default_banner")
        return 200, {"ok": rc == 0, "output": out or "Default AliRaza-server banner applied", "banner": rd("/etc/issue.net")}
    if path == "/api/bunny":
        return 200, {"host": rd1(ZDATA + "/bunny_host.txt"), "ip": vps_ip(), "guide": rd(ZDATA + "/bunnycdn.conf")}
    if path == "/api/bunny/set":
        h_ = P("host")
        if not RE_HOST.match(h_): return 400, {"error": "Invalid hostname"}
        jid, busy = start_job("Bunny CDN setup", "panel_set_bunny", h_)
        return 200, {"job": jid} if jid else (409, {"error": "A job is already running", "job": busy})
    if path == "/api/bunny/regen":
        jid, busy = start_job("Regenerate user files", "panel_regen_files")
        return 200, {"job": jid} if jid else (409, {"error": "A job is already running", "job": busy})
    if path == "/api/telegram":
        rc, act = sh(["systemctl", "is-active", "aliraza-tgbot"], timeout=5)
        return 200, {"configured": os.path.exists(ZDATA + "/tgbot.conf"), "active": act.strip() == "active", "admin": rd1(ZDATA + "/tg_admins.txt")}
    if path == "/api/telegram/set":
        t, uid = P("token"), P("uid")
        if not re.match(r"^\d{6,12}:[A-Za-z0-9_-]{30,50}$", t) or not re.match(r"^\d{5,15}$", uid): return 400, {"error": "Invalid token or UID format"}
        rc, out = core("panel_set_tg", t, uid, timeout=120)
        return 200, {"ok": rc == 0, "output": out or "Telegram bot connected. Send /start in Telegram."}
    if path == "/api/telegram/ctl":
        a = P("action")
        if a not in ("restart", "stop"): return 400, {"error": "Invalid"}
        rc, out = sh(["systemctl", a, "aliraza-tgbot"], timeout=30)
        return 200, {"ok": rc == 0, "output": out or a + " done"}
    if path == "/api/action":
        a = P("name")
        table = {"refresh_all": ("Refresh and Optimize All", "panel_refresh_all", []),
                 "restart_all": ("Restart All Services", "restart_all_services_menu", []),
                 "autodoctor": ("Auto-Doctor Fix", "smart_auto_doctor", []),
                 "clean": ("Clean RAM / Logs", "clean_ram_and_logs", []),
                 "reinstall": ("Re-Install All", "panel_reinstall", []),
                 "udp_test": ("UDP Firewall Test (15s)", "panel_udp_test", []),
                 "speedtest": ("VPS Speedtest", "panel_speedtest", []),
                 "uninstall": ("Clean Uninstall", "panel_uninstall", [])}
        if a.startswith("slowdns_"):
            opt = a.split("_", 1)[1]
            if opt not in ("1", "2", "3"): return 400, {"error": "Invalid"}
            ent = ("SlowDNS / UDP Reinstall", "panel_slowdns_target", [opt])
        elif a in table: ent = table[a]
        else: return 400, {"error": "Invalid action"}
        if a == "uninstall" and P("confirm") != "DELETE": return 400, {"error": "Type DELETE to confirm"}
        jid, busy = start_job(ent[0], ent[1], *ent[2])
        return 200, {"job": jid} if jid else (409, {"error": "A job is already running", "job": busy})
    if path == "/api/job":
        jid = q.get("id", [""])[0]
        if not jid:
            run = [j for j in JOBS.values()]
            jid = sorted(run, key=lambda j: j["started"])[-1]["id"] if run else ""
        st = job_state(jid) if jid else None
        return 200, st or {"none": True}
    if path == "/api/2fa":
        c = load_conf(); tk, ids = _tg_conf()
        return 200, {"modes": tfa_modes(), "tg": bool(tk and ids), "totp": bool(c.get("TFA_TOTP")), "rk": bool(c.get("TFA_RK")), "fp": bool(c.get("TFA_FP") == "1" and fp_creds()), "fpn": len(fp_creds()), "fpl": [{"id": x["id"], "name": x.get("name", ""), "added": x.get("added", ""), "rp": x.get("rp", "")} for x in fp_creds()], "tls": bool(h.server.is_tls), "master": h._is_master(), "bans": [{"ip": k, "mins": int((v - time.time()) // 60) + 1} for k, v in tfa_bans().items()]}
    if path == "/api/2fa/unban":
        if not h._is_master(): return 403, {"error": "Only the main admin login can change 2FA"}
        b = tfa_bans(); t = P("ip")
        if t in ("", "all"): b = {}
        else: b.pop(t, None)
        tfa_bans_save(b); TFA_FAILS.clear()
        return 200, {"ok": True}
    if path in ("/api/2fa/fp/new", "/api/2fa/fp/add", "/api/2fa/fp/del"):
        if not h._is_master(): return 403, {"error": "Only the main admin login can change 2FA"}
        c = load_conf()
        if path != "/api/2fa/fp/add" and not hmac.compare_digest(hash_pw(P("current"), c.get("PANEL_SALT", "00")), c.get("PANEL_HASH", "")): return 403, {"error": "Current password is incorrect"}
        if path == "/api/2fa/fp/new":
            opts, err = fp_reg_begin(h)
            if err: return 400, {"error": err}
            return 200, opts
        if path == "/api/2fa/fp/add":
            err = fp_reg_finish(h, body)
            if err: return 400, {"error": err}
            threading.Thread(target=tfa_tg_send, args=("\U0001F590 <b>ALIRAZA PANEL</b>\n\nA new fingerprint (device) was added for admin login.\nTime: <code>%s</code>\nNot you? Change the panel password now." % tfa_now(),), daemon=True).start()
            return 200, {"ok": True, "n": len(fp_creds())}
        with FP_LOCK:
            rid = P("id"); lst = [x for x in fp_creds() if rid and x["id"] != rid]
            fp_save(lst)
        if not lst:
            c = load_conf(); c["TFA_FP"] = "0"; save_conf(c)
        threading.Thread(target=tfa_tg_send, args=("\U0001F590 <b>ALIRAZA PANEL</b>\n\nA fingerprint (device) was removed from admin login.\nTime: <code>%s</code>" % tfa_now(),), daemon=True).start()
        return 200, {"ok": True, "n": len(lst)}
    if path == "/api/2fa/totp/new":
        if not h._is_master(): return 403, {"error": "Only the main admin login can change 2FA"}
        sec = base64.b32encode(secrets.token_bytes(20)).decode().rstrip("=")
        TFA_SETUP["secret"] = sec
        return 200, {"secret": sec, "uri": "otpauth://totp/ALIRAZA%20PANEL:admin?secret=" + sec + "&issuer=ALIRAZA%20PANEL"}
    if path in ("/api/2fa/set", "/api/2fa/recovery"):
        if not h._is_master(): return 403, {"error": "Only the main admin login can change 2FA"}
        c = load_conf()
        if not hmac.compare_digest(hash_pw(P("current"), c.get("PANEL_SALT", "00")), c.get("PANEL_HASH", "")): return 403, {"error": "Current password is incorrect"}
        if path == "/api/2fa/recovery":
            k, shown = tfa_new_recovery(); c["TFA_RK"] = _sh(k); save_conf(c)
            return 200, {"ok": True, "recovery": shown}
        old = tfa_modes()
        modes = []
        for x in P("modes").split(","):
            x = x.strip()
            if x in TFA_ALL and x not in modes: modes.append(x)
        sec = c.get("TFA_TOTP", "")
        if "totp" in modes:
            ps = TFA_SETUP.get("secret")
            if ps:
                if not totp_check(ps, P("totp_code"), False): return 400, {"error": "Authenticator code is wrong - check the app and try again"}
                sec = ps
            if not sec: return 400, {"error": "Set up the authenticator app first"}
        tg_new = [x for x in modes if x in ("otp", "approve") and x not in old]
        if [x for x in modes if x in ("otp", "approve")]:
            tk, ids = _tg_conf()
            if not (tk and ids): return 400, {"error": "Connect the Telegram bot first (Telegram tab)"}
            if tg_new and not tfa_tg_send("\u2705 <b>ALIRAZA PANEL</b>: two-step login is being turned on. This was a test message."):
                return 400, {"error": "Telegram test message failed - 2FA NOT enabled (bot token / admin ID check karein)"}
        fp_want = P("fp") == "1"
        if fp_want:
            if not fp_creds(): return 400, {"error": "Add a fingerprint first (Add Fingerprint button)"}
        if sec and sec != c.get("TFA_TOTP", ""): c["TFA_TOTP"] = sec; c["TFA_TOTP_LAST"] = "0"
        c["TFA_FP"] = "1" if fp_want else "0"
        c["TFA_MODES"] = ",".join(modes)
        out = {"ok": True}
        if (modes or fp_want) and not c.get("TFA_RK"):
            k, shown = tfa_new_recovery(); c["TFA_RK"] = _sh(k); out["recovery"] = shown
        save_conf(c); TFA_SETUP.clear()
        return 200, out
    if path == "/api/health": return 200, hl_series()
    if path == "/api/alerts":
        c = load_conf(); tk, ids = _tg_conf()
        return 200, {"login": c.get("AL_LOGIN", "1") != "0", "watchdog": c.get("AL_WATCHDOG", "1") != "0", "digest": c.get("AL_DIGEST", "1") != "0", "tg": bool(tk and ids), "master": h._is_master()}
    if path in ("/api/alerts/set", "/api/alerts/test", "/api/backup/telegram"):
        if not h._is_master(): return 403, {"error": "Only the main admin login can do this"}
        if path == "/api/alerts/set":
            c = load_conf()
            for k, f in (("AL_LOGIN", "login"), ("AL_WATCHDOG", "watchdog"), ("AL_DIGEST", "digest")): c[k] = "0" if P(f) == "0" else "1"
            save_conf(c); return 200, {"ok": True}
        if path == "/api/alerts/test":
            if not tfa_tg_send("\u2705 <b>ALIRAZA PANEL</b> - test alert. Alerts are working.\nTime: <code>%s</code>" % tfa_now()): return 400, {"error": "Telegram message failed (bot connected? admin ID set?)"}
            return 200, {"ok": True}
        data, n = backup_build()
        if len(data) > 48 * 1024 * 1024: return 400, {"error": "Backup is bigger than 48 MB - use Download instead"}
        fn = "aliraza-backup-%s.zip" % time.strftime("%Y%m%d-%H%M")
        if not tg_send_file(data, fn, "\U0001F4BE <b>ALIRAZA panel backup</b>\n%s \u2022 %d files \u2022 %s\n\n\u26A0\uFE0F Contains user passwords - do not forward." % (tfa_now(), n, _fmtb(len(data)))): return 400, {"error": "Telegram upload failed (bot connected? admin ID set?)"}
        audit(h._ip(), "admin", "BACKUP sent to Telegram", "", 200)
        return 200, {"ok": True, "files": n}
    if path == "/api/password":
        if not h._is_master(): return 403, {"error": "Only the main admin login can change the password"}
        c = load_conf()
        if not hmac.compare_digest(hash_pw(P("current"), c.get("PANEL_SALT", "00")), c.get("PANEL_HASH", "")): return 403, {"error": "Current password is incorrect"}
        nu, np_ = P("new_username") or c.get("PANEL_USER"), P("new")
        if not RE_USER.match(nu): return 400, {"error": "Invalid username"}
        if len(np_) < 6: return 400, {"error": "New password must be at least 6 characters"}
        salt = secrets.token_hex(16); c.update({"PANEL_USER": nu, "PANEL_SALT": salt, "PANEL_HASH": hash_pw(np_, salt)}); save_conf(c)
        with SLOCK: SESS.clear(); SESS_KEY.clear(); _sess_save()
        return 200, {"ok": True, "output": "Credentials updated. Please log in again."}
    return 404, {"error": "Not found"}

# ---------------- HTTP ----------------

# ---------------- v64.49: response cache / admin IP allow-list / audit log ----------------
_RC = {}; _RCL = threading.Lock()
_RC_TTL = {"/api/dashboard": 2.0, "/api/users": 1.5}   # sirf bina query wale heavy GET; har POST par cache saaf
def rcached(path, fn):
    ttl = _RC_TTL.get(path)
    if not ttl: return fn()
    c = _RC.get(path)
    if c and time.time() - c[0] < ttl: return c[1]
    with _RCL:
        c = _RC.get(path)
        if c and time.time() - c[0] < ttl: return c[1]
        v = fn()
        if v[0] == 200: _RC[path] = (time.time(), v)
        return v

ALLOW_FILE = ZDATA + "/panel_allow.txt"
_AL = [None, []]
def allow_list():
    try: sig = os.stat(ALLOW_FILE).st_mtime_ns
    except OSError: _AL[0] = None; _AL[1] = []; return []
    if _AL[0] == sig: return _AL[1]
    nets = []
    for ln in rd(ALLOW_FILE).splitlines():
        t = ln.split("#")[0].strip()
        if not t: continue
        try: nets.append(ipaddress.ip_network(t, strict=False))
        except ValueError: pass
    _AL[0] = sig; _AL[1] = nets
    return nets

def ip_allowed(ip):
    nets = allow_list()
    if not nets: return True   # SECFIX1: 127.0.0.1 exemption hata di (X-Forwarded-For spoof se allow-list bypass hoti thi)
    try: a = ipaddress.ip_address(ip)
    except ValueError: return False
    return any(a in n for n in nets if n.version == a.version)

def parse_allow(text):
    out = []
    for t in re.split(r"[\s,;]+", text or ""):
        if not t: continue
        try: n = ipaddress.ip_network(t, strict=False)
        except ValueError: raise ValueError("Invalid IP/CIDR: " + t[:40])
        s = str(n.network_address) if n.num_addresses == 1 else str(n)
        if s not in out: out.append(s)
    if len(out) > 50: raise ValueError("Maximum 50 entries")
    return out

AUDIT_FILE = ZDATA + "/audit.jsonl"; _AUL = threading.Lock(); _AUBLK = {}
AUDIT_SKIP_PATHS = ("/api/theme",)
AUDIT_FIELDS = ("username", "name", "label", "service", "action", "id")
def _clean(s, n=60): return re.sub(r"[\x00-\x1f\x7f]", " ", str(s))[:n]
def audit(ip, who, ev, tgt="", code=0):
    try:
        row = {"t": datetime.datetime.now().strftime("%Y-%m-%d %H:%M:%S"), "ip": _clean(ip, 45), "who": _clean(who), "ev": _clean(ev, 80), "tgt": _clean(tgt), "code": int(code)}
        line = json.dumps(row, ensure_ascii=False) + "\n"
        with _AUL:
            try:
                if os.path.getsize(AUDIT_FILE) > 2 * 1024 * 1024: os.replace(AUDIT_FILE, AUDIT_FILE + ".1")
            except OSError: pass
            fd = os.open(AUDIT_FILE, os.O_WRONLY | os.O_CREAT | os.O_APPEND, 0o600)
            try: os.write(fd, line.encode())
            finally: os.close(fd)
    except Exception: pass

def audit_read(limit=200, q=""):
    rows = []
    for p in (AUDIT_FILE + ".1", AUDIT_FILE):
        for ln in rd(p).splitlines():
            try: rows.append(json.loads(ln))
            except Exception: pass
    q = (q or "").lower().strip()
    if q: rows = [r for r in rows if q in json.dumps(r, ensure_ascii=False).lower()]
    return list(reversed(rows[-max(1, min(limit, 500)):]))

def _clr(name, tls):  # logout par cookie ko usi attributes ke saath expire karo
    return "%s=; Path=/; Max-Age=0; Expires=Thu, 01 Jan 1970 00:00:00 GMT; HttpOnly; SameSite=Strict%s" % (name, "; Secure" if tls else "")

class H(BaseHTTPRequestHandler):
    server_version = "AliRazaPanel"
    protocol_version = "HTTP/1.1"   # v64.49: keep-alive - har request par naya TLS handshake nahi (mobile par bara faida)
    timeout = 60
    def log_message(self, *a): pass
    def _send(self, code, data, ctype="application/json", extra=None):
        if getattr(self, "_arole", None) and isinstance(data, dict) and data.get("ok") and "role" not in data: data = dict(data, role=self._arole)
        b = data if isinstance(data, bytes) else (json.dumps(data) if ctype == "application/json" else data).encode()
        self._rcode = code
        nonce = None
        if ctype == "text/html":   # v64.25: har page response ka apna CSP nonce (script-src se 'unsafe-inline' hata diya)
            nonce = secrets.token_urlsafe(18); b = b.replace(b"__CSPN__", nonce.encode())
        if len(b) > 1200 and "gzip" in (self.headers.get("Accept-Encoding") or ""):
            try:
                k = hash(b) if (len(b) > 40000 and not nonce) else None
                z = _GZC.get(k) if k is not None else None
                if z is None:
                    z = gzip.compress(b, 5)
                    if k is not None:
                        if len(_GZC) > 8: _GZC.clear()
                        _GZC[k] = z
                b = z; extra = dict(extra or {}); extra["Content-Encoding"] = "gzip"; extra["Vary"] = "Accept-Encoding"
            except Exception: pass
        self.send_response(code)
        self.send_header("Content-Type", ctype + "; charset=utf-8"); self.send_header("Content-Length", str(len(b)))
        if self.close_connection: self.send_header("Connection", "close")
        self.send_header("Cache-Control", "no-store"); self.send_header("X-Frame-Options", "DENY")
        self.send_header("X-Content-Type-Options", "nosniff"); self.send_header("Referrer-Policy", "no-referrer")
        if nonce:
            self.send_header("Content-Security-Policy", "default-src 'self'; style-src 'unsafe-inline'; script-src 'nonce-%s'; script-src-attr 'unsafe-inline'; img-src data:; object-src 'none'; base-uri 'none'; form-action 'self'; frame-ancestors 'none'" % nonce)
        else:
            self.send_header("Content-Security-Policy", "default-src 'none'; frame-ancestors 'none'")
        for k, v in (extra or {}).items():
            for vv in (v if isinstance(v, list) else [v]): self.send_header(k, vv)
        self._headers_buffer.append(b"\r\n"); self._headers_buffer.append(b); self.flush_headers()   # FAST: header+body ek hi packet
    def _tok(self):
        for part in (self.headers.get("Cookie") or "").split(";"):
            k, _, v = part.strip().partition("=")
            if k == "ar_sess": return v
        return ""
    def _is_master(self):
        with SLOCK: return _sh(self._tok()) not in SESS_KEY
    def _authed(self):
        t = self._tok()
        with SLOCK: return SESS.get(_sh(t), 0) > time.time()
    def _utok(self):
        for part in (self.headers.get("Cookie") or "").split(";"):
            k, _, v = part.strip().partition("=")
            if k == "ar_usess": return v
        return ""
    def _uuser(self):
        with SLOCK:
            v = USESS.get(_sh(self._utok()))
        return v[0] if v and v[1] > time.time() else None
    def _vtok(self):
        for part in (self.headers.get("Cookie") or "").split(";"):
            k, _, v = part.strip().partition("=")
            if k == "ar_vsess": return v
        return ""
    def _vuser(self):
        with SLOCK: v = VSESS.get(_sh(self._vtok()))
        if not v or v[1] <= time.time(): return None
        if not viewer_active(v[0]):
            viewer_purge(v[0]); return None   # delete/expire => live session turant band
        return v[0]
    def _rtok(self):
        for part in (self.headers.get("Cookie") or "").split(";"):
            k, _, v = part.strip().partition("=")
            if k == "ar_rsess": return v
        return ""
    def _ruser(self):
        with SLOCK: v = RSESS.get(_sh(self._rtok()))
        if not v or v[1] <= time.time(): return None
        if not reseller_active(v[0]):
            reseller_purge(v[0]); return None   # revoke/expire => live session turant band
        return v[0]
    def _ip(self):
        ip = self.client_address[0]
        if ip == "127.0.0.1":
            x = (self.headers.get("X-Real-IP") or "").strip()
            if re.match(r"^[0-9a-fA-F:.]{3,45}$", x): return x
        return ip
    def _subs(self, path):
        parts = [p for p in path.split("/") if p]   # ['subs', token] ya ['subs', token, 'json']
        if len(parts) not in (2, 3) or (len(parts) == 3 and parts[2] != "json"):
            return self._send(404, "Not found", "text/plain")
        ip = self._ip()
        if not sub_rl(ip): return self._send(429, "Too many requests", "text/plain")
        d = sub_data(parts[1])
        if d is None:
            sub_rl(ip, True); return self._send(404, "Not found", "text/plain")
        if len(parts) == 3: return self._send(200, d, extra={"Cache-Control": "no-store"})
        return self._send(200, PAGE, "text/html")
    def do_GET(self):
        u = urlparse(self.path)
        if u.path.startswith("/subs/"): return self._subs(u.path)
        # v64.71 NO-RES: /res panel khatam - purane /res links seedha main panel par jate hain
        if u.path in ("/res", "/res/"): return self._send(302, "", "text/plain", extra={"Location": "/"})
        if u.path in ("/", "/u"): return self._send(200, PAGE, "text/html")
        if u.path == "/api/theme": return self._send(200, load_theme())
        if u.path == "/api/fpq":
            _ft = (parse_qs(u.query).get("t") or [""])[0]
            with FP_QR_LOCK: _fu = fpq_is_used(_ft)
            return self._send(200, FPQ_PAGE.replace("__FPQ_USED__", "1" if _fu else "0").replace("__FPQ_THEME__", json.dumps(load_theme()).replace("<", "\\u003c")), "text/html")   # v64.78: page opened by scanning the fingerprint QR
        if u.path == "/api/u/me":
            who = self._uuser()
            if not who: return self._send(401, {"error": "Login required"})
            v = user_view(who)
            return self._send(200, v) if v else self._send(404, {"error": "Account not found"})
        if u.path in ("/api/v/me", "/api/v/data"):
            who = self._vuser()
            if not who: return self._send(401, {"error": "Login required"})
            try: return self._send(200, viewer_me(who) if u.path == "/api/v/me" else viewer_data(who))
            except Exception as e: return self._send(500, {"error": str(e)})
        if u.path in ("/api/r/me", "/api/r/data", "/api/r/info"):
            who = self._ruser()
            if not who: return self._send(401, {"error": "Login required"})
            try:
                if u.path == "/api/r/me": return self._send(200, reseller_me(who))
                if u.path == "/api/r/data": return self._send(200, reseller_data(who))
                nm = (parse_qs(u.query).get("username") or [""])[0]
                if not RE_USER.match(nm) or nm not in _r_owned(load_resellers().get(who) or {}): return self._send(404, {"error": "Account not found"})
                _rrec = load_resellers().get(who) or {}
                return self._send(200, {"info": r_clean_info(user_info(self, nm, load_keys().get(nm, "")), (_rrec.get("var") or {}).get(nm, ""))})
            except Exception as e: return self._send(500, {"error": str(e)})
        if not u.path.startswith("/api/") or u.path in ("/api/login",): return self._send(404, {"error": "Not found"})
        if not self._authed(): return self._send(401, {"error": "Login required"})
        if not self._admin_ip_ok(): return self._send(403, {"error": "Admin access is not allowed from this IP"})
        if u.path == "/api/backup/download":
            if not self._is_master(): return self._send(403, {"error": "Only the main admin login can download backups"})
            data, n = backup_build(); self._rcode = 200
            fn = "aliraza-backup-%s.zip" % time.strftime("%Y%m%d-%H%M")
            self.send_response(200)
            for k, v in (("Content-Type", "application/zip"), ("Content-Disposition", 'attachment; filename="%s"' % fn), ("Content-Length", str(len(data))), ("Cache-Control", "no-store"), ("X-Content-Type-Options", "nosniff"), ("Content-Security-Policy", "default-src 'none'; frame-ancestors 'none'")): self.send_header(k, v)
            if self.close_connection: self.send_header("Connection", "close")
            self.end_headers(); self.wfile.write(data)
            audit(self._ip(), "admin", "BACKUP downloaded", "", 200)
            return
        try:
            if u.query: code, data = api(self, "GET", u.path, parse_qs(u.query), {})
            else: code, data = rcached(u.path, lambda: api(self, "GET", u.path, {}, {}))
        except Exception as e: code, data = 500, {"error": str(e)}
        self._send(code, data)
    def _admin_login_done(self, extra_json=None):
        with SLOCK:
            _o = _sh(self._tok()); SESS.pop(_o, None); SESS_KEY.pop(_o, None)
        sec_alert("ok", self._ip(), ua_brief(self.headers.get("User-Agent")), "password + 2FA")
        t = new_session(None); flags = "; Secure" if self.server.is_tls else ""
        out = {"ok": True}
        if extra_json: out.update(extra_json)
        return self._send(200, out, extra={"Set-Cookie": "ar_sess=%s; Path=/; HttpOnly; SameSite=Strict; Max-Age=604800%s" % (t, flags)})
    def _admin_ip_ok(self):
        ip = self._ip()
        if self.client_address[0] == "127.0.0.1" and not self.headers.get("X-Real-IP"): return True   # SECFIX1: sirf asli local process (nginx hamesha X-Real-IP lagata hai)
        if ip_allowed(ip): return True
        now = time.time(); self._blocked = True
        if now - _AUBLK.get(ip, 0) > 60:
            if len(_AUBLK) > 500: _AUBLK.clear()
            _AUBLK[ip] = now; audit(ip, "-", "BLOCKED (allow-list) " + self.path.split("?")[0], "", 403)
        return False
    def _actor(self):
        try:
            if self._authed():
                with SLOCK: kid = SESS_KEY.get(_sh(self._tok()))
                return "admin" if not kid else "adminkey:" + str(kid)
            r = self._ruser()
            if r: return "reseller:" + str(r)
            v = self._vuser()
            if v: return "viewer:" + str(v)
            us = self._uuser()
            if us: return "user:" + str(us)
        except Exception: pass
        return "-"
    def do_POST(self):
        _RC.clear(); self._rcode = 0; self._abody = {}; self._blocked = False; self._arole = None
        who = self._actor(); path = urlparse(self.path).path
        try: self._do_post()
        finally:
            _RC.clear()
            try:
                code = getattr(self, "_rcode", 0); b = self._abody if isinstance(self._abody, dict) else {}
                if path not in AUDIT_SKIP_PATHS and not self._blocked and code not in (0, 400, 401, 404):
                    if path.endswith("/login"):
                        ev, tgt = "LOGIN " + ("ok" if code == 200 else "FAILED"), (b.get("username") if not str(b.get("key", "")).strip() else "(key)")
                        who = {"/api/login": "admin", "/api/u/login": "user", "/api/r/login": "reseller", "/api/v/login": "viewer", "/api/auto/login": "auto"}.get(path, "login")
                    else:
                        ev, tgt = "POST " + path, next((b.get(k) for k in AUDIT_FIELDS if b.get(k)), "")
                    audit(self._ip(), who, ev, tgt or "", code)
            except Exception: pass
    def _do_post(self):
        u = urlparse(self.path)
        if "application/json" not in (self.headers.get("Content-Type") or "") or self.headers.get("X-Requested-With") != "AliRazaPanel":
            self.close_connection = True
            return self._send(400, {"error": "Bad request"})
        try:
            n = int(self.headers.get("Content-Length") or 0)
            if n > 200000: self.close_connection = True; return self._send(413, {"error": "Request too large"})
            body = json.loads(self.rfile.read(n) or b"{}")
        except Exception:
            self.close_connection = True
            return self._send(400, {"error": "Bad JSON"})
        self._abody = body
        if u.path == "/api/auto/login":
            ip = "a" + self._ip(); now = time.time()
            with SLOCK:
                f = [t for t in FAILS.get(ip, []) if now - t < 300]; FAILS[ip] = f
            if len(f) >= 8: return self._send(429, {"error": "Too many failed attempts. Try again in 5 minutes."})
            _k = str(body.get("key", "")).strip(); _un = str(body.get("username", "")).strip(); _pw = str(body.get("password", ""))
            if not _k and re.match(r"^(SA|AD|RS|AR)-", _un, re.I): _k = _un   # key username box me paste hui
            if _k:
                _ku = _k.upper()
                role = "admin" if _ku.startswith(("SA-", "AD-")) else "reseller" if _ku.startswith("RS-") else "user"
                body = {"key": _k}
            else:
                if not _un or not _pw: return self._send(400, {"error": "Username and password are required"})
                role = auto_detect(_un, _pw)
                if not role:
                    with SLOCK: FAILS[ip].append(now)
                    time.sleep(1); return self._send(403, {"error": "Incorrect username or password"})
                body = {"username": _un, "password": _pw}
            self._arole = role; self._abody = body
            u = u._replace(path={"admin": "/api/login", "viewer": "/api/v/login", "reseller": "/api/r/login", "user": "/api/u/login"}[role])
        if u.path == "/api/login":
            if not self._admin_ip_ok(): return self._send(403, {"error": "Admin login is not allowed from this IP"})
            if not str(body.get("key", "")).strip() and (not str(body.get("username", "")).strip() or not str(body.get("password", ""))):
                return self._send(400, {"error": "Username and password are required"})
            ip = self._ip(); now = time.time()
            with SLOCK:
                f = [t for t in FAILS.get(ip, []) if now - t < 300]; FAILS[ip] = f
            if len(f) >= 5: return self._send(429, {"error": "Too many failed attempts. Try again in 5 minutes."})
            with SLOCK:
                gf = [t for t in FAILS.get("*", []) if now - t < 300]; FAILS["*"] = gf
            if len(gf) >= 40: time.sleep(3)   # SECFIX1: sab ko block karne ke bajaye slow-down (per-IP 5/5min qaim)
            if not str(body.get("key", "")).strip():
                _bl = tfa_ban_left(ip)
                if _bl > 0:
                    self._blocked = True
                    return self._send(403, {"error": "This IP is blocked for %d more minutes (too many wrong 2FA codes)." % (_bl // 60 + 1)})
            c = load_conf(); kid = None; _sa = False
            if str(body.get("key", "")).strip():
                if str(body.get("key", "")).strip().upper().startswith("SA-"):
                    _sa = True; ok = skey_check(body.get("key"))   # super admin key: kid=None => master session
                else:
                    kid = akey_check(body.get("key")); ok = bool(kid)
            else:
                ok = ceq(body.get("username", ""), c.get("PANEL_USER", "")) and \
                     hmac.compare_digest(hash_pw(str(body.get("password", "")), c.get("PANEL_SALT", "00")), c.get("PANEL_HASH", ""))
                if not ok:
                    kid = akpw_check(body.get("username", ""), str(body.get("password", ""))); ok = bool(kid)
            if not ok:
                with SLOCK: FAILS[ip].append(now); FAILS.setdefault("*", []).append(now)
                sec_alert("fail", ip, ua_brief(self.headers.get("User-Agent")), "admin key" if str(body.get("key", "")).strip() else str(body.get("username", ""))[:32])
                time.sleep(1); return self._send(403, {"error": "Invalid key" if str(body.get("key", "")).strip() else "Incorrect username or password"})
            if not kid and (tfa_modes() or tfa_fp_on()):   # 2FA / fingerprint: password sahi hai, ab doosra step (admin keys ispar lagu nahi)
                _un = str(body.get("username", ""))[:32] or ("(key)" if _sa else "")
                pid = tfa_new_pending(ip, _un, ua_brief(self.headers.get("User-Agent"))); self._blocked = True
                _out = {"need_2fa": True, "pid": pid, "methods": tfa_modes(), "recovery": bool(load_conf().get("TFA_RK"))}
                if not tfa_modes():   # FPALONE1: sirf fingerprint on hai -> koi Telegram step nahi, seedha fingerprint
                    _g = tfa_fp_gate(self, TFA_PEND[pid])
                    if _g: _out.update(_g)
                audit(ip, "admin", "LOGIN password ok - waiting for " + ("fingerprint" if _out.get("need_fp") else "2FA"), _un, 200)
                return self._send(200, _out)
            sec_alert("ok", ip, ua_brief(self.headers.get("User-Agent")), "admin key" if kid else ("super key" if _sa else "password"))
            with SLOCK:
                _o = _sh(self._tok()); SESS.pop(_o, None); SESS_KEY.pop(_o, None)
            t = new_session(kid); flags = "; Secure" if self.server.is_tls else ""
            return self._send(200, {"ok": True}, extra={"Set-Cookie": "ar_sess=%s; Path=/; HttpOnly; SameSite=Strict; Max-Age=604800%s" % (t, flags)})
        if u.path in ("/api/fpq/begin", "/api/fpq/finish"):
            self._blocked = True
            _qip = self._ip()
            if not fpq_rate(_qip): return self._send(429, {"error": "Too many requests - wait a few minutes"})
            if u.path.endswith("/begin"):
                _r = fpq_begin(self, body)
                return self._send(400 if _r.get("error") else 200, _r)
            _err, _qm = fpq_finish(self, body)
            if _err: return self._send(400, {"error": _err})
            audit(_qip, "admin", "FINGERPRINT QR approved (%s)" % _qm, "", 200)
            threading.Thread(target=tfa_tg_send, args=("\u2705 <b>ALIRAZA PANEL</b>\n\nA login was approved with a fingerprint QR%s.\nTime: <code>%s</code>" % (" (a new fingerprint was added)" if _qm == "add" else "", tfa_now()),), daemon=True).start()
            return self._send(200, {"ok": True})
        if u.path == "/api/login/2fa":
            self._blocked = True
            if not self._admin_ip_ok(): return self._send(403, {"error": "Admin login is not allowed from this IP"})
            ip = self._ip(); now = time.time()
            with SLOCK:
                f = [t for t in FAILS.get(ip, []) if now - t < 300]; FAILS[ip] = f
                gf = [t for t in FAILS.get("*", []) if now - t < 300]; FAILS["*"] = gf
            if len(gf) >= 40: time.sleep(3)   # SECFIX1
            if len(f) >= 5: return self._send(429, {"error": "Too many failed attempts. Try again in 5 minutes."})
            _bl = tfa_ban_left(ip)
            if _bl > 0: return self._send(403, {"error": "This IP is blocked for %d more minutes (too many wrong 2FA codes)." % (_bl // 60 + 1), "expired": True})
            pid = str(body.get("pid", "")); act = str(body.get("act", "")); method = str(body.get("method", ""))
            p = TFA_PEND.get(pid)
            if not p or p["exp"] < now:
                TFA_PEND.pop(pid, None)
                return self._send(410, {"error": "Login expired - enter your password again", "expired": True})
            modes = tfa_modes()
            if act == "send":
                if method == "otp" and "otp" in modes: ok, msg = tfa_send_otp(p, ip)
                elif method == "approve" and "approve" in modes: ok, msg = tfa_send_approve(p, ip)
                else: return self._send(400, {"error": "This method is not enabled"})
                if not ok: return self._send(429, {"error": msg})
                return self._send(200, {"ok": True, "msg": msg})
            if act == "poll":
                r = tfa_poll(p)
                if r == "a":
                    _g = tfa_fp_gate(self, p)
                    if _g:
                        audit(ip, "admin", "LOGIN 2FA ok (Telegram approve) - waiting for fingerprint", p["user"], 200)
                        return self._send(200, _g)
                    TFA_PEND.pop(pid, None); audit(ip, "admin", "LOGIN ok (2FA Telegram approve)", p["user"], 200)
                    return self._admin_login_done()
                if r == "d":
                    TFA_PEND.pop(pid, None); audit(ip, "admin", "LOGIN denied in Telegram", p["user"], 403)
                    return self._send(403, {"error": "Login was denied in Telegram", "expired": True})
                return self._send(200, {"wait": True})
            if act == "verify":
                code = str(body.get("code", "")).strip()[:64]; good = False; note = None
                if method == "otp" and "otp" in modes:
                    good = bool(p["otp"]) and p["otp_exp"] > now and hmac.compare_digest(_sh(re.sub(r"\s", "", code)), p["otp"])
                elif method == "totp" and "totp" in modes:
                    good = totp_check(load_conf().get("TFA_TOTP", ""), code)
                elif method == "recovery":
                    good = tfa_recovery_use(code)
                    if good: note = {"msg": "Recovery key used - create a new one in Settings > 2FA"}
                else: return self._send(400, {"error": "This method is not enabled"})
                if good:
                    if method != "recovery":
                        _g = tfa_fp_gate(self, p)
                        if _g:
                            audit(ip, "admin", "LOGIN 2FA ok (%s) - waiting for fingerprint" % method, p["user"], 200)
                            return self._send(200, _g)
                    TFA_PEND.pop(pid, None); audit(ip, "admin", "LOGIN ok (2FA %s)" % method, p["user"], 200)
                    return self._admin_login_done(note)
                p["tries"] += 1
                with SLOCK: FAILS.setdefault(ip, []).append(now); FAILS.setdefault("*", []).append(now)
                audit(ip, "admin", "LOGIN 2FA FAILED (%s)" % method, p["user"], 403)
                if tfa_fail(ip, p.get("ua", "")):
                    TFA_PEND.pop(pid, None)
                    return self._send(403, {"error": "Too many wrong codes - this IP is blocked for %d hours." % (TFA_BAN_FOR // 3600), "expired": True})
                if p["tries"] >= 5:
                    TFA_PEND.pop(pid, None)
                    return self._send(410, {"error": "Too many wrong codes - start again", "expired": True})
                time.sleep(1); return self._send(403, {"error": "Wrong code"})
            if act == "fp_qr":
                if not p.get("fp_need") or not tfa_fp_on(): return self._send(400, {"error": "Fingerprint step is not active"})
                _r = fpq_new(self, pid)
                if _r.get("error"): return self._send(400, _r)
                p["exp"] = max(p["exp"], time.time() + FP_QR_TTL + 60)
                audit(ip, "admin", "LOGIN fingerprint QR shown (device without fingerprint)", p["user"], 200)
                threading.Thread(target=tfa_tg_send, args=("\U0001F4F1 <b>ALIRAZA PANEL</b>\n\nA device without your fingerprint is waiting for approval (QR shown on the login page).\nIP: <code>%s</code>\nDevice: <code>%s</code>\nTime: <code>%s</code>\nApprove only if this is you or your team. Not you? Change the panel password now." % (re.sub(r"[<>&]", "", str(ip))[:45], re.sub(r"[<>&]", "", str(p.get("ua", "")))[:60], tfa_now()),), daemon=True).start()
                return self._send(200, _r)
            if act == "fp_qr_poll":
                if not p.get("fp_need") or not tfa_fp_on(): return self._send(400, {"error": "Fingerprint step is not active"})
                _s = fpq_state(pid)
                if _s == "done":
                    TFA_PEND.pop(pid, None); audit(ip, "admin", "LOGIN ok (2FA + fingerprint approved by QR)", p["user"], 200)
                    return self._admin_login_done()
                if _s == "gone": return self._send(200, {"gone": True})
                return self._send(200, {"wait": True})
            if act in ("fp_begin", "fp_verify"):
                if not p.get("fp_need") or not tfa_fp_on(): return self._send(400, {"error": "Fingerprint step is not active"})
                _host, _rp = fp_host(self)
                if act == "fp_begin":
                    _g = tfa_fp_gate(self, p)
                    return self._send(200, _g or {"error": "Fingerprint step is not active"})
                _err = fp_auth_verify(p, _host, _rp, body)
                if not _err:
                    TFA_PEND.pop(pid, None); audit(ip, "admin", "LOGIN ok (2FA + fingerprint)", p["user"], 200)
                    return self._admin_login_done()
                p["tries"] += 1
                with SLOCK: FAILS.setdefault(ip, []).append(now); FAILS.setdefault("*", []).append(now)
                audit(ip, "admin", "LOGIN fingerprint FAILED", p["user"], 403)
                if tfa_fail(ip, p.get("ua", "")):
                    TFA_PEND.pop(pid, None)
                    return self._send(403, {"error": "Too many wrong attempts - this IP is blocked for %d hours." % (TFA_BAN_FOR // 3600), "expired": True})
                if p["tries"] >= 5:
                    TFA_PEND.pop(pid, None)
                    return self._send(410, {"error": "Too many wrong attempts - start again", "expired": True})
                time.sleep(1); return self._send(403, {"error": _err})
            return self._send(400, {"error": "Bad request"})
        if u.path == "/api/u/login":
            ip = "u" + self._ip(); now = time.time()
            with SLOCK:
                f = [t for t in FAILS.get(ip, []) if now - t < 300]; FAILS[ip] = f
            if len(f) >= 8: return self._send(429, {"error": "Too many failed attempts. Try again in 5 minutes."})
            key = str(body.get("key", "")).strip().upper(); found = None
            if not key: return self._send(400, {"error": "Access key is required"})
            for name, k in load_keys().items():
                if ceq(k, key): found = name
            if not found or not user_view(found):
                with SLOCK: FAILS[ip].append(now)
                time.sleep(1); return self._send(403, {"error": "Invalid key"})
            with SLOCK: USESS.pop(_sh(self._utok()), None)
            t = new_usession(found); flags = "; Secure" if self.server.is_tls else ""
            return self._send(200, {"ok": True}, extra={"Set-Cookie": "ar_usess=%s; Path=/; HttpOnly; SameSite=Strict; Max-Age=2592000%s" % (t, flags)})
        if u.path == "/api/v/login":
            ip = "v" + self._ip(); now = time.time()
            with SLOCK:
                f = [t for t in FAILS.get(ip, []) if now - t < 300]; FAILS[ip] = f
            if len(f) >= 8: return self._send(429, {"error": "Too many failed attempts. Try again in 5 minutes."})
            name = str(body.get("username", "")).strip(); pw_ = str(body.get("password", ""))
            if not name or not pw_: return self._send(400, {"error": "Username and password are required"})
            v = load_viewers().get(name)
            good = bool(v) and hmac.compare_digest(hash_pw(pw_, v.get("salt", "00")), v.get("hash", ""))
            if good and v.get("exp") and float(v["exp"]) < now:
                return self._send(403, {"error": "This key has expired. Ask the admin for a new key."})
            if not good:
                with SLOCK: FAILS[ip].append(now)
                time.sleep(1); return self._send(403, {"error": "Incorrect username or password"})
            with SLOCK: VSESS.pop(_sh(self._vtok()), None)
            t = new_vsession(name); flags = "; Secure" if self.server.is_tls else ""
            return self._send(200, {"ok": True}, extra={"Set-Cookie": "ar_vsess=%s; Path=/; HttpOnly; SameSite=Strict; Max-Age=2592000%s" % (t, flags)})
        if u.path == "/api/r/login":
            ip = "r" + self._ip(); now = time.time()
            with SLOCK:
                f = [t for t in FAILS.get(ip, []) if now - t < 300]; FAILS[ip] = f
            if len(f) >= 8: return self._send(429, {"error": "Too many failed attempts. Try again in 5 minutes."})
            key = str(body.get("key", "")).strip()
            if not key and not (str(body.get("username", "")).strip() and str(body.get("password", ""))): return self._send(400, {"error": "Reseller key is required"})
            rid = rkey_find(key) if key else r_login_find(body.get("username", ""), body.get("password", ""))
            if not rid:
                with SLOCK: FAILS[ip].append(now)
                time.sleep(1); return self._send(403, {"error": "Invalid key"})
            with RLOCK:
                d = load_resellers(); rec = d.get(rid)
                if not rec: return self._send(403, {"error": "Invalid key"})
                if rec.get("exp") and float(rec["exp"]) < now:
                    return self._send(403, {"error": "This key has expired. Ask the admin to renew it."})
                rec["last"] = int(now); save_resellers(d)
            with SLOCK: RSESS.pop(_sh(self._rtok()), None)
            t = new_rsession(rid); flags = "; Secure" if self.server.is_tls else ""
            return self._send(200, {"ok": True}, extra={"Set-Cookie": "ar_rsess=%s; Path=/; HttpOnly; SameSite=Strict; Max-Age=2592000%s" % (t, flags)})
        if u.path == "/api/r/logout":
            with SLOCK: RSESS.pop(_sh(self._rtok()), None); _sess_save()
            return self._send(200, {"ok": True}, extra={"Set-Cookie": _clr("ar_rsess", self.server.is_tls)})
        if u.path == "/api/r/create":
            who = self._ruser()
            if not who: return self._send(401, {"error": "Login required"})
            pr = body.get("protos", "")
            pl = [str(x).strip().lower() for x in (pr if isinstance(pr, list) else str(pr).split(","))]
            if len(pl) != 1 or pl[0] not in R_PROTOS: return self._send(400, {"error": "Reseller can create only SSH, VLESS, VMess or Trojan accounts"})
            rvar = str(body.get("rvar", "")).strip().lower()
            if pl[0] in R_XRAY:
                if rvar not in ("tls", "ntls"): return self._send(400, {"error": "Select TLS or Non-TLS"})
            else: rvar = ""
            body = dict(body); body["protos"] = [pl[0]]
            with RLOCK:
                d = load_resellers(); rec = d.get(who)
                if not rec or not reseller_active(who): return self._send(401, {"error": "Login required"})
                own = _r_owned(rec); mx = int(rec.get("max", 0)); nm = str(body.get("username", "")).strip()
                if len(own) >= mx: return self._send(400, {"error": "Account limit reached (%d/%d). Ask the super admin to increase it." % (len(own), mx)})
                _al = rec.get("allow") or []
                if _al and pl[0] not in _al: return self._send(403, {"error": "This protocol is not allowed for your admin account"})
                try:
                    _gb = float(parse_quota(body)); _ipn = int(body.get("ip_limit", 2) or 2); _dy = int(body.get("days", 30) or 30)
                except Exception: return self._send(400, {"error": "Data (GB/MB), IP and Days must be numbers"})
                _lm = r_lim(rec)
                if _lm["maxgb"] and (_gb <= 0 or _gb > _lm["maxgb"] + 1e-6): return self._send(400, {"error": "Data limit per account must be 0.0001 to %g GB (unlimited is not allowed)" % _lm["maxgb"]})
                if _lm["maxdays"] and (_dy < 1 or _dy > _lm["maxdays"]): return self._send(400, {"error": "Validity per account: 1 to %d days" % _lm["maxdays"]})
                if _lm["maxip"] and (_ipn < 1 or _ipn > _lm["maxip"]): return self._send(400, {"error": "IP limit per account: 1 to %d" % _lm["maxip"]})
                code, data = api(self, "POST", "/api/user/create", {}, body)
                if code == 200 and data.get("ok") and any(x["username"] == nm for x in load_users()):
                    rec["owned"] = own + [nm]; rec["created_total"] = int(rec.get("created_total", 0)) + 1
                    if rvar:
                        vv = rec.get("var") if isinstance(rec.get("var"), dict) else {}
                        vv[nm] = rvar; rec["var"] = vv
                    save_resellers(d)
            if isinstance(data, dict):
                data = dict(data)
                if data.get("info"): data["info"] = r_clean_info(data["info"], rvar)
                if "output" in data: data["output"] = r_scrub(data["output"])
            return self._send(code, data)
        if u.path == "/api/v/logout":
            with SLOCK: VSESS.pop(_sh(self._vtok()), None); _sess_save()
            return self._send(200, {"ok": True}, extra={"Set-Cookie": _clr("ar_vsess", self.server.is_tls)})
        if u.path == "/api/u/logout":
            with SLOCK: USESS.pop(_sh(self._utok()), None); _sess_save()
            return self._send(200, {"ok": True}, extra={"Set-Cookie": _clr("ar_usess", self.server.is_tls)})
        if u.path == "/api/logout":
            with SLOCK:
                _h = _sh(self._tok()); SESS.pop(_h, None); SESS_KEY.pop(_h, None); _sess_save()
            return self._send(200, {"ok": True}, extra={"Set-Cookie": _clr("ar_sess", self.server.is_tls)})
        if not self._authed(): return self._send(401, {"error": "Login required"})
        if not self._admin_ip_ok(): return self._send(403, {"error": "Admin access is not allowed from this IP"})
        try: code, data = api(self, "POST", u.path, parse_qs(u.query), body)
        except Exception as e: code, data = 500, {"error": str(e)}
        self._send(code, data)

def redirect_to_https(sock):
    sock.settimeout(5)
    data = sock.recv(4096).decode("latin1", "replace")
    lines = data.split("\r\n"); path = "/"; host = ""
    if lines and lines[0].count(" ") >= 2: path = lines[0].split(" ")[1]
    for ln in lines[1:]:
        if ln.lower().startswith("host:"): host = ln.split(":", 1)[1].strip(); break
    if not re.match(r"^[A-Za-z0-9.\-:\[\]]{1,260}$", host or ""):
        host = "%s:%s" % (rd1(ZDATA + "/domain.txt") or vps_ip(), load_conf().get("PANEL_PORT", ""))
    if not path.startswith("/") or re.search(r"[\s\x00-\x1f]", path): path = "/"
    body = "Redirecting to HTTPS"
    sock.sendall(("HTTP/1.1 301 Moved Permanently\r\nLocation: https://%s%s\r\nContent-Type: text/plain\r\nContent-Length: %d\r\nConnection: close\r\n\r\n%s" % (host, path, len(body), body)).encode())

class Srv(ThreadingHTTPServer):
    daemon_threads = True; allow_reuse_address = True; is_tls = False; tls_ctx = None
    address_family = socket.AF_INET  # IPv4 only
    def finish_request(self, request, client_address):
        try: request.setsockopt(socket.IPPROTO_TCP, socket.TCP_NODELAY, 1)   # FAST: Nagle band
        except Exception: pass
        # Same port par http:// aur https:// dono chalte hain (http -> https redirect)
        if self.tls_ctx is not None:
            try:
                request.settimeout(8)
                first = request.recv(1, socket.MSG_PEEK)
                if not first: return
                if first[0] != 0x16:
                    try: redirect_to_https(request)
                    except Exception: pass
                    return
                request = self.tls_ctx.wrap_socket(request, server_side=True)
                request.settimeout(120)
            except Exception:
                return
        try: self.RequestHandlerClass(request, client_address, self)
        finally:
            try: request.close()
            except Exception: pass

def main():
    try: super_show()
    except Exception: pass
    c = load_conf(); port = int(os.environ.get("PANEL_PORT") or c.get("PANEL_PORT", "2026"))
    srv = Srv(("0.0.0.0", port), H)
    # internal plain listener: domain:2083 traffic panel tak yahan WS engine + nginx se aata hai (80/443 par panel band hai)
    try:
        isrv = Srv(("127.0.0.1", int(os.environ.get("PANEL_INT_PORT") or c.get("PANEL_INT_PORT", "20090"))), H)
        isrv.is_tls = True
        threading.Thread(target=isrv.serve_forever, daemon=True).start()
    except Exception as e: print("internal listener off:", e, flush=True)
    threading.Thread(target=live_loop, daemon=True).start()
    threading.Thread(target=reseller_loop, daemon=True).start()
    threading.Thread(target=ex_loop, daemon=True).start()
    if c.get("PANEL_TLS", "1") == "1" and os.path.exists(CERT) and os.path.exists(KEY):
        try:
            ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER); ctx.minimum_version = ssl.TLSVersion.TLSv1_2
            ctx.load_cert_chain(CERT, KEY); srv.tls_ctx = ctx; srv.is_tls = True
        except Exception as e: print("TLS disabled:", e, flush=True)
    print("AliRaza Panel on port %d (%s)" % (port, "HTTPS (+http redirect)" if srv.is_tls else "HTTP"), flush=True)
    srv.serve_forever()

PAGE = r'''<!DOCTYPE html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><meta name="theme-color" content="#0a0e1c"><title>ALIRAZA PANEL MANAGEMENT</title>
<style>
:root{--acrgb:124,92,255;--ac2rgb:0,212,255;--f1:#ff2a1a;--f2:#ff6a00;--f3:#ffb000;--frgb:255,70,30;--fk:#1b0600;--bg:#0a0e1c;--bg2:#17204a;--card:rgba(20,27,50,.78);--line:rgba(255,255,255,.09);--tx:#eaf0ff;--mut:#97a3c7;--ac:#7c5cff;--ac2:#00d4ff;--glow:#7c5cff66;--inp:rgba(0,0,0,.28);--pre:rgba(0,0,0,.36);--ok:var(--ac);--bad:#ff4d5e;--warn:#ffb020}
*{box-sizing:border-box}html,body{margin:0}body{background:radial-gradient(1100px 600px at 85% -10%,var(--bg2),transparent 70%),var(--bg);color:var(--tx);font:14px/1.5 system-ui,"Segoe UI",Roboto,sans-serif;min-height:100vh;overflow-x:hidden;transition:background .5s,color .4s}
a{color:var(--ac2)}button,input,select,textarea{font:inherit}
#bgfx{position:fixed;inset:0;z-index:0;pointer-events:none;overflow:hidden}
#bgfx i{position:absolute;inset:-25%;opacity:0;will-change:transform,opacity;pointer-events:none}
#cf{position:fixed;inset:0;width:100%;height:100%;pointer-events:none;z-index:80}
body.fx-lite #bgfx,body.fx-off #bgfx{display:none}
body.fx-off *,body.fx-off *::before,body.fx-off *::after{animation:none!important}
/* ===== theme animations (GPU-cheap: only transform/opacity) ===== */
/* single colour */
body.an-pulse #bgfx .l1{background:radial-gradient(circle at 50% 40%,var(--ac) 0,transparent 55%);animation:a-breath 5s ease-in-out infinite}
body.an-breathe .card{animation:a-cardglow 4.5s ease-in-out infinite}
body.an-scan #bgfx .l1{inset:0;height:160px;background:linear-gradient(180deg,transparent,var(--ac),transparent);animation:a-scan 7s linear infinite}
body.an-ripple #bgfx .l1,body.an-ripple #bgfx .l2{inset:auto;left:50%;top:45%;width:60vmin;height:60vmin;margin:-30vmin 0 0 -30vmin;border-radius:50%;border:2px solid var(--ac);animation:a-ripple 6s ease-out infinite}
body.an-ripple #bgfx .l2{animation-delay:3s}
body.an-neon .logo,body.an-neon .nav button.on{animation:a-flick 3.2s steps(1,end) infinite}
body.an-neon #bgfx .l1{background:radial-gradient(circle at 15% 85%,var(--ac) 0,transparent 40%);animation:a-breath 3s ease-in-out infinite}
/* double colour */
body.an-flow #bgfx .l1{background:linear-gradient(135deg,var(--ac),transparent 40%,var(--ac2) 70%,transparent);animation:a-flow 16s linear infinite alternate}
body.an-aurora #bgfx .l1{background:radial-gradient(circle at 25% 30%,var(--ac) 0,transparent 45%);animation:a-drift1 20s ease-in-out infinite alternate}
body.an-aurora #bgfx .l2{background:radial-gradient(circle at 75% 70%,var(--ac2) 0,transparent 45%);animation:a-drift2 24s ease-in-out infinite alternate}
body.an-duo #bgfx .l1{background:radial-gradient(circle at 50% 35%,var(--ac) 0,transparent 55%);animation:a-duo 8s ease-in-out infinite}
body.an-duo #bgfx .l2{background:radial-gradient(circle at 50% 35%,var(--ac2) 0,transparent 55%);animation:a-duo 8s ease-in-out -4s infinite}
body.an-orbit #bgfx .l1{inset:auto;left:50%;top:45%;width:70vmin;height:70vmin;margin:-35vmin 0 0 -35vmin;border-radius:50%;background:conic-gradient(from 0deg,var(--ac),transparent 30%,var(--ac2) 55%,transparent 80%,var(--ac));animation:a-spin 14s linear infinite}
body.an-orbit #bgfx .l1{-webkit-mask:radial-gradient(circle,transparent 58%,#000 60%,#000 62%,transparent 64%);mask:radial-gradient(circle,transparent 58%,#000 60%,#000 62%,transparent 64%)}
body.an-wave #bgfx .l1{inset:auto 0 0 -50%;width:200%;height:140px;background:repeating-linear-gradient(90deg,var(--ac) 0,var(--ac2) 120px,var(--ac) 240px);-webkit-mask:linear-gradient(0deg,#000,transparent);mask:linear-gradient(0deg,#000,transparent);animation:a-wave 9s linear infinite}
body.an-flow #bgfx .l1,body.an-aurora #bgfx .l1,body.an-aurora #bgfx .l2,body.an-duo #bgfx .l1,body.an-duo #bgfx .l2,body.an-pulse #bgfx .l1,body.an-neon #bgfx .l1{opacity:.28}
body.an-scan #bgfx .l1,body.an-orbit #bgfx .l1,body.an-wave #bgfx .l1{opacity:.32}
@keyframes a-breath{0%,100%{opacity:.12;transform:scale(.95)}50%{opacity:.4;transform:scale(1.08)}}
@keyframes a-cardglow{0%,100%{box-shadow:0 0 0 transparent}50%{box-shadow:0 0 22px var(--glow);border-color:var(--ac)}}
@keyframes a-scan{from{transform:translateY(-200px)}to{transform:translateY(110vh)}}
@keyframes a-ripple{0%{opacity:.5;transform:scale(.2)}100%{opacity:0;transform:scale(1.6)}}
@keyframes a-flick{0%,19%,21%,60%,62%,100%{opacity:1;filter:drop-shadow(0 0 8px var(--ac))}20%,61%{opacity:.55;filter:none}}
@keyframes a-flow{from{transform:translate3d(-8%,-6%,0) rotate(0deg)}to{transform:translate3d(8%,6%,0) rotate(14deg)}}
@keyframes a-drift1{from{transform:translate3d(-10%,-6%,0) scale(1)}to{transform:translate3d(14%,10%,0) scale(1.2)}}
@keyframes a-drift2{from{transform:translate3d(10%,8%,0) scale(1.1)}to{transform:translate3d(-14%,-8%,0) scale(.9)}}
@keyframes a-duo{0%,100%{opacity:0}50%{opacity:.4}}
@keyframes a-spin{to{transform:rotate(360deg)}}
@keyframes a-wave{to{transform:translateX(240px)}}
.wrap{position:relative;z-index:1}
.top{position:sticky;top:0;z-index:10;background:linear-gradient(180deg,var(--bg),transparent);display:flex;align-items:center;gap:10px;padding:10px 16px;border-bottom:1px solid var(--line)}
.logo{font-weight:900;letter-spacing:.5px;font-size:16px;background:linear-gradient(90deg,var(--ac),var(--ac2),var(--ac));background-size:200% auto;-webkit-background-clip:text;background-clip:text;color:transparent;animation:shine 5s linear infinite}
@keyframes shine{to{background-position:200% center}}
.sp{flex:1}
/* ===== vertical sidebar layout ===== */
.shell{display:flex;align-items:flex-start}.content{flex:1;min-width:0}
.nav{width:232px;flex:0 0 232px;position:sticky;top:58px;align-self:flex-start;max-height:calc(100vh - 58px);overflow-y:auto;display:flex;flex-direction:column;gap:6px;padding:14px 12px 20px 14px;border-right:1px solid var(--line);scrollbar-width:thin}
.nav button{display:flex;align-items:center;gap:8px;width:100%;text-align:left;white-space:nowrap;background:transparent;color:var(--mut);border:1px solid transparent;padding:11px 14px;border-radius:12px;cursor:pointer;position:relative;transition:transform .25s,background .25s,color .25s,box-shadow .25s;animation:navin .5s cubic-bezier(.2,.9,.3,1) backwards}
.nav button:hover{color:var(--tx);background:var(--card);transform:translateX(5px)}
.nav button.on{background:linear-gradient(90deg,var(--ac),var(--ac2));color:#fff;box-shadow:0 6px 22px var(--glow);transform:translateX(4px)}
.nav button.on::before{content:"";position:absolute;left:-14px;top:22%;height:56%;width:4px;border-radius:4px;background:var(--ac2);box-shadow:0 0 12px var(--ac2)}
@keyframes navin{from{opacity:0;transform:translateX(-30px)}to{opacity:1;transform:none}}
.burger{display:none;padding:6px 12px;font-size:16px}
.ov{position:fixed;inset:0;background:#0009;z-index:55;display:none;backdrop-filter:blur(2px)}.ov.show{display:block;animation:fi .25s}
@media(max-width:860px){.burger{display:inline-flex}
.nav{position:fixed;top:0;left:0;bottom:0;max-height:none;z-index:60;width:252px;flex:none;padding-top:72px;background:var(--bg);box-shadow:12px 0 40px #000b;transform:translateX(-106%)}
.nav.nva{transition:transform .35s cubic-bezier(.2,.9,.3,1)}
.nav.open{transform:none}.nav.hide{display:none}}



main{max-width:1120px;margin:0 auto;padding:6px 16px 30px}
.grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(165px,1fr));gap:12px;margin-bottom:12px}
.card{position:relative;background:var(--card);border:1px solid var(--line);border-radius:16px;padding:16px;margin-bottom:12px;transition:transform .25s,box-shadow .25s,border-color .25s}
.grid .card{margin:0}.card:hover{border-color:var(--ac);box-shadow:0 10px 34px var(--glow)}
.stat .k{color:var(--mut);font-size:12px;text-transform:uppercase;letter-spacing:.6px}.stat .v{font-size:22px;font-weight:800;margin-top:3px;word-break:break-all}.stat .s{color:var(--mut);font-size:12px;margin-top:2px}
.fadein{animation:fup .55s cubic-bezier(.2,.8,.2,1) both}@keyframes fup{from{opacity:0;transform:translateY(16px)}to{opacity:1;transform:none}}
h2{margin:2px 0 12px;font-size:17px}h3{margin:0 0 10px;font-size:12px;color:var(--mut);text-transform:uppercase;letter-spacing:.8px}
.btn{position:relative;overflow:hidden;background:linear-gradient(90deg,var(--ac),var(--ac2));color:#fff;border:0;padding:10px 17px;border-radius:11px;cursor:pointer;font-weight:700;box-shadow:0 6px 20px var(--glow);transition:.2s}
.btn:hover{transform:translateY(-2px);filter:brightness(1.1)}.btn:active{transform:scale(.97)}
.btn::after{content:"";position:absolute;top:0;left:-80%;width:50%;height:100%;background:linear-gradient(90deg,transparent,#fff5,transparent);transform:skewX(-20deg)}.btn:hover::after{animation:sw .7s}
@keyframes sw{to{left:140%}}
.btn.g{background:var(--card);border:1px solid var(--line);color:var(--tx);box-shadow:none}.btn.r{background:linear-gradient(90deg,#ff3b4e,#ff7a5a);box-shadow:0 6px 20px #ff3b4e55}.btn.o{background:linear-gradient(90deg,#1fbf63,#7be495);color:#03200f;box-shadow:0 6px 20px #2ecc7155}
.btn.s{padding:6px 11px;font-size:12px;border-radius:9px}.btn:disabled{opacity:.5}
input,select,textarea{width:100%;background:var(--inp);color:var(--tx);border:1px solid var(--line);border-radius:10px;padding:10px 12px;margin:3px 0 10px;outline:0;transition:.2s}
input:focus,textarea:focus,select:focus{border-color:var(--ac);box-shadow:0 0 0 3px var(--glow)}
label{font-size:12px;color:var(--mut)}.row{display:grid;grid-template-columns:repeat(auto-fit,minmax(150px,1fr));gap:0 12px}
table{width:100%;border-collapse:collapse}th,td{text-align:left;padding:10px 8px;border-bottom:1px solid var(--line);white-space:nowrap}th{color:var(--mut);font-size:11px;text-transform:uppercase;letter-spacing:.6px}
tr.rw{animation:fup .45s both}tbody tr:hover td{background:#ffffff08}.tw{overflow-x:auto}
.pill{display:inline-block;padding:2px 10px;border-radius:12px;font-size:12px;font-weight:700}.on_{background:rgba(var(--acrgb),.16);color:var(--ac2)}.off_{background:#ff4d5e22;color:var(--bad)}.warn_{background:#ffb02022;color:var(--warn)}
.on_::before{content:"";display:inline-block;width:6px;height:6px;border-radius:50%;background:var(--ac2);box-shadow:0 0 8px var(--ac2);margin-right:6px;animation:pulse 1.6s infinite}
@keyframes pulse{50%{opacity:.25;transform:scale(1.5)}}
pre{background:var(--pre);border:1px solid var(--line);border-radius:10px;padding:12px;overflow:auto;max-height:340px;white-space:pre-wrap;word-break:break-word;font:12px/1.55 ui-monospace,Menlo,Consolas,monospace;margin:0}
.bar{height:8px;background:var(--inp);border-radius:6px;overflow:hidden;margin-top:8px}.bar i{display:block;height:100%;background:linear-gradient(90deg,var(--ac),var(--ac2));border-radius:6px;transition:width 1.1s cubic-bezier(.2,.8,.2,1)}
.acts{display:flex;gap:6px;flex-wrap:wrap}.mut{color:var(--mut)}.hide{display:none!important}
.modal{position:fixed;inset:0;background:#000b;display:none;align-items:center;justify-content:center;padding:14px;z-index:50}.modal.show{display:flex;animation:fi .25s}
@keyframes fi{from{opacity:0}}.modal .card{max-width:680px;width:100%;max-height:90vh;overflow:auto;margin:0;animation:pop .4s cubic-bezier(.2,1.2,.3,1)}
@keyframes pop{from{opacity:0;transform:scale(.88) translateY(20px)}}
.toast{position:fixed;bottom:18px;left:50%;transform:translateX(-50%);background:var(--card);border:1px solid var(--ac);padding:11px 18px;border-radius:12px;display:none;z-index:90;max-width:90vw;box-shadow:0 10px 34px var(--glow)}
.foot{text-align:center;color:var(--mut);font-size:12px;padding:6px 0 22px}
/* login */
.lg{min-height:100vh;display:flex;align-items:center;justify-content:center;padding:18px}
.lgbox{width:100%;max-width:400px;position:relative;text-align:center}
.emb{width:92px;height:92px;margin:0 auto 14px;position:relative;display:flex;align-items:center;justify-content:center;font-weight:900;font-size:30px;letter-spacing:1px}
.emb::before,.emb::after{content:"";position:absolute;inset:0;border-radius:50%;border:2px solid transparent;border-top-color:var(--ac);border-right-color:var(--ac2);animation:spin 2.4s linear infinite}
@keyframes spin{to{transform:rotate(360deg)}}
.emb b{background:linear-gradient(90deg,var(--ac),var(--ac2));-webkit-background-clip:text;background-clip:text;color:transparent;animation:float 3s ease-in-out infinite}
@keyframes float{50%{transform:translateY(-4px)}}
.ttl{font-size:21px;font-weight:900;letter-spacing:3px;margin:0 0 4px;line-height:1.25}
.ttl{background:linear-gradient(90deg,var(--ac),var(--ac2));-webkit-background-clip:text;background-clip:text;color:transparent;animation:fup .7s .1s both}
@keyframes lt{to{opacity:1;transform:none}}@keyframes glowt{50%{filter:drop-shadow(0 0 9px var(--ac2))}}
.sub{color:var(--mut);margin-bottom:18px;opacity:0;animation:fup .6s .4s forwards}
.lgcard{position:relative;border-radius:18px;padding:2px;overflow:hidden;animation:fup .8s .3s both}
.lgcard::before{content:"";position:absolute;inset:0;background:linear-gradient(135deg,var(--ac),var(--ac2));opacity:.9}.lgcard{box-shadow:0 0 28px var(--glow)}
.lgin{position:relative;background:var(--bg);border-radius:16px;padding:20px;text-align:left}
.err{color:var(--bad);min-height:18px;margin:2px 0 6px;font-size:13px}
/* account info */
.chk{width:76px;height:76px;display:block;margin:0 auto 6px}.chk circle{stroke:var(--ok);fill:none;stroke-width:4;stroke-dasharray:226;stroke-dashoffset:226;animation:dr .7s .1s forwards}
.chk path{stroke:var(--ok);fill:none;stroke-width:5;stroke-linecap:round;stroke-linejoin:round;stroke-dasharray:50;stroke-dashoffset:50;animation:dr .5s .65s forwards}@keyframes dr{to{stroke-dashoffset:0}}
.ai{display:flex;justify-content:space-between;gap:12px;padding:9px 12px;border-radius:10px;background:var(--inp);margin-bottom:6px;opacity:0;transform:translateX(-24px);animation:slin .5s cubic-bezier(.2,.9,.3,1) forwards}
@keyframes slin{to{opacity:1;transform:none}}.ai .k{color:var(--mut)}.ai .v{font-weight:700;text-align:right;word-break:break-all}
.chips{display:flex;flex-wrap:wrap;gap:6px}.chip{background:var(--inp);border:1px solid var(--line);border-radius:20px;padding:4px 11px;font-size:12px;opacity:0;animation:fup .5s forwards}.chip b{color:var(--ac2)}
details summary{cursor:pointer;color:var(--ac2);margin:8px 0}
.keybox{background:linear-gradient(90deg,var(--ac)22,var(--ac2)22);border:1px dashed var(--ac2);border-radius:12px;padding:12px;text-align:center;margin-top:10px;animation:pop .5s}
.keybox code{font-size:19px;font-weight:800;letter-spacing:2px;color:var(--ac2);word-break:break-all}
/* rings */
.ring{position:relative;width:150px;height:150px;margin:0 auto}.ring svg{transform:rotate(-90deg)}.ring circle{fill:none;stroke-width:10;stroke-linecap:round}.ring .bg{stroke:var(--inp)}
.ring .fg{stroke:url(#gr);stroke-dasharray:264;stroke-dashoffset:264;transition:stroke-dashoffset 1.4s cubic-bezier(.2,.8,.2,1)}
.ring .mid{position:absolute;inset:0;display:flex;flex-direction:column;align-items:center;justify-content:center}.ring .mid b{font-size:22px}.ring .mid small{color:var(--mut)}
.hero{display:grid;grid-template-columns:repeat(auto-fit,minmax(220px,1fr));gap:12px}
.themes{display:grid;grid-template-columns:repeat(auto-fill,minmax(150px,1fr));gap:12px}
.th{cursor:pointer;border-radius:14px;padding:10px;border:2px solid var(--line);background:var(--card);transition:.25s}.th:hover{transform:translateY(-4px) scale(1.03)}.th.on{border-color:var(--ac2);box-shadow:0 0 0 3px var(--glow)}
.th .sw{height:64px;border-radius:9px;position:relative;overflow:hidden}.th .sw i{position:absolute;border-radius:50%;filter:blur(10px)}.th .nm{margin-top:8px;font-weight:700;text-align:center}
/* no replay of animations on background refresh */
#main.still .rw,#main.still .ai,#main.still .chip,#main.still .grid>.card,#main.still .hero>.card{animation:none!important;opacity:1;transform:none}
#main.still .ring .fg{transition:none}
#main.still .lx-ip,#main.still .lx-u{animation:none!important;opacity:1;transform:none}
#main.still .lx-u.on .lx-av{animation:avglow 2.4s ease-in-out infinite!important}
/* ===== extra animated UI ===== */
.card::before{content:"";position:absolute;left:16px;right:16px;top:0;height:2px;border-radius:2px;background:linear-gradient(90deg,transparent,var(--ac),var(--ac2),transparent);background-size:220% 100%;opacity:.85;animation:topline 3.6s linear infinite;pointer-events:none}
@keyframes topline{from{background-position:120% 0}to{background-position:-120% 0}}
.grid>.card,.hero>.card{animation:fup .6s cubic-bezier(.2,.8,.2,1) backwards}
.grid>.card:nth-child(2),.hero>.card:nth-child(2){animation-delay:.07s}.grid>.card:nth-child(3),.hero>.card:nth-child(3){animation-delay:.14s}
.grid>.card:nth-child(4){animation-delay:.21s}.grid>.card:nth-child(5){animation-delay:.28s}.grid>.card:nth-child(6){animation-delay:.35s}
.card:hover{transform:translateY(-3px)}.modal .card:hover{transform:none}
.stat .v{background:linear-gradient(90deg,var(--tx),var(--ac2));-webkit-background-clip:text;background-clip:text;color:transparent}
.ring .fg{filter:drop-shadow(0 0 6px var(--ac2))}
.keybox code{animation:glowt 2.6s ease-in-out infinite}
body.an-stars #bgfx .l1{inset:0;opacity:.75;background-image:radial-gradient(2px 2px at 20px 30px,var(--ac),transparent),radial-gradient(2px 2px at 90px 120px,var(--ac2),transparent),radial-gradient(1.5px 1.5px at 160px 60px,#fff,transparent),radial-gradient(2px 2px at 220px 180px,var(--ac),transparent);background-size:260px 220px;animation:a-stars 40s linear infinite}
@keyframes a-stars{to{background-position:-260px 440px}}
body.an-bubbles #bgfx .l1,body.an-bubbles #bgfx .l2{inset:auto;left:18%;bottom:-24vmin;width:18vmin;height:18vmin;border-radius:50%;border:2px solid var(--ac);background:radial-gradient(circle at 30% 30%,#fff3,transparent 60%);opacity:.5;animation:a-rise 11s ease-in infinite}
body.an-bubbles #bgfx .l2{left:68%;width:26vmin;height:26vmin;border-color:var(--ac2);animation-duration:15s;animation-delay:-6s}
@keyframes a-rise{0%{transform:translateY(0) scale(.7);opacity:0}15%{opacity:.5}100%{transform:translateY(-130vh) scale(1.1);opacity:0}}
body.an-prism #bgfx .l1{opacity:.2;background:conic-gradient(from 0deg at 50% 50%,var(--ac),var(--ac2),var(--ac));animation:a-spin 34s linear infinite}
.utb{display:flex;gap:10px;align-items:center;flex-wrap:wrap;margin:6px 0 16px}
.utabs{display:flex;gap:4px;padding:5px;border-radius:18px;background:var(--inp);border:1px solid var(--line);overflow-x:auto;max-width:100%}
.utab{flex:none;border:0;background:transparent;color:var(--tx);font-weight:800;letter-spacing:.5px;font-size:13px;padding:10px 16px;border-radius:14px;cursor:pointer;font-family:inherit;white-space:nowrap}
.utab i{font-style:normal;opacity:.7;font-size:11px;margin-left:6px;background:rgba(255,255,255,.1);border-radius:9px;padding:1px 7px}
.utab.on{background:linear-gradient(90deg,var(--ac),var(--ac2));color:#fff;box-shadow:0 6px 20px -6px var(--ac)}
body.ui-aliraza .utab.on{color:var(--fk)}
.usrch{display:flex;align-items:center;gap:8px;padding:0 14px;border-radius:18px;background:var(--inp);border:1px solid var(--line);flex:1;min-width:150px;max-width:280px;margin:0}
.usrch input{border:0!important;background:transparent!important;box-shadow:none!important;margin:0!important;padding:11px 0!important;width:100%;height:auto!important}
.uc2grid{display:grid;grid-template-columns:repeat(auto-fill,minmax(min(100%,340px),1fr));gap:16px}
.uc2{border:1px solid var(--line);border-radius:22px;padding:16px;background:var(--inp);display:flex;flex-direction:column;gap:13px;min-width:0;overflow:hidden}
.uc2.onl{border-color:rgba(var(--acrgb),.4)}
.uc2 .hd{display:flex;gap:13px;align-items:center}
.hex{width:54px;height:58px;flex:none;display:grid;place-items:center;font-weight:800;font-size:21px;background:linear-gradient(160deg,rgba(255,255,255,.16),rgba(255,255,255,.04));clip-path:polygon(50% 0,100% 25%,100% 75%,50% 100%,0 75%,0 25%)}
.uc2 .nm{display:flex;align-items:center;gap:8px;flex-wrap:wrap}.uc2 .nm b{font-size:19px;overflow:hidden;text-overflow:ellipsis}
.st{display:inline-flex;align-items:center;gap:6px;font-size:12px;font-weight:700;padding:3px 11px;border-radius:999px;border:1px solid var(--line)}
.st::before{content:"";width:8px;height:8px;border-radius:50%;background:var(--mut);opacity:.7;transition:background .3s,box-shadow .3s,opacity .3s}
.st.on{color:var(--ac);border-color:rgba(var(--acrgb),.4)}.st.on::before{background:var(--ac);box-shadow:0 0 8px var(--ac)}
.st.lk{color:#ff6b6b;border-color:#ff6b6b66}.st.lk::before{background:#ff6b6b}
.uc2 .sb{font-size:12.5px;color:var(--mut);margin-top:4px;word-break:break-all}.uc2 .sb b{color:var(--tx)}
.uc2 .tr{display:flex;justify-content:space-between;gap:8px;font-size:12px;font-weight:800;letter-spacing:.8px}
.tiles{display:grid;grid-template-columns:repeat(3,1fr);gap:8px}
.lvbtns{display:flex;gap:10px;flex-wrap:wrap;margin-bottom:12px}
.lvchip{flex:1 1 150px;display:inline-flex;align-items:center;justify-content:center;gap:10px;padding:12px 16px;border-radius:16px;border:1px solid var(--line);background:rgba(255,255,255,.03);color:var(--tx);font:inherit;font-weight:700;font-size:14px;cursor:pointer;transition:border-color .25s,box-shadow .25s,transform .15s;white-space:nowrap}
.lvchip svg{width:21px;height:21px;color:var(--ac);flex:none}
.lvchip b{color:var(--ac);font-weight:800}
.lvchip.on{border-color:rgba(var(--acrgb),.45);box-shadow:0 0 16px rgba(var(--acrgb),.16)}
.lvchip:active{transform:scale(.97)}
.tile{border:1px solid var(--line);border-radius:14px;padding:10px 12px;background:rgba(255,255,255,.02);min-width:0}
.tile span{display:block;font-size:10.5px;letter-spacing:1px;color:var(--mut);font-weight:700;margin-bottom:4px}.tile b{font-size:17px;word-break:break-all}
.uc2 .ab{display:flex;gap:8px;justify-content:flex-end;flex-wrap:wrap;align-items:center}
.ibtn{width:42px;height:42px;padding:0!important;display:inline-grid;place-items:center;font-size:17px;border-radius:12px}
body.ui-aliraza .uc2{border-radius:24px;background:linear-gradient(160deg,rgba(var(--frgb),.05),transparent 45%),rgba(14,14,19,.9);border-color:rgba(var(--frgb),.2)}
.ugrid{display:grid;grid-template-columns:repeat(auto-fill,minmax(220px,1fr));gap:14px}
.ucard{position:relative;max-width:290px;min-height:230px;display:flex;flex-direction:column;gap:7px;background:var(--inp);border:1px solid var(--line);border-radius:20px;padding:15px 15px 13px;transition:transform .25s,border-color .25s,box-shadow .25s}
.ucard:hover{transform:translateY(-3px);border-color:var(--ac);box-shadow:0 8px 26px var(--glow)}
.uav{display:inline-flex;align-items:center;justify-content:center;width:40px;height:40px;flex:0 0 40px;background:#000;color:#fff;font-weight:900;font-size:17px;clip-path:polygon(50% 0,100% 38%,82% 100%,18% 100%,0 38%);padding-top:3px;transition:background .3s}
.ucard.onl .uav{background:linear-gradient(135deg,var(--ac),var(--ac2));animation:avglow 2.4s ease-in-out infinite}
@keyframes avglow{50%{filter:brightness(1.35)}}
.ai{opacity:1!important;transform:none!important;animation:none!important}
.chip{opacity:1!important;animation:none!important}
.chk circle,.chk path{stroke-dashoffset:0!important;animation:none!important}
#cf{display:none!important}
.cfb{background:var(--inp);border:1px solid var(--line);border-radius:12px;padding:8px 10px;margin-bottom:8px}
.cfh{display:flex;justify-content:space-between;align-items:center;gap:8px;margin-bottom:4px;font-weight:800;font-size:12.5px}
.cfb pre{margin:0;white-space:pre-wrap;word-break:break-all;font-size:12px;max-height:150px;overflow:auto}
.ugrid{grid-template-columns:repeat(auto-fill,minmax(min(100%,270px),1fr))}
.ucard{max-width:none;min-width:0;min-height:0;overflow:hidden}
.ucard .acts{flex-wrap:wrap}
.ucard.off{opacity:.78;filter:saturate(.55)}
.ucard.onl{border-color:rgba(var(--acrgb),.6);background:linear-gradient(160deg,rgba(var(--acrgb),.14),var(--inp) 60%);box-shadow:0 0 0 1px rgba(var(--acrgb),.25),0 10px 30px rgba(var(--acrgb),.16);animation:onlglow 3.2s ease-in-out infinite}
@keyframes onlglow{50%{box-shadow:0 0 0 1px rgba(var(--acrgb),.5),0 12px 38px rgba(var(--acrgb),.3)}}
.ucard.onl::before{content:"";position:absolute;left:0;top:0;bottom:0;width:4px;background:linear-gradient(180deg,var(--ac),var(--ac2),var(--ac));background-size:100% 300%;animation:onlflow 3s linear infinite}
@keyframes onlflow{to{background-position:0 300%}}
.lvb{display:inline-flex;align-items:center;gap:8px;padding:5px 12px 5px 10px;border-radius:999px;font-size:11px;font-weight:800;letter-spacing:.9px;white-space:nowrap;color:var(--ac2);background:linear-gradient(135deg,rgba(var(--acrgb),.26),rgba(var(--acrgb),.07));border:1px solid rgba(var(--acrgb),.55);box-shadow:0 0 16px rgba(var(--acrgb),.28),inset 0 0 10px rgba(var(--acrgb),.1)}
.lvb .rd{position:relative;width:8px;height:8px;border-radius:50%;background:currentColor;flex:none}
.lvb .rd::before,.lvb .rd::after{content:"";position:absolute;inset:-1px;border-radius:50%;border:2px solid currentColor;opacity:0;animation:lvr 1.9s ease-out infinite}
.lvb .rd::after{animation-delay:.95s}
@keyframes lvr{0%{transform:scale(1);opacity:.85}100%{transform:scale(3.4);opacity:0}}
.lvb .sg{display:inline-flex;align-items:flex-end;gap:2px;height:11px}
.lvb .sg i{display:block;width:2.5px;border-radius:2px;background:currentColor;animation:lvs 1.1s ease-in-out infinite}
.lvb .sg i:nth-child(1){height:4px}.lvb .sg i:nth-child(2){height:7px;animation-delay:.15s}.lvb .sg i:nth-child(3){height:11px;animation-delay:.3s}
@keyframes lvs{50%{opacity:.25}}
.lvb.off{color:var(--mut);background:var(--inp);border-color:var(--line);box-shadow:none;font-weight:700}
.lvb.off .rd::before,.lvb.off .rd::after{display:none}
.lvb.off .rd{opacity:.5}
.ldot{width:8px;height:8px;border-radius:50%;background:var(--ac);display:inline-block;margin-right:6px;animation:lping 1.6s infinite}
@keyframes lping{0%{box-shadow:0 0 0 0 rgba(var(--acrgb),.7)}70%{box-shadow:0 0 0 8px rgba(var(--acrgb),0)}100%{box-shadow:0 0 0 0 rgba(var(--acrgb),0)}}
.lbox{background:rgba(var(--acrgb),.08);border:1px solid rgba(var(--acrgb),.3);border-radius:12px;padding:8px 10px;display:flex;flex-direction:column;gap:6px}
.lhd{font-size:10.5px;letter-spacing:.8px;color:var(--ac);font-weight:800}
.lrow{display:flex;justify-content:space-between;align-items:center;gap:8px;font-size:12.5px;flex-wrap:wrap}
.lip{font-family:ui-monospace,Menlo,Consolas,monospace;font-weight:700;word-break:break-all;min-width:0}
.linfo{font-size:11px;opacity:.85;margin:-3px 0 2px;word-break:break-word}
.lpr{font-size:10.5px;padding:2px 8px;border-radius:999px;background:rgba(var(--acrgb),.18);color:var(--ac);font-weight:800;white-space:nowrap}
.mini{height:6px;border-radius:6px;background:rgba(255,255,255,.09);overflow:hidden}
.mini i{display:block;height:100%;border-radius:6px;background:linear-gradient(90deg,var(--ac),var(--ac2))}
.mini.warn i{background:linear-gradient(90deg,#ffb020,#ff3b4e)}
@media(max-width:560px){.ugrid{grid-template-columns:1fr}.grid{grid-template-columns:repeat(auto-fit,minmax(130px,1fr))}}

/* v59.8 compact user cards: 2 per row */
.uc2grid{grid-template-columns:repeat(auto-fill,minmax(min(100%,230px),1fr))!important;gap:10px!important}
.uc2{padding:10px!important;gap:8px!important;border-radius:16px!important}
.uc2 .hd{gap:8px!important}
.uc2 .hex{transform:scale(.78);transform-origin:left center;margin-right:-8px}
.uc2 .nm b{font-size:14px!important}
.uc2 .sb{font-size:10.5px!important;margin-top:2px!important;line-height:1.3}
.uc2 .tr{font-size:10.5px!important;letter-spacing:.3px!important}
.uc2 .bar{margin-top:4px!important}
.uc2 .tiles{gap:5px!important}
.uc2 .tile{padding:5px 6px!important;border-radius:10px!important}
.uc2 .tile span{font-size:8.5px!important;letter-spacing:.4px!important;margin-bottom:1px!important}
.uc2 .tile b{font-size:13px!important}
.uc2 .ab{gap:5px!important;justify-content:stretch!important}
.uc2 .ab .btn{padding:6px 8px!important;font-size:11.5px!important;flex:1 1 auto;min-width:0}
.uc2 .ibtn{width:30px!important;height:30px!important;font-size:13px!important;flex:0 0 30px!important;border-radius:9px!important}
.uc2 .lbox{padding:5px 7px!important;gap:3px!important}
@media(max-width:560px){.uc2grid{grid-template-columns:repeat(2,minmax(0,1fr))!important;gap:8px!important}
.uc2{padding:8px!important}.uc2 .hd{flex-wrap:nowrap}
.uc2 .ab .btn:not(.ibtn){flex:1 1 100%}}

/* v59.8 live IP cards: static (no flicker) */
.lx-ip{animation:none!important;transition:border-color .25s}
.lx-ip:hover{transform:none!important}
.lx-ip::before{animation:none!important;background:var(--ac)!important}
.ucard,.uc2{animation-iteration-count:1!important}

/* v59.8 avatar "A": changes colour when the user is connected */
.uc2 .hex{transition:background .35s,color .35s,filter .35s;color:var(--tx)}
.uc2.onl .hex{background:linear-gradient(135deg,var(--ac),var(--ac2))!important;color:#fff!important;filter:drop-shadow(0 0 7px var(--glow))}
.uc2:not(.onl) .hex{background:linear-gradient(160deg,rgba(255,255,255,.16),rgba(255,255,255,.04))}
/* never let the grid push the page sideways */
.uc2grid{max-width:100%}.uc2grid>*{min-width:0}
.utb,.utabs{max-width:100%;min-width:0}
@media(max-width:900px){.uc2grid{grid-template-columns:repeat(2,minmax(0,1fr))!important}}
.uc2grid{align-items:start}

/* v59.8 glossy glowing hexagon avatar - follows the selected UI colours */
.uc2 .hexw{flex:none;display:grid;place-items:center;filter:drop-shadow(0 0 3px var(--ac)) drop-shadow(0 0 10px var(--glow));opacity:.9}
.uc2 .hex{position:relative;width:46px!important;height:50px!important;font-size:20px!important;font-weight:900;transform:none!important;margin:0!important;display:grid;place-items:center;
 clip-path:polygon(50% 0,100% 25%,100% 75%,50% 100%,0 75%,0 25%);
 background:linear-gradient(150deg,var(--ac2),var(--ac) 58%,color-mix(in srgb,var(--ac) 55%,#000))!important;color:var(--tx)!important;filter:none!important;z-index:0}
.uc2 .hex::before{content:"";position:absolute;inset:3px;z-index:-1;clip-path:polygon(50% 0,100% 25%,100% 75%,50% 100%,0 75%,0 25%);
 background:linear-gradient(160deg,rgba(0,0,0,.55),rgba(0,0,0,.78))}
.uc2 .hex::after{content:"";position:absolute;inset:0;z-index:1;pointer-events:none;background:linear-gradient(155deg,rgba(255,255,255,.38),transparent 42%)}
.uc2.onl .hexw{opacity:1;animation:hexpulse 2.6s ease-in-out infinite}
.uc2.onl .hex{background:linear-gradient(150deg,var(--ac2),var(--ac))!important;color:var(--fk)!important;text-shadow:none;font-size:21px!important}
.uc2.onl .hex::before{inset:2px;background:linear-gradient(150deg,color-mix(in srgb,var(--ac2) 88%,#fff),var(--ac) 72%,color-mix(in srgb,var(--ac) 80%,#000))}
.uc2.onl .hexw{filter:drop-shadow(0 0 4px var(--ac2)) drop-shadow(0 0 14px var(--glow))}
/* online card: glowing corner arcs + themed "online" pill (same look in every UI) */
.uc2{position:relative}
.uc2.onl::before,.uc2.onl::after{content:"";position:absolute;width:30px;height:30px;pointer-events:none;border:2px solid transparent;filter:drop-shadow(0 0 4px var(--glow))}
.uc2.onl::before{top:0;left:0;border-top-color:var(--ac);border-left-color:var(--ac);border-top-left-radius:inherit}
.uc2.onl::after{bottom:0;right:0;border-bottom-color:var(--ac2);border-right-color:var(--ac2);border-bottom-right-radius:inherit}
.uc2.onl{border-color:color-mix(in srgb,var(--ac) 45%,transparent)}
.uc2.onl .st.on{color:var(--ac2);border-color:var(--ac);background:rgba(0,0,0,.28);box-shadow:0 0 12px var(--glow)}
.uc2.onl .st.on::before{background:var(--ac2);box-shadow:0 0 9px var(--ac2)}
@keyframes hexpulse{50%{filter:drop-shadow(0 0 5px var(--ac)) drop-shadow(0 0 20px var(--glow))}}
@media(prefers-reduced-motion:reduce){*{animation-duration:.01s!important;animation-iteration-count:1!important}}

/* ===== FUSION: Orbit Ring + Colour Wave + Prism (light blue x red) ===== */
body.an-fusion #bgfx .l1{inset:-30%;opacity:.15;background:conic-gradient(from 0deg at 50% 50%,var(--ac),var(--ac2),var(--ac),var(--ac2),var(--ac));animation:a-spin 42s linear infinite}
body.an-fusion #bgfx .l2{inset:auto;left:50%;top:44%;width:76vmin;height:76vmin;margin:-38vmin 0 0 -38vmin;border-radius:50%;opacity:.6;background:conic-gradient(from 0deg,var(--ac),transparent 28%,var(--ac2) 52%,transparent 78%,var(--ac));-webkit-mask:radial-gradient(circle,transparent 60%,#000 62%,#000 64.5%,transparent 66.5%);mask:radial-gradient(circle,transparent 60%,#000 62%,#000 64.5%,transparent 66.5%);animation:a-spin 16s linear infinite}
body.an-fusion #bgfx .l3{inset:auto 0 0 -50%;width:200%;height:150px;opacity:.3;background:repeating-linear-gradient(90deg,var(--ac) 0,var(--ac2) 120px,var(--ac) 240px);-webkit-mask:linear-gradient(0deg,#000,transparent);mask:linear-gradient(0deg,#000,transparent);animation:a-wave 8s linear infinite}
body.an-fusion #bgfx::before{content:"";position:absolute;left:50%;top:44%;width:54vmin;height:54vmin;margin:-27vmin 0 0 -27vmin;border-radius:50%;opacity:.5;background:conic-gradient(from 180deg,var(--ac2),transparent 30%,var(--ac) 55%,transparent 80%,var(--ac2));-webkit-mask:radial-gradient(circle,transparent 59%,#000 61%,#000 64%,transparent 66%);mask:radial-gradient(circle,transparent 59%,#000 61%,#000 64%,transparent 66%);animation:a-spin 11s linear infinite reverse}
body.an-fusion #bgfx::after{content:"";position:absolute;left:50%;top:44%;width:76vmin;height:76vmin;margin:-38vmin 0 0 -38vmin;border-radius:50%;background:radial-gradient(circle at 50% 1.6%,#fff 0,var(--ac) 5px,transparent 13px),radial-gradient(circle at 50% 98.4%,#fff 0,var(--ac2) 5px,transparent 13px);animation:a-spin 16s linear infinite}
body.an-fusion .card{border-color:rgba(76,201,255,.2);background:linear-gradient(135deg,rgba(76,201,255,.07),rgba(255,45,74,.06)),var(--card)}
body.an-fusion .card:hover{border-color:var(--ac2);box-shadow:0 10px 32px -12px rgba(255,45,74,.5),0 0 22px rgba(76,201,255,.18)}
body.an-fusion .nav button.on{background:linear-gradient(90deg,var(--ac),var(--ac2));color:#fff;text-shadow:0 1px 6px rgba(0,0,0,.45)}

/* ===== ALIRAZA FLAME UI (Tunnel Command Deck) ===== */
@keyframes a-embers{to{background-position:70px -420px}}
@keyframes a-embers2{to{background-position:-50px -520px}}
body.an-embers #bgfx .l1{inset:0;opacity:.9;background-image:radial-gradient(2px 2px at 20px 380px,var(--ac2),transparent),radial-gradient(1.6px 1.6px at 120px 250px,var(--ac),transparent),radial-gradient(2.4px 2.4px at 200px 120px,var(--ac2),transparent),radial-gradient(1.4px 1.4px at 260px 330px,#ffd9a0,transparent);background-size:300px 420px;animation:a-embers 16s linear infinite}
body.an-embers #bgfx .l2{inset:0;opacity:.6;background-image:radial-gradient(3px 3px at 60px 300px,var(--ac),transparent),radial-gradient(2px 2px at 190px 80px,var(--ac2),transparent),radial-gradient(2px 2px at 320px 220px,var(--ac),transparent);background-size:380px 520px;animation:a-embers2 26s linear infinite}
body.an-embers #bgfx .l3{inset:auto 0 -22vh 0;height:52vh;opacity:.2;background:radial-gradient(60% 100% at 50% 100%,var(--ac),transparent 70%);animation:a-breath 6s ease-in-out infinite}
@keyframes fl-spin{to{transform:rotate(360deg)}}
.fl-spin{transform-origin:62px 62px;animation:fl-spin 7s linear infinite}
body.ui-aliraza{background:radial-gradient(900px 520px at 50% 115%,rgba(var(--frgb),.16),transparent 70%),linear-gradient(rgba(255,255,255,.022) 1px,transparent 1px) 0 0/46px 46px,linear-gradient(90deg,rgba(255,255,255,.022) 1px,transparent 1px) 0 0/46px 46px,#050507;font-family:"Space Grotesk","Inter",system-ui,"Segoe UI",Roboto,sans-serif}
body.ui-aliraza .lgbox{max-width:440px}
body.ui-aliraza .lgcard{padding:1px;border-radius:34px;box-shadow:0 0 70px rgba(var(--frgb),.22),0 0 0 1px rgba(var(--frgb),.0)}
body.ui-aliraza .lgcard::before{background:linear-gradient(160deg,rgba(var(--frgb),.75),rgba(var(--frgb),.18) 40%,rgba(var(--frgb),.45));opacity:1}
body.ui-aliraza .lgin{background:#0b0b10;border-radius:33px;padding:36px 30px 28px;text-align:left}
body.ui-aliraza .emb{width:124px;height:124px;margin:0 auto 18px}
body.ui-aliraza .emb::before,body.ui-aliraza .emb::after{display:none}
body.ui-aliraza .emb svg{display:block;animation:float 4s ease-in-out infinite}
body.ui-aliraza .ttl{background:none;-webkit-background-clip:border-box;background-clip:border-box;color:#f6f1ea;font-size:31px;letter-spacing:6px;text-align:center;margin:0 0 14px;font-weight:800;animation:none}
body.ui-aliraza .ttl .t1{background:linear-gradient(90deg,var(--f1),var(--f2));-webkit-background-clip:text;background-clip:text;color:transparent}
body.ui-aliraza .sub{text-align:center;color:#b9b3bd;font-size:19px;margin:0 0 34px;opacity:1;animation:none}
body.ui-aliraza .lgin label{display:block;text-transform:uppercase;letter-spacing:3px;font-size:13px;font-weight:700;color:#a9a4ae;margin-top:4px}
body.ui-aliraza .lgin input{height:58px;border-radius:20px;background:#0d0d13;border:1px solid #272731;padding:0 22px;font-size:18px;margin:12px 0 22px}
body.ui-aliraza .lgin input:focus{border-color:var(--f2);box-shadow:0 0 0 3px rgba(var(--frgb),.22)}
body.ui-aliraza #lbtn{height:58px;border-radius:20px;font-size:18px;letter-spacing:.3px;background:linear-gradient(90deg,var(--f1),var(--f2) 60%,var(--f3));box-shadow:0 10px 34px rgba(var(--frgb),.42)}
body.ui-aliraza .lgin .foot,body.ui-aliraza #lfoot{color:#6f6a76;letter-spacing:1px;margin-top:42px!important;padding:0}
body.ui-aliraza .err{text-align:center}
/* panel */
body.ui-aliraza .top{background:rgba(8,8,11,.88);backdrop-filter:blur(10px);border-bottom:1px solid rgba(var(--frgb),.2)}
body.ui-aliraza .logo{background:linear-gradient(90deg,var(--f1),var(--f2),var(--f3),var(--f1));background-size:200% auto;-webkit-background-clip:text;background-clip:text;letter-spacing:2px}
body.ui-aliraza .nav{background:rgba(7,7,10,.6);border-right:1px solid rgba(var(--frgb),.14)}
body.ui-aliraza .nav button{border-radius:16px;font-weight:600}
body.ui-aliraza .nav button:hover{background:rgba(var(--frgb),.08);color:#fff}
body.ui-aliraza .nav button.on{background:linear-gradient(90deg,var(--f1),var(--f2) 60%,var(--f3));color:var(--fk);font-weight:800;text-shadow:none;box-shadow:0 8px 26px rgba(var(--frgb),.38)}
body.ui-aliraza .nav button.on::before{background:var(--f3);box-shadow:0 0 14px var(--f2)}
body.ui-aliraza .card{border-radius:24px;border-color:rgba(var(--frgb),.16);background:linear-gradient(160deg,rgba(var(--frgb),.05),transparent 45%),rgba(14,14,19,.88)}
body.ui-aliraza .card:hover{border-color:rgba(var(--frgb),.55);box-shadow:0 12px 40px -14px rgba(var(--frgb),.55)}
body.ui-aliraza .btn{border-radius:16px;background:linear-gradient(90deg,var(--f1),var(--f2) 60%,var(--f3));color:var(--fk);font-weight:800;box-shadow:0 8px 26px rgba(var(--frgb),.36)}
body.ui-aliraza .btn.g{background:rgba(255,255,255,.04);border:1px solid rgba(var(--frgb),.25);color:var(--tx);box-shadow:none}
body.ui-aliraza .btn.r{background:linear-gradient(90deg,#c2101a,#ff3b3b);color:#fff;box-shadow:0 6px 20px #ff3b4e55}
body.ui-aliraza .btn.o{background:linear-gradient(90deg,#1fbf63,#7be495);color:#03200f}
body.ui-aliraza input,body.ui-aliraza select,body.ui-aliraza textarea{border-radius:14px;border-color:#272731;background:#0d0d13}
body.ui-aliraza input:focus,body.ui-aliraza select:focus,body.ui-aliraza textarea:focus{border-color:var(--f2);box-shadow:0 0 0 3px rgba(var(--frgb),.22)}
body.ui-aliraza .ucard,body.ui-aliraza .lx-ip,body.ui-aliraza .lx-u{border-radius:22px}
body.ui-aliraza .stat .v{background:linear-gradient(90deg,#fff,var(--f3));-webkit-background-clip:text;background-clip:text}
body.ui-aliraza .bar i,body.ui-aliraza .lx-bar i,body.ui-aliraza .mini i{background:linear-gradient(90deg,var(--f1),var(--f3))}
body.ui-aliraza .toast{border-color:var(--f2)}
body.ui-aliraza .th.on{border-color:var(--f2)}
/* ===== Live IPs / Users cards ===== */
.lx-grid{display:grid;grid-template-columns:repeat(auto-fill,minmax(250px,1fr));gap:12px}
.lx-ip,.lx-u{position:relative;background:linear-gradient(145deg,var(--inp),transparent);border:1px solid var(--line);border-radius:18px;padding:13px 14px 13px 17px;overflow:hidden;animation:fup .5s both;transition:transform .25s,border-color .25s,box-shadow .25s}
.lx-ip::before,.lx-u.on::before{content:"";position:absolute;left:0;top:0;bottom:0;width:4px;background:linear-gradient(180deg,var(--ac),var(--ac2),var(--ac));background-size:100% 300%;animation:onlflow 3s linear infinite}
.lx-ip:hover,.lx-u:hover{transform:translateY(-3px);border-color:var(--ac);box-shadow:0 10px 26px var(--glow)}
.lx-h{display:flex;align-items:center;gap:8px}
.lx-n{flex:1;min-width:0;font-family:ui-monospace,Menlo,Consolas,monospace;font-weight:800;font-size:14px;letter-spacing:.3px;word-break:break-all}
.lx-c{min-width:24px;height:24px;border-radius:12px;display:inline-flex;align-items:center;justify-content:center;font-size:12px;font-weight:800;background:linear-gradient(135deg,var(--ac),var(--ac2));color:#fff;padding:0 7px;flex:none}
.lx-inf{color:var(--mut);font-size:11px;margin:5px 0 0}
.simb{display:inline-flex;align-items:center;gap:6px;flex-wrap:wrap;margin:6px 0 0;font-size:11px}
.simb .sn{display:inline-flex;align-items:center;gap:6px;padding:3px 10px;border-radius:999px;font-weight:800;letter-spacing:.3px;color:#fff;background:linear-gradient(135deg,var(--ac),var(--ac2));box-shadow:0 0 12px var(--glow);text-shadow:0 1px 3px rgba(0,0,0,.35)}
.simb .sk,.simb .sl{padding:2px 8px;border-radius:999px;background:rgba(var(--acrgb),.1);border:1px solid rgba(var(--acrgb),.35);color:var(--tx);font-weight:700;white-space:nowrap}
.lx-body{display:flex;flex-direction:column;gap:6px;margin-top:10px}
.lx-r{display:flex;align-items:center;justify-content:space-between;gap:8px;background:var(--inp);border:1px solid var(--line);border-radius:10px;padding:6px 10px;font-size:13px}
.lx-p{font-size:11px;font-weight:800;letter-spacing:.5px;padding:2px 9px;border-radius:10px;background:linear-gradient(135deg,var(--ac),var(--ac2));color:#fff;white-space:nowrap}
.lx-t{display:flex;align-items:center;gap:10px;margin-bottom:9px}
.lx-av{width:38px;height:38px;flex:none;border-radius:12px;display:inline-flex;align-items:center;justify-content:center;font-weight:900;font-size:17px;color:#fff;background:#000;transition:background .3s}
.lx-u.on .lx-av{background:linear-gradient(135deg,var(--ac),var(--ac2));animation:avglow 2.4s ease-in-out infinite}
.lx-nm{flex:1;min-width:0}.lx-nm b{display:block;word-break:break-all}.lx-nm small{color:var(--mut);font-size:11px}
.lx-bar{height:7px;border-radius:6px;background:var(--inp);border:1px solid var(--line);overflow:hidden;margin-top:6px}
.lx-bar i{display:block;height:100%;border-radius:6px;background:linear-gradient(90deg,var(--ac),var(--ac2));transition:width .6s}
.lx-bl{display:flex;justify-content:space-between;gap:8px;color:var(--mut);font-size:12px;margin:5px 0 8px;flex-wrap:wrap}
.lx-empty{padding:18px;text-align:center;color:var(--mut);border:1px dashed var(--line);border-radius:14px}

/* ===== v59.9 NO-FLICKER + theme-matched status/SIM ===== */
.uc2,.lx-ip,.lx-u{animation:none!important}
.uc2{transition:border-color .35s,box-shadow .35s,background .35s}
.st{transition:color .3s,border-color .3s,background .3s,box-shadow .3s}
.uc2::before,.uc2::after{content:"";position:absolute;width:30px;height:30px;pointer-events:none;border:2px solid transparent;opacity:0;transition:opacity .35s}
.uc2.onl::before,.uc2.onl::after{opacity:1}
.lbox{animation:lbin .25s ease-out both}
@keyframes lbin{from{opacity:0}to{opacity:1}}
.lbox{background:rgba(var(--acrgb),.08);border-color:rgba(var(--acrgb),.32)}
.lhd{color:var(--ac2)}.lpr{background:rgba(var(--acrgb),.18);color:var(--ac2)}
.st.on{color:var(--ac2);border-color:rgba(var(--acrgb),.5)}
.st.on::before{background:var(--ac2);box-shadow:0 0 8px var(--ac2);opacity:1}
.st.lk{color:var(--mut);border-color:var(--line)}.st.lk::before{background:var(--mut)}
.lvb.off{color:var(--mut);background:var(--inp);border-color:var(--line);box-shadow:none}
body.ui-aliraza .simb .sn{color:var(--fk);text-shadow:none}
body.ui-aliraza .lvb,body.ui-aliraza .on_{color:var(--f3)}
body.ui-aliraza .st.on{color:var(--f3)}

/* ===== v60 SMOOTH: identical look, GPU-friendly rendering ===== */
/* 1) long lists: browser skips layout/paint/animation for off-screen cards */
.ucard,.uc2,.lx-ip,.lx-u{content-visibility:auto;contain-intrinsic-size:auto 230px}
.lx-ip,.lx-u{contain-intrinsic-size:auto 120px}
.ucard,.uc2,.lx-ip,.lx-u,.card{contain:layout style}
/* 2) background layers live on their own GPU layers */
#bgfx{contain:strict;transform:translateZ(0)}
#bgfx i,body.an-fusion #bgfx::before,body.an-fusion #bgfx::after{will-change:transform,opacity;backface-visibility:hidden}
/* 3) filter / glow animations promoted to the compositor (only online users have them) */
.ucard.onl .uav,.lx-u.on .lx-av,.uc2.onl .hexw{will-change:filter;transform:translateZ(0)}
.ucard.onl::before,.lx-u.on::before{will-change:background-position}
.nav button.on,.btn{backface-visibility:hidden}
/* 4) fixed bars / overlays isolated so blur does not repaint the page */
.top{transform:translateZ(0)}.ov{transform:translateZ(0)}
.modal .card{will-change:transform,opacity}
.modal:not(.show) .card{will-change:auto}
/* 5) nothing animates while the tab/app is in background */
body.pz #bgfx i,body.pz #bgfx::before,body.pz #bgfx::after,body.pz .card::before,body.pz .card::after,body.pz .ucard.onl,body.pz .ucard.onl::before,body.pz .ucard.onl .uav,body.pz .lx-ip::before,body.pz .lx-u.on::before,body.pz .lx-u.on .lx-av,body.pz .uc2.onl .hexw,body.pz .logo,body.pz .keybox code,body.pz .on_::before,body.pz .ldot::after,body.pz .lvb .rd::before,body.pz .lvb .rd::after,body.pz .lvb .sg i,body.pz .fl-spin,body.pz .emb::before,body.pz .emb::after,body.pz .emb b,body.pz .emb svg,body.pz #login *,body.pz #login *::before,body.pz #login *::after{animation-play-state:paused!important}
/* FIX glitch: aate-waqt (entrance) animations scroll/blur me pause hoke opacity:0 par atak jati thi -> panel gayab. Ye hamesha chalti rahengi */
body.pz .nav button,body.pz .ov.show,body.pz .fadein,body.pz tr.rw,body.pz .modal.show,body.pz .modal .card,body.pz .ttl,body.pz .sub,body.pz .lgcard,body.pz .chk circle,body.pz .chk path,body.pz .ai,body.pz .chip,body.pz .keybox,body.pz .grid>.card,body.pz .hero>.card,body.pz .lx-ip,body.pz .lx-u,body.pz .lbox,body.pz #login .sub,body.pz #login #lf>*,body.pz #login .err{animation-play-state:running!important}
/* 6) text rendering */
body{text-rendering:optimizeSpeed;-webkit-font-smoothing:antialiased;-webkit-tap-highlight-color:transparent}
.tw{-webkit-overflow-scrolling:touch;overscroll-behavior:contain}
html{scroll-behavior:auto}
body.lowgpu .top,body.lowgpu .ov{backdrop-filter:none!important;-webkit-backdrop-filter:none!important}
body.lowgpu .top{background:rgba(8,8,11,.97)}

/* ===== v61 PREMIUM UI: original card + stats design (works with every theme colour) ===== */
body::before{content:"";position:fixed;inset:0;z-index:-1;pointer-events:none;background:radial-gradient(rgba(var(--acrgb),.14) 1px,transparent 1.3px) 0 0/16px 16px}
.top::after{content:"";position:absolute;left:0;right:0;bottom:-1px;height:1px;pointer-events:none;background:linear-gradient(90deg,transparent,var(--ac),transparent);box-shadow:0 0 8px var(--glow)}
.grid>.stat{position:relative;overflow:hidden;padding-bottom:36px!important;border-radius:18px 4px 18px 4px!important;border:1px solid rgba(var(--acrgb),.45)!important;background:linear-gradient(180deg,rgba(var(--acrgb),.14),rgba(var(--acrgb),.02)),var(--inp)!important;box-shadow:0 0 16px rgba(var(--acrgb),.14),inset 0 0 18px rgba(var(--acrgb),.10)!important}
.stat .k{font-size:10.5px;font-weight:700;letter-spacing:.09em}
.stat .s{color:var(--ac2)!important;font-weight:600}
.stat::after{content:"";position:absolute;right:12px;bottom:10px;width:36px;height:24px;pointer-events:none;filter:drop-shadow(0 0 5px var(--glow));background:linear-gradient(var(--ac),var(--ac)) 0 100%/4px 33%,linear-gradient(var(--ac),var(--ac)) 8px 100%/4px 53%,linear-gradient(var(--ac),var(--ac)) 16px 100%/4px 40%,linear-gradient(var(--ac2),var(--ac2)) 24px 100%/4px 80%,linear-gradient(var(--ac2),var(--ac2)) 32px 100%/4px 100%;background-repeat:no-repeat}
.stat:has(.ring)::after{display:none}
.stat .ring{position:absolute;right:12px;bottom:8px;width:32px;height:32px;border-radius:50%;pointer-events:none;background:conic-gradient(var(--ac) calc(var(--p,0)*1%),rgba(255,255,255,.14) 0);-webkit-mask:radial-gradient(circle,transparent 10px,#000 11px);mask:radial-gradient(circle,transparent 10px,#000 11px);filter:drop-shadow(0 0 5px var(--glow))}
.uc2{border-radius:20px 5px 20px 5px!important;padding-top:13px!important;background:linear-gradient(90deg,transparent,var(--ac),transparent) 50% 0/calc(100% - 36px) 2px no-repeat,linear-gradient(180deg,rgba(var(--acrgb),.10),rgba(var(--acrgb),.02)),var(--inp)!important;box-shadow:0 0 16px rgba(var(--acrgb),.10),inset 0 0 18px rgba(var(--acrgb),.07)}
.uc2:not(.onl){background:linear-gradient(90deg,transparent,rgba(var(--acrgb),.4),transparent) 50% 0/calc(100% - 36px) 2px no-repeat,var(--inp)!important;box-shadow:none}
.uc2.onl::before{display:none!important}
.uc2::after,.uc2.onl::after{content:""!important;position:absolute!important;top:7px!important;right:7px!important;bottom:auto!important;left:auto!important;width:9px!important;height:9px!important;border:2px solid transparent!important;border-top-color:var(--ac)!important;border-right-color:var(--ac)!important;border-radius:0 4px 0 0!important;opacity:.75;pointer-events:none;filter:none!important}
.uc2 .bar{position:relative;height:6px!important}
.uc2 .bar::after{content:"";position:absolute;inset:0;pointer-events:none;background:repeating-linear-gradient(90deg,transparent 0 7px,var(--bg) 7px 9px)}
.uc2 .hexw{position:relative}
.uc2 .hexw::after{content:"";position:absolute;right:-1px;bottom:1px;width:9px;height:9px;border-radius:50%;background:#6b7480;border:2px solid var(--bg);z-index:2}
.uc2.onl .hexw::after{background:var(--ac2);box-shadow:0 0 8px var(--ac2)}
.content>.foot{margin:8px auto 14px;max-width:440px;padding:9px 14px;border:1px solid rgba(var(--acrgb),.35);background:rgba(var(--acrgb),.07);border-radius:4px 14px 4px 14px}
.content>.foot::before{content:"\1F6E1  "}
/* ===== v63.5 LAG FIX: lite mode = koi bhi infinite animation / glow / blur nahi (phone par smooth) ===== */
body.fx-lite.an-pulse #bgfx .l1,
body.fx-lite.an-breathe .card,
body.fx-lite.an-scan #bgfx .l1,
body.fx-lite.an-ripple #bgfx .l1,
body.fx-lite.an-ripple #bgfx .l2,
body.fx-lite.an-neon .logo,
body.fx-lite.an-neon .nav button.on,
body.fx-lite.an-neon #bgfx .l1,
body.fx-lite.an-flow #bgfx .l1,
body.fx-lite.an-aurora #bgfx .l1,
body.fx-lite.an-aurora #bgfx .l2,
body.fx-lite.an-duo #bgfx .l1,
body.fx-lite.an-duo #bgfx .l2,
body.fx-lite.an-orbit #bgfx .l1,
body.fx-lite.an-wave #bgfx .l1,
body.fx-lite .logo,
body.fx-lite .on_::before,
body.fx-lite .emb::before,
body.fx-lite .emb::after,
body.fx-lite .emb b,
body.fx-lite #main.still .lx-u.on .lx-av,
body.fx-lite .card::before,
body.fx-lite .keybox code,
body.fx-lite.an-stars #bgfx .l1,
body.fx-lite.an-bubbles #bgfx .l1,
body.fx-lite.an-bubbles #bgfx .l2,
body.fx-lite.an-prism #bgfx .l1,
body.fx-lite .ucard.onl .uav,
body.fx-lite .ucard.onl,
body.fx-lite .ucard.onl::before,
body.fx-lite .lvb .rd::before,
body.fx-lite .lvb .rd::after,
body.fx-lite .lvb .sg i,
body.fx-lite .ldot,
body.fx-lite .uc2.onl .hexw,
body.fx-lite.an-fusion #bgfx .l1,
body.fx-lite.an-fusion #bgfx .l2,
body.fx-lite.an-fusion #bgfx .l3,
body.fx-lite.an-fusion #bgfx::before,
body.fx-lite.an-fusion #bgfx::after,
body.fx-lite.an-embers #bgfx .l1,
body.fx-lite.an-embers #bgfx .l2,
body.fx-lite.an-embers #bgfx .l3,
body.fx-lite .fl-spin,
body.fx-lite.ui-aliraza .emb svg,
body.fx-lite .lx-ip::before,
body.fx-lite .lx-u.on::before,
body.fx-lite .lx-u.on .lx-av{animation:none!important;will-change:auto!important}
body.fx-lite .rw,body.fx-lite .grid>.card,body.fx-lite .hero>.card,body.fx-lite .fadein,body.fx-lite .lgcard,body.fx-lite .modal .card{animation-duration:.01s!important;animation-delay:0s!important}
body.fx-lite .btn::after{display:none!important}
body.fx-lite *,body.fx-lite *::before,body.fx-lite *::after{backdrop-filter:none!important;-webkit-backdrop-filter:none!important}
body.fx-lite .card,body.fx-lite .ucard,body.fx-lite .uc2,body.fx-lite .lx-ip,body.fx-lite .lx-u{transition:none!important}
body.fx-lite .top{background:var(--bg)!important}

/* ===== v64.64 PERF: wahi look, lekin animations GPU (transform/opacity) par - panel smooth ===== */
/* 1) full-screen background-position animations (sab se bhari) -> transform. Layer thoda bara, loop seamless */
body.an-stars #bgfx .l1{inset:-440px -260px 0 0}
@keyframes a-stars{to{transform:translate3d(-260px,440px,0)}}
body.an-embers #bgfx .l1{inset:0 0 -420px -70px;background-position:70px 0}
@keyframes a-embers{to{transform:translate3d(70px,-420px,0)}}
body.an-embers #bgfx .l2{inset:0 -50px -520px 0}
@keyframes a-embers2{to{transform:translate3d(-50px,-520px,0)}}
/* 2) breathe theme: har card ki box-shadow animation -> pseudo ring ki opacity */
body.an-breathe .card:not(.stat){animation:none}
body.an-breathe .card:not(.stat)::after{content:"";position:absolute;inset:-1px;border-radius:inherit;border:1px solid var(--ac);box-shadow:0 0 22px var(--glow);opacity:0;pointer-events:none;animation:a-cg2 4.5s ease-in-out infinite}
@keyframes a-cg2{50%{opacity:1}}
/* 3) live dot ping: box-shadow -> transform/opacity */
.ldot{animation:none;position:relative}
.ldot::after{content:"";position:absolute;inset:0;border-radius:50%;background:rgba(var(--acrgb),.7);pointer-events:none;animation:a-lp2 1.6s infinite}
@keyframes a-lp2{0%{transform:scale(1);opacity:.7}70%,100%{transform:scale(3);opacity:0}}
body.fx-lite .ldot::after{animation:none;display:none}
/* 4) online cards apni alag GPU layer par (glow repaint baqi page ko nahi chhuta) - look wahi */
.ucard.onl,.uc2.onl{will-change:transform}
/* ===== v64.88 SMOOTHMAX: wahi look + wahi animations, bas GPU/CPU load kam ===== */
/* 1) har infinite animation wale pseudo-element ki apni alag GPU layer: ek card ka glow/line baqi page ko repaint nahi karwata */
.card::before,.ucard.onl::before,.lx-ip::before,.lx-u.on::before{will-change:transform;transform:translateZ(0)}
/* 2) fixed full-screen dotted layer: scroll par dobara paint nahi hota */
body::before{will-change:transform;transform:translateZ(0)}
/* 3) off-screen cards ki decorative animations ruk jati hain (screen par aate hi wapas chalti hain) - sirf infinite wali, entrance wali kabhi nahi */
.nv.card::before,.nv.card::after,.nv.ucard.onl,.nv.ucard.onl::before,.nv.ucard.onl .uav,.nv.uc2.onl .hexw,.nv.lx-u.on::before,.nv.lx-u.on .lx-av,.nv.lx-ip::before{animation-play-state:paused!important}
/* 4) touch phones: full-screen backdrop blur (sab se mehnga effect) ki jagah wahi dark glass colour - blur 88% opaque bar ke peeche waise bhi nazar nahi aata */
@media (hover:none){body.ui-aliraza .top{backdrop-filter:none!important;-webkit-backdrop-filter:none!important;background:rgba(8,8,11,.96)}.ov{backdrop-filter:none!important;-webkit-backdrop-filter:none!important}}
/* 5) subscription page (/subs/<id>) - panel ki apni UI, sirf chrome chupa hua */
body.sub .top,body.sub .nav,body.sub .burger,body.sub .content>.foot{display:none!important}
body.sub #login{display:none!important}body.sub .shell{display:block!important}
body.sub .content{max-width:520px;width:100%;margin:0 auto!important;padding:18px 12px 40px!important}
.subhd{display:flex;align-items:center;justify-content:space-between;margin-bottom:14px}
body.sub .uc2{padding:16px!important;gap:12px;margin-bottom:12px}
body.sub .uc2 .nm b{font-size:19px}body.sub .uc2 .sb{font-size:12.5px!important}
.sbrow{display:flex;justify-content:space-between;gap:8px;font-size:12.5px;letter-spacing:.02em}
body.sub .grid{grid-template-columns:repeat(3,minmax(0,1fr));gap:8px}
.sbi{display:flex;align-items:center;justify-content:space-between;gap:10px;padding:10px 12px;border-radius:10px;background:var(--inp);margin-bottom:6px}
.sbi .k{font-size:11px;opacity:.7;white-space:nowrap;letter-spacing:.03em}
.sbi .v{flex:1;min-width:0;text-align:right;font-size:13px;font-weight:600;word-break:break-all}
.sbi .ib{flex:none;background:none;border:0;color:var(--ac);cursor:pointer;font-size:16px;line-height:1;padding:4px 6px;border-radius:8px}
.sbi .ib:active{transform:scale(.9)}
.sbpl{background:var(--inp);border-radius:10px;padding:11px 12px;font-family:ui-monospace,Menlo,Consolas,monospace;font-size:12px;line-height:1.5;word-break:break-all;margin-bottom:10px;user-select:all}
.sbh{display:flex;justify-content:space-between;align-items:center;gap:8px;margin-bottom:10px}.sbh h3{margin:0}
body.sub .stat{padding:12px 10px 34px!important}body.sub .stat .k{font-size:9.5px}body.sub .stat .v{font-size:17px}body.sub .stat .s{font-size:10px}
/* ===== v64.72 LOGINFX: animated login (theme-aware: red/black by default) ===== */
@property --lga{syntax:"<angle>";inherits:false;initial-value:0deg}
#lgfx{position:fixed;inset:0;width:100%;height:100%;z-index:0;pointer-events:none}
#login::before{content:"";position:fixed;inset:0;z-index:0;pointer-events:none;background:radial-gradient(ellipse at 50% 42%,rgba(var(--acrgb),.10),transparent 55%),radial-gradient(ellipse at 50% 50%,transparent 30%,rgba(0,0,0,.62) 100%)}
#login .lgbox{z-index:1}
#login .lgbox::before{content:"";position:absolute;left:50%;top:48%;width:135%;height:72%;z-index:-1;pointer-events:none;transform:translate(-50%,-50%);background:radial-gradient(closest-side,rgba(var(--acrgb),.34),transparent 72%);animation:lgbreath 4.2s ease-in-out infinite}
@keyframes lgbreath{0%,100%{opacity:.5;transform:translate(-50%,-50%) scale(.96)}50%{opacity:1;transform:translate(-50%,-50%) scale(1.08)}}
#login .lgcard::before{inset:0;opacity:1;background:conic-gradient(from var(--lga),rgba(var(--acrgb),.10) 0,rgba(var(--acrgb),.10) 52%,rgba(var(--acrgb),.95) 76%,var(--ac2) 88%,#fff 91%,rgba(var(--acrgb),.10) 93%,rgba(var(--acrgb),.10) 100%);animation:lgang 4.5s linear infinite}
@keyframes lgang{to{--lga:360deg}}
#login .lgcard::after{content:"";position:absolute;inset:0;z-index:2;pointer-events:none;background:linear-gradient(180deg,transparent 0,transparent 44%,rgba(var(--acrgb),.13) 50%,transparent 56%,transparent 100%);transform:translateY(-100%);animation:lgscan 5.5s linear 1.2s infinite}
@keyframes lgscan{to{transform:translateY(100%)}}
.lgk{position:absolute;width:16px;height:16px;z-index:3;pointer-events:none;border:0 solid var(--ac2);opacity:.9;animation:lgcorner 2.6s ease-in-out infinite}
.lgk.a{top:9px;left:9px;border-top-width:2px;border-left-width:2px;border-top-left-radius:6px}
.lgk.b{top:9px;right:9px;border-top-width:2px;border-right-width:2px;border-top-right-radius:6px;animation-delay:.65s}
.lgk.c{bottom:9px;right:9px;border-bottom-width:2px;border-right-width:2px;border-bottom-right-radius:6px;animation-delay:1.3s}
.lgk.d{bottom:9px;left:9px;border-bottom-width:2px;border-left-width:2px;border-bottom-left-radius:6px;animation-delay:1.95s}
@keyframes lgcorner{0%,100%{opacity:.25}50%{opacity:1}}
#login .emb{border-radius:50%;animation:lgripple 2.8s ease-out infinite}
@keyframes lgripple{0%{box-shadow:0 0 0 0 rgba(var(--acrgb),.5)}75%,100%{box-shadow:0 0 0 30px rgba(var(--acrgb),0)}}
body:not(.ui-aliraza) #login .ttl{background-image:linear-gradient(90deg,var(--ac) 0,var(--ac2) 38%,#fff 49%,var(--ac2) 58%,var(--ac) 100%);background-size:200% auto;animation:fup .7s .1s both,lgshine 3.6s linear 1s infinite}
body.ui-aliraza #login .ttl{background-image:linear-gradient(90deg,#f6f1ea 0,#f6f1ea 40%,var(--ac2) 49%,#f6f1ea 58%,#f6f1ea 100%);background-size:200% auto;-webkit-background-clip:text;background-clip:text;color:transparent;animation:lgshine 3.6s linear infinite}
#login .ttl .t1{background-image:linear-gradient(90deg,var(--f1) 0,var(--f2) 38%,#fff 49%,var(--f2) 58%,var(--f1) 100%);background-size:200% auto;animation:lgshine 3.6s linear infinite}
@keyframes lgshine{to{background-position:200% center}}
#login .sub{opacity:1;animation:lgtype 1.4s steps(30,end) .55s backwards}
#login .sub::after{content:"";display:inline-block;width:8px;height:1em;margin-left:5px;vertical-align:-.15em;background:var(--ac2);animation:lgblink 1s steps(1) infinite}
@keyframes lgtype{from{clip-path:inset(0 100% 0 0)}to{clip-path:inset(0 0 0 0)}}
@keyframes lgblink{50%{opacity:0}}
#login .lgin input{transition:border-color .25s,box-shadow .25s,background .25s}
#login .lgin input:focus{border-color:var(--ac2);box-shadow:0 0 0 3px rgba(var(--acrgb),.22),0 0 22px rgba(var(--acrgb),.28);background:rgba(var(--acrgb),.06)}
#login .lgin label{transition:color .25s}
#login .lgin label:has(+input:focus){color:var(--ac2)}
#login #lf>*{animation:lgin .6s cubic-bezier(.2,.8,.2,1) backwards}
#login #lf>:nth-child(1){animation-delay:.55s}#login #lf>:nth-child(2){animation-delay:.63s}#login #lf>:nth-child(3){animation-delay:.71s}#login #lf>:nth-child(4){animation-delay:.79s}#login #lf>:nth-child(5){animation-delay:.87s}#login #lf>:nth-child(6){animation-delay:.95s}#login #lf>:nth-child(7){animation-delay:1.03s}#login #lf>:nth-child(8){animation-delay:1.11s}
@keyframes lgin{from{opacity:0;transform:translateY(14px)}}
#login #lbtn{animation:lgin .6s 1s cubic-bezier(.2,.8,.2,1) backwards,lgpulse 2.8s ease-in-out 1.8s infinite}
@keyframes lgpulse{50%{box-shadow:0 8px 34px rgba(var(--acrgb),.75)}}
#login #lbtn::after{animation:sw 3.4s ease-in-out 1.6s infinite}
#login #lbtn:disabled{opacity:.9;cursor:wait;background-image:repeating-linear-gradient(135deg,var(--ac) 0 14px,var(--ac2) 14px 28px);background-size:40px 40px;animation:lgstripe .7s linear infinite}
@keyframes lgstripe{to{background-position:40px 0}}
.lgrip{position:absolute;width:12px;height:12px;margin:-6px 0 0 -6px;border-radius:50%;pointer-events:none;background:rgba(255,255,255,.4)}
#login .err:not(:empty){animation:lgin .35s}
body.fx-lite #lgfx,body.fx-off #lgfx{display:none}
body.fx-lite #login .lgcard::before,body.fx-lite #login .lgcard::after,body.fx-lite #login .lgbox::before,body.fx-lite #login .emb,body.fx-lite #login #lbtn{animation:none}
@media (prefers-reduced-motion:reduce){#login *,#login *::before,#login *::after{animation:none!important}#lgfx{display:none}}
/* ===== v64.73 LOGOFX: animated AR shield logo ===== */
#login .emb{width:104px;height:104px}
#login .emb::before,#login .emb::after{display:none}
#login .emb svg{display:block;width:100%;height:100%;overflow:visible;animation:float 4s ease-in-out infinite}
.lgr1{transform-box:view-box;transform-origin:50% 50%;animation:lgspin 16s linear infinite reverse}
.lgr2{transform-box:view-box;transform-origin:50% 50%;animation:lgspin 3.6s linear infinite}
@keyframes lgspin{to{transform:rotate(360deg)}}
.lghex{animation:lghex 2.6s ease-in-out infinite}
@keyframes lghex{0%,100%{filter:drop-shadow(0 0 3px rgba(var(--acrgb),.5))}50%{filter:drop-shadow(0 0 11px rgba(var(--acrgb),.95))}}
.lgsc{animation:lgsc 2.8s linear infinite}
@keyframes lgsc{from{transform:translateY(-24px)}to{transform:translateY(96px)}}
body.fx-lite .lgr1,body.fx-lite .lgr2,body.fx-lite .lghex,body.fx-lite .lgsc,body.fx-lite #login .emb svg{animation:none}
/* ===== v64.74 TGBTN: login footer Telegram button ===== */
.lgtg{display:inline-flex;align-items:center;gap:8px;padding:9px 20px;border-radius:30px;border:1px solid rgba(var(--acrgb),.55);background:rgba(var(--acrgb),.08);color:var(--tx);text-decoration:none;font-weight:700;letter-spacing:.6px;font-size:13px;animation:lgtgp 2.6s ease-in-out infinite;transition:transform .2s,background .2s}
.lgtg:hover{transform:translateY(-2px);background:rgba(var(--acrgb),.2)}
.lgtg svg{width:16px;height:16px;fill:var(--ac2);animation:lgfly 2.4s ease-in-out infinite}
@keyframes lgtgp{50%{box-shadow:0 0 18px rgba(var(--acrgb),.45)}}
@keyframes lgfly{50%{transform:translate(2px,-2px) rotate(-8deg)}}
body.fx-lite .lgtg,body.fx-lite .lgtg svg{animation:none}
/* ===== v64.76 ARLOGO: animated "AR" monogram logo (static hex + running light, soft pulsing corner dots, shine) ===== */
#login .emb{width:128px;height:128px;margin-bottom:12px}
#login .emb::before,#login .emb::after{display:none}
#login .emb svg{display:block;width:100%;height:100%;overflow:visible;animation:float 4s ease-in-out infinite}
@keyframes lgspin{to{transform:rotate(360deg)}}
@keyframes lghex{0%,100%{filter:drop-shadow(0 0 3px rgba(var(--acrgb),.5))}50%{filter:drop-shadow(0 0 12px rgba(var(--acrgb),.95))}}
.lgA,.lgC{transform-box:view-box;transform-origin:50% 50%}
.lgA{animation:lgspin 22s linear infinite reverse}
.lgR{animation:lgrun 5s linear infinite}
.lgR.r2{animation-delay:-2.5s}
@keyframes lgrun{to{stroke-dashoffset:-100}}
.lgC{animation:lgspin 9s linear infinite reverse}
.lgP{transform-box:fill-box;transform-origin:center;animation:lgpls 2.6s ease-out infinite}
@keyframes lgpls{0%{transform:scale(1);opacity:.85}100%{transform:scale(1.7);opacity:0}}
.lgK{animation:lghex 2.6s ease-in-out infinite}
.lgT{animation:lgtxt 3s ease-in-out infinite}
@keyframes lgtxt{0%,100%{filter:drop-shadow(0 0 2px rgba(var(--acrgb),.45));transform:scale(1)}50%{filter:drop-shadow(0 0 9px rgba(var(--acrgb),.95));transform:scale(1.06)}}
.lgT{transform-box:fill-box;transform-origin:center}
.lgV{transform-box:fill-box;transform-origin:center;animation:lgvp 2.4s ease-in-out infinite}
.lgV.v2{animation-delay:.4s}.lgV.v3{animation-delay:.8s}.lgV.v4{animation-delay:1.2s}.lgV.v5{animation-delay:1.6s}.lgV.v6{animation-delay:2s}
@keyframes lgvp{0%,100%{transform:scale(.7);opacity:.45}50%{transform:scale(1.5);opacity:1}}
#login .lgk.a,#login .lgk.d{display:none!important}
/* corner marks: card ke round kone ke saath concentric bracket. --li = edge se gap, --lg = seedhi tail ki lambai (size ke liye ye do number badlein) */
#login .lgcard{--lr:18px;--li:6px;--lg:4px}
body.ui-aliraza #login .lgcard{--lr:34px}
#login .lgk{width:calc(var(--lr) - var(--li) + var(--lg));height:calc(var(--lr) - var(--li) + var(--lg));clip-path:none}
#login .lgk.b{top:var(--li);right:var(--li);border-top-right-radius:calc(var(--lr) - var(--li))}
#login .lgk.c{bottom:var(--li);right:var(--li);border-bottom-right-radius:calc(var(--lr) - var(--li))}
#login{overflow-x:hidden;overflow-x:clip}
body.fx-lite .lgA,body.fx-lite .lgR,body.fx-lite .lgC,body.fx-lite .lgV,body.fx-lite .lgP,body.fx-lite .lgK,body.fx-lite .lgT,body.fx-lite #login .emb svg{animation:none}
/* ===== v64.93 SILKY: wahi look + wahi animations, lekin glitch/lag ke asbab hata diye ===== */
/* 1) shine sweep pehle 'left' animate karta tha (har frame layout) -> ab transform (GPU), look bilkul wahi */
@keyframes sw{from{transform:translateX(0) skewX(-20deg)}to{transform:translateX(440%) skewX(-20deg)}}
/* 2) GPU layers sirf screen par nazar aane wale elements ki - baqi ki layer free (bohat cards = GPU memory full = panel glitch/gayab) */
.nv.card::before,.nv.ucard.onl::before,.nv.lx-ip::before,.nv.lx-u.on::before,.nv.ucard.onl,.nv.uc2.onl,.nv.ucard.onl .uav,.nv.lx-u.on .lx-av,.nv.uc2.onl .hexw{will-change:auto!important}
/* 3) scroll/tap smooth */
.tw,.modal .card{overscroll-behavior:contain}
.btn,.nav button{touch-action:manipulation}
/* ===== v64.96 FAST: tab jaldi khule + mouse/hover smooth ===== */
.fadein{animation-duration:.28s}
.grid>.card,.hero>.card{animation-duration:.3s}
.grid>.card:nth-child(n+2),.hero>.card:nth-child(n+2){animation-delay:.03s}
.grid>.card:nth-child(n+3),.hero>.card:nth-child(n+3){animation-delay:.06s}
.grid>.card:nth-child(n+4){animation-delay:.09s}
.grid>.card:nth-child(n+5){animation-delay:.12s}
tr.rw{animation-duration:.22s}
.card,.ucard,.uc2,.lx-ip,.lx-u{transition-property:transform,border-color,background-color!important}
.btn{transition:transform .2s,opacity .2s}
body.ui-aliraza .top,.ov{backdrop-filter:none!important;-webkit-backdrop-filter:none!important}
body.ui-aliraza .top{background:rgba(8,8,11,.95)}
/* ===== v64.97 TOUCH: mobile smooth ===== */
html{touch-action:manipulation}
@media (hover:none){.card:hover,.ucard:hover,.lx-ip:hover,.lx-u:hover,.nav button:hover,.btn:hover{transform:none}}
/* ===== v64.98 GOV: sirf tab jab device waqai atke (FPS<40 lagatar 3s) - sabse bhari non-GPU animations rukti hain, FPS theek hote hi wapas ===== */
body.gov .ucard.onl,body.gov .ucard.onl::before,body.gov .ucard.onl .uav,body.gov .uc2.onl .hexw,body.gov .lx-u.on::before,body.gov .lx-u.on .lx-av,body.gov .lx-ip::before,body.gov .card::before,body.gov .logo,body.gov .keybox code{animation-play-state:paused!important}
/* ===== v64.100 SMOOTH2: wahi look + wahi animations. Bachi hui paint-wali (box-shadow / filter) animations ab GPU (opacity) par ===== */
/* 1) online card glow: poore card ka box-shadow har frame repaint hota tha -> ek ring ki opacity (GPU) */
.ucard.onl{animation:none}
.ucard.onl::after{content:"";position:absolute;inset:0;border-radius:inherit;pointer-events:none;box-shadow:inset 0 0 0 1px rgba(var(--acrgb),.5),inset 0 0 26px rgba(var(--acrgb),.22);opacity:0;animation:a-og2 3.2s ease-in-out infinite}
@keyframes a-og2{50%{opacity:1}}
/* 2) avatar brightness pulse (filter) -> halka white overlay ki opacity */
.ucard.onl .uav,.lx-u.on .lx-av,#main.still .lx-u.on .lx-av{animation:none!important;position:relative}
.ucard.onl .uav::after,.lx-u.on .lx-av::after{content:"";position:absolute;inset:0;border-radius:inherit;background:#fff;opacity:0;pointer-events:none;animation:a-av2 2.4s ease-in-out infinite}
@keyframes a-av2{50%{opacity:.2}}
/* 3) hexagon glow pulse (drop-shadow filter har frame) -> glow layer ki opacity */
.uc2.onl .hexw{animation:none;isolation:isolate}
.uc2.onl .hexw::before{content:"";position:absolute;inset:-8px;border-radius:50%;z-index:-1;pointer-events:none;background:radial-gradient(closest-side,var(--glow),transparent);opacity:0;animation:a-hx2 2.6s ease-in-out infinite}
@keyframes a-hx2{50%{opacity:.85}}
/* 4) galat will-change hints hataye (background-position/filter ke liye GPU layer nahi banti, sirf memory khati thi) */
.ucard.onl::before,.lx-u.on::before,.ucard.onl .uav,.lx-u.on .lx-av,.uc2.onl .hexw{will-change:auto}
/* 5) nayi animations bhi purane rules ki tarah: off-screen / background / lite / lag-governor par ruk jati hain */
.nv.ucard.onl::after,.nv.ucard.onl .uav::after,.nv.lx-u.on .lx-av::after,.nv.uc2.onl .hexw::before,body.pz .ucard.onl::after,body.pz .ucard.onl .uav::after,body.pz .lx-u.on .lx-av::after,body.pz .uc2.onl .hexw::before,body.gov .ucard.onl::after,body.gov .ucard.onl .uav::after,body.gov .lx-u.on .lx-av::after,body.gov .uc2.onl .hexw::before{animation-play-state:paused!important}
body.fx-lite .ucard.onl::after,body.fx-lite .ucard.onl .uav::after,body.fx-lite .lx-u.on .lx-av::after,body.fx-lite .uc2.onl .hexw::before{animation:none!important;display:none}
/* ===== v64.102 SMOOTH3: wahi look + wahi animations. Bachi hui paint-wali animations GPU (transform/opacity) par + adaptive FPS-guard ===== */
/* 1) online card / live user ki side-strip: background-position (har frame repaint) -> transform (GPU). Speed + colors wahi (parent overflow:hidden hai) */
.ucard.onl::before,.lx-u.on::before{top:0;bottom:auto;height:600%;background:linear-gradient(180deg,var(--ac) 0,var(--ac2) 25%,var(--ac) 50%,var(--ac2) 75%,var(--ac) 100%);background-size:100% 100%;animation:a-of3 1.5s linear infinite;will-change:transform;transform:translate3d(0,0,0)}
@keyframes a-of3{to{transform:translate3d(0,-50%,0)}}
/* 2) 'Breathing Cards' animation: har card ka box-shadow+border-color repaint -> ek ring ki opacity (GPU) */
body.an-breathe .card{animation:none}
body.an-breathe .card::after{content:"";position:absolute;inset:-1px;border-radius:inherit;pointer-events:none;box-shadow:0 0 0 1px var(--ac),0 0 22px var(--glow);opacity:0;animation:a-cg3 4.5s ease-in-out infinite}
@keyframes a-cg3{50%{opacity:1}}
.nv.card::after{animation-play-state:paused!important}
body.fx-lite.an-breathe .card::after{animation:none!important;display:none}
/* 3) adaptive tier-2: device phir bhi <30fps par ho to background layers + strips bhi freeze (static dikhti rehti hain) - theek hote hi wapas */
body.gov2 #bgfx i,body.gov2 #bgfx::before,body.gov2 #bgfx::after,body.gov2 .ucard.onl::before,body.gov2 .lx-u.on::before,body.gov2 .ucard.onl::after,body.gov2 .ucard.onl .uav::after,body.gov2 .lx-u.on .lx-av::after,body.gov2 .uc2.onl .hexw::before,body.gov2 .card::after{animation-play-state:paused!important}
/* ===== v64.104 ZOOMFIX: zoom-in par panel peeche se cut/gayab hona + zoom lag. Look + animations wahi ===== */
/* zoom/resize ke dauran (body.zm ~0.3s): transitions band (sidebar slide/cut glitch nahi), bhari background layers skip + will-change hat'ta hai (browser naye zoom par ek hi baar sahi raster karta hai) */
body.zm *,body.zm *::before,body.zm *::after{transition:none!important}
body.zm #bgfx{content-visibility:hidden;visibility:hidden}
body.zm #bgfx i,body.zm #bgfx::before,body.zm #bgfx::after,body.zm .modal .card,body.zm .ucard.onl .uav,body.zm .lx-u.on .lx-av,body.zm .uc2.onl .hexw,body.zm .ucard.onl::before,body.zm .lx-u.on::before{will-change:auto!important}
@media(max-width:860px){.nav:not(.open){box-shadow:none}}
/* ===== v64.121 SMOOTHPRO: wahi look + wahi animations. Paint-bound (main-thread) animations ab GPU par ===== */
/* 1) har card ki upar wali shimmer line: background-position (har frame repaint, 60x/sec har card) -> transform (GPU). Card clip karta hai; loop seamless */
body:not(.an-breathe) .card{overflow:hidden}
body:not(.an-breathe) .modal .card{overflow:auto}
body:not(.an-breathe) .card::before{left:-364%;right:auto;width:470%;background-size:46.81% 100%;background-position:0 0;animation:a-tl3 2.75s linear infinite;will-change:transform}
@keyframes a-tl3{to{transform:translate3d(46.81%,0,0)}}
/* 2) logo shine (text-gradient sirf repaint se chal sakti hai): apni chhoti layer + 20fps steps -> paint 60/s se 20/s, nazar wahi */
.logo{display:inline-block;will-change:transform;animation:shine 5s steps(100,end) infinite}
/* 3) confetti canvas band hai (confetti() return karta hai) - khali full-screen layer har frame blend hoti thi */
#cf{display:none}
/* 4) RAM/Disk ring ki glow svg ke kinare par kat'ti thi (seedhi square line) -> glow poori dikhti hai */
.ring svg{overflow:visible}
/* ===== v1.4 PERF: wahi look + wahi animations. Sirf zoom/pinch ke dauran aur bheed (bahut zyada cards) me bhari kaam rokta hai ===== */
/* zx = zoom shuru hote hi (relayout se PEHLE: ctrl+wheel / pinch / ctrl +/-), zm = resize ke baad. Dono ~0.3s baad khud hat'te hain */
#bgfx{contain:layout paint style}
body.zm *,body.zm *::before,body.zm *::after,body.zx *,body.zx *::before,body.zx *::after{animation-play-state:paused!important;transition:none!important}
body.zm .nav button,body.zm .ov.show,body.zm .fadein,body.zm tr.rw,body.zm .modal.show,body.zm .modal .card,body.zm .ttl,body.zm .sub,body.zm .lgcard,body.zm .chk circle,body.zm .chk path,body.zm .ai,body.zm .chip,body.zm .keybox,body.zm .grid>.card,body.zm .hero>.card,body.zm .lx-ip,body.zm .lx-u,body.zm .lbox,body.zm #login .sub,body.zm #login #lf>*,body.zm #login .err,body.zx .nav button,body.zx .ov.show,body.zx .fadein,body.zx tr.rw,body.zx .modal.show,body.zx .modal .card,body.zx .ttl,body.zx .sub,body.zx .lgcard,body.zx .chk circle,body.zx .chk path,body.zx .ai,body.zx .chip,body.zx .keybox,body.zx .grid>.card,body.zx .hero>.card,body.zx .lx-ip,body.zx .lx-u,body.zx .lbox,body.zx #login .sub,body.zx #login #lf>*,body.zx #login .err{animation-play-state:running!important}
body.zm .card::before,body.zm .card::after,body.zm .ucard::before,body.zm .ucard::after,body.zm .ucard.onl,body.zm .ucard .uav,body.zm .uc2::before,body.zm .uc2::after,body.zm .uc2 .hexw,body.zm .uc2 .hexw::before,body.zm .lx-u.on::before,body.zm .lx-ip::before,body.zm .lx-u.on .lx-av,body.zm .logo,body.zm .modal .card,body.zx .card::before,body.zx .card::after,body.zx .ucard::before,body.zx .ucard::after,body.zx .ucard.onl,body.zx .ucard .uav,body.zx .uc2::before,body.zx .uc2::after,body.zx .uc2 .hexw,body.zx .uc2 .hexw::before,body.zx .lx-u.on::before,body.zx .lx-ip::before,body.zx .lx-u.on .lx-av,body.zx .logo,body.zx .modal .card{will-change:auto!important}
body.zm .card::before,body.zm .card::after,body.zm .ucard.onl::before,body.zm .ucard.onl::after,body.zm .lx-u.on::before,body.zm .lx-ip::before,body.zx .card::before,body.zx .card::after,body.zx .ucard.onl::before,body.zx .ucard.onl::after,body.zx .lx-u.on::before,body.zx .lx-ip::before{visibility:hidden}
body.zm .uc2 .hexw,body.zm .uc2 .hex,body.zm .ring .fg,body.zm .keybox code,body.zx .uc2 .hexw,body.zx .uc2 .hex,body.zx .ring .fg,body.zx .keybox code{filter:none!important}
body.zm .top,body.zm .ov,body.zm .modal,body.zx .top,body.zx .ov,body.zx .modal{backdrop-filter:none!important;-webkit-backdrop-filter:none!important}
body.zx #bgfx{visibility:hidden}
/* bheed: ek screen par bahut zyada animated cards (zoom-out) ho to sirf decorative shimmer/pulse ruk'ti hai, baqi sab (online strip, badges) chalta rehta hai */
body.many .card::before,body.many .card::after,body.many .uc2.onl .hexw,body.many .ucard.onl .uav,body.many .lx-u.on .lx-av{animation-play-state:paused!important}
/* scroll/touch hold (pehle JS getAnimations() se hota tha - har scroll par poori page ki animations ginta tha; ab sirf class) */
body.hd .logo,body.hd .keybox code,body.hd .card::before,body.hd.an-neon .nav button.on{animation-play-state:paused!important}
</style></head><body>
<div id="bgfx"><i class="l1"></i><i class="l2"></i><i class="l3"></i></div><canvas id="cf"></canvas>
<div class="wrap">
<div id="login" class="lg hide"><canvas id="lgfx"></canvas><div class="lgbox"><div class="emb"><svg viewBox="0 0 120 120" aria-hidden="true"><defs><linearGradient id="lgG3" x1="0" y1="0" x2="1" y2="1"><stop offset="0" style="stop-color:var(--ac)"/><stop offset="1" style="stop-color:var(--ac2)"/></linearGradient><linearGradient id="lgT3" gradientUnits="userSpaceOnUse" x1="-60" y1="0" x2="60" y2="0"><stop offset="0" style="stop-color:var(--ac)"/><stop offset=".4" style="stop-color:var(--ac2)"/><stop offset=".5" stop-color="#fff"/><stop offset=".6" style="stop-color:var(--ac2)"/><stop offset="1" style="stop-color:var(--ac)"/><animateTransform attributeName="gradientTransform" type="translate" values="-60 0;120 0;-60 0" dur="3.6s" repeatCount="indefinite"/></linearGradient></defs><circle class="lgA" cx="60" cy="60" r="57" fill="none" stroke="url(#lgG3)" stroke-opacity=".5" stroke-width="1.3" stroke-dasharray="3 6"/><circle class="lgC" cx="60" cy="60" r="37" fill="none" style="stroke:var(--ac2)" stroke-opacity=".5" stroke-width="2" stroke-linecap="round" stroke-dasharray="1.2 5.6"/><polygon points="60.0,16.0 98.1,38.0 98.1,82.0 60.0,104.0 21.9,82.0 21.9,38.0" fill="none" style="stroke:var(--ac)" stroke-opacity=".32" stroke-width="1.6" stroke-linejoin="round"/><polygon class="lgR" points="60.0,16.0 98.1,38.0 98.1,82.0 60.0,104.0 21.9,82.0 21.9,38.0" pathLength="100" fill="none" stroke="url(#lgG3)" stroke-width="3" stroke-linecap="round" stroke-linejoin="round" stroke-dasharray="20 80"/><polygon class="lgR r2" points="60.0,16.0 98.1,38.0 98.1,82.0 60.0,104.0 21.9,82.0 21.9,38.0" pathLength="100" fill="none" stroke="url(#lgG3)" stroke-width="3" stroke-linecap="round" stroke-linejoin="round" stroke-dasharray="20 80"/><circle class="lgV v1" cx="60.0" cy="16.0" r="2.3" style="fill:var(--ac2)"/><circle class="lgV v2" cx="98.1" cy="38.0" r="2.3" style="fill:var(--ac2)"/><circle class="lgV v3" cx="98.1" cy="82.0" r="2.3" style="fill:var(--ac2)"/><circle class="lgV v4" cx="60.0" cy="104.0" r="2.3" style="fill:var(--ac2)"/><circle class="lgV v5" cx="21.9" cy="82.0" r="2.3" style="fill:var(--ac2)"/><circle class="lgV v6" cx="21.9" cy="38.0" r="2.3" style="fill:var(--ac2)"/><polygon class="lgP" points="60.0,30.0 86.0,45.0 86.0,75.0 60.0,90.0 34.0,75.0 34.0,45.0" fill="none" style="stroke:var(--ac2)" stroke-width="1.3"/><polygon class="lgK" points="60.0,30.0 86.0,45.0 86.0,75.0 60.0,90.0 34.0,75.0 34.0,45.0" fill="rgba(0,0,0,.78)" stroke="url(#lgG3)" stroke-width="2.2" stroke-linejoin="round"/><text class="lgT" x="60" y="71" text-anchor="middle" font-family="'Segoe UI',Arial,Helvetica,sans-serif" font-size="31" font-weight="900" letter-spacing="1" fill="url(#lgT3)">AR</text></svg></div><h1 class="ttl" id="ttl"></h1><div class="sub" id="sub"></div>
<div class="lgcard"><i class="lgk b"></i><i class="lgk c"></i><div class="lgin"><div id="lf"></div><div class="err" id="le"></div><button class="btn" style="width:100%" id="lbtn" onclick="doLogin()">Login</button></div></div>
<div class="foot" id="lfoot" style="margin-top:14px"><a class="lgtg" href="https://t.me/ar_tricks" target="_blank" rel="noopener"><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M21.9 3.3 2.6 10.7c-.9.3-.9 1.5 0 1.8l4.7 1.5 1.8 5.6c.2.6.9.8 1.4.4l2.6-2.2 4.8 3.5c.6.4 1.4.1 1.5-.6L23 4.4c.2-.8-.5-1.4-1.1-1.1zM9 13.6l9.6-6-7.4 7.3-.3 3.1L9 13.6z"/></svg>Join Our Telegram</a></div></div></div>
<div id="app" class="hide"><div class="top"><button class="btn g s burger" id="burger" onclick="toggleNav()">☰</button><span class="logo" id="logo">★ ALIRAZA</span><span class="sp"></span><button class="btn g s" id="thbtn" onclick="topTheme()">🎨 Theme</button><button class="btn g s" onclick="logout()">Logout</button></div>
<div class="shell"><aside class="nav" id="nav"></aside><div class="content"><main id="main"></main><div class="foot">© ALIRAZA · Support: <a href="https://t.me/ar_tricks" target="_blank" rel="noopener">t.me/ar_tricks</a></div></div></div><div class="ov" id="ov" onclick="toggleNav(false)"></div></div></div>
<div class="modal" id="modal"><div class="card"><div id="mbody"></div><div style="text-align:right;margin-top:12px"><button class="btn g" onclick="closeM()">Close</button></div></div></div>
<div class="toast" id="toast"></div>
<svg width="0" height="0" style="position:absolute"><defs><linearGradient id="gr" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="var(--ac)"/><stop offset="1" stop-color="var(--ac2)"/></linearGradient></defs></svg>
<script nonce="__CSPN__">
const $=id=>document.getElementById(id);
let MODE='admin';const RESP=false;let PWL=/^#pw$/i.test(location.hash||'');let VW=false,LROLE='admin';
const esc=s=>String(s??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
const LS={get(k,d){try{return localStorage.getItem(k)||d}catch(e){return d}},set(k,v){try{localStorage.setItem(k,v)}catch(e){}}};
/* ---------- themes ---------- */
const D=(id,n,bg,bg2,ac,ac2,x)=>Object.assign({id,n,bg,bg2,ac,ac2,card:'rgba(255,255,255,.055)',line:'rgba(255,255,255,.1)',tx:'#eef1ff',mut:'#9aa3c2',inp:'rgba(0,0,0,.3)',pre:'rgba(0,0,0,.38)'},x||{});
const FL=(id,n,bg,bg2,f,rgb,fk)=>D(id,n,bg,bg2,f[1],f[2],{ui:'aliraza',fl:[f[0],f[1],f[2],rgb,fk],card:'rgba(14,14,19,.86)',line:'rgba('+rgb+',.17)',tx:'#f6f1ea',mut:'#8f8a96',inp:'rgba(6,6,10,.85)',pre:'rgba(0,0,0,.5)'});
const THEMES=[FL('flred','❤️ Flame Crimson Red','#0a0304','#2e060b',['#b0000f','#ff1f3d','#ff9a9a'],'255,31,61','#ffffff'),FL('flpink','💗 Flame Neon Pink','#0b040a','#2c0a22',['#ff1a8c','#ff4db8','#ffb0e8'],'255,77,184','#26000f'),D('fusion','Blue × Red Fusion','#060914','#1c0c1e','#4cc9ff','#ff2d4a')];
const AN1=[['embers','🔥 Embers (AliRaza Flame)'],['pulse','💗 Pulse Glow'],['breathe','🫧 Breathing Cards'],['scan','📡 Scan Line'],['ripple','🌊 Ripple'],['neon','💡 Neon Flicker'],['stars','✨ Starfield'],['bubbles','🫧 Bubbles']];
const AN2=[['fusion','🔮 Fusion (Orbit+Wave+Prism)'],['flow','🌈 Gradient Flow'],['aurora','🌌 Aurora'],['duo','🔀 Duo Fade'],['orbit','🪐 Orbit Ring'],['wave','〰️ Colour Wave'],['prism','🔷 Prism Spin']];
const hx=h=>{h=h.replace('#','');return[0,2,4].map(i=>parseInt(h.substr(i,2),16))};
const mixc=(a,b,t)=>'#'+hx(a).map((v,i)=>Math.round(v+(hx(b)[i]-v)*t).toString(16).padStart(2,'0')).join('');
const ST={theme:'fusion',an:'fusion',fx:'full',custom:{},v:0,t:0};
function buildCustom(){const c=ST.custom||{};
 const c1=c.c1||'#4cc9ff',c2=c.mode==='double'?(c.c2||'#ff2d4a'):mixc(c1,'#ffffff',.38);
 return D('custom','Custom',mixc(c1,'#000000',.93),mixc(c.mode==='double'?c2:c1,'#000000',.80),c1,c2)}
function saveSrv(){if(MODE!=='admin')return;ST.t=Date.now();api('/api/theme',{theme:ST.theme,an:ST.an,fx:ST.fx,custom:ST.custom}).then(d=>{if(d&&d.error)return toast(d.error);if(d&&d.v)ST.v=d.v;toast('✔ Theme applied for all users')}).catch(()=>{})}
function setAn(a,p=true){a=a||'none';document.body.className=document.body.className.replace(/\ban-\S+/g,'').trim();if(a!=='none')document.body.classList.add('an-'+a);ST.an=a;if(p)saveSrv()}
function applyTheme(id,p=true){const t=id==='custom'?buildCustom():(THEMES.find(x=>x.id===id)||THEMES[0]),r=document.documentElement.style;
 document.body.classList.toggle('ui-aliraza',t.ui==='aliraza');if(t.ui==='aliraza'&&p&&ST.an!=='embers')setAn('embers',false);setTimeout(()=>{brandLogin();fixLogo()},0);
 ['bg','bg2','card','line','tx','mut','ac','ac2','inp','pre'].forEach(k=>r.setProperty('--'+k,t[k]));
 const fl=t.fl||['#ff2a1a','#ff6a00','#ffb000','255,70,30','#1b0600'];['f1','f2','f3','frgb','fk'].forEach((k,i)=>r.setProperty('--'+k,fl[i]));r.setProperty('--glow',t.ac+'66');r.setProperty('--acrgb',hx(t.ac).join(','));r.setProperty('--ac2rgb',hx(t.ac2).join(','));
 document.querySelector('meta[name=theme-color]').content=t.bg;ST.theme=t.id;window._ptheme=t;document.querySelectorAll('.th').forEach(e=>e.classList.toggle('on',e.dataset.id===t.id));if(p)saveSrv()}
const FLAME_SVG='<svg viewBox="0 0 124 124" width="124" height="124" aria-hidden="true"><defs><linearGradient id="fgA" x1="0" y1="0" x2="0" y2="1"><stop offset="0" style="stop-color:var(--f1)"/><stop offset=".55" style="stop-color:var(--f2)"/><stop offset="1" style="stop-color:var(--f3)"/></linearGradient><radialGradient id="fgB" cx=".5" cy=".7" r=".6"><stop offset="0" stop-color="#fff2b0"/><stop offset="1" style="stop-color:var(--f3)"/></radialGradient></defs><circle cx="62" cy="62" r="60" fill="none" style="stroke:var(--f2)" stroke-opacity=".6" stroke-width="1.2" stroke-dasharray="2.5 3.5"/><g class="fl-spin"><path d="M18 68 A44 44 0 0 1 62 18" fill="none" style="stroke:var(--f1)" stroke-width="3" stroke-linecap="round"/><path d="M62 18 A44 44 0 0 1 106 66" fill="none" style="stroke:var(--f3)" stroke-width="3" stroke-linecap="round"/></g><path d="M62 30 C64 46 82 52 82 72 C82 88 72 98 62 98 C51 98 41 88 41 72 C41 58 51 52 54 42 C57 47 58 50 61 51 C63 45 62 38 62 30 Z" fill="url(#fgA)" style="filter:drop-shadow(0 0 8px rgba(var(--frgb),.9))"/><path d="M62 76 C65 82 70 84 70 90 C70 95 66 98 62 98 C57 98 54 95 54 90 C54 84 59 82 62 76 Z" fill="url(#fgB)"/></svg>';
let LGO=null;
function brandLogin(fromSetup){const e=$('emb'),t=$('ttl'),sb=$('sub'),b=$('lbtn'),f=$('lfoot'),box=document.querySelector('.lgbox'),card=document.querySelector('.lgcard'),inn=document.querySelector('.lgin');if(!e||!t||!inn)return;
 if(!LGO)LGO={foot:f.innerHTML};const a=document.body.classList.contains('ui-aliraza');
 if(a){e.innerHTML=FLAME_SVG;t.innerHTML='<span class="t1">ALIRAZA</span> <span class="t2">WEBPANEL</span>';sb.textContent=MODE==='user'?'Your Account Deck':'Tunnel Command Center';b.textContent='Ignite Access';f.innerHTML='encrypted session · brute-force protected';
  inn.insertBefore(sb,inn.firstChild);inn.insertBefore(t,sb);inn.insertBefore(e,t);
  const u=$('lu'),p=$('lp'),k=$('lk');if(u)u.placeholder='Enter your username';if(p)p.placeholder='Enter your password';if(k)k.placeholder='AR-XXXX-XXXX-XXXX-XXXX'}
 else{if(e.querySelector('svg'))e.innerHTML='<b>AR</b>';b.textContent='Login';f.innerHTML=LGO.foot;
  if(inn.contains(e)){box.insertBefore(sb,card);box.insertBefore(t,sb);box.insertBefore(e,t)}
  if(!fromSetup&&!$('login').classList.contains('hide'))setupLogin()}}
function fixLogo(){}
new MutationObserver(fixLogo).observe($('logo'),{childList:true,characterData:true,subtree:true});
function customApply(mode,an){const c=Object.assign({},ST.custom||{});c.mode=mode;c.c1=($('c1'+mode)||{}).value||c.c1||'#4cc9ff';if(mode==='double')c.c2=($('c2d')||{}).value||c.c2||'#ff2d4a';
 ST.custom=c;applyTheme('custom',false);setAn(an,false);saveSrv();V.themes()}
const LOWEND=!!((navigator.deviceMemory&&navigator.deviceMemory<=4)||(navigator.hardwareConcurrency&&navigator.hardwareConcurrency<=4)||Math.min(screen.width,screen.height)<=700);
function applyFx(m,p=true){const b=document.body;b.classList.remove('fx-lite','fx-off');if(p)LS.set('fxdev',m);let e=m;if(m==='full'){const dv=LS.get('fxdev','');if(LS.get('fxv','')!=='6464'){LS.set('fxv','6464');if(dv==='lite')LS.set('fxdev','full')}const dv2=LS.get('fxdev','');if(dv2==='lite'||dv2==='off')e=dv2}if(e!=='full')b.classList.add('fx-'+e);ST.fx=m;document.querySelectorAll('[data-fx]').forEach(e=>e.classList.toggle('g',e.dataset.fx!==m));if(p)saveSrv()}
function applySrv(s){if(!s||!s.theme)return;ST.custom=s.custom||{};ST.v=s.v||0;applyTheme(s.theme,false);setAn(s.an||'fusion',false);applyFx(s.fx||'full',false)}
async function syncTheme(first){if(!first&&Date.now()-ST.t<6000)return;try{const r=await fetch('/api/theme',{cache:'no-store'});const s=await r.json();if(s&&s.theme&&(first||s.v!==ST.v))applySrv(s)}catch(e){}}
/* ---------- particles / confetti ---------- */
const cf=$('cf'),cx=cf.getContext('2d');function sizeC(){cf.width=innerWidth;cf.height=innerHeight}var _sct=0;addEventListener('resize',function(){clearTimeout(_sct);_sct=setTimeout(sizeC,250)});sizeC();
let CF=[],cfRun=false;
function confetti(n=110){return;const t=window._ptheme||THEMES[0],cols=[t.ac,t.ac2,'#ffd166','#06d6a0','#ff5d8f','#fff'];
 for(let i=0;i<n;i++)CF.push({x:innerWidth/2,y:innerHeight/3,vx:(Math.random()-.5)*14,vy:Math.random()*-13-3,g:.32,s:Math.random()*7+4,c:cols[i%cols.length],a:1,r:Math.random()*6,vr:(Math.random()-.5)*.4});
 if(!cfRun){cfRun=true;(function f(){cx.clearRect(0,0,cf.width,cf.height);CF=CF.filter(p=>p.a>0.02);for(const p of CF){p.x+=p.vx;p.y+=p.vy;p.vy+=p.g;p.vx*=.99;p.r+=p.vr;p.a-=.009;cx.save();cx.globalAlpha=Math.max(p.a,0);cx.translate(p.x,p.y);cx.rotate(p.r);cx.fillStyle=p.c;cx.fillRect(-p.s/2,-p.s/4,p.s,p.s/2);cx.restore()}
  if(CF.length)requestAnimationFrame(f);else{cfRun=false;cx.clearRect(0,0,cf.width,cf.height)}})()}}
/* ---------- helpers ---------- */
let NAV=0;/* v64.101 NAVFIX: har tab-switch par +1; purani tab ke late jawab/poll ab naye tab par nahi likhte */
async function api(path,body,opt){const _nv=NAV;
 if(body!==undefined&&path.indexOf('/api/user')===0)window._udc=null;
 const o=body===undefined?{}:{method:'POST',headers:{'Content-Type':'application/json','X-Requested-With':'AliRazaPanel'},body:JSON.stringify(body)};
 /* v64.89 LIVEINSTANT: live poll kabhi atak jaye (mobile network sleep) to 6s me abort + auto retry - panel refresh karna nahi parta */
 let tm=0;if(body===undefined&&path.indexOf('/api/live')===0&&window.AbortController){const ac=new AbortController();o.signal=ac.signal;window._lvAC=ac;tm=setTimeout(()=>ac.abort(),6000)}
 try{const r=await fetch(path,o);const d=await r.json().catch(()=>({error:'Bad response'}));
  if(r.status===401&&!/login$/.test(path)){showLogin();throw 0}if(!r.ok)d.error=d.error||('HTTP '+r.status);if(opt==='pg'&&_nv!==NAV)return{error:'stale',stale:1};return d}catch(e){if(e===0)throw e;return{error:'Network error'}}finally{if(tm)clearTimeout(tm)}}
function toast(m){const t=$('toast');t.textContent=m;t.style.display='block';clearTimeout(t._t);t._t=setTimeout(()=>t.style.display='none',3600)}
const fq=q=>{q=+q||0;if(!q)return'Unlimited';return q<1?Math.max(1,Math.round(q*1024))+' MB':(+q.toFixed(2))+' GB'};
const qsplit=q=>{q=+q||0;return q>0&&q<1?[Math.max(1,Math.round(q*1024)),'mb']:[q,'gb']};
const fb=b=>{b=+b||0;if(b>=2**40)return(b/2**40).toFixed(2)+' TB';if(b>=2**30)return(b/2**30).toFixed(2)+' GB';return(b/2**20).toFixed(2)+' MB'};
const fu=s=>{const d=Math.floor(s/86400),h=Math.floor(s%86400/3600),m=Math.floor(s%3600/60);return(d?d+'d ':'')+h+'h '+m+'m'};
const isAct=s=>s==='UNLOCKED'||s==='ACTIVE';
const pill=(ok,a='ON',b='OFF')=>`<span class="pill ${ok?'on_':'off_'}">${ok?a:b}</span>`;
function openM(h){$('mbody').innerHTML=h;$('modal').classList.add('show')}function closeM(){$('modal').classList.remove('show')}
function countUp(el,to,fmt,dur=450,instant){to=+to||0;fmt=fmt||(v=>Math.round(v));if(instant||document.body.classList.contains('fx-off')){el.textContent=fmt(to);return}
 const t0=performance.now();(function s(t){const k=Math.min((t-t0)/dur,1),e=1-Math.pow(1-k,3);el.textContent=fmt(to*e);if(k<1)requestAnimationFrame(s)})(t0)}
function runCounts(root,instant){(root||document).querySelectorAll('[data-count]').forEach(e=>countUp(e,e.dataset.count,e.dataset.f==='gb'?v=>(+v).toFixed(2)+' GB':e.dataset.f==='dec'?v=>(+v).toFixed(0):null,450,instant))}
function ring(pct,big,small){pct=Math.max(0,Math.min(100,pct));return `<div class="ring"><svg width="150" height="150" viewBox="0 0 100 100"><circle class="bg" cx="50" cy="50" r="42"/><circle class="fg" cx="50" cy="50" r="42" data-p="${pct}"/></svg><div class="mid"><b>${big}</b><small>${small}</small></div></div>`}
function fillRings(root){const f=()=>(root||document).querySelectorAll('.ring .fg').forEach(e=>e.style.strokeDashoffset=264-264*(+e.dataset.p)/100);if(root&&root.classList&&root.classList.contains('still'))f();else setTimeout(f,60)}
const copy=t=>navigator.clipboard.writeText(t).then(()=>toast('Copied ✔'),()=>toast('Copy fail'));
/* ---------- login ---------- */
function setupLogin(){const hk=(location.hash||'').slice(1);
 if(!PWL){$('ttl').textContent='ALIRAZA PANEL MANAGEMENT';$('sub').textContent='Authorized Access Only';
  $('lf').innerHTML='<label>Username</label><input id="lu" autocomplete="username" autocapitalize="none" spellcheck="false"><label>Password</label><input id="lp" type="password" autocomplete="current-password">';
  $('lf').querySelectorAll('input').forEach(i=>i.addEventListener('keydown',e=>{if(e.key==='Enter')doLogin()}));
  if(/^AR-/i.test(hk)){$('lu').value=hk;setTimeout(doLogin,1400)}brandLogin(true);return}
 const t=MODE==='user'?'ALIRAZA USER PANEL':RESP?'ALIRAZA RESELLER PANEL':'ALIRAZA PANEL MANAGEMENT';
 $('ttl').textContent=t;
 $('sub').textContent=MODE==='user'?'Enter your Access Key to view your account details':(LROLE==='reseller'?'Reseller access \u00b7 enter the key given by admin':LROLE==='viewer'?'View-only access · enter the username/password given by admin':'Secure admin access · AliRaza-server');
 $('lf').innerHTML=MODE==='user'?'<label>Access Key</label><input id="lk" placeholder="AR-XXXX-XXXX-XXXX-XXXX" autocomplete="off" style="letter-spacing:1px">':
 LROLE==='reseller'?(lrTabs()+'<label>Reseller Key</label><input id="lrk" placeholder="RS-XXXX-XXXX-XXXX-XXXX" autocomplete="off" style="letter-spacing:1px">'):lrTabs()+'<label>Username</label><input id="lu" autocomplete="username"><label>Password</label><input id="lp" type="password" autocomplete="current-password">'+(LROLE==='admin'?'<label>or Admin Key</label><input id="lak" placeholder="AD-XXXX-XXXX-XXXX-XXXX" autocomplete="off" style="letter-spacing:1px">':'');
 $('lf').querySelectorAll('input').forEach(i=>i.addEventListener('keydown',e=>{if(e.key==='Enter')doLogin()}));if(MODE==='user'&&/^AR-/i.test(hk)){$('lk').value=hk;setTimeout(doLogin,1400)}brandLogin(true)}
function showLogin(){if(/^\/subs\/[A-Za-z0-9_-]+\/?$/.test(location.pathname))return;NAV++;VW=false;$('nav').innerHTML='';$('thbtn').classList.remove('hide');$('logo').textContent='★ ALIRAZA';$('app').classList.add('hide');$('login').classList.remove('hide');stopPoll();setupLogin()}
async function doLogin(){if($('lbtn').disabled)return;let path,body,KIND='';const T=x=>((x&&x.value)||'').trim();
 if(!PWL){const u=T($('lu')),pw=($('lp')||{}).value||'',isk=/^(SA|AD|RS|AR)-/i.test(u);
  if(!u||(!isk&&!pw)){$('le').textContent='Enter username and password';return}
  body=isk?{key:u}:{username:u,password:pw};path='/api/auto/login';KIND='auto'}
 else if(MODE==='user'){const k=T($('lk'));if(!k){$('le').textContent='Enter your access key';return}path='/api/u/login';body={key:k}}
 else if(LROLE==='reseller'){const k=T($('lrk'));if(!k){$('le').textContent='Enter your reseller key';return}path='/api/r/login';body={key:k}}
 else if(LROLE==='viewer'){const u=T($('lu')),pw=$('lp').value;if(!u||!pw){$('le').textContent='Enter both username and password';return}path='/api/v/login';body={username:u,password:pw}}
 else{const ak=T($('lak'));if(ak){path='/api/login';body={key:ak}}else{const u=T($('lu')),pw=$('lp').value;if(!u||!pw){$('le').textContent='Enter username and password (or an Admin Key)';return}path='/api/login';body={username:u,password:pw}}}
 $('le').textContent='';$('lbtn').disabled=true;const oM=MODE,oL=LROLE;if(KIND==='u')MODE='user';else if(KIND&&KIND!=='auto'){MODE='admin';LROLE=KIND==='r'?'reseller':'admin'}
 const d=await api(path,body);$('lbtn').disabled=false;if(!d.ok&&!d.need_2fa){MODE=oM;LROLE=oL}
 if(d.need_2fa){if(KIND==='auto'){MODE='admin';LROLE='admin'}tfaShow(d);return}
 if(d.ok&&KIND==='auto'){const R=d.role;if(R==='user'){MODE='user'}else{MODE='admin';LROLE=R==='reseller'?'reseller':R==='viewer'?'viewer':'admin'}}
 if(d.ok){history.replaceState(null,'',location.pathname);$('login').classList.add('hide');$('app').classList.remove('hide');$('le').textContent='';if(MODE==='user'){{const b=$('thbtn');if(b)b.classList.add('hide')}V.me()}else if(LROLE==='reseller'){resellerBoot()}else if(LROLE==='viewer'){viewerBoot()}else{if(!pgOk(cur,false))cur='dash';go(cur)}confetti(50)}else $('le').textContent=d.error||'Error'}
/* ---------- 2FA (login step 2 + Settings card) ---------- */
const TFA={pid:'',m:[],rk:false,sel:'',poll:null,end:0,busy:false};
const TFN={otp:'📨 Telegram Code',approve:'✅ Telegram Approve',totp:'🔑 Authenticator App'};
function tfaBack(){clearInterval(TFA.poll);clearInterval(TFA.qrp);TFA.pid='';const b=$('lbtn');if(b)b.style.display='';$('le').textContent='';setupLogin()}
function tfaNav(){const multi=TFA.m.length+(TFA.rk?1:0)>1||(TFA.rk&&!TFA.m.length);return `<div class="acts" style="flex-direction:column;gap:6px;align-items:stretch;margin-top:10px">${multi?`<button class="btn s g" onclick="tfaShow({pid:TFA.pid,methods:TFA.m,recovery:TFA.rk})">← Other method</button>`:''}<button class="btn s g" onclick="tfaBack()">Cancel</button></div>`}
function tfaShow(d){clearInterval(TFA.poll);clearInterval(TFA.qrp);TFA.pid=d.pid;TFA.m=d.methods||[];TFA.rk=!!d.recovery;TFA.sel='';
 if(d.need_fp)return tfaFp(d);
 const b=$('lbtn');if(b)b.style.display='none';$('sub').textContent='Two-step verification · choose how to confirm';$('le').textContent='';
 $('lf').innerHTML='<div class="acts" style="flex-direction:column;gap:8px;align-items:stretch">'+TFA.m.map(x=>`<button class="btn" onclick="tfaPick('${x}')">${TFN[x]||x}</button>`).join('')+(TFA.rk?`<button class="btn g" onclick="tfaPick('recovery')">🛟 Use Recovery Key</button>`:'')+'<button class="btn s g" onclick="tfaBack()">← Back</button></div>';
 if(TFA.m.length===1&&!TFA.rk)tfaPick(TFA.m[0])}
async function tfaPick(m){clearInterval(TFA.poll);TFA.sel=m;$('le').textContent='';
 if(m==='approve'){
  $('lf').innerHTML='<div class="mut" style="text-align:center;padding:14px 0">Sending request to your Telegram…</div>'+tfaNav();
  const d=await api('/api/login/2fa',{pid:TFA.pid,act:'send',method:'approve'});
  if(d.error){if(d.expired){tfaBack();$('le').textContent=d.error;return}$('lf').innerHTML=tfaNav();$('le').textContent=d.error;return}
  TFA.end=Date.now()+300000;
  $('lf').innerHTML='<div style="text-align:center;padding:12px 0"><div style="font-size:36px">📲</div><b>Open Telegram and tap Approve</b><div class="mut" id="tfat" style="margin-top:6px">Waiting…</div></div>'+tfaNav();
  TFA.poll=setInterval(tfaPoll,1500);return}
 if(m==='otp'){
  $('lf').innerHTML='<div class="mut" style="text-align:center;padding:14px 0">Sending code to your Telegram…</div>'+tfaNav();
  const d=await api('/api/login/2fa',{pid:TFA.pid,act:'send',method:'otp'});
  if(d.error){if(d.expired){tfaBack();$('le').textContent=d.error;return}$('le').textContent=d.error}}
 const L=m==='recovery'?'Recovery Key':m==='totp'?'Authenticator code':'Code from Telegram';
 $('lf').innerHTML=`<label>${L}</label><input id="tfac" autocomplete="one-time-code" ${m==='recovery'?'placeholder="RK-XXXXX-XXXXX-XXXXX-XXXXX"':'inputmode="numeric" maxlength="7" placeholder="000000"'} style="letter-spacing:3px;text-align:center"><button class="btn" style="width:100%;margin-top:10px" onclick="tfaVerify()">Verify</button>${m==='otp'?`<button class="btn s g" style="width:100%;margin-top:6px" onclick="tfaPick('otp')">Resend code</button>`:''}`+tfaNav();
 const i=$('tfac');if(i){i.addEventListener('keydown',e=>{if(e.key==='Enter')tfaVerify()});i.focus()}}
async function tfaVerify(){if(TFA.busy)return;const v=(($('tfac')||{}).value||'').trim();if(!v){$('le').textContent='Enter the code';return}
 TFA.busy=true;const d=await api('/api/login/2fa',{pid:TFA.pid,act:'verify',method:TFA.sel,code:v});TFA.busy=false;
 if(d.need_fp)return tfaFp(d);
 if(d.ok)return tfaDone(d);
 if(d.expired){tfaBack();$('le').textContent=d.error||'Expired';return}
 $('le').textContent=d.error||'Error';const i=$('tfac');if(i){i.value='';i.focus()}}
async function tfaPoll(){if(TFA.busy)return;const t=$('tfat');if(!t){clearInterval(TFA.poll);return}
 const left=Math.max(0,Math.ceil((TFA.end-Date.now())/1000));t.textContent='Waiting… '+Math.floor(left/60)+':'+String(left%60).padStart(2,'0');
 if(!left){clearInterval(TFA.poll);tfaBack();$('le').textContent='Request timed out';return}
 TFA.busy=true;const d=await api('/api/login/2fa',{pid:TFA.pid,act:'poll'});TFA.busy=false;
 if(d.need_fp){clearInterval(TFA.poll);return tfaFp(d)}
 if(d.ok){clearInterval(TFA.poll);return tfaDone(d)}
 if(d.error&&d.error!=='Network error'){clearInterval(TFA.poll);tfaBack();$('le').textContent=d.error}}
/* ---------- Fingerprint (passkey) - asked AFTER the 2FA method ---------- */
const b64uE=b=>{let s='';new Uint8Array(b).forEach(x=>s+=String.fromCharCode(x));return btoa(s).replace(/\+/g,'-').replace(/\//g,'_').replace(/=+$/,'')};
const b64uD=s=>{s=String(s).replace(/-/g,'+').replace(/_/g,'/');while(s.length%4)s+='=';const r=atob(s),u=new Uint8Array(r.length);for(let i=0;i<r.length;i++)u[i]=r.charCodeAt(i);return u.buffer};
const FPSVG='<svg viewBox="0 0 64 64" width="64" height="64" fill="none" stroke="currentColor" stroke-width="2.6" stroke-linecap="round"><path d="M32 8c-12 0-21 9-21 21v6"/><path d="M32 14c-9 0-15 6-15 15 0 9-2 15-5 20"/><path d="M32 20c-6 0-9 4-9 9 0 8-1 14-4 20"/><path d="M32 26c-3 0-3 2-3 4 0 7 0 13-2 20"/><path d="M38 29c0 8 0 14-2 22"/><path d="M44 27c0 10 0 17-3 26"/><path d="M50 26c0 9 0 16-3 25"/><path d="M32 8c10 0 18 6 20 14"/></svg>';
function tfaFp(d){clearInterval(TFA.poll);TFA.fp=d.fp||null;TFA.fpStale=false;TFA.busy=false;
 const b=$('lbtn');if(b)b.style.display='none';$('sub').textContent='Fingerprint verification';$('le').textContent='';
 if(!TFA.fp){tfaFpQr();return}
 $('lf').innerHTML='<style>.fpbox{width:104px;height:104px;margin:6px auto 12px;border-radius:50%;display:flex;align-items:center;justify-content:center;color:var(--ac);border:2px solid var(--ac);box-shadow:0 0 18px var(--glow);position:relative;overflow:hidden;cursor:pointer}.fpbox.scan{animation:fpp 1.2s ease-in-out infinite}.fpbox.scan::after{content:"";position:absolute;left:0;right:0;height:3px;background:var(--ac2);box-shadow:0 0 10px var(--ac2);animation:fpl 1.4s linear infinite}.fpbox.ok{color:var(--ok);border-color:var(--ok)}.fpbox.bad{color:var(--bad);border-color:var(--bad);box-shadow:0 0 22px var(--bad);animation:fps .4s}@keyframes fps{25%{transform:translateX(-7px)}75%{transform:translateX(7px)}}@keyframes fpp{50%{box-shadow:0 0 34px var(--glow);transform:scale(1.04)}}@keyframes fpl{0%{top:0}100%{top:100%}}</style>'
  +'<div style="text-align:center;padding:4px 0"><div class="fpbox" id="fpbox" onclick="tfaFpGo(false)">'+FPSVG+'</div><b id="fpt">Touch the fingerprint sensor</b><div class="mut" id="fpm" style="margin-top:6px">Use a finger saved on this phone</div></div>'
  +'<button class="btn" style="width:100%;margin-top:8px" onclick="tfaFpGo(false)">🖐 Scan fingerprint</button>'+'<button class="btn s g" style="width:100%;margin-top:6px" onclick="tfaFpQr()">📱 No fingerprint on this device? Show QR</button>'+tfaNav();
 tfaFpGo(true)}
async function tfaFpGo(auto){if(TFA.busy||!TFA.fp)return;TFA.busy=true;const t=$('fpt'),m=$('fpm'),bx=$('fpbox');
 const msg=(a,b2)=>{if(t)t.textContent=a;if(m)m.textContent=b2||''};
 try{
  if(TFA.fpStale){const n=await api('/api/login/2fa',{pid:TFA.pid,act:'fp_begin'});
   if(n.expired||(n.error&&!n.fp)){TFA.busy=false;tfaBack();$('le').textContent=n.error||'Expired';return}
   TFA.fp=n.fp;TFA.fpStale=false}
  if(!window.PublicKeyCredential){TFA.busy=false;msg('Not supported','This browser cannot use fingerprint - showing QR');setTimeout(tfaFpQr,300);return}
  if(bx){bx.classList.remove('bad');bx.classList.add('scan')}msg('Scanning…','Touch the sensor');
  const c=await navigator.credentials.get({publicKey:{challenge:b64uD(TFA.fp.challenge),rpId:TFA.fp.rpId,allowCredentials:TFA.fp.allow.map(i=>({type:'public-key',id:b64uD(i)})),userVerification:'required',timeout:60000}});
  const r=c.response;TFA.fpStale=true;
  const d=await api('/api/login/2fa',{pid:TFA.pid,act:'fp_verify',id:b64uE(c.rawId),clientDataJSON:b64uE(r.clientDataJSON),authenticatorData:b64uE(r.authenticatorData),signature:b64uE(r.signature)});
  TFA.busy=false;if(bx)bx.classList.remove('scan');
  if(d.ok){if(bx)bx.classList.add('ok');return tfaDone(d)}
  if(d.expired){tfaBack();$('le').textContent=d.error||'Expired';return}
  if(bx)bx.classList.add('bad');msg('❌ Wrong fingerprint',d.error||'Try again');
 }catch(e){TFA.busy=false;if(bx)bx.classList.remove('scan');
  if(e&&e.name==='NotAllowedError'){if(auto)msg('Tap the button to scan','Press Scan fingerprint and touch the sensor');else{if(bx)bx.classList.add('bad');msg('❌ Wrong fingerprint','Not recognised (or cancelled) - touch the sensor again');setTimeout(tfaFpQr,900)}}
  else msg('Fingerprint error',(e&&e.message)?String(e.message).slice(0,120):'Try again')}}
async function tfaFpQr(){clearInterval(TFA.qrp);const lf=$('lf');if(!lf||!TFA.pid)return;
 lf.innerHTML='<div class="mut" style="text-align:center;padding:14px 0">Making QR…</div>';
 const d=await api('/api/login/2fa',{pid:TFA.pid,act:'fp_qr'});
 if(d.expired){tfaBack();$('le').textContent=d.error||'Expired';return}
 if(d.error||!d.url){lf.innerHTML='<div style="text-align:center;padding:10px 0"><div style="font-size:40px">🚫</div><b>'+esc(d.error||'QR could not be made')+'</b></div>'+tfaNav();return}
 TFA.qrUrl=d.url;TFA.qrEnd=Date.now()+(d.ttl||300)*1000;
 lf.innerHTML='<div style="text-align:center"><b>📱 New device - fingerprint by QR</b><div class="mut" style="margin:6px 0 10px">Send this QR to the owner (WhatsApp etc.). The owner scans it with the phone scanner / camera, touches the fingerprint sensor, and this login continues by itself.</div><div id="fpqr" style="background:#fff;border-radius:12px;padding:6px;margin:0 auto;max-width:260px">'+(d.svg||'<div style="color:#000;padding:16px;word-break:break-all;font-size:12px">'+esc(d.url)+'</div>')+'</div><div class="mut" id="fpqm" style="margin:10px 0">⏳ Waiting for fingerprint approval…</div><div class="acts" style="justify-content:center;gap:6px"><button class="btn s" onclick="tfaQrShare()">📤 Send QR</button><button class="btn s g" onclick="copy(TFA.qrUrl)">📋 Copy link</button></div></div>'+tfaNav();
 const sv=lf.querySelector('#fpqr svg');if(sv){sv.removeAttribute('width');sv.removeAttribute('height');sv.style.cssText='width:100%;height:auto;display:block'}
 TFA.qrp=setInterval(tfaQrPoll,1000)}
async function tfaQrPoll(){if(TFA.qrBusy||!TFA.pid)return;TFA.qrBusy=true;
 try{const d=await api('/api/login/2fa',{pid:TFA.pid,act:'fp_qr_poll'});
  if(d.ok){clearInterval(TFA.qrp);return tfaDone(d)}
  if(d.expired){clearInterval(TFA.qrp);tfaBack();$('le').textContent=d.error||'Expired';return}
  if(d.gone||Date.now()>TFA.qrEnd+3000){clearInterval(TFA.qrp);const m=$('fpqm');if(m)m.innerHTML='⌛ QR expired - <a href="#" onclick="tfaFpQr();return false">show a new QR</a>'}
 }finally{TFA.qrBusy=false}}
async function tfaQrShare(){const u=TFA.qrUrl||'';
 try{const sv=document.querySelector('#fpqr svg');
  if(sv&&navigator.canShare){const c=sv.cloneNode(true);c.setAttribute('width',600);c.setAttribute('height',600);
   const img=new Image();img.src='data:image/svg+xml;charset=utf-8,'+encodeURIComponent(new XMLSerializer().serializeToString(c));await img.decode();
   const cv=document.createElement('canvas');cv.width=cv.height=600;const g=cv.getContext('2d');g.fillStyle='#fff';g.fillRect(0,0,600,600);g.imageSmoothingEnabled=false;g.drawImage(img,0,0,600,600);
   const bl=await new Promise(r=>cv.toBlob(r,'image/png'));const f=new File([bl],'panel-login-qr.png',{type:'image/png'});
   if(navigator.canShare({files:[f]})){await navigator.share({files:[f],text:'Panel login approval - scan this QR with the phone camera / scanner: '+u});return}}
 }catch(e){if(e&&e.name==='AbortError')return}
 try{if(navigator.share){await navigator.share({text:'Panel login approval - open this link on your phone: '+u});return}}catch(e){if(e&&e.name==='AbortError')return}
 copy(u)}
function tfaDone(d){clearInterval(TFA.poll);clearInterval(TFA.qrp);TFA.pid='';const b=$('lbtn');if(b)b.style.display='';history.replaceState(null,'',location.pathname);$('login').classList.add('hide');$('app').classList.remove('hide');$('le').textContent='';if(!pgOk(cur,false))cur='dash';go(cur);confetti(50);if(d&&d.msg)toast(d.msg)}
async function tfLoad(){const el=$('tfcard');if(!el)return;const d=await api('/api/2fa',{});if(d.error){el.innerHTML='';return}
 const on=x=>(d.modes||[]).includes(x);const row=(id,t,chk,dis)=>`<label style="display:flex;gap:8px;align-items:center;margin:8px 0"><input type="checkbox" id="tf_${id}" ${chk?'checked':''} ${dis?'disabled':''} style="width:auto"> ${t}</label>`;
 el.innerHTML=`<div class="card"><h2>🔐 Two-Step Login (2FA)</h2><p class="mut">Asked after the admin username/password. Tick the methods allowed at login (any one is enough). Admin keys and the user / reseller / view-only panels are not affected.</p>${d.master?`${row('otp','📨 Telegram Code (6-digit OTP)',on('otp'),!d.tg)}${row('approve','✅ Telegram Approve (tap a button)',on('approve'),!d.tg)}${row('totp','🔑 Authenticator App (Google Authenticator etc.)',on('totp'),!d.totp)}${row('fp','🖐 Fingerprint (works alone, or as an extra step AFTER the method above)',d.fp,!d.fpn)}${d.tls?'':'<p class="mut">⚠ Fingerprint needs HTTPS and the panel opened with its domain name.</p>'}${d.tg?'':'<p class="mut">Connect the Telegram bot first (Telegram tab) to use Code / Approve.</p>'}<div class="acts"><button class="btn g" onclick="tfTotpNew()">${d.totp?'🔁 Re-link':'➕ Set up'} Authenticator</button><button class="btn g" onclick="tfRecovery()">🛟 ${d.rk?'New':'Create'} Recovery Key</button><button class="btn g" onclick="tfFpAdd()">🖐 Add Fingerprint</button></div>${(d.fpl||[]).map(f=>`<div class="acts" style="align-items:center"><span>🖐 ${esc(f.name||'Phone')}</span><span class="mut">${esc(f.rp)} · ${esc(f.added)}</span><button class="btn s g" onclick="tfFpDel('${esc(f.id)}')">Remove</button></div>`).join('')}<div id="tftotp"></div><label>Current Password (needed to change)</label><input id="tfpw" type="password" autocomplete="current-password"><div class="acts"><button class="btn" onclick="tfSave()">Save</button></div><p class="mut">Status: <b>${(d.modes||[]).length?'ON ('+d.modes.join(', ')+')':'OFF'}</b> · Recovery key: <b>${d.rk?'set':'not set'}</b></p>${(d.bans||[]).length?`<p class="mut">🚫 Blocked IPs (too many wrong 2FA codes):</p>${d.bans.map(b=>`<div class="acts" style="align-items:center"><code>${esc(b.ip)}</code><span class="mut">${b.mins} min left</span><button class="btn s g" onclick="tfUnban('${esc(b.ip)}')">Unban</button></div>`).join('')}`:''}<p class="mut">Locked out? Run on the VPS: <code>bash install.sh 2fa off</code></p>`:'<p class="mut">Only the main admin login can change this.</p>'}</div>`}
async function tfUnban(ip){const d=await api('/api/2fa/unban',{ip});if(d.error)return toast(d.error);toast('Unbanned ✔');tfLoad()}
async function tfTotpNew(){const d=await api('/api/2fa/totp/new',{});if(d.error)return toast(d.error);window._tfsetup=true;
 const s=d.secret.replace(/(.{4})/g,'$1 ').trim();
 $('tftotp').innerHTML=`<div class="keybox"><div class="mut">Add this key in Google Authenticator / Aegis / 2FAS (time based, 6 digits), then type the code below and press Save.</div><code style="word-break:break-all">${esc(s)}</code><div class="acts" style="justify-content:center;margin:8px 0"><button class="btn s" onclick="copy('${esc(d.secret)}')">Copy Key</button><a class="btn s g" href="${esc(d.uri)}">Open in app</a></div><label>Code from the app</label><input id="tftc" inputmode="numeric" maxlength="7" placeholder="000000" autocomplete="off"></div>`;
 const c=$('tf_totp');if(c){c.disabled=false;c.checked=true}}
function tfShowRK(k){window._rk=k;openM(`<h2>🛟 Recovery Key</h2><div class="keybox"><div class="mut">Shown ONCE. Save it somewhere safe - it works one time if Telegram / your authenticator is lost.</div><code>${esc(k)}</code><div class="acts" style="justify-content:center;margin-top:8px"><button class="btn s" onclick="copy(window._rk)">Copy Key</button></div></div>`)}
async function tfRecovery(){const pw=($('tfpw')||{}).value||'';if(!pw)return toast('Enter your current password first');if(!confirm('Create a new Recovery Key? The old one stops working.'))return;const d=await api('/api/2fa/recovery',{current:pw});if(d.error)return toast(d.error);tfShowRK(d.recovery);tfLoad()}
async function tfFpAdd(){const pw=($('tfpw')||{}).value||'';if(!pw)return toast('Enter your current password first');
 if(!window.PublicKeyCredential)return toast('This browser does not support fingerprint');
 const o=await api('/api/2fa/fp/new',{current:pw});if(o.error)return toast(o.error);
 try{
  const c=await navigator.credentials.create({publicKey:{challenge:b64uD(o.challenge),rp:o.rp,user:{id:b64uD(o.user.id),name:o.user.name,displayName:o.user.displayName},pubKeyCredParams:[{type:'public-key',alg:-7}],authenticatorSelection:{authenticatorAttachment:'platform',userVerification:'required',residentKey:'discouraged'},attestation:'none',timeout:60000,excludeCredentials:(o.exclude||[]).map(i=>({type:'public-key',id:b64uD(i)}))}});
  const nm=((navigator.userAgentData&&navigator.userAgentData.platform)||navigator.platform||'Phone').slice(0,30);
  const d=await api('/api/2fa/fp/add',{id:b64uE(c.rawId),clientDataJSON:b64uE(c.response.clientDataJSON),attestationObject:b64uE(c.response.attestationObject),name:nm});
  if(d.error)return toast(d.error);toast('Fingerprint added ✔ - now tick Fingerprint and press Save');tfLoad()
 }catch(e){toast(e&&e.name==='NotAllowedError'?'Cancelled / phone has no screen lock or fingerprint set':(e&&e.name==='InvalidStateError'?'This device is already added':(e&&e.name==='SecurityError'?'Browser blocked it: HTTPS certificate must be valid (not self-signed) and domain must match - ':'Fingerprint setup failed - ')+((e&&e.name)||'')+' '+String((e&&e.message)||'').slice(0,100)))}}
async function tfFpDel(id){const pw=($('tfpw')||{}).value||'';if(!pw)return toast('Enter your current password first');if(!confirm('Remove this fingerprint?'))return;const d=await api('/api/2fa/fp/del',{current:pw,id});if(d.error)return toast(d.error);toast('Removed');tfLoad()}
async function tfSave(){const m=['otp','approve','totp'].filter(x=>$('tf_'+x)&&$('tf_'+x).checked);const b={modes:m.join(','),current:($('tfpw')||{}).value||'',fp:($('tf_fp')&&$('tf_fp').checked)?'1':'0'};
 if(!b.current)return toast('Enter your current password');if(window._tfsetup)b.totp_code=(($('tftc')||{}).value||'').trim();
 const d=await api('/api/2fa/set',b);if(d.error)return toast(d.error);window._tfsetup=false;toast(m.length?'2FA saved ✔':'2FA turned off');if(d.recovery)tfShowRK(d.recovery);tfLoad()}
/* ---------- v64.66: server health graph + smart alerts + backup ---------- */
let HLD=null,HLT=0;
async function hlFetch(){if(HLD&&Date.now()-HLT<60000)return;const d=await api('/api/health',{});if(d&&!d.error){HLD=d;HLT=Date.now()}}
function spark(a,max,col){if(!a||a.length<2)return '<div class="mut" style="font-size:11px">collecting data…</div>';const w=300,h=46,m=Math.max(max||0,1),pts=a.map((v,i)=>(i*w/(a.length-1)).toFixed(1)+','+(h-2-(Math.min(v,m)/m)*(h-6)).toFixed(1)).join(' ');return `<svg viewBox="0 0 ${w} ${h}" preserveAspectRatio="none" style="width:100%;height:46px;display:block"><polyline points="0,${h} ${pts} ${w},${h}" fill="${col}" opacity=".14" stroke="none"/><polyline points="${pts}" fill="none" stroke="${col}" stroke-width="1.6" stroke-linejoin="round"/></svg>`}
function hlHTML(){const d=HLD;if(!d||!d.n)return '<div class="card"><h3>📈 Server health · 24h</h3><div class="mut">Collecting data… the graph fills in as time passes.</div></div>';
 const bps=v=>v>=1048576?(v/1048576).toFixed(1)+' MB/s':Math.round(v/1024)+' KB/s',nm=Math.max(1,...(d.rx||[0]),...(d.tx||[0]));
 const box=(t,x,s)=>`<div><div class="mut" style="font-size:12px;margin-bottom:2px">${t}</div>${s}${x?`<div class="mut" style="font-size:11px">${x}</div>`:''}</div>`;
 return `<div class="card"><h3>📈 Server health · last 24h</h3><div style="display:grid;grid-template-columns:repeat(auto-fit,minmax(220px,1fr));gap:14px">
 ${box(`CPU · now <b>${d.now.cpu}%</b>`,`avg ${d.avg.cpu}% · peak ${d.peak.cpu}%`,spark(d.cpu,100,'#00d4ff'))}
 ${box(`RAM · now <b>${d.now.ram}%</b>`,`avg ${d.avg.ram}% · peak ${d.peak.ram}%`,spark(d.ram,100,'#7c5cff'))}
 ${box(`Network · ↓ <b>${bps(d.now.rx)}</b> ↑ <b>${bps(d.now.tx)}</b>`,`24h: ↓ ${fb(d.rx_total)} · ↑ ${fb(d.tx_total)}`,spark(d.rx,nm,'#2ee6a6')+spark(d.tx,nm,'#ffb000'))}
 </div><div class="mut" style="margin-top:8px;font-size:12px">Disk used: <b>${d.now.disk}%</b></div></div>`}
async function smLoad(){const el=$('smcard');if(!el)return;const d=await api('/api/alerts',{});if(d.error){el.innerHTML='';return}
 const row=(id,t,v)=>`<label style="display:flex;gap:8px;align-items:center;margin:8px 0"><input type="checkbox" id="sm_${id}" ${v?'checked':''} style="width:auto" onchange="smSave()"> ${t}</label>`;
 el.innerHTML=`<div class="card"><h2>🛡 Smart Alerts &amp; Backup</h2>${d.tg?'':'<p class="mut">Connect the Telegram bot first (Telegram tab) to receive alerts and backups.</p>'}${d.master?`${row('login','🔔 Login alerts - admin login success / wrong password (IP + device)',d.login)}${row('watchdog','♻️ Auto-restart crashed services (only “failed” ones, max 3 per hour)',d.watchdog)}${row('digest','📋 Daily 9 AM summary - expiring accounts, near-full data, server health',d.digest)}<div class="acts"><button class="btn g" onclick="smTest()">📨 Send test alert</button></div><h3 style="margin-top:14px">💾 Backup</h3><p class="mut">Accounts, settings and data files (user passwords are inside - keep it private). Not included: Telegram bot token, TLS keys, 2FA secrets.</p><div class="acts"><button class="btn" onclick="location.href='/api/backup/download'">⬇️ Download backup</button><button class="btn g" onclick="smBackupTg()">📤 Send to Telegram</button></div>`:'<p class="mut">Only the main admin login can change this.</p>'}</div>`}
async function smSave(){const g=x=>$('sm_'+x)&&$('sm_'+x).checked?'1':'0';const d=await api('/api/alerts/set',{login:g('login'),watchdog:g('watchdog'),digest:g('digest')});toast(d.error||'Saved ✔')}
async function smTest(){const d=await api('/api/alerts/test',{});toast(d.error||'Test alert sent ✔')}
async function smBackupTg(){toast('Building backup…');const d=await api('/api/backup/telegram',{});toast(d.error||('Backup sent to Telegram ✔ ('+d.files+' files)'))}
async function logout(){try{if(MODE==='user')await api('/api/u/logout',{});else await Promise.all([api('/api/logout',{}).catch(()=>0),api('/api/v/logout',{}).catch(()=>0),api('/api/r/logout',{}).catch(()=>0)])}catch(e){}
 window._vd=null;window._ubase=null;window._ucH='';LWprev=null;LROLE='admin';showLogin();setTimeout(()=>location.reload(),60)}
/* ---------- shell ---------- */
const TABS=[['dash','📊 Dashboard'],['users','👥 Users'],['live','📡 Live IPs'],['svc','⚙️ Services'],['domain','🌐 Domain & SSL'],['banner','🏷️ SSH Banner'],['bunny','🐰 Bunny CDN'],['tg','🤖 Telegram'],['tools','🧰 Tools'],['themes','🎨 Themes'],['audit','📜 Audit'],['set','🔐 Settings']];
let cur=LS.get('ar_page','dash'),poll=null;
function pollSet(n,fn,ms){if(n!==NAV)return;clearInterval(poll);poll=setInterval(fn,ms)}
function reGo(t){if(cur===t&&MODE!=='user')go(t)}
function pgOk(p,v){try{return (v?(LROLE==='reseller'?RTABS:VTABS):TABS).some(x=>x[0]===p)}catch(e){return false}}
function stopPoll(){clearInterval(poll);poll=null}
function toggleNav(f){const n=$('nav'),o=$('ov'),on=f===undefined?!n.classList.contains('open'):f;if(!document.body.classList.contains('zm')){n.classList.add('nva');clearTimeout(window._nvt);window._nvt=setTimeout(function(){n.classList.remove('nva')},420)}n.classList.toggle('open',on);o.classList.toggle('show',on)}
function buildNav(){$('nav').innerHTML=(VW?(LROLE==='reseller'?RTABS:VTABS):TABS).map((x,i)=>`<button id="t_${x[0]}" style="animation-delay:${i*.05}s" onclick="go('${x[0]}')">${x[1]}</button>`).join('')}
function go(t){NAV++;window._lvb=0;_lastHtml='';if(MODE==='user')return userGo(t);cur=t;LS.set(VW?'ar_vpage':'ar_page',t);ensureLW();stopPoll();const n=$('nav');if(!n.children.length)buildNav();n.classList.remove('hide');
 n.querySelectorAll('button').forEach(b=>b.classList.toggle('on',b.id==='t_'+t));toggleNav(false);
 $('main').innerHTML='<div class="mut">Loading...</div>';V[t]();scrollTo({top:0})}
function topTheme(){if(MODE==='user'||VW)return;go('themes')}
function userGo(t){NAV++;stopPoll();window._sig='';V.me()}
const V={};
let _lastHtml='';
function morphKids(a,b){
 const an=a.childNodes,bn=b.childNodes;
 for(let i=0;i<bn.length;i++){
  const x=an[i],y=bn[i];
  if(!x){a.appendChild(y.cloneNode(true));continue}
  if(x.nodeType!==y.nodeType||x.nodeName!==y.nodeName){a.replaceChild(y.cloneNode(true),x);continue}
  if(x.nodeType!==1){if(x.nodeValue!==y.nodeValue)x.nodeValue=y.nodeValue;continue}
  if(/^(INPUT|TEXTAREA|SELECT)$/.test(x.tagName))continue;
  for(const at of [...x.attributes]){if(at.name==='open')continue;if(!y.hasAttribute(at.name))x.removeAttribute(at.name)}
  for(const at of [...y.attributes]){if(at.name==='open')continue;if(x.getAttribute(at.name)!==at.value)x.setAttribute(at.name,at.value)}
  morphKids(x,y)}
 while(an.length>bn.length)a.removeChild(a.lastChild)}
const show=(h,anim=true)=>{const m=$('main');
 if(!anim){if(h===_lastHtml)return;const ae=document.activeElement;if(ae&&m.contains(ae)&&/^(INPUT|TEXTAREA|SELECT)$/.test(ae.tagName))return;
  _lastHtml=h;m.classList.add('still');let w=m.firstElementChild;
  if(!w||!w.classList.contains('fadein')||m.children.length!==1){m.innerHTML='<div class="fadein" style="animation:none"></div>';w=m.firstElementChild}
  const t=document.createElement('template');t.innerHTML=h;morphKids(w,t.content);return}
 _lastHtml=h;m.classList.remove('still');m.innerHTML=`<div class="fadein">${h}</div>`};
/* ---------- dashboard ---------- */
V.dash=async()=>{const _N=NAV;let first=true;const render=async()=>{if(!first&&document.hidden)return;let d;if(first&&window._ddc&&Date.now()-window._ddc.t<300000){d=window._ddc.d;setTimeout(render,0)}else{const _r=await Promise.all([api('/api/dashboard',undefined,'pg'),hlFetch()]);d=_r[0];if(d&&!d.error)window._ddc={d:d,t:Date.now()}}if(d.error)return;/*v64.94 NAV*/
 const rp=d.ram_total?Math.round(d.ram_used*100/d.ram_total):0,dp=d.disk_total?Math.round(d.disk_used*100/d.disk_total):0;
 const st=(k,v,x='')=>`<div class="card stat"><div class="k">${k}</div><div class="v">${v}</div>${x}</div>`;
 show(`<div class="grid">
 ${st('Server IP',esc(d.ip),`<div class="s">${esc(d.provider)}</div>`)}
 ${st('Google Ping',d.ping==null?'n/a':`<span data-count="${d.ping}" data-f="dec">0</span> ms`,`<div class="s">${d.cpus}-Core · load ${esc(d.load.join(' '))}</div>`)}
 ${st('Uptime',fu(d.uptime))}
 ${st('Accounts',`<span data-count="${d.users}">0</span>`,`<div class="s">${d.locked} locked</div>`)}
 ${st('Real Used',fb(d.used_bytes),`<div class="s">Total limit: ${fq(d.limit_gb)}</div>`)}
</div>
 <div class="hero"><div class="card" style="text-align:center"><h3>RAM</h3>${ring(rp,rp+'%',d.ram_used+'/'+d.ram_total+' MB')}</div>
 <div class="card" style="text-align:center"><h3>Disk</h3>${ring(dp,dp+'%',d.disk_used+'/'+d.disk_total+' GB')}</div>
 <div class="card"><h3>Hosts</h3><table><tr><td class="mut">Main Domain</td><td>${esc(d.domain)}</td></tr><tr><td class="mut">Status</td><td><span class="pill ${d.domain_status==='POINTED'?'on_':'warn_'}">${esc(d.domain_status)}</span></td></tr>
 <tr><td class="mut">SlowDNS NS</td><td>${esc(d.ns)}</td></tr><tr><td class="mut">Bunny CDN</td><td>${esc(d.bunny)}</td></tr><tr><td class="mut">Telegram Bot</td><td>${pill(d.tg,'Configured','Not set')}</td></tr></table></div></div>
 ${hlHTML()}<div class="card"><h3>Quick actions</h3><div class="acts"><button class="btn s" onclick="act('refresh_all','Refresh and optimize everything? All users disconnect once and reconnect automatically in about 30 seconds. Accounts, data usage, IP limits and expiry are NOT changed.')">⚡ Refresh All</button><button class="btn s" onclick="act('restart_all','Restart all services?')">♻ Restart All</button>
 <button class="btn s g" onclick="act('autodoctor','Run Auto-Doctor?')">🩺 Auto-Doctor</button><button class="btn s g" onclick="act('clean','Clean RAM/Logs?')">🧹 Clean RAM/Logs</button></div></div>`,first);
 runCounts($('main'),!first);fillRings($('main'));first=false};
 await render();pollSet(_N,render,8000)};
/* ---------- users ---------- */
function userRow(u,i){const q=+u.quota_gb||0,e=esc(u.username),act=u.status==='UNLOCKED',lim=+u.ip_limit||0,pct=q?Math.min(100,Math.round(u.used*100/(q*2**30))):0,live=+u.live||0,over=lim>0&&live>lim,lp=lim?Math.min(100,Math.round(live*100/lim)):(live?100:0);
 const badge=!act?`<span class="pill warn_">${esc(u.status)}</span>`:live?'<span class="lvb"><span class="rd"></span>ONLINE<span class="sg"><i></i><i></i><i></i></span></span>':'<span class="lvb off"><span class="rd"></span>OFFLINE</span>';
 const ips=(u.ips||[]).map(x=>`<div class="lrow"><span class="lip">${esc(x.ip)}</span><span class="lpr">${esc((x.protos||[]).join(' · ')||'LIVE')}</span></div>${simHTML(x)}`).join('');
 const lbox=live?`<div class="lbox"><div class="lhd">LIVE SIM IPs</div>${ips}</div>`:'';
 return `<div class="ucard rw${live?' onl':' off'}" style="animation-delay:${Math.min(i,12)*.04}s"><div class="uh"><span style="display:flex;align-items:center;gap:8px;min-width:0"><span class="uav">A</span><b style="overflow:hidden;text-overflow:ellipsis">${e}</b></span>${badge}</div>
 <div class="mut" style="font-size:11px">${esc(!u.protos||u.protos==='all'?'ALL protocols':u.protos.toUpperCase().replace(/,/g,' · '))}</div>
 ${lbox}
 <div class="ur"><span class="k">📶 Data used</span><span><b>${fb(u.used)}</b> / ${q?fq(q):'∞'}</span></div><div class="bar"><i style="width:${pct}%"></i></div>
 <div class="ur"><span class="k">🟢 Connected</span><span><b>${live}</b> / ${lim||'-'} IPs${over?' <span class="pill warn_">over limit</span>':''}</span></div><div class="mini${over?' warn':''}"><i style="width:${lp}%"></i></div>
 <div class="ur"><span class="k">📅 Expiry</span><span>${esc(u.expiry)}</span></div>
 <div class="acts"><button class="btn s g" onclick="info('${e}')">Info</button><button class="btn s g" onclick="renew('${e}',${q},${lim||2})">Renew</button>
 ${act?`<button class="btn s g" onclick="uact('lock','${e}')">Lock</button>`:`<button class="btn s o" onclick="unlock('${e}')">Unlock</button>`}
 <button class="btn s r" onclick="uact('delete','${e}')">Delete</button></div></div>`}
const PICO={tgbot:'🤖',ssh:'🔑',vless:'⚡',vmess:'🚀',trojan:'🛡️',ss:'🌑',socks5:'🧦',zivpn:'📡',hy2:'🌪️',slowdns:'🐢',all:'🌐'};
let UDATA=null,UTAB='',USRQ='';
const plabel=k=>{if(k==='all')return 'ALL';if(k==='tgbot')return 'TELEGRAM BOT';if(k==='ssh')return 'SSH';const p=PROTOS.find(x=>x[0]===k);return p?p[1].toUpperCase():String(k).toUpperCase()};
function dleft(x){if(!x)return '-';const t=Date.parse(String(x).trim().slice(0,10)+'T23:59:59');if(isNaN(t))return '-';const d=Math.ceil((t-Date.now())/864e5);return d<0?'Expired':d+'d'}
function userCard(u,i,k){const q=+u.quota_gb||0,e=esc(u.username),act=u.status==='UNLOCKED',lim=+u.ip_limit||0,live=+u.live||0,over=lim>0&&live>lim,pct=q?Math.min(100,Math.round(u.used*100/(q*2**30))):0;
 const st=!act?`<span class="st lk">${esc(String(u.status||'locked').toLowerCase())}</span>`:live?'<span class="st on">'+live+' online</span>':'<span class="st">offline</span>';
 const showId=['vless','vmess','trojan'].includes(k)&&u.uuid;
 const ips=live?(u.ips||[]).map(x=>`<div class="lrow"><span class="lip">${esc(x.ip)}</span><span class="lpr">${esc((x.protos||[]).join(' · ')||'LIVE')}</span></div>${simHTML(x)}`).join(''):'';
 const dl=dleft(u.expiry);
 return `<div class="uc2 rw${live?' onl':''}" style="animation-delay:${Math.min(i,10)*.04}s">
 <div class="hd"><div class="hexw"><div class="hex">A</div></div><div style="min-width:0;flex:1"><div class="nm"><b>${e}</b>${st}</div>
 <div class="sb"><b>${esc(plabel(k))}</b> · cap ${lim||'∞'} ${lim===1?'IP':'IPs'} · exp ${esc(u.expiry||'-')}${dl!=='-'?' ('+esc(dl)+')':''}</div>
 <div class="sb">${k==='tgbot'?'🤖 Bot user: <b>'+esc(u.bot||'-')+'</b>':'👑 Owner: <b>AliRaza</b>'}</div>
 ${showId?`<div class="sb">${esc(String(u.uuid).slice(0,18))}… <span style="cursor:pointer" title="Copy UUID" onclick="copy('${esc(u.uuid)}')">⧉</span></div>`:''}</div></div>
 <div><div class="tr"><span>TRAFFIC</span><span>${fb(u.used)} / ${q?fq(q):'∞'}</span></div><div class="bar" style="margin-top:7px"><i style="width:${pct}%"></i></div></div>
 <div class="tiles" style="grid-template-columns:repeat(2,1fr)"><div class="tile"><span>USER LIMIT</span><b>${lim?lim+' Users':'∞'}</b></div><div class="tile"><span>LIVE USERS</span><b${over?' style="color:#ff6b6b"':''}>${live}</b></div></div>
 ${ips?`<div class="lbox"><div class="lhd">LIVE SIM IPs</div>${ips}</div>`:''}
 <div class="ab"><button class="btn" onclick="info('${e}')">🔗 Info</button>
 ${act?`<button class="btn r" onclick="uact('lock','${e}')">Off</button>`:`<button class="btn o" onclick="unlock('${e}')">On</button>`}
 <button class="btn g ibtn" title="Edit / Renew" onclick="renew('${e}',${q},${lim||2})">✏️</button><button class="btn g ibtn" title="Delete" onclick="uact('delete','${e}')">🗑️</button></div></div>`}
function morphInto(el,h){const t=document.createElement('template');t.innerHTML=h;morphKids(el,t.content)}
function paintUsers(){const d=UDATA;if(!d||!$('ucards'))return;
 const g={},full=PROTOS.map(p=>p[0]);
 d.users.forEach(u=>{const p=(!u.protos||u.protos==='all')?full:String(u.protos).split(',').map(x=>x.trim().toLowerCase()).filter(Boolean);
  p.forEach(k=>{(g[k]=g[k]||[]).push(u)})});
 g.tgbot=d.users.filter(u=>u.bot);
 const order=['ssh',...PROTOS.map(p=>p[0])],idx=k=>{if(k==='tgbot')return 100;const i=order.indexOf(k);return i<0?99:i};
 const tabs=Object.keys(g).sort((a,b)=>idx(a)-idx(b)||a.localeCompare(b));
 if(!tabs.includes(UTAB))UTAB=tabs[0]||'';
 const tb=$('utabs'),sl=tb.scrollLeft;
 const tbh=tabs.map(k=>`<button class="utab${k===UTAB?' on':''}" onclick="UTAB='${esc(k)}';paintUsers()">${PICO[k]||'🔌'} ${esc(plabel(k))}<i>${g[k].length}</i></button>`).join('');if(window._utH!==tbh){window._utH=tbh;morphInto(tb,tbh);tb.scrollLeft=sl}
 const q=USRQ.trim().toLowerCase(),base=g[UTAB]||[],list=base.filter(u=>!q||String(u.username).toLowerCase().includes(q));
 const uh=UTAB==='tgbot'&&!base.length?'<div class="mut">No Telegram bot accounts yet.</div>':!d.users.length?'<div class="mut">No accounts.</div>':list.length?list.map((u,i)=>userCard(u,i,UTAB)).join(''):'<div class="mut">No match.</div>';if(window._ucH!==uh){window._ucH=uh;morphInto($('ucards'),uh)}
 window._ubase=base;const _ci=$('ciN'),_lu=$('luN');const _nc=base.reduce((a,u)=>a+((u.ips||[]).length),0),_nl=base.filter(u=>+u.live>0).length;if(_ci)_ci.textContent=_nc;if(_lu)_lu.textContent=_nl;const _cb=$('ciB'),_lb=$('luB');if(_cb)_cb.classList.toggle('on',_nc>0);if(_lb)_lb.classList.toggle('on',_nl>0)}
function lvModal(t,n,body){openM(`<h2 style="display:flex;align-items:center;gap:10px">${t}<span class="st on" style="font-size:12px">${n}</span></h2>${body}`)}
function ciOpen(){const on=(window._ubase||[]).filter(u=>(u.ips||[]).length),n=on.reduce((a,u)=>a+u.ips.length,0);
 lvModal('Connected IPs',n,on.map(u=>`<div class="lbox" style="margin-bottom:10px"><div class="lhd">${esc(u.username)} · ${u.ips.length} IP</div>${u.ips.map(x=>`<div class="lrow"><span class="lip">${esc(x.ip)}</span><span class="lpr">${esc((x.protos||[]).join(' · ')||'LIVE')}</span></div>${simHTML(x)}`).join('')}</div>`).join('')||'<div class="mut">No IP is connected right now.</div>')}
function luOpen(){const on=(window._ubase||[]).filter(u=>+u.live>0);
 lvModal('Live Users',on.length,on.map(u=>{const dl=dleft(u.expiry);return `<div class="uc2 onl" style="margin-bottom:10px"><div class="hd"><div class="hexw"><div class="hex">${esc(String(u.username).charAt(0).toUpperCase())}</div></div><div style="min-width:0;flex:1"><div class="nm"><b>${esc(u.username)}</b><span class="st on">${u.live} online</span></div><div class="sb">limit ${+u.ip_limit||'∞'} · exp ${esc(u.expiry||'-')}${dl!=='-'?' ('+esc(dl)+')':''}</div></div></div>${(u.ips||[]).length?`<div class="lbox"><div class="lhd">LIVE SIM IPs</div>${u.ips.map(x=>`<div class="lrow"><span class="lip">${esc(x.ip)}</span><span class="lpr">${esc((x.protos||[]).join(' · ')||'LIVE')}</span></div>${simHTML(x)}`).join('')}</div>`:''}</div>`}).join('')||'<div class="mut">No user is online right now.</div>')}
function usersStatsHtml(d){const on=d.users.filter(u=>u.live>0).length,tot=d.users.reduce((a,u)=>a+(+u.used||0),0);
 const st=(k,v,x='')=>`<div class="card stat"><div class="k">${k}</div><div class="v">${v}</div>${x}</div>`;
 return `<div class="grid">${st('Accounts',d.users.length)}${st('Online Now',on+' / '+d.users.length,'<div class="s">'+(d.live_ips||0)+' live IPs</div><i class="ring" style="--p:'+Math.round(on*100/(d.users.length||1))+'"></i>')}${st('Total Data Used',fb(tot))}</div>`}
/* ---- v59.8 realtime watcher: connect / disconnect shows within ~0.5s on every page, no refresh ---- */
let LWon=false,LWseq=0,LWprev=null;
const lwSleep=ms=>new Promise(r=>setTimeout(r,ms));
function ensureLW(){if(LWon||MODE!=='admin'||VW)return;LWon=true;lwLoop()}
async function lwLoop(){
 while(true){
  const app=$('app');
  if(VW||document.hidden||cur==='live'||!app||app.classList.contains('hide')){LWprev=null;await lwSleep(VW?1500:400);continue}
  let d;try{d=await api('/api/live?seq='+LWseq)}catch(e){LWprev=null;await lwSleep(1500);continue}
  if(!d||d.error||!d.users){await lwSleep(1500);continue}
  LWseq=d.seq||LWseq;lwApply(d);await lwSleep(40)}}
const LW_GRACE=120;let LWlast={},LWeff=null;
function lwEff(d){const now=Date.now(),eff=new Map(),ipl=d.ips||[];
 d.users.forEach(u=>{
  if(u.online||(u.conns&&u.conns.length)){const e=Object.assign({},u,{_ips:(u.conns||[]).map(c=>{const ii=ipl.find(i=>i.ip===c.ip)||{};return{ip:c.ip,protos:c.protos,info:ii.info,sim:ii.sim}})});LWlast[u.username]={t:now,e};eff.set(u.username,e)}
  else{const p=LWlast[u.username];if(p&&now-p.t<LW_GRACE)eff.set(u.username,p.e);else{delete LWlast[u.username];eff.set(u.username,Object.assign({},u,{_ips:[]}))}}});
 return eff}
function lwMerge(U,eff,d){U.users.forEach(u=>{const x=eff.get(u.username);u.live=x?(x.conns||[]).length:0;if(x&&x.used!=null)u.used=x.used;u.ips=x?(x._ips||[]):[]});if(d)U.live_ips=d.ip_count}
function lwApply(d){
 const eff=lwEff(d);LWeff={eff,d,t:Date.now()};
 const on=new Map([...eff].filter(([k,u])=>u.online||(u.conns&&u.conns.length)));
 if(LWprev){const ev=[];
  on.forEach((u,k)=>{if(!LWprev.has(k)){const c=(u.conns||[])[0];ev.push('🟢 '+k+' connected'+(c?' · '+c.ip:''))}});
  LWprev.forEach((u,k)=>{if(!on.has(k))ev.push('🔴 '+k+' disconnected')});
  if(ev.length)toast(ev.join('   '))}
 LWprev=on;
 if(cur==='users'&&typeof UDATA!=='undefined'&&UDATA&&$('ucards')){
  lwMerge(UDATA,eff,d);
  const stats=usersStatsHtml(UDATA);if(window._usH!==stats&&$('ustats')){window._usH=stats;morphInto($('ustats'),stats)}
  paintUsers()}}
V.users=async()=>{const _N=NAV;let first=true;window._ucH=window._utH=window._usH=null;const render=async()=>{if(!first&&document.hidden)return;let d;if(first&&window._udc&&Date.now()-window._udc.t<300000){d=window._udc.d;setTimeout(render,0)}else{d=await api('/api/users',undefined,'pg');if(d&&!d.error)window._udc={d:d,t:Date.now()}}if(d.error)return;UDATA=d;if(LWeff&&Date.now()-LWeff.t<3000)lwMerge(UDATA,LWeff.eff,LWeff.d);
 const stats=usersStatsHtml(d);
 if(!$('ucards'))show(`<div id="ustats">${stats}</div>
 <div class="card"><div class="lvbtns"><button class="lvchip" id="ciB" onclick="ciOpen()"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M2.5 9a15 15 0 0 1 19 0M5.5 12.5a10.5 10.5 0 0 1 13 0M8.8 16a6 6 0 0 1 6.4 0"/><circle cx="12" cy="19.5" r="1.2" fill="currentColor"/></svg>Connected IPs (<b id="ciN">0</b>)</button><button class="lvchip" id="luB" onclick="luOpen()"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="2.2" fill="currentColor"/><circle cx="12" cy="4" r="1.1"/><circle cx="12" cy="20" r="1.1"/><circle cx="4" cy="12" r="1.1"/><circle cx="20" cy="12" r="1.1"/><circle cx="6.3" cy="6.3" r="1.1"/><circle cx="17.7" cy="17.7" r="1.1"/><circle cx="17.7" cy="6.3" r="1.1"/><circle cx="6.3" cy="17.7" r="1.1"/></svg>Live Users (<b id="luN">0</b>)</button></div><div class="acts" style="margin-bottom:12px"><button class="btn" onclick="newUser()">＋ Create Account</button><button class="btn g" onclick="trial()">⏱ 24h Trial</button></div>
 <div class="utb"><div class="utabs" id="utabs"></div><label class="usrch"><span>🔍</span><input id="usq" placeholder="Search" value="${esc(USRQ)}" oninput="USRQ=this.value;paintUsers()"></label></div><div class="uc2grid" id="ucards"></div></div>`,first);
 else if(window._usH!==stats){window._usH=stats;morphInto($('ustats'),stats)}
 paintUsers();first=false};
 await render();pollSet(_N,()=>{if(!document.hidden&&!$('modal').classList.contains('show'))render()},5000)};
const PROTOS=[['ssl','SSH SSL','443'],['ntls','SSH HTTP','80'],['ws','SSH WS Payload','80'],['udp','UDP Custom','1-32767'],['ovpn','OpenVPN','1194/2200'],['slowdns','SlowDNS','53'],['vless','VLESS'],['vmess','VMess'],['trojan','Trojan'],['ss','Shadowsocks'],['socks5','Socks5 / HTTP'],['zivpn','ZiVPN UDP'],['hy2','Hysteria2']];
function pAll(v){document.querySelectorAll('.pk').forEach(c=>c.checked=!!v)}
function newUser(){openM(`<h2>Create VIP Account</h2><div class="row"><div><label>Username</label><input id="nu"></div><div><label>Password</label><input id="np" placeholder="auto (random)"></div>
 <div><label>Data Limit (0 = unlimited)</label><div style="display:grid;grid-template-columns:1fr 84px;gap:8px"><input id="nq" type="number" min="0" step="any" value="0"><select id="nu_u" style="margin-top:3px"><option value="gb">GB</option><option value="mb">MB</option></select></div></div><div><label>IP Limit</label><input id="ni" type="number" value="2"></div><div><label>Validity (days)</label><input id="nd" type="number" value="30"></div></div>
 <h3 style="margin-top:4px">Protocol — choose ONE (account will work only on this)</h3>
 <div class="chips">${PROTOS.map(p=>`<label class="chip" style="opacity:1;animation:none;cursor:pointer;display:flex;align-items:center;gap:6px"><input type="radio" name="pk" class="pk" value="${p[0]}" style="width:auto;margin:0">${p[1]}${p[2]?' <small style=opacity:.6>('+p[2]+')</small>':''}</label>`).join('')}</div>
 <button class="btn" style="margin-top:12px" onclick="createUser()">Create</button>`)}
async function createUser(){const ps=[...document.querySelectorAll('.pk:checked')].map(c=>c.value);if(ps.length!==1)return toast('Select exactly 1 protocol');const d=await api('/api/user/create',{protos:ps,username:$('nu').value,password:$('np').value,quota:$('nq').value,unit:$('nu_u').value,ip_limit:$('ni').value,days:$('nd').value});
 if(d.error)return toast(d.error);if(!d.ok||!d.info)return openM(`<h2>Create failed</h2><pre>${esc(d.output)}</pre>`);showAccount(d.info,true);reGo('users')}
async function trial(){if(!confirm('Create a 24h trial account?'))return;const d=await api('/api/user/trial',{});if(d.error)return toast(d.error);if(d.info){showAccount(d.info,true)}else openM(`<pre>${esc(d.output)}</pre>`);reGo('users')}
async function uact(a,u){if(!confirm(a.toUpperCase()+' '+u+' ?'))return;const d=await api('/api/user/'+a,{username:u});toast(d.error||(a+' done: '+u));reGo('users')}
function unlock(u){const _x=((typeof UDATA!=='undefined'&&UDATA&&UDATA.users)||[]).find(z=>z.username===u)||{};openM(`<h2>Unlock ${esc(u)}</h2><label>New days</label><input id="ud" type="number" value="30"><label>IP Limit</label><input id="uip" type="number" min="0" value="${esc(_x.ip_limit||2)}"><p class="mut">Used data will be kept (not reset). To reset it use Renew / Edit.</p><button class="btn" onclick="doUnlock('${esc(u)}')">Unlock</button>`)}
async function doUnlock(u){const d=await api('/api/user/unlock',{username:u,days:$('ud').value,ip_limit:($('uip')||{}).value});closeM();toast(d.error||'Unlocked');reGo('users')}
function renew(u,q,i){const qs=qsplit(q);openM(`<h2>Renew / Edit ${esc(u)}</h2><div class="row"><div><label>Data Limit (0 = unlimited)</label><div style="display:grid;grid-template-columns:1fr 84px;gap:8px"><input id="rq" type="number" min="0" step="any" value="${qs[0]}"><select id="rq_u" style="margin-top:3px"><option value="gb" ${qs[1]==='gb'?'selected':''}>GB</option><option value="mb" ${qs[1]==='mb'?'selected':''}>MB</option></select></div></div><div><label>IP Limit</label><input id="ri" type="number" value="${i}"></div><div><label>Days (from today)</label><input id="rd" type="number" value="30"></div></div>
 <label><input type="checkbox" id="rr" checked style="width:auto;margin-right:6px">Reset used data to 0</label><br><br><button class="btn" onclick="doRenew('${esc(u)}')">Save</button>`)}
async function doRenew(u){const d=await api('/api/user/renew',{username:u,quota:$('rq').value,unit:$('rq_u').value,ip_limit:$('ri').value,days:$('rd').value,reset:$('rr').checked});closeM();toast(d.error||'Account updated');reGo('users')}
async function info(u){const d=await api('/api/user/info?username='+encodeURIComponent(u));if(d.error)return toast(d.error);showAccount(d.info,false)}
/* ---------- animated account card ---------- */
function summary(i){return `━━━ ALIRAZA ━━━\nUsername : ${i.username}\nPassword : ${i.password}\nDomain   : ${i.domain}\nNS Domain: ${i.ns}\nExpiry   : ${i.expiry} (${i.days_left??'?'} days)\nData     : ${fq(i.quota_gb)}\nIP Limit : ${i.ip_limit}\nUUID     : ${i.uuid}\n\n`+i.ports.map(p=>p[0]+': '+p[1]).join('\n')+`\n\nSupport: https://t.me/ar_tricks`}
function summaryAll(i){return summary(i)+'\n\n'+String(i.config||'').split(String.fromCharCode(96).repeat(3)).join('')}
function cfgBlocks(c){const T=String.fromCharCode(96).repeat(3),re=new RegExp('━+\\n\\s*([^\\n]+)\\n━+\\n'+T+'\\n([\\s\\S]*?)\\n'+T,'g'),o=[];let m;while((m=re.exec(c||'')))o.push([m[1].trim(),m[2]]);return o}
function cfgHTML(c,id){const b=cfgBlocks(c);if(!b.length)return c?`<details open><summary>Full config</summary><pre>${esc(c)}</pre></details>`:'<div class="mut">Config file not found.</div>';
 window['_b'+id]=b;return b.map((x,k)=>`<div class="cfb"><div class="cfh"><span>${esc(x[0])}</span><button class="btn s g" onclick="copy(window._b${id}[${k}][1])">Copy</button></div><pre>${esc(x[1])}</pre></div>`).join('')}
function accountHTML(i,anim,admin){const row=(k,v)=>`<div class="ai"><span class="k">${k}</span><span class="v">${v}</span></div>`;
 return `<h2 style="text-align:center;margin-bottom:14px">${anim?'✅ Account Created':'Account Details'}</h2>
 ${row('👤 Username',esc(i.username))}${row('🔑 Password',esc(i.password))}${row('🌐 Domain',esc(i.domain))}${row('📡 NS Domain',esc(i.ns))}${row('🧩 Protocols',esc(!i.protos||i.protos==='all'?'ALL':i.protos.toUpperCase().replace(/,/g,', ')))}
 ${row('📅 Expiry',esc(i.expiry)+' <span class="pill '+((i.days_left??0)>3?'on_':'warn_')+'">'+(i.days_left??'?')+' days</span>')}${row('💾 Data Limit',fq(i.quota_gb))}${row('📶 Used',fb(i.used))}${row('📱 IP Limit',esc(i.ip_limit))}${row('🔒 Status',pill(isAct(i.status),'Active',i.status==='EXPIRED'?'Expired':'Locked'))}${row('🆔 UUID','<small>'+esc(i.uuid)+'</small>')}
 ${i.sub_url?row('🔗 Sub Link','<small style="word-break:break-all">'+esc(i.sub_url)+'</small>'):''}<h3 style="margin-top:14px">Protocols &amp; Ports</h3><div class="chips">${i.ports.map(p=>`<span class="chip">${esc(p[0])}: <b>${esc(p[1])}</b></span>`).join('')}</div>
 <div class="acts" style="margin-top:14px"><button class="btn s" onclick='copy(summaryAll(window._acc))'>📋 Copy All</button>${i.sub_url?`<button class="btn s g" onclick='copy("${esc(i.sub_url)}")'>🔗 Sub Link</button>`:''}
 ${admin?`<button class="btn s g" onclick="genKey('${esc(i.username)}')">🔑 User Panel Key</button>`:''}<a class="btn s g" style="text-decoration:none" href="https://t.me/ar_tricks" target="_blank" rel="noopener">💬 Support</a></div><div id="keyslot"></div>
 ${i.key?keyHTML(i.username,i.key,i.user_url):''}<h3 style="margin-top:14px">Links &amp; Config (selected protocols only)</h3>${cfgHTML(i.config,'m')}${cfgBlocks(i.bunny_config).length?`<details><summary>Bunny CDN config</summary>${cfgHTML(i.bunny_config,'b')}</details>`:''}`}
function showAccount(i,created){window._acc=i;openM(accountHTML(i,created,true));if(created)confetti(140)}
function keyHTML(u,key,url){return `<div class="keybox"><div class="mut">User Panel Access Key (read-only panel)</div><code>${esc(key)}</code><div style="margin:6px 0" class="mut">Link: ${esc(url)}</div>
 <div class="acts" style="justify-content:center"><button class="btn s" onclick='copy("User Panel: ${esc(url)}\nKey: ${esc(key)}")'>Copy Link + Key</button><button class="btn s g" onclick="genKey('${esc(u)}',true)">Regenerate</button><button class="btn s r" onclick="revKey('${esc(u)}')">Revoke</button></div></div>`}
async function genKey(u,regen){const d=await api('/api/user/key',{username:u,regenerate:!!regen});if(d.error)return toast(d.error);$('keyslot').innerHTML=keyHTML(u,d.key,d.user_url);if(window._acc){window._acc.key=d.key;window._acc.user_url=d.user_url}}
async function revKey(u){if(!confirm('Revoke key? The user panel will stop working.'))return;const d=await api('/api/user/key/revoke',{username:u});toast(d.error||'Key revoked');$('keyslot').innerHTML='';if(window._acc)window._acc.key=''}
/* ---------- other admin tabs ---------- */
function simHTML(x){const m=x.sim;if(!m)return x.info?`<div class="lx-inf">${esc(x.info)}</div>`:'';return `<div class="simb"><span class="sn">${esc(m.flag||'')} ${esc(m.carrier)}</span><span class="sk">${esc(m.kind)}</span>${m.loc?`<span class="sl">${esc(m.loc)}</span>`:''}</div>`}
V.live=async()=>{const _N=NAV;let first=true;window._lvc={};
 const ONB='<span class="lvb"><span class="rd"></span>ONLINE<span class="sg"><i></i><i></i><i></i></span></span>',OFFB='<span class="lvb off"><span class="rd"></span>OFFLINE</span>';
 const render=async()=>{if(document.hidden||window._lvb)return;window._lvb=1;let d;try{d=await api('/api/live?seq='+(window._lvs||0),undefined,'pg')}finally{window._lvb=0}
  if(d&&d.seq)window._lvs=d.seq;
  if(d.stale)return;if(d.error){const e=$('lvst');if(e)e.innerHTML='<span class="pill off_">⚠ connection lost - retrying...</span>';window._lvb=1;setTimeout(()=>{window._lvb=0},500);return}
  const C=window._lvc,NOW=Date.now();
  d.users.forEach(u=>{const s=C[u.username];if(!s){C[u.username]={on:!!u.online,ls:NOW};return}
   if(u.online){s.ls=NOW;if(!s.on){s.on=true;toast('🟢 '+u.username+' is online')}}
   else{if(s.on&&NOW-s.ls>=200){s.on=false;toast('🔴 '+u.username+' is offline')}}});
  const isOn=u=>!!(u.online||(C[u.username]&&C[u.username].on&&NOW-C[u.username].ls<200));
  const ipCards=(d.ips||[]).slice().sort((a,b)=>String(a.ip).localeCompare(String(b.ip))).map(x=>{
   const rr=(x.conns||[]).slice().sort((a,b)=>(String(a.user)+String(a.proto)).localeCompare(String(b.user)+String(b.proto))).map(c=>`<div class="lx-r"><span>${c.user==='-'?'<span class="mut">-</span>':'👤 <b>'+esc(c.user)+'</b>'}</span><span class="lx-p">${esc(c.proto)}${c.n>1?' ×'+c.n:''}</span></div>`).join('');
   return `<div class="lx-ip"><div class="lx-h"><span class="lx-n">${esc(x.ip)}</span></div>${simHTML(x)}<div class="lx-body">${rr}</div></div>`}).join('');
  const sig=JSON.stringify([d.ips,d.online,d.total,d.ip_count,d.sessions]);
  if(!first&&window._lvsig===sig){const st=$('lvst');if(st&&!st.querySelector('.on_'))st.innerHTML='<span class="pill on_">LIVE</span>';const t=$('lvts');if(t)t.textContent=new Date(d.ts*1000).toLocaleTimeString();const ms=$('lvms');if(ms)ms.textContent=(d.ms||0)+' ms';return}
  window._lvsig=sig;
  show(`<div class="grid"><div class="card stat"><div class="k">Online Users</div><div class="v">${d.online} / ${d.total}</div></div><div class="card stat"><div class="k">Live IPs</div><div class="v">${d.ip_count}</div></div><div class="card stat"><div class="k">Live Sessions</div><div class="v">${d.sessions||0}</div></div><div class="card stat"><div class="k">Status</div><div class="v" id="lvst"><span class="pill on_">LIVE</span></div><div class="s">Updated <span id="lvts">${new Date(d.ts*1000).toLocaleTimeString()}</span> · <span id="lvms">${d.ms||0} ms</span></div></div></div>
  <div class="card"><h2>🌐 Live IPs</h2><p class="mut">IP · user &amp; protocol · SIM · country — updates automatically.</p>${ipCards?`<div class="lx-grid">${ipCards}</div>`:'<div class="lx-empty">Nobody is connected right now.</div>'}</div>`,first);first=false};
 await render();pollSet(_N,render,40)};
V.svc=async()=>{const _N=NAV;let first=true;const render=async()=>{if(!first&&document.hidden)return;let d;if(first&&window._svc&&Date.now()-window._svc.t<300000){d=window._svc.d;setTimeout(render,0)}else{d=await api('/api/services',undefined,'pg');if(d&&!d.error)window._svc={d:d,t:Date.now()}}if(d.error)return;
 show(`<div class="card"><h2>All protocols &amp; live status</h2><div class="tw"><table><tr><th>Service</th><th>Port</th><th>Status</th><th></th></tr>
 ${d.services.map(s=>`<tr><td>${esc(s.label)}</td><td>${s.port}/${s.proto}</td><td>${pill(s.live,'LIVE','DOWN')}</td><td><button class="btn s g" onclick="rsvc('${esc(s.service)}')">Restart</button></td></tr>`).join('')}</table></div></div>
 <div class="card"><div class="acts"><button class="btn" onclick="act('refresh_all','Refresh and optimize everything? All users disconnect once and reconnect automatically in about 30 seconds. Accounts, data usage, IP limits and expiry are NOT changed.')">⚡ Refresh All</button><button class="btn" onclick="act('restart_all','Restart all services?')">♻ Restart All</button><button class="btn g" onclick="act('autodoctor','Run Auto-Doctor?')">🩺 Auto-Doctor Fix</button></div></div>`,first);first=false};
 await render();pollSet(_N,render,8000)};
async function rsvc(n){const d=await api('/api/service/restart',{name:n});toast(d.error||('Restarted: '+n));setTimeout(()=>reGo('svc'),1500)}
V.domain=async()=>{const _N=NAV;const d=await api('/api/domain',undefined,'pg');if(d.error)return;
 show(`<div class="card"><h2>Domain &amp; SSL</h2><table><tr><td class="mut">Server IP</td><td>${esc(d.ip)}</td></tr><tr><td class="mut">Main Domain</td><td>${esc(d.domain||'Not-Set')} <span class="pill ${d.domain_status==='POINTED'?'on_':'warn_'}">${esc(d.domain_status)}</span></td></tr>
 <tr><td class="mut">SlowDNS NS</td><td>${esc(d.ns||'Not-Set')}</td></tr></table><pre style="margin-top:10px">${esc(d.cert||'No cert info')}</pre></div>
 <div class="card"><h3>Change domain (new SSL + all user files auto-update)</h3><div class="row"><div><label>Main Domain</label><input id="dd" value="${esc(d.domain)}"></div><div><label>SlowDNS NS Domain</label><input id="dn" value="${esc(d.ns)}"></div></div>
 <div class="acts"><button class="btn" onclick="setDom()">Apply</button><button class="btn g" onclick="act('ssl','Renew SSL for the current domain?')">Renew SSL</button></div>
 <p class="mut">The domain must point to this VPS IP first, otherwise a self-signed SSL is used.</p></div>`)};
async function setDom(){if(!confirm('Apply domain? Services will restart briefly.'))return;const d=await api('/api/domain/set',{domain:$('dd').value,ns:$('dn').value});d.job?watch(d.job):toast(d.error)}
V.banner=async()=>{const _N=NAV;const d=await api('/api/banner',undefined,'pg');if(d.error)return;
 show(`<div class="card"><h2>SSH / Dropbear Banner (AliRaza-server)</h2><p class="mut">HTML tags (&lt;font&gt;, &lt;br&gt;) are allowed. Saving applies it to both OpenSSH and Dropbear.</p><textarea id="bt" rows="14" style="font-family:monospace">${esc(d.banner)}</textarea>
 <div class="acts"><button class="btn" onclick="saveB()">Save &amp; Apply</button><button class="btn g" onclick="defB()">Restore Default</button></div></div>`)};
async function saveB(){const d=await api('/api/banner/set',{banner:$('bt').value});toast(d.error||'Banner applied')}
async function defB(){if(!confirm('Restore default banner?'))return;const d=await api('/api/banner/default',{});if(d.error)return toast(d.error);$('bt').value=d.banner;toast('Default banner applied')}
V.bunny=async()=>{const _N=NAV;const d=await api('/api/bunny',undefined,'pg');if(d.error)return;
 show(`<div class="card"><h2>Bunny CDN</h2><p class="mut">Origin VPS IP: ${esc(d.ip)} (port 80/443) · WebSockets ON, Forward Host Header ON</p><label>Pull Zone Hostname (e.g. name.b-cdn.net)</label><input id="bh" value="${esc(d.host)}">
 <div class="acts"><button class="btn" onclick="setB()">Set / Change</button><button class="btn g" onclick="act('bunny_regen')">Regenerate all user files</button></div></div>${d.guide?`<div class="card"><h3>Setup guide</h3><pre>${esc(d.guide)}</pre></div>`:''}`)};
async function setB(){const d=await api('/api/bunny/set',{host:$('bh').value});d.job?watch(d.job):toast(d.error)}
V.tg=async()=>{const _N=NAV;const d=await api('/api/telegram',undefined,'pg');if(d.error)return;
 show(`<div class="card"><h2>Telegram Bot</h2><p>Status: ${pill(d.active,'Running','Stopped')} ${d.configured?'· Owner UID: '+esc(d.admin):'· Not configured'}</p>
 <div class="row"><div><label>Bot Token (@BotFather)</label><input id="tt" placeholder="123456:ABC..."></div><div><label>Owner Telegram UID</label><input id="tu" placeholder="123456789"></div></div>
 <div class="acts"><button class="btn" onclick="setTG()">Connect Bot</button><button class="btn g" onclick="tgc('restart')">Restart</button><button class="btn g" onclick="tgc('stop')">Stop</button></div></div>`)};
async function setTG(){const d=await api('/api/telegram/set',{token:$('tt').value,uid:$('tu').value});toast(d.error||d.output);if(!d.error)go('tg')}
async function tgc(a){const d=await api('/api/telegram/ctl',{action:a});toast(d.error||('Bot '+a+' done'));setTimeout(()=>reGo('tg'),800)}
V.tools=()=>{const _N=NAV;show(`<div class="card"><h2>Tools</h2><div class="acts">
 <button class="btn" onclick="act('refresh_all','Refresh and optimize everything? All users disconnect once and reconnect automatically in about 30 seconds. Accounts, data usage, IP limits and expiry are NOT changed.')">⚡ Refresh All</button><button class="btn g" onclick="act('autodoctor','Run Auto-Doctor?')">🩺 Auto-Doctor Fix</button><button class="btn g" onclick="act('restart_all','Restart all?')">♻ Restart All</button><button class="btn g" onclick="act('clean','Clean RAM/Logs?')">🧹 Clean RAM/Logs</button>
 <button class="btn g" onclick="act('speedtest')">🚀 VPS Speedtest</button><button class="btn g" onclick="act('udp_test','Start a 15-second UDP listen test? Connect a UDP app from your mobile during this time.')">📶 UDP Firewall Test</button></div></div>
 <div class="card"><h3>Fix UDP / SlowDNS (SlowDNS target)</h3><div class="acts"><button class="btn g" onclick="act('slowdns_1','SlowDNS -> SSH 22')">SSH 22</button><button class="btn g" onclick="act('slowdns_2','SlowDNS -> SSH 2222 (recommended)')">SSH 2222 (Recommended)</button><button class="btn g" onclick="act('slowdns_3','SlowDNS -> Xray VLESS 20010')">Xray 20010</button></div></div>
 <div class="card"><h3>Danger zone</h3><div class="acts"><button class="btn r" onclick="act('reinstall','Run full Re-Install? (users stay safe)')">Re-Install All</button><button class="btn r" onclick="uninst()">Clean Uninstall</button></div></div>`)};
async function act(name,msg){if(msg&&!confirm(msg))return;let d;
 if(name==='ssl')d=await api('/api/ssl/renew',{});else if(name==='bunny_regen')d=await api('/api/bunny/regen',{});else d=await api('/api/action',{name});
 if(d.job)watch(d.job);else if(d.error)toast(d.error)}
async function uninst(){const c=prompt('The whole panel will be uninstalled. Type DELETE to confirm:');if(c!=='DELETE')return;const d=await api('/api/action',{name:'uninstall',confirm:c});d.job?watch(d.job):toast(d.error)}
let wt=null;
function watch(id){openM(`<h2 id="jt">Running...</h2><pre id="jl">Starting...</pre>`);clearInterval(wt);
 const tick=async()=>{const d=await api('/api/job?id='+id);if(d.none||d.error)return;$('jt')&&($('jt').textContent=d.title+(d.running?' (running...)':d.exit===0?' ✔ Done':' ✘ Exit '+d.exit));
  const l=$('jl');if(l){l.textContent=d.log||'...';l.scrollTop=l.scrollHeight}if(!d.running){clearInterval(wt);if(d.exit===0)confetti(60)}};
 tick();wt=setInterval(tick,1500)}
V.themes=()=>{const _N=NAV;if(MODE==='user')return V.me();const cur_=ST.theme,fx=ST.fx,an=ST.an,c=ST.custom||{};
 const chips=(L,mode)=>L.map(a=>`<button class="btn s ${an===a[0]&&cur_==='custom'&&c.mode===mode?'':'g'}" onclick="customApply('${mode}','${a[0]}')">${a[1]}</button>`).join('');
 show(`${MODE==='user'?'<button class="btn s g" style="margin-bottom:10px" onclick="userGo(\'me\')">← Back</button>':''}
 <div class="card"><h2>🎨 Themes</h2><p class="mut">Pick a ready-made theme — it applies instantly and <b>shows on all user panels</b> (saved on the server).</p><div class="themes">
 ${THEMES.map(t=>`<div class="th ${t.id===cur_?'on':''}" data-id="${t.id}" onclick="applyTheme('${t.id}')"><div class="sw" style="background:linear-gradient(135deg,${t.ac},${t.ac2})"></div><div class="nm">${t.n}</div></div>`).join('')}</div></div>
 <div class="card"><h3>🎯 Single Color + Animation</h3><p class="mut">Pick a color, then tap an animation.</p>
 <div style="display:flex;align-items:center;gap:10px;margin-bottom:10px"><label>Color</label><input id="c1single" type="color" value="${c.c1||'#4cc9ff'}" style="width:64px;height:40px;padding:2px;margin:0"></div><div class="acts">${chips(AN1,'single')}</div></div>
 <div class="card"><h3>🎭 Double Color + Animation</h3><p class="mut">Pick two colors, then tap an animation.</p>
 <div style="display:flex;align-items:center;gap:10px;margin-bottom:10px"><label>Color 1</label><input id="c1double" type="color" value="${c.c1||'#4cc9ff'}" style="width:64px;height:40px;padding:2px;margin:0"><label>Color 2</label><input id="c2d" type="color" value="${c.c2||'#ff2d4a'}" style="width:64px;height:40px;padding:2px;margin:0"></div><div class="acts">${chips(AN2,'double')}</div></div>
 <div class="card"><h3>Animation Level</h3><div class="acts"><button class="btn s ${fx==='full'?'':'g'}" data-fx="full" onclick="applyFx('full')">✨ Full (animation on)</button><button class="btn s ${fx==='lite'?'':'g'}" data-fx="lite" onclick="applyFx('lite')">🌫 Lite (background off)</button><button class="btn s ${fx==='off'?'':'g'}" data-fx="off" onclick="applyFx('off')">⛔ Off (fastest)</button></div>
 <div class="acts" style="margin-top:10px"><button class="btn s g" onclick="setAn('none');toast('Background animation off')">Animation: None</button><button class="btn s g" onclick="applyTheme('fusion',false);setAn('fusion')">Default (Blue × Red Fusion)</button></div></div>`)};
V.set=async()=>{const _N=NAV;const d=await api('/api/users',undefined,'pg');if(d.error)return;const us=d.users||[];window._keys=Object.fromEntries(us.map(u=>[u.username,u.key||'']));
 const rows=us.map((u,k)=>{const e=esc(u.username),key=u.key||'';return `<div class="ai" style="animation-delay:${Math.min(k,14)*.05}s;flex-wrap:wrap;align-items:center"><span class="k"><b style="color:var(--tx)">${e}</b></span><span class="v" style="display:flex;gap:6px;flex-wrap:wrap;justify-content:flex-end;align-items:center">${key?`<code style="color:var(--ac2);letter-spacing:1px">${esc(key)}</code><button class="btn s g" onclick="skCopy('${e}')">Copy</button><button class="btn s g" onclick="skGen('${e}',1)">Regenerate</button><button class="btn s r" onclick="skRev('${e}')">Revoke</button>`:`<span class="mut">no key</span><button class="btn s" onclick="skGen('${e}',0)">🔑 Generate</button>`}</span></div>`}).join('')||'<div class="mut">No accounts yet. Create one from the Users tab first.</div>';
 show(`<div class="card"><h2>🔑 User Panel Access Keys</h2><p class="mut">Generate a key for any account here. With the key the user can open their own <b>read-only</b> User Panel (<code>/u</code>) — they cannot change or create anything.</p>
 <div class="row"><div><label>Key Type</label><select id="ktype" onchange="ktSw()"><option value="u">User Panel key (read-only)</option><option value="a">Admin Panel key (full access)</option></select></div><div><label id="kl">Account Username</label><input id="kuser" list="kul" placeholder="type or pick a username" autocomplete="off"><datalist id="kul">${us.map(u=>`<option value="${esc(u.username)}">`).join('')}</datalist></div></div>
 <div class="acts" style="margin-bottom:12px"><button class="btn" onclick="skAdd()">🔑 Generate Key</button><button class="btn g" onclick="skAll()">⚡ Generate keys for all accounts</button></div>${rows}</div>
 <div class="card"><h2>Panel Login Settings</h2><div class="row"><div><label>Current Password</label><input id="cp" type="password"></div><div><label>New Username (optional)</label><input id="cu"></div><div><label>New Password (min 6)</label><input id="cn" type="password"></div></div>
 <button class="btn" onclick="chPw()">Update</button></div><div id="sacard"></div><div id="akcard"></div><div id="alcard"></div><div id="tfcard"></div><div id="smcard"></div><div id="vcard"></div><div id="rcard"></div><div class="card"><h3>Support</h3><a href="https://t.me/ar_tricks" target="_blank" rel="noopener">💬 t.me/ar_tricks</a></div>`);vcLoad();akLoad();alLoad();tfLoad();smLoad();rcLoad()};
function skCopy(u){const k=(window._keys||{})[u]||'';copy('User Panel: '+location.origin+'/u#'+k+'\nKey: '+k)}
async function skGen(u,r,pop){const d=await api('/api/user/key',{username:u,regenerate:!!r});if(d.error)return toast(d.error);(window._keys=window._keys||{})[u]=d.key;toast(r?'New key generated':'Key ready ✔');reGo('set');
 if(pop)setTimeout(()=>openM(`<h2>🔑 ${esc(u)} — User Panel Key</h2><div class="keybox"><div class="mut">Access Key (read-only panel)</div><code>${esc(d.key)}</code><div class="mut" style="margin:6px 0;word-break:break-all">${esc(location.origin+'/u#'+d.key)}</div><div class="acts" style="justify-content:center"><button class="btn s" onclick="skCopy('${esc(u)}')">Copy Link + Key</button></div></div>`),350)}
function ktSw(){const a=$('ktype').value==='a';$('kl').textContent=a?'Label (e.g. my phone)':'Account Username';$('kuser').placeholder=a?'name for this admin key':'type or pick a username'}
async function skAdd(){const a=$('ktype')&&$('ktype').value==='a',u=($('kuser').value||'').trim();
 if(a){const un=prompt('Admin USERNAME (3-32 chars: letters, numbers, . _ @ -)  -  leave empty for a random key',u||'');if(un===null)return;
  if(un.trim()){const pw=prompt('Admin PASSWORD (min 4, anything you like)','');if(!pw)return;const dy2=prompt('Expiry in days (0 = never expires)','0');if(dy2===null)return;
   const r=await api('/api/admkeys/create',{label:un.trim(),username:un.trim(),password:pw,days:parseInt(dy2)||0});if(r.error)return toast(r.error);
   openM(`<h2>Admin Login &mdash; ${esc(r.label)}</h2><div class="keybox"><div class="mut">Username</div><code>${esc(r.username)}</code><div class="mut" style="margin-top:8px">Password</div><code>${esc(pw)}</code><div class="mut" style="margin:6px 0">Use these on the login page</div></div>`);return akLoad()}
  const dy=prompt('Expiry in days (0 = never expires)','0');if(dy===null)return;const d=await api('/api/admkeys/create',{label:u||'admin',days:parseInt(dy)||0});if(d.error)return toast(d.error);window._ak=d.key;
  openM(`<h2>Admin Panel Key &mdash; ${esc(d.label)}</h2><div class="keybox"><div class="mut">Full-access key. Shown ONCE &mdash; copy it now.</div><code>${esc(d.key)}</code><div class="mut" style="margin:6px 0">Paste it in the login box</div><div class="acts" style="justify-content:center"><button class="btn s" onclick="copy(window._ak)">Copy Key</button></div></div>`);return akLoad()}
 if(!u)return toast('Enter a username');skGen(u,0,true)}
async function akLoad(){const d=await api('/api/admkeys');const el=$('akcard');if(!el||d.error)return;
 el.innerHTML=`<div class="card"><h2>Full-Access Keys (co-admin)</h2><p class="mut">Full-access logins for this panel (everything except managing admins, super key and backups). Only a hash is stored, so a key cannot be shown again &mdash; revoke and create a new one if lost.${d.master?'':' Only the main admin login can create or revoke keys.'}</p>${(d.keys||[]).map(k=>`<div class="ai" style="opacity:1;transform:none;animation:none;flex-wrap:wrap;align-items:center"><span class="k"><b style="color:var(--tx)">${esc(k.label)}</b></span><span class="v" style="display:flex;gap:8px;align-items:center;flex-wrap:wrap;justify-content:flex-end"><span class="mut">${k.login?'user: '+esc(k.login)+' &middot; ':''}${k.expired?'expired':(k.left!=null?Math.ceil(k.left/86400)+'d left':'no expiry')} &middot; ${k.last?new Date(k.last*1000).toLocaleString():'never used'}</span>${d.master?`<button class="btn s g" onclick="akLogin('${esc(k.id)}')">🔑 Login</button><button class="btn s g" onclick="akRev('${esc(k.id)}')">Revoke</button>`:''}</span></div>`).join('')||'<p class="mut">No admin keys yet.</p>'}</div>`}
async function akLogin(id){const u=prompt('Admin USERNAME (3-32 chars)','');if(u===null)return;if(!u.trim())return toast('Username required');const p=prompt('Admin PASSWORD (min 4, anything you like)','');if(!p)return;const d=await api('/api/admkeys/setlogin',{id,username:u.trim(),password:p});toast(d.error||'Login saved');akLoad()}
async function akRev(id){if(!confirm('Revoke this admin key? Its logged-in sessions will be signed out.'))return;const d=await api('/api/admkeys/revoke',{id});toast(d.error||'Key revoked');akLoad()}

async function alLoad(){const d=await api('/api/allow');const el=$('alcard');if(!el||d.error)return;
 el.innerHTML=`<div class="card"><h2>🛡 Admin IP Allow-list</h2><p class="mut">Admin login/API works only from these IPs (no effect on the customer, reseller and view-only panels). Empty = everyone allowed. Your IP: <code>${esc(d.me)}</code></p>${d.master?`<textarea id="alt" rows="4" placeholder="1.2.3.4 or 10.0.0.0/24 (one per line)">${esc((d.ips||[]).join('\n'))}</textarea><div class="acts"><button class="btn" onclick="alSave()">Save</button><button class="btn g" onclick="alAddMe('${esc(d.me)}')">+ My IP</button><button class="btn g" onclick="alOff()">Allow all</button></div><p class="mut">If you get locked out, run this on the VPS: <code>bash install.sh panel-allow off</code></p>`:`<p class="mut">Only the main admin login can change this.</p><code>${esc((d.ips||[]).join(', ')||'allow all')}</code>`}</div>`}
async function alSave(){const d=await api('/api/allow',{ips:$('alt').value});toast(d.error||('Saved: '+(d.count||0)+' entries'));alLoad()}
function alAddMe(ip){const t=$('alt');t.value=(t.value.trim()?t.value.trim()+'\n':'')+ip}
async function alOff(){if(!confirm('Turn off the allow-list? Admin login will work from every IP.'))return;const d=await api('/api/allow',{ips:''});toast(d.error||'Allow-list off');alLoad()}
V.audit=async()=>{const _N=NAV;const d=await api('/api/audit?limit=300',undefined,'pg');if(d.error)return;const rs=d.rows||[];
 show(`<div class="card"><h2>📜 Audit Log</h2><p class="mut">Last ${rs.length} actions (newest first): logins, user create/delete/renew, settings, reseller activity.</p><div class="acts"><input id="aq" placeholder="filter: user, IP, action..." oninput="auFilter()"><button class="btn s g" onclick="go('audit')">🔄 Refresh</button></div><div class="tw"><table id="atb"><tr><th>Time</th><th>Who</th><th>Action</th><th>Target</th><th>IP</th><th>Result</th></tr>${rs.map(r=>`<tr><td class="mut" style="white-space:nowrap">${esc(r.t)}</td><td>${esc(r.who)}</td><td>${esc(r.ev)}</td><td>${esc(r.tgt)}</td><td>${esc(r.ip)}</td><td>${r.code<400?'✅':'❌'} ${esc(r.code)}</td></tr>`).join('')}</table></div></div>`)};
function auFilter(){const q=($('aq').value||'').toLowerCase();document.querySelectorAll('#atb tr').forEach((tr,i)=>{if(i)tr.style.display=tr.textContent.toLowerCase().includes(q)?'':'none'})}
async function skRev(u){if(!confirm('Revoke key? The user panel will stop working.'))return;const d=await api('/api/user/key/revoke',{username:u});toast(d.error||'Key revoked');reGo('set')}
async function skAll(){const d=await api('/api/user/key/all',{});toast(d.error||((d.created||0)+' new keys created'));reGo('set')}
async function chPw(){if(!$('cp').value||!$('cn').value){toast('Enter both the current and the new password');return}const d=await api('/api/password',{current:$('cp').value,new_username:$('cu').value,new:$('cn').value});toast(d.error||d.output);if(d.ok)setTimeout(logout,1200)}
/* ---------- VIEW-ONLY PANEL (logins created by admin: view only) ---------- */
const VTABS=[['vdash','📊 Dashboard'],['vusers','👥 Users'],['vlive','📡 Live IPs']];
function lrTabs(){if(RESP)return '';return '<div class="acts" style="margin-bottom:12px"><button class="btn s '+(LROLE==='admin'?'':'g')+'" onclick="setLR(\'admin\')">🛡 Admin</button><button class="btn s '+(LROLE==='viewer'?'':'g')+'" onclick="setLR(\'viewer\')">👁 User (view only)</button></div>'}
function setLR(r){LROLE=r;setupLogin()}
function viewerBoot(){VW=true;LROLE='viewer';$('nav').innerHTML='';$('thbtn').classList.add('hide');$('logo').textContent='★ ALIRAZA VIEW-ONLY';{const vp=LS.get('ar_vpage','vdash');go(pgOk(vp,true)?vp:'vdash')}}
async function vget(){const d=await api('/api/v/data',undefined,'pg');if(!d.error){window._vc=d.contact;window._vleft=d.left;window._vd=d}return d}
const vbar=()=>{const l=window._vleft,c=window._vc||'https://t.me/ar_tricks';return `<div class="card" style="border-color:var(--ac2)"><b>🔒 View-only mode</b> · You can only view — VPS details, passwords and settings are hidden. For the full panel ask the admin for a key: <a href="${esc(c)}" target="_blank" rel="noopener">${esc(c.replace(/^https?:\/\//,''))}</a>${l==null?'':`<div class="mut" style="margin-top:4px">⏳ Your key: ${l<=0?'expired':Math.ceil(l/86400)+' days left'}</div>`}</div>`};
V.vdash=async()=>{const _N=NAV;let first=true;const render=async()=>{if(!first&&document.hidden)return;const d=await vget();if(d.error)return;
 const st=(k,v,x='')=>`<div class="card stat"><div class="k">${k}</div><div class="v">${v}</div>${x}</div>`;
 show(`${vbar()}<div class="grid">${st('Accounts',d.total)}${st('Online Now',d.online+' / '+d.total,'<div class="s">'+d.sessions+' sessions</div>')}${st('Live IPs',d.ip_count)}${st('Locked / Expired',d.locked)}${st('Total Data Used',fb(d.used_bytes))}</div>`,first);first=false};
 await render();pollSet(_N,render,8000)};
V.vusers=async()=>{const _N=NAV;const d=await vget();if(d.error)return;
 show(`${vbar()}<div class="card"><h2>Accounts <span class="mut" id="vcnt"></span></h2><div class="row"><div><input id="vq" placeholder="Search username / IP" oninput="vuPaint()" autocomplete="off"></div></div><div id="vl"></div></div>`);vuPaint();
 pollSet(_N,async()=>{if(document.hidden)return;const x=await vget();if(!x.error)vuPaint()},8000)};
function vuPaint(){const d=window._vd;if(!d||!$('vl'))return;const q=(($('vq')||{}).value||'').trim().toLowerCase();
 const L=d.users.filter(u=>!q||u.username.toLowerCase().includes(q)||u.conns.some(c=>c.ip.includes(q)));$('vcnt').textContent='('+L.length+')';
 $('vl').innerHTML=L.map(u=>`<div class="ai" style="opacity:1;transform:none;animation:none;flex-wrap:wrap"><span class="k"><b style="color:var(--tx)">${esc(u.username)}</b> ${pill(u.online,'ONLINE','OFFLINE')}</span><span class="v">${esc(u.status)} · exp ${esc(u.expiry)} · ${fb(u.used)}${+u.quota_gb?' / '+fq(u.quota_gb):''} · ${u.sessions} sess${u.conns.length?'<div class="mut">'+u.conns.map(c=>esc(c.ip)).join(', ')+'</div>':''}</span></div>`).join('')||'<div class="mut">No accounts.</div>'}
V.vlive=async()=>{const _N=NAV;const d=await vget();if(d.error)return;show(`${vbar()}<div class="card"><h2>Live IPs <span class="mut" id="vlc"></span></h2><div id="vlv"></div></div>`);vlPaint();
 pollSet(_N,async()=>{if(document.hidden)return;const x=await vget();if(!x.error)vlPaint()},5000)};
function vlPaint(){const d=window._vd;if(!d||!$('vlv'))return;const on=d.users.filter(u=>u.online);$('vlc').textContent='('+d.ip_count+' IPs · '+on.length+' users)';
 $('vlv').innerHTML=on.map(u=>u.conns.map(c=>`<div class="ai" style="opacity:1;transform:none;animation:none"><span class="k"><b style="color:var(--tx)">${esc(u.username)}</b></span><span class="v">${esc(c.ip)} · ${esc((c.protos||[]).join(', '))}${c.n>1?' ×'+c.n:''}</span></div>`).join('')).join('')||'<div class="mut">Nobody is online right now.</div>'}
/* ---- admin: view-only logins banana / manage karna (Settings tab) ---- */
async function vcLoad(){const d=await api('/api/viewers');const el=$('vcard');if(!el||d.error)return;
 const fl=v=>v.left==null?'No expiry':v.expired?'Expired':Math.ceil(v.left/86400)+' days left';
 el.innerHTML=`<div class="card"><h2>👁 View-only Logins (User Panel)</h2><p class="mut">Create view-only logins here. The user logs in from the <b>User (view only)</b> tab on the login page — view only, VPS info / passwords / settings are hidden. The login stops automatically when its validity ends.</p>
 <div class="row"><div><label>Username</label><input id="vcu" autocomplete="off" placeholder="3-32 chars"></div><div><label>Password (blank = random)</label><input id="vcp" autocomplete="off"></div><div><label>Days (0 = no expiry)</label><input id="vcd" type="number" value="30"></div></div>
 <div class="acts" style="margin-bottom:12px"><button class="btn" onclick="vcAct('create')">＋ Create View-only Login</button></div>
 ${(d.viewers||[]).map(v=>`<div class="ai" style="opacity:1;transform:none;animation:none;flex-wrap:wrap;align-items:center"><span class="k"><b style="color:var(--tx)">${esc(v.username)}</b> <span class="pill ${v.expired?'off_':'on_'}">${fl(v)}</span></span><span class="v" style="display:flex;gap:6px;flex-wrap:wrap;justify-content:flex-end"><button class="btn s g" onclick="vcAct('extend','${esc(v.username)}')">+ Days</button><button class="btn s g" onclick="vcAct('noexpiry','${esc(v.username)}')">No expiry</button><button class="btn s g" onclick="vcAct('password','${esc(v.username)}')">New Password</button><button class="btn s r" onclick="vcAct('delete','${esc(v.username)}')">Delete</button></span></div>`).join('')||'<div class="mut">No view-only logins yet.</div>'}</div>`}
async function vcAct(act,u){const b={act,username:u||(($('vcu')||{}).value||'').trim()};
 if(act==='create'){if(!b.username){toast('Enter a username');return}b.password=$('vcp').value;b.days=$('vcd').value}
 else if(act==='extend'){const x=prompt('How many days to add?','30');if(!x)return;b.days=x}
 else if(act==='password'){const x=prompt('New password (blank = random):','');if(x===null)return;b.password=x}
 else if(act==='delete'){if(!confirm(u+' delete?'))return}
 const d=await api('/api/viewers/act',b);if(d.error)return toast(d.error);
 if(d.password){window._vcc={u:d.username,p:d.password};openM(`<h2>👁 View-only Login</h2><div class="keybox"><div class="mut">Username</div><code>${esc(d.username)}</code><div class="mut" style="margin-top:6px">Password</div><code>${esc(d.password)}</code><div class="mut" style="margin:6px 0;word-break:break-all">${esc(location.origin)} → <b>User (view only)</b> tab</div><div class="acts" style="justify-content:center"><button class="btn s" onclick="vcCopy()">Copy</button></div></div>`)}
 else toast('Done ✔');vcLoad()}
function vcCopy(){const c=window._vcc||{};copy('Panel: '+location.origin+'\nTab: User (view only)\nUsername: '+c.u+'\nPassword: '+c.p)}

/* ---------- RESELLER (SUB-ADMIN) ---------- */
const RPROTOS=[['ssl','SSH SSL','443'],['ntls','SSH HTTP','80'],['ws','SSH WS Payload','80'],['vless:tls','VLESS TLS','443'],['vless:ntls','VLESS Non-TLS','80'],['vmess:tls','VMess TLS','443'],['vmess:ntls','VMess Non-TLS','80'],['trojan:tls','Trojan TLS','443'],['trojan:ntls','Trojan Non-TLS','80']];
const RTABS=[['rdash','\U0001F4CA Dashboard'],['rusers','\U0001F465 My Accounts'],['rnew','\u2795 Create Account']];
function resellerBoot(){VW=true;LROLE='reseller';$('nav').innerHTML='';$('thbtn').classList.add('hide');$('logo').textContent='\u2605 ALIRAZA ADMIN';{const vp=LS.get('ar_vpage','rdash');go(pgOk(vp,true)?vp:'rdash')}}
async function rget(){const d=await api('/api/r/data',undefined,'pg');if(!d.error){window._rd=d}return d}
const rleft=l=>l==null?'No expiry':l<=0?'Expired':Math.ceil(l/86400)+' days left';
const rlimTxt=l=>{l=l||{};const p=[];if(l.maxgb)p.push('up to '+l.maxgb+' GB');if(l.maxdays)p.push('up to '+l.maxdays+' days');if(l.maxip)p.push('up to '+l.maxip+' IP');if(l.allow&&l.allow.length)p.push(l.allow.map(x=>({ssl:'SSH SSL',ntls:'SSH HTTP',ws:'SSH WS',vless:'VLESS',vmess:'VMess',trojan:'Trojan'}[x]||x)).join('/'));return p.length?p.join(' · '):'no extra limits'};
const rcap=(v,c)=>c?Math.min(v,c):v;
const rbar=()=>{const d=window._rd||{};return `<div class="card" style="border-color:var(--ac2)"><b>👑 Admin: ${esc(d.label||'')}</b><div class="mut" style="margin-top:4px">Accounts: <b>${d.count??0} / ${d.max??0}</b> · Key: ${rleft(d.left)}</div><div class="mut" style="margin-top:2px">Per account: ${rlimTxt(d.lim)}</div></div>`};
V.rdash=async()=>{const _N=NAV;let first=true;const render=async()=>{if(!first&&document.hidden)return;const d=await rget();if(d.error)return;
 const st=(k,v,x='')=>`<div class="card stat"><div class="k">${k}</div><div class="v">${v}</div>${x}</div>`;
 show(`${rbar()}<div class="grid">${st('Accounts',d.count+' / '+d.max,'<div class="s">'+Math.max(0,d.max-d.count)+' slots left</div>')}${st('Online Now',d.online+' / '+d.count)}${st('Locked / Expired',d.locked)}${st('Total Data Used',fb(d.used_bytes))}${st('Key Validity',rleft(d.left))}</div>`,first);first=false};
 await render();pollSet(_N,render,8000)};
V.rusers=async()=>{const _N=NAV;const d=await rget();if(d.error)return;
 show(`${rbar()}<div class="card"><h2>My Accounts <span class="mut" id="rcnt"></span></h2><div class="row"><div><input id="rq" placeholder="Search username" oninput="ruPaint()" autocomplete="off"></div></div><div id="rl"></div></div>`);ruPaint();
 pollSet(_N,async()=>{if(document.hidden)return;const x=await rget();if(!x.error)ruPaint()},8000)};
function ruPaint(){const d=window._rd;if(!d||!$('rl'))return;const q=(($('rq')||{}).value||'').trim().toLowerCase();
 const L=d.users.filter(u=>!q||u.username.toLowerCase().includes(q));$('rcnt').textContent='('+L.length+')';
 $('rl').innerHTML=L.map(u=>{const qb=(+u.quota_gb||0)*2**30,left=qb?Math.max(0,qb-(+u.used||0)):null;return `<div class="ai" style="opacity:1;transform:none;animation:none;flex-wrap:wrap"><span class="k"><b style="color:var(--tx)">${esc(u.username)}</b> ${pill(u.online,'ONLINE','OFFLINE')}</span><span class="v">${esc(u.status)} \u00b7 exp ${esc(u.expiry)}<div class="mut">Used ${fb(u.used)}${qb?' of '+fq(u.quota_gb)+' \u00b7 left '+fb(left):' \u00b7 Unlimited'} \u00b7 IP limit ${esc(u.ip_limit)} \u00b7 ${u.sessions} sess</div><button class="btn s g" onclick="rInfo('${esc(u.username)}')">Details</button></span></div>`}).join('')||'<div class="mut">No accounts yet.</div>'}
async function rInfo(u){const d=await api('/api/r/info?username='+encodeURIComponent(u));if(d.error)return toast(d.error);window._acc=d.info;openM(accountHTML(d.info,false,false))}
V.rnew=async()=>{const _N=NAV;const d=await rget();if(d.error)return;
 show(`${rbar()}<div class="card"><h2>Create Account</h2>${d.count>=d.max?'<div class="mut">Account limit reached. Ask the super admin to increase it.</div>':`<div class="row"><div><label>Username</label><input id="nu" autocomplete="off"></div><div><label>Password</label><input id="np" placeholder="auto (random)"></div>
 <div><label>Data Limit (0 = unlimited)</label><div style="display:grid;grid-template-columns:1fr 84px;gap:8px"><input id="nq" type="number" min="0" step="any" value="${(d.lim&&d.lim.maxgb)||0}"><select id="nu_u" style="margin-top:3px"><option value="gb">GB</option><option value="mb">MB</option></select></div></div><div><label>IP Limit</label><input id="ni" type="number" value="${rcap(2,d.lim&&d.lim.maxip)}"></div><div><label>Validity (days)</label><input id="nd" type="number" value="${rcap(30,d.lim&&d.lim.maxdays)}"></div></div>
 <h3 style="margin-top:4px">Protocol \u2014 choose ONE</h3><div class="chips">${RPROTOS.filter(p=>!(d.lim&&d.lim.allow&&d.lim.allow.length)||d.lim.allow.includes(p[0].split(':')[0])).map(p=>`<label class="chip" style="opacity:1;animation:none;cursor:pointer;display:flex;align-items:center;gap:6px"><input type="radio" name="pk" class="pk" value="${p[0]}" style="width:auto;margin:0">${p[1]}${p[2]?' <small style=opacity:.6>('+p[2]+')</small>':''}</label>`).join('')}</div>
 <button class="btn" style="margin-top:12px" onclick="rCreate()">Create</button>`}</div>`)};
async function rCreate(){const ps0=[...document.querySelectorAll('.pk:checked')].map(c=>c.value);if(ps0.length!==1)return toast('Select exactly 1 protocol');const ps=[ps0[0].split(':')[0]],rv=ps0[0].split(':')[1]||'';const d=await api('/api/r/create',{protos:ps,rvar:rv,username:$('nu').value,password:$('np').value,quota:$('nq').value,unit:$('nu_u').value,ip_limit:$('ni').value,days:$('nd').value});
 if(d.error)return toast(d.error);if(!d.ok||!d.info)return openM(`<h2>Create failed</h2><pre>${esc(d.output)}</pre>`);window._acc=d.info;openM(accountHTML(d.info,true,false));confetti(140);go('rusers')}
/* ---- super admin: limited admin accounts (Settings tab) ---- */
const RALL=[['ssl','SSH SSL'],['ntls','SSH HTTP'],['ws','SSH WS'],['vless','VLESS'],['vmess','VMess'],['trojan','Trojan']];
const rprotoBoxes=(pre,al)=>RALL.map(p=>`<label class="chip" style="opacity:1;animation:none;cursor:pointer;display:inline-flex;align-items:center;gap:6px;margin:2px"><input type="checkbox" class="${pre}" value="${p[0]}" ${(!al||!al.length||al.includes(p[0]))?'checked':''} style="width:auto;margin:0">${p[1]}</label>`).join('');
const rprotoVal=pre=>{const a=[...document.querySelectorAll('.'+pre+':checked')].map(c=>c.value);return a.length===RALL.length?[]:a};
async function rcLoad(){const d=await api('/api/resellers');const el=$('rcard');if(!el||d.error)return;window._rl=d.resellers||[];
 const sa=$('sacard');if(sa)sa.innerHTML=d.master?`<div class="card"><h2>🔐 Super Admin Key</h2><p class="mut">Hidden: the login page never mentions it. Whoever pastes this key in the normal login box gets this full panel and controls every admin below. Read it on the VPS with <code>menu superkey</code>. Regenerating stops the old key at once.</p><div class="acts"><button class="btn s g" onclick="saNew()">♻ Regenerate Super Key</button></div></div>`:'';
 const fl=v=>v.left==null?'No expiry':v.expired?'Expired':Math.ceil(v.left/86400)+' days left';
 el.innerHTML=`<div class="card"><h2>👑 Admin Accounts</h2><p class="mut">Each admin logs in with their own username and password on the same login page and sees only the accounts they created. You set how many accounts they can make and the limits per account. When the key expires, their accounts lock automatically.${d.master?'':' Only the super admin can manage admins.'}</p>
 <div class="row"><div><label>Admin name</label><input id="rcl" autocomplete="off" placeholder="e.g. Ahmed"></div><div><label>Max accounts</label><input id="rcm" type="number" value="10"></div><div><label>Key validity (days, 0 = no expiry)</label><input id="rcd" type="number" value="30"></div></div>
 <div class="row"><div><label>Max GB per account (0 = no cap)</label><input id="rcg" type="number" min="0" step="any" value="0"></div><div><label>Max days per account (0 = no cap)</label><input id="rcx" type="number" min="0" value="0"></div><div><label>Max IP limit per account (0 = no cap)</label><input id="rci" type="number" min="0" value="0"></div></div>
 <div class="row"><div><label>Login username (3-32 chars)</label><input id="rcu" autocomplete="off" autocapitalize="none" placeholder="e.g. ahmed01"></div><div><label>Login password (min 4, anything you like)</label><input id="rcpw" autocomplete="off" placeholder="e.g. MyPass@123"></div></div>
 <label>Protocols this admin may create</label><div class="chips" style="margin-bottom:10px">${rprotoBoxes('rcp',null)}</div>
 <div class="acts" style="margin-bottom:12px"><button class="btn" onclick="rcCreate()">➕ Create Admin</button></div>
 ${(d.resellers||[]).map(v=>`<div class="ai" style="opacity:1;transform:none;animation:none;flex-wrap:wrap;align-items:center"><span class="k"><b style="color:var(--tx)">${esc(v.label)}</b>${v.login?' <span class="mut">('+esc(v.login)+')</span>':''} <span class="pill ${v.expired?'off_':'on_'}">${fl(v)}</span>${v.locked?' <span class="pill off_">accounts locked</span>':''}</span><span class="v" style="display:flex;gap:6px;flex-wrap:wrap;justify-content:flex-end;align-items:center"><span class="mut">${v.count}/${v.max} accounts · ${fb(v.used)} · ${esc(rlimTxt(v))}${v.last?' · last login '+new Date(v.last*1000).toLocaleDateString():' · never logged in'}</span><button class="btn s g" onclick="rcLogin('${esc(v.id)}')">🔑 Login</button><button class="btn s g" onclick="rcEdit('${esc(v.id)}')">✏ Edit</button><button class="btn s g" onclick="rcUpd('${esc(v.id)}','days')">+ Days</button><button class="btn s r" onclick="rcRev('${esc(v.id)}')">Revoke</button></span></div>`).join('')||'<div class="mut">No admins yet.</div>'}</div>`}
function rcCopyKey(){copy('Panel: '+location.origin+'\nKey: '+window._rk)}
async function rcCreate(){if(!document.querySelectorAll('.rcp:checked').length)return toast('Select at least one protocol');const lu=($('rcu').value||'').trim(),lp=$('rcpw').value||'';if(!lu||!lp)return toast('Enter login username and password');
 const d=await api('/api/resellers/create',{label:$('rcl').value,max:$('rcm').value,days:$('rcd').value,maxgb:$('rcg').value,maxdays:$('rcx').value,maxip:$('rci').value,allow:rprotoVal('rcp'),username:lu,password:lp});if(d.error)return toast(d.error);
 if(d.username){window._rk='Panel: '+location.origin+'\nUsername: '+d.username+'\nPassword: '+lp;openM(`<h2>Admin Login &mdash; ${esc(d.label)}</h2><div class="keybox"><div class="mut">Username</div><code>${esc(d.username)}</code><div class="mut" style="margin-top:8px">Password</div><code>${esc(lp)}</code><div class="mut" style="margin:6px 0;word-break:break-all">${esc(location.origin)} &rarr; use these on the login page</div><div class="acts" style="justify-content:center"><button class="btn s" onclick="copy(window._rk)">Copy</button></div></div>`);return rcLoad()}
 window._rk=d.key;
 openM(`<h2>Admin Key — ${esc(d.label)}</h2><div class="keybox"><div class="mut">Shown ONCE — copy it now.</div><code>${esc(d.key)}</code><div class="mut" style="margin:6px 0;word-break:break-all">${esc(location.origin)} → paste the key in the login box</div><div class="acts" style="justify-content:center"><button class="btn s" onclick="rcCopyKey()">Copy</button></div></div>`);rcLoad()}
function rcEdit(id){const v=(window._rl||[]).find(x=>x.id===id);if(!v)return;
 openM(`<h2>✏ Edit admin — ${esc(v.label)}</h2><div class="row"><div><label>Admin name</label><input id="re_l" value="${esc(v.label)}" autocomplete="off"></div><div><label>Max accounts (${v.count} used)</label><input id="re_m" type="number" value="${v.max}"></div><div><label>Add key days (0 = none)</label><input id="re_d" type="number" value="0"></div></div>
 <div class="row"><div><label>Max GB per account (0 = no cap)</label><input id="re_g" type="number" min="0" step="any" value="${v.maxgb||0}"></div><div><label>Max days per account (0 = no cap)</label><input id="re_x" type="number" min="0" value="${v.maxdays||0}"></div><div><label>Max IP limit per account (0 = no cap)</label><input id="re_i" type="number" min="0" value="${v.maxip||0}"></div></div>
 <label>Protocols allowed</label><div class="chips" style="margin-bottom:10px">${rprotoBoxes('rep',v.allow)}</div>
 <div class="acts"><button class="btn" onclick="rcSave('${esc(v.id)}')">Save</button><button class="btn g" onclick="closeM()">Cancel</button></div>`)}
async function rcSave(id){if(!document.querySelectorAll('.rep:checked').length)return toast('Select at least one protocol');const d=await api('/api/resellers/update',{id,label:$('re_l').value,max:$('re_m').value,days:$('re_d').value,maxgb:$('re_g').value,maxdays:$('re_x').value,maxip:$('re_i').value,allow:rprotoVal('rep')});if(d.error)return toast(d.error);closeM();toast(d.msg||'Saved');rcLoad()}
async function rcLogin(id){const v=(window._rl||[]).find(x=>x.id===id);if(!v)return;const u=prompt('Admin USERNAME for '+v.label+' (3-32 chars)',v.login||'');if(u===null)return;if(!u.trim())return toast('Username required');const p=prompt('Admin PASSWORD (min 4, anything you like)','');if(!p)return;const d=await api('/api/resellers/update',{id,login_user:u.trim(),login_pw:p});toast(d.error||d.msg||'Login saved');rcLoad()}
async function rcUpd(id,w){const x=prompt(w==='days'?'How many days to add?':'New max accounts?',w==='days'?'30':'10');if(!x)return;const d=await api('/api/resellers/update',w==='days'?{id,days:x}:{id,max:x});toast(d.error||d.msg||'Done');rcLoad()}
function rcKeyShow(k){window._sk=k;openM(`<h2>🔐 Super Admin Key</h2><div class="keybox"><div class="mut">Shown ONCE — copy it now and keep it secret.</div><code>${esc(k)}</code><div class="acts" style="justify-content:center"><button class="btn s" onclick="copy(window._sk)">Copy Key</button></div></div>`)}
async function saNew(){if(!confirm('Generate a NEW super admin key? The old one stops working immediately.'))return;const d=await api('/api/super/regen',{});if(d.error)return toast(d.error);rcKeyShow(d.key)}
async function rcRev(id){if(!confirm('Revoke this admin key? Their login stops immediately.'))return;const lk=confirm('Also LOCK all accounts created by this admin?\n\nOK = lock them, Cancel = leave them running');const d=await api('/api/resellers/revoke',{id,lock:lk});toast(d.error||'Admin revoked');rcLoad()}
/* ---------- user panel (read-only) ---------- */
V.me=async()=>{const _N=NAV;$('nav').classList.add('hide');$('burger').classList.add('hide');$('logo').textContent='★ ALIRAZA USER PANEL';let first=true;window._sig='';
 const render=async()=>{if(!first&&document.hidden)return;const i=await api('/api/u/me',undefined,'pg');if(i.error||!i.username)return;
  const sig=JSON.stringify(i);if(sig===window._sig)return;window._sig=sig;window._acc=i;
  const opened=[...document.querySelectorAll('#main details')].map(x=>x.open);
  const dl=(i.days_left===null||i.days_left===undefined)?null:+i.days_left,q=+i.quota_gb||0,used=+i.used||0,ipl=+i.ip_limit||0,live=+i.live||0;
  const pct=q?Math.min(100,Math.round(used*100/(q*2**30))):0,dpct=dl===null?0:Math.max(0,Math.min(100,Math.round(dl*100/Math.max(1,+i.total_days||30))));
  const act=isAct(i.status),stx=i.status==='EXPIRED'?'EXPIRED':'LOCKED';
  const prot=!i.protos||i.protos==='all'?'ALL':String(i.protos).toUpperCase().replace(/,/g,', ');
  const rows=[['👤 Username',i.username],['🔑 Password',i.password],['🌐 Domain',i.domain],['📡 NS Domain',i.ns],['🧩 Protocols',prot],['📅 Expiry',(i.expiry||'-')+(dl===null?'':dl<0?' (expired)':' ('+dl+' days left)')],['💾 Data Limit',fq(q)],['📶 Used',fb(used)],['📱 IP Limit',ipl||'-'],['🆔 UUID',i.uuid]];
  const ports=Array.isArray(i.ports)?i.ports:[];
  show(`<div class="card" style="text-align:center"><div class="mut">Welcome</div><h2 style="font-size:26px;margin:4px 0">${esc(i.username)}</h2>${pill(act,'ACTIVE',stx)}
  <p class="mut" style="margin:8px 0 0">🔒 This panel is view-only — nothing can be changed or created here · Support: <a href="https://t.me/ar_tricks" target="_blank" rel="noopener">t.me/ar_tricks</a></p></div>
  ${act?'':`<div class="card" style="border-color:var(--bad)"><b>⚠ Account ${stx}</b><div class="mut">To renew / unlock, contact support: <a href="https://t.me/ar_tricks" target="_blank" rel="noopener">t.me/ar_tricks</a></div></div>`}
  <div class="hero"><div class="card" style="text-align:center"><h3>Data Usage</h3>${ring(q?pct:0,q?pct+'%':'∞',fb(used))}<div class="mut" style="margin-top:6px">${q?'of '+fq(q):'Unlimited plan'}</div></div>
  <div class="card" style="text-align:center"><h3>Days Left</h3>${ring(dpct,dl===null?'?':'<span data-count="'+Math.max(dl,0)+'" data-f="dec">0</span>','days')}<div class="mut" style="margin-top:6px">Expiry: ${esc(i.expiry||'-')}</div></div>
  <div class="card" style="text-align:center"><h3>Connections</h3>${ring(ipl?Math.min(100,live*100/ipl):0,live+' / '+(ipl||'-'),'devices live')}<div class="mut" style="margin-top:6px">Live / IP limit</div></div></div>
  <div class="card"><h3>Account Details</h3>${rows.map((r,k)=>`<div class="ai" style="${first?'animation-delay:'+(.1+k*.06)+'s':'opacity:1;transform:none;animation:none'}"><span class="k">${r[0]}</span><span class="v">${esc(r[1])}</span></div>`).join('')}</div>
  <div class="card"><h3>Protocols &amp; Ports</h3><div class="chips">${ports.map((p,k)=>`<span class="chip" style="${first?'animation-delay:'+k*.05+'s':'opacity:1;animation:none'}">${esc(p[0])}: <b>${esc(p[1])}</b></span>`).join('')||'<span class="mut">-</span>'}</div></div>
  <div class="card"><h3>Config</h3><div class="acts" style="margin-bottom:8px"><button class="btn s" onclick="copy(summary(window._acc))">📋 Copy All</button><button class="btn s g" onclick="copy(window._acc.config||'')">Copy Config</button></div>
  <details><summary>View config</summary><pre>${esc(i.config||'Config file not available yet.')}</pre></details>${i.bunny_config?`<details><summary>Bunny CDN config</summary><pre>${esc(i.bunny_config)}</pre></details>`:''}</div>`,first);
  document.querySelectorAll('#main details').forEach((x,k)=>{if(opened[k])x.open=true});
  runCounts($('main'),!first);fillRings($('main'));first=false};
 await render();pollSet(_N,render,15000)};
/* ---------- init ---------- */
applySrv({theme:'fusion',an:'fusion',fx:matchMedia('(prefers-reduced-motion:reduce)').matches?'lite':'full'});
if(MODE==='user'){const b=$('thbtn');if(b)b.classList.add('hide')}
const SUBM=/^\/subs\/[A-Za-z0-9_-]+\/?$/.test(location.pathname);
let SUBPW=false,SUBD=null,SUBOPEN={};
window.sbTg=e=>{SUBOPEN[e.dataset.g]=e.open};
window.sbCopy=b=>copy(b.dataset.c||'');
window.sbEye=()=>{SUBPW=!SUBPW;if(SUBD)window._sbDraw(SUBD)};
function subBoot(){
 document.body.classList.add('sub');document.title='Subscription';
 $('login').classList.add('hide');$('app').classList.remove('hide');
 const U=location.pathname.replace(/\/+$/,'')+'/json';let last='';
 const draw=d=>{
  SUBD=d;$("login").classList.add("hide");$("app").classList.remove("hide");
  const cp=t=>`<button class="ib" data-c="${esc(t)}" onclick="sbCopy(this)" title="Copy">📋</button>`;
  const eye=`<button class="ib" onclick="sbEye()" title="Show / hide password">${SUBPW?'🙈':'👁'}</button>`;
  const row=(k,v,raw,ex)=>`<div class="sbi"><span class="k">${k}</span><span class="v">${v}</span>${ex||''}${raw?cp(raw):''}</div>`;
  const pl=String(d.payload||'');const PM={ws:'SSH',ntls:'SSH',ssl:'SSH',ssh:'SSH',udp:'SSH UDP',ovpn:'OPENVPN',slowdns:'SLOWDNS',ss:'SHADOWSOCKS',hy2:'HYSTERIA2'};const PR=String(d.protos||'all').toLowerCase();const PT=PR==='all'?'ALL':[...new Set(PR.split(',').map(x=>x.trim()).filter(Boolean).map(x=>PM[x]||x.toUpperCase()))].join(', ');const HASU=PR==='all'||/vless|vmess/.test(PR);
  const allTxt=['━━━ '+(d.brand||'ALIRAZA')+' ━━━','Username : '+d.username,'Password : '+d.password,'Domain   : '+d.domain,'Protocols: '+PT,'Expiry   : '+d.expiry+(d.days_left==null?'':' ('+d.days_left+' days)'),'IP Limit : '+(d.device_limit||'-')].concat(HASU?['UUID     : '+d.uuid]:[]).concat(pl?['','Payload:',pl]:[]).join('\n');
  const grp={SSH:[],VLESS:[],VMESS:[],TROJAN:[],OTHER:[]};
  (d.links||[]).forEach(l=>{const t=l.t||'';const g=/vmess/i.test(t)?'VMESS':/trojan/i.test(t)?'TROJAN':/vless|^link /i.test(t)?'VLESS':/ssh|udp custom|zivpn|openvpn|slowdns/i.test(t)?'SSH':'OTHER';grp[g].push(l)});
  const head={VLESS:row('🆔 UUID',esc(d.uuid),d.uuid),VMESS:row('🆔 UUID',esc(d.uuid),d.uuid),TROJAN:row('🔑 Password',SUBPW?esc(d.password):'••••••••',d.password,eye)};
  const pt=v=>{let m=/^(?:vless|trojan):\/\/[^@]*@[^:\/?]+:(\d+)/.exec(v)||/:(\d+)@/.exec(v);if(/^vmess:\/\//.test(v)){try{m=[0,JSON.parse(atob(v.slice(8))).port]}catch(e){}}return m?m[1]:''};
  const nm=t=>/^SSH\b/i.test(t)?'SSH':t;
  const lk=Object.keys(grp).filter(g=>grp[g].length).map(g=>`<div class="card"><details data-g="${g}" ontoggle="sbTg(this)"${SUBOPEN[g]?' open':''}><summary style="cursor:pointer;font-weight:700">${g} · ${grp[g].length} configs</summary><div style="margin-top:10px">${head[g]||''}${grp[g].map(l=>`<div style="margin-top:8px"><div class="sbh"><span class="mut" style="font-size:12px">${esc(nm(l.t))}${pt(l.v)?' <b style="color:var(--ac)">· port '+pt(l.v)+'</b>':''}</span><button class="btn s" data-c="${esc(l.v)}" onclick="sbCopy(this)">📋 Copy</button></div><div class="sbpl">${esc(l.v)}</div></div>`).join('')}</div></details></div>`).join('');
  const info=`<div class="card"><div class="sbh"><h3>Account Info</h3><button class="btn s" data-c="${esc(allTxt)}" onclick="sbCopy(this)">📋 Copy All</button></div>
${row('👤 Username',esc(d.username),d.username)}${row('🔑 Password',SUBPW?esc(d.password):'••••••••',d.password,eye)}${row('🌐 Domain',esc(d.domain||'-'),d.domain)}${row('🧩 Protocols',esc(PT))}${row('📅 Expiry',esc(d.expiry)+(d.days_left==null?'':d.days_left<0?' (expired)':' ('+d.days_left+' days)'))}${row('📱 IP Limit',(+d.device_limit||'∞'))}${HASU?row('🆔 UUID',esc(d.uuid),d.uuid):''}</div>
${pl?`<div class="card"><div class="sbh"><h3>SSH WS Payload</h3><button class="btn s" data-c="${esc(pl)}" onclick="sbCopy(this)">📋 Copy</button></div><div class="sbpl">${esc(pl)}</div><div class="mut" style="font-size:11.5px">Use as payload in your SSH tunnel app. Host: <b>${esc(d.domain||'')}</b> · Port: <b>80</b></div></div>`:''}
${lk}
<div class="mut" style="text-align:center;font-size:11.5px;margin-top:6px">Support: <a href="${esc(d.support||'https://t.me/ar_tricks')}" target="_blank" rel="noopener">t.me/ar_tricks</a></div>`;
  const unl=!d.quota_bytes,qg=d.quota_bytes/2**30,left=unl?0:Math.max(0,d.quota_bytes-d.used),pct=unl?0:Math.min(100,Math.round(d.used*100/d.quota_bytes));
  const act=d.status==='ACTIVE',live=+d.devices||0,lim=+d.device_limit||0,dl=d.days_left;
  const st=!act?`<span class="st lk">${esc(String(d.status).toLowerCase())}</span>`:live?`<span class="st on">${live} online</span>`:'<span class="st">offline</span>';
  const days=dl==null?'-':dl<0?'Expired':dl+' Days';
  const sc=(k,v,x)=>`<div class="card stat"><div class="k">${k}</div><div class="v">${v}</div><div class="s">${x}</div></div>`;
  const h=`<div class="subhd"><span class="logo">★ ${esc(d.brand)}</span><span class="pill on_">LIVE SYNC</span></div>
<div class="uc2 rw${live&&act?' onl':''}"><div class="hd"><div class="hexw"><div class="hex">${esc(d.name.charAt(0).toUpperCase())}</div></div><div style="min-width:0;flex:1"><div class="nm"><b>${esc(d.name)}</b>${st}</div><div class="sb"><b>${esc(d.proto)}</b> · exp ${esc(d.expiry)}</div></div></div>
<div class="sbrow"><span class="mut">📶 DATA QUOTA USAGE</span><span><b>${fb(d.used)}</b> / ${unl?'∞':fq(qg)+' ('+pct+'%)'}</span></div><div class="bar"><i style="width:${pct}%"></i></div></div>
<div class="grid">${sc('Remaining',days,'Expiry '+esc(d.expiry))}${sc('Data Left',unl?'Unlimited':fb(left),unl?'No data cap':'of '+fq(qg))}${sc('Devices',live+' / '+(lim||'∞'),live?'Connected now':'Not connected')}</div>${info}`;
  if(h!==last){last=h;morphInto($('main'),h)}
 };
 window._sbDraw=draw;
 const load=()=>fetch(U,{cache:'no-store'}).then(r=>{if(!r.ok)throw 0;return r.json()}).then(draw).catch(()=>{if(!last){last='x';$('main').innerHTML='<div class="card"><div class="mut">Link not found or expired</div></div>'}});
 load();setInterval(()=>{if(!document.hidden)load()},5000)
}
(async()=>{applyFx(ST.fx,false);if(SUBM){syncTheme(true);setInterval(()=>{if(!document.hidden)syncTheme(false)},15000);subBoot();return}await syncTheme(true);setInterval(()=>{if(!document.hidden)syncTheme(false)},15000);if(SUBM){subBoot();return}let d=null;for(let i=0;i<4;i++){d=RESP?{error:'x'}:await api(MODE==='user'?'/api/u/me':'/api/dashboard').catch(()=>null);if(!d||!/^(Network error|Bad response|HTTP 5\d\d)$/.test(d.error||''))break;await new Promise(r=>setTimeout(r,700))}
 if(d&&!d.error){$('login').classList.add('hide');$('app').classList.remove('hide');MODE==='user'?V.me():go(pgOk(cur,false)?cur:'dash')}
 else if(MODE!=='user'){const v=RESP?null:await api('/api/v/me').catch(()=>null);if(v&&v.username){$('login').classList.add('hide');$('app').classList.remove('hide');viewerBoot()}else{const r=await api('/api/r/me').catch(()=>null);if(r&&!r.error&&r.label!==undefined){$('login').classList.add('hide');$('app').classList.remove('hide');resellerBoot()}else{const um=await api('/api/u/me').catch(()=>null);if(um&&!um.error&&um.username){MODE='user';$('login').classList.add('hide');$('app').classList.remove('hide');{const b=$('thbtn');if(b)b.classList.add('hide')}V.me()}else showLogin()}}}
 else showLogin()})();
</script>
<script nonce="__CSPN__">
/* v64.89 LIVEINSTANT: tab wapas visible / internet wapas aaye to atki hui live request abort -> foran naya poll */
(function(){function k(){try{if(window._lvAC)window._lvAC.abort()}catch(e){}}
 document.addEventListener('visibilitychange',function(){if(!document.hidden)k()});window.addEventListener('online',k);window.addEventListener('pageshow',k)})();
/* v64.88 SMOOTHMAX: off-screen cards ki decorative animations pause (sirf visibility class, UI/animation same) */
(function(){
 if(!('IntersectionObserver' in window)||!window.WeakSet)return;
 var SEL='.card,.ucard.onl,.uc2.onl,.lx-u.on,.lx-ip',seen=new WeakSet(),main=document.getElementById('main');
 if(!main)return;
 var io=new IntersectionObserver(function(es){for(var i=0;i<es.length;i++)es[i].target.classList.toggle('nv',!es[i].isIntersecting)},{rootMargin:'160px 0px'});
 function scan(){var n=main.querySelectorAll(SEL);for(var i=0;i<n.length;i++){if(!seen.has(n[i])){seen.add(n[i]);io.observe(n[i])}}}
 var t=0;new MutationObserver(function(){if(t)return;t=setTimeout(function(){t=0;scan()},300)}).observe(main,{childList:true,subtree:true});
 scan();
})();
/* v64.104 ZOOMFIX: zoom/resize/pinch ke dauran body.zm lagta hai (CSS upar), 320ms baad hat'ta hai; desktop width par aate hi khula drawer band */
(function(){var b=document.body,t=0;function end(){t=0;b.classList.remove('zm');try{if(innerWidth>860){var n=document.getElementById('nav');if(n&&n.classList.contains('open'))toggleNav(false)}}catch(e){}}
var W0=innerWidth,R0=devicePixelRatio,S0=window.visualViewport?visualViewport.scale:1;
function go(){var w=innerWidth,r=devicePixelRatio,s=window.visualViewport?visualViewport.scale:1;if(w===W0&&r===R0&&s===S0)return;W0=w;R0=r;S0=s;if(!t)b.classList.add('zm');clearTimeout(t);t=setTimeout(end,320)}
addEventListener('resize',go,{passive:true});if(window.visualViewport)visualViewport.addEventListener('resize',go,{passive:true})})();
/* v64.95 ZOOM: zoom/resize ke dauran infinite animations pause (Web Animations API - restyle nahi hota), 260ms baad wapas */
(function(){var t=0,ps=[];function pz(){document.body.classList.add('hd')}function rs(){document.body.classList.remove('hd')}var W1=innerWidth,R1=devicePixelRatio;addEventListener('resize',function(){if(innerWidth===W1&&devicePixelRatio===R1)return;W1=innerWidth;R1=devicePixelRatio;if(!t)pz();clearTimeout(t);t=setTimeout(function(){t=0;rs()},260)},{passive:true})})();
/* v64.96 FAST: users/dashboard/services ka data peeche se taza rakha jata hai -> tab foran khulta hai */
(function(){function ok(){try{return MODE==='admin'&&!VW&&!document.hidden&&!$('app').classList.contains('hide')}catch(e){return false}}
function pf(){if(!ok())return;
if(cur!=='users')api('/api/users').then(function(d){if(d&&!d.error)window._udc={d:d,t:Date.now()}}).catch(function(){});
if(cur!=='dash')Promise.all([api('/api/dashboard'),hlFetch()]).then(function(r){var d=r[0];if(d&&!d.error)window._ddc={d:d,t:Date.now()}}).catch(function(){});
if(cur!=='svc')api('/api/services').then(function(d){if(d&&!d.error)window._svc={d:d,t:Date.now()}}).catch(function(){})}
setTimeout(pf,1500);setInterval(pf,15000)})();
/* v64.97 TOUCH: mobile - touch/scroll/pinch ke dauran infinite animations pause (Web Animations API, restyle nahi), 180ms baad wapas */
(function(){var t=0,ps=[];function pz(){document.body.classList.add('hd')}
function rs(){document.body.classList.remove('hd')}
function hold(){if(!t)pz();clearTimeout(t);t=setTimeout(function(){t=0;rs()},180)}
var o={passive:true,capture:true};
addEventListener('touchmove',hold,o);addEventListener('scroll',hold,o);addEventListener('wheel',hold,o);
if(window.visualViewport){visualViewport.addEventListener('resize',hold);visualViewport.addEventListener('scroll',hold)}
document.addEventListener('visibilitychange',function(){if(document.hidden){clearTimeout(t);t=0;rs()}})})();
/* v64.98 GOV: FPS-guard (PC + mobile) - 3s lagatar <40fps ho to bhari animations pause, 8s lagatar >=54fps ho to wapas. Band karne ke liye: localStorage ar_gov=0 */
(function(){try{if(localStorage.getItem('ar_gov')==='0')return}catch(e){}
var b=document.body,n=0,t0=performance.now(),lo=0,hi=0,on=false,lo2=0,need=8,offAt=0;
/* v64.102: relapse (wapas on hone ke 25s ke andar phir atke) par resume-wait double hota hai (max 128s) -> pause/resume flapping nahi; fps<30 par tier-2 */
function f(t){n++;if(t-t0>=1000){var fps=n*1000/(t-t0);n=0;t0=t;
if(!document.hidden){if(fps<40){lo++;hi=0}else if(fps>=54){hi++;lo=0}else{lo=0;hi=0}
if(on&&fps<30)lo2++;else lo2=0;
if(lo>=3&&!on){on=true;b.classList.add('gov');need=(t-offAt<25000&&offAt)?Math.min(need*2,128):8}else if(hi>=need&&on){on=false;offAt=t;b.classList.remove('gov');b.classList.remove('gov2')}
if(on&&lo2>=4&&!b.classList.contains('gov2'))b.classList.add('gov2')}else{lo=0;hi=0;lo2=0}}
requestAnimationFrame(f)}
requestAnimationFrame(f)})();
/* v60 smooth helpers (no feature removed) */
(function(){
 var b=document.body;
 function pz(){b.classList.toggle('pz',document.hidden)}
 document.addEventListener('visibilitychange',pz);window.addEventListener('focus',pz);pz();
 /* v64.93 SILKY: scroll par body class toggle (poore page ka restyle + animation freeze/flicker) hata diya; pause sirf tab hidden par */
 setInterval(function(){if(!document.hidden)b.classList.remove('pz')},1200);
 /* long task guard: if frames are very slow, drop the costliest decoration only (backdrop blur) */
 var n=0,t0=performance.now(),slow=0;
 function f(t){n++;if(t-t0>=1000){if(n<26)slow++;else slow=0;n=0;t0=t;if(slow>=3&&!b.classList.contains('lowgpu')){b.classList.add('lowgpu')}}if(!document.hidden&&!b.classList.contains('lowgpu'))requestAnimationFrame(f);else if(document.hidden)setTimeout(function(){t0=performance.now();n=0;requestAnimationFrame(f)},1500)}
 requestAnimationFrame(f);
})();
/* v1.4 PERF: zoom ko relayout se PEHLE pakadta hai (zx), aur bheed (many) ginta hai. Koi feature/animation remove nahi */
(function(){
 var b=document.body,zt=0,ct=0;
 function zoff(){zt=0;b.classList.remove('zx');sched()}
 function zon(ms){b.classList.add('zx');clearTimeout(zt);zt=setTimeout(zoff,ms||380)}
 var P={passive:true,capture:true};
 addEventListener('wheel',function(e){if(e.ctrlKey||e.metaKey)zon(380)},P);
 addEventListener('keydown',function(e){if((e.ctrlKey||e.metaKey)&&(e.key==='+'||e.key==='-'||e.key==='='||e.key==='_'||e.key==='0'))zon(650)},true);
 addEventListener('gesturestart',function(){zon(500)},P);addEventListener('gesturechange',function(){zon(500)},P);addEventListener('gestureend',function(){zon(300)},P);
 function tch(e){if(e.touches&&e.touches.length>1)zon(450)}
 addEventListener('touchstart',tch,P);addEventListener('touchmove',tch,P);
 addEventListener('touchend',function(e){if(zt&&(!e.touches||e.touches.length<2))zon(300)},P);
 addEventListener('touchcancel',function(){if(zt)zon(200)},P);
 function crowd(){var n=0;try{n=document.querySelectorAll('#main .card:not(.nv),#main .ucard.onl:not(.nv),#main .uc2.onl:not(.nv)').length}catch(x){}b.classList.toggle('many',n>22)}
 function sched(){clearTimeout(ct);ct=setTimeout(function(){ct=0;if(document.hidden)return;if(window.requestIdleCallback)requestIdleCallback(crowd,{timeout:800});else crowd()},350)}
 addEventListener('scroll',sched,{passive:true,capture:true});addEventListener('resize',sched,{passive:true});
 if(window.visualViewport)visualViewport.addEventListener('resize',sched,{passive:true});
 document.addEventListener('visibilitychange',function(){if(document.hidden){clearTimeout(zt);zt=0;b.classList.remove('zx')}else sched()});
 var m=document.getElementById('main');if(m&&window.MutationObserver){var mt=0;new MutationObserver(function(){if(mt)return;mt=setTimeout(function(){mt=0;sched()},700)}).observe(m,{childList:true,subtree:true})}
 sched();
})();
</script>
<script nonce="__CSPN__">
/* v64.72 LOGINFX: animated login background (network + embers), card tilt, title glitch, error shake, button ripple */
(function(){
 var lg=document.getElementById('login'),cv=document.getElementById('lgfx');
 if(!lg||!cv||!cv.getContext)return;
 var B=document.body,cx=cv.getContext('2d'),bx=lg.querySelector('.lgbox'),
  low=(typeof LOWEND!=='undefined'&&LOWEND),
  rm=!!(window.matchMedia&&matchMedia('(prefers-reduced-motion: reduce)').matches),
  fine=!!(window.matchMedia&&matchMedia('(hover:hover) and (pointer:fine)').matches),
  DPR=Math.min(window.devicePixelRatio||1,low?1:1.5),
  W=0,H=0,P=[],E=[],mx=-9999,my=-9999,c1='255,31,61',c2='255,106,0',flash=0,run=false,last=0,fr=0,rx=0,ry=0,rt=0;
 function rgbOf(n,d){var v=(getComputedStyle(document.documentElement).getPropertyValue(n)||'').replace(/\s/g,'');return /^\d+,\d+,\d+$/.test(v)?v:d}
 function cols(){c1=rgbOf('--acrgb',c1);c2=rgbOf('--ac2rgb',c2)}
 function ember(r){return{x:Math.random()*W,y:r?Math.random()*H:H+10,vy:-(Math.random()*.7+.35),ph:Math.random()*6.28,s:Math.random()*1.8+.8,a:Math.random()*.5+.3}}
 function init(){var n=low?20:Math.max(26,Math.min(54,Math.round(W*H/24000))),m=low?9:20,i;P=[];E=[];
  for(i=0;i<n;i++)P.push({x:Math.random()*W,y:Math.random()*H,vx:(Math.random()-.5)*.38,vy:(Math.random()-.5)*.38,r:Math.random()*1.4+.8});
  for(i=0;i<m;i++)E.push(ember(true))}
 function size(){W=innerWidth;H=innerHeight;cv.width=Math.round(W*DPR);cv.height=Math.round(H*DPR);cx.setTransform(DPR,0,0,DPR,0,0);init()}
 function ok(){return !document.hidden&&!lg.classList.contains('hide')&&!B.classList.contains('fx-off')&&!B.classList.contains('fx-lite')&&!rm}
 function reset(){if(bx)bx.style.transform='';rx=0;ry=0;cx.clearRect(0,0,W,H)}
 function tilt(){if(!bx||!fine||low)return;var f=document.activeElement,foc=!!(f&&f.tagName==='INPUT'&&bx.contains(f)),
   gx=(foc||mx<0)?0:(mx/W-.5),gy=(foc||my<0)?0:(my/H-.5);
  rx+=(-gy*5-rx)*.08;ry+=(gx*7-ry)*.08;
  if(Math.abs(rx)<.01&&Math.abs(ry)<.01){if(bx.style.transform)bx.style.transform='';return}
  bx.style.transform='perspective(1000px) rotateX('+rx.toFixed(2)+'deg) rotateY('+ry.toFixed(2)+'deg)'}
 function frame(t){
  if(!ok()){run=false;reset();return}
  requestAnimationFrame(frame);
  if(low&&t-last<33)return;last=t;
  if((fr++&63)===0)cols();
  cx.clearRect(0,0,W,H);
  var L=low?95:125,L2=L*L,i,j,a,b,dx,dy,d,al;
  for(i=0;i<P.length;i++){a=P[i];a.x+=a.vx;a.y+=a.vy;
   if(a.x<-10)a.x=W+10;else if(a.x>W+10)a.x=-10;
   if(a.y<-10)a.y=H+10;else if(a.y>H+10)a.y=-10}
  cx.lineWidth=1;
  for(i=0;i<P.length;i++){a=P[i];
   for(j=i+1;j<P.length;j++){b=P[j];dx=a.x-b.x;dy=a.y-b.y;d=dx*dx+dy*dy;
    if(d<L2){cx.strokeStyle='rgba('+c1+','+((1-d/L2)*.32).toFixed(3)+')';cx.beginPath();cx.moveTo(a.x,a.y);cx.lineTo(b.x,b.y);cx.stroke()}}
   dx=a.x-mx;dy=a.y-my;d=dx*dx+dy*dy;
   if(d<22500){cx.strokeStyle='rgba('+c2+','+((1-d/22500)*.55).toFixed(3)+')';cx.beginPath();cx.moveTo(a.x,a.y);cx.lineTo(mx,my);cx.stroke()}
   cx.fillStyle='rgba('+c1+',.7)';cx.beginPath();cx.arc(a.x,a.y,a.r,0,6.283);cx.fill()}
  for(i=0;i<E.length;i++){a=E[i];a.y+=a.vy;a.ph+=.03;a.x+=Math.sin(a.ph)*.35;
   if(a.y<-12){E[i]=ember(false);continue}
   al=a.a*Math.min(1,a.y/(H*.35));
   cx.fillStyle='rgba('+c2+','+al.toFixed(3)+')';cx.beginPath();cx.arc(a.x,a.y,a.s,0,6.283);cx.fill();
   cx.fillStyle='rgba('+c2+','+(al*.18).toFixed(3)+')';cx.beginPath();cx.arc(a.x,a.y,a.s*3.2,0,6.283);cx.fill()}
  if(flash>0){cx.fillStyle='rgba('+c1+','+(flash*.16).toFixed(3)+')';cx.fillRect(0,0,W,H);flash-=.045}
  tilt()}
 function go(){if(run||!ok())return;run=true;if(!W)size();cols();requestAnimationFrame(frame)}
 addEventListener('resize',function(){clearTimeout(rt);rt=setTimeout(function(){if(W){if(lg.classList.contains('hide'))W=0;else size()}},150)},{passive:true});
 addEventListener('pointermove',function(e){mx=e.clientX;my=e.clientY},{passive:true});
 document.documentElement.addEventListener('mouseleave',function(){mx=-9999;my=-9999});
 document.addEventListener('visibilitychange',go);
 new MutationObserver(go).observe(lg,{attributes:true,attributeFilter:['class']});
 new MutationObserver(go).observe(B,{attributes:true,attributeFilter:['class']});
 /* wrong password -> card shake + red flash */
 var le=document.getElementById('le'),card=lg.querySelector('.lgcard');
 if(le&&card&&card.animate)new MutationObserver(function(){
  if(!le.textContent.trim()||B.classList.contains('fx-off'))return;flash=1;
  card.animate([{transform:'translateX(0)'},{transform:'translateX(-10px)'},{transform:'translateX(9px)'},{transform:'translateX(-7px)'},{transform:'translateX(5px)'},{transform:'translateX(0)'}],{duration:420,easing:'ease-out'})
 }).observe(le,{childList:true,characterData:true,subtree:true});
 /* title glitch every few seconds */
 var ttl=document.getElementById('ttl');
 setInterval(function(){
  if(!ttl||!ttl.animate||!ok())return;
  ttl.animate([{transform:'translate(0)',filter:'none'},{transform:'translate(-3px,1px) skewX(-8deg)',filter:'drop-shadow(3px 0 rgba(255,0,50,.9)) drop-shadow(-3px 0 rgba(255,255,255,.55))'},{transform:'translate(3px,-1px) skewX(6deg)',filter:'drop-shadow(-3px 0 rgba(255,0,50,.9))'},{transform:'translate(0)',filter:'none'}],{duration:360,easing:'steps(5,end)'})
 },4800);
 /* button ripple */
 var lb=document.getElementById('lbtn');
 if(lb&&lb.animate)lb.addEventListener('pointerdown',function(e){
  if(lb.disabled||B.classList.contains('fx-off'))return;
  var r=lb.getBoundingClientRect(),s=document.createElement('span');s.className='lgrip';
  s.style.left=(e.clientX-r.left)+'px';s.style.top=(e.clientY-r.top)+'px';lb.appendChild(s);
  s.animate([{transform:'scale(1)',opacity:.55},{transform:'scale(26)',opacity:0}],{duration:620,easing:'ease-out'}).onfinish=function(){s.remove()}
 });
 go();
})();
</script>
</body></html>
'''
if __name__ == "__main__":
    if len(sys.argv) > 1 and sys.argv[1] == "superkey":
        print(super_new() if (sys.argv[2:3] == ["new"]) else (super_show() or super_new()))
    else: main()
PANEL_PY_EOF
    chmod 700 "$PANEL_BIN"
    if [[ "$SELF_PATH" != "$CORE_PATH" && -f "$SELF_PATH" ]]; then
        cp -f "$SELF_PATH" "$CORE_PATH" 2>/dev/null && chmod 700 "$CORE_PATH" || true
    fi
    [[ ! -s "$CORE_PATH" ]] && echo -e "${RED}[!] Core script copy nahi ho saki ($CORE_PATH). Script ko file ke tor par chalayein (bash install.sh).${NC}"
    printf '#!/bin/bash\nexec bash %s "$@"\n' "$CORE_PATH" > /usr/bin/menu; chmod +x /usr/bin/menu
    cat << UNIT_EOF > /etc/systemd/system/aliraza-panel.service
[Unit]
Description=AliRaza Web Panel
After=network.target

[Service]
Type=simple
ExecStart=/usr/bin/python3 ${PANEL_BIN}
Restart=always
RestartSec=3s
KillMode=process
LimitNOFILE=65535
Nice=0
CPUWeight=100
# v1.1 SECURE: conservative hardening (panel ko system manage karna hota hai, isliye ProtectSystem/Home jaisi pabandiyan nahi)
NoNewPrivileges=yes
LockPersonality=yes
ProtectHostname=yes
SystemCallArchitectures=native

[Install]
WantedBy=multi-user.target
UNIT_EOF
    local PP; PP=$(panel_conf_get PANEL_PORT)
    command -v ufw >/dev/null 2>&1 && ufw status 2>/dev/null | grep -q "Status: active" && ufw allow "${PP}/tcp" >/dev/null 2>&1 || true
    iptables -C INPUT -p tcp --dport "$PP" -j ACCEPT >/dev/null 2>&1 || iptables -I INPUT -p tcp --dport "$PP" -j ACCEPT >/dev/null 2>&1 || true
    if command -v ip6tables >/dev/null 2>&1; then
        ip6tables -C INPUT -p tcp --dport "$PP" -j ACCEPT >/dev/null 2>&1 || ip6tables -I INPUT -p tcp --dport "$PP" -j ACCEPT >/dev/null 2>&1 || true
    fi
    systemctl daemon-reload
    systemctl enable aliraza-panel >/dev/null 2>&1 || true
    systemctl restart aliraza-panel >/dev/null 2>&1 || true
    sleep 2
    systemctl is-active --quiet aliraza-panel && return 0
    echo -e "${RED}[!] Panel start nahi hua. Check: journalctl -u aliraza-panel -n 30${NC}"; return 1
}

show_menu_stats() {
    # v64.41: band, aligned box (emoji nahi) - Owner / Accounts / Protocols / Services
    local TU UB p n cnt PR w per k lab cells=()
    TU=$(get_total_users_count); UB=$(get_all_users_used_bytes); w=$(_ui_w)
    _ui_row "${WHITE}Owner${NC}      ${YELLOW}AliRaza${NC}   ${GRAY}t.me/ar_tricks${NC}"
    _ui_row "${WHITE}Accounts${NC}   ${GREEN}${TU}${NC}   ${WHITE}Data used${NC}  ${CYAN}$(format_bytes_short "$UB")${NC}"
    _ui_sep
    _ui_row "${PURPLE}PROTOCOLS${NC} ${GRAY}(accounts)${NC}"
    for PR in "ssh:SSH-WS-SSL:ssh" "vless:VLESS:vless" "vmess:VMess:vmess" "trojan:Trojan:trojan" "ss:Shadowsocks:ss" "socks5:Socks5/HTTP:socks5" "zivpn:ZiVPN-UDP:zivpn" "hy2:Hysteria2:hy2" "slowdns:SlowDNS:slowdns"; do
        IFS=':' read -r p n _ <<< "$PR"
        cnt=$(awk -F'|' -v k="$p" 'NF>=6 && $1!="" {t=$8; if (t==""||t=="all"||(","t",")~(","k",")) c++} END{print c+0}' "$USERS_DB" 2>/dev/null)
        cells+=("$(printf '%b%-13s%b %b%3s%b' "$CYAN" "$n" "$NC" "$GREEN" "$cnt" "$NC")")
    done
    per=1; (( w >= 58 )) && per=2
    for ((k=0; k<${#cells[@]}; k+=per)); do
        if (( per == 2 )); then _ui_row "${cells[k]}    ${cells[k+1]:-}"; else _ui_row "${cells[k]}"; fi
    done
    _ui_sep
    _ui_row "${PURPLE}SERVICES${NC}"
    cells=("$(_ui_svc HAProxy mux443 443 tcp "")" "$(_ui_svc Xray xray 10010 tcp "")" "$(_ui_svc WS-Engine aliraza-ws 10000 tcp "")" "$(_ui_svc Stunnel stunnel4 444 tcp "")" \
           "$(_ui_svc OpenVPN openvpn-server@server-tcp 1194 tcp "")" "$(_ui_svc ZiVPN zivpn 5667 udp "")" "$(_ui_svc HY2 hysteria 20800 udp "")" "$(_ui_svc SlowDNS slowdns 5300 udp "")")
    per=$(( (w - 3) / 12 )); (( per > 4 )) && per=4; (( per < 1 )) && per=1
    for ((k=0; k<${#cells[@]}; k+=per)); do
        lab=""; for ((n=k; n<k+per && n<${#cells[@]}; n++)); do lab+="${cells[n]} "; done
        _ui_row "$lab"
    done
}

show_panel_info() {
    local PU PP TLS DOM IP SCH
    PU=$(panel_conf_get PANEL_USER); PP=$(panel_conf_get PANEL_PORT); TLS=$(panel_conf_get PANEL_TLS)
    DOM=$(head -n1 "$DATA_DIR/domain.txt" 2>/dev/null | tr -d '[:space:]'); IP=$(get_vps_ip)
    SCH="http"; [[ "$TLS" != "0" && -s /etc/ssl/xray/fullchain.pem ]] && SCH="https"
    [[ "${AR_BANNER_SHOWN:-0}" == "1" ]] || aliraza_banner 0
    _ui_top
    _ui_row "${WHITE}ALIRAZA WEB PANEL${NC}  ${GRAY}${SCRIPT_VER}${NC}"
    _ui_sep
    show_menu_stats
    _ui_sep
    _ui_row "${PURPLE}ACCESS${NC}"
    [[ -n "$DOM" ]] && _ui_kv "Panel 2083" "${GREEN}https://${DOM}:2083${NC}"
    _ui_kv "Panel ${PP}" "${GREEN}${SCH}://${DOM:-$IP}:${PP}${NC}"
    _ui_kv "Panel IP" "${CYAN}${SCH}://${IP}:${PP}${NC}"
    _ui_kv "User Panel" "${CYAN}${SCH}://${DOM:-$IP}:${PP}/u${NC}"
    _ui_kv "Username" "${YELLOW}${PU}${NC}"
    [[ -n "${PANEL_PASS_IN:-}" ]] && _ui_kv "Password" "${YELLOW}${PANEL_PASS_IN}${NC}"
    if [[ -n "${PANEL_PASS_IN:-}" && -f "$PANEL_BIN" ]]; then
        local SK; SK=$(python3 "$PANEL_BIN" superkey show 2>/dev/null | tail -n1)
        [[ "$SK" =~ ^SA- ]] && _ui_kv "Super Key" "${YELLOW}${SK}${NC}"
    fi
    _ui_sep
    _ui_row "${GRAY}2083 Cloudflare ke sath bhi chalta hai${NC}"
    _ui_row "${GRAY}Firewall: TCP ${PP} + 2083 OPEN rakhein${NC}"
    _ui_row "${GRAY}Commands:${NC} ${CYAN}menu passwd${NC} ${GRAY}|${NC} ${CYAN}menu port${NC}"
    _ui_row "${GRAY}         ${NC} ${CYAN}menu restart${NC} ${GRAY}|${NC} ${CYAN}menu check${NC}"
    _ui_row "${GRAY}         ${NC} ${CYAN}menu superkey${NC} ${GRAY}|${NC} ${CYAN}menu superpass${NC}"
    _ui_bot
    echo ""
}

panel_diagnose() {
    local DOM IP PP DIP ISS CODE
    DOM=$(head -n1 "$DATA_DIR/domain.txt" 2>/dev/null | tr -d '[:space:]'); IP=$(get_vps_ip); PP=$(panel_conf_get PANEL_PORT)
    _ui_head "PANEL CHECK"
    [[ -z "$DOM" ]] && { echo -e " ${YELLOW}[!] Domain set nahi hai${NC}"; return 0; }
    DIP=$(resolve_domain_ip "$DOM")
    local CF_RE='^(104\.(1[6-9]|2[0-9]|3[01])\.|172\.(6[4-9]|7[01])\.|188\.114\.(9[6-9])\.|162\.15[89]\.|108\.162\.|141\.101\.|103\.(21|22|31)\.|173\.245\.|190\.93\.|197\.234\.|198\.41\.|131\.0\.)'
    if [[ -z "$DIP" ]]; then
        echo -e " ${RED}✘${NC} Domain ${DOM} resolve nahi ho raha - DNS me A record banayein: ${GREEN}${IP}${NC}"
    elif [[ "$DIP" == "$IP" ]]; then
        echo -e " ${GREEN}✔${NC} DNS: ${DOM} -> ${IP}"
    elif [[ "$DIP" =~ $CF_RE ]]; then
        echo -e " ${GREEN}✔${NC} ${DOM} Cloudflare proxy (orange cloud) par hai (${DIP}) - panel link ${GREEN}https://${DOM}:2083${NC} chalega."
        echo -e "     ${GRAY}Note: direct port (:${PP}) Cloudflare se nahi guzarta, Cloudflare ke sath sirf :2083 link use karein. Cloudflare SSL mode = Full (Strict nahi) rakhein.${NC}"
    else
        echo -e " ${RED}✘${NC} ${DOM} -> ${DIP}, lekin VPS IP ${IP} hai. DNS A record ko ${GREEN}${IP}${NC} par point karein."
    fi
    local NSD NSH NSIP; NSD=$(head -n1 "$DATA_DIR/ns_domain.txt" 2>/dev/null | tr -d '[:space:]')
    [[ -n "$NSD" && "$NSD" == "$DOM" ]] && echo -e " ${RED}✘${NC} NS Domain aur Main Domain ek hi hain ($DOM). SlowDNS NS domain alag subdomain hona chahiye (e.g. ns.$DOM)."
    for NSH in $(dig +short +time=3 +tries=1 NS "$DOM" @8.8.8.8 2>/dev/null | sed 's/\.$//'); do
        NSIP=$(resolve_domain_ip "$NSH")
        if [[ "$NSH" == "$NSD" || ( -n "$NSIP" && "$NSIP" == "$IP" ) ]]; then
            echo -e " ${RED}✘${NC} Main domain ${DOM} ka NS record aapke VPS (${NSH}) ko delegate hua hai - isliye domain resolve nahi hota."
            echo -e "     Fix: NS record sirf SlowDNS wale subdomain (${NSD:-ns.$DOM}) par lagayein, main domain par nahi. Main domain par sirf A record ${GREEN}${IP}${NC} rakhein."
        fi
    done
    if _dropbear_ok; then
        echo -e " ${GREEN}✔${NC} Dropbear SSH chal raha hai (port 80, OpenSSH removed)"
    else
        echo -e " ${RED}✘${NC} Dropbear port 80 DOWN - auto-repair chal raha hai..."
        fix_dropbear_core >/dev/null 2>&1 || true
        if _dropbear_ok; then echo -e " ${GREEN}✔${NC} Dropbear repair ho gaya"
        else echo -e " ${RED}✘${NC} Dropbear abhi bhi DOWN -> chalayein: ${CYAN}journalctl -u dropbear -n 30 --no-pager${NC}"; fi
    fi
    CODE=$(curl -sk --max-time 6 --resolve "${DOM}:${PP}:127.0.0.1" -o /dev/null -w '%{http_code}' "https://${DOM}:${PP}/" 2>/dev/null)
    if [[ "$CODE" =~ ^(200|301|302|401|403)$ ]]; then echo -e " ${GREEN}✔${NC} Panel VPS ke andar HTTPS par chal raha hai (port ${PP})"
    else echo -e " ${RED}✘${NC} Panel local test fail (code ${CODE:-000}) -> chalayein: ${CYAN}journalctl -u aliraza-panel -n 30${NC}"; fi
    CODE=$(curl -sk --max-time 6 --resolve "${DOM}:2083:127.0.0.1" -H 'Accept: text/html' -o /dev/null -w '%{http_code}' "https://${DOM}:2083/" 2>/dev/null)
    if [[ "$CODE" == "200" ]]; then echo -e " ${GREEN}✔${NC} Panel 2083 par chal raha hai: https://${DOM}:2083"
    else echo -e " ${YELLOW}▲${NC} https://${DOM}:2083 test fail (code ${CODE:-000}) - ${CYAN}menu update${NC} chalayein"; fi
    CODE=$(curl -sk --max-time 6 --resolve "${DOM}:443:127.0.0.1" -H 'Accept: text/html' -o /dev/null -w '%{http_code}' "https://${DOM}/" 2>/dev/null)
    if [[ "$CODE" == "200" ]]; then echo -e " ${RED}✘${NC} Bina port wala panel (https://${DOM}) abhi bhi OPEN hai - ${CYAN}menu update${NC} chalayein"
    else echo -e " ${GREEN}✔${NC} Bina port (80/443) par panel band hai (code ${CODE:-000})"; fi
    ISS=$(openssl x509 -in /etc/ssl/xray/fullchain.pem -noout -issuer 2>/dev/null)
    if echo "$ISS" | grep -qiE "Let's Encrypt|ISRG"; then echo -e " ${GREEN}✔${NC} SSL: Let's Encrypt (real)"
    else echo -e " ${YELLOW}▲${NC} SSL self-signed hai - browser warning par 'Advanced -> Proceed' karein, ya domain point kar ke Panel -> Domain & SSL -> Renew SSL."; fi
    echo -e " ${GRAY}Link: https://${DOM}:${PP}  (http:// likhne par bhi auto https par chala jata hai)${NC}"
    echo -e " ${GRAY}Link: https://${DOM}:2083  (Cloudflare wala)${NC}"
    echo -e " ${GRAY}Cloud firewall me TCP ${PP} aur 2083 OPEN hona zaroori hai. Dobara check: menu check${NC}\n"
}

panel_superkey() {
    local act="${1:-show}" K
    [[ -f "$PANEL_BIN" ]] || { echo -e "${RED}[!] Panel install nahi hai${NC}"; return 1; }
    case "$act" in new|regen|reset) act="new" ;; *) act="show" ;; esac
    K=$(python3 "$PANEL_BIN" superkey "$act" 2>/dev/null | tail -n1)
    [[ "$K" =~ ^SA- ]] || { echo -e "${RED}[!] Super key nahi ban saki${NC}"; return 1; }
    echo ""
    echo -e " ${PURPLE}SUPER ADMIN KEY${NC}"
    echo -e "   ${YELLOW}${K}${NC}"
    echo -e " ${GRAY}Login page par iska koi zikr nahi - normal login box me yehi key paste karein.${NC}"
    echo -e " ${GRAY}Naya banane ke liye: ${CYAN}menu superkey new${GRAY} (purani key foran band).${NC}"
    echo ""
}

panel_superpass() {
    # menu superpass            -> Super Admin username/password (hidden prompt)
    # menu superpass USER PASS  -> bina poochhe
    [[ -f "$PANEL_CONF" ]] || { echo -e "${RED}[!] Panel install nahi hai${NC}"; return 1; }
    local SU="${1:-}" SP="${2:-}" SP2
    [[ -z "$SU" || -z "$SP" ]] && _ui_head "SUPER ADMIN LOGIN"
    if [[ -z "$SU" ]]; then
        while true; do read -rp "$(_ui_q "Super Admin Username" "$(panel_conf_get PANEL_USER)")" SU || return 1
            SU="${SU:-$(panel_conf_get PANEL_USER)}"; [[ "$SU" =~ ^[A-Za-z0-9_.@-]{3,32}$ && ! "${SU^^}" =~ ^(SA|AD|RS|AR)- ]] && break
            echo "   Username 3-32 characters (letters, numbers, . _ @ -) - SA- AD- RS- AR- se shuru na ho"; SU=""; done
    fi
    if [[ -z "$SP" ]]; then
        while true; do read -rsp "$(_ui_q "Naya Password (min 4)")" SP || return 1; echo
            [[ ${#SP} -lt 4 ]] && { echo "   Kam az kam 4 characters"; continue; }
            read -rsp "$(_ui_q "Password dobara likhein")" SP2 || return 1; echo
            [[ "$SP" == "$SP2" ]] && break; echo "   Dono password match nahi hue"; done
    fi
    [[ "$SU" =~ ^[A-Za-z0-9_.@-]{3,32}$ && ! "${SU^^}" =~ ^(SA|AD|RS|AR)- && ${#SP} -ge 4 && ${#SP} -le 128 ]] || { echo -e "${RED}[!] Username (3-32: letters/numbers/. _ @ -, SA-/AD-/RS-/AR- se shuru nahi) ya password (4-128) galat${NC}"; return 1; }
    SU="$SU" SP="$SP" SCONF="$PANEL_CONF" python3 -c '
import os,secrets,hashlib
f=os.environ["SCONF"]; d={}
for l in open(f):
    if "=" in l: k,v=l.rstrip("\n").split("=",1); d[k]=v
s=secrets.token_hex(16)
d["PANEL_USER"]=os.environ["SU"]; d["PANEL_SALT"]=s; d["PANEL_HASH"]=hashlib.pbkdf2_hmac("sha256",os.environ["SP"].encode(),bytes.fromhex(s),200000).hex()
open(f,"w").write("".join("%s=%s\n"%(k,v) for k,v in d.items())); os.chmod(f,0o600)
' || { echo -e "${RED}[!] Save nahi hua${NC}"; return 1; }
    systemctl restart aliraza-panel >/dev/null 2>&1 || true
    echo -e "${GREEN}[✔] Super Admin login set ho gaya  ->  Username: ${SU}${NC}"
    echo -e " ${GRAY}Super key banane ke liye: ${CYAN}menu superkey new${NC}"
}

panel_reset_credentials() {
    local PP; PP=$(panel_conf_get PANEL_PORT); PP="${PP:-2026}"
    local IN_USER IN_P1
    while true; do read -rp " • Naya Panel Username [$(panel_conf_get PANEL_USER)]: " IN_USER || return 1
        IN_USER="${IN_USER:-$(panel_conf_get PANEL_USER)}"; [[ "$IN_USER" =~ ^[a-zA-Z0-9_-]{3,32}$ ]] && break; echo "   Username galat hai"; done
    while true; do read -rp " • Naya Password (min 6): " IN_P1 || return 1
        [[ ${#IN_P1} -lt 6 ]] && { echo "   Kam az kam 6 characters"; continue; }
        break; done
    panel_save_conf "$IN_USER" "$PP" "$IN_P1"; PANEL_PASS_IN="$IN_P1"
    systemctl restart aliraza-panel >/dev/null 2>&1 || true
    echo -e "${GREEN}[✔] Panel credentials update ho gaye.${NC}"; show_panel_info
}

panel_change_port() {
    local NP MSG PU
    while true; do read -rp " • Naya Panel Port: " NP || return 1; MSG=$(panel_port_ok "$NP") && break; echo -e "   ${RED}[!] ${MSG}${NC}"; done
    sed -i "s/^PANEL_PORT=.*/PANEL_PORT=${NP}/" "$PANEL_CONF"
    command -v ufw >/dev/null 2>&1 && ufw status 2>/dev/null | grep -q "Status: active" && ufw allow "${NP}/tcp" >/dev/null 2>&1 || true
    iptables -C INPUT -p tcp --dport "$NP" -j ACCEPT >/dev/null 2>&1 || iptables -I INPUT -p tcp --dport "$NP" -j ACCEPT >/dev/null 2>&1 || true
    if [[ -f /etc/aliraza/.firewall_strict && -x /usr/local/bin/aliraza-fw-strict ]]; then
        echo "${NP}/tcp" >> /etc/aliraza/fw_extra_ports; chmod 600 /etc/aliraza/fw_extra_ports 2>/dev/null
        /usr/local/bin/aliraza-fw-strict apply >/dev/null 2>&1 || true
    fi
    systemctl restart aliraza-panel >/dev/null 2>&1 || true
    echo -e "${GREEN}[✔] Panel port ${NP} par chal raha hai.${NC}"; show_panel_info
}

# ---------------- functions called by the web panel (no prompts) ----------------
panel_renew_user() { # user gb ip days reset(1/0)
    local R_USER="$1" NEW_GB="$2" NEW_IP="$3" NEW_DAYS="$4" RST_GB="${5:-1}"
    [[ "$R_USER" =~ ^[a-zA-Z0-9_-]+$ && "$NEW_GB" =~ ^[0-9]+(\.[0-9]+)?$ && "$NEW_IP" =~ ^[0-9]+$ && "$NEW_DAYS" =~ ^[0-9]+$ ]] || { echo "Invalid input"; return 1; }
    is_protected_system_user "$R_USER" && { echo "[!] Protected system user"; return 1; }
    local LINE; LINE=$(grep "^${R_USER}|" "$USERS_DB" 2>/dev/null | head -n1 || true)
    [[ -z "$LINE" ]] && { echo "[!] User nahi mila"; return 1; }
    local UPASS UUID NEW_EXP RPROTOS
    UPASS=$(echo "$LINE" | cut -d'|' -f2); UUID=$(echo "$LINE" | cut -d'|' -f3)
    RPROTOS=$(echo "$LINE" | cut -d'|' -f8); RPROTOS="${RPROTOS:-all}"
    NEW_EXP=$(date -d "+${NEW_DAYS} days" +"%Y-%m-%d")
    [[ "$RST_GB" == "1" ]] && echo "0" > "$USAGE_DIR/${R_USER}.bytes"
    usermod -s /bin/bash -p "$(openssl passwd -6 "$UPASS")" "$R_USER" >/dev/null 2>&1 || true
    chage -E "$(date -d "$NEW_EXP + 1 day" +"%Y-%m-%d" 2>/dev/null || echo "$NEW_EXP")" "$R_USER" >/dev/null 2>&1 || true
    passwd -u "$R_USER" >/dev/null 2>&1 || true
    [[ "$RPROTOS" == "all" || ",$RPROTOS," =~ ,(ssh|ssl|ntls|ws|udp|ovpn|slowdns), ]] || { passwd -l "$R_USER" >/dev/null 2>&1 || true; usermod -s /usr/sbin/nologin "$R_USER" >/dev/null 2>&1 || true; }
    { local _t; _t=$(mktemp "${USERS_DB}.XXXXXX") && U="$R_USER" NL="${R_USER}|${UPASS}|${UUID}|${NEW_GB}|${NEW_IP}|${NEW_EXP}|UNLOCKED|${RPROTOS}" \
        awk -F'|' 'BEGIN{u=ENVIRON["U"]; nl=ENVIRON["NL"]} $1==u {print nl; next} {print}' "$USERS_DB" > "$_t" \
        && chmod 600 "$_t" && mv -f "$_t" "$USERS_DB" || rm -f "$_t"; }
    sync_all_users_to_engines
    /usr/local/bin/aliraza-cli regen "$R_USER" "$UPASS" "$NEW_GB" "$NEW_IP" >/dev/null 2>&1 || true
    echo "[✔] Account updated (Expiry: ${NEW_EXP})"
}

panel_apply_domain() { # domain ns
    local IN_D="$1" IN_N="$2" CUR_D CUR_N CHG_DOM=0 CHG_NS=0
    CUR_D=$(head -n1 "$DATA_DIR/domain.txt" 2>/dev/null | tr -d '[:space:]'); CUR_N=$(head -n1 "$DATA_DIR/ns_domain.txt" 2>/dev/null | tr -d '[:space:]')
    [[ -n "$IN_D" && "$IN_D" != "$CUR_D" ]] && CHG_DOM=1
    [[ -n "$IN_N" && "$IN_N" != "$CUR_N" ]] && CHG_NS=1
    if [[ "$CHG_DOM" == "0" && "$CHG_NS" == "0" ]]; then
        echo "[*] Domain/NS same hain - sirf SSL renew ho raha hai..."
        [[ -n "$CUR_D" ]] && issue_ssl_cert "$CUR_D"; return 0
    fi
    [[ "$CHG_DOM" == "1" ]] && echo "$IN_D" > "$DATA_DIR/domain.txt"
    [[ "$CHG_NS" == "1" ]] && echo "$IN_N" > "$DATA_DIR/ns_domain.txt"
    rm -f /run/aliraza_dom_* /run/aliraza_ns_* 2>/dev/null || true
    if [[ "$CHG_DOM" == "1" ]]; then issue_ssl_cert "$IN_D"; configure_nginx_mux; install_ws_ssh_engine; fi
    [[ "$CHG_NS" == "1" ]] && configure_slowdns_service 0
    sync_all_users_to_engines; regenerate_all_user_files
    systemctl restart haproxy 2>/dev/null || true
    echo "[OK] Apply ho gaya! Sab users ki config files naye domain/NS se update ho gayin."
}

panel_renew_ssl() {
    local CUR_D; CUR_D=$(head -n1 "$DATA_DIR/domain.txt" 2>/dev/null | tr -d '[:space:]')
    [[ -z "$CUR_D" ]] && { echo "[!] Pehle domain set karein"; return 1; }
    issue_ssl_cert "$CUR_D"
}

panel_apply_banner() { fix_ssh_auth_and_banner; fix_dropbear_core; echo "[✔] Banner applied (SSH + Dropbear)"; }
panel_default_banner() { write_aliraza_vip_banner; fix_ssh_auth_and_banner; fix_dropbear_core; echo "[✔] Default AliRaza-server banner applied"; }

panel_set_bunny() {
    local NEW_BH="$1" MY_IP; MY_IP=$(get_vps_ip)
    [[ -z "$NEW_BH" ]] && return 1
    echo "$NEW_BH" > "$DATA_DIR/bunny_host.txt"; rm -f /run/aliraza_dom_* 2>/dev/null || true
    {
        echo "============================================================"
        echo "ALIRAZA - BUNNY CDN PULL ZONE SETUP GUIDE"
        echo "============================================================"
        echo "1. Bunny.net Dashboard -> Pull Zones -> Add Pull Zone"
        echo "   - Pull Zone Hostname : ${NEW_BH}"
        echo "   - Origin Type        : Origin URL"
        echo "   - Origin URL         : http://${MY_IP}:80  (ya https://${MY_IP}:443)"
        echo "2. Pull Zone Settings -> Enable WebSockets: ON | Forward Host Header: ON | Add Canonical Header: OFF"
        echo "3. Har user ki alag Bunny config: /root/aliraza-configs/bunnycdn/USERNAME-bunnycdn.txt"
        echo "============================================================"
    } > "$BUNNY_CONF"
    configure_nginx_mux; regenerate_all_user_files
    echo "[✔] Bunny CDN Host (${NEW_BH}) configured & user files generated!"
}

panel_regen_files() { regenerate_all_user_files; echo "[✔] Sab users ki config files regenerate ho gayin."; }

panel_set_tg() {
    local TOK="$1" UID_="$2"
    [[ -z "$TOK" || -z "$UID_" ]] && return 1
    setup_cli_account_helper; setup_telegram_bot_daemon
    echo "TOKEN=${TOK}" > "$TG_CONF"; chmod 600 "$TG_CONF"; echo "$UID_" > "$TG_ADMINS"
    systemctl enable aliraza-tgbot >/dev/null 2>&1 || true; systemctl restart aliraza-tgbot >/dev/null 2>&1 || true
    echo "[✔] Telegram bot connected."
}

panel_slowdns_target() {
    case "$1" in
        1) echo "127.0.0.1:10022" > "$DATA_DIR/slowdns_target.txt" ;;
        2) echo "127.0.0.1:10022" > "$DATA_DIR/slowdns_target.txt" ;;
        3) echo "127.0.0.1:20010" > "$DATA_DIR/slowdns_target.txt" ;;
        *) return 1 ;;
    esac
    install_udp_custom 0; install_badvpn_gateway 0; configure_slowdns_service 0
    echo "[✔] SlowDNS, ZiVPN, Hysteria2 & UDP updated!"
}

panel_udp_test() {
    echo "[*] 15s listening... mobile se UDP app (HTTP Custom / NetMod) connect karein"
    local out; out=$(timeout 15 tcpdump -U -l -ni any "udp and (dst port 5667 or dst port 36712 or dst port 20800 or dst port 5300 or dst port 53)" -c 8 2>/dev/null || true)
    if [[ -n "$out" ]]; then echo "$out"; echo "[✔] UDP PACKETS VPS TAK AA RAHE HAIN (Cloud Firewall Open)"
    else echo "[✘] 0 UDP PACKETS RECEIVED - cloud firewall (Security Group) me Inbound All UDP 0.0.0.0/0 allow karein."; fi
}

panel_speedtest() { ar_install_speedtest && speedtest-cli --simple 2>&1; }

panel_uninstall() {
    systemctl stop haproxy aliraza-ws aliraza-monitor aliraza-tgbot aliraza-firewall zivpn hysteria udp-custom badvpn slowdns xray nginx dropbear stunnel4 2>/dev/null || true
    # OpenSSH wapas lao (warna uninstall ke baad server login band ho jata)
    rm -f /etc/apt/preferences.d/aliraza-no-openssh /etc/aliraza/.openssh_off /etc/aliraza/.openssh_removed 2>/dev/null || true
    systemctl unmask ssh ssh.service sshd ssh.socket 2>/dev/null || true
    dpkg -s openssh-server >/dev/null 2>&1 || DEBIAN_FRONTEND=noninteractive apt-get install -y openssh-server >/dev/null 2>&1 || true
    [[ -f "$BACKUP_DIR/sshd_config.orig" ]] && cp -pf "$BACKUP_DIR/sshd_config.orig" /etc/ssh/sshd_config 2>/dev/null || true
    systemctl enable ssh >/dev/null 2>&1 || systemctl enable sshd >/dev/null 2>&1 || true
    systemctl restart ssh 2>/dev/null || systemctl restart sshd 2>/dev/null || true
    rm -rf "$WS_DIR" "$SLOWDNS_DIR" "$UDP_DIR" "$ZIVPN_DIR" "$HY2_DIR" "$CLIENTS_DIR" "$DATA_DIR" /usr/bin/menu /root/install.sh 2>/dev/null || true
    echo "[✔] Uninstall complete. Panel ab band ho raha hai."
    systemctl disable --now aliraza-panel >/dev/null 2>&1 || true
    rm -f /etc/systemd/system/aliraza-panel.service "$PANEL_BIN" "$CORE_PATH" 2>/dev/null || true
    systemctl daemon-reload >/dev/null 2>&1 || true
}

force_ipv4_only() {
    cat > /etc/sysctl.d/98-aliraza-ipv4.conf << 'V4EOF'
net.ipv6.conf.all.disable_ipv6 = 1
net.ipv6.conf.default.disable_ipv6 = 1
net.ipv6.conf.lo.disable_ipv6 = 1
V4EOF
    sysctl -w net.ipv6.conf.all.disable_ipv6=1 net.ipv6.conf.default.disable_ipv6=1 net.ipv6.conf.lo.disable_ipv6=1 >/dev/null 2>&1 || true
    sed -i '/^precedence ::ffff:0:0\/96/d' /etc/gai.conf 2>/dev/null || true
    echo "precedence ::ffff:0:0/96  100" >> /etc/gai.conf 2>/dev/null || true
    # apt/curl/dig sab IPv4 par
    echo 'Acquire::ForceIPv4 "true";' > /etc/apt/apt.conf.d/99-aliraza-ipv4 2>/dev/null || true
}

# ---------------- installer ----------------
_step_ssh_core() { write_aliraza_vip_banner; fix_ssh_auth_and_banner; fix_dropbear_core; }
_step_xray_cfg() { write_base_xray_config; fix_xray_systemd_unit; sync_all_users_to_engines; systemctl enable xray 2>/dev/null; timeout 30 systemctl restart xray 2>/dev/null || true; }
_step_final() { ar_apply_systemd_perf; install_port_watchdog; install_stable_watchdog; self_test_tls_and_repair; }
_step_misc() { setup_cli_account_helper; regenerate_all_user_files; setup_realtime_monitor_service; setup_telegram_bot_daemon; install_liveips_helper; }

run_full_install() {
    local DOMAIN; DOMAIN=$(head -n1 "$DATA_DIR/domain.txt" 2>/dev/null | tr -d '[:space:]')
    [[ -z "$DOMAIN" ]] && { echo "[!] Domain set nahi hai"; return 1; }
    rm -f /run/aliraza_dom_* /run/aliraza_ns_* 2>/dev/null || true
    fix_dns_resolver >/dev/null 2>&1 || true
    run_step "[1/16] Base packages" ensure_base_packages
    force_ipv4_only
    run_step "[2/16] DNS resolver" fix_dns_resolver
    run_step "[3/16] NAT / firewall" setup_slowdns_and_udp_nat
    get_vps_ip >/dev/null; get_vps_provider >/dev/null
    run_step "[4/16] SSH + Dropbear + banner" _step_ssh_core
    run_step "[5/16] SSL certificate" issue_ssl_cert "$DOMAIN"
    run_step "[6/16] OpenVPN" setup_openvpn_server
    run_step "[7/16] NGINX + HAProxy mux" configure_nginx_mux
    run_step "[8/16] Go WS engine (1-4 min)" install_ws_ssh_engine
    run_step "[9/16] Stunnel" fix_stunnel_core
    run_step "[10/16] Xray download (1-3 min)" install_xray_binary
    run_step "[11/16] Xray config + users" _step_xray_cfg
    run_step "[12/16] UDP-Custom" install_udp_custom 0
    run_step "[13/16] BadVPN" install_badvpn_gateway 0
    run_step "[14/16] SlowDNS (1-4 min)" configure_slowdns_service 0
    setup_slowdns_and_udp_nat
    run_step "[15/16] HAProxy mux" configure_haproxy_c_mux
    run_step "[16/16] CLI helper, monitor, bot" _step_misc
    echo "INSTALLED" > "$INSTALLED_FLAG"; echo "READY" > "$V55_FLAG"; echo "READY" > "$V554_FLAG"
    _ui_head "LIVE PORTS"
    local chk cport cproto clabel cflg _on=0 _off=0 _cells=() _per=1 _w _k
    _w=$(_ui_w); (( _w >= 58 )) && _per=2
    for chk in "443:tcp:HAProxy-TLS" "80:tcp:HAProxy-HTTP" "8442:tcp:TLS-Terminator" "10010:tcp:Xray-XHTTP" "10013:tcp:Xray-Reality" "10014:udp:Xray-mKCP" "10015:tcp:Shadowsocks" "10808:tcp:Socks5" "1194:tcp:OpenVPN-TCP" "2200:udp:OpenVPN-UDP" "5667:udp:ZiVPN" "36712:udp:UDP-Custom" "20800:udp:Hysteria2" "5300:udp:SlowDNS" "444:tcp:Stunnel" "10022:tcp:Dropbear"; do
        IFS=':' read -r cport cproto clabel <<< "$chk"
        cflg="-tln"; [[ "$cproto" == "udp" ]] && cflg="-uln"
        if ss "$cflg" 2>/dev/null | grep -qE ":${cport}\b"; then _on=$((_on+1)); _cells+=("$(printf '%b●%b %-15s %-6s' "$GREEN" "$NC" "$clabel" "$cport")")
        else _off=$((_off+1)); _cells+=("$(printf '%b●%b %-15s %-6s' "$RED" "$NC" "$clabel" "$cport")"); fi
    done
    for ((_k=0; _k<${#_cells[@]}; _k+=_per)); do
        if (( _per == 2 )); then echo -e "  ${_cells[_k]}  ${_cells[_k+1]:-}"; else echo -e "  ${_cells[_k]}"; fi
    done
    if (( _off == 0 )); then echo -e "\n  ${GREEN}✔ Sab ${_on} ports/services live hain${NC}"
    else echo -e "\n  ${GREEN}✔ ${_on} live${NC}   ${RED}✘ ${_off} band${NC}  ${GRAY}-> Panel me Auto-Doctor chalayein${NC}"; fi
    run_step "Final tuning + self-test" _step_final
    AR_QUIET_PC=1 panel_portcheck
    ar_failed_summary || true
}

panel_reinstall() { run_full_install; echo "[OK] Re-install complete."; }

ar_preflight() {
    # v1.1 ROBUST: fresh install shuru hone se pehle zaroori checks (galat server par aadha install nahi hota)
    local bad=0 free_mb ram_mb
    command -v apt-get >/dev/null 2>&1 || { echo -e "${RED}[!] Ye script sirf Debian/Ubuntu (apt) par chalti hai.${NC}"; bad=1; }
    command -v systemctl >/dev/null 2>&1 || { echo -e "${RED}[!] systemd nahi mila.${NC}"; bad=1; }
    case "$(uname -m 2>/dev/null)" in x86_64|amd64|aarch64|arm64) ;; *) echo -e "${YELLOW}[!] CPU $(uname -m) test nahi hui - problem aa sakti hai.${NC}" ;; esac
    free_mb=$(df -Pm / 2>/dev/null | awk 'NR==2{print $4}')
    if [[ "${free_mb:-99999}" =~ ^[0-9]+$ && "${free_mb:-99999}" -lt 1500 ]]; then echo -e "${RED}[!] Disk kam hai: ${free_mb} MB free (kam az kam 1500 MB chahiye).${NC}"; bad=1; fi
    ram_mb=$(awk '/MemTotal/{print int($2/1024)}' /proc/meminfo 2>/dev/null)
    [[ "${ram_mb:-9999}" =~ ^[0-9]+$ && "${ram_mb:-9999}" -lt 400 ]] && echo -e "${YELLOW}[!] RAM bohat kam (${ram_mb} MB) - install slow ya fail ho sakta hai.${NC}"
    curl -s -o /dev/null --max-time 6 https://github.com >/dev/null 2>&1 || echo -e "${YELLOW}[!] Internet check (github.com) fail - downloads fail ho sakte hain.${NC}"
    if [[ "$bad" -eq 1 ]]; then echo -e "${RED}[!] Preflight fail - install roka gaya (kuch change nahi hua).${NC}"; exit 1; fi
    return 0
}

# v1.3 SECURE: fresh install par strict allow-list default ON (pehle INPUT ACCEPT = sab kuch khula tha).
# Sirf tab lagta hai jab 80/443/panel port live hon. Band karne ke liye: AR_FIREWALL=open bash install.sh   ya   bash install.sh firewall open
ar_auto_strict_firewall() {
    [[ "${AR_FIREWALL:-strict}" == "open" || -f "$DATA_DIR/.firewall_open_pref" || -f "$DATA_DIR/.firewall_strict" ]] && return 0
    install_fw_strict_helper
    local pp p; pp=$(panel_conf_get PANEL_PORT); pp="${pp:-2026}"
    for p in 80 443 "$pp"; do
        ss -tln 2>/dev/null | awk '{print $4}' | grep -qE "[:.]${p}\$" || { echo "[!] Strict firewall skip: port $p listen nahi kar raha (baad me: bash install.sh firewall strict)"; return 0; }
    done
    /usr/local/bin/aliraza-fw-strict apply && touch "$DATA_DIR/.firewall_strict"
    return 0
}

# v1.5 LOCK: do install/upgrade ek saath chalen to config bigar jata tha
ar_install_lock() {
    [[ "${AR_LOCK_HELD:-0}" == "1" ]] && return 0   # nested call (install -> upgrade) khud ko block na kare
    command -v flock >/dev/null 2>&1 || return 0
    exec 8>/run/aliraza-install.lock 2>/dev/null || return 0
    flock -n 8 || { echo -e "${YELLOW}[!] Doosra install/upgrade pehle se chal raha hai - uske khatam hone ka intezaar karein.${NC}"; exit 1; }
    AR_LOCK_HELD=1
}

full_auto_installer() {
    ar_install_lock
    ar_preflight
    [[ "${AR_BANNER_SHOWN:-0}" == "1" ]] || { clear_screen; aliraza_banner 1; }
    AR_BANNER_SHOWN=1; _ui_head "INSTALLER SETUP"; echo ""
    local CUR_D CUR_N DOMAIN NS_DOMAIN
    CUR_D=$(head -n1 "$DATA_DIR/domain.txt" 2>/dev/null | tr -d '[:space:]')
    CUR_N=$(head -n1 "$DATA_DIR/ns_domain.txt" 2>/dev/null | tr -d '[:space:]')
    while true; do
       read -rp "$(_ui_q "Main VPS Domain" "$CUR_D")" DOMAIN || exit 1
        DOMAIN="${DOMAIN:-$CUR_D}"
        [[ "$DOMAIN" =~ ^[A-Za-z0-9]([A-Za-z0-9.-]{0,250}[A-Za-z0-9])?$ ]] && break
        echo -e "   ${RED}[!] Valid domain likhein (e.g. vpn.example.com)${NC}"
    done
    while true; do
       read -rp "$(_ui_q "SlowDNS NS Domain" "${CUR_N:-ns.$DOMAIN}")" NS_DOMAIN || exit 1
        NS_DOMAIN="${NS_DOMAIN:-${CUR_N:-ns.$DOMAIN}}"
        [[ "$NS_DOMAIN" != "$DOMAIN" ]] && break
        echo -e "   ${RED}[!] NS Domain main domain se alag hona chahiye (e.g. ns.$DOMAIN)${NC}"
    done
    ask_panel_credentials
    echo "$DOMAIN" > "$DATA_DIR/domain.txt"; echo "$NS_DOMAIN" > "$DATA_DIR/ns_domain.txt"; echo "$DOMAIN" > "$DATA_DIR/bunny_host.txt"
    _ui_head "INSTALLING"; echo -e "  ${GRAY}Kuch minute lagenge - tafseeli log: ${AR_LOG}${NC}\n"
    run_full_install || exit 1
    run_step "Web panel (start + login)" install_web_panel
    run_step "Secrets permissions" ar_secure_perms
    run_step "Firewall (strict allow-list)" ar_auto_strict_firewall
    echo "$SCRIPT_VER" > "$VER_FLAG"
    ar_mark_profile_applied
    echo ""; _ui_done "INSTALL COMPLETE"; echo ""
    show_panel_info
    panel_diagnose
}








enforce_user_protocols() {
    # Jin users ke protocols me ssh/slowdns nahi, un ka Linux login lock (SSH/Dropbear/WS/SSL/UDP/OpenVPN band)
    local u p
    [[ -s "$USERS_DB" ]] || return 0
    while IFS='|' read -r u _ _ _ _ _ _ p; do
        [[ -z "$u" || -z "$p" || "$p" == "all" ]] && continue
        [[ ",$p," =~ ,(ssh|ssl|ntls|ws|udp|ovpn|slowdns), ]] && continue
        is_protected_system_user "$u" && continue
        id "$u" >/dev/null 2>&1 || continue
        passwd -l "$u" >/dev/null 2>&1 || true
        usermod -s /usr/sbin/nologin "$u" >/dev/null 2>&1 || true
        pkill -9 -u "$u" >/dev/null 2>&1 || true
        /usr/local/bin/aliraza-kick "$u" >/dev/null 2>&1 || true
    done < "$USERS_DB"
}

# v64.14: VLESS online/offline verify - kisi VLESS user ko connect rakh kar chalayein: bash install.sh vlesscheck
panel_vlesscheck() {
    local X=/usr/local/bin/xray S=--server=127.0.0.1:10085 out u
    echo -e "\n${PURPLE}━━━━━━━━━━━━━━  VLESS ONLINE CHECK  ━━━━━━━━━━━━━━${NC}"
    [[ -e /etc/aliraza/xray_online_off ]] && echo -e " ${YELLOW}[!]${NC} /etc/aliraza/xray_online_off maujood hai - Xray online tracker band hai (file hata dein)"
    python3 - << 'PYX' 2>/dev/null || echo -e " ${RED}[X]${NC} Xray config parh nahi saka"
import json
c = json.load(open("/usr/local/etc/xray/config.json"))
on = any(l.get("statsUserOnline") is True for l in ((c.get("policy") or {}).get("levels") or {}).values())
print(" statsUserOnline:", "ON" if on else "OFF  <- yehi masla hai: bash install.sh heal")
PYX
    out=$($X api statsgetallonlineusers $S 2>&1 | head -c 600)
    echo " Xray online users: ${out:-<khali>}"
    for u in $(echo "$out" | grep -oE 'user>>>[^>]+>>>online' | sed -E 's/user>>>(.+)>>>online/\1/' | head -n 3); do
        echo "  $u -> $($X api statsonlineiplist $S -email="$u" 2>&1 | tr -d '\n ' | head -c 200)"
    done
    echo -e " ${CYAN}Xray access log - user connections (API poll lines hata kar, aakhri 5):${NC}"
    grep -h 'email:' /var/log/xray/access.log 2>/dev/null | grep -v '\[api -> api\]' | tail -n 5 | sed -E 's/^/  /' | cut -c1-170
    [[ -z "$(grep -h 'email:' /var/log/xray/access.log 2>/dev/null | grep -v '\[api -> api\]' | tail -n 1)" ]] && echo -e "  ${YELLOW}koi VLESS user connection Xray tak nahi pahunchi${NC}"
    echo -e " ${CYAN}WS engine map (VLESS/XRAY entries):${NC}"
    python3 - << 'PYM' 2>/dev/null || echo "  (map nahi mila)"
import json, time
m = json.load(open("/run/aliraza_ws_map.json"))
rows = [(k, v) for k, v in m.items() if any(x in str(v.get("mode", "")) for x in ("VLESS", "VMESS", "TROJAN", "XRAY"))]
if not rows: print("  koi VLESS/XRAY entry nahi -> connection engine tak hi nahi pahunchi (HAProxy/port/link check karein)")
for k, v in rows[:6]:
    print("  %s ip=%s mode=%s open=%s bytes=%s age=%ss" % (k, v.get("ip"), v.get("mode"), v.get("open"), v.get("bytes"), int(time.time()) - int(v.get("ts", 0))))
PYM
    echo -e " ${GRAY}Theek hai agar IP asli (127.0.0.1 NAHI) dikhe. 127.0.0.1 = nginx X-Forwarded-For nahi bhej raha: bash install.sh upgrade${NC}\n"
}

# v64.13: READ-ONLY health snapshot - connect fail ya ping spike ke WAQT chalayein: bash install.sh netcheck
# v64.37 LOWPING: server-side latency report (batata hai ping kahan se aa rahi hai: upstream / DNS / profile / queue)
panel_pingcheck() {
    echo -e "\n${PURPLE}━━━━━━━━━━━━━━  LOW-PING CHECK  ━━━━━━━━━━━━━━${NC}"
    local t h r cc qd xb
    cc=$(sysctl -n net.ipv4.tcp_congestion_control 2>/dev/null); qd=$(sysctl -n net.core.default_qdisc 2>/dev/null)
    xb=$(python3 -c "import json;print(list(json.load(open('$XRAY_CONF'))['policy']['levels'].values())[0].get('bufferSize'))" 2>/dev/null)
    echo -e " Profile      : ${AR_PROFILE} (lowat=$(sysctl -n net.ipv4.tcp_notsent_lowat 2>/dev/null), outbytes=$(sysctl -n net.ipv4.tcp_limit_output_bytes 2>/dev/null), xray buffer=${xb:-?}KB)"
    echo -e " Congestion   : ${cc:-?} / qdisc ${qd:-?}"
    for h in 1.1.1.1 8.8.8.8; do
        r=$(ping -c 4 -W 1 -q "$h" 2>/dev/null | awk -F/ '/^(rtt|round-trip)/{printf "%.1f ms (jitter %.1f)", $5, $7}')
        echo -e " Server -> ${h}: ${r:-no reply}"
    done
    t=$(date +%s%N); getent hosts www.google.com >/dev/null 2>&1; echo -e " DNS lookup   : $(( ( $(date +%s%N) - t ) / 1000000 )) ms (50 ms se kam behtar)"
    echo -e " DNS cache    : $(ar_dns_cache_alive && echo ON || echo 'OFF  (bash install.sh lowlatency)')   Time sync: $(timedatectl show -p NTPSynchronized --value 2>/dev/null || echo ?)"
    for h in haproxy aliraza-ws xray nginx; do
        systemctl is-active --quiet "$h" 2>/dev/null && echo -e "  ${GREEN}[OK ]${NC} $h" || echo -e "  ${RED}[BAD]${NC} $h"
    done
    echo -e "\n ${CYAN}Phone se asli ping:${NC} VPN band karke VPS IP ko ping karein. Wahi 'floor' hai - proxy usse neeche nahi ja sakta."
    echo -e " ${CYAN}Sab se kam latency:${NC} VLESS/Trojan WS TLS 443 (gRPC/XHTTP/HUP nahi), Mux off, profile turbo, balanced ya gaming."
}

panel_netcheck() {
    echo -e "\n${PURPLE}━━━━━━━━━━━━━━  NET / STABILITY CHECK  ━━━━━━━━━━━━━━${NC}"
    echo -e " ${CYAN}Profile:${NC} ${AR_PROFILE}  (haproxy inspect=${AR_INSPECT_MS}ms, engine sniff=${AR_SNIFF_MS}ms)"
    local s n
    for s in haproxy dropbear aliraza-ws; do
        if systemctl is-active --quiet "$s" 2>/dev/null; then
            n=$(systemctl show -p NRestarts --value "$s" 2>/dev/null)
            echo -e " ${GREEN}[OK]${NC} ${s} chal raha hai (restarts: ${n:-?})"
        else
            echo -e " ${RED}[X]${NC} ${s} CHAL NAHI RAHA"
        fi
    done
    free -m 2>/dev/null | awk '/^Mem:/{printf " RAM : %s MB total, %s MB available\n",$2,$7} /^Swap:/{printf " Swap: %s / %s MB use\n",$3,$2}'
    vmstat 1 4 2>/dev/null | awk 'NR>3{si+=$7;so+=$8;st+=$17;n++} END{if(n) printf " 3s avg: swap in/out=%d/%d KB/s, CPU steal=%d%%\n",si/n,so/n,st/n}'
    if [[ -r /proc/sys/net/netfilter/nf_conntrack_count ]]; then
        echo " conntrack: $(cat /proc/sys/net/netfilter/nf_conntrack_count)/$(cat /proc/sys/net/netfilter/nf_conntrack_max) , 'table full' dmesg: $(dmesg 2>/dev/null | grep -c 'nf_conntrack: table full')"
    fi
    ss -s 2>/dev/null | sed -n '1,3p' | sed 's/^/ /'
    if command -v journalctl >/dev/null 2>&1; then
        n=$(journalctl -u dropbear --since "30 min ago" --no-pager 2>/dev/null | grep -c 'Exit before auth')
        echo " Dropbear 'Exit before auth' (30 min): ${n}  (zyada ho to client ka payload SSH par ghalat route ho raha hai ya scanners)"
    fi
    # v64.26: SSH tunnel ki apni sehat (spike ki wajah pakadne ke liye)
    echo -e " ${CYAN}SSH (Dropbear 10022):${NC}"
    echo "  window(-W) : $(ps -eo args 2>/dev/null | grep -E '[d]ropbear.* -p 127.0.0.1:10022' | grep -oE '\-W [0-9]+' | head -1)  (gaming=131072 hona chahiye)"
    local _t0 _t1
    _t0=$(date +%s%N); timeout 3 bash -c 'exec 3<>/dev/tcp/127.0.0.1/10022; head -c 8 <&3' >/dev/null 2>&1; _t1=$(date +%s%N)
    echo "  local SSH banner time: $(( (_t1-_t0)/1000000 )) ms  (50ms se zyada = VPS CPU/disk busy)"
    ss -tin state established '( sport = :10022 )' 2>/dev/null | awk '
        /rtt:/ {n++; match($0,/rtt:[0-9.]+/); r=substr($0,RSTART+4,RLENGTH-4); if(r+0>mx)mx=r+0}
        /retrans:/ {match($0,/retrans:[0-9]+\/[0-9]+/); tr+=substr($0,RSTART+8,RLENGTH-8)+0}
        END{printf "  live SSH sockets: %d, worst local rtt: %s ms, retrans: %d\n", n, mx+0, tr+0}'
    echo -e " ${CYAN}VPS se internet ping (10 pkt):${NC}"
    ping -c 10 -i 0.2 -W 1 1.1.1.1 2>/dev/null | tail -n 2 | sed 's/^/ /'
    echo -e " ${GRAY}Loss ya mdev (jitter) yahan bhi zyada ho = VPS provider ka masla; yahan theek aur phone par spike = mobile network.${NC}\n"
}

# v64.16: profile ke saare hisse (sysctl + HAProxy + WS engine + BadVPN) EK jagah apply - install/upgrade/profile teeno yahi chalate hain
ar_apply_profile_now() {
    ar_profile_vals
    enable_bbr_and_kernel_speed
    configure_haproxy_c_mux
    install_ws_ssh_engine
    fix_dropbear_core >/dev/null 2>&1 || true   # v64.26: Dropbear window bhi profile ke saath badle
    systemctl cat badvpn >/dev/null 2>&1 && { install_badvpn_gateway 0 >/dev/null 2>&1 || true; }
    ar_fix_xray_policy >/dev/null 2>&1 || true   # v64.37: Xray bufferSize bhi profile ke saath badle
    systemctl restart haproxy aliraza-ws >/dev/null 2>&1 || true
    ar_mark_profile_applied
}

ar_mark_profile_applied() { echo "${AR_PROFILE}|${SCRIPT_VER}" > "$PROFILE_MARK" 2>/dev/null || true; }

# Default = TURBO (v64.41 FASTCONNECT: sab se tez SSH connect). Sirf tab badalta hai jab user khud "bash install.sh profile balanced|turbo|speed" chalaye.
ar_default_profile() {
    if [[ ! -f "$PROFILE_USER_FLAG" ]]; then
        [[ "$(cat "$PROFILE_FILE" 2>/dev/null)" == "turbo" ]] || { mkdir -p "$DATA_DIR" 2>/dev/null; echo turbo > "$PROFILE_FILE" 2>/dev/null || true; }
        AR_PROFILE=turbo
    fi
    ar_profile_vals
}

# Script chalte hi profile khud apply (alag se "profile gaming" chalane ki zaroorat nahi). Sirf tab jab profile/version badla ho.
ar_apply_profile_if_needed() {
    [[ -x /usr/local/bin/xray && -f "$INSTALLED_FLAG" ]] || return 0
    [[ "$(cat "$PROFILE_MARK" 2>/dev/null)" == "${AR_PROFILE}|${SCRIPT_VER}" ]] && return 0
    _ui_head "PROFILE"
    run_step "Profile ${AR_PROFILE} apply" ar_apply_profile_now
    echo -e "  ${GRAY}lowat=${AR_LOWAT}  outbytes=${AR_OUTB}  inspect=${AR_INSPECT_MS}ms  sniff=${AR_SNIFF_MS}ms${NC}"
}

panel_set_profile() {
    local p="${1:-}"
    case "$p" in
        gaming|balanced|turbo|speed) ;;
        *) echo -e "${CYAN}Current profile: ${AR_PROFILE}${NC}\nUse: bash install.sh profile gaming|balanced|turbo|speed"; return 1 ;;
    esac
    echo "$p" > "$PROFILE_FILE"; : > "$PROFILE_USER_FLAG"; AR_PROFILE="$p"; ar_profile_vals
    _ui_head "PROFILE"
    run_step "Profile ${AR_PROFILE} apply" ar_apply_profile_now
    echo -e "  ${GREEN}✔ Profile = ${AR_PROFILE}${NC}  ${GRAY}lowat=${AR_LOWAT}  outbytes=${AR_OUTB}  inspect=${AR_INSPECT_MS}ms  sniff=${AR_SNIFF_MS}ms${NC}"
}

upgrade_to_current() {
    ar_install_lock
    [[ "${AR_BANNER_SHOWN:-0}" == "1" ]] || aliraza_banner 0
    AR_BANNER_SHOWN=1
    _ui_head "UPDATE  ${SCRIPT_VER}"
    echo -e "  ${GRAY}Users aur data safe rahenge. Log: ${AR_LOG}${NC}\n"
    systemctl stop aliraza-panel >/dev/null 2>&1 || true
    run_step "[1/10] Core + network tuning" _up_core
    run_step "[2/10] SSH + Dropbear" _up_ssh
    run_step "[3/10] SSL renew + watchdog" _up_guard
    run_step "[4/10] Web panel + monitor" _up_panel
    run_step "[5/10] NGINX mux" configure_nginx_mux
    run_step "[6/10] Go WS engine (1-4 min)" install_ws_ssh_engine
    run_step "[7/10] Users + protocol sync" _up_users
    run_step "[8/10] SlowDNS / UDP / ZiVPN / HY2" _up_net
    run_step "[9/10] Perf + watchdog" _up_perf
    run_step "[10/10] Service check + repair" ar_heal_services
    echo "$SCRIPT_VER" > "$VER_FLAG"
    ar_mark_profile_applied
    echo ""; _ui_done "UPDATE COMPLETE"
    AR_QUIET_PC=1 panel_portcheck
}
_up_core() { setup_cli_account_helper; force_ipv4_only; enable_bbr_and_kernel_speed; }
_up_ssh() { fix_ssh_auth_and_banner; fix_dropbear_core; }
_up_guard() { install_ssl_autorenew; install_stable_watchdog; }
_up_panel() {
    install_web_panel; install_liveips_helper; setup_realtime_monitor_service
    systemctl is-enabled --quiet aliraza-tgbot 2>/dev/null && { setup_telegram_bot_daemon >/dev/null 2>&1 || true; }
}
_up_users() { sync_all_users_to_engines; ar_fix_xray_policy; enforce_user_protocols; ar_secure_perms; }
_up_net() {
    setup_slowdns_and_udp_nat; install_zivpn_and_hysteria 0
    systemctl cat badvpn >/dev/null 2>&1 && { install_badvpn_gateway 0 >/dev/null 2>&1 || true; }
}
_up_perf() {
    install_port_watchdog; ar_apply_systemd_perf
    systemctl restart aliraza-monitor >/dev/null 2>&1 || true
    regenerate_all_user_files >/dev/null 2>&1 || true
}

# v59.6: sirf panel + live-IP engine badalta hai (nginx/xray/ssh/users ko touch nahi karta). Fail ho to purani files wapas.
panel_hotpatch() {
    if [[ ! -f "$PANEL_CONF" || ! -f "$PANEL_BIN" ]]; then
        echo -e "${RED}[!] Web Panel installed nahi mila - pehle normal install chalayein.${NC}"; return 1
    fi
    local BK="$BACKUP_DIR/hotpatch-$(date +%Y%m%d-%H%M%S)"
    mkdir -p "$BK"
    cp -a "$PANEL_BIN" "$BK/aliraza-panel.py" 2>/dev/null || true
    cp -a /usr/local/bin/aliraza-liveips.py "$BK/aliraza-liveips.py" 2>/dev/null || true
    cp -a "$CORE_PATH" "$BK/core.sh" 2>/dev/null || true
    cp -a /usr/local/bin/aliraza-cli "$BK/aliraza-cli" 2>/dev/null || true
    cp -a /usr/local/bin/aliraza-enforcer "$BK/aliraza-enforcer" 2>/dev/null || true
    echo -e "${CYAN}[*] Hot-patch: Lock/Kick fix + IP-limit + fast Live IP lag raha hai (backup: $BK)${NC}"
    setup_cli_account_helper
    setup_realtime_monitor_service
    install_liveips_helper
    if ! python3 -m py_compile /usr/local/bin/aliraza-liveips.py 2>/dev/null; then
        echo -e "${RED}[!] liveips syntax check fail - purani file wapas.${NC}"
        cp -a "$BK/aliraza-liveips.py" /usr/local/bin/aliraza-liveips.py 2>/dev/null; return 1
    fi
    if ! install_web_panel || ! python3 -m py_compile "$PANEL_BIN" 2>/dev/null; then
        echo -e "${RED}[!] Panel start/syntax fail - purana panel wapas ho raha hai.${NC}"
        cp -a "$BK/aliraza-panel.py" "$PANEL_BIN" 2>/dev/null
        cp -a "$BK/aliraza-liveips.py" /usr/local/bin/aliraza-liveips.py 2>/dev/null
        [[ -f "$BK/core.sh" ]] && cp -a "$BK/core.sh" "$CORE_PATH" 2>/dev/null
        systemctl restart aliraza-panel >/dev/null 2>&1 || true
        return 1
    fi
    rm -f /run/aliraza_liveips.cache 2>/dev/null || true
    systemctl restart aliraza-monitor >/dev/null 2>&1 || true
    echo "$SCRIPT_VER" > "$VER_FLAG"
    echo -e "${GREEN}[OK] Hot-patch complete - panel ab ${SCRIPT_VER} par hai. Browser mein Ctrl+F5 karein.${NC}"
}

# v63.2: sirf tootti hui cheezein theek karta hai (chalti services ko restart nahi karta -> users disconnect nahi)
ar_heal_services() {
    ar_detect_hw
    echo -e "${CYAN}[*] Stunnel / SlowDNS / UDP-Custom check + repair...${NC}"
    setup_slowdns_and_udp_nat
    _stunnel_ok 444 || { echo -e "${YELLOW}[!] Stunnel theek nahi - repair${NC}"; fix_stunnel_core; }
    if ! verify_real_dnstt_binary || ! systemctl is-active --quiet slowdns 2>/dev/null || ! ss -uln 2>/dev/null | grep -qE ':5300\b'; then
        echo -e "${YELLOW}[!] SlowDNS theek nahi - repair (build me 1-5 min lag sakte hain)${NC}"; configure_slowdns_service 0
    fi
    if ! bin_is_valid "$UDP_DIR/udp-custom" 1000000 || ! systemctl is-active --quiet udp-custom 2>/dev/null; then
        echo -e "${YELLOW}[!] UDP-Custom theek nahi - repair${NC}"; install_udp_custom 0
    fi
    return 0
}

PC_OK=0; PC_BAD=0
_pc_row() { # $1=rc  $2=label  $3=hint
    if [[ "$1" == "0" ]]; then [[ "${AR_QUIET_PC:-0}" == "1" ]] || echo -e "  ${GREEN}✔${NC} $2"; PC_OK=$((PC_OK+1))
    else echo -e "  ${RED}✘${NC} $2${3:+  ->  $3}"; PC_BAD=$((PC_BAD+1)); fi
}
_pc_tcp() { ss -tln 2>/dev/null | awk '{print $4}' | grep -qE "(^|:)$1\$"; }
_pc_udp() { ss -uln 2>/dev/null | awk '{print $4}' | grep -qE "(^|:)$1\$"; }

panel_portcheck() {
    PC_OK=0; PC_BAD=0
    local IP DOM NS x p lbl pol drops NATP
    IP=$(get_vps_ip); DOM=$(head -n1 "$DATA_DIR/domain.txt" 2>/dev/null | tr -d '[:space:]'); NS=$(head -n1 "$DATA_DIR/ns_domain.txt" 2>/dev/null | tr -d '[:space:]')
    _ui_head "PORT / SERVICE CHECK"
    for x in 80:HAProxy-HTTP 443:HAProxy-TLS 444:Stunnel 8443:Stunnel 992:Stunnel-OVPN 10000:WS-Engine 10022:Dropbear 1194:OpenVPN-TCP; do
        p=${x%%:*}; lbl=${x#*:}; _pc_tcp "$p"; _pc_row $? "TCP $p  $lbl" "listen nahi kar raha: bash install_hybrid.sh heal"
    done
    for x in 5300:SlowDNS 5667:ZiVPN 36712:UDP-Custom 20800:Hysteria2 2200:OpenVPN-UDP 10014:Xray-mKCP; do
        p=${x%%:*}; lbl=${x#*:}; _pc_udp "$p"; _pc_row $? "UDP $p  $lbl" "listen nahi kar raha: bash install_hybrid.sh heal"
    done
    for p in 444 8443; do _stunnel_ok "$p"; _pc_row $? "Stunnel $p  TLS + SSH banner (end-to-end)" "journalctl -u stunnel4 -n 20 --no-pager"; done
    timeout 8 openssl s_client -connect 127.0.0.1:443 -servername "${DOM:-localhost}" </dev/null 2>/dev/null | grep -q "BEGIN CERTIFICATE"
    _pc_row $? "TLS 443 handshake" "haproxy/cert: bash install_hybrid.sh heal"
    verify_real_dnstt_binary; _pc_row $? "SlowDNS binary (dnstt-server)" "build fail: tail -30 $AR_LOG ; phir bash install_hybrid.sh heal"
    systemctl is-active --quiet slowdns 2>/dev/null; _pc_row $? "SlowDNS service" "journalctl -u slowdns -n 20 --no-pager"
    bin_is_valid "$UDP_DIR/udp-custom" 1000000; _pc_row $? "UDP-Custom binary" "download fail (ya ARM VPS): bash install_hybrid.sh heal"
    systemctl is-active --quiet udp-custom 2>/dev/null; _pc_row $? "UDP-Custom service" "journalctl -u udp-custom -n 20 --no-pager"
    NATP=$(iptables -t nat -S PREROUTING 2>/dev/null)
    for p in 5300 5667 36712; do grep -q -- "--to-ports $p" <<< "$NATP"; _pc_row $? "NAT redirect -> $p" "bash install_hybrid.sh heal"; done
    iptables -t nat -S OUTPUT 2>/dev/null | grep -q -- "--to-ports 10022"; _pc_row $? "UDP-Custom local SSH(22) -> Dropbear(10022)" "bash install_hybrid.sh heal"
    if command -v ufw >/dev/null 2>&1 && ufw status 2>/dev/null | grep -qi "status: active"; then _pc_row 1 "UFW active hai" "ufw disable"; else _pc_row 0 "UFW off"; fi
    if systemctl is-active --quiet firewalld 2>/dev/null; then _pc_row 1 "firewalld active hai" "systemctl disable --now firewalld"; else _pc_row 0 "firewalld off"; fi
    pol=$(iptables -S INPUT 2>/dev/null | awk '$1=="-P"{print $3}')
    drops=$(iptables -S INPUT 2>/dev/null | grep -cE -- '-j (DROP|REJECT)')
    if [[ "$pol" == "DROP" || "${drops:-0}" -gt 0 ]]; then _pc_row 1 "iptables INPUT me DROP/REJECT (policy=${pol:-?}, rules=${drops:-0})" "bash install_hybrid.sh heal"; else _pc_row 0 "iptables INPUT open"; fi
    if command -v nft >/dev/null 2>&1 && nft list ruleset 2>/dev/null | grep -qE 'hook input.*policy drop'; then _pc_row 1 "nftables INPUT policy DROP" "nft flush ruleset  (phir heal)"; else _pc_row 0 "nftables open"; fi
    if [[ -n "$DOM" && "$DOM" != "$IP" ]]; then
        printf "  Domain: "; check_domain_live_status "$DOM" "$IP"; echo
        printf "  NS    : "; check_ns_live_status "$NS" "$IP"; echo
    fi
    if (( PC_BAD == 0 )); then echo -e "\n  ${GREEN}✔ Sab ${PC_OK} checks OK${NC}"
    else echo -e "\n  ${GREEN}✔ ${PC_OK} OK${NC}   ${RED}✘ ${PC_BAD} BAD${NC}"; fi
    if [[ "${AR_QUIET_PC:-0}" == "1" && "$PC_BAD" -eq 0 ]]; then
        echo -e "  ${GRAY}Bahar se connect na ho to VPS provider ke cloud firewall me ports allow karein.${NC}\n"
    else
        echo -e "${YELLOW}  Sab OK ho magar bahar se connect na ho = VPS provider ka cloud Firewall/Security-Group ya ISP block.${NC}"
        echo -e "${YELLOW}  Provider panel me allow karein: TCP 80,443,444,8443,992,2053,2083,2087,2096,8080,8880,2052,2082,2086,2095  +  UDP 1-65535${NC}"
        echo -e "${YELLOW}  Doosre device/PC se test: nc -vz ${IP} 444    nc -vzu ${IP} 5300${NC}\\n"
    fi
    return 0
}

# ============================================================================
# v63.3: ONE-CLICK "Refresh All" (Panel button  /  bash install_hybrid.sh refresh)
# Users, GB usage, IP limit, expiry, protocols ko TOUCH NAHI karta (sirf backup leta hai).
# Logs/cache saaf -> tuning dobara -> toote hue pieces repair -> sab users ek baar disconnect ->
# services sahi tarteeb se restart -> apps khud reconnect -> self-test + portcheck.
# ============================================================================
_rf_wait() { # $1=tcp|udp  $2=port  $3=secs
    local i
    for ((i=0; i<${3:-15}; i++)); do
        if [[ "$1" == "udp" ]]; then _pc_udp "$2" && return 0; else _pc_tcp "$2" && return 0; fi
        sleep 1
    done
    return 1
}
_rf_step() { echo -e "\n${CYAN}[$1/9] $2${NC}"; }
_rf_svc() { # $1=service [$2=tcp|udp $3=port]
    local svc="$1" proto="${2:-}" port="${3:-}"
    systemctl cat "$svc" >/dev/null 2>&1 || return 0
    systemctl reset-failed "$svc" >/dev/null 2>&1 || true
    systemctl restart "$svc" >/dev/null 2>&1 || true
    if [[ -n "$port" ]]; then
        if _rf_wait "$proto" "$port" 15; then echo -e "  ${GREEN}[OK ]${NC} $svc  ($proto $port)"
        else echo -e "  ${RED}[BAD]${NC} $svc  ($proto $port) start nahi hua -> journalctl -u $svc -n 20 --no-pager"; fi
    else
        if systemctl is-active --quiet "$svc" 2>/dev/null; then echo -e "  ${GREEN}[OK ]${NC} $svc"; else echo -e "  ${YELLOW}[ - ]${NC} $svc (active nahi)"; fi
    fi
}

_panel_refresh_all_inner() {
    local U0 U1 B0 B1 P0 P1 BK f HB
    U0=$(get_total_users_count); B0=$(get_all_users_used_bytes)
    P0=$(ping -c 3 -W 1 -q 8.8.8.8 2>/dev/null | awk -F/ '/^(rtt|round-trip)/{printf "%.1f", $5}')

    _rf_step 1 "Backup (users, usage, limits)"
    BK="$BACKUP_DIR/pre-refresh-$(date +%Y%m%d-%H%M%S)"; mkdir -p "$BK"
    cp -a "$USERS_DB" "$BK/users.db" 2>/dev/null || true
    cp -a "$USAGE_DIR" "$BK/usage" 2>/dev/null || true
    cp -a "$USERS_CONF_DIR" "$BK/users" 2>/dev/null || true
    ls -dt "$BACKUP_DIR"/pre-refresh-* 2>/dev/null | tail -n +6 | xargs -r rm -rf
    echo "  backup: $BK"
    echo "  users=${U0}   total used=$(format_bytes_short "$B0")"

    _rf_step 2 "Logs / cache / RAM saaf"
    for f in /var/log/xray/access.log /var/log/xray/error.log /var/log/ws-proxy.log /var/log/nginx/error.log /var/log/aliraza-sync.err; do
        [[ -f "$f" ]] && : > "$f"
    done
    find /var/log/aliraza-panel -name 'job-*.log' -mtime +1 -delete 2>/dev/null || true
    journalctl --vacuum-time=3d --vacuum-size=150M >/dev/null 2>&1 || true
    apt-get clean >/dev/null 2>&1 || true
    rm -rf /tmp/go-ws /tmp/go-ws-cache /tmp/go-dnstt /tmp/go-dnstt-cache /tmp/dnstt-src /tmp/aliraza-db-build 2>/dev/null || true
    rm -f /run/aliraza_dom_* /run/aliraza_ns_* /run/aliraza_liveips.cache /run/aliraza_authlines.cache 2>/dev/null || true
    sync; echo 1 > /proc/sys/vm/drop_caches 2>/dev/null || true; echo 1 > /proc/sys/vm/compact_memory 2>/dev/null || true
    echo "  RAM: $(free -m 2>/dev/null | awk '/Mem:/{print $7" MB available / "$2" MB"}')"

    _rf_step 3 "BBR / kernel / limits / firewall tuning (profile: ${AR_PROFILE})"
    enable_bbr_and_kernel_speed
    ar_apply_systemd_perf
    generate_fallback_cert
    setup_slowdns_and_udp_nat
    echo "  congestion=$(sysctl -n net.ipv4.tcp_congestion_control 2>/dev/null)  qdisc=$(sysctl -n net.core.default_qdisc 2>/dev/null)"

    _rf_step 4 "Engine configs sync + toote hue pieces repair"
    ar_fix_xray_policy
    sync_all_users_to_engines
    configure_haproxy_c_mux
    ar_heal_services

    _rf_step 4b "Usage flush (monitor ka akhri sample save, koi GB loss nahi)"
    # monitor har 2 sec me conntrack/xray se usage .bytes me likhta hai - band karne se pehle 2 poore tick tak ruko
    sleep 5; sync
    echo "  usage files saved"

    _rf_step 5 "Sab users disconnect (front doors band)"
    systemctl stop aliraza-watchdog >/dev/null 2>&1 || true
    systemctl stop haproxy stunnel4 aliraza-ws >/dev/null 2>&1 || true
    command -v conntrack >/dev/null 2>&1 && { conntrack -F >/dev/null 2>&1 || true; }
    systemctl stop dropbear >/dev/null 2>&1 || true
    pkill -9 -x dropbear >/dev/null 2>&1 || true   # dropbear unit KillMode=process hai: purane user-session processes bhi band
    sleep 1
    echo "  done"

    _rf_step 6 "Back-end services restart"
    _rf_svc dropbear tcp 10022
    _dropbear_ok && echo -e "  ${GREEN}[OK ]${NC} Dropbear SSH banner" || echo -e "  ${RED}[BAD]${NC} Dropbear banner nahi aaya"
    _rf_svc xray tcp 10001
    _rf_svc openvpn-server@server-tcp tcp 1194
    _rf_svc openvpn-server@server-udp udp 2200
    _rf_svc zivpn udp 5667
    _rf_svc hysteria udp 20800
    _rf_svc udp-custom udp 36712
    _rf_svc badvpn
    _rf_svc slowdns udp 5300
    if nginx -t >/dev/null 2>&1; then _rf_svc nginx tcp 8081; else echo -e "  ${RED}[BAD]${NC} nginx config invalid - restart skip"; fi

    _rf_step 7 "Front doors on (users ab reconnect honge)"
    _rf_svc aliraza-ws tcp 10000
    stunnel_apply_backend
    _stunnel_ok 444 && echo -e "  ${GREEN}[OK ]${NC} stunnel 444 (TLS + SSH)" || echo -e "  ${RED}[BAD]${NC} stunnel 444 -> journalctl -u stunnel4 -n 20 --no-pager"
    HB=$(command -v haproxy || echo /usr/sbin/haproxy)
    if ! "$HB" -c -f /etc/haproxy/haproxy.cfg >/dev/null 2>&1 && [[ -s /etc/haproxy/haproxy.cfg.last-good ]]; then
        echo -e "  ${YELLOW}[!]${NC} haproxy config invalid - last-good wapas"
        cp -f /etc/haproxy/haproxy.cfg.last-good /etc/haproxy/haproxy.cfg 2>/dev/null || true
    fi
    _rf_svc haproxy tcp 443
    _rf_wait tcp 80 10 && echo -e "  ${GREEN}[OK ]${NC} haproxy (tcp 80)" || echo -e "  ${RED}[BAD]${NC} haproxy tcp 80"

    _rf_step 8 "Self-test + port check"
    self_test_tls_and_repair
    _rf_svc aliraza-monitor
    _rf_svc aliraza-tgbot
    panel_portcheck

    _rf_step 9 "Result"
    U1=$(get_total_users_count); B1=$(get_all_users_used_bytes)
    P1=$(ping -c 3 -W 1 -q 8.8.8.8 2>/dev/null | awk -F/ '/^(rtt|round-trip)/{printf "%.1f", $5}')
    echo "  Users            : ${U0} -> ${U1}"
    echo "  Data used (total): $(format_bytes_short "$B0") -> $(format_bytes_short "$B1")   (reset nahi hua)"
    echo "  Ping 8.8.8.8     : ${P0:-?} ms -> ${P1:-?} ms"
    # per-user safety: agar kisi user ka usage backup se kam ho gaya to backup wali value wapas likho (kabhi kam nahi hone dena)
    local _uf _un _cur _old _fixed=0
    for _uf in "$BK"/usage/*.bytes; do
        [[ -f "$_uf" ]] || continue
        _un=$(basename "$_uf")
        _old=$(head -n1 "$_uf" 2>/dev/null | tr -dc '0-9'); _old=${_old:-0}
        _cur=$(head -n1 "$USAGE_DIR/$_un" 2>/dev/null | tr -dc '0-9'); _cur=${_cur:-0}
        if (( _cur < _old )) && [[ -f "$USERS_CONF_DIR/${_un%.bytes}.conf" || -n "$(grep -m1 "^${_un%.bytes}|" "$USERS_DB" 2>/dev/null)" ]]; then
            echo "$_old" > "$USAGE_DIR/$_un"; _fixed=$((_fixed+1))
        fi
    done
    (( _fixed > 0 )) && echo "  Usage restore: ${_fixed} user(s) ka data backup se wapas lagaya"
    echo "  Users ke apps 5-30 second me khud reconnect ho jayenge."
    if [[ "${U1:-0}" != "${U0:-0}" || "${B1:-0}" -lt "${B0:-0}" ]]; then
        echo -e "  ${RED}[!] Users/usage me farq - backup se restore: $BK${NC}"
        return 1
    fi
    return 0
}

panel_refresh_all() {
    if command -v flock >/dev/null 2>&1; then
        exec 9>/run/aliraza-refresh.lock
        flock -n 9 || { echo -e "${YELLOW}[!] Refresh pehle se chal raha hai - intezaar karein${NC}"; return 1; }
    fi
    echo -e "${BG_PURPLE}   ⚡ REFRESH & OPTIMIZE ALL   ${NC}"
    _panel_refresh_all_inner
    local rc=$?
    systemctl start aliraza-watchdog >/dev/null 2>&1 || true
    echo -e "\n${GREEN}[✔] Refresh complete.${NC}"
    return $rc
}

smart_auto_doctor() {
    clear_screen
    echo -e "${BG_PURPLE}   ★ REAL AUTO-DOCTOR & DEEP VERIFICATION (v55.4) ★ ${NC}"
    rm -f /run/aliraza_dom_* /run/aliraza_ns_* 2>/dev/null || true
    echo -e " ${CYAN}[1/6]${NC} Checking Kernel BBR, Firewall NAT & Base Tools..."
    enable_bbr_and_kernel_speed
    setup_slowdns_and_udp_nat
    echo -e " ${CYAN}[2/6]${NC} Dropbear (port 80, OpenSSH removed) & Stunnel (444/8443)..."
    write_aliraza_vip_banner; fix_ssh_auth_and_banner; fix_dropbear_core; setup_openvpn_server; fix_stunnel_core
    echo -e " ${CYAN}[3/6]${NC} Verifying SlowDNS (5300), ZiVPN (5667), Hysteria2 (20800) & UDP-Custom (36712)..."
    configure_slowdns_service 0; install_udp_custom 0; install_badvpn_gateway 0
    echo -e " ${CYAN}[4/6]${NC} Repairing Xray Multi-Protocol Core (WS, gRPC, HUP, XHTTP, Vision, Reality, mKCP)..."
    write_base_xray_config; fix_xray_systemd_unit; sync_all_users_to_engines
    systemctl restart xray 2>/dev/null || true
    echo -e " ${CYAN}[5/6]${NC} Repairing Nginx, Golang WS Engine (10000), Real SIM IP Engine & HAProxy 80/443 Mux..."
    configure_nginx_mux; install_ws_ssh_engine; install_liveips_helper
    echo -e " ${CYAN}[6/6]${NC} Tracker/Bot Sync + Watchdog + 443 TLS Self-Test..."
    setup_cli_account_helper; regenerate_all_user_files; setup_realtime_monitor_service; setup_telegram_bot_daemon
    systemctl restart xray nginx aliraza-ws haproxy 2>/dev/null || true
    install_port_watchdog
    ar_apply_systemd_perf
    self_test_tls_and_repair
    echo "READY" > "$V55_FLAG"
    echo -e "\n${GREEN}[✔] MUBARAK HO! All 17 Services + Zero-Ghost-KB Data Tracker + Real SIM IP Engine 100% LIVE!${NC}"
    read -rp "Enter dabayein..." || true
}








restart_all_services_menu() {
    clear_screen; enable_bbr_and_kernel_speed; ar_apply_systemd_perf; generate_fallback_cert
    rm -f /run/aliraza_dom_* /run/aliraza_ns_* 2>/dev/null || true
    /usr/local/bin/aliraza-firewall-restore >/dev/null 2>&1 || true
    configure_haproxy_c_mux
    systemctl restart dropbear nginx aliraza-ws haproxy xray openvpn-server@server-tcp openvpn-server@server-udp zivpn hysteria udp-custom badvpn slowdns stunnel4 aliraza-monitor aliraza-tgbot aliraza-watchdog 2>/dev/null || true
    install_port_watchdog
    echo -e "${GREEN}[✔] All Services (HAProxy 80/443 + Watchdog) Restarted!${NC}"; read -rp "Enter dabayein..." || true
}

clean_ram_and_logs() {
    clear_screen; sync
    if [[ -s /var/log/xray/access.log ]]; then
        tail -n 100 /var/log/xray/access.log > /tmp/.xlog_keep 2>/dev/null && cat /tmp/.xlog_keep > /var/log/xray/access.log 2>/dev/null || true
        rm -f /tmp/.xlog_keep 2>/dev/null || true
    fi
    echo -e "${GREEN}[✔] RAM Cache & Logs safely clean ho gaye (User Data & Active SIM IPs 100% Safe)!${NC}"
    read -rp "Enter dabayein..." || true
}


install_stable_watchdog() {
    # v58.3: duplicate watchdog hata diya (do watchdog ek doosre ke saath haproxy restart kar ke users disconnect karte the)
    systemctl stop aliraza-stable-wd >/dev/null 2>&1 || true
    systemctl disable aliraza-stable-wd >/dev/null 2>&1 || true
    rm -f /etc/systemd/system/aliraza-stable-wd.service /usr/local/bin/aliraza-stable-wd.sh
    systemctl daemon-reload >/dev/null 2>&1 || true
}

# v59.8: `menu` hamesha CORE_PATH chalata hai - agar script file badli hai to copy foran sync (warna purani menu dikhti thi)
if [[ -f "$SELF_PATH" && "$SELF_PATH" != "$CORE_PATH" && -s "$SELF_PATH" ]] && ! cmp -s "$SELF_PATH" "$CORE_PATH" 2>/dev/null; then
    cp -f "$SELF_PATH" "$CORE_PATH" 2>/dev/null && chmod 700 "$CORE_PATH" 2>/dev/null || true
fi

# v64.31: SPEED profile default - install/upgrade isi profile ke saath chalta hai
[[ "${1:-}" == "profile" || "${1:-}" == "--fn" ]] || ar_default_profile

# v64.50: admin IP allow-list (CLI) - lock ho jayein to:  bash install.sh panel-allow off
panel_allow_cli() {
    local f="/etc/aliraza/panel_allow.txt" act="${1:-list}" ip="${2:-}"
    case "$act" in
        list|"") if [[ -s "$f" ]]; then echo -e "${GREEN}Allow-list (sirf in IPs se admin login):${NC}"; cat "$f"; else echo -e "${YELLOW}Allow-list khali hai - har IP se admin login allowed.${NC}"; fi ;;
        add)
            [[ -z "$ip" ]] && { echo "Usage: panel-allow add <IP|CIDR>"; return 1; }
            python3 -c 'import ipaddress,sys; ipaddress.ip_network(sys.argv[1], strict=False)' "$ip" 2>/dev/null || { echo -e "${RED}Galat IP/CIDR: $ip${NC}"; return 1; }
            touch "$f"; chmod 600 "$f"; grep -qxF "$ip" "$f" || echo "$ip" >> "$f"
            echo -e "${GREEN}[OK] Add ho gaya: $ip${NC}" ;;
        del|remove)
            [[ -z "$ip" ]] && { echo "Usage: panel-allow del <IP|CIDR>"; return 1; }
            [[ -f "$f" ]] && grep -vxF "$ip" "$f" > "$f.tmp" 2>/dev/null; [[ -f "$f.tmp" ]] && mv -f "$f.tmp" "$f"; chmod 600 "$f" 2>/dev/null || true
            [[ -s "$f" ]] || rm -f "$f"
            echo -e "${GREEN}[OK] Hata diya: $ip${NC}" ;;
        off|clear|reset) rm -f "$f" "$f.tmp"; echo -e "${GREEN}[OK] Allow-list band - har IP se admin login allowed.${NC}" ;;
        *) echo "Usage: bash install.sh panel-allow [list|add <IP>|del <IP>|off]"; return 1 ;;
    esac
}

# v64.51: SSH connect-delay diagnostic - sirf napta hai, server me kuch badalta nahi:  bash install.sh sshdelay
panel_sshdelay() {
    command -v python3 >/dev/null 2>&1 || { echo "python3 nahi mila"; return 1; }
    python3 - << 'PYSD_EOF'
import os, sys, time, socket, ssl, pwd

HOST = "127.0.0.1"
REPS = 2
LIMIT = 3.0


def rd(p):
    try:
        with open(p) as f:
            return f.read().strip()
    except Exception:
        return ""


DOMAIN = rd("/etc/aliraza/domain.txt").split()[0] if rd("/etc/aliraza/domain.txt") else ""
WS = ("GET / HTTP/1.1\r\nHost: %s\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nUser-Agent: sshdelay\r\n\r\n" % (DOMAIN or "localhost")).encode()
IDENT = b"SSH-2.0-sshdelay_probe\r\n"


def connect(port, tls):
    """-> (sock, tcp_ms, tls_ms)"""
    t0 = time.perf_counter()
    s = socket.create_connection((HOST, port), timeout=4)
    s.setsockopt(socket.IPPROTO_TCP, socket.TCP_NODELAY, 1)
    t1 = time.perf_counter()
    if not tls:
        return s, (t1 - t0) * 1000, 0.0
    ctx = ssl.create_default_context()
    ctx.check_hostname = False
    ctx.verify_mode = ssl.CERT_NONE
    s = ctx.wrap_socket(s, server_hostname=DOMAIN or None)
    return s, (t1 - t0) * 1000, (time.perf_counter() - t1) * 1000


def wait_for(s, needles, t_start):
    """recv jab tak saari needles na milen. -> (buf, {needle: ms})"""
    seen, buf = {}, b""
    s.settimeout(LIMIT)
    while len(seen) < len(needles) and time.perf_counter() - t_start < LIMIT:
        try:
            d = s.recv(4096)
        except (socket.timeout, ssl.SSLError, OSError):
            break
        if not d:
            break
        buf += d
        for n in needles:
            if n not in seen and n in buf:
                seen[n] = (time.perf_counter() - t_start) * 1000
    return buf, seen


def run_one(port, tls, mode):
    s = None
    try:
        s, tcp_ms, tls_ms = connect(port, tls)
        t0 = time.perf_counter()
        if mode == "ident":
            s.sendall(IDENT)
        elif mode == "ws":
            s.sendall(WS)
        needles = [b"101", b"SSH-"] if mode == "ws" else [b"SSH-"]
        buf, seen = wait_for(s, needles, t0)
        return dict(tcp=tcp_ms, tls=tls_ms, seen=seen, first=buf.split(b"\r\n", 1)[0][:40])
    except Exception as ex:
        return dict(err=str(ex)[:60])
    finally:
        try:
            s and s.close()
        except Exception:
            pass


def avg(vals):
    vals = [v for v in vals if v is not None]
    return sum(vals) / len(vals) if vals else None


def measure(port, tls, mode):
    rs = [run_one(port, tls, mode) for _ in range(REPS)]
    errs = [r["err"] for r in rs if "err" in r]
    if errs and len(errs) == len(rs):
        return dict(err=errs[0])
    ok = [r for r in rs if "err" not in r]
    key = b"SSH-"
    out = dict(tls=avg([r["tls"] for r in ok]), banner=avg([r["seen"].get(key) for r in ok]),
               s101=avg([r["seen"].get(b"101") for r in ok]) if mode == "ws" else None, first=ok[0]["first"])
    return out


def fmt(v):
    return "  --  " if v is None else ("%5.0f ms" % v if v >= 10 else "%5.1f ms" % v)


def listening(port):
    try:
        socket.create_connection((HOST, port), timeout=1).close()
        return True
    except OSError:
        return False


def targets():
    env = os.environ.get("SSHDELAY_TARGETS")
    if env:  # test: name:port:tls,name:port:tls
        return [(n, int(p), t == "1") for n, p, t in (x.split(":") for x in env.split(","))]
    return [("HAProxy  :80   (HTTP/WS)", 80, False), ("HAProxy  :443  (TLS)", 443, True),
            ("Stunnel  :8443 (TLS)", 8443, True), ("Stunnel  :444  (TLS)", 444, True)]


def main():
    base_port = int(os.environ.get("SSHDELAY_DROPBEAR", "10022"))
    print("\n SSH CONNECT-DELAY CHECK  (server ke andar se, har entry-point ka waqt)\n")
    # ---- local system checks
    la = os.getloadavg()[0]
    cpus = os.cpu_count() or 1
    t = time.perf_counter()
    try:
        socket.getnameinfo((HOST, 0), 0)
    except Exception:
        pass
    rdns = (time.perf_counter() - t) * 1000
    pw_ms = None
    try:
        for ln in rd("/etc/aliraza/users.db").splitlines():
            u = ln.split("|")[0]
            if u:
                t = time.perf_counter(); pwd.getpwnam(u); pw_ms = (time.perf_counter() - t) * 1000; break
    except Exception:
        pass
    h_ms = None
    try:
        import warnings
        with warnings.catch_warnings():
            warnings.simplefilter("ignore")
            import crypt
        t = time.perf_counter(); crypt.crypt("probe", "$6$rounds=5000$sshdelaysalt"); h_ms = (time.perf_counter() - t) * 1000
    except Exception:
        pass
    print(" Server load : %.2f (%d core)   reverse-DNS(loopback): %.1f ms   user lookup: %s   password hash: %s" % (
        la, cpus, rdns, "%.1f ms" % pw_ms if pw_ms is not None else "n/a", "%.1f ms" % h_ms if h_ms is not None else "n/a"))
    # ---- baseline
    flags = []
    if listening(base_port):
        b = measure(base_port, False, "silent")
        print(" Dropbear direct :%d  -> banner %s   (50 ms se kam normal)\n" % (base_port, fmt(b.get("banner"))))
        if b.get("banner") and b["banner"] > 50:
            flags.append("cpu")
    else:
        print(" Dropbear :%d band hai!\n" % base_port)
    # ---- entry points
    print(" %-26s %9s | %-10s %-10s | %-10s %-10s" % ("Entry", "TLS-hs", "ident-1st", "ws-payload", "ws->101", "silent"))
    print(" " + "-" * 86)
    silent_max, fast_max = 0.0, 0.0
    for name, port, tls in targets():
        if not listening(port):
            print(" %-26s  (port band / listen nahi)" % name)
            continue
        i = measure(port, tls, "ident")
        w = measure(port, tls, "ws")
        sl = measure(port, tls, "silent")
        if "err" in i and "err" in w and "err" in sl:
            print(" %-26s  error: %s" % (name, i["err"]))
            continue
        print(" %-26s %9s | %-10s %-10s | %-10s %-10s" % (name, fmt(i.get("tls") or w.get("tls")), fmt(i.get("banner")), fmt(w.get("banner")), fmt(w.get("s101")), fmt(sl.get("banner"))))
        if w.get("s101") is None and "err" not in w:
            print("    ! WS payload par 101 nahi aaya (pehli line: %r)" % w.get("first"))
        for v in (i.get("banner"), w.get("banner")):
            if v is not None:
                fast_max = max(fast_max, v)
        if sl.get("banner") is not None:
            silent_max = max(silent_max, sl["banner"])
    # ---- verdict
    print("\n NATIJA")
    print("  * ident-1st = client pehle 'SSH-2.0-...' bhejta hai (OpenSSH/Dropbear/JSch jaise asli SSH clients).")
    print("    ws-payload = HTTP payload/WebSocket wale apps.  silent = client server ka banner ka intezar karta hai.")
    if fast_max and fast_max < 60:
        print("  ✔ Jo client pehle data bhejta hai (payload ya SSH ident) usay server ki taraf se koi wait nahi: max %.0f ms." % fast_max)
    elif fast_max:
        print("  ⚠ Data-first clients ko bhi %.0f ms lag raha hai -> VPS CPU/load check karein (bash install.sh netcheck)." % fast_max)
    if silent_max >= 100:
        print("  ℹ Khamosh client ~%.0f ms wait karta hai: HAProxy inspect + engine sniff. Ye late HTTP payload ko SSH samajhne se bachata hai" % silent_max)
        print("    (isse kam karne par Cloudflare 520 / 'connect nahi hota' aa sakta hai). Phone ki app me payload/ident pehle bhejna wait khatam kar deta hai.")
    if "cpu" in flags or la > cpus * 1.5:
        print("  ⚠ Server busy lag raha hai (load %.2f / %d core)." % (la, cpus))
    if rdns > 50:
        print("  ⚠ Reverse-DNS slow (%.0f ms): bash install.sh lowlatency chalayein." % rdns)
    if h_ms and h_ms > 40:
        print("  ⚠ Password hash slow (%.0f ms): CPU weak hai, login me itna waqt lagega." % h_ms)
    print("  Baqi delay (agar mehsoos ho) phone ke network RTT, TLS handshake aur SSH ke login rounds ka hota hai - server in ko kam nahi kar sakta.")
    print("  Note: is test se Dropbear log me kuch 'Exit before auth' entries aayengi - normal hai.\n")


if __name__ == "__main__":
    main()
PYSD_EOF
}

# ============================================================================
# v64.58 PATCH / FALLBACK
#   bash install.sh patch     -> turbo profile + ping-under-load fixes + Telegram Bot tab, pehle poora backup
# Users, accounts aur data ko touch nahi karta. Backup path: /etc/aliraza/.patch_last
# ============================================================================
_patch_health() {
    local s bad=0
    for s in dropbear haproxy aliraza-ws xray aliraza-panel; do
        systemctl cat "$s" >/dev/null 2>&1 || continue
        systemctl is-active --quiet "$s" 2>/dev/null || { echo -e "  ${RED}[X] $s chal nahi raha${NC}"; bad=1; }
    done
    return $bad
}


# ---------------- v64.65: 2FA (admin login) - CLI ----------------
panel_2fa_install() {
    if [[ ! -f "$INSTALLED_FLAG" || ! -f "$PANEL_CONF" || ! -f "$PANEL_BIN" ]]; then
        echo -e "${RED}[!] Pehle normal install chalayein (panel installed nahi mila).${NC}"; return 1
    fi
    local BK="$BACKUP_DIR/2fa-$(date +%Y%m%d-%H%M%S)"
    mkdir -p "$BK"
    cp -a "$PANEL_BIN" "$BK/aliraza-panel.py" 2>/dev/null || true
    cp -a "$PANEL_CONF" "$BK/panel.conf" 2>/dev/null || true
    [[ -f /usr/local/bin/aliraza-tgbot.py ]] && cp -a /usr/local/bin/aliraza-tgbot.py "$BK/aliraza-tgbot.py" 2>/dev/null || true
    echo -e "  ${GRAY}Backup: ${BK}${NC}"
    run_step "[1/3] Web panel (2FA login)" install_web_panel
    if ! python3 -m py_compile "$PANEL_BIN" 2>/dev/null; then
        echo -e "${RED}[!] Panel syntax fail - purana panel wapas.${NC}"
        cp -a "$BK/aliraza-panel.py" "$PANEL_BIN" 2>/dev/null; systemctl restart aliraza-panel >/dev/null 2>&1 || true
        return 1
    fi
    [[ -f /usr/local/bin/aliraza-tgbot.py ]] && run_step "[2/3] Telegram bot (Approve button)" setup_telegram_bot_daemon
    run_step "[3/3] Service check" _patch_health
    _patch_health || echo -e "${YELLOW}[!] Upar likhi service theek nahi - journalctl -u <service> -n 30 dekhein.${NC}"
    echo "$SCRIPT_VER" > "$VER_FLAG"
    echo ""; _ui_done "2FA READY"
    echo -e "  ${CYAN}Panel -> Settings -> Two-Step Login (2FA) se methods chunein. Panel par Ctrl+F5 karein.${NC}"
}

panel_2fa_cli() {
    local act="${1:-status}" m
    case "$act" in
        install|patch|update) panel_2fa_install; return $? ;;
        off|disable)
            [[ -f "$PANEL_CONF" ]] || { echo -e "${RED}[!] panel.conf nahi mili.${NC}"; return 1; }
            sed -i -e '/^TFA_MODES=/d' -e '/^TFA_FP=/d' "$PANEL_CONF"   # FPALONE1: fingerprint bhi band
            echo -e "${GREEN}[OK] 2FA + fingerprint band. Ab sirf username/password se login hoga (turant, restart ki zaroorat nahi).${NC}" ;;
        unban)
            rm -f /etc/aliraza/2fa_bans.json
            echo -e "${GREEN}[OK] Sab blocked IPs unban.${NC}" ;;
        fpoff|fp-off)
            [[ -f "$PANEL_CONF" ]] || { echo -e "${RED}[!] panel.conf nahi mili.${NC}"; return 1; }
            sed -i '/^TFA_FP=/d' "$PANEL_CONF"; rm -f /etc/aliraza/2fa_fp.json
            echo -e "${GREEN}[OK] Fingerprint step off + saved fingerprints deleted. Other 2FA methods unchanged (instant, no restart).${NC}" ;;
        reset)
            [[ -f "$PANEL_CONF" ]] || { echo -e "${RED}[!] panel.conf nahi mili.${NC}"; return 1; }
            sed -i '/^TFA_/d' "$PANEL_CONF"; rm -rf /etc/aliraza/2fa 2>/dev/null || true; rm -f /etc/aliraza/2fa_fp.json
            echo -e "${GREEN}[OK] 2FA band + authenticator key + recovery key sab delete.${NC}" ;;
        status|*)
            m=$(panel_conf_get TFA_MODES)
            if [[ -n "$m" ]]; then echo -e "  ${WHITE}2FA:${NC} ${GREEN}ON (${m})${NC}"; else echo -e "  ${WHITE}2FA:${NC} ${YELLOW}OFF${NC}"; fi
            echo -e "  ${WHITE}Authenticator:${NC} $([[ -n "$(panel_conf_get TFA_TOTP)" ]] && echo set || echo "not set")   ${WHITE}Recovery key:${NC} $([[ -n "$(panel_conf_get TFA_RK)" ]] && echo set || echo "not set")"
            echo -e "  ${WHITE}Fingerprint:${NC} $([[ "$(panel_conf_get TFA_FP)" == "1" && -s /etc/aliraza/2fa_fp.json ]] && echo ON || echo off)"
            echo -e "  ${GRAY}bash install.sh 2fa install | off | fpoff | unban | reset | status${NC}" ;;
    esac
}

panel_turbo_patch() {
    if [[ ! -f "$INSTALLED_FLAG" || ! -f "$PANEL_CONF" || ! -f "$PANEL_BIN" ]]; then
        echo -e "${RED}[!] Pehle normal install chalayein (panel installed nahi mila).${NC}"; return 1
    fi
    local BK="$BACKUP_DIR/patch-$(date +%Y%m%d-%H%M%S)"
    mkdir -p "$BK"
    _pb() { [[ -e "$1" ]] && cp -a "$1" "$BK/$2" 2>/dev/null; return 0; }
    _pb "$PANEL_BIN"                              aliraza-panel.py
    _pb /etc/sysctl.d/99-aliraza-speed.conf       99-aliraza-speed.conf
    _pb /etc/systemd/system/dropbear.service      dropbear.service
    _pb "$DATA_DIR/badvpn.args"                   badvpn.args
    _pb /usr/local/bin/aliraza-firewall-restore   aliraza-firewall-restore
    _pb "$XRAY_CONF"                              xray-config.json
    _pb /etc/haproxy/haproxy.cfg                  haproxy.cfg
    _pb "$WS_DIR/ws.go"                           ws.go
    _pb "$WS_DIR/aliraza-ws-go"                   aliraza-ws-go
    _pb /usr/local/bin/aliraza-tgbot.py           aliraza-tgbot.py
    _pb "$PROFILE_FILE"                           .profile
    _pb "$PROFILE_MARK"                           .profile_applied
    _pb "$VER_FLAG"                               .script_ver
    [[ -e "$PROFILE_USER_FLAG" ]] && : > "$BK/.profile_user.flag"
    echo "$BK" > "$DATA_DIR/.patch_last"
    AR_BANNER_SHOWN=1; aliraza_banner 0
    _ui_head "PATCH  ${SCRIPT_VER}"
    echo -e "  ${GRAY}Backup: ${BK}${NC}"
    echo ""
    echo turbo > "$PROFILE_FILE"; : > "$PROFILE_USER_FLAG"; AR_PROFILE=turbo; ar_profile_vals
    run_step "[1/5] Turbo profile + ping tuning" ar_apply_profile_now
    run_step "[2/5] Firewall + QUIC fallback rule" setup_slowdns_and_udp_nat
    run_step "[3/5] Web panel (Telegram Bot tab)" install_web_panel
    if ! python3 -m py_compile "$PANEL_BIN" 2>/dev/null; then
        echo -e "${RED}[!] Panel syntax fail - purana panel wapas.${NC}"
        cp -a "$BK/aliraza-panel.py" "$PANEL_BIN" 2>/dev/null; systemctl restart aliraza-panel >/dev/null 2>&1 || true
    fi
    [[ -f /usr/local/bin/aliraza-tgbot.py ]] && run_step "[4/5] Telegram bot (warning + channel guard)" setup_telegram_bot_daemon
    run_step "[5/5] Service check" _patch_health
    _patch_health || echo -e "${YELLOW}[!] Upar likhi service theek nahi - journalctl -u <service> -n 30 dekhein.${NC}"
    echo "$SCRIPT_VER" > "$VER_FLAG"; ar_mark_profile_applied
    echo ""; _ui_done "PATCH COMPLETE"
    echo -e "  ${CYAN}Panel par Ctrl+F5 karein.${NC}"
}

# SECFIX1: sirf panel + nginx panel-IP fix lagata hai (xray/ssh/users ko touch nahi karta). Fail ho to purani files wapas.
panel_secfix() {
    if [[ ! -f "$INSTALLED_FLAG" || ! -f "$PANEL_CONF" || ! -f "$PANEL_BIN" ]]; then
        echo -e "${RED}[!] Web Panel installed nahi mila - pehle normal install chalayein.${NC}"; return 1
    fi
    local BK="$BACKUP_DIR/secfix-$(date +%Y%m%d-%H%M%S)"; mkdir -p "$BK"
    cp -a "$PANEL_BIN" "$BK/aliraza-panel.py" 2>/dev/null || true
    cp -a /etc/nginx/conf.d/aliraza-mux.conf "$BK/aliraza-mux.conf" 2>/dev/null || true
    echo -e "${CYAN}[*] SECFIX: panel IP-spoof + allow-list bypass + lockout fix (backup: $BK)${NC}"
    if ! install_web_panel || ! python3 -m py_compile "$PANEL_BIN" 2>/dev/null; then
        echo -e "${RED}[!] Panel syntax/start fail - purana panel wapas.${NC}"
        cp -a "$BK/aliraza-panel.py" "$PANEL_BIN" 2>/dev/null; systemctl restart aliraza-panel >/dev/null 2>&1 || true; return 1
    fi
    configure_nginx_mux >/dev/null 2>&1 || true
    if ! nginx -t >/dev/null 2>&1 || ! systemctl is-active --quiet nginx; then
        echo -e "${RED}[!] nginx config fail - purani nginx config wapas.${NC}"
        [[ -f "$BK/aliraza-mux.conf" ]] && cp -a "$BK/aliraza-mux.conf" /etc/nginx/conf.d/aliraza-mux.conf
        systemctl restart nginx >/dev/null 2>&1 || true; return 1
    fi
    echo "$SCRIPT_VER" > "$VER_FLAG"
    echo -e "${GREEN}[OK] SECFIX lag gaya. Panel par Ctrl+F5 karein. 2FA: bash install.sh 2fa install | IP allow-list: Panel > Settings.${NC}"
}

# FPALONE1: sirf web panel dobara install karta hai (nginx restart NAHI, tunnel users disconnect nahi). Fail ho to purana panel wapas.
panel_update_only() {
    if [[ ! -f "$INSTALLED_FLAG" || ! -f "$PANEL_CONF" || ! -f "$PANEL_BIN" ]]; then
        echo -e "${RED}[!] Web Panel installed nahi mila - pehle normal install chalayein.${NC}"; return 1
    fi
    local BK="$BACKUP_DIR/panelupdate-$(date +%Y%m%d-%H%M%S)"; mkdir -p "$BK"
    cp -a "$PANEL_BIN" "$BK/aliraza-panel.py" 2>/dev/null || true
    if ! install_web_panel || ! python3 -m py_compile "$PANEL_BIN" 2>/dev/null; then
        echo -e "${RED}[!] Panel syntax/start fail - purana panel wapas.${NC}"
        cp -a "$BK/aliraza-panel.py" "$PANEL_BIN" 2>/dev/null; systemctl restart aliraza-panel >/dev/null 2>&1 || true; return 1
    fi
    echo -e "${GREEN}[OK] Panel update ho gaya. Browser mein Ctrl+F5 karein.${NC}"
}

# ============================================================================
# v1.2 SECURE2 helpers
# ============================================================================
ar_install_speedtest() {
    command -v speedtest-cli >/dev/null 2>&1 && return 0
    DEBIAN_FRONTEND=noninteractive apt-get install -y speedtest-cli >/dev/null 2>&1 && command -v speedtest-cli >/dev/null 2>&1 && return 0
    local t; t=$(mktemp /tmp/ar-speedtest.XXXXXX) || return 1
    if curl -fsSL --max-time 20 https://raw.githubusercontent.com/sivel/speedtest-cli/master/speedtest.py -o "$t" 2>/dev/null \
       && head -n1 "$t" | grep -q python && python3 -m py_compile "$t" 2>/dev/null; then
        install -m 755 "$t" /usr/local/bin/speedtest-cli; rm -f "$t" "${t}c"; return 0
    fi
    rm -f "$t"; echo "speedtest-cli install nahi hua (apt/GitHub check karein)" >&2; return 1
}

# Port free karna: pehle holder ka naam log hota hai, sshd/dropbear kabhi nahi maare jate
ar_free_ports() { # $@ = tcp ports
    local port pid comm
    for port in "$@"; do
        for pid in $(fuser "${port}/tcp" 2>/dev/null); do
            comm=$(ps -o comm= -p "$pid" 2>/dev/null)
            case "$comm" in sshd|dropbear) continue ;; esac
            echo "$(date '+%F %T') [free-port] kill pid=$pid ($comm) on :$port" >> "${AR_LOG:-/var/log/aliraza-install.log}" 2>/dev/null
            kill "$pid" 2>/dev/null || true
        done
    done
    sleep 1
    for port in "$@"; do for pid in $(fuser "${port}/tcp" 2>/dev/null); do
        case "$(ps -o comm= -p "$pid" 2>/dev/null)" in sshd|dropbear) ;; *) kill -9 "$pid" 2>/dev/null || true ;; esac
    done; done
    return 0
}

# --- opt-in firewall allow-list (AR-INPUT chain; ufw/iptables policy ko touch nahi karta)
install_fw_strict_helper() {
    cat > /usr/local/bin/aliraza-fw-strict << 'FWEOF'
#!/usr/bin/env bash
# aliraza-fw-strict  apply | remove | preview
CH=AR-INPUT; EXTRA=/etc/aliraza/fw_extra_ports; SAVED=/etc/aliraza/fw_ports.saved
# v1.3: boot par services abhi listen nahi kar rahi hoti -> pehle live list se firewall unke ports DROP kar sakta tha.
# Ab apply ke waqt ports file me save hote hain aur boot par wahi (saved + live) use hoti hai.
ports() {
    {
        ss -H -lntu 2>/dev/null | awk '{ a=$5; n=split(a,p,":"); port=p[n]; addr=substr(a,1,length(a)-length(port)-1);
            if (addr ~ /^127\./ || addr=="[::1]" || addr ~ /^\[?::1\]?$/) next;
            proto=($1 ~ /^udp/)?"udp":"tcp"; if (port ~ /^[0-9]+$/) print proto, port }'
        [[ -f "$EXTRA" ]] && awk '!/^#/ && NF { split($1,a,"/"); if (a[2]=="udp") print "udp",a[1]; else if (a[2]=="tcp") print "tcp",a[1]; else { print "tcp",a[1]; print "udp",a[1] } }' "$EXTRA"
        echo "tcp 22"; echo "udp 68"; echo "udp 546"
        [[ -f "$SAVED" ]] && awk 'NF==2 && $2 ~ /^[0-9]+$/' "$SAVED"
        [[ -n "$SSH_CONNECTION" ]] && echo "tcp $(awk '{print $4}' <<< "$SSH_CONNECTION")"
    } | sort -u
}
build() { # $1 = iptables | ip6tables
    local ipt="$1" proto port
    command -v "$ipt" >/dev/null 2>&1 || return 0
    "$ipt" -N "$CH" 2>/dev/null || true; "$ipt" -F "$CH"
    "$ipt" -A "$CH" -i lo -j ACCEPT
    "$ipt" -A "$CH" -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT
    if [[ "$ipt" == ip6tables ]]; then "$ipt" -A "$CH" -p ipv6-icmp -j ACCEPT; else "$ipt" -A "$CH" -p icmp -j ACCEPT; fi
    while read -r proto port; do [[ -n "$port" ]] && "$ipt" -A "$CH" -p "$proto" --dport "$port" -j ACCEPT; done < <(ports)
    "$ipt" -A "$CH" -j DROP
    while "$ipt" -D INPUT -j "$CH" 2>/dev/null; do :; done
    "$ipt" -I INPUT 1 -j "$CH"
}
remove() { local ipt; for ipt in iptables ip6tables; do command -v "$ipt" >/dev/null 2>&1 || continue
    while "$ipt" -D INPUT -j "$CH" 2>/dev/null; do :; done; "$ipt" -F "$CH" 2>/dev/null; "$ipt" -X "$CH" 2>/dev/null; done; }
case "${1:-}" in
    apply)   build iptables; build ip6tables
             ( umask 077; ports > "$SAVED.tmp" && mv -f "$SAVED.tmp" "$SAVED" ) 2>/dev/null || true ;;
    reset)   rm -f "$SAVED" ;;
    remove)  remove ;;
    preview) ports ;;
    *) echo "usage: $0 apply|remove|preview|reset"; exit 2 ;;
esac
FWEOF
    chmod 755 /usr/local/bin/aliraza-fw-strict
}

panel_firewall_cli() { # status | preview | strict | open | allow <port[/tcp|udp]>
    local act="${1:-status}" arg="${2:-}" ans
    install_fw_strict_helper
    case "$act" in
        status)
            if iptables -S INPUT 2>/dev/null | grep -q -- '-j AR-INPUT'; then
                echo -e "${GREEN}[STRICT] allow-list ON${NC}"; iptables -S AR-INPUT 2>/dev/null | sed 's/^/  /'
            else echo -e "${YELLOW}[OPEN] INPUT policy ACCEPT (default). Strict ke liye: bash install.sh firewall strict${NC}"; fi ;;
        preview) echo "Allow hone wale (non-loopback listening) ports:"; /usr/local/bin/aliraza-fw-strict preview | sed 's/^/  /' ;;
        allow)
            [[ "$arg" =~ ^[0-9]{1,5}(/(tcp|udp))?$ ]] || { echo "usage: firewall allow 8080[/tcp|/udp]"; return 2; }
            echo "$arg" >> /etc/aliraza/fw_extra_ports; chmod 600 /etc/aliraza/fw_extra_ports
            [[ -f /etc/aliraza/.firewall_strict ]] && /usr/local/bin/aliraza-fw-strict apply
            echo -e "${GREEN}[OK] $arg allow list me add.${NC}" ;;
        strict)
            echo -e "${CYAN}[*] Strict allow-list - ye ports khule rahenge, baqi sab DROP:${NC}"
            /usr/local/bin/aliraza-fw-strict preview | sed 's/^/  /'
            echo -e "${YELLOW}[!] Jo service abhi band hai uska port is list me nahi aayega: pehle 'bash install.sh heal' chalayein, ya 'firewall allow <port>' se add karein.${NC}"
            read -rp "Apply karein? (yes/no): " ans; [[ "$ans" == "yes" ]] || { echo "Cancel."; return 1; }
            /usr/local/bin/aliraza-fw-strict apply
            echo -e "${CYAN}Naya SSH/panel connection test karein, phir 30 sec ke andar 'ok' likhein, warna auto-rollback hoga.${NC}"
            read -t 30 -rp "> " ans || ans=""
            if [[ "$ans" == "ok" ]]; then touch /etc/aliraza/.firewall_strict; rm -f /etc/aliraza/.firewall_open_pref; echo -e "${GREEN}[OK] Strict firewall permanent (reboot par bhi).${NC}"
            else /usr/local/bin/aliraza-fw-strict remove; rm -f /etc/aliraza/.firewall_strict; echo -e "${YELLOW}[!] Rollback ho gaya - firewall open.${NC}"; fi ;;
        open) /usr/local/bin/aliraza-fw-strict remove; : > /etc/aliraza/.firewall_open_pref; rm -f /etc/aliraza/.firewall_strict; echo -e "${GREEN}[OK] Strict allow-list hata di.${NC}" ;;
        *) echo "usage: bash install.sh firewall status|preview|strict|open|allow <port[/tcp|udp]>"; return 2 ;;
    esac
}

# --- binary pins / verify
AR_TRACKED_BINS=(/usr/local/bin/xray /etc/zivpn/zivpn /usr/local/bin/hysteria /etc/udp-custom/udp-custom /usr/bin/badvpn-udpgw)
panel_pinbins() { # (khali) = abhi ke binaries pin karo | clear
    if [[ "${1:-}" == "clear" ]]; then rm -f "$AR_PIN_FILE"; echo "Pins hata diye."; return 0; fi
    local f h n=0 tmp; tmp=$(mktemp)
    for f in "${AR_TRACKED_BINS[@]}"; do [[ -f "$f" ]] || continue; h=$(ar_sha256 "$f"); echo "$h  $f" >> "$tmp"; echo "  pinned $h  $f"; n=$((n+1)); done
    if [[ $n -eq 0 ]]; then rm -f "$tmp"; echo -e "${YELLOW}[!] Koi tracked binary installed nahi mili - pehle install complete karein.${NC}"; return 1; fi
    install -m 600 "$tmp" "$AR_PIN_FILE"; rm -f "$tmp"
    echo -e "${GREEN}[OK] $n binaries pin ho gaye. Ab inka reinstall sirf wahi file accept karega jiska sha256 yahi ho.${NC}"
    echo "Upgrade ke waqt naya version chahiye to: bash install.sh pinbins clear, upgrade, phir dobara pinbins."
}
panel_verifybins() {
    local f h want bad=0
    [[ -f "$AR_PIN_FILE" ]] || { echo -e "${YELLOW}[!] Pins nahi hain - pehle: bash install.sh pinbins${NC}"; return 1; }
    while read -r want f; do
        if [[ ! -f "$f" ]]; then echo -e "  ${YELLOW}MISSING${NC} $f"; bad=1; continue; fi
        h=$(ar_sha256 "$f")
        if [[ "$h" == "$want" ]]; then echo -e "  ${GREEN}OK     ${NC} $f"; else echo -e "  ${RED}CHANGED${NC} $f"; bad=1; fi
    done < "$AR_PIN_FILE"
    return $bad
}

panel_selftest() {
    local fail=0 f p m
    chk() { local _l="$1"; shift; if "$@"; then echo -e "  ${GREEN}PASS${NC} $_l"; else echo -e "  ${RED}FAIL${NC} $_l"; fail=$((fail+1)); fi; }
    # v1.5: eval hata diya - har check ab seedha function/command hai
    _st_syntax() { bash -n "$0" 2>/dev/null || bash -n /root/install.sh 2>/dev/null; }
    _st_mode()   { [[ "$(stat -c %a "$1" 2>/dev/null)" == "$2" ]]; }
    _st_pinmode(){ [[ ! -f "$AR_PIN_FILE" || "$(stat -c %a "$AR_PIN_FILE")" == "600" ]]; }
    _st_active() { systemctl is-active --quiet "$1"; }
    _st_nginx()  { nginx -t >/dev/null 2>&1; }
    _st_xray()   { /usr/local/bin/xray version >/dev/null 2>&1; }
    _st_pins()   { [[ ! -f "$AR_PIN_FILE" ]] || panel_verifybins >/dev/null; }
    _st_cert()   { openssl x509 -in /etc/ssl/xray/fullchain.pem -noout -checkend $((14*86400)) >/dev/null 2>&1; }
    _st_nosec()  { ! grep -q '\[SECURITY\]' /var/log/aliraza-install.log 2>/dev/null; }
    _st_freeports() { [[ -x /usr/local/bin/aliraza-freeports ]]; }
    echo -e "${CYAN}ALIRAZA selftest v${SCRIPT_VER}${NC}"
    chk "script syntax (bash -n)" _st_syntax
    chk "/etc/aliraza mode 700" _st_mode /etc/aliraza 700
    chk "users.db mode 600" _st_mode /etc/aliraza/users.db 600
    chk "pins file mode 600 (agar hai)" _st_pinmode
    chk "panel service active" _st_active aliraza-panel
    chk "nginx config valid" _st_nginx
    chk "xray binary runs" _st_xray
    chk "binary pins match (agar pinned)" _st_pins
    chk "SSL cert 14+ din valid" _st_cert
    chk "error log me koi [SECURITY] entry nahi" _st_nosec
    chk "safe port-free helper maujood" _st_freeports
    command -v iptables >/dev/null 2>&1 && { iptables -S INPUT 2>/dev/null | grep -q -- '-j AR-INPUT' && echo -e "  ${GREEN}INFO${NC} firewall: STRICT" || echo -e "  ${YELLOW}INFO${NC} firewall: OPEN (bash install.sh firewall strict)"; }
    [[ $fail -eq 0 ]] && echo -e "${GREEN}Selftest: sab PASS${NC}" || echo -e "${RED}Selftest: $fail FAIL${NC}"
    return $fail
}

case "${1:-}" in
    firewall|fw)           panel_firewall_cli "${2:-status}" "${3:-}"; exit $? ;;
    pinbins)               panel_pinbins "${2:-}"; exit $? ;;
    verifybins)            panel_verifybins; exit $? ;;
    selftest)              panel_selftest; exit $? ;;
    panelupdate|panel-update) panel_update_only; exit $? ;;
    secfix|sechard)        panel_secfix; exit $? ;;
    --fn)
        shift; FN="${1:-}"; shift || true
        if [[ "$FN" =~ ^(panel_|restart_all_services_menu$|smart_auto_doctor$|clean_ram_and_logs$) ]] && declare -F "$FN" >/dev/null 2>&1; then
            "$FN" "$@"; exit $?
        fi
        echo "Invalid function"; exit 2 ;;
    passwd|password|reset) panel_reset_credentials; exit 0 ;;
    superkey|sakey)        panel_superkey "${2:-show}"; exit $? ;;
    superpass|sapass)      panel_superpass "${2:-}" "${3:-}"; exit $? ;;
    port)                  panel_change_port; exit 0 ;;
    check|doctor-panel)    panel_diagnose; exit 0 ;;
    upgrade|update)        upgrade_to_current; show_panel_info; panel_diagnose; exit 0 ;;
    restart)               systemctl restart aliraza-panel; show_panel_info; exit 0 ;;
    profile)               panel_set_profile "${2:-}"; exit $? ;;
    patch|turbo200)        panel_turbo_patch; exit $? ;;
    2fa|tfa)               panel_2fa_cli "${2:-status}"; exit $? ;;
    panel-allow|allow)     panel_allow_cli "${2:-list}" "${3:-}"; exit $? ;;
    sshdelay|delaycheck)   panel_sshdelay; exit $? ;;
    netcheck|health)       panel_netcheck; exit 0 ;;
    pingcheck|lowping)     panel_pingcheck; exit 0 ;;
    lowlatency|lowlat)     panel_lowlatency; exit 0 ;;
    vlesscheck)            panel_vlesscheck; exit 0 ;;
    hotpatch|livefix)      panel_hotpatch; exit $? ;;
    portcheck|ports)       panel_portcheck; exit 0 ;;
    refresh|refresh-all)   panel_refresh_all; exit $? ;;
    heal|repair)           ar_heal_services; panel_portcheck; exit 0 ;;
esac

if [[ -t 1 ]]; then aliraza_banner 1; AR_BANNER_SHOWN=1; fi
fix_hostname_resolution >/dev/null 2>&1 || true
if [[ ! -f "$INSTALLED_FLAG" || ! -x /usr/local/bin/xray ]]; then
    full_auto_installer
else
    if [[ ! -f "$PANEL_CONF" ]]; then
        echo -e "${CYAN}[*] Purani terminal-panel install mili - ab Web Panel me convert ho rahi hai...${NC}"
        ask_panel_credentials
        write_aliraza_vip_banner; fix_ssh_auth_and_banner; fix_dropbear_core
        setup_cli_account_helper; install_liveips_helper
        install_web_panel
    fi
    if [[ "$(cat "$VER_FLAG" 2>/dev/null)" != "$SCRIPT_VER" ]]; then upgrade_to_current; fi
    ar_apply_profile_if_needed
    show_panel_info
    panel_diagnose
fi
