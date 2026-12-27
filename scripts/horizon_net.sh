#!/system/bin/sh
# Horizon network tuning: steadier ping + better link utilization.
# No DNS / VPN / 3rd-party. Runtime sysctl/sysfs only; reversible on reboot.
# NOTE: cannot exceed your physical link / carrier plan capacity.
# Install: /data/adb/service.d/horizon_net.sh, chmod 755. Credit: gaon4kr
LOG=/data/local/tmp/horizon_net.log
echo "horizon_net $(date)" > "$LOG"

s() { # s <value> <path>
  if [ -e "$2" ]; then
    if echo "$1" > "$2" 2>>"$LOG"; then echo "OK   $2=$1" >> "$LOG"
    else echo "FAIL $2" >> "$LOG"; fi
  else
    echo "SKIP $2 (missing)" >> "$LOG"
  fi
}

# TCP buffer ceilings: let the window grow to fill high-bandwidth links.
s "4096 87380 16777216" /proc/sys/net/ipv4/tcp_rmem
s "4096 65536 16777216" /proc/sys/net/ipv4/tcp_wmem
s 16777216 /proc/sys/net/core/rmem_max
s 16777216 /proc/sys/net/core/wmem_max

# Keep congestion window after idle -> throughput/ping stay stable after pauses.
s 0 /proc/sys/net/ipv4/tcp_slow_start_after_idle

# Discover path MTU (avoid fragmentation blackholes); faster handshake (TFO).
s 1 /proc/sys/net/ipv4/tcp_mtu_probing
s 3 /proc/sys/net/ipv4/tcp_fastopen

# Softirq throughput under load.
s 2000 /proc/sys/net/core/netdev_max_backlog
s 600 /proc/sys/net/core/netdev_budget

# Prefer low latency over batched throughput (older kernels expose this).
s 1 /proc/sys/net/ipv4/tcp_low_latency

# BBR if the kernel exposes it (enabled via CONFIG_TCP_CONG_BBR).
if grep -qw bbr /proc/sys/net/ipv4/tcp_available_congestion_control 2>/dev/null; then
  s bbr /proc/sys/net/ipv4/tcp_congestion_control
else
  echo "SKIP bbr (not in kernel)" >> "$LOG"
fi

# WiFi power-save off -> steadier ping (only if iw exists).
if command -v iw >/dev/null 2>&1; then
  if iw dev wlan0 set power_save off 2>>"$LOG"; then
    echo "OK   wlan0 power_save off" >> "$LOG"
  else
    echo "FAIL wlan0 power_save" >> "$LOG"
  fi
else
  echo "SKIP iw (not present)" >> "$LOG"
fi

echo "horizon_net done $(date)" >> "$LOG"
