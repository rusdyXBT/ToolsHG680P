# ToolsHG680P

Tools bash ringan buat STB HG680P (Armbian) — murni bash + ANSI, tanpa dependensi.

| File | Fungsi |
|---|---|
| `TmuxManager.sh` | Menu kelola sesi tmux (panah ↑/↓ atau nomor): liat & masuk, bikin, hapus sesi. Tampilan adaptif ngikutin lebar layar. |
| `Cleaner.sh` | Bersih-bersih log & cache sistem (dijaga: reset swap zram dan langkah pm2 di-skip otomatis kalau tidak ada). Jalanin di luar sesi tmux. |
| `status.sh` | Keadaan box satu layar: IP, WiFi, RAM, suhu, disk, sesi tmux, proses terberat. |
| `wifi-watchdog.sh` | Jaga WiFi: ping gateway gagal 3x → reconnect; masih gagal → restart NetworkManager (maks 1x/30 mnt). Buat cron `*/5 * * * *`. |
| `disk-guard.sh` | Sisa disk < 800MB → bersih-bersih log & cache sendiri + lapor. Data/folder kerja tidak disentuh. Buat cron `0 * * * *`. |

```bash
chmod +x *.sh
./TmuxManager.sh
```

`TmuxManager.sh` dan `Cleaner.sh` berangkat dari [0xZepeto/TmuxManager](https://github.com/0xZepeto/TmuxManager), diadaptasi + diganti tampilannya.
