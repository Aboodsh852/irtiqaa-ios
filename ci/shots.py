"""The pictures a test run attached, as small JPEGs under out/shots/<size>-<look>."""
import json, os, re, subprocess, sys
tag, folder = sys.argv[1:]
os.makedirs(f"out/shots/{folder}", exist_ok=True)
for test in json.load(open(f"raw/{tag}/manifest.json")):
    for a in test.get("attachments", []):
        f = f"raw/{tag}/{a['exportedFileName']}"
        if not f.endswith(".png"): continue
        name = re.sub(r"_\d+_[0-9A-Fa-f-]{36}\.png$", "", a.get("suggestedHumanReadableName", os.path.basename(f)))
        # Store pictures keep their full size: Apple refuses any other.
        full = [] if tag.startswith("store") else ["-Z", "1000"]
        subprocess.run(["sips", *full, "-s", "format", "jpeg", "-s", "formatOptions", "75", f, "--out", f"out/shots/{folder}/{name}.jpg"], capture_output=True)
