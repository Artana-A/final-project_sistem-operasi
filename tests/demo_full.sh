#!/usr/bin/env bash
# Jalankan dari salinan repo proyek dengan Bash pada Ubuntu.
set -uo pipefail
export LC_ALL=C

ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd) || exit 1
cd -- "$ROOT" || exit 1

MODE=${1:-semua}
case "$MODE" in
  a1|a2|a3|a4|a5|semua|integrasi|lock|performa|akses) ;;
  *) printf 'Pemakaian: bash tests/demo_full.sh {a1|a2|a3|a4|a5|semua|integrasi|lock|performa|akses [akun_kedua]}\n' >&2; exit 2 ;;
esac

if [ "$(id -u)" = 0 ]; then
  echo 'Jalankan sebagai user biasa agar pengujian izin berlaku.' >&2
  exit 2
fi
if [ ! -x scripts/backup.sh ] || [ ! -x scripts/setup_data_dummy.sh ]; then
  echo 'Letakkan runner di tests/ pada clone repo proyek Ubuntu.' >&2
  exit 2
fi
if [ "$MODE" = akses ]; then
  if [ -z "${2:-}" ] || ! ID_KEDUA=$(id -u "$2") ||
    [ "$ID_KEDUA" = 0 ] || [ "$ID_KEDUA" = "$(id -u)" ]; then
    echo 'Berikan nama akun uji kedua yang sudah ada, berbeda dari pemilik dan root.' >&2
    exit 2
  fi
fi

ID="$(date +%Y%m%d-%H%M%S)-$$"
RUN="$ROOT/output/demo/$ID"
EVIDENCE="$ROOT/evidence/demo/$ID"
mkdir -p -- "$RUN" "$EVIDENCE" || exit 1
COMMIT=$(git rev-parse HEAD 2>/dev/null || echo 'tidak tersedia')
{
  printf 'Run: %s\nMode: %s\nCommit HEAD: %s\n' "$ID" "$MODE" "$COMMIT"
  printf '\nChecksum file demo lokal:\n'
  sha256sum tests/demo_full.sh
  if [ -f tests/anggota2_arsip.sh ]; then sha256sum tests/anggota2_arsip.sh; fi
  printf '\nLingkungan uji:\n'
  date -Is
  grep '^PRETTY_NAME=' /etc/os-release
  printf 'vCPU: '; nproc
  free -h
  id
} > "$EVIDENCE/metadata.txt"

# Tes A1, A3 dan A5 memakai beberapa path /tmp tetap. Jalankan wrapper sejenis bergiliran.
exec 9>"${TMPDIR:-/tmp}/siakad-demo-$UID.lock" || exit 1
if ! flock -n 9; then
  echo 'Runner masih berjalan pada akun ini. Tunggu proses selesai.' >&2
  exit 1
fi

cek_status_tes() {
  local bukti=$1 harapan=$2 aktual
  aktual=$(awk '/^exit status: [0-9]+$/ {print $NF}' "$bukti" | paste -sd, -)
  printf 'Kode per skenario: %s | Harapan: %s\n' "${aktual:-kosong}" "$harapan"
  [ "$aktual" = "$harapan" ]
}

