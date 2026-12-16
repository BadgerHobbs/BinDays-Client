#!/usr/bin/env bash
# Builds the Android jniLibs bundle consumed by the BinDays app's Gradle build.
#
# Unlike the desktop/iOS jobs (which re-publish upstream's official binaries),
# the Android libcurl-impersonate.so is BUILT FROM SOURCE here. Upstream's
# official Android binaries are linked with a 4 KB max-page-size and so are not
# 16 KB page-size compatible, which Google Play now requires for Android 15+.
#
# We replicate upstream's exact Android build -- same source tag, same NDK r26d
# toolchain, same CMake configuration -- and add only
# `-Wl,-z,max-page-size=16384` to the libcurl shared-library link so the result
# is 16 KB-aligned. Each ABI's .so is paired with the matching libc++_shared.so
# from the NDK, and for the 64-bit ABIs both are verified to be 16 KB-aligned
# before packaging (16 KB pages only exist on 64-bit devices, so Play's
# requirement doesn't apply to armeabi-v7a, whose NDK libc++_shared.so is 4 KB).
#
# Usage: package_android.sh <version> <out_dir>
# Requires: git, tar, make, cmake, ninja, go, autoconf, automake, libtool,
#   gperf, a host C/C++ toolchain, and two Android NDKs:
#     $ANDROID_BUILD_NDK - NDK r26d, to match upstream's proven curl toolchain.
#     $ANDROID_CXX_NDK   - NDK r27+, whose 64-bit prebuilt libc++_shared.so is
#                          16 KB-aligned (r26d's is only 4 KB-aligned). Pairing a
#                          newer libc++_shared.so with the r26d-built curl is
#                          ABI-safe and matches what the app already ships.
set -euo pipefail

VER="${1:?version required}"
OUT="${2:?out dir required}"
BUILD_NDK="${ANDROID_BUILD_NDK:?ANDROID_BUILD_NDK not set}"
CXX_NDK="${ANDROID_CXX_NDK:?ANDROID_CXX_NDK not set}"
API=21  # Matches upstream's Android API level.

# The prebuilt toolchain dir is host-specific (linux-x86_64, darwin-x86_64, ...);
# there is exactly one, so detect it rather than hardcoding the host.
BUILD_PREBUILT="$(ls -d "$BUILD_NDK"/toolchains/llvm/prebuilt/*/ | head -n1)"
BUILD_PREBUILT="${BUILD_PREBUILT%/}"
CXX_PREBUILT="$(ls -d "$CXX_NDK"/toolchains/llvm/prebuilt/*/ | head -n1)"
CXX_PREBUILT="${CXX_PREBUILT%/}"
CXX_SYSROOT="$CXX_PREBUILT/sysroot/usr/lib"
READELF="$BUILD_PREBUILT/bin/llvm-readelf"

# Google Play requires every 64-bit shared library to be 16 KB page-size
# compatible: each PT_LOAD segment must have an alignment of at least 16384
# (0x4000) so the loader can map it on a 16 KB boundary. This guards against a build that
# silently regresses (e.g. the link flag below failing to apply).
assert_16kb_aligned() {
  local so="$1" align
  # Every PT_LOAD segment's alignment ($NF is the Align column, a hex value like
  # 0x1000 / 0x4000) must be at least 16384.
  "$READELF" --program-headers "$so" | awk '$1=="LOAD"{print $NF}' \
  | while read -r align; do
      if [ "$((align))" -lt "$((0x4000))" ]; then
        echo "ERROR: $so has a PT_LOAD segment aligned to $align (< 0x4000)." >&2
        echo "       It is not 16 KB page-size compatible and cannot be shipped." >&2
        exit 1
      fi
    done
}

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
STAGE="$WORK/jniLibs"

# Fetch the exact curl-impersonate source for the pinned version.
SRC="$WORK/curl-impersonate"
git clone --depth 1 --branch "v$VER" \
  https://github.com/lexiforest/curl-impersonate.git "$SRC"

# Inject the 16 KB page-size linker flag into the curl subproject's configure.
# The superbuild does not forward CMAKE_SHARED_LINKER_FLAGS to the curl
# ExternalProject, so add it directly ahead of a curl-only configure arg. The
# post-build alignment check fails loudly if this ever stops applying.
sed -i \
  's#-DCURL_USE_OPENSSL=ON#-DCMAKE_SHARED_LINKER_FLAGS=-Wl,-z,max-page-size=16384\n      -DCURL_USE_OPENSSL=ON#' \
  "$SRC/CMakeLists.txt"
