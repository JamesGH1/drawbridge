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
X=$A/PlugIns/DrawbridgeSound.appex/Contents  # the half that lives in Safari
# Signed with an Apple Development certificate when this Mac has one: only then does Safari keep the extension. Else on the spot, and Safari wants
# "Allow unsigned extensions" (Settings > Developer) ticked after each start.
who=$(security find-identity -v -p codesigning | awk '/"Apple Development/ && !n++ { print $2 }')
who=${who:--}
rm -rf .build/Drawbridge.app .build/icon.iconset $T
mkdir -p app/Icons $A/MacOS $A/Resources $X/MacOS $X/Resources .build/icon.iconset $T .build/pictures
# The site icons, if tools/get-icons.py has fetched any: for the app, and for the test that draws it.
for to in $A/Resources $T; do find app/Icons -name '*.png' -exec cp {} $to/ \; ; done

swiftc $flags -parse-as-library -o $T/rules-test $S/{Rules,Favourites,TabOrder,SoundReport}.swift tests/rules-test.swift
$T/rules-test
swiftc $flags -o $A/MacOS/Drawbridge $S/*.swift
swiftc $flags -application-extension -parse-as-library -module-name DrawbridgeSound -Xlinker -e -Xlinker _NSExtensionMain -o $X/MacOS/DrawbridgeSound \
  app/Extension/Messenger.swift $S/SoundReport.swift
cp app/Info.plist $A/; cp app/Extension/Info.plist $X/
cp app/Extension/manifest.json app/Extension/background.js $X/Resources/
cp app/Sounds/*.wav $A/Resources/
for s in 16 32 128 256 512; do
  sips -z $s $s assets/app-icon.png --out .build/icon.iconset/icon_${s}x${s}.png >/dev/null
  sips -z $((s*2)) $((s*2)) assets/app-icon.png --out .build/icon.iconset/icon_${s}x${s}@2x.png >/dev/null
done
iconutil -c icns -o $A/Resources/Drawbridge.icns .build/icon.iconset
# In a folder iCloud looks after, files get notes that codesign refuses.
xattr -cr .build/Drawbridge.app
cat > .build/sign.sh <<END
cd "$PWD" && { codesign --force --sign "$who" --timestamp=none --options runtime --entitlements app/Extension/Extension.entitlements ${X%/Contents} &&
  codesign --force --sign "$who" --timestamp=none --options runtime --entitlements app/Drawbridge.entitlements .build/Drawbridge.app; } > .build/sign.log 2>&1
echo \$? > .build/sign.exit
END
rm -f .build/sign.exit
if [ "$who" = - ] || [ -z "${SSH_CONNECTION:-}" ]; then bash .build/sign.sh; else
  # Over ssh the certificate's key stays shut. In the session of whoever sits at the Mac it is open, so that one signs, by a job that runs once.
  job=com.james.drawbridge.sign; launchctl bootout gui/$UID/$job 2>/dev/null || true
  plutil -create xml1 .build/sign.plist; plutil -insert Label -string $job .build/sign.plist; plutil -insert RunAtLoad -bool true .build/sign.plist
  plutil -insert ProgramArguments -json "[\"/bin/bash\", \"$PWD/.build/sign.sh\"]" .build/sign.plist
  launchctl bootstrap gui/$UID .build/sign.plist
  # Long enough to type a password, should macOS ask for one.
  for _ in $(seq 120); do [ ! -e .build/sign.exit ] || break; sleep 1; done
  launchctl bootout gui/$UID/$job 2>/dev/null || true
fi
[ "$(cat .build/sign.exit 2>/dev/null)" = 0 ] || { cat .build/sign.log; echo "not signed"; exit 1; }
codesign --verify --deep --strict .build/Drawbridge.app
# Read back from the signed halves, and held against the two files that check-rules.sh guards.
python3 -I - .build/Drawbridge.app app/Drawbridge.entitlements ${X%/Contents} app/Extension/Extension.entitlements <<'PY'
import plistlib, subprocess, sys
pairs = sys.argv[1:]
for signed, meant in zip(pairs[::2], pairs[1::2]):
    got = plistlib.loads(subprocess.run(["codesign", "-d", "--entitlements", "-", "--xml", signed], capture_output=True, check=True).stdout)
    want = plistlib.load(open(meant, "rb"))
    if got != want: sys.exit(f"{signed} is signed with other permissions than {meant}: {got}")
print("permissions in both signed halves are exactly the ones meant")
PY
swiftc $flags -parse-as-library -o $T/picture $S/{TabList,Rules,Icons,Favourites,FavouriteGrid,SettingsPage,SoundSign,SoundReport}.swift tests/picture.swift
swiftc $flags -parse-as-library -o $T/walk $S/{Panel,TabList,Rules,Icons,Favourites,FavouriteGrid,SettingsPage,SoundSign,SoundReport}.swift tests/walk.swift
$T/walk
$T/picture .build/pictures || echo "no pictures"
echo "built: .build/Drawbridge.app"

if [ "$mode" = install ]; then
  # It is his only list of tabs, so a version that runs has to come out of this whatever goes wrong. The names say what counts: .old is the one that worked,
  # whole, because it is only ever renamed; .new never counts and may be half deleted.
  app=/Applications/Drawbridge.app old=/Applications/.Drawbridge.old new=/Applications/.Drawbridge.new lock=/Applications/.Drawbridge.lock proven=""
  start() { open "$app" && sleep 3 && pgrep -x Drawbridge >/dev/null; }
  # What macOS knows an app by. Without a certificate that is this very build, so it asks again after every one.
  known() { codesign -d -r- "$1" 2>/dev/null | grep designated || echo "nobody: $1"; }
  # Another app to macOS: the old answer has to be forgotten, or it refuses in silence. The same one, with a certificate: his Allow still counts.
  forget() { tccutil reset AppleEvents com.james.drawbridge >/dev/null 2>&1 || echo "NOT DONE: tccutil reset AppleEvents com.james.drawbridge. Without it macOS may refuse Drawbridge in silence."; }
  restore() {
    [ -d "$old" ] || return 0
    pkill -x Drawbridge || true; sleep 1  # what runs is the other one
    local was; was=$(known "$app")
    rm -rf "$new" || true
    if [ -e "$app" ]; then mv "$app" "$new"; fi
    # Never into a folder that is still there.
    if [ ! -e "$app" ]; then mv "$old" "$app"; fi
    [ "$was" = "$(known "$app")" ] || forget
  }
  finish() {
    trap '' HUP INT TERM; set +e
    if [ -z "$proven" ]; then
      restore
      if pgrep -x Drawbridge >/dev/null || start; then echo "the version from before runs"; else echo "NOTHING RUNS: look into /Applications, also for hidden .Drawbridge folders"; fi
    fi
    rm -rf "$new" "$lock"
  }
  if ! mkdir "$lock" 2>/dev/null && kill -0 "$(cat "$lock/pid" 2>/dev/null)" 2>/dev/null; then echo "another install is running"; exit 1; fi
  echo $$ > "$lock/pid"
  trap finish EXIT
  restore  # one still waits: an install broke off before its version had proved itself
  before=$(known "$app")
  rm -rf "$new"; ditto .build/Drawbridge.app "$new"
  pkill -x Drawbridge || true; sleep 1
  if [ -d "$app" ]; then mv "$app" "$old"; fi
  mv "$new" "$app"
  [ "$before" = "$(known "$app")" ] || forget
  start || { echo "the new version did not stay open"; exit 1; }
  if [ -d "$old" ]; then mv "$old" "$new"; fi
  proven=yes
  echo "installed and running"
fi
