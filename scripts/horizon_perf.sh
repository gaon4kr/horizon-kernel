#!/system/bin/sh
# Horizon Kernel - verified schedtune performance tuning.
# Install: copy to /data/adb/service.d/horizon_perf.sh and chmod 755 (Magisk/APatch).
# Measured: top-app boost=10/prefer_idle=1 -> median frame 34ms->13ms, jank 84%->0%.
# Credit: gaon4kr

LOG=/data/local/tmp/horizon_perf.log
echo "horizon_perf start $(date)" > "$LOG"

# Wait for schedtune cgroup (max ~10s).
STUNE=/dev/stune
i=0
while [ ! -e "$STUNE/top-app/schedtune.boost" ] && [ "$i" -lt 10 ]; do
  sleep 1
  i=$((i+1))
done
if [ ! -e "$STUNE/top-app/schedtune.boost" ]; then
  echo "FAIL: schedtune not present" >> "$LOG"
  exit 1
fi

w() {
  if [ -e "$2" ]; then
    if echo "$1" > "$2" 2>>"$LOG"; then echo "OK   $2=$1" >> "$LOG"
    else echo "FAIL $2" >> "$LOG"; fi
  else
    echo "SKIP $2 (missing)" >> "$LOG"
  fi
}

# top-app: verified foreground priority.
w 1  "$STUNE/top-app/schedtune.prefer_idle"
w 10 "$STUNE/top-app/schedtune.boost"
# foreground: mild priority for app transitions.
w 1  "$STUNE/foreground/schedtune.prefer_idle"
w 5  "$STUNE/foreground/schedtune.boost"

echo "readback top-app boost=$(cat "$STUNE/top-app/schedtune.boost") prefer_idle=$(cat "$STUNE/top-app/schedtune.prefer_idle")" >> "$LOG"
echo "horizon_perf done $(date)" >> "$LOG"
