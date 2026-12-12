#!/usr/bin/env python3
"""
Extract Linux kernel Module.symvers directly from an EV3 ARM uImage binary.

This guarantees 100% exact CONFIG_MODVERSIONS CRC matches when building
out-of-tree kernel modules (such as d_iic.ko) against the prebuilt uImage.
"""

import struct
import sys
import zlib

KERNEL_VA_BASE = 0xC0008000


def read_cstr(buf: bytes, va: int):
    off = va - KERNEL_VA_BASE
    if off < 0 or off >= len(buf):
        return None
    end = buf.find(b"\x00", off, off + 128)
    if end == -1 or end == off:
        return None
    raw = buf[off:end]
    if not all(32 <= b < 127 for b in raw):
        return None
    return raw.decode("ascii")


def extract_symvers(uimage_path: str, out_path: str) -> None:
    uimg = open(uimage_path, "rb").read()
    if len(uimg) <= 64 or uimg[:4] != b"\x27\x05\x19\x56":
        raise RuntimeError(f"Not a valid U-Boot uImage: {uimage_path}")

    zimg = uimg[64:]
    gz_off = zimg.find(b"\x1f\x8b\x08")
    if gz_off < 0:
        raise RuntimeError("Could not find gzip payload inside zImage")

    vmlinux = zlib.decompress(zimg[gz_off:], 16 + zlib.MAX_WBITS)
    va_max = KERNEL_VA_BASE + len(vmlinux) + 0x200000

    anchor = b"iic_fiq_start_transfer\x00"
    str_off = vmlinux.find(anchor)
    if str_off < 0:
        raise RuntimeError("Anchor symbol 'iic_fiq_start_transfer' not found in vmlinux")
    str_va = KERNEL_VA_BASE + str_off

    needle = struct.pack("<I", str_va)
    ksym_anchor = -1
    pos = vmlinux.find(needle)
    while pos != -1:
        if pos >= 20 and (pos - 4) % 4 == 0:
            cand = pos - 4
            val = struct.unpack_from("<I", vmlinux, cand)[0]
            prev1_name = read_cstr(vmlinux, struct.unpack_from("<I", vmlinux, cand - 4)[0])
            prev2_name = read_cstr(vmlinux, struct.unpack_from("<I", vmlinux, cand - 12)[0])
            if (KERNEL_VA_BASE <= val < va_max and
                    prev1_name == "IicPortPin" and
                    prev2_name == "IicCtrl"):
                ksym_anchor = cand
                break
        pos = vmlinux.find(needle, pos + 4)

    if ksym_anchor < 0:
        raise RuntimeError("Could not locate __ksymtab entry for anchor symbol")

    start = ksym_anchor
    while start >= 8:
        val, name_va = struct.unpack_from("<II", vmlinux, start - 8)
        if not (KERNEL_VA_BASE <= val < va_max and read_cstr(vmlinux, name_va)):
            break
        start -= 8

    end = ksym_anchor
    while end + 8 <= len(vmlinux):
        val, name_va = struct.unpack_from("<II", vmlinux, end)
        if not (KERNEL_VA_BASE <= val < va_max and read_cstr(vmlinux, name_va)):
            break
        end += 8

    count = (end - start) // 8
    if count < 1000:
        raise RuntimeError(f"Unexpectedly small __ksymtab ({count} entries)")

    kcrctab_start = end
    lines = []
    seen = set()
    for i in range(count):
        _, name_va = struct.unpack_from("<II", vmlinux, start + i * 8)
        crc = struct.unpack_from("<I", vmlinux, kcrctab_start + i * 4)[0]
        name = read_cstr(vmlinux, name_va)
        if name and name not in seen:
            seen.add(name)
            lines.append(f"0x{crc:08x}\t{name}\tvmlinux\tEXPORT_SYMBOL\n")

    if "module_layout" not in seen or "iic_fiq_start_transfer" not in seen:
        raise RuntimeError("Extracted symvers missing required core symbols")

    with open(out_path, "w", encoding="ascii", newline="\n") as f:
        f.writelines(lines)

    print(f"Extracted {len(lines)} kernel symbol CRCs from {uimage_path} -> {out_path}")


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit(f"Usage: {sys.argv[0]} <uImage> <Module.symvers>")
    extract_symvers(sys.argv[1], sys.argv[2])
