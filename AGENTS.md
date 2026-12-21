# LycheeCpp

- Work in this repository independently of other Lychee projects.
- Keep application features and project helpers in Swift where practical. Use SwiftUI and AppKit for the macOS interface.
- Keep each verified LycheeCpp release in its own version directory under macOS Applications. Use `./install-release.sh` to archive the bundle at `/Applications/LycheeCpp/<version>/LycheeCpp.app`. Keep earlier releases available. Update and verify the main application at `/Applications/LycheeCpp.app` and open the new build there. Preserve unsaved work in older instances.

## Publish every verified update

- For each delivered LycheeCpp update, increment the version and build number, test, build the universal app, and install it as above. Use `./package-dmg.sh` to make the versioned DMG from the verified app.
- Check the repository root, branch and remote before publishing. Commit only the intended source and assets. Push `main` to the public GitHub repository `hwc-cell/LycheeCpp` and verify that its HEAD equals the local commit.
- Publish a GitHub Release tagged `v<version>` at that exact commit with Chinese release notes and `dist/LycheeCpp-<version>-macOS-universal.dmg` attached. Keep binaries out of Git history. Keep earlier releases and tags intact.
- When retrying, check for an existing tag, draft or published release first. Resume a matching draft, and use a fresh version if a tag points to another commit. Check that the source and release can be accessed without signing in, and compare the anonymously downloaded DMG with the local artifact. Report the release link with the update.
