#!/system/bin/sh
# Horizon Kernel - revert horizon_perf.sh to previous defaults.
# Run as root: sh horizon_perf_off.sh   (no reboot needed)
# Restores: foreground boost 5, touch boost OPP idx 2 / 100ms,
#           deep idle states re-enabled, GED DVFS margin 100 (10%).
# top-app boost stays 10 and schedutil rates stay 0/20000 (kernel defaults).
# Credit: gaon4kr

LOG=/data/local/tmp/horizon_perf_off.log
echo "horizon_perf_off start $(date)" > "$LOG"

w() {
  if [ -e "$2" ]; then
    if echo "$1" > "$2" 2>>"$LOG"; then echo "OK   $2=$1" >> "$LOG"
    else echo "FAIL $2=$1" >> "$LOG"; fi
  else
    echo "SKIP $2 (missing)" >> "$LOG"
  fi
}

STUNE=/dev/stune
w 5 "$STUNE/foreground/schedtune.boost"

UTCH=/proc/perfmgr/tchbst/user/usrtch
w "touch_opp 2"        "$UTCH"
w "duration 100000000" "$UTCH"

# Re-enable only the states horizon_perf.sh disabled (match by name).
for cpu in /sys/devices/system/cpu/cpu[0-7]; do
  for st in "$cpu"/cpuidle/state*; do
    [ -d "$st" ] || continue
    case "$(cat "$st/name" 2>/dev/null)" in
      dpidle|SODI3|SODI|MCDI|slidle) w 0 "$st/disable" ;;
    esac
  done
done

w 100 /sys/module/ged/parameters/gx_fb_dvfs_margin

echo "horizon_perf_off done $(date)" >> "$LOG"
