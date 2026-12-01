# !/usr/bin/env bash
# anggota4_restore.sh - Uji restore.sh (Anggota 4 - Tracy)
# Pemakaian (dari folder repo): bash tests/anggota4_restore.sh
# Membuat ruang uji sementara di /tmp dan menghapusnya setelah selesai.

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
RESTORE="$REPO_DIR/scripts/restore.sh"
VERIFIKASI="$REPO_DIR/scripts/verifikasi.sh"

if [ ! -x "$RESTORE" ] || [ ! -x "$VERIFIKASI" ]; then
  echo "ERROR: restore.sh atau verifikasi.sh tidak ditemukan/tidak bisa dijalankan" >&2
  exit 1
fi

# Ruang uji sementara (dibersihkan otomatis saat skrip selesai)
UJI=$(mktemp -d)
trap 'chmod -R u+rwx "$UJI" 2>/dev/null; rm -rf -- "$UJI"' EXIT

SUMBER="$UJI/sumber"
BACKUP="$UJI/backup"
mkdir -p "$SUMBER"/{siakad_dummy,nginx_dummy,db} "$BACKUP"
chmod 700 "$BACKUP"
printf '%s\n' '<h1>SIAKAD Dummy</h1>' > "$SUMBER/siakad_dummy/index.html"
printf '%s\n' 'server { listen 80; }' > "$SUMBER/nginx_dummy/nginx.conf"
printf '%s\n' 'CREATE TABLE mahasiswa (id INT);' > "$SUMBER/db/dump.sql"

# Arahkan log ke ruang uji agar output/backup.log di repo tidak tercemar
export LOG_FILE="$UJI/backup.log"
export LOCK_FILE="$UJI/backup.lock"
export LAPORAN_FILE="$UJI/laporan.txt"

# Arsip dan manifest sesuai kontrak (manifest hanya berisi nama file)
NAMA_ARSIP="backup_siakad_$(date +%Y%m%d_%H%M%S).tar.gz"
ARSIP="$BACKUP/$NAMA_ARSIP"
tar -czf "$ARSIP" -C "$SUMBER" siakad_dummy nginx_dummy db
(cd "$BACKUP" && sha256sum -- "$NAMA_ARSIP" > "$NAMA_ARSIP.sha256")

LULUS=0
GAGAL=0

# cek <id> <exit_diharapkan> <perintah...>
cek() {
  local id="$1" harapan="$2"; shift 2
  echo
  echo "=== $id ==="
  echo "\$ $*"
  "$@"
  local kode=$?
  echo "Exit status: $kode (diharapkan: $harapan)"
  if [ "$kode" -eq "$harapan" ]; then
    echo "HASIL: LULUS"; LULUS=$((LULUS + 1))
  else
    echo "HASIL: GAGAL"; GAGAL=$((GAGAL + 1))
  fi
}

folder_kosong() { [ -z "$(find "$1" -mindepth 1 -print -quit)" ]; }

# T1 dan T1b: restore arsip asli
RESTORE_OK="$UJI/restore-ok"; mkdir "$RESTORE_OK"
cek "T1 (+) Restore arsip asli" 0 "$RESTORE" "$ARSIP" "$RESTORE_OK"
cek "T1b (+) Isi hasil restore identik dengan sumber" 0 diff -r -- "$SUMBER" "$RESTORE_OK"

# T2 dan T2b: arsip rusak (salinan, nama sama supaya manifest tetap cocok namanya)
RUSAK="$UJI/rusak"; mkdir "$RUSAK"
cp -- "$ARSIP" "$ARSIP.sha256" "$RUSAK/"
printf '%s\n' 'perubahan data dummy' >> "$RUSAK/$NAMA_ARSIP"
RESTORE_GAGAL="$UJI/restore-gagal"; mkdir "$RESTORE_GAGAL"
cek "T2 (-) Arsip rusak ditolak" 5 "$RESTORE" "$RUSAK/$NAMA_ARSIP" "$RESTORE_GAGAL"
cek "T2b (-) Folder tujuan tetap kosong" 0 folder_kosong "$RESTORE_GAGAL"

# T3: manifest hilang
HILANG="$UJI/manifest-hilang"; mkdir "$HILANG"
cp -- "$ARSIP" "$HILANG/"
cek "T3 (-) Manifest hilang ditolak" 5 "$RESTORE" "$HILANG/$NAMA_ARSIP" "$UJI/restore-t3"

# T4 dan T5: input tidak valid
cek "T4 (-) Arsip tidak ada" 2 "$RESTORE" "$UJI/arsip-tidak-ada.tar.gz" "$UJI/restore-t4"
cek "T5 (-) Tanpa parameter" 2 "$RESTORE"

# T6: tujuan tidak dapat ditulis (tidak berlaku untuk root)
if [ "$(id -u)" -eq 0 ]; then
  echo
  echo "=== T6 dilewati: dijalankan sebagai root (root menembus permission) ==="
else
  mkdir "$UJI/tujuan-ro"; chmod 555 "$UJI/tujuan-ro"
  cek "T6 (-) Tujuan tidak dapat ditulis" 3 "$RESTORE" "$ARSIP" "$UJI/tujuan-ro"
fi

# T7: verifikasi.sh tidak tersedia (salinan restore.sh di folder tanpa verifikasi.sh)
mkdir "$UJI/tanpa-verifikasi"
cp -- "$RESTORE" "$UJI/tanpa-verifikasi/restore.sh"
chmod +x "$UJI/tanpa-verifikasi/restore.sh"
cek "T7 (-) verifikasi.sh tidak tersedia" 1 "$UJI/tanpa-verifikasi/restore.sh" "$ARSIP" "$UJI/restore-t7"

echo
echo "=== Isi log uji ==="
cat "$LOG_FILE"
echo
echo "=== RINGKASAN: $LULUS lulus, $GAGAL gagal ==="
[ "$GAGAL" -eq 0 ]
