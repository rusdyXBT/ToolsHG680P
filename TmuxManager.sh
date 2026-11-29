#!/bin/bash
# TmuxManager — kelola sesi tmux model biasa: daftar nomor + ketik pilihan.
# Ga pake mode raw/panah — semua input ketikan normal + Enter, kayak shell biasa.
# Sesi baru SELALU mulai di $HOME, bukan di folder tempat script dijalanin.
# Murni bash + ANSI 256 warna, tanpa dependensi.

# ===== TEMA =====
N='\033[0m'; B='\033[1m'; D='\033[0;90m'; W='\033[1;37m'
C1='\033[1;38;5;213m'; C2='\033[1;38;5;177m'; C3='\033[1;38;5;141m'
C4='\033[1;38;5;111m'; C5='\033[1;38;5;81m'
GRN='\033[1;38;5;84m'; YEL='\033[1;38;5;221m'; RED='\033[1;38;5;203m'; ORG='\033[1;38;5;215m'

term_w() {
    local c
    c=$(tput cols 2>/dev/null || echo 52)
    [[ $c -gt 62 ]] && c=62
    [[ $c -lt 36 ]] && c=36
    echo $((c - 2))
}
repeat() { local s="" i; for ((i=0; i<$1; i++)); do s+="$2"; done; echo "$s"; }

banner() {
    local w=$(term_w) bp sp
    bp=$(( (w - 42) / 2 + 2 ))
    sp=$(( (w - 13) / 2 + 2 ))
    [[ $bp -lt 0 ]] && bp=0
    [[ $sp -lt 0 ]] && sp=0
    printf '%*s%b\n' $bp '' "${C1}█████████  ███   ███  ██     ██  ██     ██${N}"
    printf '%*s%b\n' $bp '' "${C1}   ███     ████ ████  ██     ██   ██   ██ ${N}"
    printf '%*s%b\n' $bp '' "${C2}   ███     ██ █ █ ██  ██     ██    ██ ██  ${N}"
    printf '%*s%b\n' $bp '' "${C3}   ███     ██  █  ██  ██     ██     ███   ${N}"
    printf '%*s%b\n' $bp '' "${C4}   ███     ██     ██  ██     ██    ██ ██  ${N}"
    printf '%*s%b\n' $bp '' "${C5}   ███     ██     ██  ██     ██   ██   ██ ${N}"
    printf '%*s%b\n' $bp '' "${C5}   ███     ██     ██   ███████   ██     ██${N}"
    printf '%*s%b\n' $sp '' "${C2}${B}M A N A G E R${N}"
    echo ""
}

stats_box() {
    local w=$(term_w) bar n ram disk temp up_s up ip ssid tcol
    bar=$(repeat $((w - 4)) "-")
    n=$(tmux list-sessions 2>/dev/null | wc -l)
    ram=$(free -m 2>/dev/null | awk '/Mem:/ {printf "%d/%dMB", $3, $2}')
    disk=$(df -h / 2>/dev/null | awk 'NR==2 {print $4}')
    [[ -z "$disk" || "$disk" == "0" ]] && disk=$(df -h "$HOME" 2>/dev/null | awk 'NR==2 {print $4}')
    temp=""; tcol="$GRN"
    if [[ -r /sys/class/thermal/thermal_zone0/temp ]]; then
        temp=$(($(cat /sys/class/thermal/thermal_zone0/temp) / 1000))
        [[ $temp -ge 70 ]] && tcol="$RED" || { [[ $temp -ge 55 ]] && tcol="$ORG"; }
        temp=$(printf ' | SUHU %b%sC%b' "$tcol" "$temp" "$N")
    fi
    up_s=$(cut -d. -f1 /proc/uptime 2>/dev/null || echo 0)
    up="Up $((up_s / 3600))j$(((up_s % 3600) / 60))m"
    ip=$(ip route get 1.1.1.1 2>/dev/null | grep -oP 'src \K[0-9.]+' | head -1)
    [[ -z "$ip" ]] && ip=$(hostname -I 2>/dev/null | awk '{print $1}')
    ssid=$(timeout 1 nmcli -t -f ACTIVE,SSID dev wifi 2>/dev/null | grep '^yes' | cut -d':' -f2)
    echo -e "  ${C1}+${bar}+${N}"
    box_line "HOST $(hostname) | JAM $(date '+%H:%M') | SESI $n aktif"
    box_line "RAM  $ram"
    box_line "DISK sisa $disk | $up$temp"
    box_line "IP   ${ip:-no-ip}${ssid:+ | SSID $ssid}"
    echo -e "  ${C1}+${bar}+${N}"
    echo ""
}

