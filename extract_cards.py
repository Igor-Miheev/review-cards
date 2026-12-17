# -*- coding: utf-8 -*-
import zipfile
import xml.etree.ElementTree as ET
import json
import io
import os

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(HERE, "source.docx")
OUT = os.path.join(HERE, "cards.json")
NS = "{http://schemas.openxmlformats.org/wordprocessingml/2006/main}"

z = zipfile.ZipFile(SRC)
xml = z.read("word/document.xml")
root = ET.fromstring(xml)
cards = []

def cell_text(tc):
    parts = []
    for p in tc.findall(NS + "p"):
        txt = "".join((t.text or "") for t in p.iter(NS + "t"))
        txt = txt.replace("\u00a0", " ").strip()
        if txt:
            parts.append(txt)
    return "\n".join(parts).strip()

for tbl in root.iter(NS + "tbl"):
    for tr in tbl.findall(NS + "tr"):
        cells = [cell_text(tc) for tc in tr.findall(NS + "tc")]
        if len(cells) < 5:
            continue
        if cells[0].strip() in ("\u2116", "No", "No.", "#"):
            continue
        if not cells[1] or not cells[2]:
            continue
        n = len(cards) + 1
        cards.append({
            "id": n,
            "en": cells[1],
            "ru": cells[2],
            "defEn": cells[3],
            "defRu": cells[4],
        })

with io.open(OUT, "w", encoding="utf-8") as f:
    f.write(json.dumps(cards, ensure_ascii=False, indent=2))

with io.open(os.path.join(HERE, "extract.log"), "w", encoding="utf-8") as f:
    f.write("cards=%d\n" % len(cards))