#!/bin/bash
# TmuxManager — kelola sesi tmux.
# Kontrol: panah atas/bawah + Enter, ATAU pencet nomornya (langsung jalan),
# q = kembali/keluar. Nama sesi baru diketik biasa + Enter.
# Sesi baru SELALU mulai di $HOME. Kalo script jalan DI DALAM tmux, masuk
# sesi pake switch-client (attach biasa ditolak tmux kalo nested).
# Murni bash + ANSI 256 warna, tanpa dependensi.

# ===== TEMA =====
N='\033[0m'; B='\033[1m'; D='\033[0;90m'; W='\033[1;37m'
C1='\033[1;38;5;213m'; C2='\033[1;38;5;177m'; C3='\033[1;38;5;141m'
C4='\033[1;38;5;111m'; C5='\033[1;38;5;81m'
GRN='\033[1;38;5;84m'; YEL='\033[1;38;5;221m'; RED='\033[1;38;5;203m'; ORG='\033[1;38;5;215m'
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
    # Pasang conf polos ToolsHG680P: masuk sesi tampilannya kayak shell
    # biasa (status bar mati). Conf lama dibackup ke ~/.tmux.conf.bak.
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
    tmux list-sessions -F '#{session_name}|#{session_windows}|#{session_attached}|#{session_activity}' 2>/dev/null
}
fmt_time() { date -d "@$1" '+%d %b %H:%M' 2>/dev/null || echo "-"; }

