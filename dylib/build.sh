#!/usr/bin/env bash
# build.sh —— 交叉编译 iOS arm64 dylib（macOS / GitHub Actions macos-latest 均可）
# 用法：bash build.sh [输出目录]
set -euo pipefail
cd "$(dirname "$0")"

OUT="${1:-build}"
SDK="$(xcrun --sdk iphoneos --show-sdk-path)"
MIN_IOS="${MIN_IOS:-15.0}"
NAME="libh2cheat.dylib"

mkdir -p "$OUT"

CFLAGS=(
  -arch arm64
  -miphoneos-version-min="$MIN_IOS"
  -isysroot "$SDK"
  -O2 -fvisibility=hidden
  -Wno-deprecated-declarations -Wno-unused-command-line-argument
)

# 1) C 源单独编（不带 ARC）
xcrun -sdk iphoneos clang "${CFLAGS[@]}" -c src/il2cpp_api.c -o "$OUT/il2cpp_api.o"

# 2) ObjC 源 + 链接
xcrun -sdk iphoneos clang "${CFLAGS[@]}" \
  -fobjc-arc \
  -dynamiclib \
  -framework Foundation -framework UIKit -framework QuartzCore \
  -Wl,-install_name,@executable_path/Frameworks/$NAME \
  -Wl,-undefined,dynamic_lookup \
  -o "$OUT/$NAME" \
  src/h2cheat.m src/overlay.m "$OUT/il2cpp_api.o"

rm -f "$OUT/il2cpp_api.o"

echo "== built: $OUT/$NAME"
file "$OUT/$NAME"
otool -D "$OUT/$NAME" || true
