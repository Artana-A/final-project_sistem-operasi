#!/usr/bin/env bash
# Runner tes dan evidence. Jalankan sebagai akun biasa di Ubuntu.
set -uo pipefail
export LC_ALL=C

ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd) || exit 1
cd -- "$ROOT" || exit 1
MODE=${1:-semua}
case "$MODE" in
  a1|a2|a3|a4|a5|semua|integrasi|lock|akses|performa) ;;
  *) echo 'Pemakaian: bash tests/demo_full.sh {a1|a2|a3|a4|a5|semua|integrasi|lock|akses [akun_kedua]|performa}' >&2; exit 2 ;;
esac
if [ "$(id -u)" -eq 0 ] || [ ! -x scripts/setup_data_dummy.sh ]; then
  echo 'Jalankan sebagai akun biasa dengan runner di tests/ pada clone repo Ubuntu.' >&2
  exit 2
fi
if [ "$MODE" = akses ]; then
  if [ -z "${2:-}" ] || ! UID_KEDUA=$(id -u "$2") ||
    [ "$UID_KEDUA" -eq 0 ] || [ "$UID_KEDUA" -eq "$UID" ]; then
    echo 'Isi mode akses dengan akun uji yang sudah ada, berbeda dari akunmu dan root.' >&2
    exit 2
  fi
fi

# Beberapa tes resmi memakai path /tmp tetap.
exec 9>"${TMPDIR:-/tmp}/siakad-demo-$UID.lock" || exit 1
if ! flock -n 9; then
  echo 'Runner lain sedang berjalan atau flock tidak tersedia.' >&2
  exit 1
fi

ID="$(date +%Y%m%d-%H%M%S)-$$"
RUN="$ROOT/output/demo/$ID"
EVIDENCE="$ROOT/evidence/demo/$ID"
COMMIT=$(git rev-parse HEAD 2>/dev/null || echo 'tidak tersedia')
mkdir -p -- "$RUN" "$EVIDENCE" || exit 1
{
  printf 'Run: %s\nMode: %s\nCommit HEAD: %s\n' "$ID" "$MODE" "$COMMIT"
  sha256sum tests/demo_full.sh
  date -Is
  grep '^PRETTY_NAME=' /etc/os-release
  printf 'vCPU: '; nproc
  free -h
  id
} > "$EVIDENCE/metadata.txt" || exit 1

siapkan_data() {
  mkdir -p -- "$1" && cd -- "$1" || return 1
  cp -a -- "$ROOT/scripts" scripts || return 1
  HOME="$PWD" ./scripts/setup_data_dummy.sh || return 1
  mv -- pso-data/sumber pso-data/backup . || return 1
  rmdir -- pso-data/restore_test pso-data || return 1
  mkdir -- output || return 1
  export LOG_FILE="$PWD/output/backup.log" LOCK_FILE="$PWD/output/backup.lock"
  export LAPORAN_FILE="$PWD/output/laporan.txt"
}

bukti_docker() {
  local arsip=$1
  echo '[A5-D-P / A5-D-N] Uji laporan dari backup aktual'
  tail -n 1 "$LAPORAN_FILE" | grep -F -- "| ${arsip##*/} | COCOK |" || return 1
  sha256sum "$LAPORAN_FILE" | tee output/laporan-sebelum.sha256 || return 1
  ./scripts/docker_laporan.sh | tee docker_laporan.txt || return $?
  # Simpan keluaran baca dari skrip A5 tanpa menjalankan container lagi.
  sed '/^pesan container:/,$d' docker_laporan.txt > laporan-dibaca-container.txt || return 1
  cmp -- "$LAPORAN_FILE" laporan-dibaca-container.txt || return 1
  echo 'Exit baca container: 0 (dikonfirmasi docker_laporan.sh)'
  sha256sum "$LAPORAN_FILE"
}

