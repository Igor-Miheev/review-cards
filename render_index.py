# -*- coding: utf-8 -*-
import io
import json
import os
import shutil

HERE = os.path.dirname(os.path.abspath(__file__))
ASSETS = os.path.join(HERE, "app", "src", "main", "assets")
TEMPLATE = os.path.join(ASSETS, "index.template.html")
OUT = os.path.join(ASSETS, "index.html")
CARDS = os.path.join(HERE, "cards.json")

with io.open(TEMPLATE, "r", encoding="utf-8") as f:
    html = f.read()
with io.open(CARDS, "r", encoding="utf-8") as f:
    cards = json.load(f)

needle = "/*__CARDS__*/ []"
replacement = json.dumps(cards, ensure_ascii=False, separators=(",", ":"))
if needle not in html:
    raise RuntimeError("Placeholder not found in template")
html = html.replace(needle, replacement)

with io.open(OUT, "w", encoding="utf-8") as f:
    f.write(html)

shutil.copyfile(CARDS, os.path.join(ASSETS, "cards.json"))
with io.open(os.path.join(HERE, "render.log"), "w", encoding="utf-8") as f:
    f.write("cards=%d html_bytes=%d\n" % (len(cards), len(html)))