uji_stok() (
  set -e
  local modul=$1 file=$2 ruang="$RUN/$1" rc=0
  mkdir -p -- "$ruang"/workspace/{scripts,tests,output} "$ruang/home"
  if [ ! -f "$ROOT/tests/$file" ]; then
    printf 'Tes tidak tersedia: tests/%s\n' "$file"
    if [ "$modul" = a2 ]; then
      echo 'Gunakan tes resmi dari integrasi/a2-backup (51b851c) pada repo utama.'
    fi
    exit 2
  fi
  cp -a -- "$ROOT/scripts/." "$ruang/workspace/scripts/"
  cp -a -- "$ROOT/tests/$file" "$ruang/workspace/tests/"
  cd -- "$ruang/workspace"
  export LOG_FILE="$PWD/output/backup.log"
  export LOCK_FILE="$PWD/output/backup.lock"
  export LAPORAN_FILE="$PWD/output/laporan.txt"

  if [ "$modul" = a1 ]; then
    # Batasi HOME pengganti pada setup dan uji A1 agar ~/pso-data asli tetap aman.
    export HOME="$ruang/home"
    ./scripts/setup_data_dummy.sh
  fi

  printf '\n$ bash tests/%s\n' "$file"
  bash "tests/$file" 2>&1 | tee "$ruang/tes.txt" || rc=$?
  printf 'Exit test runner: %s\n' "$rc"
  [ "$rc" -eq 0 ] || exit "$rc"

  case "$modul" in
    a1) cek_status_tes "$ruang/tes.txt" '0,2,2,2,2,2,2' ;;
    a2)
      grep -F 'Ringkasan A2: 4 skenario lulus.' "$ruang/tes.txt"
      mkdir -- "$ruang/aktual"
      cd -- "$ruang/aktual"
      siapkan_data
      ARSIP=$(./scripts/backup.sh "$PWD/sumber" "$PWD/backup")
      cek_isi_arsip "$ARSIP"
      ;;
    a3) cek_status_tes "$ruang/tes.txt" '0,4' ;;
    a4) grep -F '9 lulus, 0 gagal' "$ruang/tes.txt" ;;
    a5)
      cek_status_tes "$ruang/tes.txt" '0,6,0,0,0,0,2,2,3,0'
      mkdir -- "$ruang/aktual"
      cd -- "$ruang/aktual"
      siapkan_data
      ARSIP=$(./scripts/backup.sh "$PWD/sumber" "$PWD/backup")
      cek_docker_laporan "$ARSIP"
      ;;
  esac
)

siapkan_data() {
  cp -a -- "$ROOT/scripts" "$PWD/scripts" || return 1
  # Gunakan fixture resmi di direktori run, lalu pertahankan path sumber dan backup yang ditampilkan di panduan.
  mkdir -p output || return 1
  HOME="$PWD" ./scripts/setup_data_dummy.sh || return 1
  mv -- pso-data/sumber pso-data/backup . || return 1
  rmdir -- pso-data/restore_test pso-data || return 1
  export LOG_FILE="$PWD/output/backup.log" LOCK_FILE="$PWD/output/backup.lock"
  export LAPORAN_FILE="$PWD/output/laporan.txt"
}

cek_isi_arsip() {
  local arsip=$1
  echo '[A2-P1-BUKTI] Bandingkan isi arsip aktual dengan sumber SIAKAD'
  printf 'Arsip dan manifest: %s, %s\n' "${arsip##*/}" "${arsip##*/}.sha256"
  tar -tzf "$arsip"
  cat -- "$arsip.sha256"
  mkdir -- isi-arsip
  tar -xzf "$arsip" -C isi-arsip
  diff -r -- sumber isi-arsip
  echo 'Exit diff isi arsip: 0'
}

cek_docker_laporan() {
  local arsip=$1 image=${IMAGE:-alpine:3.20} kode_baca=0
  local -a docker_cmd=(docker)
  echo '[A5-D-P] Container membaca laporan backup aktual'
  tail -n 1 "$LAPORAN_FILE" | grep -F -- "| ${arsip##*/} | COCOK |"
  sha256sum output/laporan.txt > output/laporan-sebelum.sha256
  cat output/laporan-sebelum.sha256

  # Catat exit baca secara terpisah sesuai format bukti dosen.
  if ! docker info >/dev/null 2>&1; then docker_cmd=(sudo docker); fi
  "${docker_cmd[@]}" image inspect "$image" >/dev/null
  printf 'Image: %s\n' "$image"
  "${docker_cmd[@]}" run --rm --mount "type=bind,src=$PWD/output,dst=/data,readonly" \
    "$image" cat /data/laporan.txt > laporan-dibaca-container.txt || kode_baca=$?
  printf 'Exit baca container: %s (harapan 0)\n' "$kode_baca"
  [ "$kode_baca" -eq 0 ] || return 1
  cmp -- "$LAPORAN_FILE" laporan-dibaca-container.txt
  echo 'Isi yang dibaca container sama dengan laporan host.'

  echo '[A5-D-N] Penulisan melalui mount read-only ditolak'
  # Skrip proyek mencatat pesan dan exit tulis serta mengecek checksum internal.
  ./scripts/docker_laporan.sh
  echo 'Exit docker_laporan.sh: 0'
  sha256sum output/laporan.txt
  sha256sum -c output/laporan-sebelum.sha256
}

