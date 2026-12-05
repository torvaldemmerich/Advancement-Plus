"""Extract the client UI code and talent DBCs, newest copy of each file.

Usage:
  python -I tools/extract_client.py --data C:/Games/CoaCore/Data \
      --mpqcli D:/Downloads/mpqcli-windows-x86_64.exe --out extracted

Writes:
  extracted/index.tsv           every file in every archive: archive<TAB>member (archive load order)
  extracted/files/<member path> newest extractable copy of each selected file
  extracted/manifest.tsv        member<TAB>winning archive<TAB>overridden-or-failed archives
Never writes to the client directory.
"""
import argparse
import re
import sys
import tempfile
import shutil
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from mpqindex import MpqCli, client_archives, norm  # noqa: E402

# Text UI code anywhere under Interface\ (covers FrameXML, GlueXML, Blizzard_* addons and any
# Ascension-specific folders), plus the talent-related DBCs.
UI_CODE = re.compile(r"^interface\\.*\.(lua|xml|toc)$")
DBCS = {f"dbfilesclient\\{n.lower()}.dbc" for n in (
    "Spell", "SpellIcon", "ChrSpecs", "ChrClasses", "Talent", "TalentTab", "SkillLineAbility",
    "SpellDuration", "SpellRange", "SpellCastTimes", "SpellRadius")}
DBC_PREFIX = re.compile(r"^dbfilesclient\\characteradvancement.*\.dbc$")


def wanted(key):
    return bool(UI_CODE.match(key) or key in DBCS or DBC_PREFIX.match(key))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--data", required=True)
    ap.add_argument("--mpqcli", required=True)
    ap.add_argument("--out", required=True)
    a = ap.parse_args()
    mpq = MpqCli(a.mpqcli)
    out = Path(a.out)
    files_dir = out / "files"
    out.mkdir(parents=True, exist_ok=True)

    archives = client_archives(a.data)
    carriers = {}  # key -> [(rel, path, member)] oldest -> newest
    with open(out / "index.tsv", "w", encoding="utf-8") as idx:
        for rel, path in archives:
            members = mpq.list(path)
            for m in members:
                idx.write(f"{rel}\t{m}\n")
                k = norm(m)
                if wanted(k):
                    carriers.setdefault(k, []).append((rel, path, m))
            print(f"{rel}: {len(members)} listed", file=sys.stderr)

    # Group by newest carrier, extract in batches, fall back on failure.
    pending = {k: list(v) for k, v in carriers.items()}
    results = {}
    failures = {k: [] for k in carriers}
    while pending:
        by_archive = {}
        for k, chain in pending.items():
            rel, path, m = chain[-1]
            by_archive.setdefault((rel, path), []).append((k, m))
        nxt = {}
        for (rel, path), items in by_archive.items():
            with tempfile.TemporaryDirectory() as tmp:
                ok = mpq.extract_many(path, [m for _, m in items], tmp)
                for k, m in items:
                    if m in ok:
                        dest = files_dir / m.replace("\\", "/")
                        dest.parent.mkdir(parents=True, exist_ok=True)
                        shutil.move(str(Path(tmp) / m.replace("\\", "/")), dest)
                        results[k] = (m, rel)
                    else:
                        failures[k].append(rel)
                        rest = pending[k][:-1]
                        if rest:
                            nxt[k] = rest
                        else:
                            print(f"FAILED everywhere: {m}", file=sys.stderr)
        pending = nxt

    with open(out / "manifest.tsv", "w", encoding="utf-8") as mf:
        mf.write("member\twinner\toverridden\tfailed\n")
        for k in sorted(carriers):
            chain = [c[0] for c in carriers[k]]
            m, win = results.get(k, (carriers[k][-1][2], "NONE"))
            over = [r for r in chain if r != win and r not in failures[k]]
            mf.write(f"{m}\t{win}\t{','.join(over)}\t{','.join(failures[k])}\n")
    print(f"extracted {len(results)}/{len(carriers)} files", file=sys.stderr)


if __name__ == "__main__":
    main()
