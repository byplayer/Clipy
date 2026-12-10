#!/bin/bash
# Build Clipy (Release) locally and install it to /Applications. Fork-only (byplayer/Clipy).
#
# Usage: ./install.sh [--ignore-lint] [--skip-test] [--dry-run]
#
# Signing comes from Configurations/Fork.xcconfig: ad-hoc by default, or your certificate when
# Configurations/Fork.local.xcconfig exists (see Fork.local.xcconfig.example). With ad-hoc signing,
# macOS asks for the Accessibility permission again after every rebuild. The app is not re-signed
# after the build.
set -xe -o pipefail

PROJECT="Clipy.xcodeproj"
SCHEME="Clipy"
TEST_PLAN="Clipy"
APP_NAME="Clipy"
BUILD_DIR="build"
XCODEBUILD_FLAGS=(-skipPackagePluginValidation -skipMacroValidation)

IGNORE_LINT=false
DRY_RUN=false
SKIP_TEST=false

# Parse command-line options
while [[ "$#" -gt 0 ]]; do
    case $1 in
        --ignore-lint) IGNORE_LINT=true ;;
        --dry-run) DRY_RUN=true ;;
        --skip-test) SKIP_TEST=true ;;
        *) echo "Unknown parameter passed: $1"; exit 1 ;;
    esac
    shift
done

if [ ! -f Configurations/Fork.xcconfig ]; then
    echo "Error: Configurations/Fork.xcconfig not found. Run this script on a fork branch."
    exit 1
fi

# Pipe through xcpretty when it works. A broken xcpretty (for example, a Ruby or Bundler error)
# would fail the pipe even when xcodebuild succeeds, so check that it runs first.
run_xcodebuild() {
    if command -v xcpretty &> /dev/null && xcpretty --version &> /dev/null; then
        xcodebuild "$@" | xcpretty
    else
        xcodebuild "$@"
    fi
}

# --- Lint ---
if [ "$IGNORE_LINT" = false ]; then
    if command -v swiftlint &> /dev/null; then
        # Lint only the Swift files changed from upstream, strictly. Upstream code has existing
        # violations and upstream does not run SwiftLint in CI, so a full lint would always fail.
        # Pass files, not directories: SwiftLint ignores directory arguments when `included` is set.
        UPSTREAM_REF="clipy/develop"
        if git rev-parse --quiet --verify "$UPSTREAM_REF" > /dev/null; then
            BASE=$(git merge-base HEAD "$UPSTREAM_REF")
            CHANGED_SWIFT_FILES=()
            while IFS= read -r file; do
                CHANGED_SWIFT_FILES+=("$file")
            done < <(git diff --name-only --diff-filter=d "$BASE" -- '*.swift')
            if [ ${#CHANGED_SWIFT_FILES[@]} -gt 0 ]; then
                swiftlint lint --quiet --strict "${CHANGED_SWIFT_FILES[@]}"
            fi
        else
            echo "Remote branch $UPSTREAM_REF not found. Run \`git remote add clipy git@github.com:Clipy/Clipy.git && git fetch clipy\`, or use --ignore-lint."
            exit 1
        fi
    else
        echo "swiftlint could not be found. Please rerun the script as \`./install.sh --ignore-lint\`."
        echo "To install swiftlint, run \`brew install swiftlint\`"
        exit 1
    fi
else
    echo "Skipping swiftlint checks due to --ignore-lint option."
fi

# --- Test ---
if [ "$SKIP_TEST" = false ]; then
    run_xcodebuild test -project "$PROJECT" -scheme "$SCHEME" -testPlan "$TEST_PLAN" \
        -derivedDataPath "$BUILD_DIR" "${XCODEBUILD_FLAGS[@]}"
else
    echo "Skipping tests due to --skip-test option."
fi

# --- Build (Release) ---
run_xcodebuild build -project "$PROJECT" -scheme "$SCHEME" -configuration Release \
    -derivedDataPath "$BUILD_DIR" "${XCODEBUILD_FLAGS[@]}"

# --- Verify build ---
APP_SRC="${BUILD_DIR}/Build/Products/Release/${APP_NAME}.app"
if [ ! -d "$APP_SRC" ]; then
    echo "Error: Build failed. ${APP_SRC} not found."
    exit 1
fi

set -ue

if [ "$DRY_RUN" = true ]; then
    echo "DRY RUN: Would execute the following commands:"
    echo "  pkill -x ${APP_NAME} (if running)"
    echo "  rm -rf /Applications/${APP_NAME}.app"
    echo "  cp -R ${APP_SRC} /Applications/"
    echo "  open /Applications/${APP_NAME}.app"
    echo "Build completed successfully. Use without --dry-run to actually install."
else
    pkill -x "$APP_NAME" || true
    rm -rf "/Applications/${APP_NAME}.app"
    cp -R "$APP_SRC" /Applications/
    open "/Applications/${APP_NAME}.app"
fi
