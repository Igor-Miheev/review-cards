# -*- coding: utf-8 -*-
import io
import os
import re
import zipfile

HERE = os.path.dirname(os.path.abspath(__file__))
APK = os.path.join(HERE, "ReviewCards v.2.1.apk")
out = []
z = zipfile.ZipFile(APK)
names = z.namelist()
out.append("apk_bytes=%d" % os.path.getsize(APK))
out.append("entries=%d" % len(names))
for n in ["AndroidManifest.xml", "classes.dex", "resources.arsc", "assets/index.html", "assets/cards.json", "res/drawable/ic_launcher.xml"]:
    out.append("%s: %s" % (n, "OK" if n in names else "MISSING"))

html = z.read("assets/index.html").decode("utf-8")
m = re.search(r"const BUNDLED_CARDS = (\[.*?\]);", html, re.S)
cards_count = 0
if m:
    cards_count = m.group(1).count('"defRu":')
out.append("embedded_cards=%d" % cards_count)
out.append("has_flip=%s" % ("flipCard" in html))
out.append("has_mode_ru=%s" % ("ru-en" in html))
out.append("has_import_bridge=%s" % ("Android.importDocx" in html))
out.append("source_phrase_present=%s" % ("Organic light-emitting diodes (OLEDs)" in html))
out.append("assets_html_bytes=%d" % len(html.encode("utf-8")))

dex = z.read("classes.dex")
out.append("dex_bytes=%d" % len(dex))
out.append("dex_has_MainActivity=%s" % (b"Lcom/mikheev/reviewcards/MainActivity;" in dex))

with io.open(os.path.join(HERE, "inspect.log"), "w", encoding="utf-8") as f:
    f.write("\n".join(out) + "\n")