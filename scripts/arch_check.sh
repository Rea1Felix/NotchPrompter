#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
RUN_BUILD=0

for arg in "$@"; do
  case "$arg" in
    --build)
      RUN_BUILD=1
      ;;
    -h|--help)
      echo "Usage: $0 [--build]"
      exit 0
      ;;
    *)
      echo "ERROR: Unknown option '$arg'. Usage: $0 [--build]" >&2
      exit 2
      ;;
  esac
done

APP_DIR="$REPO_ROOT/NotchPrompter"
CORE_DIR="$REPO_ROOT/NotchPrompterCore"
TESTS_DIR="$REPO_ROOT/NotchPrompterTests"
PBXPROJ="$REPO_ROOT/NotchPrompter.xcodeproj/project.pbxproj"
INFO_PLIST="$APP_DIR/Info.plist"
DERIVED_DATA="$REPO_ROOT/.derivedData"

fail() {
  echo "FAIL: $1" >&2
  exit 1
}

echo "==> [Gate 1/5] Privacy Zero-Logging & Zero-Persistence Audit"
PRIVACY_PATTERN='\b(print|debugPrint|NSLog)\s*\(|\bos\.Logger\b|\bOSLog\b|\bLogger\s*\(|\bUserDefaults\b|@AppStorage|\bNSFileHandle\b|\bFileHandle\b|createFile\s*\(|\.write\s*\(\s*to:'
if PRIVACY_HITS=$(grep -rnE "$PRIVACY_PATTERN" "$APP_DIR" "$CORE_DIR" --include="*.swift"); then
  echo "$PRIVACY_HITS" >&2
  fail "Forbidden logging or persistence API detected in production Swift sources."
fi
echo "    PASS: 0 privacy/logging/persistence violations."

echo "==> [Gate 2/5] Strict Unidirectional Dependency Boundaries"
while IFS= read -r -d '' core_file; do
  BAD_CORE_IMPORTS=$(grep -E '^\s*import\s+' "$core_file" | grep -Ev '^\s*import\s+(Foundation|CoreGraphics)\s*$' || true)
  if [[ -n "$BAD_CORE_IMPORTS" ]]; then
    echo "$core_file:" >&2
    echo "$BAD_CORE_IMPORTS" >&2
    fail "NotchPrompterCore may import ONLY Foundation and CoreGraphics."
  fi
done < <(find "$CORE_DIR" -type f -name "*.swift" -print0)

DESIGN_SYSTEM_DIR="$APP_DIR/Views/DesignSystem"
if BAD_DS=$(grep -rnE '^\s*import\s+(AppKit|Speech|AVFoundation|Carbon)\b|\b(TeleprompterCoordinator|PrompterPanelController)\b' "$DESIGN_SYSTEM_DIR" --include="*.swift"); then
  echo "$BAD_DS" >&2
  fail "DesignSystem must not import AppKit/Speech/AVFoundation/Carbon or reference Coordinator/PanelController."
fi

SPEECH_DIR="$APP_DIR/Speech"
if BAD_SPEECH=$(grep -rnE '^\s*import\s+SwiftUI\b|\b(MainWindowView|PrompterOverlayView|ObsidianGlass[A-Za-z0-9_]*|PrompterPanel)\b' "$SPEECH_DIR" --include="*.swift"); then
  echo "$BAD_SPEECH" >&2
  fail "Speech module must not import SwiftUI or reference Views/AppKit."
fi
echo "    PASS: All module dependency invariants hold."

echo "==> [Gate 3/5] SSOT & Banned Legacy Symbols Audit"
BANNED_LEGACY='\b(GlowIntensityPreset|NotchPlacementResult|defaultPanelFrame|resizedFrameKeepingTopAnchor|SpectralLightMap|sampleContour|ObsidianGlassStatusPill|makeSlashedZeroMonospaceFont|hideOverlayFromHotKey|isSyncingGlowState)\b|legacyPreset\(for:'
if LEGACY_HITS=$(grep -rnE "$BANNED_LEGACY" "$APP_DIR" "$CORE_DIR" --include="*.swift" --include="*.metal"); then
  echo "$LEGACY_HITS" >&2
  fail "Deleted legacy symbol reference found."
fi

OVERLAY_VIEW="$APP_DIR/Views/PrompterOverlayView.swift"
if grep -nE 'arrow\.up\.to\.line' "$OVERLAY_VIEW" >&2; then
  fail "Deleted dock icon 'arrow.up.to.line' found in PrompterOverlayView.swift."
fi

SHADER_FILES=$(grep -rlE 'ShaderLibrary\s*\(\s*url:' "$APP_DIR" "$CORE_DIR" --include="*.swift" || true)
EXPECTED_SHADER_FILE="$DESIGN_SYSTEM_DIR/MetalShaderRegistry.swift"
if [[ "$SHADER_FILES" != "$EXPECTED_SHADER_FILE" ]]; then
  echo "Found ShaderLibrary(url: in:" >&2
  echo "${SHADER_FILES:-<none>}" >&2
  fail "ShaderLibrary(url: must exist ONLY in MetalShaderRegistry.swift."
fi
echo "    PASS: Zero banned legacy symbols and single MetalShaderRegistry SSOT confirmed."

echo "==> [Gate 4/5] Production File Size Governance (<= 650 LOC)"
TOTAL_FILES=0
TOTAL_LOC=0
LARGEST_LOC=0
LARGEST_FILE=""
OVERSIZED=0

