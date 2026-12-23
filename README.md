# Al-Irtiqa for iPhone

The SwiftUI app of alerteqaa.org (iOS 17 and later). This copy exists to be built and tested on GitHub's macOS runners.

- All sample data in the tests is made up. The app talks to the live platform only with a member's own account.
- `project.yml` is the XcodeGen project. `Garden/garden` is the packed 3D garden scene.
- `.github/workflows/ios.yml` compiles every target once, then runs the tests in parallel on a small and a large iPhone, in light and dark, and puts the pictures and logs on the `results` branch.
- `Fonts`: IBM Plex Sans Arabic and Cairo, both under the SIL Open Font License.

© All rights reserved. The name, the logo and the texts belong to their owner.
