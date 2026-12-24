"""Which test parts to run: all of them, or the ones named in the commit message, as [parts: staff-small unit-large]."""
import json, re, sys
ALL = ["store-ipad", "access-small", "student-large", "manage-small", "unit-large", "manage-large", "staff-small", "student-small", "more-small", "staff-large", "more-large", "store-large"]
named = re.search(r"\[parts:([^\]]*)\]", sys.argv[1] if len(sys.argv) > 1 else "")
chosen = [p for p in ALL if not named or p in named.group(1).split()] or ["unit-large"]
print("parts=" + json.dumps([dict(zip(("shard", "size"), p.split("-"))) for p in chosen]))