box_line() {
    local t="$1" inner=$(($(term_w) - 6)) fill vis
    vis=$(printf '%s' "$t" | sed $'s/\033\\[[0-9;]*m//g')
    [[ ${#vis} -gt $inner ]] && { t="${vis:0:$inner}"; vis="$t"; }
    fill=$((inner - ${#vis}))
    printf "  ${C1}|${N} ${W}%s%*s${N} ${C1}|${N}\n" "$t" "$fill" ""
}

header() { clear; banner; stats_box; }

setup_conf() {
    # Pasang conf polos ToolsHG680P biar masuk sesi tampilannya kayak shell
    # biasa (status bar mati). Conf lama dibackup ke ~/.tmux.conf.bak.
    # Berlaku buat server tmux yang BARU mulai; server yang udah jalan
    # tetap pake tampilan lama sampai dia mati sendiri.
    local src
    src="$(cd "$(dirname "$0")" 2>/dev/null && pwd)/tmux.conf"
    [[ -f "$src" ]] || return
    if [[ -f "$HOME/.tmux.conf" ]] && ! grep -q 'ToolsHG680P' "$HOME/.tmux.conf" 2>/dev/null; then
        cp "$HOME/.tmux.conf" "$HOME/.tmux.conf.bak" 2>/dev/null
        cp "$src" "$HOME/.tmux.conf" 2>/dev/null
    elif [[ ! -f "$HOME/.tmux.conf" ]]; then
        cp "$src" "$HOME/.tmux.conf" 2>/dev/null
    fi
}

read_sessions() {
    tmux list-sessions -F '#{session_name}|#{session_windows}|#{session_attached}|#{session_created}|#{session_activity}' 2>/dev/null
}
fmt_time() { date -d "@$1" '+%d %b %H:%M' 2>/dev/null || echo "-"; }

print_sessions() { # ngisi array global NAMES, cetak daftar bernomor
    NAMES=()
    local name wins att crt act idx=1 dot
    if ! tmux list-sessions >/dev/null 2>&1; then
        echo -e "  ${D}Belum ada sesi. Bikin baru aja.${N}"
        return
    fi
    while IFS='|' read -r name wins att crt act; do
        [[ $att -gt 0 ]] && dot="${GRN}o${N}" || dot="${D}o${N}"
        printf "  ${C5}%-3s${N} %b %-16s ${D}%s win - aktif %s${N}\n" \
            "$idx." "$dot" "$name" "$wins" "$(fmt_time $act)"
        NAMES+=("$name"); ((idx++))
    done < <(read_sessions)
}

create_session() {
    local name
    echo -n -e "  ${GRN}Nama sesi baru: ${N}"
    read -r name
    [[ -z "$name" ]] && { echo -e "  ${D}Batal.${N}"; sleep 1; return; }
    if tmux new-session -d -s "$name" -c "$HOME" 2>/dev/null; then
        echo -e "  ${GRN}OK - sesi '$name' dibuat di HOME, langsung masuk...${N}"
        sleep 1
        tmux attach-session -t "$name"
    else
        echo -e "  ${RED}Gagal - nama sudah dipakai.${N}"
        sleep 1
    fi
}

delete_session() {
    print_sessions
    [[ ${#NAMES[@]} -eq 0 ]] && { sleep 1; return; }
    local pick yn target
    echo -n -e "  ${C5}Nomor sesi buat dihapus [Enter = batal]: ${N}"
    read -r pick
    if [[ -n "$pick" && "$pick" -gt 0 && "$pick" -le "${#NAMES[@]}" ]] 2>/dev/null; then
        target="${NAMES[$((pick - 1))]}"
        echo -n -e "  ${RED}${B}Hapus sesi '$target'? [y/n] ${N}"
        read -r yn
        if [[ "$yn" == "y" || "$yn" == "Y" ]]; then
            tmux kill-session -t "$target"
            echo -e "  ${GRN}OK - sesi '$target' dihapus.${N}"
        else
            echo -e "  ${D}Batal.${N}"
        fi
        sleep 1
    fi
}

enter_session() {
    print_sessions
    [[ ${#NAMES[@]} -eq 0 ]] && { sleep 1; return; }
    local pick
    echo -n -e "  ${C5}Nomor sesi buat masuk [Enter = kembali]: ${N}"
    read -r pick
    if [[ -n "$pick" && "$pick" -gt 0 && "$pick" -le "${#NAMES[@]}" ]] 2>/dev/null; then
        tmux attach-session -t "${NAMES[$((pick - 1))]}"
    fi
}

main() {
    setup_conf
    local choice
    while true; do
        header
        echo -e "  ${B}SESI AKTIF${N}   ${GRN}o${N}${D} attached  ${N}o${D} detached${N}"
        print_sessions
        echo ""
        echo -e "  ${B}MENU${N}"
        echo -e "  ${C5}1${N}  Lihat & Masuk Sesi"
        echo -e "  ${GRN}2${N}  Buat Sesi Baru"
        echo -e "  ${ORG}3${N}  Hapus Sesi"
        echo -e "  ${RED}4${N}  Keluar"
        echo ""
        echo -n -e "  ${C1}Pilih menu [1-4]: ${N}"
        read -r choice
        case "$choice" in
            1) enter_session ;;
            2) create_session ;;
            3) delete_session ;;
            4|q|Q) echo -e "${YEL}Keluar...${N}"; exit 0 ;;
        esac
    done
}

main
