#!/usr/bin/env bash
# Build TinyASR native shared libraries for Android.
#
# Prerequisites:
#   - Rust with Android targets: rustup target add aarch64-linux-android armv7-linux-androideabi x86_64-linux-android
#   - Android NDK (ANDROID_HOME or ANDROID_SDK_ROOT set)
#
# Output: native-libs/<abi>/libtinyasr_flutter_native.so
#
# Usage: ANDROID_HOME=~/Library/Android/sdk ./android/build_lib.sh

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PACKAGE_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
NATIVE_DIR="${PACKAGE_DIR}/android"
NATIVE_LIBS_DIR="${PACKAGE_DIR}/native-libs"

ANDROID_HOME="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-${HOME}/Library/Android/sdk}}"

# Find the newest NDK with a full llvm toolchain
ANDROID_NDK_HOME="${ANDROID_NDK_HOME:-}"
if [[ -z "${ANDROID_NDK_HOME}" ]]; then
  for ndk in "${ANDROID_HOME}"/ndk/*/; do
    if [[ -f "${ndk}toolchains/llvm/prebuilt/darwin-x86_64/bin/aarch64-linux-android24-clang++" ]]; then
      ANDROID_NDK_HOME="${ndk%/}"
      break
    fi
  done
fi

if [[ -z "${ANDROID_NDK_HOME}" ]] || [[ ! -d "${ANDROID_NDK_HOME}" ]]; then
  echo "ERROR: NDK with llvm toolchain not found."
  echo "Set ANDROID_NDK_HOME or install the NDK via sdkmanager."
  exit 1
fi

echo "Using NDK: ${ANDROID_NDK_HOME}"

declare -A TARGETS=(
  ["aarch64-linux-android"]="arm64-v8a"
  ["armv7-linux-androideabi"]="armeabi-v7a"
  ["x86_64-linux-android"]="x86_64"
)

export PATH="${ANDROID_NDK_HOME}/toolchains/llvm/prebuilt/darwin-x86_64/bin:${PATH}"

for target in "${!TARGETS[@]}"; do
  abi="${TARGETS[$target]}"
  echo "=== Building for ${target} (${abi}) ==="

  out_dir="${NATIVE_LIBS_DIR}/${abi}"
  mkdir -p "${out_dir}"

  # Build Rust static lib
  cargo build --release --manifest-path "${NATIVE_DIR}/Cargo.toml" \
    --target "${target}" 2>&1 | tail -3

  rust_lib="${PACKAGE_DIR}/android/target/${target}/release/libtinyasr_flutter_native.a"
  if [[ ! -f "${rust_lib}" ]]; then
    echo "ERROR: Rust static lib not found at ${rust_lib}"
    exit 1
  fi

  case "${target}" in
    aarch64-linux-android) clang="${ANDROID_NDK_HOME}/toolchains/llvm/prebuilt/darwin-x86_64/bin/aarch64-linux-android24-clang++" ;;
    armv7-linux-androideabi) clang="${ANDROID_NDK_HOME}/toolchains/llvm/prebuilt/darwin-x86_64/bin/armv7a-linux-androideabi24-clang++" ;;
    x86_64-linux-android) clang="${ANDROID_NDK_HOME}/toolchains/llvm/prebuilt/darwin-x86_64/bin/x86_64-linux-android24-clang++" ;;
  esac

  "$clang" -shared -O3 -o "${out_dir}/libtinyasr_flutter_native.so" \
    -Wl,--whole-archive "${rust_lib}" -Wl,--no-whole-archive \
    -llog -landroid \
    -Wl,-soname,libtinyasr_flutter_native.so \
    -Wl,--export-dynamic

  echo "✓ ${out_dir}/libtinyasr_flutter_native.so"
done

echo ""
echo "All Android native libs built under: ${NATIVE_LIBS_DIR}"
echo "Copy native-libs/<abi>/libtinyasr_flutter_native.so into your app's src/main/jniLibs/<abi>/"
