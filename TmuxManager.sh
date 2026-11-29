#!/bin/bash
# TmuxManager — kelola sesi tmux: liat & masuk, bikin, hapus.
# Navigasi: panah ↑/↓ + Enter, ATAU pencet nomornya langsung, q keluar.
# Murni bash + ANSI, tanpa dependensi. Boks header pake ASCII biar selalu
# rata di semua terminal HP.

# ===== TEMA (ganti di sini aja) =====
ACC='\033[1;35m'      # aksen utama (ungu)
ACC2='\033[1;36m'     # aksen kedua (cyan)
HL='\033[1;37;48;5;24m'  # latar baris terpilih
W='\033[1;37m'; D='\033[0;90m'; G='\033[1;32m'; R='\033[1;31m'; Y='\033[1;33m'
B='\033[1m'; N='\033[0m'

term_w() {
    local c
    c=$(tput cols 2>/dev/null || echo 52)
    [[ $c -gt 58 ]] && c=58
    [[ $c -lt 36 ]] && c=36
    echo $((c - 2))
}

repeat() { local s="" i; for ((i=0; i<$1; i++)); do s+="$2"; done; echo "$s"; }

stats_line1() {
    local n
    n=$(tmux list-sessions 2>/dev/null | wc -l)
    echo "$(hostname) | $n sesi aktif | $(date '+%H:%M')"
}
stats_line2() {
    local ram disk temp up_h up_m uptime_s
    ram=$(free -m 2>/dev/null | awk '/Mem:/ {printf "%d/%dMB", $3, $2}')
    disk=$(df -h / 2>/dev/null | awk 'NR==2 {print $4}')
    temp=""
    [[ -r /sys/class/thermal/thermal_zone0/temp ]] && temp=" | $(($(cat /sys/class/thermal/thermal_zone0/temp) / 1000))C"
    uptime_s=$(cut -d. -f1 /proc/uptime 2>/dev/null || echo 0)
    up_h=$((uptime_s / 3600)); up_m=$(((uptime_s % 3600) / 60))
    echo "RAM $ram | Disk sisa $disk | Up ${up_h}j${up_m}m$temp"
}
stats_line3() {
    local ip ssid
    ip=$(ip route get 1.1.1.1 2>/dev/null | grep -oP 'src \K[0-9.]+' | head -1)
    [[ -z "$ip" ]] && ip=$(hostname -I 2>/dev/null | awk '{print $1}')
    ssid=$(timeout 1 nmcli -t -f ACTIVE,SSID dev wifi 2>/dev/null | grep '^yes' | cut -d':' -f2)
    echo "${ip:-no-ip}${ssid:+ | $ssid}"
}