uji_integrasi() (
  set -e
  mkdir -- "$RUN/integrasi"
  cd -- "$RUN/integrasi"
  siapkan_data
  echo '[1] Validasi dan backup aktual'
  ./scripts/validasi.sh "$PWD/sumber" "$PWD/backup"
  ARSIP=$(./scripts/backup.sh "$PWD/sumber" "$PWD/backup")
  cek_isi_arsip "$ARSIP"
  echo '[2] Verifikasi arsip asli dan salinan berubah'
  ./scripts/verifikasi.sh "$ARSIP"
  mkdir salinan restore-rusak
  cp -- "$ARSIP" "$ARSIP.sha256" salinan/
  RUSAK="salinan/${ARSIP##*/}"
  printf '%s\n' 'Perubahan dummy' >> "$RUSAK"
  kode=0; ./scripts/verifikasi.sh "$RUSAK" || kode=$?
  printf 'Exit verifikasi salinan: %s (harapan 4)\n' "$kode"
  [ "$kode" -eq 4 ]
  echo '[3] Restore arsip asli dan tolak salinan'
  ./scripts/restore.sh "$ARSIP" "$PWD/restore"
  diff -r -- sumber restore
  echo 'Exit diff: 0'
  kode=0; ./scripts/restore.sh "$RUSAK" "$PWD/restore-rusak" || kode=$?
  printf 'Exit restore salinan: %s (harapan 5)\n' "$kode"
  [ "$kode" -eq 5 ] && [ -z "$(ls -A -- restore-rusak)" ] || exit 1
  echo 'Tujuan restore rusak kosong.'
  mkdir restore-terisi
  printf '%s\n' 'Data lama tetap utuh' > restore-terisi/penanda.txt
  kode=0; ./scripts/restore.sh "$ARSIP" "$PWD/restore-terisi" || kode=$?
  printf 'Exit restore ke tujuan terisi: %s (harapan 3)\n' "$kode"
  [ "$kode" -eq 3 ] && [ "$(ls -A -- restore-terisi)" = penanda.txt ] || exit 1
  grep -Fx -- 'Data lama tetap utuh' restore-terisi/penanda.txt
  cek_docker_laporan "$ARSIP"
)

uji_lock() (
  set -e
  mkdir -- "$RUN/lock"; cd -- "$RUN/lock"
  siapkan_data
  dd if=/dev/urandom of=sumber/db/beban.bin bs=1M count="${LOCK_BEBAN_MIB:-64}" status=none
  ./scripts/backup.sh "$PWD/sumber" "$PWD/backup" > output/pertama.txt 2>&1 &
  pid=$!
  while kill -0 "$pid" 2>/dev/null; do
    grep -q 'lock diperoleh' "$LOG_FILE" 2>/dev/null && break
    sleep 0.02
  done
  ps -p "$pid" -o pid,ppid,stat,etime,args || :
  kode2=0; ./scripts/backup.sh "$PWD/sumber" "$PWD/backup" || kode2=$?
  kode1=0; wait "$pid" || kode1=$?
  kode3=0; ./scripts/backup.sh "$PWD/sumber" "$PWD/backup" || kode3=$?
  printf 'Exit pertama=%s kedua=%s ulang=%s (harapan 0,6,0)\n' "$kode1" "$kode2" "$kode3"
  cat -- output/pertama.txt "$LAPORAN_FILE"
  [ "$kode1,$kode2,$kode3" = '0,6,0' ] || {
    echo 'Overlap belum terbukti atau backup gagal. Cek log; tambah LOCK_BEBAN_MIB bila proses pertama terlalu cepat.'
    exit 1
  }
  if ! grep -F -- '| GAGAL | exit=6 |' "$LAPORAN_FILE" | grep -F -- '| BELUM DIJALANKAN |'; then
    echo 'Lock lulus (0,6,0). Laporan backup belum mencatat penolakan exit 6.'
    exit 1
  fi
)

