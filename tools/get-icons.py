#!/usr/bin/env python3
"""Fetches the icon of every website in icons/sites.txt into app/Icons/<site>.png (64 x 64, dots written as _). Run it before building:
the app itself has no internet. Skips what is there already; --again fetches everything. Each picture is redrawn by
ImageMagick or rsvg, so only plain pixels end up in the app, never the file a website sent."""
import concurrent.futures as cf, html, os, pathlib, re, subprocess, sys, tempfile, urllib.parse
os.environ.update(MAGICK_WIDTH_LIMIT="4KP", MAGICK_HEIGHT_LIMIT="4KP", MAGICK_MEMORY_LIMIT="256MiB", MAGICK_MAP_LIMIT="256MiB", MAGICK_TIME_LIMIT="20")
root = pathlib.Path(__file__).resolve().parent.parent
out = root / "app/Icons"; out.mkdir(parents=True, exist_ok=True)
AGENT = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/27.0 Safari/605.1.15"

def get(url, limit=3_000_000):
    r = subprocess.run(["curl", "-sSL", "--globoff", "--proto", "=https", "--proto-redir", "=https", "-m", "15", "--max-filesize", str(limit),
                        "-A", AGENT, "-w", "\n%{http_code} %{url_effective}", "--", url], capture_output=True)
    body, _, tail = r.stdout.rpartition(b"\n")
    code, _, final = tail.decode(errors="replace").partition(" ")
    return (body, final) if code == "200" and body else (None, final or url)

def candidates(page, base):
    found = []
    for tag in re.findall(r"<link\b[^>]*>", page, re.I):
        at = {k.lower(): html.unescape(v or w or x) for k, v, w, x in re.findall(r"([\w-]+)\s*=\s*(?:\"([^\"]*)\"|'([^']*)'|([^\s>]+))", tag)}
        rel, href = at.get("rel", "").lower().split(), at.get("href")
        if not href or "mask-icon" in rel or not ({"icon", "apple-touch-icon", "apple-touch-icon-precomposed"} & set(rel)): continue
        size = max([int(n) for n in re.findall(r"(\d+)x\d+", at.get("sizes", ""))] or [0])
        touch, svg = any("apple" in r for r in rel), ".svg" in href or "svg" in at.get("type", "")
        score = 300 if touch else 250 if svg else 200 if size >= 64 else 100 + size
        found.append((score, urllib.parse.urljoin(base, href)))
    return [u for _, u in sorted(found, reverse=True)]

def draw(data, target):
    with tempfile.TemporaryDirectory() as d:
        src, big = pathlib.Path(d, "in"), pathlib.Path(d, "big.png"); src.write_bytes(data)
        head = data[:600].lstrip().lower()
        if head.startswith((b"<svg", b"<?xml", b"<!--")) and b"<svg" in data[:5000]:
            if subprocess.run(["rsvg-convert", "-w", "256", "-h", "256", "-a", "-o", big, src], capture_output=True).returncode: return False
            src, kind = big, "png"
        elif data[:4] == b"\x89PNG": kind = "png"
        elif data[:4] == b"\0\0\1\0": kind = "ico"
        elif data[:3] == b"\xff\xd8\xff": kind = "jpg"
        elif data[:4] == b"RIFF": kind = "webp"
        elif data[:3] == b"GIF": kind = "gif"
        else: return False
        sizes = subprocess.run(["magick", "identify", "-format", "%w %s\n", f"{kind}:{src}"], capture_output=True, text=True).stdout.split("\n")
        best = max((tuple(map(int, s.split())) for s in sizes if s.strip()), default=None)
        if not best or best[0] < 16: return False
        r = subprocess.run(["magick", f"{kind}:{src}[{best[1]}]", "-strip", "-background", "none", "-resize", "64x64", "-gravity", "center",
                            "-extent", "64x64", f"PNG32:{target}"], capture_output=True)
        if r.returncode: return False
        # A dark symbol on nothing would vanish on the dark panel: give it a white tile.
        seen, light = map(float, subprocess.run(["magick", target, "-format", "%[fx:mean.a] ", "-write", "info:", "-background", "black", "-alpha", "remove",
            "-colorspace", "Gray", "-format", "%[fx:mean]", "info:"], capture_output=True, text=True).stdout.split())
        if seen < 0.9 and light / max(seen, 0.01) < 0.28:
            subprocess.run(["magick", "-size", "64x64", "xc:white", "(", target, "-resize", "50x50", ")", "-gravity", "center", "-composite", f"PNG32:{target}"], check=True)
        return best[0]

def one(line):
    site, _, exact = line.partition(" ")
    target = out / f"{site.replace('.', '_')}.png"
    if target.exists() and "--again" not in sys.argv: return site, "there"
    page, base = (None, f"https://{site}/") if exact else get(f"https://{site}/")
    urls = [exact.strip()] if exact else (candidates(page.decode(errors="replace"), base) if page else [])
    host = urllib.parse.urlsplit(base).hostname or site
    urls += [f"https://{site}/apple-touch-icon.png", f"https://{host}/favicon.ico", f"https://{site}/favicon.ico", f"https://icons.duckduckgo.com/ip3/{site}.ico"]
    for u in dict.fromkeys(urls):
        if u.startswith("data:"): continue
        data, _ = get(u)
        if data and (size := draw(data, target)): return site, f"{size}px {u[:90]}"
    return site, "NONE"

lines = [l.strip() for l in (root / "icons/sites.txt").read_text().splitlines() if l.strip() and not l.startswith("#")]
with cf.ThreadPoolExecutor(12) as pool:
    for site, how in pool.map(one, lines):
        if how != "there": print(f"{site:28} {how}")
