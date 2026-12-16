"""Build index.html from src/index.html: the race's numbers (race.json, from NADNAPS's own saved reports) go into the page,
so it works offline and opened as a file. Run from the site folder: python3 tools/build.py"""
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
race = json.loads((ROOT / "race.json").read_text(encoding="utf-8"))
keep = ("years", "end", "beats", "n", "cagr", "random")
small = {"cards": {k: {"title": c["title"],
                       "acts": {a: {f: v[f] for f in keep} for a, v in c["acts"].items() if v}}
                   for k, c in race["cards"].items()}}
src = (ROOT / "src" / "index.html").read_text(encoding="utf-8")
assert src.count("/*RACE*/null") == 1
out = src.replace("/*RACE*/null", json.dumps(small, separators=(",", ":")))
hi52 = race["cards"]["hi52"]                          # the hero's two bars and the link preview's text
for token, value in {"{{HI52_TITLE}}": hi52["title"],
                     "{{BUILT_BEAT}}": f"{hi52['acts']['built']['beats'] * 100:.1f}%",
                     "{{UNSEEN_BEAT}}": f"{hi52['acts']['unseen']['beats'] * 100:.1f}%"}.items():
    assert token in out, token
    out = out.replace(token, value)
assert "{{" not in out
(ROOT / "index.html").write_text(out, encoding="utf-8")
print(f"index.html: {len(out):,} bytes")
