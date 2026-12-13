# LEGO MINDSTORMS EV3 Custom Firmware (`V1.10M`)

[![Build EV3 1.10E Firmware](https://github.com/romdev1/ev3customFirmware/actions/workflows/build-firmware.yml/badge.svg)](https://github.com/romdev1/ev3customFirmware/actions/workflows/build-firmware.yml)

**English** | [Русский](README.ru.md) | [Suomi](README.fi.md)

Enhanced custom firmware based on **LEGO MINDSTORMS EV3 1.10E** (fork of [`romdev1/ev3sources`](https://github.com/romdev1/ev3sources)), focused on instant USB UF2 drive mounting on Windows, high-speed I2C sensor support, faster brick boot, live battery voltage monitoring, and 100% compatibility with **BrickCode (WebHID & UF2)**, Microsoft MakeCode, and official LEGO EV3 software.

---

## Custom Firmware Features (`V1.10M`)

| Feature | Details |
|---|---|
| **Instant EV3 USB Flash Drive** | Fixes the ~30–60s Windows Explorer mount/open hang on 1.10E: `sys/init` loads `d_usbdev.ko` with `stall=0 removable=1` (eliminating TI MUSB bulk-stall SCSI timeouts on Windows 10/11), waits for `/dev/nbd0` readiness, and suppresses boot-time `printk` spam. `uf2d` adds 64 KB batched NBD I/O, precomputed RAM FAT16 table, cached file descriptors, FAT16 spec fixes (`dmesg.txt` cluster count, `FAT[0]=0xFFF8`, space-padded volume label), and ignores non-UF2 Windows metadata writes so the drive does not spuriously disconnect/reconnect. |
| **Unlocked I2C Sensor Speeds (`d_iic.ko` + `libc_input.so`)** | Removes the 10 ms polling throttle (`MIN_IIC_REPEAT_TIME`: `10 ms → 1 ms`, `IIC_TIMER_RESOLUTION`: `2 ms → 1 ms`, immediate `Time=0` transfers). Raises default I2C bus clock from 10 kHz to **100 kHz**, while automatically probing sensors at safe **10 kHz** and keeping **10 kHz** for legacy LEGO NXT `Sonar` and `Temp.` sensors. Supports **1–500 kHz** runtime speed control globally or per port (see below). |
| **Faster EV3 Boot** | Moves slow Bluetooth (`hciattach` + `sdptool`), Wi-Fi (`rtl8192cu.ko`), `rc.local`, and directory cache warm-up into the background (`ev3init.sh` + `sys/init`), cutting ~7–10 seconds before the menu and USB come online. `c_bt.c` cleanly retries `hci_open_dev(0)` until `hci0` is ready so Bluetooth stays race-free. |
| **Live Battery Voltage & Firmware Marking** | Displays live pack voltage (`X.XXV`) permanently in the EV3 top status bar (`c_ui.c`). `Brick Info` displays `Brick FW: V1.10M` and live `total/per-cell avg` (`X.XXV/X.XX`, ÷6 for 6×AA) in `Brick OS build:` *(note: EV3 hardware has one shared `Cell123456` ADC across all 6 cells in series)*. `info_uf2.txt` shows `(EV3-MOD 1.10M)` while keeping `Board-ID: LEGO-EV3-v0` and `BYTECODE_VERSION 1.10` unchanged. |
| **100% BrickCode WebHID & ABI Compatibility** | Interface 0 HID (`f_rudolf`, `VID 0x0694`, `PID 0x0005`, `buflen=1024`) in `d_usbdev.ko` is completely untouched, and all existing `/dev/lms_iic` structs/ioctls (`IIC_SET_CONN`, `IIC_READ_TYPE_INFO`, `IIC_SETUP`, `IIC_SET`) preserve exact ARMv5 ABI compatibility with BrickCode native ELF binaries. |

### Runtime I2C Speed Control (`1–500 kHz`)
You can adjust I2C clock speed on the fly without rebooting:
- **Global default (sysfs):**
  ```sh
  echo 400 > /sys/module/d_iic/parameters/IicSpeed
  ```
- **Per-port text command via `/dev/lms_iic`** (`0–3` = input ports 1–4, `*` = all ports, `0` kHz = restore auto mode):
  ```sh
  echo "S0 400" > /dev/lms_iic   # Set Port 1 to 400 kHz
  echo "S* 100" > /dev/lms_iic   # Set all ports to 100 kHz
  echo "S0 0"   > /dev/lms_iic   # Restore auto mode on Port 1
  ```
- **Per-port ioctl:** `IIC_SET_SPEED` (`_IOWR('i', 7, IICSPEED)`) and `IIC_GET_SPEED` (`_IOWR('i', 8, IICSPEED)`) on `/dev/lms_iic` (defined in `lms2012/lms2012/source/lms2012.h`).

---

## Quick Start: Build with Docker

The included `Dockerfile` installs the **exact original LEGO EV3 cross-compiler** (`Sourcery G++ Lite 2009q1-203`, GCC 4.3.3, glibc 2.8) plus the EV3 Linux 2.6.33-rc4 kernel headers with exact `Module.symvers` CRCs extracted from `uImage` (`lms2012/open_first/scripts/extract_symvers.py`), so both userspace binaries and `d_iic.ko` are 100% ABI/vermagic-compatible with the EV3 brick.

### 1. Build the toolchain container (once)
```bash
docker build -t ev3-110e-builder .
```

### 2. Compile userspace & `d_iic.ko` (`libc_*.so`, `lms2012`, `uf2d`, `d_iic.ko`)
```bash
# Linux / macOS
docker run --rm -v "$(pwd):/workspace" ev3-110e-builder all

# Windows PowerShell
docker run --rm -v "${PWD}:/workspace" ev3-110e-builder all
```

### 3. Build a complete 16 MB flashable firmware image (`.bin`)
```bash
# Linux / macOS
docker run --rm -v "$(pwd):/workspace" ev3-110e-builder firmware

# Windows PowerShell
docker run --rm -v "${PWD}:/workspace" ev3-110e-builder firmware
```
The resulting `16,384,000`-byte flashable image is written to:
```
lms2012/open_first/EV3-1.10E-custom.bin
```

### Automated Builds (GitHub Actions)
Every push to `main`, pull request, or manual run (`Actions → Build EV3 1.10E Firmware → Run workflow`) automatically builds and verifies the 16 MB firmware image and uploads `EV3-1.10E-custom.bin` + its `.sha256` checksum as a workflow artifact. Pushing a version tag (e.g. `git tag v1.10M && git push origin v1.10M`) automatically publishes a GitHub Release with the firmware binary attached.

---

## Base Architecture (1.09 → 1.10E)

This fork builds on the reconstructed LEGO EV3 1.10E tree:

| Component | Base 1.10E Status | Custom `V1.10M` Changes |
|---|---|---|
| `lms2012` VM & `libc_input.so` | `VERS 1.10`, `EDUCATIONVERS`, `BYTECODE_VERSION 1.10` | `MIN_IIC_REPEAT_TIME = 1`, added `IIC_SET_SPEED` / `IIC_GET_SPEED` definitions. |
| `libc_com.so` | `EDUCATIONVERS` Apple MFi strings | Race-free `hci_open_dev(0)` retry in `c_bt.c` for background Bluetooth startup. |
| `libc_ui.so` | Patched `dLcdDrawBitmap()` coordinate clamp | `V1.10M` FW label, live top-bar voltage (`X.XXV`), live `Brick Info` pack/cell voltage (`X.XXV/X.XX`). |
| `uf2d` (`lms2012/uf2d/`) | Reconstructed FAT16 / UF2 NBD server on `/dev/nbd0` | 64 KB batched NBD I/O, RAM FAT16 cache, fd cache, FAT16 spec fixes, non-UF2 write filtering, `EV3-MOD 1.10M` tag. |
| `d_iic.ko` (`lms2012/d_iic/`) | Built in Docker/CI from source with exact `uImage` CRCs | 1 ms hrtimer, zero-wait `Time=0` transfers, 100 kHz default (10 kHz probe & LEGO NXT Sonar/Temp), runtime 1–500 kHz control. |
| `d_usbdev.ko` | Prebuilt 1.10E composite HID + Mass Storage driver | Loaded with `stall=0 removable=1` in `sys/init`; Interface 0 HID untouched. |
| `uBoot`, `uImage`, `rootfs_overlay` | 1.10E U-Boot, Linux 2.6.33-rc4 (`NBD=y`, `MUSB_PIO_ONLY=y`), `rtl8192cu.ko` | Background Bluetooth/Wi-Fi startup in `ev3init.sh`; NBD readiness wait & early `printk` level in `sys/init`. |

---

## License & Credits

- Original `lms2012` firmware: Copyright (C) 2010–2013 The LEGO Group, licensed under **GPL-2.0-or-later** (see [LICENSE](LICENSE)).
- 1.10E reconstruction and custom `V1.10M` modifications (`uf2d`, `d_iic`, `c_ui`, `c_bt`, init scripts, `Makefile`, `Dockerfile`) are provided under the same **GPL-2.0-or-later** license.
- LEGO® and MINDSTORMS® are trademarks of The LEGO Group, which is not affiliated with this community project.
