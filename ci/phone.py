"""Prints the id and name of the small or the large iPhone of this machine."""
import json, sys
d = json.load(open("devices.json"))["devices"]
phones = [x for k, v in d.items() if "iOS" in k for x in v if x["name"].startswith("iPhone")]
want = {"small": ["iPhone SE (3rd generation)", "iPhone 16e", "iPhone 17e", "iPhone 13 mini"],
        "large": ["iPhone 17 Pro Max", "iPhone 16 Pro Max", "iPhone Air"]}[sys.argv[1]]
phone = next((x for w in want for x in phones if x["name"] == w), phones[0])
print(phone["udid"], phone["name"].replace(" ", "_"))
