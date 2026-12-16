# Site tools

Run from the site folder.

- `python3 tools/build.py`: writes index.html from src/index.html with the race numbers from race.json (NADNAPS's own
  saved reports). Edit src/index.html, never index.html.
- `python3 tools/render_images.py`: renders img/og.jpg (the 1200 x 630 link preview, from tools/og.html; its numbers
  come from race.json) and img/apple-touch-icon.png (180 x 180, from tools/apple-touch-icon.html) with headless Chrome
  (/usr/bin/google-chrome-stable). Needs Pillow. Re-run it after changing either template or race.json.
- img/favicon.svg is drawn by hand: a simplified 32 px logo (two thicker lines), separate from the page's logo.
