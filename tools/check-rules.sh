#!/usr/bin/env bash
# Refuses the code if it or its permissions break a rule of SAFETY.md. Runs before James's own builds, before every merge, and on GitHub.
# It catches slips, not a determined cheat: a change to the app is still read by a person or a second model.
# An argument names another copy of the project to check (for check-rules-test.sh).
set -u
cd "${1:-$(dirname "$0")/..}" || exit 1
bad=0
fail() { echo "RULE BROKEN: $*"; bad=1; }
# "print (x)" is the same call as "print(x)", so spaces before a bracket don't count.
refuse() { local f hits; for f in $3; do hits=$(sed -E 's/([A-Za-z0-9_])[[:space:]]+\(/\1(/g' "$f" | grep -nE "$2") && fail "$1, in $f:"$'\n'"$hits"; done; }
grep -qP x <<<x 2>/dev/null || { echo "This check needs GNU grep and sed: Linux, or on a Mac \`brew install grep gnu-sed\` with both first in PATH."; exit 1; }
code='app/Sources/*.swift'

# 1. Only Apple's own basic libraries, no outside code. Carbon only for the named keys, in their own file.
while IFS=: read -r file name; do
  case "$name" in AppKit|Foundation|CoreGraphics) ;; Carbon.HIToolbox) [ "$file" = app/Sources/Keys.swift ] || fail "imports $name in $file" ;; *) fail "imports $name" ;; esac
