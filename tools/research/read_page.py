"""Prints the readable text of one public web page (parts research). Usage:

    python3 -I tools/research/read_page.py URL [--grep REGEX] [--max 12000]

Goes through the session's normal network settings, obeys robots.txt, waits between requests to one site, and stops at
a refusal (403, 429): a site that does not want automated readers is left alone. The page is only parsed as text.
"""
import argparse
import fcntl
import hashlib
import html
import re
import subprocess
import sys
import tempfile
import time
import urllib.robotparser
from html.parser import HTMLParser
from pathlib import Path
from urllib.parse import urlsplit

AGENT = "parts-research-reader/1.0"
CACHE = Path(tempfile.gettempdir()) / "mx5_page_cache"
WAIT_S = 2.0


def get(url: str) -> tuple[int, str, str]:
    """Status, final URL and body, one request at a time per site with a pause in between."""
    host = urlsplit(url).netloc
    with (CACHE / (host + ".lock")).open("a+") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        r = subprocess.run(["curl", "-sSL", "--max-time", "40", "--max-redirs", "5", "--proto", "=https", "-A", AGENT, "-w", "\n%{http_code} %{url_effective}", "--", url],
                           capture_output=True, timeout=60)
        time.sleep(WAIT_S)
    out = r.stdout.decode("utf-8", "replace")
    body, _, tail = out.rpartition("\n")
    code, _, final = tail.partition(" ")
    if r.returncode != 0:
        return 0, url, r.stderr.decode("utf-8", "replace").strip()
    return int(code or 0), final, body


class Text(HTMLParser):
    SKIP = {"script", "style", "noscript", "svg", "nav", "footer", "template"}
    BLOCK = {"p", "br", "li", "tr", "div", "h1", "h2", "h3", "h4", "h5", "table", "ul", "ol", "section", "option", "dt", "dd"}

    def __init__(self) -> None:
        super().__init__(convert_charrefs=True)
        self.out: list[str] = []
        self.skip = 0

    def handle_starttag(self, tag, attrs):
        if tag in self.SKIP:
            self.skip += 1
        elif tag in self.BLOCK:
            self.out.append("\n")
        elif tag in ("td", "th"):
            self.out.append(" | ")
        elif tag == "meta":
            a = dict(attrs)
            if a.get("name") == "description" or a.get("property") in ("og:price:amount", "og:price:currency", "article:published_time", "product:price:amount"):
                self.out.append(f"\n[meta {a.get('name') or a.get('property')}] {a.get('content')}\n")

    def handle_endtag(self, tag):
        if tag in self.SKIP and self.skip:
            self.skip -= 1

    def handle_data(self, data):
        if not self.skip:
            self.out.append(data)


def to_text(body: str) -> str:
    p = Text()
    p.feed(body)
    text = "".join(p.out)
    for m in re.finditer(r'<script[^>]*application/ld\+json[^>]*>(.*?)</script>', body, re.S | re.I):
        text += "\n[structured data] " + html.unescape(re.sub(r"<[^>]+>", " ", m.group(1)))[:4000]
    lines = (re.sub(r"[ \t\u00a0]+", " ", x).strip() for x in text.splitlines())
    return "\n".join(x for x in lines if x)


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("url")
    ap.add_argument("--grep", help="only lines that match, with one line around them")
    ap.add_argument("--max", type=int, default=12000)
    a = ap.parse_args()
    if urlsplit(a.url).scheme != "https":
        print("only https pages")
        return 2
    CACHE.mkdir(exist_ok=True)
    parts = urlsplit(a.url)
    robots = CACHE / (parts.netloc + ".robots")
    if not robots.exists():
        code, _, body = get(f"https://{parts.netloc}/robots.txt")
        if code == 0:
            print(f"NOT REACHABLE: {body}")
            return 1
        robots.write_text(body if code == 200 else ("User-agent: *\nDisallow: /" if code in (401, 403, 429) else ""), encoding="utf-8")
    rp = urllib.robotparser.RobotFileParser()
    rp.parse(robots.read_text(encoding="utf-8").splitlines())
    if not rp.can_fetch(AGENT, a.url):
        print("REFUSED BY THE SITE (robots.txt or 403): leave this site alone, use another source")
        return 1
    f = CACHE / (hashlib.sha256(a.url.encode()).hexdigest()[:24] + ".txt")
    if not f.exists():
        code, final, body = get(a.url)
        if code != 200:
            print(f"NOT READ: HTTP {code} {final} {body[:300] if code == 0 else ''}")
            return 1
        f.write_text(f"URL {final}\n" + to_text(body), encoding="utf-8")
    lines = f.read_text(encoding="utf-8").splitlines()
    if a.grep:
        rx = re.compile(a.grep, re.I)
        keep = sorted({j for i, x in enumerate(lines) if i == 0 or rx.search(x) for j in (i - 1, i, i + 1) if 0 <= j < len(lines)})
        lines = [lines[j] for j in keep]
    text = "\n".join(lines)
    print(text[: a.max] + (f"\n[... {len(text) - a.max} more characters: use --grep or --max]" if len(text) > a.max else ""))
    return 0


if __name__ == "__main__":
    sys.exit(main())
