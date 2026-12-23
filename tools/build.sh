#!/usr/bin/env bash
# Builds Drawbridge on the Mac it runs on. Needs macOS 27, an Apple chip and Apple's Command Line Tools (xcode-select --install); nothing else.
#   tools/build.sh            compile, test, sign: .build/Drawbridge.app. Nothing is installed
#   tools/build.sh install    the same, then put it in Applications and open it
set -euo pipefail
cd "$(dirname "$0")/.."
mode=${1:-try}
case "$mode" in try|install) ;; *) echo "usage: $0 [install]"; exit 1 ;; esac
flags="-O -swift-version 5 -target arm64-apple-macosx27.0"
S=app/Sources T=.build/tests A=.build/Drawbridge.app/Contents
rm -rf .build/Drawbridge.app .build/icon.iconset $T
mkdir -p app/Icons $A/MacOS $A/Resources .build/icon.iconset $T .build/pictures
# The site icons, if tools/get-icons.py has fetched any: for the app, and for the test that draws it.
for to in $A/Resources $T; do find app/Icons -name '*.png' -exec cp {} $to/ \; ; done

swiftc $flags -parse-as-library -o $T/rules-test $S/{Rules,Favourites,TabOrder}.swift tests/rules-test.swift
$T/rules-test
swiftc $flags -o $A/MacOS/Drawbridge $S/*.swift
cp app/Info.plist $A/
for s in 16 32 128 256 512; do
  sips -z $s $s assets/app-icon.png --out .build/icon.iconset/icon_${s}x${s}.png >/dev/null
  sips -z $((s*2)) $((s*2)) assets/app-icon.png --out .build/icon.iconset/icon_${s}x${s}@2x.png >/dev/null
done
iconutil -c icns -o $A/Resources/Drawbridge.icns .build/icon.iconset
# In a folder iCloud looks after, files get notes that codesign refuses.
xattr -cr .build/Drawbridge.app
codesign --force --sign - --options runtime --entitlements app/Drawbridge.entitlements .build/Drawbridge.app
codesign --verify --deep --strict .build/Drawbridge.app
echo "permissions in the signed app:"; codesign -d --entitlements - --xml .build/Drawbridge.app 2>/dev/null | plutil -p -
swiftc $flags -parse-as-library -o $T/picture $S/{TabList,Rules,Icons,Favourites,FavouriteGrid}.swift tests/picture.swift
swiftc $flags -parse-as-library -o $T/walk $S/{Panel,TabList,Rules,Icons,Favourites,FavouriteGrid}.swift tests/walk.swift
$T/walk
$T/picture .build/pictures || echo "no pictures"
echo "built: .build/Drawbridge.app"

if [ "$mode" = install ]; then
  rm -rf /Applications/Drawbridge.new.app; ditto .build/Drawbridge.app /Applications/Drawbridge.new.app
  pkill -x Drawbridge || true; sleep 1
  rm -rf /Applications/Drawbridge.app; mv /Applications/Drawbridge.new.app /Applications/Drawbridge.app
  # Each build has a new signature, so macOS asks again. Forget the old answer, or it refuses in silence.
  tccutil reset AppleEvents com.james.drawbridge >/dev/null 2>&1 || true
  open /Applications/Drawbridge.app
  sleep 3; pgrep -x Drawbridge >/dev/null && echo "installed and running" || { echo "it did not stay open"; exit 1; }
fi