box_line() { # $1 teks ASCII, $2 warna teks
    local t="$1" inner=$(($(term_w) - 4)) fill
    [[ ${#t} -gt $inner ]] && t="${t:0:$inner}"
    fill=$((inner - ${#t}))
    printf "${ACC}|${N} %b%s%*s ${ACC}|${N}\n" "$2" "$t" "$fill" ""
}

header() {
    clear
    local w=$(term_w) bar
    bar=$(repeat $((w - 2)) "-")
    echo -e "${ACC}+${bar}+${N}"
    box_line "TMUX MANAGER" "${ACC2}${B}"
    box_line "$(stats_line1)" "${D}"
    box_line "$(stats_line2)" "${D}"
    box_line "$(stats_line3)" "${D}"
    echo -e "${ACC}+${bar}+${N}"
    echo ""
}

menu() {
    local options=("Lihat & Masuk Sesi" "Buat Sesi Baru" "Hapus Sesi" "Keluar")
    local selected=0 key i w label
    while true; do
        header
        w=$(term_w)
        for i in "${!options[@]}"; do
            label="$((i+1))  ${options[$i]}"
            if [[ $i -eq $selected ]]; then
                printf "  ${ACC}>${N} ${HL} %-*s ${N}\n" $((w - 7)) "$label"
            else
                printf "    ${D}%-*s${N}\n" $((w - 7)) "$label"
            fi
        done
        echo ""
        echo -e "  ${D}panah: pindah - Enter: pilih - nomor: langsung - q: keluar${N}"
        read -rsn1 key
        case "$key" in
            $'\x1B')
                read -rsn2 -t 0.1 key
                case "$key" in
                    '[A') ((selected--)); [[ $selected -lt 0 ]] && selected=$((${#options[@]} - 1)) ;;
                    '[B') ((selected++)); [[ $selected -ge ${#options[@]} ]] && selected=0 ;;
                esac ;;
            '') run_option $selected; selected=0 ;;
            [1-4]) run_option $(($key - 1)); selected=0 ;;
            q|Q) exit 0 ;;
        esac
    done
}

run_option() {
    case $1 in
        0) list_sessions ;;
        1) create_session ;;
        2) delete_session ;;
        3) echo -e "${Y}Keluar...${N}"; exit 0 ;;
    esac
}

read_sessions() {
    tmux list-sessions -F '#{session_name}|#{session_windows}|#{session_attached}|#{session_created}|#{session_activity}' 2>/dev/null
}

fmt_time() { date -d "@$1" '+%d %b %H:%M' 2>/dev/null || echo "-"; }

list_sessions() {
    header
    echo -e "  ${B}${W}DAFTAR SESI${N}   ${G}o${N}${D} attached  ${N}o${D} detached${N}"
    echo -e "  ${ACC}$(repeat $(($(term_w) - 4)) "-")${N}"
    local names=() name wins att crt act idx=1 dot
    if ! tmux list-sessions >/dev/null 2>&1; then
        echo -e "  ${D}Tidak ada sesi aktif.${N}"
    else
        while IFS='|' read -r name wins att crt act; do
            [[ $att -gt 0 ]] && dot="${G}o${N}" || dot="${D}o${N}"
            printf "  ${ACC2}%-3s${N} %b %-16s ${D}%s win - buat %s - aktif %s${N}\n" \
                "$idx." "$dot" "$name" "$wins" "$(fmt_time $crt)" "$(fmt_time $act)"
            names+=("$name"); ((idx++))
        done < <(read_sessions)
    fi
    echo ""
    echo -n -e "  ${ACC2}Nomor sesi buat masuk [Enter = kembali]: ${N}"
    read -r pick
    if [[ -n "$pick" && "$pick" -gt 0 && "$pick" -le "${#names[@]}" ]] 2>/dev/null; then
        tmux attach-session -t "${names[$((pick - 1))]}"
    fi
}

create_session() {
    header
    echo -n -e "  ${ACC2}Nama sesi baru: ${N}"
    read -r name
    if [[ -n "$name" ]] && tmux new-session -d -s "$name" 2>/dev/null; then
        echo -e "  ${G}OK - sesi '$name' dibuat.${N}"
    else
        echo -e "  ${R}Gagal - nama kosong atau sudah dipakai.${N}"
    fi
    read -n 1 -s -r -p "  [tekan apa aja buat kembali]"
}

delete_session() {
    header
    echo -e "  ${B}${W}HAPUS SESI${N}"
    echo -e "  ${ACC}$(repeat $(($(term_w) - 4)) "-")${N}"
    local names=() name wins att crt act idx=1
    if ! tmux list-sessions >/dev/null 2>&1; then
        echo -e "  ${D}Tidak ada sesi aktif.${N}"
    else
        while IFS='|' read -r name wins att crt act; do
            printf "  ${ACC2}%-3s${N} %s\n" "$idx." "$name"
            names+=("$name"); ((idx++))
        done < <(read_sessions)
    fi
    echo ""
    echo -n -e "  ${ACC2}Nomor sesi buat dihapus [Enter = batal]: ${N}"
    read -r pick
    if [[ -n "$pick" && "$pick" -gt 0 && "$pick" -le "${#names[@]}" ]] 2>/dev/null; then
        local target="${names[$((pick - 1))]}" yn
        echo -n -e "  ${R}${B}Hapus sesi '$target'? [y/n] ${N}"
        read -rsn1 yn; echo ""
        if [[ "$yn" == "y" || "$yn" == "Y" ]]; then
            tmux kill-session -t "$target"
            echo -e "  ${G}OK - sesi '$target' dihapus.${N}"
        else
            echo -e "  ${D}Batal.${N}"
        fi
        read -n 1 -s -r -p "  [tekan apa aja buat kembali]"
    fi
}

menu
