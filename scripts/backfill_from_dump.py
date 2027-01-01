#!/usr/bin/env python3
'''Parse ty300_bsp_ro_dump.tar.gz and extract concrete values to backfill TODO_FROM_DUMP items.'''
import json
import re
import sys
import tarfile
from pathlib import Path


def read_member(tf: tarfile.TarFile, suffix: str) -> str:
    for m in tf.getmembers():
        if m.isfile() and m.name.endswith(suffix):
            f = tf.extractfile(m)
            if f:
                return f.read().decode("utf-8", errors="ignore")
    return ""


def main():
    if len(sys.argv) != 2:
        print(f"Usage: {sys.argv[0]} /path/to/ty300_bsp_ro_dump.tar.gz")
        sys.exit(1)

    archive = Path(sys.argv[1])
    if not archive.is_file():
        print(f"[ERROR] File not found: {archive}")
        sys.exit(1)

    with tarfile.open(archive, "r:gz") as tf:
        dmesg = read_member(tf, "p0/dmesg.txt")
        mtd = read_member(tf, "p0/mtd.txt")
        ubinfo = read_member(tf, "p0/ubinfo.txt")
        cpuinfo = read_member(tf, "p0/cpuinfo.txt")
        cmdline = read_member(tf, "p0/cmdline.txt")
        dt_compat = read_member(tf, "p0/dt_compatible.txt")
        dt_model = read_member(tf, "p0/dt_model.txt")
        modinfo = read_member(tf, "p1/modinfo.txt")
        pci = read_member(tf, "p1/pci_devices.txt")
        wl_info = read_member(tf, "p1/wl_info.txt")
        gpio = read_member(tf, "p1/debug_gpio.txt")
        libc_ls = read_member(tf, "p2/libc_ls.txt")

        m_chip = re.search(r"Chip ID:\s*([^\n,]+)", dmesg)
        m_board = re.search(r"Board Id\s*:\s*(\S+)", dmesg)
        m_cfe = re.search(r"CFE version\s+([^\n]+)", dmesg)
        m_ecc = re.search(r"NAND ECC[^\n]+", dmesg)
        m_vermagic = re.search(r"vermagic:\s*([^\n]+)", modinfo)
        m_features = re.search(r"Features\s*:\s*([^\n]+)", cpuinfo)

        report = {
            "chip_id": m_chip.group(1).strip() if m_chip else "unknown",
            "board_id": m_board.group(1).strip() if m_board else "unknown",
            "cfe_version": m_cfe.group(1).strip() if m_cfe else "unknown",
            "nand_ecc_line": m_ecc.group(0).strip() if m_ecc else "unknown",
            "dt_compatible": dt_compat.strip() or "unknown",
            "dt_model": dt_model.strip() or "unknown",
            "cmdline": cmdline.strip() or "unknown",
            "vermagic": m_vermagic.group(1).strip() if m_vermagic else "unknown",
            "cpu_features": m_features.group(1).strip() if m_features else "unknown",
            "has_neon": ("neon" in (m_features.group(1).lower() if m_features else "")),
            "mtd_present": bool(mtd.strip()),
            "ubinfo_present": bool(ubinfo.strip()),
            "pci_devices": pci.strip() or "unknown",
            "wl_info_present": bool(wl_info.strip()),
            "gpio_present": bool(gpio.strip()),
            "libc_files": libc_ls.strip() or "unknown",
        }

    out = Path("ty300_backfill_report.json")
    out.write_text(json.dumps(report, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"[+] Backfill summary written to {out}")
    print(json.dumps(report, ensure_ascii=False, indent=2))


if __name__ == "__main__":
    main()
