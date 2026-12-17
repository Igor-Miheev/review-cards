# -*- coding: utf-8 -*-
import os
import sys
import zipfile

apk, dex = sys.argv[1], sys.argv[2]
z = zipfile.ZipFile(apk, "a", zipfile.ZIP_DEFLATED)
z.write(dex, "classes.dex")
z.close()
print("added classes.dex: %d bytes" % os.path.getsize(dex))