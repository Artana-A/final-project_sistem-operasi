#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."

if [ "$(id -u)" -eq 0 ]; then
  echo 'Jalankan sebagai user biasa agar uji izin tulis berlaku.' >&2
  exit 1
fi

UJI=$(mktemp -d)
trap 'chmod u+rwx -- "$UJI/tujuan-ro" 2>/dev/null || true; rm -rf -- "$UJI"' EXIT

mkdir "$UJI/sumber" "$UJI/backup" "$UJI/tujuan-ro" "$UJI/tujuan-kosong"
export LOG_FILE="$UJI/backup.log"
export LOCK_FILE="$UJI/backup.lock"
export LAPORAN_FILE="$UJI/laporan.txt"

gagal() {
  printf 'GAGAL: %s\n' "$1" >&2
  exit 1
}

cek_backup_ditolak() {
  local sumber="$1" tujuan="$2" harapan="$3" kode isi

  if ./scripts/backup.sh "$sumber" "$tujuan"; then
    kode=0
  else
    kode=$?
  fi

  printf 'Exit aktual: %s | Harapan: %s\n' "$kode" "$harapan"
  [ "$kode" -eq "$harapan" ] || gagal 'Exit backup berbeda dari harapan.'

  isi=$(ls -A -- "$tujuan")
  [ -z "$isi" ] || gagal 'Folder tujuan mengandung hasil backup.'

  tail -n 1 "$LAPORAN_FILE" | grep -F -- "| GAGAL | exit=$harapan |" ||
    gagal 'Laporan gagal tidak tercatat.'
}

echo '[A2-P1] Backup valid menghasilkan arsip, manifest, dan laporan'
printf '%s\n' 'Data backup pertama' > "$UJI/sumber/data.txt"
ARSIP_1=$(./scripts/backup.sh "$UJI/sumber" "$UJI/backup")
test -f "$ARSIP_1" && test -f "$ARSIP_1.sha256" ||
  gagal 'Pasangan arsip dan manifest tidak lengkap.'
tar -tzf "$ARSIP_1"
cat -- "$ARSIP_1.sha256"
./scripts/verifikasi.sh "$ARSIP_1"
tail -n 1 "$LAPORAN_FILE" | grep -F -- "| BERHASIL | exit=0 | ${ARSIP_1##*/} | COCOK |" ||
  gagal 'Laporan sukses tidak sesuai dengan arsip.'
echo 'LULUS A2-P1'

echo
echo '[A2-P2] Backup kedua menjaga arsip dan manifest pertama'
sha256sum -- "$ARSIP_1" "$ARSIP_1.sha256" > "$UJI/checksum-pertama.txt"
printf '%s\n' 'Data backup kedua' > "$UJI/sumber/data.txt"
ARSIP_2=$(./scripts/backup.sh "$UJI/sumber" "$UJI/backup")
[ "$ARSIP_1" != "$ARSIP_2" ] || gagal 'Nama arsip pertama dan kedua sama.'
sha256sum -c -- "$UJI/checksum-pertama.txt"
./scripts/verifikasi.sh "$ARSIP_2"
echo 'LULUS A2-P2'

echo
echo '[A2-N1] Tujuan tanpa izin tulis'
chmod 500 "$UJI/tujuan-ro"
cek_backup_ditolak "$UJI/sumber" "$UJI/tujuan-ro" 3
echo 'LULUS A2-N1'

echo
echo '[A2-N2] Sumber tidak ditemukan'
cek_backup_ditolak "$UJI/sumber-tidak-ada" "$UJI/tujuan-kosong" 2
echo 'LULUS A2-N2'

echo
echo 'Ringkasan A2: 4 skenario lulus.'

