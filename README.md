# Horizon Kernel — Redmi 6 (cereus) / MT6765

Custom 4.9 kernel for Redmi 6 (cereus) / Redmi 6A (cactus), focused on real,
measured performance and stability on Android 12+ (GSI / Lineage) with the 0.6 ALPS vendor.

## Features
- CPU/GPU/CCI overclock + balanced voltage (see release notes).
- `schedutil` with instant ramp (`up_rate_limit_us=0`) and longer hold (`down=20000`).
- `swappiness=100` for zram headroom (2 GB lz4 zram).
- Verified schedtune foreground boost (see `scripts/horizon_perf.sh`).
- WireGuard support.
- No built-in root (use Magisk / APatch).

## Branches
- `alps-0.6` — stable, recommended.
- `horizon-s` — CI flashable-zip packaging + docs + tuning script.
- `0.6-test` — experimental (built-in WLAN); may not boot. Do not daily-drive.

## Build (CI)
Push to any branch or run **Build Kernel** manually. Artifacts:
- `kernel-build` — `Image.gz-dtb` + `build.log`.
- `HorizonKernel-flashable` — ready-to-flash AnyKernel3 zip (from `0.6-improve`).

## Install
1. Back up boot: `dd if=/dev/block/mmcblk0p28 of=/sdcard/boot_backup.img`
2. Flash the AnyKernel3 zip via TWRP / your root manager, or fastboot the image.
3. Reboot and let the device settle before judging performance.

## Optional tuning (verified)
Copy `scripts/horizon_perf.sh` to `/data/adb/service.d/horizon_perf.sh`, `chmod 755`, reboot.
Measured: median frame 34 ms → 13 ms, legacy jank 84% → 0%.

## Notes / known limits
- WiFi/BT rely on prebuilt 0.6-vendor modules; kernel config changes must preserve
  their symbol ABI (`CONFIG_MODVERSIONS`).
- Google-app voice input may be silent on this GSI+vendor (vendor audio DSP); other apps work.
- Google app / services cannot hear the mic at all, the kernel is fine. It's normal, same thing happened on the stock ROM.

## Credits
- gaon4kr (Horizon Kernel).
- Base: Mayuri-Chan / certus (MT6765) sources.
- AnyKernel3: osm0sis.
