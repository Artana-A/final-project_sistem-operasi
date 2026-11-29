#!/usr/bin/env bash
set -u
SCRIPT_NAME="verifikasi.sh"
REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
LOG_FILE="${LOG_FILE:-$REPO_DIR/output/backup.log}"

log_msg() {
  local level="$1"
  shift
  local ts line
  ts="$(date '+%Y-%m-%d %H:%M:%S')"
  line="$ts [$level] [$SCRIPT_NAME] $*"
  mkdir -p "$(dirname "$LOG_FILE")" 2>/dev/null || true
  if [ "$level" = "ERROR" ] || [ "$level" = "WARN" ]; then
    echo "$line" >&2
  else
    echo "$line"
  fi
  echo "$line" >> "$LOG_FILE" 2>/dev/null || true
}

if [ "$#" -lt 1 ] || [ "$#" -gt 2 ]; then
  log_msg "ERROR" "Pemakaian: $0 <file_arsip.tar.gz> [file.sha256]"
  exit 2
fi

ARCHIVE="$1"
CHECKSUM_FILE="${2:-${ARCHIVE}.sha256}"

if [ ! -f "$ARCHIVE" ] || [ ! -r "$ARCHIVE" ]; then
  log_msg "ERROR" "File arsip tidak ada atau tidak dapat dibaca: $ARCHIVE"
  exit 2
fi

if [ ! -f "$CHECKSUM_FILE" ] || [ ! -r "$CHECKSUM_FILE" ]; then
  log_msg "ERROR" "File checksum tidak ada atau tidak dapat dibaca: $CHECKSUM_FILE"
  exit 2
fi

ARCHIVE_BASE="$(basename "$ARCHIVE")"

mapfile -t MANIFEST < "$CHECKSUM_FILE"
if [ "${#MANIFEST[@]}" -ne 1 ]; then
  log_msg "ERROR" "Manifest harus berisi tepat satu baris: $CHECKSUM_FILE"
  exit 4
fi

MANIFEST_HASH="${MANIFEST[0]%% *}"
MANIFEST_NAME="${MANIFEST[0]#* }"
MANIFEST_NAME="${MANIFEST_NAME# }"
MANIFEST_NAME="${MANIFEST_NAME#\*}"

if [ "$MANIFEST_NAME" != "$ARCHIVE_BASE" ]; then
  log_msg "ERROR" "Manifest merujuk arsip lain ($MANIFEST_NAME), bukan $ARCHIVE_BASE"
  exit 4
fi

HASH_AKTUAL="$(sha256sum -- "$ARCHIVE" | cut -d' ' -f1)"
if [ "$HASH_AKTUAL" = "$MANIFEST_HASH" ]; then
  log_msg "INFO" "Integritas valid (checksum cocok): $ARCHIVE_BASE"
  exit 0
fi

log_msg "ERROR" "Checksum tidak cocok / arsip berpotensi berubah: $ARCHIVE_BASE"
exit 4
