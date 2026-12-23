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
code='app/Sources/*.swift app/Extension/*.swift'

# 1. Only Apple's own basic libraries, no outside code. Carbon only for the named keys, SafariServices only for the extension, each in its own file.
while IFS=: read -r file name; do
  case "$name" in AppKit|Foundation|CoreGraphics) ;; Carbon.HIToolbox) [ "$file" = app/Sources/Keys.swift ] || fail "imports $name in $file" ;;
    SafariServices) [[ "$file" =~ ^app/(Sources/Sound|Extension/Messenger)\.swift$ ]] || fail "imports $name in $file" ;; *) fail "imports $name" ;; esac
done < <(grep -HoP '\bimport\s+((class|struct|func|enum|protocol|var|let|typealias)\s+)?\K[\w.]+' app/Sources/*.swift app/Extension/*.swift tests/*.swift | sort -u)
[ -z "$(find app -name '*.a' -o -name '*.dylib' -o -name '*.framework' -o -name 'Package.swift' -o -name '*.o')" ] || fail "outside code in app/"

# 2. The internet, other programs, scripts. The tests run outside the sandbox, so they are held to this too.
refuse "internet, programs or scripts" 'URLSession|URLRequest|NWConnection|CFSocket|CFStream|InputStream|OutputStream|getaddrinfo|socket\(|WebKit|WKWebView|Process\(|posix_spawn|system\(|popen|dlopen|dlsym|NSAppleScript|OSAScript|NSUserScriptTask|NSUserAppleScriptTask|ScriptingBridge|SBApplication|\.open\(|openApplication|LSOpen|launchApplication|NSClassFromString|NSSelectorFromString|perform\(|@_silgen_name' "$code tests/*.swift"
# They get no further than the panel itself: no files, settings, other apps or real clicks, and nothing said to Safari. One line writes the picture.
refuse "a test does more than look at the panel" 'FileManager|FileHandle|UserDefaults|NSWorkspace|NSPasteboard|NSAppleEvent|Safari\.[a-z]|Bridge\(|PanelWidth|Choices|Favourite\.save|contentsOf|removeItem|\.post\(|CGEventPost|CGWarp|HotKey|fopen|\bopen\(|openat|creat\(|O_CREAT|unlink|rename\(|\bremove\(([^a]|a[^t])|truncate|mkdir|saveFrame|Archiver|toFile|symlink|fwrite|writev|FileWrapper|createFile|createDirectory|CGImageDestination|CGDataConsumer|\bDarwin\b' 'tests/*.swift'
for f in tests/*.swift; do
  sed -E 's|^[[:space:]]*//.*||; s/([A-Za-z0-9_])[[:space:]]+\(/\1(/g' "$f" | grep -nE '\bwrite\b' | grep -vE '^[0-9]+: +try! png\(back\)\.write\(to: URL\(fileURLWithPath: CommandLine\.arguments\[1\] \+ \(dark \? "/dark(-gear)?\.png" : "/light(-gear)?\.png"\)\)\)$' \
    && fail "a test writes something else than the pictures, in $f"
done
# Addresses only as entries of the favourites list, one to a line.
grep -nE '[a-z]+://' app/Sources/*.swift tests/*.swift | grep -vE '^app/Sources/Favourites\.swift:[0-9]+: {8}Favourite\("[^"]*", "https://[^" ]+"\),$|^tests/' && fail "an address outside the favourites list"
grep -qE '^    private init\(_ name: String, _ address: String\)' app/Sources/Favourites.swift || fail "a favourite can be made elsewhere"
# 3. Files, settings, logs, clipboard, keyboard, screen, other apps' windows.
refuse "files, logs, clipboard, keyboard or screen" 'FileManager|FileHandle|FileWrapper|\bp?writev?\(|\bfwrite|\bfprintf|\bcreat\(|\bopenat\(|O_CREAT|O_WRONLY|O_RDWR|\bDarwin\b|DistributedNotification|CFNotification|\.write\(|contentsOf|fopen|CFPreferences|NSPasteboard|NSKeyedArchiver|NSSharing|CGEvent|EventTypeMask\.any|\[\.any|\.any\b|keyDown|keyUp|flagsChanged|AXUIElement|CGWindowListCreateImage|CGDisplay|ScreenCaptureKit|kCGWindowName|SecItem|[aA]utosave|saveFrame|Archiver|\bmkdir|toFile|RestorableState|NSUserActivity|NSUbiquitous|CGDataConsumer|CGImageDestination|HTTPCookie|URLCredential|URLCache|sqlite|NSPersistent|CSSearchable|NSLog|os_log|Logger\(|print\(|debugPrint|dump\(|fputs|\bputs\(|fatalError|preconditionFailure|assertionFailure|NSException' "$code"
# Four things are saved: his list of favourites and the width he pulled the panel to, each in its own file; how loud the clicks are and where the speaker
# stands, both in Choices.swift, which is held whole (6).
grep -n 'UserDefaults' app/Sources/*.swift | grep -vE '^app/Sources/Favourites\.swift:[0-9]+: +(guard let list = UserDefaults\.standard\.array\(forKey: key\) else \{ return packed \}$|UserDefaults\.standard\.set\(list\.map \{ \["name": \$0\.name, "address": \$0\.address\] \}, forKey: key\)$)' \
  | grep -vE '^app/Sources/PanelWidth\.swift:[0-9]+: +(guard let width = UserDefaults\.standard\.object\(forKey: key\) as\? Double, width\.isFinite else \{ return nil \}$|UserDefaults\.standard\.set\(width\.map \{ Double\(\$0\) \}, forKey: key\)$)' | grep -v '^app/Sources/Choices\.swift:' && fail "something else is saved"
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
times 'Favourite\.page\b' 1; times 'Favourite\.save\b' 2; times 'Safari\.page\b' 1; times '\bpage\(' 5; times '\baddPage\b' 2; times 'wantsPage\b' 3; times 'UserDefaults' 8; times '\bvisit\(' 4
# A tab is closed only when James clicks its x or uses the middle button on it; the keys are named in one place.
[ "$(count '"clos"')" = 1 ] || fail "closes something else"
times 'Safari\.close\b' 1; times '\bclose\(' 4; times '\bclosed\?\(' 1; times '\.closed\b' 1; times '\.close\)' 2; times 'part: press\.part' 1; times 'part: \.' 1
# A tab is muted only when he clicks its speaker.
times 'sound\.mute\b' 1; times '\bmute\(' 2; times '\bturned\?\(' 1; times '\.turned\b' 1; times '\bturn\(' 6
times 'RegisterEventHotKey' 1; times 'InstallEventHandler' 1; times 'keys\.name\b' 1; times 'PanelWidth\.save\b' 1; times 'PanelWidth\.saved\b' 1
times '\.loudened\b' 2; times '\.placed\b' 2; times '\bdone\?\(' 3; times '\bclicked\?\(' 4; times 'Choices\.' 4; times 'Choices\.save\(' 2
[ -z "$(find app/Icons -type f -exec file -b {} + | grep -v '^PNG image data, 64 x 64, 8-bit/color RGBA, non-interlaced$')" ] || fail "app/Icons holds something else than 64 x 64 pictures"

# 5. Exactly these permissions, and switched on. The half in Safari (app/Extension): four files, no website, no button, and not a word it doesn't need.
python3 -I - <<'PY' || fail "permissions"
import json, os, plistlib, re, sys
wrong, load = [], lambda path: plistlib.load(open(path, "rb"))
sealed, mailbox, right = {"com.apple.security.app-sandbox": True}, ["com.james.drawbridge.mailbox"], "com.apple.security.temporary-exception.mach-"
if load("app/Drawbridge.entitlements") != {**sealed, right + "register.global-name": mailbox, "com.apple.security.automation.apple-events": True,
        "com.apple.security.temporary-exception.apple-events": ["com.apple.Safari"]}: wrong.append("the app's")
if load("app/Extension/Extension.entitlements") != {**sealed, right + "lookup.global-name": mailbox}: wrong.append("the extension's")
if sorted(os.listdir("app/Extension")) != ["Extension.entitlements", "Info.plist", "Messenger.swift", "background.js", "manifest.json"]: wrong.append("other files in app/Extension")
manifest = json.load(open("app/Extension/manifest.json"))
if {key: value for key, value in manifest.items() if key not in ("name", "version", "description")} != {"manifest_version": 2, "permissions": ["nativeMessaging"],
        "background": {"scripts": ["background.js"], "persistent": True},
        "content_security_policy": "default-src 'none'; script-src 'self'"}: wrong.append("the manifest: it may ask for nothing but to talk to the app")
if load("app/Extension/Info.plist")["NSExtension"] != {"NSExtensionPointIdentifier": "com.apple.Safari.web-extension", "NSExtensionPrincipalClass": "DrawbridgeSound.Messenger"}: wrong.append("the extension's kind")
script = re.sub(r"^\s*//[^\n]*$|/\*\*.*?\*/", "", open("app/Extension/background.js").read(), flags=re.M | re.S)
used = set(re.findall(r"\bbrowser\b(?:\.\w+)*", script))
if used != {"browser.windows.getLastFocused", "browser.tabs.update", "browser.runtime.connectNative", "browser.runtime.sendNativeMessage"}: wrong.append(f"what it asks of Safari: {sorted(used)}")
if found := re.findall(r"title|\burl|favIcon|\bchrome\b|globalThis|\bwindow\b|\bself\b|fetch|XMLHttp|Socket|Beacon|\bimport|\beval\b|Function|document|navigator|https?:|\[[\"'`]"
        r"|\bnew (?!Promise)|\bImage|\bAudio\b|EventSource|Worker|Storage|indexedDB|\bcaches\b", script): wrong.append(f"words it has no use for: {found}")
if script.count("tabs.update(") != 1 or "{ muted: userInfo.muted === true }" not in script: wrong.append("it changes something else than the sound")
if wrong: print("not as SAFETY.md says:", "; ".join(wrong)); sys.exit(1)
PY
refuse "the extension does more than pass on numbers" 'UserDefaults|NSWorkspace|NSEvent|NSAppleEventDescriptor|NSScreen|://' 'app/Extension/*.swift'
# What the app asks of Safari's extension library, and the mailbox: each in one place. The library could also hand out pages.
grep -hoE 'SFSafari\w+(\.\w+)?|SFExtension\w+' $code | sort | uniq -c | awk '{ print $1, $2 }' | diff - <(printf '%s\n' '2 SFExtensionMessageKey' '1 SFSafariApplication.dispatchMessage' '1 SFSafariApplication.showPreferencesForExtension' '1 SFSafariExtensionManager.getStateOfSafariExtension') >/dev/null \
  || fail "another use of Safari's extension library"
refuse "a mailbox elsewhere" 'CFMessagePort|CFNotificationCenter|NSXPC|xpc_|bootstrap_|shm_open|application-groups|containerURL|suiteName' "$(ls app/Sources/*.swift | grep -vx 'app/Sources/Sound.swift')"
times 'CFMessagePortCreateLocal' 1; [ "$(grep -c 'CFMessagePortCreateRemote\|CFMessagePortSendRequest' app/Extension/Messenger.swift)" = 2 ] || fail "the mailbox is used in another way"
[ "$(find app/Sounds -type f | sort | tr '\n' ' ')" = "app/Sounds/mute.wav app/Sounds/unmute.wav " ] && [ "$(file -b app/Sounds/*.wav | grep -c 'WAVE audio, Microsoft PCM, 16 bit, mono 44100 Hz')" = 2 ] || fail "app/Sounds holds something else than the two sounds"

# 6. The parts that hold a promise of SAFETY.md by themselves. Each is known by a number made from its text, so that no slip in them goes
# unnoticed. Changed one on purpose? Hold it against SAFETY.md, have a fresh model read it, then put its new number here.
pin() { # file, words in its first line, number
  local new; new=$(cd app/Sources && awk -v s="$2" '!on && index($0, s) { on = 1; match($0, /^ */); end = substr($0, 1, RLENGTH) "}" } on { print } on && $0 == end { exit }' "$1" | md5sum | cut -c1-8)
  [ "$new" = "$3" ] || fail "changed, and it holds a promise: '$2' in $1 (its number is now $new)"
}
pin Keys.swift        'fileprivate var code' 9db352fe
pin Keys.swift        'func name(' 8e8844e1
pin Bridge.swift      'private func sleep()' 20bbf1e8
pin Bridge.swift      'private func forgetTabs()' b3e18d29
pin Bridge.swift      'private func nameKeys()' 8e69c267
pin Bridge.swift      'func endCall()' 9180e683
pin Bridge.swift      'private func beat()' d7ca290e
pin Bridge.swift      'private func press(' 105bc2f0
pin Bridge.swift      'private func close(' 3be2f6ab
pin Safari.swift      'static func close(' 7805a567
pin Safari.swift      'static func page(' 2af8698c
pin Safari.swift      'static func visit(' 7135ee5d
pin Safari.swift      'private static func sites(' 7cff02c2
pin Rules.swift       'static func sure(' 8be50947
pin Favourites.swift  'static func page(' 45f89b21
pin TabList.swift     'fileprivate func click(' 2a121d8c
pin TabList.swift     'func forget()' a7cf35d9
pin TabList.swift     'override func mouseUp(' 81d3f864
pin TabList.swift     'private func turn(' 2fc04f9b
pin Bridge.swift      'private func turn(' 22237ba3
pin Bridge.swift      'private func hear(' 7e4e9b78
pin Bridge.swift      'private func askSound(' 12beaa6c
pin Bridge.swift      'private func look(' adbdf003
pin Bridge.swift      'private func come(' 761a94aa
pin Icons.swift       'static func forget()' 90c567b2
# These hold promises with every line: the way to the extension, and all of its half.
whole() { [ "$(md5sum < "$1" | cut -c1-8)" = "$2" ] || fail "changed, and it holds a promise: all of $1 (its number is now $(md5sum < "$1" | cut -c1-8))"; }
whole app/Extension/background.js 65dd7005
whole app/Extension/Messenger.swift fe1ce442
whole app/Sources/Sound.swift 5e9d1e93
whole app/Sources/Choices.swift bce48119
whole app/Sources/SoundReport.swift fb247825
[ $bad = 0 ] && echo "rules kept"
exit $bad
