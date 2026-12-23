import json,sys
out=None
for f in sys.argv[2:]:
    d=json.load(open(f))
    if out is None: out=d
    else: out["clips"].update(d["clips"])
json.dump(out,open(sys.argv[1],"w"))
