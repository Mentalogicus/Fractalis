#!/usr/bin/env bash
set -euo pipefail

# Archive and upload Fractalis (iOS) to TestFlight using built-in xcodebuild
# and an App Store Connect API key (.p8) stored strictly outside this repository.
#
# Required environment variables (can be placed in git-ignored .env.local):
#   ASC_KEY_ID     - App Store Connect API Key ID
#   ASC_ISSUER_ID  - App Store Connect API Issuer UUID
# Optional:
#   ASC_KEY_PATH       - Defaults to "$HOME/.appstoreconnect/private_keys/AuthKey_${ASC_KEY_ID}.p8"
#   SENTRY_DSN         - Sentry DSN injected at build time into Info.plist (never committed)
#   SENTRY_AUTH_TOKEN  - Sentry Auth Token for automatic dSYM symbolication upload
#   SENTRY_ORG         - Sentry organization slug (for dSYM upload)
#   SENTRY_PROJECT     - Sentry project slug (for dSYM upload)
#
# Usage:
#   ./scripts/upload-testflight.sh
#   ./scripts/upload-testflight.sh --build-number 2
#   ./scripts/upload-testflight.sh --archive-only

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "${ROOT_DIR}"

export PATH="${HOME}/.local/bin:${HOME}/.local/share/mise/shims:${PATH}"

if [ -f ".env.local" ]; then
  # shellcheck disable=SC1091
  source ".env.local"
fi

ARCHIVE_ONLY=false
BUILD_NUMBER=""

while [ $# -gt 0 ]; do
  case "$1" in
    --archive-only)
      ARCHIVE_ONLY=true
      shift
      ;;
    --build-number)
      BUILD_NUMBER="${2:-}"
      if [ -z "${BUILD_NUMBER}" ]; then
        echo "✗ --build-number requires a value" >&2
        exit 1
      fi
      shift 2
      ;;
    -h|--help)
      sed -n '3,16p' "$0"
      exit 0
      ;;
    *)
      echo "✗ Unknown option: $1" >&2
      exit 1
      ;;
  esac
done

ARCHIVE_PATH="${ROOT_DIR}/build/Fractalis-iOS.xcarchive"
EXPORT_PATH="${ROOT_DIR}/build/export-iOS"
EXPORT_OPTIONS="${ROOT_DIR}/scripts/ExportOptions-iOS.plist"

echo "▶ Regenerating Fractalis.xcodeproj with XcodeGen..."
xcodegen generate

rm -rf "${ARCHIVE_PATH}" "${EXPORT_PATH}"
mkdir -p "${ROOT_DIR}/build"

EXTRA_ARCHIVE_FLAGS=("FRACTALIS_SENTRY_ENV=testflight")
if [ -n "${BUILD_NUMBER}" ]; then
  EXTRA_ARCHIVE_FLAGS+=("CURRENT_PROJECT_VERSION=${BUILD_NUMBER}")
fi
if [ -n "${SENTRY_DSN:-}" ]; then
  EXTRA_ARCHIVE_FLAGS+=("FRACTALIS_SENTRY_DSN=${SENTRY_DSN}")
fi

if [ "${ARCHIVE_ONLY}" = true ] && { [ -z "${ASC_KEY_ID:-}" ] || [ -z "${ASC_ISSUER_ID:-}" ]; }; then
  echo "▶ Verifying Release iOS archive (unsigned dry-run, no ASC credentials set)..."
  xcodebuild archive \
    -project Fractalis.xcodeproj \
    -scheme Fractalis \
    -configuration Release \
    -destination "generic/platform=iOS" \
    -archivePath "${ARCHIVE_PATH}" \
    CODE_SIGNING_ALLOWED=NO \
    ${EXTRA_ARCHIVE_FLAGS[@]+"${EXTRA_ARCHIVE_FLAGS[@]}"}
  echo "✓ Release iOS archive succeeded: ${ARCHIVE_PATH}"
  exit 0
fi

if [ -z "${ASC_KEY_ID:-}" ] || [ -z "${ASC_ISSUER_ID:-}" ]; then
  echo "✗ Missing ASC_KEY_ID or ASC_ISSUER_ID." >&2
  echo "  Export them in your shell or add them to git-ignored .env.local:" >&2
  echo "    export ASC_KEY_ID=<your-key-id>" >&2
  echo "    export ASC_ISSUER_ID=<your-issuer-uuid>" >&2
  exit 1