while IFS= read -r -d '' prod_file; do
  lines=$(wc -l < "$prod_file" | tr -d ' ')
  TOTAL_FILES=$((TOTAL_FILES + 1))
  TOTAL_LOC=$((TOTAL_LOC + lines))
  if (( lines > LARGEST_LOC )); then
    LARGEST_LOC=$lines
    LARGEST_FILE="${prod_file#"$REPO_ROOT"/}"
  fi
  if (( lines > 650 )); then
    echo "OVERSIZED ($lines LOC > 650): ${prod_file#"$REPO_ROOT"/}" >&2
    OVERSIZED=1
  fi
done < <(find "$APP_DIR" "$CORE_DIR" -type f \( -name "*.swift" -o -name "*.metal" \) -print0)

if (( OVERSIZED != 0 )); then
  fail "One or more production files exceed the 650 LOC budget."
fi
echo "    PASS: $TOTAL_FILES production files, $TOTAL_LOC total LOC, largest: $LARGEST_FILE ($LARGEST_LOC LOC <= 650)."

echo "==> [Gate 5/5] Xcode Project Integrity & Zero Orphan Files"
plutil -lint "$PBXPROJ" >/dev/null || fail "plutil -lint failed on project.pbxproj"
[[ -f "$INFO_PLIST" ]] || fail "Missing Info.plist at $INFO_PLIST"
plutil -lint "$INFO_PLIST" >/dev/null || fail "plutil -lint failed on Info.plist"

ORPHAN_COUNT=0
while IFS= read -r -d '' src_file; do
  base="$(basename "$src_file")"
  if ! grep -Fq "path = $base;" "$PBXPROJ" || ! grep -Fq "$base in Sources" "$PBXPROJ"; then
    echo "UNREGISTERED SOURCE FILE: ${src_file#"$REPO_ROOT"/}" >&2
    ORPHAN_COUNT=$((ORPHAN_COUNT + 1))
  fi
done < <(find "$APP_DIR" "$CORE_DIR" "$TESTS_DIR" -type f \( -name "*.swift" -o -name "*.metal" \) -print0)

if (( ORPHAN_COUNT > 0 )); then
  fail "Found $ORPHAN_COUNT unregistered source file(s) missing from project.pbxproj."
fi
echo "    PASS: plutil -lint OK and 0 orphan source files."

if (( RUN_BUILD == 1 )); then
  echo "==> [Gate 6] Full Debug & Release Build, Metal Kernels & Unit Tests"
  for config in Debug Release; do
    echo "    Building $config..."
    BUILD_LOG="$(mktemp)"
    if ! xcodebuild \
      -project "$REPO_ROOT/NotchPrompter.xcodeproj" \
      -scheme NotchPrompter \
      -configuration "$config" \
      -destination 'platform=macOS,arch=arm64' \
      -derivedDataPath "$DERIVED_DATA" \
      build >"$BUILD_LOG" 2>&1; then
      tail -n 60 "$BUILD_LOG" >&2
      rm -f "$BUILD_LOG"
      fail "xcodebuild $config build failed."
    fi
    if COMPILER_WARNINGS=$(grep -E '^/.*\.(swift|metal):[0-9]+:[0-9]+: (warning|error):' "$BUILD_LOG" || true) && [[ -n "$COMPILER_WARNINGS" ]]; then
      echo "$COMPILER_WARNINGS" >&2
      rm -f "$BUILD_LOG"
      fail "Compiler warnings/errors detected in $config build."
    fi
    rm -f "$BUILD_LOG"
    echo "    PASS: $config build succeeded with 0 compiler warnings/errors."
  done

  METALLIB="$DERIVED_DATA/Build/Products/Release/NotchPrompter.app/Contents/Resources/default.metallib"
  [[ -f "$METALLIB" ]] || fail "Missing compiled default.metallib at $METALLIB"
  METALLIB_SYMS="$(xcrun metal-nm "$METALLIB")"
  for kernel in prismaticGlow prismaticGlowUnder prismaticGlowOver prismaticGlowUnified liquidGlassThumb; do
    if ! grep -qw "$kernel" <<< "$METALLIB_SYMS"; then
      echo "$METALLIB_SYMS" >&2
      fail "Expected Metal kernel '$kernel' missing from default.metallib."
    fi
  done
  echo "    PASS: All 5 Metal shader kernels exported by Release default.metallib."

  echo "    Running NotchPrompterTests..."
  TEST_LOG="$(mktemp)"
  if ! xcodebuild \
    -project "$REPO_ROOT/NotchPrompter.xcodeproj" \
    -scheme NotchPrompter \
    -configuration Debug \
    -destination 'platform=macOS,arch=arm64' \
    -only-testing:NotchPrompterTests \
    -derivedDataPath "$DERIVED_DATA" \
    test >"$TEST_LOG" 2>&1; then
    tail -n 60 "$TEST_LOG" >&2
    rm -f "$TEST_LOG"
    fail "NotchPrompterTests failed."
  fi
  grep -E "Executed [0-9]+ tests?, with 0 failures" "$TEST_LOG" | tail -n 1 || true
  rm -f "$TEST_LOG"
  echo "    PASS: NotchPrompterTests passed with 0 failures."
fi

echo "ALL ARCHITECTURE GOVERNANCE CHECKS PASSED."
