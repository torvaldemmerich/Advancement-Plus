"""Shared helpers: client archive load order and mpqcli wrappers.

Load order mirrors apps/coa-dbc/client_dbc.py (archive_rank) in the server repo:
base < locale < numbered patches < locale patches < lettered patches (sorted by suffix).
Later archives override earlier ones.
"""
import re
import subprocess
from pathlib import Path

BASE_ARCHIVES = ["common", "common-2", "expansion", "lichking"]
LOCALE_ARCHIVES = ["locale", "speech", "expansion-locale", "expansion-speech",
                   "lichking-locale", "lichking-speech", "base", "backup"]
LOCALE_DIRECTORY = re.compile(r"[a-z]{2}[A-Z]{2}")


def archive_rank(relative):
    parts = relative.replace("\\", "/").split("/")
    locale = len(parts) > 1
    stem = parts[-1].rsplit(".", 1)[0].lower()
    if not stem.startswith("patch"):
        known = LOCALE_ARCHIVES if locale else BASE_ARCHIVES
        prefix = re.sub(r"-[a-z]{2}[a-z]{2}\Z", "", stem) if locale else stem
        return (1 if locale else 0, known.index(prefix) if prefix in known else len(known), stem)
    suffix = stem[len("patch"):].lstrip("-")
    if locale:
        number = suffix.rsplit("-", 1)[1] if "-" in suffix else "1"
        return (3, int(number) if number.isdigit() else 0, stem)
    if not suffix or suffix.isdigit():
        return (2, int(suffix or 0), stem)
    return (4, 0, suffix)


def client_archives(data_dir):
    """Return [(relative_name, Path)] oldest -> newest."""
    data_dir = Path(data_dir)
    found = {}
    for p in data_dir.iterdir():
        if p.is_file() and p.suffix.lower() == ".mpq":
            found[p.name] = p
        elif p.is_dir() and LOCALE_DIRECTORY.fullmatch(p.name):
            for q in p.iterdir():
                if q.is_file() and q.suffix.lower() == ".mpq":
                    found[f"{p.name}/{q.name}"] = q
    return sorted(found.items(), key=lambda kv: archive_rank(kv[0]))


class MpqCli:
    def __init__(self, exe):
        self.exe = str(exe)

    def _run(self, args, stdin=None):
        return subprocess.run([self.exe, *map(str, args)], input=stdin, capture_output=True)

    def list(self, archive):
        r = self._run(["list", archive])
        if r.returncode:
            raise RuntimeError(f"list failed for {archive}: {r.stderr.decode('utf-8', 'replace')}")
        names = [l.strip() for l in r.stdout.decode("utf-8", "replace").splitlines()]
        return [n for n in names if n and not n.startswith("(")]

    def extract_many(self, archive, members, out_dir):
        """Extract members (keeping folders) into out_dir. Returns set of members that now exist."""
        out_dir = Path(out_dir)
        out_dir.mkdir(parents=True, exist_ok=True)
        payload = ("\n".join(members) + "\n").encode("utf-8")
        self._run(["extract", "-o", out_dir, archive, "-"], stdin=payload)
        ok = set()
        for m in members:
            target = out_dir / m.replace("\\", "/")
            if target.is_file() and target.stat().st_size > 0:
                ok.add(m)
        return ok


def norm(name):
    return name.replace("/", "\\").lower()
