"""Render the link preview image (img/og.jpg, 1200 x 630) and the home-screen icon (img/apple-touch-icon.png, 180 x 180)
from tools/og.html and tools/apple-touch-icon.html with headless Chrome. The preview's numbers come from race.json.
Needs Google Chrome and Pillow. Run from the site folder: python3 tools/render_images.py"""
import json
import subprocess
import tempfile
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
TOOLS = ROOT / "tools"
CHROME = "/usr/bin/google-chrome-stable"


def shoot(page, size, out):
    with tempfile.TemporaryDirectory() as prof:
        subprocess.run([CHROME, "--headless=new", "--hide-scrollbars", "--disable-gpu", f"--user-data-dir={prof}",
                        "--virtual-time-budget=3000", "--force-device-scale-factor=1", f"--window-size={size[0]},{size[1]}",
                        f"--screenshot={out}", page.as_uri()], check=True, capture_output=True)
    im = Image.open(out)
    assert im.size == size, (out, im.size)
    return im


race = json.loads((ROOT / "race.json").read_text(encoding="utf-8"))
card = race["cards"]["hi52"]
act = {"title": card["title"], "built": card["acts"]["built"]["beats"], "unseen": card["acts"]["unseen"]["beats"]}
src = (TOOLS / "og.html").read_text(encoding="utf-8")
assert src.count("/*OG*/null") == 1
filled = TOOLS / "og.filled.html"                       # beside the template, so ../fonts resolves
filled.write_text(src.replace("/*OG*/null", json.dumps(act)), encoding="utf-8")
try:
    with tempfile.TemporaryDirectory() as tmp:
        png = Path(tmp) / "og.png"
        shoot(filled, (1200, 630), png).convert("RGB").save(ROOT / "img" / "og.jpg", quality=90, optimize=True, progressive=True)
        shoot(TOOLS / "apple-touch-icon.html", (180, 180), ROOT / "img" / "apple-touch-icon.png")
finally:
    filled.unlink()
for f in ("og.jpg", "apple-touch-icon.png"):
    p = ROOT / "img" / f
    print(f"img/{f}: {Image.open(p).size}, {p.stat().st_size:,} bytes")
