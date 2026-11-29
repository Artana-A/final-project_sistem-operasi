#!/usr/bin/env bash
# laporan.sh - Catat hasil satu kali backup ke output/laporan.txt (Anggota 5)
# Pemakaian : laporan.sh <BERHASIL|GAGAL> <exit_status> [path_arsip] [verifikasi] [keterangan...]
#             verifikasi = COCOK | GAGAL | "BELUM DIJALANKAN" (default)
# Exit      : 0 = tercatat, 2 = parameter tidak valid, 3 = laporan tidak dapat ditulis

NAMA="laporan.sh"
DIR_SKRIP="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LOG_FILE="${LOG_FILE:-$DIR_SKRIP/../output/backup.log}"
LAPORAN_FILE="${LAPORAN_FILE:-$DIR_SKRIP/../output/laporan.txt}"

log() {
  local level="$1"; shift
  local baris
  baris="$(date '+%Y-%m-%d %H:%M:%S') [$level] [$NAMA] $*"
  echo "$baris" >&2
  mkdir -p "$(dirname "$LOG_FILE")" 2>/dev/null
  echo "$baris" >> "$LOG_FILE" 2>/dev/null
}

if [ "$#" -lt 2 ]; then
  echo "Pemakaian: $0 <BERHASIL|GAGAL> <exit_status> [path_arsip] [verifikasi] [keterangan...]" >&2
  log ERROR "jumlah parameter kurang (exit 2)"; exit 2
fi

STATUS="$1"; KODE="$2"; ARSIP="${3:-}"; VERIF="${4:-BELUM DIJALANKAN}"
shift 2; [ "$#" -gt 0 ] && shift; [ "$#" -gt 0 ] && shift
KET="$*"

case "$STATUS" in
  BERHASIL|GAGAL) ;;
  *) log ERROR "status harus BERHASIL atau GAGAL, bukan '$STATUS' (exit 2)"; exit 2 ;;
esac
case "$KODE" in
  0|1|2|3|4|5|6) ;;
  *) log ERROR "exit status '$KODE' tidak ada di kontrak (exit 2)"; exit 2 ;;
esac

case "$VERIF" in
  COCOK|GAGAL|"BELUM DIJALANKAN") ;;
  *) log ERROR "verifikasi harus COCOK, GAGAL, atau BELUM DIJALANKAN, bukan '$VERIF' (exit 2)"; exit 2 ;;
esac

NAMA_ARSIP="-"; UKURAN="-"
if [ -n "$ARSIP" ] && [ -f "$ARSIP" ]; then
  NAMA_ARSIP="$(basename "$ARSIP")"
  UKURAN="$(stat -c %s "$ARSIP") B"
elif [ -n "$ARSIP" ]; then
  NAMA_ARSIP="$(basename "$ARSIP") (tidak ditemukan)"
fi

mkdir -p "$(dirname "$LAPORAN_FILE")" 2>/dev/null
if [ ! -s "$LAPORAN_FILE" ]; then
  { echo "# Laporan Backup SIAKAD Dummy: waktu | status | exit | arsip | verifikasi | ukuran | keterangan" \
    >> "$LAPORAN_FILE"; } 2>/dev/null || { log ERROR "laporan tidak dapat ditulis: $LAPORAN_FILE (exit 3)"; exit 3; }
fi

BARIS="$(date '+%Y-%m-%d %H:%M:%S') | $STATUS | exit=$KODE | $NAMA_ARSIP | $VERIF | $UKURAN | ${KET:--}"
if ! { echo "$BARIS" >> "$LAPORAN_FILE"; } 2>/dev/null; then
  log ERROR "laporan tidak dapat ditulis: $LAPORAN_FILE (exit 3)"; exit 3
fi
log INFO "laporan dicatat: $STATUS exit=$KODE arsip=$NAMA_ARSIP"
exit 0
