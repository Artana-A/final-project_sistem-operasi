# Sistem Operasi Backup dan Pemulihan Data Linux

Proyek Akhir Sistem Operasi dan Praktikum Sistem Operasi, S1 Sistem Informasi, UPN Veteran Jakarta.  
**Topik:** 5A - Otomasi Backup dan Pemulihan Data  
**Kasus:** Pemulihan Web Sistem Informasi Akademik (SIAKAD)

## Pengenalan
Data pada Sistem Informasi Akademik (SIAKAD) meliputi berkas aplikasi, konfigurasi layanan web, dan data basis data, perlu dijaga ketersediaan dan integritasnya dari risiko kehilangan, perubahan tidak disengaja, maupun kerusakan. Tanpa prosedur pencadangan yang teratur dan terverifikasi, proses pemulihan berisiko mengembalikan data yang tidak lengkap atau rusak.

Proyek ini mengembangkan sistem otomasi *backup* dan pemulihan data berbasis *shell script* (Bash) pada Linux yang dilengkapi dengan:
- Validasi parameter, eksistensi direktori, dan hak akses sebelum eksekusi.
- Pengarsipan terkompresi bertimestamp (`tar.gz`) melalui direktori sementara untuk mencegah berkas parsial.
- Pembuatan dan verifikasi integritas *checksum* SHA-256 sebelum pemulihan dilakukan.
- Sinkronisasi *critical section* menggunakan `flock` untuk mencegah dua proses *backup* berjalan bersamaan.
- Pembatasan hak akses (`chmod 700` dan `umask 077`) serta pencatatan log dan laporan terstruktur.
- Isolasi pembacaan laporan secara *read-only* menggunakan container Docker (`alpine:3.20`).

## Anggota
1. Aisyah Putriarta Lenggu (2510512049) — Validasi sumber, parameter, dan proteksi direktori (`validasi.sh`)
2. Arya Ramadhan Kawi (2510512073) — Pengarsipan bertimestamp, `umask 077`, dan manajemen I/O (`backup.sh`)
3. Muhammad Raehansya (2510512127) — Perhitungan dan verifikasi *checksum* SHA-256 (`verifikasi.sh`)
4. Shabrina Hikmah Shafiyyah (2510512114) — Sinkronisasi `flock`, pelaporan, kinerja, dan Docker *read-only* (`lock.sh`, `laporan.sh`, `docker_laporan.sh`)
5. Tracy Gabriella Donda Sitorus (2510512122) — Pemulihan data terverifikasi dan validasi ekstraksi (`restore.sh`)

Detail skenario dan kontribusi: lihat [docs/pembagian-tugas.md](docs/pembagian-tugas.md)

## Lingkungan
- **OS:** Ubuntu 26.04 LTS (Desktop)
- **vCPU:** 1
- **RAM:** -/+ 1.6 GiB (Swap 2.0 GiB)
- **Docker:** Docker version 29.1.3 (image: `alpine:3.20`)
- **Shell & Utilitas:** Bash, `tar`, `sha256sum`, `flock`, `du`, `diff`, GNU `time`

