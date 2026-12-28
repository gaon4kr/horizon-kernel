#!/system/bin/sh
# Horizon Kernel - revert the RUNTIME knobs set by horizon_perf.sh:
#   foreground boost back to 5, GED DVFS margin back to 10%,
#   GPU freq floor back to the lowest level (inactive default).
# Run as root: sh horizon_perf_off.sh   (no reboot needed)
# NOTE: touch boost (tchbst.h), idle policy (cpuidle-mt67xx_v2.c) and
# schedutil rates are baked into the kernel; reverting those means
# reflashing the previous kernel zip (keep your boot backup).
# top-app boost stays 10 (kernel-era baseline).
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

w 5  /dev/stune/foreground/schedtune.boost

GEDHAL=/sys/kernel/debug/ged/hal
w 10 "$GEDHAL/dvfs_margin_value"

# Floor default = table_num-1 (lowest OPP), which makes the clamp inactive
# (ged_dvfs.c init: g_cust_boost_freq_id = mt_gpufreq_get_dvfs_table_num()-1).
if [ -e "$GEDHAL/total_gpu_freq_level_count" ] && [ -e "$GEDHAL/custom_boost_gpu_freq" ]; then
  N=$(cat "$GEDHAL/total_gpu_freq_level_count")
  case "$N" in
    ''|*[!0-9]*) echo "FAIL: bad OPP count '$N'" >> "$LOG" ;;
    *)
      if [ "$N" -ge 1 ]; then
        w $((N-1)) "$GEDHAL/custom_boost_gpu_freq"
      else
        echo "SKIP floor reset: bad count $N" >> "$LOG"
      fi
      ;;
  esac
else
  echo "SKIP $GEDHAL (missing)" >> "$LOG"
fi

echo "horizon_perf_off done $(date)" >> "$LOG"
