"""Joins the parts: one table of results and contact sheets (small/large, light/dark side by side)."""
import glob, json, os, re, shutil
from PIL import Image, ImageDraw, ImageFont
os.makedirs("results", exist_ok=True)
lines, bad, tried, shots = [], [], [], {}
for part in sorted(glob.glob("parts/*")):
    for f in sorted(glob.glob(part + "/*.json")):
        try: s = json.load(open(f))
        except Exception: bad.append(f"{os.path.basename(f)}: no summary"); continue
        lines.append(f"{os.path.basename(f)[:-5]}: {s.get('result')} {s.get('passedTests')}/{s.get('totalTestCount')}")
        for x in s.get("testFailures", []): bad.append(f"{os.path.basename(f)[:-5]} {x.get('testName')}: {' '.join(str(x.get('failureText')).split())[:400]}")
    for f in glob.glob(part + "/*.txt"):
        shutil.copy(f, "results/")
        # A test that failed and then passed on the second try is still named.
        for t in sorted(set(re.findall(r"Test Case '-\[\S+ (\S+?)\]' failed", open(f, errors="replace").read()))): tried.append(f"{os.path.basename(f)[:-4]} {t}")
    for f in glob.glob(part + "/shots/*/*.jpg"):
        look = f.split("/")[-2]; os.makedirs(f"results/shots/{look}", exist_ok=True)
        shutil.copy(f, f"results/shots/{look}/"); shots.setdefault(os.path.basename(f)[:-4], {})[look] = f
open("results/summary.txt", "w").write("\n".join(lines) + "\n\nFAILURES\n" + "\n".join(bad or ["none"]) + "\n\nFAILED AT LEAST ONCE\n" + "\n".join(tried or ["none"]) + "\n")
# What Apple's accessibility check found, once each.
found = {}
for f in glob.glob("results/access-*.txt"):
    for line in open(f, errors="replace"):
        if "A11Y |" in line:
            line = line[line.index("A11Y |"):].strip(); key = " | ".join(line.split(" | ")[1:5]); found.setdefault(key, (os.path.basename(f)[:-4], line))
open("results/accessibility.txt", "w").write("\n".join(sorted(f"{a}: {b}" for a, b in found.values())) + "\n")
cols, names = ["small-light", "small-dark", "large-light", "large-dark"], sorted(n for n in shots if not re.match(r"S\d-", n))
try: font = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", 20)
except Exception: font = ImageFont.load_default()
for page in range(0, len(names), 6):
    rows = names[page:page + 6]; sheet = Image.new("RGB", (1660, 40 + 700 * len(rows)), "white"); d = ImageDraw.Draw(sheet)
    for r, n in enumerate(rows):
        y = 40 + r * 700; d.text((20, y), n, fill=(30, 27, 58), font=font)
        for c, look in enumerate(cols):
            if r == 0: d.text((20 + c * 410, 8), look, fill=(74, 62, 151), font=font)
            if look in shots[n]:
                im = Image.open(shots[n][look]); im.thumbnail((400, 660)); sheet.paste(im, (20 + c * 410, y + 28))
    sheet.save(f"results/sheet-{page // 6 + 1:02d}.jpg", quality=78)
print(open("results/summary.txt").read())