uji_performa() (
  set -e
  mkdir -- "$RUN/performa"; cd -- "$RUN/performa"
  siapkan_data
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
  local akun=$1 ruang
  # Path induk proyek bisa privat. Gunakan fixture akses terpisah yang dibersihkan otomatis.
  ruang=$(mktemp -d /tmp/siakad-akses.XXXXXX)
  trap 'rm -rf -- "$ruang"' EXIT
  cd -- "$ruang"
  chmod 711 -- "$ruang"
  siapkan_data
  arsip=$(./scripts/backup.sh "$PWD/sumber" "$PWD/backup")
  ls -ld -- "$ruang" "$ruang/backup"
  ls -l -- "$arsip" "$arsip.sha256"
  id; tar -tzf "$arsip"
  echo 'Exit pemilik: 0'
  sudo -u "$akun" id
  sudo -u "$akun" ls -ld -- "$ruang/backup"
  kode=0; sudo -u "$akun" tar -tzf "$arsip" > "$RUN/akses-tar.txt" 2>&1 || kode=$?
  cat -- "$RUN/akses-tar.txt"
  printf 'Exit akun kedua: %s\n' "$kode"
  [ "$kode" -ne 0 ]
  grep -i 'Permission denied' "$RUN/akses-tar.txt"
)

jalankan() {
  local nama=$1 rc=0
  shift
  (printf '\n=== %s | %s ===\n' "$nama" "$COMMIT"; "$@") 2>&1 | tee "$EVIDENCE/$nama.txt"
  rc=$?
  printf '%s: exit runner %s\n' "$nama" "$rc" | tee -a "$EVIDENCE/ringkasan.txt"
  if [ "$rc" -ne 0 ]; then GAGAL=1; fi
}

GAGAL=0
if [ "$MODE" = a1 ] || [ "$MODE" = semua ]; then jalankan a1 uji_stok a1 anggota1_validasi.sh; fi
if [ "$MODE" = a2 ] || [ "$MODE" = semua ]; then jalankan a2 uji_stok a2 anggota2_arsip.sh; fi
if [ "$MODE" = a3 ] || [ "$MODE" = semua ]; then jalankan a3 uji_stok a3 anggota3_verifikasi.sh; fi
if [ "$MODE" = a4 ] || [ "$MODE" = semua ]; then jalankan a4 uji_stok a4 anggota4_restore.sh; fi
if [ "$MODE" = a5 ] || [ "$MODE" = semua ]; then jalankan a5 uji_stok a5 anggota5_lock_log_docker.sh; fi
if [ "$MODE" = integrasi ] || [ "$MODE" = semua ]; then jalankan integrasi uji_integrasi; fi
if [ "$MODE" = lock ]; then jalankan lock uji_lock; fi
if [ "$MODE" = performa ]; then jalankan performa uji_performa; fi
if [ "$MODE" = akses ]; then jalankan akses uji_akses "$2"; fi
printf '\nEvidence: %s\nOutput:   %s\n' "$EVIDENCE" "$RUN"
exit "$GAGAL"
