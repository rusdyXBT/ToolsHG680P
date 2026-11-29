#!/bin/bash
# wifi-watchdog.sh — jaga WiFi box tetap nyambung (versi jaringan rumah Zx-Net).
# Ping gateway gagal 3x berturut -> reconnect. Masih gagal juga -> restart
# NetworkManager (maksimal 1x per 30 menit). Jalanin via cron:
#   */5 * * * * $HOME/wifi-watchdog.sh
# Mode cek saja (tanpa aksi): ./wifi-watchdog.sh --cek

SSID="Zx-Net"          # ganti pas box lagi di jaringan lain (misal giliran temen)
FAIL_MAX=3
STATE="$HOME/.wifi-watchdog-state"
LOG="$HOME/wifi-watchdog.log"
NM_COOLDOWN=1800       # detik antar restart NetworkManager

log() { echo "$(date '+%F %T') $1" >> "$LOG"; }
GW=$(ip route 2>/dev/null | awk '/^default/ {print $3; exit}')

if [[ "$1" == "--cek" ]]; then
    echo "Gateway : ${GW:-tidak ada route}"
    echo "SSID    : $(nmcli -t -f ACTIVE,SSID dev wifi 2>/dev/null | grep '^yes' | cut -d':' -f2 || echo '-')"
    if [[ -n "$GW" ]] && ping -c1 -W3 "$GW" >/dev/null 2>&1; then
        echo "Ping    : OK"
    else
        echo "Ping    : GAGAL"
    fi
    exit 0
fi

# Keadaan tersimpan: "jumlah_gagal epoch_restart_NM_terakhir"
FAILS=0; LAST_NM=0
[[ -f "$STATE" ]] && read -r FAILS LAST_NM < "$STATE"

if [[ -n "$GW" ]] && ping -c1 -W3 "$GW" >/dev/null 2>&1; then
    [[ $FAILS -gt 0 ]] && log "WiFi pulih (sebelumnya gagal ${FAILS}x)."
    echo "0 $LAST_NM" > "$STATE"
    exit 0
fi

FAILS=$((FAILS + 1))
log "Ping gateway gagal (${FAILS}/${FAIL_MAX})."
if [[ $FAILS -ge $FAIL_MAX ]]; then
    log "Reconnect ke SSID $SSID..."
    nmcli con up "$SSID" >/dev/null 2>&1 || nmcli device wifi connect "$SSID" >/dev/null 2>&1
    sleep 5
    if [[ -n "$GW" ]] && ping -c1 -W3 "$GW" >/dev/null 2>&1; then
        log "Reconnect berhasil."
        echo "0 $LAST_NM" > "$STATE"
        exit 0
    fi
    NOW=$(date +%s)
    if [[ $((NOW - LAST_NM)) -ge $NM_COOLDOWN ]]; then
        log "Masih gagal — restart NetworkManager."
        sudo -n systemctl restart NetworkManager >/dev/null 2>&1
        echo "0 $NOW" > "$STATE"
    else
        log "Masih gagal — restart NM ditahan (cooldown)."
        echo "$FAILS $LAST_NM" > "$STATE"
    fi
else
    echo "$FAILS $LAST_NM" > "$STATE"
fi
