#!/bin/bash
# disk-guard.sh — kalau sisa disk di bawah ambang, bersih-bersih LOG & CACHE
# sendiri lalu lapor. TIDAK PERNAH menyentuh data/folder kerja — cuma:
# journal lama, log muter (.gz/.old), isi log aktif (truncate), cache apt,
# ~/.cache, dan file /tmp berumur >2 hari.
# Jalanin via cron: 0 * * * * $HOME/disk-guard.sh
# Mode cek saja: ./disk-guard.sh --cek

THRESHOLD_MB=800
LOG="$HOME/disk-guard.log"
log() { echo "$(date '+%F %T') $1" | tee -a "$LOG"; }
free_mb() { df -Pm "$1" 2>/dev/null | awk 'NR==2 {print $4}'; }

BEFORE=$(free_mb /)

if [[ "$1" == "--cek" ]]; then
    echo "Sisa disk / : ${BEFORE} MB (ambang ${THRESHOLD_MB} MB)"
    echo "Yang bisa dibersihkan:"
    sudo -n du -sh /var/log 2>/dev/null | awk '{print "  /var/log      : "$1}'
    du -sh "$HOME/.cache" 2>/dev/null | awk '{print "  ~/.cache      : "$1}'
    journalctl --disk-usage 2>/dev/null | sed 's/^/  journal       : /'
    exit 0
fi

if [[ $BEFORE -ge $THRESHOLD_MB ]]; then
    exit 0   # aman, diam
fi

log "Disk kritis: sisa ${BEFORE} MB — mulai bersih-bersih."
sudo -n journalctl --vacuum-size=50M >/dev/null 2>&1
sudo -n find /var/log -type f -name "*.log" -exec truncate -s 0 {} \; 2>/dev/null
sudo -n rm -f /var/log/*.gz /var/log/*.old 2>/dev/null
sudo -n apt-get clean >/dev/null 2>&1
rm -rf "$HOME/.cache"/* 2>/dev/null
[[ -d "$HOME/.pm2/logs" ]] && rm -f "$HOME/.pm2/logs"/* 2>/dev/null
find /tmp -type f -atime +2 -delete 2>/dev/null

AFTER=$(free_mb /)
log "Selesai: sisa sekarang ${AFTER} MB (bebas $((AFTER - BEFORE)) MB)."
if [[ $AFTER -lt $THRESHOLD_MB ]]; then
    log "ALERT: masih di bawah ambang setelah bersih-bersih — perlu cek manual."
fi