done < <(grep -HoP '\bimport\s+((class|struct|func|enum|protocol|var|let|typealias)\s+)?\K[\w.]+' app/Sources/*.swift tests/*.swift | sort -u)
[ -z "$(find app -name '*.a' -o -name '*.dylib' -o -name '*.framework' -o -name 'Package.swift' -o -name '*.o')" ] || fail "outside code in app/"

# 2. The internet, other programs, scripts. The tests run outside the sandbox, so they are held to this too.
refuse "internet, programs or scripts" 'URLSession|URLRequest|NWConnection|CFSocket|CFStream|InputStream|OutputStream|getaddrinfo|socket\(|WebKit|WKWebView|Process\(|posix_spawn|system\(|popen|dlopen|dlsym|NSAppleScript|OSAScript|NSUserScriptTask|NSUserAppleScriptTask|ScriptingBridge|SBApplication|\.open\(|openApplication|LSOpen|launchApplication|NSClassFromString|NSSelectorFromString|perform\(|@_silgen_name' "$code tests/*.swift"
# They get no further than the panel itself: no files, settings, other apps or real clicks, and nothing said to Safari. One line writes the picture.
refuse "a test does more than look at the panel" 'FileManager|FileHandle|UserDefaults|NSWorkspace|NSPasteboard|NSAppleEvent|Safari\.[a-z]|Bridge\(|PanelWidth|Favourite\.save|contentsOf|removeItem|\.post\(|CGEventPost|CGWarp|HotKey' 'tests/*.swift'
grep -nE '\.write\(' tests/*.swift | grep -vE '^tests/picture\.swift:[0-9]+: +try! map\.representation\(using: \.png, properties: \[:\]\)!\.write\(to: URL\(fileURLWithPath: CommandLine\.arguments\[1\] \+ \(dark \? "/dark\.png" : "/light\.png"\)\)\)$' && fail "a test writes something else than the picture"
# Addresses only as entries of the favourites list, one to a line.
grep -nE '[a-z]+://' app/Sources/*.swift tests/*.swift | grep -vE '^app/Sources/Favourites\.swift:[0-9]+: {8}Favourite\("[^"]*", "https://[^" ]+"\),$|^tests/' && fail "an address outside the favourites list"
grep -qE '^    private init\(_ name: String, _ address: String\)' app/Sources/Favourites.swift || fail "a favourite can be made elsewhere"
# 3. Files, settings, logs, clipboard, keyboard, screen, other apps' windows.
refuse "files, logs, clipboard, keyboard or screen" 'FileManager|FileHandle|FileWrapper|\bp?writev?\(|\bfwrite|\bfprintf|\bcreat\(|\bopenat\(|O_CREAT|O_WRONLY|O_RDWR|\bDarwin\b|DistributedNotification|CFNotification|\.write\(|contentsOf|fopen|CFPreferences|NSPasteboard|NSKeyedArchiver|NSSharing|CGEvent|EventTypeMask\.any|\[\.any|\.any\b|keyDown|keyUp|flagsChanged|AXUIElement|CGWindowListCreateImage|CGDisplay|ScreenCaptureKit|kCGWindowName|SecItem|NSLog|os_log|Logger\(|print\(|debugPrint|dump\(|fputs|\bputs\(|fatalError|preconditionFailure|assertionFailure|NSException' "$code"
# Two things are saved, each under one name, in its own file: his list of favourites, and the width he pulled the panel to.
grep -n 'UserDefaults' app/Sources/*.swift | grep -vE '^app/Sources/Favourites\.swift:[0-9]+: +(guard let list = UserDefaults\.standard\.array\(forKey: key\) else \{ return packed \}$|UserDefaults\.standard\.set\(list\.map \{ \["name": \$0\.name, "address": \$0\.address\] \}, forKey: key\)$)' \
  | grep -vE '^app/Sources/PanelWidth\.swift:[0-9]+: +(guard let width = UserDefaults\.standard\.object\(forKey: key\) as\? Double, width\.isFinite else \{ return nil \}$|UserDefaults\.standard\.set\(width\.map \{ Double\(\$0\) \}, forKey: key\)$)' && fail "something else is saved"
# The keyboard: the panel never takes it, nothing can be typed into, and the pointer watch sees the pointer only.
refuse "takes the keyboard" 'NSAlert|runModal|NSOpenPanel|NSSavePanel|NSPopover|NSWindow\(|makeKey|becomeKey|becomesKey|performKeyEquivalent|makeFirstResponder|activate\(|isEditable|NSTextView|NSTextInput|NSSearchField|NSSecureTextField|NSComboBox|interpretKeyEvents|\bcharacters\b|addLocalMonitor|NSTextField\((frame|string|\))' "$code"
grep -hE 'canBecome(Key|Main)' $code | grep -vxE '    override var canBecome(Key|Main): Bool \{ false \}' && fail "the panel could take the keyboard"
grep -hE 'EventTypeMask|addGlobalMonitor' $code | grep -vxE ' +let events: NSEvent\.EventTypeMask = \[\.mouseMoved, \.leftMouseDown, \.rightMouseDown, \.leftMouseUp\]| +if let outside = NSEvent\.addGlobalMonitorForEvents\(matching: events, handler: \{ \[weak self\] event in' && fail "watches more than the pointer"
grep -hoE '\w*\(rawValue: [^)]*\)' $code | grep -vxF 'Key(rawValue: id.id)' && fail "something made from a number: name it"
# Named keys: four, in one file, given to macOS in one place.
refuse "keys outside Keys.swift" 'HotKey|kVK_|EventHandler|EventTypeSpec|EventTarget|kEvent' "$(ls app/Sources/*.swift | grep -vx 'app/Sources/Keys.swift')"
grep -hoE 'kVK_\w+' app/Sources/Keys.swift | grep -vxE 'kVK_(DownArrow|UpArrow|Return|Escape)' && fail "another key"
grep -hoE '\bkEvent\w+|Get\w*EventTarget|Get\w*EventMonitor\w*' app/Sources/Keys.swift | grep -vxE 'kEventHotKeyPressed|kEventHotKeyReleased|kEventClassKeyboard|kEventParamDirectObject|GetApplicationEventTarget' && fail "another way to hear keys"
# NSWorkspace can open things: only these three uses.
grep -nE 'NSWorkspace\.shared' app/Sources/*.swift | grep -vE 'NSWorkspace\.shared\.(notificationCenter|frontmostApplication|accessibilityDisplayShouldReduceMotion)\b' && fail "another use of NSWorkspace"

# 4. Apple events only in Safari.swift, and only the codes on this list (page text is ctxt, source conT).
others=$(ls app/Sources/*.swift | grep -vx 'app/Sources/Safari.swift')
refuse "Apple events outside Safari.swift" 'NSAppleEventDescriptor|sendEvent|AESend|AECreate|\baeDesc\b' "$others"
allowed='||----|abso|all |bTab|cTab|clos|core|cwin|data|errn|form|from|getd|ID  |indx|list|obj |pURL|pidx|pnam|prop|seld|setd|want|com.apple.Safari|'
plain=$(grep -vE '^\s*//' app/Sources/Safari.swift)
# Every text in the file, whole: a code can't hide in a longer one or be put together from pieces.
while IFS= read -r c; do
  [[ "$allowed" == *"|$c|"* ]] || fail "text '$c' in Safari.swift is not on the list"
done < <(grep -oP '"\K[^"]*(?="[^"]*(?:"[^"]*"[^"]*)*$)' <<<"$plain" | sort -u)
grep -qE '"{3}|#"' <<<"$plain" && fail "a text over several lines, or a raw one, in Safari.swift"
grep -q 'precondition(text.utf8.count == 4)' <<<"$plain" || fail "a code need not have four letters"
grep -nE '0x[0-9A-Fa-f_]+|OSType\([0-9]|\bkAE[A-Z]\w*|\bkey[A-Z]\w+|\bp[A-Z]\w+' <<<"$(sed 's/"[^"]*"//g' <<<"$plain")" && fail "a code written as a number or by its Apple name: use code(\"…\")"

# Addresses are read in two places (cut down to the site at once; made a favourite when James presses +), set in one (a favourite).
count() { grep -oF -- "$1" <<<"$plain" | wc -l; }
grep -q 'strings(answer).map(SiteName.of)' <<<"$plain" && grep -q 'NSAppleEventDescriptor(string: favourite.address)' <<<"$plain" \
  && grep -q 'Favourite.page(title: title.stringValue ?? "", address: address.stringValue ?? "")' <<<"$plain" \
  && [ "$(count '"pURL"')" = 3 ] && [ "$(count 'address.stringValue')" = 1 ] && [ "$(count 'strings(answer)')" = 1 ] && [ "$(count '(string:')" = 1 ] || fail "addresses are used in another way than SAFETY.md allows"
# A favourite is a plain https address, made only in its own file.
grep -E 'Favourite\(' app/Sources/Favourites.swift | grep -vxF '        return Favourite(title.isEmpty ? SiteName.of(address) : String(title.prefix(120)), clean)' | grep -vE '^ {8}Favourite\("[^"\\]*", "https://[^" \\]+"\),$' && fail "a favourite that is not a plain https address"
refuse "a favourite made outside its file" '\bFavourite(\(|\.init\()|extension Favourite\b' "$(grep -v Favourites.swift <<<"$others")"
grep -q 'parts.scheme == "https"' app/Sources/Favourites.swift || fail "a favourite need not be https"
grep -rnE 'Safari\.page\(|\baddPage\(\)' $others | grep -vE 'let page = Safari\.page\(window: id, pid: pid\)$|wantsPage = \{ \[weak self\] in self\?\.addPage\(\) \}$|private func addPage\(\) \{$' && fail "a page's address is asked for without James pressing +"
# And each of these is used exactly as often as it is today: a new use is a new decision.
times() { [ "$(grep -hoE "$1" app/Sources/*.swift | wc -l)" = "$2" ] || fail "'$1' is used in another number of places than $2"; }
times 'Favourite\.page\b' 1; times 'Favourite\.save\b' 2; times 'Safari\.page\b' 1; times '\bpage\(' 5; times '\baddPage\b' 2; times 'wantsPage\b' 3; times 'UserDefaults' 4; times '\bvisit\(' 4
# A tab is closed only when James clicks its x or uses the middle button on it; the keys are named in one place.
[ "$(count '"clos"')" = 1 ] || fail "closes something else"
times 'Safari\.close\b' 1; times '\bclose\(' 4; times '\bclosed\?\(' 1; times '\.closed\b' 1; times 'closes: true' 1; times 'closes: press\.closes' 1; times '\bcloses: ' 4
times 'RegisterEventHotKey' 1; times 'InstallEventHandler' 1; times 'keys\.name\b' 1; times 'PanelWidth\.save\b' 1; times 'PanelWidth\.saved\b' 1
[ -z "$(find app/Icons -type f -exec file -b {} + | grep -v '^PNG image data, 64 x 64, 8-bit/color RGBA, non-interlaced$')" ] || fail "app/Icons holds something else than 64 x 64 pictures"

# 5. Exactly these permissions, and switched on.
python3 -I - app/Drawbridge.entitlements <<'PY' || fail "permissions"
import plistlib, sys
want = {"com.apple.security.app-sandbox": True, "com.apple.security.automation.apple-events": True,
        "com.apple.security.temporary-exception.apple-events": ["com.apple.Safari"]}
got = plistlib.load(open(sys.argv[1], "rb"))
if got != want: print("permissions are:", got); sys.exit(1)
PY

# 6. The parts that hold a promise of SAFETY.md by themselves. Each is known by a number made from its text, so that no slip in them goes
# unnoticed. Changed one on purpose? Hold it against SAFETY.md, have a fresh model read it, then put its new number here.
pin() { # file, words in its first line, number
  local new; new=$(awk -v s="$2" '!on && index($0, s) { on = 1; match($0, /^ */); end = substr($0, 1, RLENGTH) "}" } on { print } on && $0 == end { exit }' "app/Sources/$1" | md5sum | cut -c1-8)
  [ "$new" = "$3" ] || fail "changed, and it holds a promise: '$2' in $1 (its number is now $new)"
}
pin Keys.swift        'fileprivate var code' 9db352fe
pin Keys.swift        'func name(' 8e8844e1
pin Bridge.swift      'private func sleep()' 20bbf1e8
pin Bridge.swift      'private func forgetTabs()' 63db28c9
pin Bridge.swift      'private func nameKeys()' 49ec383d
pin Bridge.swift      'func endCall()' 9180e683
pin Bridge.swift      'private func beat()' 79f01104
pin Bridge.swift      'private func press(' 105bc2f0
pin Bridge.swift      'private func close(' 3be2f6ab
pin Safari.swift      'static func close(' 7805a567
pin Safari.swift      'static func page(' 2af8698c
pin Safari.swift      'static func visit(' 7135ee5d
pin Safari.swift      'private static func sites(' 7cff02c2
pin Rules.swift       'static func sure(' 8be50947
pin Favourites.swift  'static func page(' 45f89b21
pin TabList.swift     'fileprivate func click(' cf52e268
pin TabList.swift     'func forget()' a7cf35d9
pin TabList.swift     'override func mouseUp(' 3127a99e
[ $bad = 0 ] && echo "rules kept"
exit $bad
