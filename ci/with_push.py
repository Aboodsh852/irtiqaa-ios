"""project-push.yml = project.yml plus the public push library, used only by the device build."""
s = open("project.yml").read()
s = s.replace("targets:\n", "packages:\n  Firebase:\n    url: https://github.com/firebase/firebase-ios-sdk\n    from: 11.6.0\ntargets:\n", 1)
s = s.replace("    dependencies:\n      - target: ErteqaaWidget\n", "    dependencies:\n      - package: Firebase\n        product: FirebaseMessaging\n      - target: ErteqaaWidget\n", 1)
assert "FirebaseMessaging" in s
open("project-push.yml", "w").write(s)