uji_anggota() (
  set -e
  local modul=$1 tes=$2 ruang="$RUN/$1" kode=0
  local harapan aktual arsip
  if [ ! -f "$ROOT/tests/$tes" ]; then
    printf 'Tes resmi tidak ditemukan: tests/%s. Cek isi main setelah git pull.\n' "$tes" >&2
    exit 2
  fi
  mkdir -p -- "$ruang/workspace"/{scripts,tests,output}
  cd -- "$ruang/workspace"
  cp -a -- "$ROOT/scripts/." scripts/
  cp -a -- "$ROOT/tests/$tes" tests/
  export LOG_FILE="$PWD/output/backup.log" LOCK_FILE="$PWD/output/backup.lock"
  export LAPORAN_FILE="$PWD/output/laporan.txt"
  if [ "$modul" = a1 ]; then
    mkdir -- "$ruang/home"
    HOME="$ruang/home" ./scripts/setup_data_dummy.sh
    export HOME="$ruang/home"
  fi

  printf '$ bash tests/%s\n' "$tes"
  bash "tests/$tes" 2>&1 | tee "$ruang/tes.txt" || kode=$?
  printf 'Exit tes resmi: %s\n' "$kode"
  [ "$kode" -eq 0 ] || exit "$kode"

  # A1, A3, dan A5 mencetak exit tiap kasus meski proses tes berakhir 0.
  case "$modul" in
    a2) grep -Fq 'Ringkasan A2: 4 skenario lulus.' "$ruang/tes.txt" ;;
    a4) grep -Fq '9 lulus, 0 gagal' "$ruang/tes.txt" ;;
    *)
      case "$modul" in
        a1) harapan='0,2,2,2,2,2,2' ;;
        a3) harapan='0,4' ;;
        a5) harapan='0,6,0,0,0,0,2,2,3,0' ;;
      esac
      aktual=$(awk '/^exit status: [0-9]+$/ {print $NF}' "$ruang/tes.txt" | paste -sd, -)
      printf 'Kode per skenario: %s | Harapan: %s\n' "${aktual:-kosong}" "$harapan"
      [ "$aktual" = "$harapan" ]
      ;;
  esac

  case "$modul" in a2|a5) ;; *) exit 0 ;; esac
  if [ "$MODE" = semua ]; then
    printf 'Bukti backup aktual dan Docker: %s/integrasi.txt\n' "$EVIDENCE"
    exit 0
  fi
  siapkan_data "$ruang/aktual"
  arsip=$(./scripts/backup.sh "$PWD/sumber" "$PWD/backup")
  if [ "$modul" = a2 ]; then
    echo '[A2-P1-BUKTI] Bandingkan isi arsip aktual dengan sumber SIAKAD'
    ./scripts/restore.sh "$arsip" "$PWD/isi-arsip"
    diff -r -- sumber isi-arsip
    echo 'Exit diff isi arsip: 0'
  else
    bukti_docker "$arsip"
  fi
)

uji_integrasi() (
  set -e
  siapkan_data "$RUN/integrasi"
  echo '[1] Validasi dan backup aktual'
  arsip=$(./scripts/backup.sh "$PWD/sumber" "$PWD/backup")
  mkdir salinan restore-rusak restore-terisi
  cp -- "$arsip" "$arsip.sha256" salinan/
  rusak="$PWD/salinan/${arsip##*/}"
  printf '%s\n' 'Perubahan dummy' >> "$rusak"
  echo '[2] Verifikasi salinan berubah'
  kode=0; ./scripts/verifikasi.sh "$rusak" || kode=$?
  printf 'Exit verifikasi salinan: %s (harapan 4)\n' "$kode"
  [ "$kode" -eq 4 ]

  echo '[3] Restore arsip asli, tolak salinan berubah dan tujuan terisi'
  ./scripts/restore.sh "$arsip" "$PWD/restore"
  diff -r -- sumber restore
  echo 'Exit diff: 0'
  kode=0; ./scripts/restore.sh "$rusak" "$PWD/restore-rusak" || kode=$?
  printf 'Exit restore salinan: %s (harapan 5)\n' "$kode"
  [ "$kode" -eq 5 ] && [ -z "$(ls -A -- restore-rusak)" ] || exit 1
  echo 'Tujuan restore rusak kosong.'
  printf '%s\n' 'Data lama tetap utuh' > restore-terisi/penanda.txt
  kode=0; ./scripts/restore.sh "$arsip" "$PWD/restore-terisi" || kode=$?
  printf 'Exit restore ke tujuan terisi: %s (harapan 3)\n' "$kode"
  [ "$kode" -eq 3 ] && [ "$(ls -A -- restore-terisi)" = penanda.txt ] || exit 1
  grep -Fx -- 'Data lama tetap utuh' restore-terisi/penanda.txt
  bukti_docker "$arsip"
)

