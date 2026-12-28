#!/system/bin/sh
# Horizon Kernel - revert the RUNTIME knobs set by horizon_perf.sh:
#   foreground boost back to 5, GED DVFS margin back to 10%.
# Run as root: sh horizon_perf_off.sh   (no reboot needed)
# NOTE: touch boost (tchbst.h), idle policy (cpuidle-mt67xx_v2.c),
# schedutil rates and the GPU OPP ladder (gpufreq SEG2) are baked into
# the kernel; reverting those means reflashing the previous kernel zip
# (keep your boot backup).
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
w 10 /sys/kernel/debug/ged/hal/dvfs_margin_value

echo "horizon_perf_off done $(date)" >> "$LOG"
