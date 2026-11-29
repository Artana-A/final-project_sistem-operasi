#!/usr/bin/env bash
# docker_laporan.sh - Container membaca laporan lewat bind mount READ-ONLY (Anggota 5)
# Membuktikan: baca berhasil, tulis ditolak, berkas host tidak berubah.
# Exit : 0 = baca OK dan tulis ditolak karena read-only,
#        1 = docker/image bermasalah, atau bukti gagal (tulis tidak ditolak / laporan berubah),
#        2 = output/laporan.txt belum ada (input tidak tersedia)

NAMA="docker_laporan.sh"
DIR_SKRIP="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LOG_FILE="${LOG_FILE:-$DIR_SKRIP/../output/backup.log}"
OUT_DIR="$(cd "$DIR_SKRIP/.." && pwd)/output"
IMAGE="${IMAGE:-alpine:3.20}"

log() {
  local level="$1"; shift
  local baris
  baris="$(date '+%Y-%m-%d %H:%M:%S') [$level] [$NAMA] $*"
  echo "$baris" >&2
  mkdir -p "$(dirname "$LOG_FILE")" 2>/dev/null
  echo "$baris" >> "$LOG_FILE" 2>/dev/null
}

command -v docker >/dev/null 2>&1 || { log ERROR "docker belum terpasang (exit 1)"; exit 1; }
[ -f "$OUT_DIR/laporan.txt" ] || { log ERROR "laporan.txt belum ada di $OUT_DIR, jalankan backup/laporan.sh dulu (exit 2)"; exit 2; }

DOCKER="docker"
docker info >/dev/null 2>&1 || DOCKER="sudo docker"
$DOCKER info >/dev/null 2>&1 || { log ERROR "docker daemon tidak bisa diakses (exit 1)"; exit 1; }
$DOCKER image inspect "$IMAGE" >/dev/null 2>&1 \
  || { log ERROR "image $IMAGE belum diunduh, jalankan: docker pull $IMAGE (exit 1)"; exit 1; }

log INFO "[BACA] container ($IMAGE) membaca laporan via bind mount read-only"
$DOCKER run --rm --mount type=bind,src="$OUT_DIR",dst=/data,readonly "$IMAGE" cat /data/laporan.txt
KODE_BACA=$?
if [ "$KODE_BACA" -ne 0 ]; then
  log ERROR "container gagal membaca laporan (exit docker=$KODE_BACA) (exit 1)"; exit 1
fi

SEBELUM="$(sha256sum "$OUT_DIR/laporan.txt" | cut -d' ' -f1)"
log INFO "[TULIS] container mencoba menulis ke mount read-only (harus ditolak)"
HASIL="$($DOCKER run --rm --mount type=bind,src="$OUT_DIR",dst=/data,readonly "$IMAGE" \
  sh -c 'echo "uji perubahan" >> /data/laporan.txt' 2>&1)"
KODE=$?
SESUDAH="$(sha256sum "$OUT_DIR/laporan.txt" | cut -d' ' -f1)"
echo "pesan container: $HASIL"

# 125-127 = docker sendiri gagal (bukan penolakan tulis oleh filesystem)
if [ "$KODE" -ge 125 ]; then
  log ERROR "docker gagal dijalankan (exit docker=$KODE), uji tulis tidak sah (exit 1)"; exit 1
fi
if [ "$KODE" -ne 0 ] && echo "$HASIL" | grep -qi "read-only file system" && [ "$SEBELUM" = "$SESUDAH" ]; then
  log INFO "penulisan DITOLAK read-only (exit container=$KODE), checksum laporan.txt tidak berubah"
  exit 0
fi
log ERROR "penulisan TIDAK ditolak karena read-only, atau laporan berubah (exit 1)"
exit 1
