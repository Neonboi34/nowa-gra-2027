import json
import sys

d = json.load(open(sys.argv[1], encoding="utf-8"))
for e in d:
    if "/" not in e["label"]:
        print("%-12s %5d" % (e["label"], len(e["tris"])))