grep -q "max-page-size=16384" "$SRC/CMakeLists.txt" \
  || { echo "ERROR: failed to inject 16 KB linker flag into curl build." >&2; exit 1; }

# Android ABI : clang target triple : sysroot lib triple (indexed array, so this
# works on the Bash 3.2 that ships with macOS -- `declare -A` is unsupported
# there). The two triples only differ for 32-bit ARM, whose compiler wrappers
# are armv7a-linux-androideabi<API>-clang but whose libc++_shared.so lives under
# sysroot/usr/lib/arm-linux-androideabi. Upstream publishes no armeabi-v7a
# build, but its CMake superbuild passes CMAKE_ANDROID_ARCH_ABI through to every
# dependency, so the same steps build it.
ABIS=(
  "arm64-v8a:aarch64-linux-android:aarch64-linux-android"
  "x86_64:x86_64-linux-android:x86_64-linux-android"
  "armeabi-v7a:armv7a-linux-androideabi:arm-linux-androideabi"
)

# Optionally build a subset, e.g. ANDROID_ABIS="armeabi-v7a" for a local test.
SELECTED_ABIS=" ${ANDROID_ABIS:-arm64-v8a x86_64 armeabi-v7a} "

for entry in "${ABIS[@]}"; do
  abi="${entry%%:*}"
  rest="${entry#*:}"
  triple="${rest%%:*}"
  lib_triple="${rest#*:}"
  case "$SELECTED_ABIS" in *" $abi "*) ;; *) continue ;; esac
  echo "==> building $abi ($triple)"
  mkdir -p "$STAGE/$abi"

  install_dir="$WORK/install-$abi"
  mkdir -p "$install_dir"

  # Android toolchain env (mirrors upstream's build.yml), using the r26d NDK.
  export AR="$BUILD_PREBUILT/bin/llvm-ar"
  export CC="$BUILD_PREBUILT/bin/${triple}${API}-clang"
  export AS="$CC"
  export CXX="$BUILD_PREBUILT/bin/${triple}${API}-clang++"
  export RANLIB="$BUILD_PREBUILT/bin/llvm-ranlib"
  export STRIP="$BUILD_PREBUILT/bin/llvm-strip"
  export ANDROID_NDK_HOME="$BUILD_NDK"
  export CFLAGS="-fPIC"
  export CXXFLAGS="-fPIC"

  cmake_args="-G Ninja -DCMAKE_INSTALL_PREFIX=$install_dir"
  cmake_args="$cmake_args -DCMAKE_SYSTEM_NAME=Android"
  cmake_args="$cmake_args -DCMAKE_ANDROID_NDK=$BUILD_NDK"
  cmake_args="$cmake_args -DCMAKE_ANDROID_ARCH_ABI=$abi -DCMAKE_SYSTEM_VERSION=$API"

  make -C "$SRC" configure     BUILD_DIR="build-$abi" CMAKE_CONFIGURE_ARGS="$cmake_args"
  make -C "$SRC" build         BUILD_DIR="build-$abi" CMAKE_CONFIGURE_ARGS="$cmake_args"
  make -C "$SRC" install-strip BUILD_DIR="build-$abi" CMAKE_CONFIGURE_ARGS="$cmake_args"

  # Copy the freshly built .so (resolving any versioned soname symlink) and pair
  # it with the NDK's libc++_shared.so, then verify both are 16 KB-aligned
  # (64-bit ABIs only; see the header).
  cp "$(readlink -f "$install_dir/lib/libcurl-impersonate.so")" \
     "$STAGE/$abi/libcurl-impersonate.so"
  cp "$CXX_SYSROOT/$lib_triple/libc++_shared.so" "$STAGE/$abi/"
  if [ "$abi" != "armeabi-v7a" ]; then
    assert_16kb_aligned "$STAGE/$abi/libcurl-impersonate.so"
    assert_16kb_aligned "$STAGE/$abi/libc++_shared.so"
  fi
done

mkdir -p "$OUT"
tar -czf "$OUT/android-jniLibs-v$VER.tar.gz" -C "$WORK" jniLibs
echo "==> wrote $OUT/android-jniLibs-v$VER.tar.gz"
