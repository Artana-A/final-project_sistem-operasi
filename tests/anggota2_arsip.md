# Dokumentasi Uji Integrasi: A2 (Pembuatan Arsip, Manifest, dan Proteksi)

## 1. Skenario Uji Integrasi
* **T-A2-P1 (Positif):** Orkestrasi penuh (`validasi.sh` -> `lock.sh` -> arsip `.tar.gz` & `.sha256` atomik -> `verifikasi.sh` -> `laporan.sh`) dengan `umask 077` dan `stdout` bersih path arsip (`exit 0`).
* **T-A2-N1 (Negatif):** Direktori tujuan *read-only* (`chmod 500`) ditolak dengan `exit 3` dan tercatat di laporan.
* **T-A2-N2 (Negatif):** Integrasi penolakan sumber tidak valid dari `validasi.sh` (A1) meneruskan `exit 2` tanpa membuat arsip sisa.

## 2. Tabel Pengamatan CPU & Memori (`/usr/bin/time`)
Spesifikasi VM: Ubuntu Linux, [isi RAM & vCPU VM dari lscpu / free -h]

| Parameter | Beban Kecil (`[ukuran du -sh]`) | Beban Besar (`[ukuran du -sh]`) |
| :--- | :--- | :--- |
| **Durasi (Elapsed)** | `0.28s` | `3.77s` |
| **CPU %** | `98%` | `101%` |
| **Max RSS (Memori)** | `9132 KiB` | `9220 KiB` |
| **Exit Status** | `0` | `0` |

