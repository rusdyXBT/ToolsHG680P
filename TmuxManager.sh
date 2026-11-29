#!/bin/bash
# TmuxManager — kelola sesi tmux: liat & masuk, bikin, hapus.
# Navigasi: panah ↑/↓ + Enter, ATAU pencet nomornya langsung, q keluar.
# Murni bash + ANSI — ringan, tanpa animasi, tanpa dependensi.

# ===== TEMA (ganti di sini aja) =====
ACC='\033[1;35m'      # aksen utama (ungu)
ACC2='\033[1;36m'     # aksen kedua (cyan)
HL='\033[1;37;48;5;24m'  # latar baris terpilih
W='\033[1;37m'; D='\033[0;90m'; G='\033[1;32m'; R='\033[1;31m'; Y='\033[1;33m'
B='\033[1m'; N='\033[0m'

cols() { local c; c=$(tput cols 2>/dev/null || echo 60); [[ $c -gt 60 ]] && c=60; [[ $c -lt 30 ]] && c=30; echo $c; }
pad() { printf "%-*s" "$1" "$2"; }

header() {
    clear
    local W=$(cols) count
    count=$(tmux list-sessions 2>/dev/null | wc -l)
    if [[ $W -lt 40 ]]; then
        echo -e "${ACC2}${B}▚ TMUX MANAGER${N} ${D}· $(hostname) · ${count} sesi · $(date '+%H:%M')${N}"
        echo ""
        return
    fi
    local inner=$((W - 2)) line
    line=$(printf '─%.0s' $(seq 1 $inner))
    echo -e "${ACC}╭${line}╮${N}"
    printf "${ACC}│${N}  ${ACC2}${B}%-*s${N}${ACC}│${N}\n" $((inner - 2)) "▚ TMUX MANAGER"
    printf "${ACC}│${N}  ${D}%-*s${N}${ACC}│${N}\n" $((inner - 2)) "$(hostname) · ${count} sesi aktif · $(date '+%H:%M')"
    echo -e "${ACC}╰${line}╯${N}"
    echo ""
}

menu() {
    local options=("Lihat & Masuk Sesi" "Buat Sesi Baru" "Hapus Sesi" "Keluar")
    local selected=0 key i W label
    while true; do
        header
        W=$(cols)
        for i in "${!options[@]}"; do
            label="$((i+1))  ${options[$i]}"
            if [[ $i -eq $selected ]]; then
                echo -e "  ${ACC}❯${N} ${HL} $(pad $((W - 7)) "$label") ${N}"
            else
                echo -e "    ${D}$(pad $((W - 7)) "$label")${N}"
            fi
        done
        echo ""
        echo -e "  ${D}↑/↓ pindah · Enter pilih · nomor = langsung · q keluar${N}"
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

# Baca sesi sekali, format: nama|windows|attached|dibuat|aktivitas
read_sessions() {
    tmux list-sessions -F '#{session_name}|#{session_windows}|#{session_attached}|#{session_created}|#{session_activity}' 2>/dev/null
}

fmt_time() { date -d "@$1" '+%d %b %H:%M' 2>/dev/null || echo "-"; }

list_sessions() {
    header
    echo -e "  ${B}${W}DAFTAR SESI${N}   ${G}●${N}${D} attached  ${N}○${D} detached${N}"
    echo -e "  ${ACC}$(printf '─%.0s' $(seq 1 $(($(cols) - 4))))${N}"
    local names=() name wins att crt act idx=1 dot
    if ! tmux list-sessions >/dev/null 2>&1; then
        echo -e "  ${D}Tidak ada sesi aktif.${N}"
    else
        while IFS='|' read -r name wins att crt act; do
            [[ $att -gt 0 ]] && dot="${G}●${N}" || dot="${D}○${N}"
            printf "  ${ACC2}%-3s${N} %b %-16s ${D}%s win · buat %s · aktif %s${N}\n" \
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
        echo -e "  ${G}✓ Sesi '$name' dibuat.${N}"
    else
        echo -e "  ${R}✗ Gagal — nama kosong atau sudah dipakai.${N}"
    fi
    read -n 1 -s -r -p "  [tekan apa aja buat kembali]"
}

delete_session() {
    header
    echo -e "  ${B}${W}HAPUS SESI${N}"
    echo -e "  ${ACC}$(printf '─%.0s' $(seq 1 $(($(cols) - 4))))${N}"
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
            echo -e "  ${G}✓ Sesi '$target' dihapus.${N}"
        else
            echo -e "  ${D}Batal.${N}"
        fi
        read -n 1 -s -r -p "  [tekan apa aja buat kembali]"
    fi
}

menu
