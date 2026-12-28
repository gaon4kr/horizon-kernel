#!/system/bin/sh
# Remine R1 - network tuning for streaming.
# BBR congestion control is already baked (CONFIG_DEFAULT_BBR=y); BBR needs
# adequate socket buffers to fill the bandwidth-delay product of Wi-Fi/LTE.
# This raises the TCP buffer ceilings to 8 MB (auto-tuning stays on via
# tcp_moderate_rcvbuf, so idle connections keep small buffers).
# Install: copy to /data/adb/service.d/remine_net.sh and chmod 755.
# Credit: gaon4kr

LOG=/data/local/tmp/remine_net.log
echo "remine_net start $(date)" > "$LOG"

w() {
  if [ -e "$2" ]; then
    if echo "$1" > "$2" 2>>"$LOG"; then echo "OK   $2=$1" >> "$LOG"
    else echo "FAIL $2=$1" >> "$LOG"; fi
  else
    echo "SKIP $2 (missing)" >> "$LOG"
  fi
}

# Socket buffer ceilings (bytes).
w 8388608 /proc/sys/net/core/rmem_max
w 8388608 /proc/sys/net/core/wmem_max

# TCP autotuning ranges: min / default / max (bytes).
w "4096 87380 8388608" /proc/sys/net/ipv4/tcp_rmem
w "4096 16384 8388608" /proc/sys/net/ipv4/tcp_wmem

# Keep receive-buffer autotuning enabled (BBR grows the window as needed).
w 1 /proc/sys/net/ipv4/tcp_moderate_rcvbuf

# Confirm the baked congestion control is actually active.
CC=$(cat /proc/sys/net/ipv4/tcp_congestion_control 2>/dev/null)
echo "tcp_congestion_control=$CC" >> "$LOG"
[ "$CC" = "bbr" ] || echo "WARN: expected bbr, got '$CC'" >> "$LOG"

echo "remine_net done $(date)" >> "$LOG"
