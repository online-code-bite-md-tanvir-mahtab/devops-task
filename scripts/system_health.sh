#!/usr/bin/env bash
set -Eeuo pipefail
export LC_ALL=C
# Exit 3 on unexpected errors so they are not mistaken for a warning (1).
trap 'echo "system_health: failed at line $LINENO" >&2; exit 3' ERR

CPU=90 MEM=85 DISK=80 CRIT=95
LOAD=$(nproc)
LOG="health_log.txt" MAX_BYTES=1048576 KEEP=5 JSON=0

usage() {
  cat <<USAGE
Usage: system_health.sh [options]
  --cpu N        CPU warning threshold in % (default $CPU)
  --mem N        memory warning threshold in % (default $MEM)
  --disk N       disk warning threshold in % (default $DISK)
  --critical N   critical threshold in % for CPU, memory, disk (default $CRIT)
  --load N       1-minute load warning, whole number (default: CPU count)
  --log FILE     log file (default $LOG)
  --max-bytes N  rotate the log above this size (default $MAX_BYTES)
  --json         output one JSON object per run
  --help         show this help
Exit codes: 0 healthy, 1 warning, 2 critical, 3 usage or script error
USAGE
}

die() { echo "system_health: $1" >&2; exit 3; }
number() { [[ ${2:-} =~ ^[0-9]{1,12}$ ]] || die "$1 needs a whole number"; }

while (($#)); do
  case $1 in
    --cpu) number "$1" "${2:-}"; CPU=$2; shift 2 ;;
    --mem) number "$1" "${2:-}"; MEM=$2; shift 2 ;;
    --disk) number "$1" "${2:-}"; DISK=$2; shift 2 ;;
    --critical) number "$1" "${2:-}"; CRIT=$2; shift 2 ;;
    --load) number "$1" "${2:-}"; LOAD=$2; shift 2 ;;
    --max-bytes) number "$1" "${2:-}"; MAX_BYTES=$2; shift 2 ;;
    --log) [[ -n ${2:-} ]] || die "--log needs a file name"; LOG=$2; shift 2 ;;
    --json) JSON=1; shift ;;
    --help) usage; exit 0 ;;
    *) die "unknown option: $1 (see --help)" ;;
  esac
done

STATUS=0
WARNINGS=()

# check NAME VALUE WARN_THRESHOLD [CRITICAL_THRESHOLD]
check() {
  local level=0
  if (($2 > $3)); then level=1; fi
  if [[ -n ${4:-} ]] && (($2 >= $4)); then level=2; fi
  if ((level)); then WARNINGS+=("$1 is $2 (warning above $3)"); fi
  if ((level > STATUS)); then STATUS=$level; fi
}

cpu_sample() {
  awk '/^cpu /{t=0; for (i=2;i<=9;i++) t+=$i; print t, $5+$6}' /proc/stat
}
read -r t1 i1 < <(cpu_sample)
sleep 1
read -r t2 i2 < <(cpu_sample)
cpu_used=$(( t2 > t1 ? 100 * ((t2 - t1) - (i2 - i1)) / (t2 - t1) : 0 ))
mem_used=$(awk '/^MemTotal/{t=$2} /^MemAvailable/{a=$2} END{printf "%d", 100*(t-a)/t}' /proc/meminfo)
read -r load1 load5 load15 _ < /proc/loadavg

check "CPU %" "$cpu_used" "$CPU" "$CRIT"
check "Memory %" "$mem_used" "$MEM" "$CRIT"
check "Load (1m, rounded down)" "${load1%.*}" "$LOAD"

escape() {
  local s=${1//\\/\\\\}
  s=${s//\"/\\\"}
  printf '%s' "$s" | tr -d '\000-\037'
}

disks_text="" disks_json=""
# df can fail on one unreadable mount but still list the others.
df_out=$(df -P -x tmpfs -x devtmpfs -x squashfs 2>/dev/null) || true
[[ -n $df_out ]] || die "df returned nothing"
while read -r _ _ _ _ pct mount; do
  pct=${pct%\%}
  [[ $pct =~ ^[0-9]+$ ]] || continue
  check "Disk % on $mount" "$pct" "$DISK" "$CRIT"
  disks_text+="  $mount: $pct%"$'\n'
  disks_json+="${disks_json:+,}{\"mount\":\"$(escape "$mount")\",\"used_percent\":$pct}"
done < <(tail -n +2 <<<"$df_out")

procs_text="" procs_json=""
while read -r pid pmem name; do
  procs_text+="  $pid $name $pmem%"$'\n'
  procs_json+="${procs_json:+,}{\"pid\":$pid,\"name\":\"$(escape "$name")\",\"mem_percent\":$pmem}"
done < <(ps -eo pid=,pmem=,comm= --sort=-pmem | awk 'NR<=5')

NAMES=(healthy warning critical)
now=$(date -u +%Y-%m-%dT%H:%M:%SZ)

if ((JSON)); then
  warn_json=""
  for w in "${WARNINGS[@]}"; do warn_json+="${warn_json:+,}\"$(escape "$w")\""; done
  report="{\"timestamp\":\"$now\",\"status\":\"${NAMES[$STATUS]}\",\"cpu_percent\":$cpu_used,\"memory_percent\":$mem_used,\"load\":[$load1,$load5,$load15],\"disks\":[$disks_json],\"top_processes\":[$procs_json],\"warnings\":[$warn_json]}"
else
  report="[$now] status=${NAMES[$STATUS]} cpu=$cpu_used% mem=$mem_used% load=$load1,$load5,$load15"
  report+=$'\n'"Disks:"$'\n'"${disks_text}Top processes by memory:"$'\n'"${procs_text%$'\n'}"
  for w in "${WARNINGS[@]}"; do report+=$'\n'"[WARNING] $w"; done
fi

# Rotate: log -> log.1 -> ... -> log.$KEEP
mkdir -p "$(dirname "$LOG")"
if [[ -f $LOG ]] && (($(stat -c %s "$LOG") > MAX_BYTES)); then
  for ((i = KEEP - 1; i >= 1; i--)); do
    if [[ -f $LOG.$i ]]; then mv "$LOG.$i" "$LOG.$((i + 1))"; fi
  done
  mv "$LOG" "$LOG.1"
fi

printf '%s\n' "$report" >> "$LOG"
printf '%s\n' "$report"
exit "$STATUS"
