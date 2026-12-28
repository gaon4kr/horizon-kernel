#!/system/bin/sh
# Horizon Kernel - runtime tuning for knobs that CANNOT be baked in:
#   1) schedtune cgroup values: /dev/stune/top-app and /dev/stune/foreground
#      are created and owned by Android userspace (init/libprocessgroup) at
#      boot; the kernel cannot pre-set groups that do not exist yet.
#   2) GED GPU policy: ged_dvfs.c recomputes the margin every DVFS cycle and
#      owns the freq-floor clamp, so the durable control points are the HAL
#      debugfs entries, not compile-time defaults.
# Baked into the kernel already (no script needed):
#   - schedutil up=0/down=20000 (cpufreq_schedutil.c defines)
#   - touch boost max OPP / 300ms (tchbst.h)
#   - runtime idle = WFI only (cpuidle-mt67xx_v2.c)
# Install: copy to /data/adb/service.d/horizon_perf.sh and chmod 755.
# Revert:  sh scripts/horizon_perf_off.sh as root.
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
    else echo "FAIL $2=$1" >> "$LOG"; fi
  else
    echo "SKIP $2 (missing)" >> "$LOG"
  fi
}

# 1) CPU priority: top-app AND foreground (SystemUI renders notifications,
#    charging animation, shade) get max boost + idle-core preference.
w 1  "$STUNE/top-app/schedtune.prefer_idle"
w 10 "$STUNE/top-app/schedtune.boost"
w 1  "$STUNE/foreground/schedtune.prefer_idle"
w 10 "$STUNE/foreground/schedtune.boost"

# 2) GPU: stop it sitting at low OPPs.
#    a) 20% DVFS margin. Setter verified in ged_dvfs.c
#       (ged_dvfs_margin_value): 0~100 -> CONFIGURE_MARGIN_MODE, and each
#       DVFS cycle sets gx_fb_dvfs_margin = value*10 (10-bias). 20 => 200.
#    b) Permanent floor at the 2nd-highest OPP. Setter verified:
#       ged_dvfs_custom_boost_gpu_freq(level), 0 = highest OPP; EVERY freq
#       commit is clamped to idx <= level in ged_dvfs_gpu_freq_commit().
#       Level 1 (not 0) leaves one step of thermal headroom; under real
#       load the 20% margin still targets the top OPP.
#    Note: loading_base_dvfs_step stays at default 0 - verified in
#       ged_dvfs.c that 0 already jumps straight to max on fallback
#       events; a nonzero step would make ramps SLOWER.
w 1  /sys/module/ged/parameters/boost_gpu_enable
GEDHAL=/sys/kernel/debug/ged/hal
w 20 "$GEDHAL/dvfs_margin_value"
if [ -e "$GEDHAL/total_gpu_freq_level_count" ] && [ -e "$GEDHAL/custom_boost_gpu_freq" ]; then
  N=$(cat "$GEDHAL/total_gpu_freq_level_count")
  case "$N" in
    ''|*[!0-9]*) echo "FAIL: bad OPP count '$N'" >> "$LOG" ;;
    *)
      if [ "$N" -ge 2 ]; then
        w 1 "$GEDHAL/custom_boost_gpu_freq"
        echo "GPU OPP count=$N floor=level 1 (2nd highest)" >> "$LOG"
      else
        echo "SKIP floor: only $N OPP(s)" >> "$LOG"
      fi
      ;;
  esac
else
  echo "SKIP $GEDHAL (missing)" >> "$LOG"
fi

# Record the real (overclocked) GPU OPP table for the repo's knowledge.
[ -e /proc/gpufreq/gpufreq_opp_dump ] && cat /proc/gpufreq/gpufreq_opp_dump >> "$LOG"

echo "readback top-app boost=$(cat "$STUNE/top-app/schedtune.boost") fg boost=$(cat "$STUNE/foreground/schedtune.boost")" >> "$LOG"
echo "horizon_perf done $(date)" >> "$LOG"
