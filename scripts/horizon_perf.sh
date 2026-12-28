#!/system/bin/sh
# Horizon Kernel - runtime tuning for knobs that CANNOT be baked in:
#   1) schedtune cgroup values: /dev/stune/top-app and /dev/stune/foreground
#      are created and owned by Android userspace (init/libprocessgroup) at
#      boot; the kernel cannot pre-set groups that do not exist yet.
#   2) GED GPU DVFS margin: ged_dvfs.c recomputes gx_fb_dvfs_margin from
#      dvfs_margin_value every DVFS cycle (GED_ENABLE_DYNAMIC_DVFS_MARGIN),
#      so the durable control point is the HAL setter, not the margin param.
# Baked into the kernel already (no script needed):
#   - schedutil up=0/down=20000 (cpufreq_schedutil.c defines)
#   - touch boost max OPP / 300ms (tchbst.h) + kernel input-hook ktch
#   - runtime idle = WFI only (cpuidle-mt67xx_v2.c)
#   - GPU OPP ladder 600-830 MHz in 25 MHz steps (gpufreq SEG2 table):
#     the table's own 600 MHz minimum is the floor, so NO GED freq clamp
#     is set here (custom_boost_gpu_freq=1 would pin 800 MHz on the new
#     10-point table and defeat the fine-grained ladder).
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

# GED control/monitoring nodes live in debugfs; mount it if not mounted.
# (Requires the Remine R1 kernel with CONFIG_DEBUG_FS=y.)
if [ ! -d /sys/kernel/debug/ged ]; then
  mount -t debugfs debugfs /sys/kernel/debug 2>>"$LOG" \
    || echo "FAIL mount debugfs" >> "$LOG"
fi

# 1) CPU priority: top-app AND foreground (SystemUI renders notifications,
#    charging animation, shade) get max boost + idle-core preference.
w 1  "$STUNE/top-app/schedtune.prefer_idle"
w 10 "$STUNE/top-app/schedtune.boost"
w 1  "$STUNE/foreground/schedtune.prefer_idle"
w 10 "$STUNE/foreground/schedtune.boost"

# Foreground focus: background groups get zero boost (Android's default,
# asserted here so nothing else can raise them).
w 0 "$STUNE/background/schedtune.boost"
w 0 "$STUNE/system-background/schedtune.boost"

# 2) GPU: 20% DVFS margin so load spikes target a higher OPP sooner.
#    Setter verified in ged_dvfs.c (ged_dvfs_margin_value): 0~100 ->
#    CONFIGURE_MARGIN_MODE, margin = value*10 (10-bias) each cycle.
#    With the 25 MHz OPP ladder this ramps smoothly instead of jumping.
w 1  /sys/module/ged/parameters/boost_gpu_enable
w 20 /sys/kernel/debug/ged/hal/dvfs_margin_value

# 3) FPSGO FBT: +10% CPU frequency headroom during frame boost.
#    bhr semantics verified in fbt_cpu.c: boost floor = (clus_floor% + bhr)%
#    of max freq; fbt_cpu_set_bhr validates 0-100; default 0.
w 10 /sys/module/fbt_cpu/parameters/bhr

# 4) GED KPI frame-aware CPU/GPU boost: defaults verified =1 in ged_kpi.c;
#    assert them so the state survives any vendor-side reset.
w 1 /sys/module/ged/parameters/is_GED_KPI_enabled
w 1 /sys/module/ged/parameters/enable_cpu_boost
w 1 /sys/module/ged/parameters/enable_gpu_boost

# Record the real GPU OPP table for the repo's knowledge.
[ -e /proc/gpufreq/gpufreq_opp_dump ] && cat /proc/gpufreq/gpufreq_opp_dump >> "$LOG"

echo "readback top-app boost=$(cat "$STUNE/top-app/schedtune.boost") fg boost=$(cat "$STUNE/foreground/schedtune.boost")" >> "$LOG"
echo "horizon_perf done $(date)" >> "$LOG"
