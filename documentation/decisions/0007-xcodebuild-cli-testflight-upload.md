# 0007: Native xcodebuild CLI for TestFlight uploads

Date: 2026-12-07 · Status: accepted

## Context

To test Fractalis directly on a real iPhone via TestFlight after Feature 1, we need a repeatable, scriptable way to archive and upload signed iOS Release builds from the terminal without storing credentials in the repository or adding heavy release dependencies.

## Decision

Use Xcode 27's built-in **`xcodebuild archive`** and **`xcodebuild -exportArchive`** with App Store Connect API key authentication (`-authenticationKeyPath`, `-authenticationKeyID`, `-authenticationKeyIssuerID`) and `-allowProvisioningUpdates`, driven by a small shell script (`scripts/upload-testflight.sh`) and `scripts/ExportOptions-iOS.plist`. Credentials remain strictly outside the repository (`~/.appstoreconnect/private_keys/` and shell environment variables).

## Consequences

- **Easier:** Zero third-party release tooling (no Ruby, Bundler, or Fastlane maintenance), automatic Cloud Signing and provisioning updates via Apple's API key, repeatable one-command TestFlight uploads, and easy extension to macOS TestFlight later.
- **Harder:** Requires the developer to keep their `.p8` key on their Mac and export `ASC_KEY_ID` and `ASC_ISSUER_ID` in their shell (or git-ignored `.env.local`) before running the upload script.
- **Rejected alternatives:** Fastlane (adds Ruby/Bundler toolchain and extra version pinning overhead for a single-developer app); manual Xcode Organizer clicks only (less repeatable for frequent beta drops).
