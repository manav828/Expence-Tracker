"""Check upload signature and 64-bit ELF segment alignment after a release build."""
from pathlib import Path
import struct
import subprocess
import sys
from zipfile import ZipFile

bundle = Path(sys.argv[1] if len(sys.argv) > 1 else
              "build/app/outputs/bundle/release/app-release.aab")
subprocess.run(["jarsigner", "-verify", str(bundle)], check=True)
with ZipFile(bundle) as archive:
    if not any(p.startswith("META-INF/") and p.endswith(".SF")
               for p in archive.namelist()):
        raise SystemExit("Missing JAR signature")
    checked = 0
    for name in archive.namelist():
        if not name.endswith(".so") or not any(
                f"/lib/{abi}/" in name for abi in ("arm64-v8a", "x86_64")):
            continue
        data = archive.read(name)
        if data[:6] != b"\x7fELF\x02\x01":
            raise SystemExit(f"Unknown ELF encoding in {name}")
        offset = struct.unpack_from("<Q", data, 32)[0]
        size, count = struct.unpack_from("<HH", data, 54)
        for i in range(count):
            pos = offset + i * size
            if struct.unpack_from("<I", data, pos)[0] == 1:
                if struct.unpack_from("<Q", data, pos + 48)[0] < 16384:
                    raise SystemExit(f"Unaligned segment in {name}")
        checked += 1
    if not checked:
        raise SystemExit("No 64-bit libraries found")
    print(f"16 KB segment alignment checked in {checked} libraries")

