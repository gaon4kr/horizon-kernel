#!/system/bin/sh
# Remine R1 - jank measurement harness.
# Usage (root): sh measure_jank.sh [package] [seconds]
#   default package: com.google.android.youtube, default window: 60s
# Resets the app's gfxinfo counters, waits the window while you use the app
# (reproduce the popups: pause taps, shade pull, notification), then prints
# and saves the summary. Compare two runs to judge a tuning change.
# Credit: gaon4kr

PKG=${1:-com.google.android.youtube}
DUR=${2:-60}

case "$DUR" in
  ''|*[!0-9]*) echo "ERROR: seconds must be a number, got '$DUR'"; exit 1 ;;
esac
[ "$DUR" -ge 5 ] || { echo "ERROR: window must be >= 5s"; exit 1; }

command -v dumpsys >/dev/null 2>&1 || { echo "ERROR: dumpsys not found (run as root)"; exit 1; }

if ! dumpsys gfxinfo "$PKG" 2>/dev/null | grep -q "Graphics info for pid"; then
  echo "ERROR: $PKG is not running - open the app first"
  exit 1
fi

OUT=/data/local/tmp/jank_${PKG}_$(date +%Y%m%d_%H%M%S).txt

dumpsys gfxinfo "$PKG" reset >/dev/null 2>&1
echo "measuring $PKG for ${DUR}s - use the app now (popups, taps, shade)..."
sleep "$DUR"

{
  echo "package=$PKG window=${DUR}s date=$(date)"
  dumpsys gfxinfo "$PKG" 2>/dev/null | grep -E \
    "Total frames|Janky|percentile|Number Missed Vsync|Number High input latency|Number Slow UI thread|Number Frame deadline"
} > "$OUT"

cat "$OUT"
echo "saved: $OUT"
