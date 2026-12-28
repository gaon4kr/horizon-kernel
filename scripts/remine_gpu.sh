#!/system/bin/sh
# Remine R1 - GPU frequency freedom tool.
# MTK GPUs have no standard "governor" sysfs (GED is the governor), which is
# why kernel-manager apps show Governor/Load as Unavailable. These are the
# VERIFIED native control points of this kernel:
#   /proc/gpufreq/gpufreq_opp_freq        write KHz to LOCK at that OPP, 0 = free
#   /sys/kernel/debug/ged/hal/custom_boost_gpu_freq    floor LEVEL (0=highest)
#   /sys/kernel/debug/ged/hal/custom_upbound_gpu_freq  ceiling LEVEL (0=highest)
#   /sys/kernel/debug/ged/hal/current_freqency         current freq (source typo)
# Usage (root): sh remine_gpu.sh status|lock <KHz>|free|min <L>|max <L>|reset
# Credit: gaon4kr

GEDHAL=/sys/kernel/debug/ged/hal
OPPFREQ=/proc/gpufreq/gpufreq_opp_freq
OPPDUMP=/proc/gpufreq/gpufreq_opp_dump

[ "$(id -u)" = "0" ] || { echo "ERROR: run as root (su -c 'sh remine_gpu.sh ...')"; exit 1; }

if [ ! -d "$GEDHAL" ]; then
  mount -t debugfs debugfs /sys/kernel/debug 2>/dev/null
fi
[ -d "$GEDHAL" ] || { echo "ERROR: $GEDHAL missing - kernel needs CONFIG_DEBUG_FS=y (Remine R1 build)"; exit 1; }

levels() { cat "$GEDHAL/total_gpu_freq_level_count" 2>/dev/null; }

valid_level() {
  N=$(levels)
  case "$1" in ''|*[!0-9]*) return 1 ;; esac
  case "$N" in ''|*[!0-9]*) return 1 ;; esac
  [ "$1" -ge 0 ] && [ "$1" -lt "$N" ]
}

case "$1" in
  status)
    echo "current_freq_khz=$(cat "$GEDHAL/current_freqency" 2>/dev/null)"
    echo "gpu_utilization=$(cat "$GEDHAL/gpu_utilization" 2>/dev/null)"
    echo "opp_levels=$(levels)"
    echo "--- OPP table ---"
    cat "$OPPDUMP" 2>/dev/null
    echo "--- driver state ---"
    grep -E 'g_cur_opp_freq|g_max_limited_idx|g_segment_id' /proc/gpufreq/gpufreq_var_dump 2>/dev/null
    ;;
  lock)
    [ -n "$2" ] || { echo "ERROR: usage: lock <KHz> (e.g. 830000)"; exit 1; }
    case "$2" in ''|*[!0-9]*) echo "ERROR: KHz must be a number"; exit 1 ;; esac
    if ! grep -q "freq = $2," "$OPPDUMP" 2>/dev/null; then
      echo "ERROR: $2 KHz is not in the OPP table:"; cat "$OPPDUMP"; exit 1
    fi
    echo "$2" > "$OPPFREQ" || { echo "ERROR: write failed"; exit 1; }
    echo "LOCKED at $2 KHz (write 'free' to release)"
    ;;
  free)
    echo 0 > "$OPPFREQ" || { echo "ERROR: write failed"; exit 1; }
    echo "FREE running (DVFS active)"
    ;;
  min)
    valid_level "$2" || { echo "ERROR: level must be 0..$(($(levels)-1)) (0=highest freq)"; exit 1; }
    echo "$2" > "$GEDHAL/custom_boost_gpu_freq" || { echo "ERROR: write failed"; exit 1; }
    echo "GPU floor set to level $2"
    ;;
  max)
    valid_level "$2" || { echo "ERROR: level must be 0..$(($(levels)-1)) (0=highest freq)"; exit 1; }
    echo "$2" > "$GEDHAL/custom_upbound_gpu_freq" || { echo "ERROR: write failed"; exit 1; }
    echo "GPU ceiling set to level $2"
    ;;
  reset)
    N=$(levels)
    case "$N" in ''|*[!0-9]*) echo "ERROR: cannot read OPP level count"; exit 1 ;; esac
    echo 0 > "$OPPFREQ"
    echo $((N-1)) > "$GEDHAL/custom_boost_gpu_freq"
    echo 0 > "$GEDHAL/custom_upbound_gpu_freq"
    echo "RESET: free running, no floor/ceiling clamps"
    ;;
  *)
    echo "usage: sh remine_gpu.sh status|lock <KHz>|free|min <level>|max <level>|reset"
    exit 1
    ;;
esac