load_sessions() { # isi NAMES + cetak daftar (dipake header menu utama)
    NAMES=()
    local name wins att act dot
    while IFS='|' read -r name wins att act; do
        [[ $att -gt 0 ]] && dot="${GRN}o${N}" || dot="${D}o${N}"
        printf "  ${C5}%-3s${N} %b %-16s ${D}%s win - aktif %s${N}\n" \
            "$((${#NAMES[@]} + 1))." "$dot" "$name" "$wins" "$(fmt_time $act)"
        NAMES+=("$name")
    done < <(read_sessions)
    [[ ${#NAMES[@]} -eq 0 ]] && echo -e "  ${D}Belum ada sesi. Bikin baru aja.${N}"
}

enter_target() { # $1 = nama sesi
    if [[ -n "$TMUX" ]]; then
        # Di dalam tmux: attach ditolak, wajib switch-client.
        tmux switch-client -t "$1" && exit 0
        echo -e "  ${RED}Gagal pindah ke sesi '$1'.${N}"
        sleep 1
    else
        tmux attach-session -t "$1"
    fi
}

# Menu generik: panah + Enter, nomor = langsung pilih, q = batal (-1).
# $1 = judul; sisa argumen = label item. Hasil: index terpilih di stdout.
pick_menu() {
    local title="$1"; shift
    local items=("$@") selected=0 key i w label
    while true; do
        header
        echo -e "  ${B}${title}${N}"
        echo ""
        w=$(term_w)
        for i in "${!items[@]}"; do
            label="$((i+1))  ${items[$i]}"
            if [[ $i -eq $selected ]]; then
                printf "  ${C1}>${N} ${HL} %-*s ${N}\n" $((w - 7)) "$label"
            else
                printf "    ${W}%-*s${N}\n" $((w - 7)) "$label"
            fi
        done
        echo ""
        echo -e "  ${D}panah: pindah - Enter: pilih - nomor: langsung - q: kembali${N}"
        read -rsn1 key
        case "$key" in
            $'\x1B')
                read -rsn2 -t 0.1 key
                case "$key" in
                    '[A') ((selected--)); [[ $selected -lt 0 ]] && selected=$((${#items[@]} - 1)) ;;
                    '[B') ((selected++)); [[ $selected -ge ${#items[@]} ]] && selected=0 ;;
                esac ;;
            '') PICK=$selected; return ;;
            [1-9])
                if [[ $key -le ${#items[@]} ]]; then PICK=$((key - 1)); return; fi ;;
            q|Q) PICK=-1; return ;;
        esac
    done
}

enter_session() {
    local names=() name wins att act
    while IFS='|' read -r name wins att act; do names+=("$name"); done < <(read_sessions)
    [[ ${#names[@]} -eq 0 ]] && return
    pick_menu "MASUK SESI" "${names[@]}"
    [[ "$PICK" =~ ^[0-9]+$ ]] && enter_target "${names[$PICK]}"
}

create_session() {
    header
    local name
    echo -n -e "  ${GRN}Nama sesi baru: ${N}"
    read -r name
    [[ -z "$name" ]] && { echo -e "  ${D}Batal.${N}"; sleep 1; return; }
    if tmux new-session -d -s "$name" -c "$HOME" 2>/dev/null; then
        echo -e "  ${GRN}OK - sesi '$name' dibuat di HOME, langsung masuk...${N}"
        sleep 1
        enter_target "$name"
    else
        echo -e "  ${RED}Gagal - nama sudah dipakai.${N}"
        sleep 1
    fi
}

delete_session() {
    local names=() name wins att act yn target
    while IFS='|' read -r name wins att act; do names+=("$name"); done < <(read_sessions)
    [[ ${#names[@]} -eq 0 ]] && return
    pick_menu "HAPUS SESI" "${names[@]}"
    [[ "$PICK" =~ ^[0-9]+$ ]] || return
    target="${names[$PICK]}"
    header
    echo -n -e "  ${RED}${B}Hapus sesi '$target'? [y/n] ${N}"
    read -rsn1 yn; echo ""
    if [[ "$yn" == "y" || "$yn" == "Y" ]]; then
        tmux kill-session -t "$target"
        echo -e "  ${GRN}OK - sesi '$target' dihapus.${N}"
    else
        echo -e "  ${D}Batal.${N}"
    fi
    sleep 1
}

main() {
    setup_conf
    while true; do
        header
        echo -e "  ${B}SESI AKTIF${N}   ${GRN}o${N}${D} attached  ${N}o${D} detached${N}"
        load_sessions
        echo ""
        echo -e "  ${B}MENU${N}"
        pick_main
        case "$PICK" in
            0) enter_session ;;
            1) create_session ;;
            2) delete_session ;;
            3|-1) echo -e "${YEL}Keluar...${N}"; exit 0 ;;
        esac
    done
}

pick_main() {
    # Kayak pick_menu tapi nempel di layar utama (ga gambar header ulang).
    # Gambar pertama nulis biasa; gambar ulang naik 6 baris (4 item + kosong + hint).
    local items=("Lihat & Masuk Sesi" "Buat Sesi Baru" "Hapus Sesi" "Keluar")
    local selected=0 key i w label first=1
    while true; do
        [[ $first -eq 0 ]] && printf '\033[6A'
        first=0
        w=$(term_w)
        for i in "${!items[@]}"; do
            label="$((i+1))  ${items[$i]}"
            if [[ $i -eq $selected ]]; then
                printf "\r\033[2K  ${C1}>${N} ${HL} %-*s ${N}\n" $((w - 7)) "$label"
            else
                printf "\r\033[2K    ${W}%-*s${N}\n" $((w - 7)) "$label"
            fi
        done
        printf '\n\033[2K  %b\n' "${D}panah: pindah - Enter: pilih - nomor: langsung - q: keluar${N}"
        read -rsn1 key
        case "$key" in
            $'\x1B')
                read -rsn2 -t 0.1 key
                case "$key" in
                    '[A') ((selected--)); [[ $selected -lt 0 ]] && selected=3 ;;
                    '[B') ((selected++)); [[ $selected -ge 4 ]] && selected=0 ;;
                esac ;;
            '') PICK=$selected; return ;;
            [1-4]) PICK=$((key - 1)); return ;;
            q|Q) PICK=-1; return ;;
        esac
    done
}

main
