r"""Build the release zip players download: dist/AdvancementPlus-<version>.zip.

Usage: python -I tools/build_release.py
The zip holds one folder, AdvancementPlus/, so players extract it straight into Interface\AddOns.
The version comes from AdvancementPlus/AdvancementPlus.toc.
"""
import re
import sys
import zipfile
from pathlib import Path

root = Path(__file__).resolve().parent.parent
addon = root / "AdvancementPlus"
toc = (addon / "AdvancementPlus.toc").read_text(encoding="utf-8")
version = re.search(r"^## Version:\s*(\S+)", toc, re.M).group(1)
core = (addon / "Core.lua").read_text(encoding="utf-8")
if f'ns.version = "{version}"' not in core:
    sys.exit(f"Core.lua's ns.version does not match the .toc version {version}")

dist = root / "dist"
dist.mkdir(exist_ok=True)
out = dist / f"AdvancementPlus-{version}.zip"
files = sorted(p for p in addon.rglob("*") if p.is_file())
with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
    for path in files:
        z.write(path, "AdvancementPlus/" + path.relative_to(addon).as_posix())
print(f"{out} ({len(files)} files, {out.stat().st_size // 1024} KB)")
