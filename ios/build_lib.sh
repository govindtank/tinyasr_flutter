#!/usr/bin/env bash
# Build TinyASR native static libraries for iOS / macOS.
#
# Prerequisites:
#   - Rust with Apple targets: rustup target add aarch64-apple-ios x86_64-apple-ios aarch64-apple-darwin
#   - Xcode command line tools
#
# Output: ios/libtinyasr_flutter_native.a (fat) per arch
#
# Usage: ./ios/build_lib.sh

set -eo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PACKAGE_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
NATIVE_DIR="${PACKAGE_DIR}/ios"
NATIVE_LIBS_DIR="${PACKAGE_DIR}/native-libs/ios"

mkdir -p "${NATIVE_LIBS_DIR}"

echo "=== Building for aarch64-apple-ios (arm64) ==="
cargo build --release --manifest-path "${NATIVE_DIR}/../android/Cargo.toml" \
    --target aarch64-apple-ios 2>&1 | tail -3

echo "=== Building for x86_64-apple-ios (x86_64) ==="
cargo build --release --manifest-path "${NATIVE_DIR}/../android/Cargo.toml" \
    --target x86_64-apple-ios 2>&1 | tail -3

DEVICE_LIB="${PACKAGE_DIR}/android/target/aarch64-apple-ios/release/libtinyasr_flutter_native.a"
SIM_LIB="${PACKAGE_DIR}/android/target/x86_64-apple-ios/release/libtinyasr_flutter_native.a"

if [[ ! -f "${DEVICE_LIB}" ]]; then
  echo "ERROR: device static lib not found at ${DEVICE_LIB}"
  exit 1
fi
if [[ ! -f "${SIM_LIB}" ]]; then
  echo "ERROR: simulator static lib not found at ${SIM_LIB}"
  exit 1
fi

cp "${DEVICE_LIB}" "${NATIVE_LIBS_DIR}/libtinyasr_flutter_native-arm64.a"
cp "${SIM_LIB}" "${NATIVE_LIBS_DIR}/libtinyasr_flutter_native-x86_64.a"
echo "✓ ${NATIVE_LIBS_DIR}/libtinyasr_flutter_native-arm64.a"
echo "✓ ${NATIVE_LIBS_DIR}/libtinyasr_flutter_native-x86_64.a"

# Create fat library for device + simulator
lipo -create \
  "${NATIVE_LIBS_DIR}/libtinyasr_flutter_native-arm64.a" \
  "${NATIVE_LIBS_DIR}/libtinyasr_flutter_native-x86_64.a" \
  -output "${NATIVE_LIBS_DIR}/libtinyasr_flutter_native.a"

echo ""
echo "✓ Fat library: ${NATIVE_LIBS_DIR}/libtinyasr_flutter_native.a"
