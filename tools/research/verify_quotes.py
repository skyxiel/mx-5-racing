"""Compares every quote of a source marked "read" with the text of the page itself (research/modifications/README.md, rule 1).

    python3 tools/research/verify_quotes.py [--only C]

Uses tools/research/read_page.py (polite, cached). Prints each quote that is not on its page; exit code 1 if any.
"""
import argparse
import json
import re
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from urllib.parse import urlsplit

HERE = Path(__file__).resolve().parent
DATA = HERE.parents[1] / "research" / "modifications" / "data" / "sources"


def norm(s: str) -> str:
    s = s.replace("\\/", "/").replace('\\"', '"').replace("\\n", " ").replace("\\u0026", "&").lower()   # text inside a page's product data is JSON-escaped
    for a, b in (("−", "-"), ("–", "-"), ("—", "-"), ("’", "'"), ("‘", "'"), ("“", '"'), ("”", '"'), ("″", '"'), ("`", "'"), ("×", "x"), ("|", "")):
        s = s.replace(a, b)
    return re.sub(r"\s+", "", s)


def page(url: str) -> tuple[bool, str]:
    r = subprocess.run([sys.executable, "-I", str(HERE / "read_page.py"), url, "--max", "2000000"], capture_output=True, text=True)
    return r.returncode == 0, r.stdout


def site(items: list[dict]) -> list[str]:
    out = []
    for s in items:
        ok, text = page(s["url"])
        if not ok:
            out.append(f"NOT READABLE {s['id']} {s['url']}: {text.strip()[:120]}")
            continue
        t = norm(text)
        out += [f"NOT ON PAGE  {s['id']} {s['url']}: \"{q}\"" for q in s["quotes"] if norm(q) not in t]
    return out


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--only")
    a = ap.parse_args()
    src = [s for f in sorted(DATA.glob("*.json")) if not a.only or f.stem.upper().startswith(a.only.upper())
           for s in json.loads(f.read_text(encoding="utf-8"))["sources"] if s["access"] == "read"]
    by: dict[str, list[dict]] = {}
    for s in src:
        by.setdefault(urlsplit(s["url"]).netloc, []).append(s)
    with ThreadPoolExecutor(8) as ex:   # one worker per site; read_page waits between requests to the same site
        bad = [x for r in ex.map(site, by.values()) for x in r]
    print("\n".join(bad))
    print(f"{len(src)} read sources, {sum(len(s['quotes']) for s in src)} quotes, {len(bad)} problems")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
