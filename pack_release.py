# -*- coding: utf-8 -*-
import io
import os
import zipfile

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "ReviewCards-v2.1-source.zip")
items = []

def add_tree(rel):
    base = os.path.join(HERE, rel)
    for root, dirs, files in os.walk(base):
        for fn in files:
            full = os.path.join(root, fn)
            arc = os.path.relpath(full, HERE)
            items.append((full, arc))

for rel in ["app", "README.md", "RELEASE_NOTES.md", ".gitignore", "cards.json", "source.docx", "build.cmd", "install_tools.ps1", "extract_cards.py", "render_index.py", "add_dex.py", "inspect_apk.py"]:
    path = os.path.join(HERE, rel)
    if os.path.isdir(path):
        add_tree(rel)
    elif os.path.isfile(path):
        items.append((path, rel))

if os.path.exists(OUT):
    os.remove(OUT)
z = zipfile.ZipFile(OUT, "w", zipfile.ZIP_DEFLATED)
for full, arc in items:
    z.write(full, arc.replace("\\", "/"))
z.close()
with io.open(os.path.join(HERE, "pack.log"), "w", encoding="utf-8") as f:
    f.write("zip=%s files=%d bytes=%d\n" % (OUT, len(items), os.path.getsize(OUT)))