#!/system/bin/sh
# Remine R1 - smart battery saver (runs as a boot service loop).
#
# Logic:
#   - Poll every 5s. Screen state from `dumpsys power` (mWakefulness).
#   - After 30s of continuous screen-off, IF nothing important is running,
#     apply savings: schedtune boosts -> 0, GED DVFS margin -> 5%,
#     CPU max freq capped to the median available OPP.
#   - "Important" = any active audio (AudioFlinger output out of standby,
#     a playing media session, or a started audio player) OR significant
#     network RX traffic (>= 256 KB per 5s poll ~= 50 KB/s -> download).
#     While important activity runs, savings are NOT applied (and are
#     reverted within one poll if they were).
#   - Screen-on restores the performance profile immediately.
#
# Install: copy to /data/adb/service.d/remine_battery.sh, chmod 755, reboot.
# Stop:    kill the script PID (trap restores the performance profile).
# Credit: gaon4kr

LOG=/data/local/tmp/remine_battery.log
POLL=5
IDLE_NEED=30
NET_THRESH=262144

echo "remine_battery start $(date)" > "$LOG"

w() {
  if [ -e "$2" ]; then
    if echo "$1" > "$2" 2>>"$LOG"; then echo "OK   $2=$1" >> "$LOG"
    else echo "FAIL $2=$1" >> "$LOG"; fi
  else
    echo "SKIP $2 (missing)" >> "$LOG"
  fi
}

STUNE=/dev/stune
GEDHAL=/sys/kernel/debug/ged/hal

# GED control nodes live in debugfs (kernel needs CONFIG_DEBUG_FS=y).
if [ ! -d "$GEDHAL" ]; then
  mount -t debugfs debugfs /sys/kernel/debug 2>>"$LOG" \
    || echo "FAIL mount debugfs" >> "$LOG"
fi

# Remember the boot-time max freq of every policy so we can restore it.
ORIG_MAX=""
for p in /sys/devices/system/cpu/cpufreq/policy*; do
  [ -d "$p" ] || continue
  v=$(cat "$p/scaling_max_freq" 2>/dev/null)
  [ -n "$v" ] && ORIG_MAX="$ORIG_MAX $p:$v"
done
echo "orig_max:$ORIG_MAX" >> "$LOG"

# Median available OPP = balanced cap (computed from the device's own table).
MID=""
AVAIL=$(cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_available_freqs 2>/dev/null)
if [ -n "$AVAIL" ]; then
  MID=$(echo "$AVAIL" | tr ' ' '\n' | grep -E '^[0-9]+$' | sort -n \
        | awk '{a[NR]=$1} END{if(NR>0) print a[int((NR+1)/2)]}')
fi
echo "median_cap_khz=$MID" >> "$LOG"

screen_on() {
  dumpsys power 2>/dev/null | grep -q 'mWakefulness=Awake'
}

audio_active() {
  # Primary: any AudioFlinger output thread out of standby = sound rendering.
  dumpsys media.audio_flinger 2>/dev/null | grep -qi 'standby: no' && return 0
  # Secondary: a media session in STATE_PLAYING (3).
  dumpsys media_session 2>/dev/null | grep -Eq 'state=3(,|\})' && return 0
  # Tertiary: an audio player in started/playing state.
  dumpsys audio 2>/dev/null | grep -Eq 'state:(started|playing)' && return 0
  return 1
}

net_bytes() {
  awk '/wlan|rmnet|ccmni/ {s+=$2} END{print s+0}' /proc/net/dev 2>/dev/null
}

apply_saving() {
  w 0 "$STUNE/top-app/schedtune.boost"
  w 0 "$STUNE/foreground/schedtune.boost"
  w 5 "$GEDHAL/dvfs_margin_value"
  if [ -n "$MID" ]; then
    for p in /sys/devices/system/cpu/cpufreq/policy*; do
      w "$MID" "$p/scaling_max_freq"
    done
  fi
  echo "SAVING applied $(date)" >> "$LOG"
}

apply_perf() {
  w 10 "$STUNE/top-app/schedtune.boost"
  w 10 "$STUNE/foreground/schedtune.boost"
  w 20 "$GEDHAL/dvfs_margin_value"
  for entry in $ORIG_MAX; do
    p=${entry%%:*}
    v=${entry#*:}
    w "$v" "$p/scaling_max_freq"
  done
  echo "PERF restored $(date)" >> "$LOG"
}

# Always leave the device in the performance profile when the script dies.
trap 'apply_perf; echo "remine_battery exit $(date)" >> "$LOG"' INT TERM EXIT

off_time=0
saved=0
prev_net=$(net_bytes)

while true; do
  sleep "$POLL"

  cur_net=$(net_bytes)
  delta=$((cur_net - prev_net))
  prev_net=$cur_net
  [ "$delta" -lt 0 ] && delta=0

  if screen_on; then
    off_time=0
    if [ "$saved" -eq 1 ]; then
      apply_perf
      saved=0
    fi
    continue
  fi

  # Screen is off.
  if audio_active || [ "$delta" -ge "$NET_THRESH" ]; then
    # Important activity: never save aggressively; undo savings if active.
    if [ "$saved" -eq 1 ]; then
      apply_perf
      saved=0
    fi
    off_time=0
    continue
  fi

  off_time=$((off_time + POLL))
  if [ "$off_time" -ge "$IDLE_NEED" ] && [ "$saved" -eq 0 ]; then
    apply_saving
    saved=1
  fi
done
