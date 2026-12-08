# TestFlight beta distribution (iOS)

Packages and uploads signed Release builds of Fractalis (`0.1.0`) to Apple TestFlight from the terminal using `xcodebuild` and an App Store Connect API key stored strictly outside the repository, so every feature can be tested directly on a real iPhone (iOS 27).

## 1. Requirements

- **Platform & target:** iOS 27 (`generic/platform=iOS`), bundle identifier `com.mentalogicus.fractalis`, automatic Cloud Signing.
- **App Icon:** Mathematically rendered `1024×1024` opaque RGB PNG (no alpha channel) using Fractalis's cosmic Nebula palette (`#06040D`, `#0B0915` → `#3D1E7A` → `#8B5CF6` → `#38BDF8` → `#F5E9FF`) wired into `App/Resources/Assets.xcassets/AppIcon.appiconset` for iOS (`1024×1024`) and macOS (`512×512@1x`, `512×512@2x`).
- **Export compliance:** `INFOPLIST_KEY_ITSAppUsesNonExemptEncryption = NO` (Fractalis is 100% offline with zero networking or custom encryption, eliminating manual export compliance prompts on TestFlight uploads).
- **Privacy manifest:** `App/Resources/PrivacyInfo.xcprivacy` declaring zero tracking (`NSPrivacyTracking = false`), zero collected data, and no restricted required-reason APIs.
- **CLI upload script (`scripts/upload-testflight.sh`):**
  1. Verifies required environment variables (`ASC_KEY_ID`, `ASC_ISSUER_ID`, and optional `ASC_KEY_PATH`, defaulting to `$HOME/.appstoreconnect/private_keys/AuthKey_${ASC_KEY_ID}.p8`) and checks that the `.p8` file exists outside the repository.
  2. Regenerates `Fractalis.xcodeproj` via `xcodegen generate`.
  3. Archives a signed Release iOS build (`xcodebuild archive -destination "generic/platform=iOS" -allowProvisioningUpdates`) using `-authenticationKeyPath`, `-authenticationKeyID`, and `-authenticationKeyIssuerID`.
  4. Uploads directly to internal TestFlight via `xcodebuild -exportArchive` with `scripts/ExportOptions-iOS.plist` (`method = app-store-connect`, `destination = upload`, `signingStyle = automatic`, `manageAppVersionAndBuildNumber = true`, `testFlightInternalTestingOnly = true` so builds stay strictly internal TestFlight only and cannot be submitted to the App Store).
  5. Supports `--archive-only` (verifies Release archive without uploading) and `--build-number <n>` (overrides `CURRENT_PROJECT_VERSION` when desired).

## 2. Security rules

- Never commit `.p8` private keys, Key IDs, Issuer IDs, signing certificates, or `.env.local` files to the repository.
- Keep `.env.local` and `build/` in `.gitignore` and keep `gitleaks` enabled on pre-commit and pre-push hooks.