## Struktur Repositori
```text
final-project_sistem-operasi/
├── config/                     # Direktori konfigurasi tambahan
├── docs/                       # Dokumentasi pembagian tugas & referensi skenario
│   └── pembagian-tugas.md
├── evidence/                   # Bukti keluaran pengujian modul & hasil demo
│   ├── a5_docker.txt
│   ├── a5_dua_proses.txt
│   ├── a5_pengukuran.txt
│   ├── anggota1_validasi.txt
│   ├── anggota2_arsip.txt
│   ├── anggota3_verifikasi.txt
│   ├── anggota4_restore.txt
│   └── anggota5_lock_log_docker.txt
├── scripts/                    # Skrip utama otomasi backup, verifikasi, & restore
│   ├── backup.sh               # Orkestrator utama pengarsipan & manifest SHA-256
│   ├── docker_laporan.sh       # Pembacaan laporan via Docker bind mount read-only
│   ├── laporan.sh              # Pencatat status & ukuran arsip ke output/laporan.txt
│   ├── lock.sh                 # Manajemen critical section menggunakan flock
│   ├── restore.sh              # Pemulihan arsip ke direktori uji dengan pra-verifikasi
│   ├── setup_data_dummy.sh     # Pembuat direktori & data uji SIAKAD di ~/pso-data/
│   ├── validasi.sh             # Validasi parameter, eksistensi direktori, & izin akses
│   └── verifikasi.sh           # Pemeriksaan integritas checksum SHA-256
└── tests/                      # Skrip pengujian unit & runner demonstrasi terpadu
    ├── anggota1_validasi.sh
    ├── anggota2_arsip.sh
    ├── anggota3_verifikasi.sh
    ├── anggota4_restore.sh
    ├── anggota5_lock_log_docker.sh
    └── demo_full.sh            # Runner otomatis pengujian modul & simulasi integrasi
```

## Arsitektur dan Alur Sistem
- **Alur Backup (`backup.sh`):**
  ```text
  Operator ─► validasi.sh ─► lock.sh (flock) ─► tar.gz & sha256sum (tmp) ─► direktori tujuan ─► verifikasi.sh ─► laporan.sh
  ```
- **Alur Restore (`restore.sh`):**
  ```text
  Operator ─► verifikasi.sh (cek SHA-256) ─► tar -xzf ─► ~/pso-data/restore_test/ ─► diff -r (validasi hasil)
  ```

## Kontrak Exit Status
| Exit Status | Keterangan | Modul Terkait |
| :---: | :--- | :--- |
| **`0`** | Operasi berhasil dijalankan sesuai harapan | Semua modul |
| **`2`** | Parameter tidak lengkap atau direktori sumber/tujuan tidak valid | `validasi.sh` |
| **`3`** | Direktori tujuan atau berkas laporan tidak dapat ditulis (*read-only*) | `backup.sh`, `laporan.sh` |
| **`4`** | Verifikasi gagal (*checksum* SHA-256 tidak cocok atau *manifest* tidak valid) | `verifikasi.sh` |
| **`5`** | Pemulihan ditolak karena arsip rusak, hilang, atau gagal verifikasi | `restore.sh` |
| **`6`** | *Lock* aktif; proses *backup* lain sedang berjalan bersamaan | `lock.sh`, `backup.sh` |

## Instalasi
1. Clone repositori ini dan masuk ke direktori proyek:
   ```bash
   git clone [https://github.com/Artana-A/final-project_sistem-operasi.git](https://github.com/Artana-A/final-project_sistem-operasi.git)
   cd final-project_sistem-operasi
   ```
2. Beri izin eksekusi pada seluruh skrip:
   ```bash
   chmod +x scripts/*.sh tests/*.sh
   ```
3. Pastikan Docker aktif dan image `alpine:3.20` tersedia:
   ```bash
   systemctl is-active docker || sudo systemctl start docker
   docker image inspect alpine:3.20 >/dev/null 2>&1 || docker pull alpine:3.20
   ```
4. Siapkan direktori dan data dummy di `~/pso-data/` (gunakan akun **non-root**):
   ```bash
   ./scripts/setup_data_dummy.sh
   ```
   *(Menghasilkan direktori `~/pso-data/sumber/{siakad_dummy,nginx_dummy,db}`, `~/pso-data/backup` dengan izin `700`, dan `~/pso-data/restore_test`).*

## Menjalankan
### 1. Validasi Sumber dan Parameter (Anggota 1 - Aisyah)
```bash
./scripts/validasi.sh ~/pso-data/sumber ~/pso-data/backup
```

### 2. Pembuatan Arsip (Anggota 2 - Arya)
Menjalankan orkestrator backup untuk membuat arsip bertimestamp (`backup_siakad_<YYYYMMDD_HHMMSS>.tar.gz`) dan manifest `.sha256` dengan proteksi `umask 077`:
```bash
ARSIP=$(./scripts/backup.sh ~/pso-data/sumber ~/pso-data/backup)
echo "Arsip terbentuk: $ARSIP"
```

