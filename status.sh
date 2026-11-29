#!/bin/bash
# status.sh — keadaan box dalam SATU layar. Baca saja, tidak mengubah apa pun.
# Cara pakai: ./status.sh

echo "=== $(hostname) — $(date '+%d %b %Y %H:%M') ==="
echo "Uptime : $(uptime -p 2>/dev/null | sed 's/^up //')  |  Load: $(cut -d' ' -f1-3 /proc/loadavg)"

IP=$(ip -br addr 2>/dev/null | grep -v '^lo' | awk '{print $1" "$3}' | paste -sd ' · ')
echo "IP     : ${IP:-tidak ada}"

SSID=""
if command -v nmcli >/dev/null 2>&1; then
    SSID=$(nmcli -t -f ACTIVE,SSID dev wifi 2>/dev/null | grep '^yes' | cut -d':' -f2)
fi
if [[ -z "$SSID" ]] && command -v iw >/dev/null 2>&1; then
    SSID=$(iw dev wlan0 info 2>/dev/null | awk '/ssid/ {print $2}')
fi
echo "WiFi   : ${SSID:-tidak terdeteksi}"

TEMP=""
for z in /sys/class/thermal/thermal_zone*/temp; do
    [[ -r "$z" ]] && { TEMP="$(($(cat "$z") / 1000))°C"; break; }
done
RAM=$(free -m | awk '/Mem:/ {printf "%d/%d MB (%.0f%%)", $3, $2, $3/$2*100}')
echo "RAM    : $RAM${TEMP:+  |  Suhu: $TEMP}"

echo "Disk   :"
df -h --output=target,size,used,avail,pcent 2>/dev/null | tail -n +2 | while read -r t s u a p; do
    [[ "$t" == / || "$t" == /home || "$t" == /mnt/* ]] && echo "  $t  $u/$s  sisa $a  ($p)"
done

echo "Sesi tmux:"
tmux ls 2>/dev/null | sed 's/^/  /' || echo "  (tidak ada)"

echo "Proses terberat (RAM):"
ps aux --sort=-%mem 2>/dev/null | awk 'NR>1 && NR<=4 {printf "  %-10s %5s%%  %s\n", $1, $4, $11}'