fi

ASC_KEY_PATH="${ASC_KEY_PATH:-${HOME}/.appstoreconnect/private_keys/AuthKey_${ASC_KEY_ID}.p8}"
if [ ! -f "${ASC_KEY_PATH}" ]; then
  echo "✗ App Store Connect API key not found at: ${ASC_KEY_PATH}" >&2
  exit 1
fi

# Prevent accidentally referencing a key inside the git repository
case "$(cd "$(dirname "${ASC_KEY_PATH}")" && pwd)" in
  "${ROOT_DIR}"*)
    echo "✗ Refusing to use a .p8 key located inside the repository. Move it to ~/.appstoreconnect/private_keys/." >&2
    exit 1
    ;;
esac

echo "▶ Archiving Release iOS build (signing handled via App Store Connect Cloud Signing on export)..."
xcodebuild archive \
  -project Fractalis.xcodeproj \
  -scheme Fractalis \
  -configuration Release \
  -destination "generic/platform=iOS" \
  -archivePath "${ARCHIVE_PATH}" \
  CODE_SIGNING_ALLOWED=NO \
  ${EXTRA_ARCHIVE_FLAGS[@]+"${EXTRA_ARCHIVE_FLAGS[@]}"}

# Sentry-Static is statically linked into Fractalis; Xcode synthesizes an unreferenced
# dummy Frameworks/Sentry.framework stub for its privacy manifest (already declared in
# App/Resources/PrivacyInfo.xcprivacy). Remove the unused stub before Cloud Signing export.
APP_BIN="${ARCHIVE_PATH}/Products/Applications/Fractalis.app/Fractalis"
STUB_FW="${ARCHIVE_PATH}/Products/Applications/Fractalis.app/Frameworks/Sentry.framework"
if [ -d "${STUB_FW}" ] && ! otool -L "${APP_BIN}" | grep -q "Sentry.framework"; then
  echo "▶ Removing unreferenced static Sentry.framework stub before export..."
  rm -rf "${STUB_FW}"
  rmdir "${ARCHIVE_PATH}/Products/Applications/Fractalis.app/Frameworks" 2>/dev/null || true
fi

if [ "${ARCHIVE_ONLY}" = true ]; then
  echo "✓ Release iOS archive succeeded: ${ARCHIVE_PATH}"
  exit 0
fi

if [ -n "${SENTRY_ORG:-}" ] && [ -n "${SENTRY_PROJECT:-}" ]; then
  DSYM_DIR="${ARCHIVE_PATH}/dSYMs"
  if command -v sentry >/dev/null 2>&1; then
    echo "▶ Uploading dSYMs (+ source context) to Sentry (${SENTRY_ORG}/${SENTRY_PROJECT}) via sentry CLI..."
    sentry debug-files upload --include-sources "${DSYM_DIR}"
  elif [ -n "${SENTRY_AUTH_TOKEN:-}" ] && command -v sentry-cli >/dev/null 2>&1; then
    echo "▶ Uploading dSYMs to Sentry (${SENTRY_ORG}/${SENTRY_PROJECT}) via sentry-cli..."
    sentry-cli debug-files upload --org "${SENTRY_ORG}" --project "${SENTRY_PROJECT}" --include-sources "${DSYM_DIR}"
  else
    echo "⚠ Sentry org/project set, but 'sentry' CLI was not found in PATH; skipping dSYM upload."
  fi
else
  echo "ℹ Skipping Sentry dSYM upload (set SENTRY_ORG and SENTRY_PROJECT in .env.local to enable)."
fi

echo "▶ Signing and uploading to TestFlight via App Store Connect..."
xcodebuild -exportArchive \
  -archivePath "${ARCHIVE_PATH}" \
  -exportOptionsPlist "${EXPORT_OPTIONS}" \
  -exportPath "${EXPORT_PATH}" \
  -allowProvisioningUpdates \
  -authenticationKeyPath "${ASC_KEY_PATH}" \
  -authenticationKeyID "${ASC_KEY_ID}" \
  -authenticationKeyIssuerID "${ASC_ISSUER_ID}"

echo "✓ Uploaded Fractalis to TestFlight! Check App Store Connect -> TestFlight in ~2-5 minutes."
