"""Last look at the signed app before it is sent: signature, permissions and version of the app and its widget."""
import plistlib, subprocess, sys

GROUP = "group.org.alerteqaa.student"


def entitlements(path):
    raw = subprocess.run(["codesign", "-d", "--entitlements", "-", "--xml", path], capture_output=True, check=True).stdout
    return plistlib.loads(raw)


def problems(app_rights, widget_rights, app_info, widget_info):
    found = []
    if app_rights.get("aps-environment") != "production":
        found.append("push is not set to production")
    for name, rights in (("app", app_rights), ("widget", widget_rights)):
        if GROUP not in rights.get("com.apple.security.application-groups", []):
            found.append(f"{name}: the shared group is missing")
        if rights.get("get-task-allow"):
            found.append(f"{name}: signed for development, not for the store")
    if app_info["CFBundleIdentifier"] != "org.alerteqaa.student":
        found.append("wrong bundle ID")
    if not app_info["CFBundleVersion"].isdigit():
        found.append("the build number is not a whole number")
    for key in ("CFBundleVersion", "CFBundleShortVersionString"):
        if app_info[key] != widget_info[key]:
            found.append(f"{key} differs between the app and the widget")
    return found


if __name__ == "__main__":
    app = sys.argv[1]
    widget = app + "/PlugIns/ErteqaaWidget.appex"
    subprocess.run(["codesign", "--verify", "--deep", "--strict", app], check=True)
    infos = [plistlib.load(open(p + "/Info.plist", "rb")) for p in (app, widget)]
    bad = problems(entitlements(app), entitlements(widget), *infos)
    for line in bad:
        print("::error::" + line)
    print("version", infos[0]["CFBundleShortVersionString"], "build", infos[0]["CFBundleVersion"])
    sys.exit(1 if bad else 0)
