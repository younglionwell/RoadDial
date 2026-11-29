#!/bin/sh
set -eu
export PATH="/usr/local/go/bin:/opt/homebrew/bin:$PATH"
cd "$SRCROOT/Monitor"
sdk=$(xcrun --sdk "$PLATFORM_NAME" --show-sdk-path)
compiler=$(xcrun --sdk "$PLATFORM_NAME" --find clang)
for arch in $ARCHS; do
    case "$arch" in arm64) goarch=arm64 ;; x86_64) goarch=amd64 ;; *) exit 1 ;; esac
    target="$arch-apple-ios$IPHONEOS_DEPLOYMENT_TARGET"
    if [ "$PLATFORM_NAME" = iphonesimulator ]; then target="$target-simulator"; fi
    archive="$TARGET_TEMP_DIR/monitor-$arch.a"
    CGO_ENABLED=1 GOOS=ios GOARCH="$goarch" CC="$compiler -target $target -isysroot $sdk" \
        go build -mod=readonly -buildmode=c-archive -trimpath -o "$archive" .
done
set --
for arch in $ARCHS; do set -- "$@" "$TARGET_TEMP_DIR/monitor-$arch.a"; done
xcrun lipo -create "$@" -output "$TARGET_TEMP_DIR/libRoadMonitor.a"
