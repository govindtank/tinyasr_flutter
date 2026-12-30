cmake_minimum_required(VERSION 3.18.1)

project("tinyasr_flutter")

# Locate the prebuilt Rust static library for the current ANDROID_ABI.
set(TINYASR_RUST_LIB "${CMAKE_CURRENT_SOURCE_DIR}/../native-libs/${ANDROID_ABI}/libtinyasr_flutter_native.a")

add_library(tinyasr_flutter SHARED
    ${TINYASR_RUST_LIB}
)

target_link_libraries(tinyasr_flutter
    android
    log
)

# Export all symbols so dart:ffi can find them.
set_target_properties(tinyasr_flutter PROPERTIES
    CXX_VISIBILITY_PRESET hidden
    VISIBILITY_INLINES_HIDDEN ON
    C_STANDARD 11
)

# Keep the Rust static lib's symbols visible.
target_link_options(tinyasr_flutter PRIVATE "-Wl,--whole-archive" "${TINYASR_RUST_LIB}" "-Wl,--no-whole-archive")
