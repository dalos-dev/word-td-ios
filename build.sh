#!/bin/bash
# Builds the unsigned (ad-hoc signed) IPA on Linux with the Theos Swift 5.8 toolchain and the iPhoneOS 16.5 SDK.
set -e
cd "$(dirname "$0")"
TC=${TC:-/home/claude/ios/tc/linux/iphone}; SDK=${SDK:-/home/claude/ios/sdk/iPhoneOS16.5.sdk}
APP=build/Payload/Archipelingo.app
rm -rf build/Payload build/Archipelingo.ipa && mkdir -p $APP
rm -f build/app.o
$TC/bin/swiftc -c -wmo -O -target arm64-apple-ios15.0 -sdk $SDK -resource-dir $TC/lib/swift -module-name Archipelingo Core/*.swift iOS/main.swift -o build/app.o 2>&1 | grep -v "protected function" || true
[ -f build/app.o ] || { echo "COMPILE FAILED"; exit 1; }
$TC/bin/clang -fuse-ld=lld -target arm64-apple-ios15.0 -isysroot $SDK -resource-dir $TC/lib/swift/clang -L$TC/lib/swift/iphoneos -L$SDK/usr/lib/swift -rpath /usr/lib/swift -Wl,-dead_strip build/app.o -o $APP/Archipelingo
cp iOS/Info.plist Resources/words.txt Resources/overrides.txt Resources/AppIcon*.png Resources/Fonts/*.ttf Resources/Fonts/OFL-*.txt $APP/
printf 'APPL????' > $APP/PkgInfo
$TC/bin/ldid -S $APP/Archipelingo
(cd build && zip -qr Archipelingo.ipa Payload)
ls -la build/Archipelingo.ipa