### 3. Verifikasi Integritas (Anggota 3 - Raehansya)
Memeriksa kecocokan nilai *hash* SHA-256 arsip terhadap berkas manifest `.sha256`:
```bash
./scripts/verifikasi.sh "$ARSIP"
```

### 4. Lock, Log, dan Laporan (Anggota 5 - Shabrina)
- **Mencatat hasil eksekusi ke laporan (`output/laporan.txt`):**
  ```bash
  ./scripts/laporan.sh <BERHASIL|GAGAL> <exit_status> [path_arsip] [keterangan]
  ```
- *(Modul `scripts/lock.sh` menggunakan `flock -n` pada `/tmp/pso-backup.lock` dan di-source otomatis oleh skrip backup untuk mencegah proses berjalan bersamaan).*

### 5. Pemulihan Data (Anggota 4 - Tracy)
Jalankan skrip pemulihan dengan menyertakan path file arsip backup (`.tar.gz`), lalu bandingkan hasilnya dengan direktori sumber:
```bash
./scripts/restore.sh ~/pso-data/backup/backup_siakad_YYYYMMDD_HHMMSS.tar.gz
diff -r ~/pso-data/sumber ~/pso-data/restore_test
```
*(Contoh: `./scripts/restore.sh ~/pso-data/backup/backup_siakad_20261123_103307.tar.gz`)*

## Menguji
### Pengujian Unit Per Modul
Jalankan skrip pengujian otomatis masing-masing modul:
- **Uji validasi (Anggota 1 - Aisyah):**
  ```bash
  ./tests/anggota1_validasi.sh
  ```
- **Uji pembuatan arsip (Anggota 2 - Arya):**
  ```bash
  ./tests/anggota2_arsip.sh
  ```
- **Uji verifikasi integritas (Anggota 3 - Raehansya):**
  ```bash
  ./tests/anggota3_verifikasi.sh
  ```
- **Uji pemulihan data (Anggota 4 - Tracy):**
  ```bash
  ./tests/anggota4_restore.sh
  ```
- **Uji lock, log, laporan, dan Docker (Anggota 5 - Shabrina):**
  ```bash
  ./tests/anggota5_lock_log_docker.sh
  ```

### Runner Demonstrasi Terpadu (`demo_full.sh`)
Untuk menjalankan skenario pengujian beserta simulasi integrasi aktual sekaligus menyimpan bukti log ke `evidence/demo/<RUN_ID>/`:
```bash
bash tests/demo_full.sh a1     # Demo modul validasi
bash tests/demo_full.sh a2     # Demo modul pembuatan arsip
bash tests/demo_full.sh a3     # Demo modul verifikasi SHA-256
bash tests/demo_full.sh a4     # Demo modul restore
bash tests/demo_full.sh a5     # Demo modul lock, laporan, & Docker read-only
bash tests/demo_full.sh lock   # Demo pencegahan dua proses backup bersamaan
bash tests/demo_full.sh all    # Menjalankan seluruh rangkaian demo
```

## Aktivitas Docker
Container menggunakan image `alpine:3.20` dengan *bind mount* mode **read-only (`:ro`)** ke direktori `output/` untuk memastikan container dapat membaca file laporan namun ditolak saat mencoba mengubah isinya:
```bash
./scripts/docker_laporan.sh
```
*(Pastikan `output/laporan.txt` sudah terbentuk sebelum menjalankan skrip ini).*

## Pemulihan dan Pembersihan Kondisi Uji
Setiap skrip pengujian di folder `tests/` otomatis membersihkan file sementara setelah selesai berjalan. Untuk mereset ulang seluruh data dummy, hasil backup, file lock, dan log dari awal:
```bash
rm -rf ~/pso-data output/* /tmp/pso-*.lock
./scripts/setup_data_dummy.sh
```
