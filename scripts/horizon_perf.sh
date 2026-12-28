#!/system/bin/sh
# Horizon Kernel - max CPU+GPU responsiveness tuning.
# Install: copy to /data/adb/service.d/horizon_perf.sh and chmod 755 (Magisk/APatch).
# Revert:  sh scripts/horizon_perf_off.sh as root (restores previous defaults).
# Every knob verified against horizon-s source:
#   kernel/sched/tune.c                 schedtune boost/prefer_idle
#   performance/tchbst/user/utch.c      touch boost commands (enable/touch_opp/duration)
#   performance/include/tchbst.h        defaults: OPP idx 2, 100ms, EAS 80
#   drivers/cpuidle/cpuidle-mt67xx_v2.c deep idle states, 2-5ms exit latency
#   drivers/cpuidle/sysfs.c             per-state disable attribute
#   gpu/ged/src/ged_dvfs.c              gx_fb_dvfs_margin (10-bias, default 100)
#   kernel/sched/cpufreq_schedutil.c    up/down_rate_limit_us
#   base/power/cpufreq_v1/.../mtk_cpufreq_api.c  OPP idx 0 = max freq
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

# 1) CPU priority: top-app AND foreground get max boost + idle-core preference.
#    SystemUI (notifications, charging animation, shade) runs in foreground;
#    Davey traces showed its frame-start delay is CPU-side, not GPU.
w 1  "$STUNE/top-app/schedtune.prefer_idle"
w 10 "$STUNE/top-app/schedtune.boost"
w 1  "$STUNE/foreground/schedtune.prefer_idle"
w 10 "$STUNE/foreground/schedtune.boost"

# 2) schedutil: instant ramp up, hold 20ms. Covers both 4.9 sysfs layouts
#    (global cpufreq/schedutil vs per-policy policyX/schedutil); w() skips
#    whichever does not exist on this kernel.
w 0     /sys/devices/system/cpu/cpufreq/schedutil/up_rate_limit_us
w 20000 /sys/devices/system/cpu/cpufreq/schedutil/down_rate_limit_us
for p in /sys/devices/system/cpu/cpufreq/policy*; do
  w 0     "$p/schedutil/up_rate_limit_us"
  w 20000 "$p/schedutil/down_rate_limit_us"
done

# 3) Touch boost: max OPP (idx 0 = highest freq) and a 300ms window so
#    overlay animations stay boosted through their last frame (default
#    was OPP idx 2 for only 100ms).
UTCH=/proc/perfmgr/tchbst/user/usrtch
w "enable 1"           "$UTCH"
w "touch_opp 0"        "$UTCH"
w "duration 300000000" "$UTCH"

# 4) Keep cores out of deep idle (2-5ms exit latency); WFI (rgidle) stays.
#    Removes wake latency when a notification/overlay suddenly appears.
#    Trade-off: higher idle power draw. Revert with horizon_perf_off.sh.
for cpu in /sys/devices/system/cpu/cpu[0-7]; do
  for st in "$cpu"/cpuidle/state*; do
    [ -d "$st" ] || continue
    case "$(cat "$st/name" 2>/dev/null)" in
      dpidle|SODI3|SODI|MCDI|slidle) w 1 "$st/disable" ;;
    esac
  done
done

# 5) GPU: GED DVFS margin 10% -> 20% (10-bias units per ged_dvfs.c) so a
#    sudden composition load commits a higher OPP sooner. boost_gpu_enable
#    defaults to 1; assert it. (gpu_boost_level is write-only in this GED
#    version - no consumer in ged_dvfs.c - so it is deliberately not used.)
w 1   /sys/module/ged/parameters/boost_gpu_enable
w 200 /sys/module/ged/parameters/gx_fb_dvfs_margin

echo "readback top-app boost=$(cat "$STUNE/top-app/schedtune.boost") fg boost=$(cat "$STUNE/foreground/schedtune.boost")" >> "$LOG"
[ -e "$UTCH" ] && cat "$UTCH" >> "$LOG"
echo "horizon_perf done $(date)" >> "$LOG"
