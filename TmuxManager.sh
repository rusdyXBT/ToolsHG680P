#!/bin/bash
# TmuxManager — kelola sesi tmux: liat & masuk, bikin, hapus.
# Navigasi: panah atas/bawah + Enter, ATAU pencet nomornya langsung, q keluar.
# Murni bash + ANSI 256 warna, tanpa dependensi.

# ===== TEMA =====
N='\033[0m'; B='\033[1m'; D='\033[0;90m'
C1='\033[38;5;213m'  # pink
C2='\033[38;5;177m'  # ungu muda
C3='\033[38;5;141m'  # ungu
C4='\033[38;5;111m'  # biru
C5='\033[38;5;81m'   # cyan
GRN='\033[38;5;84m'; YEL='\033[38;5;221m'; RED='\033[38;5;203m'; ORG='\033[38;5;215m'
HL='\033[1;37;48;5;24m'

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
    bp=$(( (w - 31) / 2 + 2 ))
    sp=$(( (w - 13) / 2 + 2 ))
    [[ $bp -lt 0 ]] && bp=0
    [[ $sp -lt 0 ]] && sp=0
    printf '%*s%b\n' $bp '' "${C1}███████ █     █ █     █ █     █${N}"
    printf '%*s%b\n' $bp '' "${C2}  ███   ██   ██ █     █  █   █ ${N}"
    printf '%*s%b\n' $bp '' "${C3}  ███   █ █ █ █ █     █   █ █  ${N}"
    printf '%*s%b\n' $bp '' "${C4}  ███   █  █  █ █     █  █   █ ${N}"
    printf '%*s%b\n' $bp '' "${C5}  ███   █     █  █████  █     █${N}"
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
    printf "  ${C1}|${N} ${D}%s%*s${N} ${C1}|${N}\n" "$t" "$fill" ""
}

header() { clear; banner; stats_box; }

menu() {
    local options=("Lihat & Masuk Sesi" "Buat Sesi Baru" "Hapus Sesi" "Keluar")
    local accents=("$C5" "$GRN" "$ORG" "$RED")
    local selected=0 key i w label
    while true; do
        header
        w=$(term_w)
        for i in "${!options[@]}"; do
            label="$((i+1))  ${options[$i]}"
            if [[ $i -eq $selected ]]; then
                printf "  ${C1}>${N} ${HL} %-*s ${N}\n" $((w - 7)) "$label"
            else
                printf "    %b%-*s${N}\n" "${accents[$i]}" $((w - 7)) "$label"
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
        3) echo -e "${YEL}Keluar...${N}"; exit 0 ;;
    esac
}

read_sessions() {
    tmux list-sessions -F '#{session_name}|#{session_windows}|#{session_attached}|#{session_created}|#{session_activity}' 2>/dev/null
}
fmt_time() { date -d "@$1" '+%d %b %H:%M' 2>/dev/null || echo "-"; }

list_sessions() {
    header
    echo -e "  ${B}DAFTAR SESI${N}   ${GRN}o${N}${D} attached  ${N}o${D} detached${N}"
    echo -e "  ${C3}$(repeat $(($(term_w) - 4)) "-")${N}"
    local names=() name wins att crt act idx=1 dot
    if ! tmux list-sessions >/dev/null 2>&1; then
        echo -e "  ${D}Tidak ada sesi aktif.${N}"
    else
        while IFS='|' read -r name wins att crt act; do
            [[ $att -gt 0 ]] && dot="${GRN}o${N}" || dot="${D}o${N}"
            printf "  ${C5}%-3s${N} %b %-16s ${D}%s win - buat %s - aktif %s${N}\n" \
                "$idx." "$dot" "$name" "$wins" "$(fmt_time $crt)" "$(fmt_time $act)"
            names+=("$name"); ((idx++))
        done < <(read_sessions)
    fi
    echo ""
    echo -n -e "  ${C5}Nomor sesi buat masuk [Enter = kembali]: ${N}"
    read -r pick
    if [[ -n "$pick" && "$pick" -gt 0 && "$pick" -le "${#names[@]}" ]] 2>/dev/null; then
        tmux attach-session -t "${names[$((pick - 1))]}"
    fi
}

create_session() {
    header
    echo -n -e "  ${GRN}Nama sesi baru: ${N}"
    read -r name
    if [[ -n "$name" ]] && tmux new-session -d -s "$name" 2>/dev/null; then
        echo -e "  ${GRN}OK - sesi '$name' dibuat.${N}"
    else
        echo -e "  ${RED}Gagal - nama kosong atau sudah dipakai.${N}"
    fi
    read -n 1 -s -r -p "  [tekan apa aja buat kembali]"
}

delete_session() {
    header
    echo -e "  ${B}HAPUS SESI${N}"
    echo -e "  ${C3}$(repeat $(($(term_w) - 4)) "-")${N}"
    local names=() name wins att crt act idx=1
    if ! tmux list-sessions >/dev/null 2>&1; then
        echo -e "  ${D}Tidak ada sesi aktif.${N}"
    else
        while IFS='|' read -r name wins att crt act; do
            printf "  ${C5}%-3s${N} %s\n" "$idx." "$name"
            names+=("$name"); ((idx++))
        done < <(read_sessions)
    fi
    echo ""
    echo -n -e "  ${C5}Nomor sesi buat dihapus [Enter = batal]: ${N}"
    read -r pick
    if [[ -n "$pick" && "$pick" -gt 0 && "$pick" -le "${#names[@]}" ]] 2>/dev/null; then
        local target="${names[$((pick - 1))]}" yn
        echo -n -e "  ${RED}${B}Hapus sesi '$target'? [y/n] ${N}"
        read -rsn1 yn; echo ""
        if [[ "$yn" == "y" || "$yn" == "Y" ]]; then
            tmux kill-session -t "$target"
            echo -e "  ${GRN}OK - sesi '$target' dihapus.${N}"
        else
            echo -e "  ${D}Batal.${N}"
        fi
        read -n 1 -s -r -p "  [tekan apa aja buat kembali]"
    fi
}

menu