uji_lock() (
  set -e
  siapkan_data "$RUN/lock"
  dd if=/dev/urandom of=sumber/db/beban.bin bs=1M count="${LOCK_BEBAN_MIB:-64}" status=none
  ./scripts/backup.sh "$PWD/sumber" "$PWD/backup" > output/pertama.txt 2>&1 &
  pid=$!
  while kill -0 "$pid" 2>/dev/null; do
    grep -q 'lock diperoleh' "$LOG_FILE" 2>/dev/null && break
    sleep 0.02
  done
  ps -p "$pid" -o pid,ppid,stat,etime,args || :
  kedua=0; ./scripts/backup.sh "$PWD/sumber" "$PWD/backup" || kedua=$?
  pertama=0; wait "$pid" || pertama=$?
  ulang=0; ./scripts/backup.sh "$PWD/sumber" "$PWD/backup" || ulang=$?
  printf 'Exit pertama=%s kedua=%s ulang=%s (harapan 0,6,0)\n' "$pertama" "$kedua" "$ulang"
  cat -- output/pertama.txt "$LAPORAN_FILE"
  if [ "$pertama,$kedua,$ulang" != '0,6,0' ]; then
    echo 'Overlap belum terbukti atau backup gagal. Cek log; tambah LOCK_BEBAN_MIB bila perlu.'
    exit 1
  fi
  grep -F -- '| GAGAL | exit=6 |' "$LAPORAN_FILE" | grep -F -- '| BELUM DIJALANKAN |'
)

uji_performa() (
  set -e
  siapkan_data "$RUN/performa"
  cp -a -- sumber besar
  dd if=/dev/urandom of=besar/db/beban.bin bs=1M count="${PERF_BEBAN_MIB:-64}" status=none
  for data in sumber besar; do
    du -sh -- "$data"
    kode=0
    /usr/bin/time -f 'Durasi=%e s | CPU=%P | Max RSS=%M KiB' \
      ./scripts/backup.sh "$PWD/$data" "$PWD/backup" || kode=$?
    printf 'Exit ukur: %s\n' "$kode"
    [ "$kode" -eq 0 ]
  done
)

uji_akses() (
  set -e
  local akun=$1 ruang arsip kode=0
  # Folder induk harus dapat ditelusuri akun kedua agar izin direktori backup yang diuji.
  ruang=$(mktemp -d /tmp/siakad-akses.XXXXXX)
  trap 'rm -rf -- "$ruang"' EXIT
  chmod 711 -- "$ruang"
  siapkan_data "$ruang"
  arsip=$(./scripts/backup.sh "$PWD/sumber" "$PWD/backup")
  ls -ld -- "$ruang" "$ruang/backup"
  ls -l -- "$arsip" "$arsip.sha256"
  id
  tar -tzf "$arsip"
  echo 'Exit pemilik: 0'
  sudo -u "$akun" id
  sudo -u "$akun" ls -ld -- "$ruang/backup"
  sudo -u "$akun" tar -tzf "$arsip" > "$RUN/akses-tar.txt" 2>&1 || kode=$?
  cat -- "$RUN/akses-tar.txt"
  printf 'Exit akun kedua: %s\n' "$kode"
  [ "$kode" -ne 0 ]
  grep -i 'Permission denied' "$RUN/akses-tar.txt"
)

jalankan() {
  local nama=$1 kode
  shift
  (printf '\n=== %s | %s ===\n' "$nama" "$COMMIT"; "$@") 2>&1 | tee "$EVIDENCE/$nama.txt"
  kode=$?
  printf '%s: exit runner %s\n' "$nama" "$kode" | tee -a "$EVIDENCE/ringkasan.txt"
  if [ "$kode" -ne 0 ]; then GAGAL=1; fi
}

GAGAL=0
TES=(anggota1_validasi.sh anggota2_arsip.sh anggota3_verifikasi.sh
     anggota4_restore.sh anggota5_lock_log_docker.sh)
for i in "${!TES[@]}"; do
  modul="a$((i + 1))"
  if [ "$MODE" = "$modul" ] || [ "$MODE" = semua ]; then
    jalankan "$modul" uji_anggota "$modul" "${TES[$i]}"
  fi
done
case "$MODE" in
  semua|integrasi) jalankan integrasi uji_integrasi ;;
  lock) jalankan lock uji_lock ;;
  performa) jalankan performa uji_performa ;;
  akses) jalankan akses uji_akses "$2" ;;
esac
printf '\nEvidence: %s\nOutput:   %s\n' "$EVIDENCE" "$RUN"
exit "$GAGAL"
