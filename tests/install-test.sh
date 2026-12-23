#!/usr/bin/env bash
# Tries the install in tools/build-here.sh with pretend commands, in a folder of its own: whatever goes wrong, the version that worked is there again and
# runs. Run by tools/check.sh; needs no Mac. Never part of the app.
set -u
cd "$(dirname "$0")/.."
script=tools/build-here.sh; [ -e $script ] || script=tools/build.sh
base=$(mktemp -d); trap 'rm -rf "${base:?}"' EXIT
mkdir "$base/bin"; n=0; failures=0
pretend() { printf '#!/usr/bin/env bash\n%s\n' "$2" > "$base/bin/$1"; chmod +x "$base/bin/$1"; }
pretend ditto    '[ ! -e "$T/no-ditto" ] && cp -R "$1" "$2"'
pretend codesign '[ -d "${!#}" ] && echo "designated => $(cat "${!#}/id")"'
pretend tccutil  'echo asked >> "$T/allow"; [ ! -e "$T/no-tccutil" ]'
# As in macOS: an app that still runs is only brought to the front, whatever stands in its place by now.
pretend open     'grep -qx no "$T/runs" || exit 0; if [ -e "$1/bad" ] || [ ! -e "$1/whole" ]; then echo no; else cat "$1/id"; fi > "$T/runs"'
pretend pgrep    '! grep -qx no "$T/runs"'
pretend pkill    'echo no > "$T/runs"'
# Stopped by a signal, before anything has moved (it waits 1 second there) or after (3 seconds).
pretend sleep    '[ ! -e "$T/killed-$1" ] || { rm "$T/killed-$1"; kill -TERM "$PPID"; }'
pretend mv       'if [ -e "$T/no-mv-new" ] && [[ "$1" == *.new ]]; then exit 1; fi; if [ -e "$T/no-mv-app" ] && [[ "$2" == *.old ]]; then exit 1; fi; /usr/bin/env -i PATH=/usr/bin:/bin mv "$@"'
pretend rm       'if [ -e "$T/no-rm" ] && [[ "$*" == *.new* ]] && [ -e "$2" ]; then exit 1; fi; /usr/bin/env -i PATH=/usr/bin:/bin rm "$@"'
app() { mkdir -p "$1"; echo "$2" > "$1/id"; touch "$1/whole"; [ -z "${3:-}" ] || touch "$1/$3"; }
# what it is called; there before; new; what goes wrong; must run afterwards; whether his Allow is forgotten. LEFT: one that still waits from an earlier install
try() {
  n=$((n+1)); export T="$base/$n"; local apps="$T/Applications" runs
  mkdir -p "$apps"; echo no > "$T/runs"; touch "$T/allow"
  [ -z "$2" ] || { app "$apps/Drawbridge.app" "$2" "${NOW:-}"; echo "$2" > "$T/runs"; }
  [ -z "${LEFT:-}" ] || app "$apps/.Drawbridge.old" "$LEFT"
  app "$T/.build/Drawbridge.app" "$3" "$([ "$4" != bad ] || echo bad)"
  [ -z "$4" ] || touch "$T/$4"
  [ -z "${LOCK:-}" ] || { mkdir "$apps/.Drawbridge.lock"; echo "$LOCK" > "$apps/.Drawbridge.lock/pid"; }
  { echo 'set -euo pipefail; mode=install'; sed -n '/^if \[ "\$mode" = install/,$p' $script; } | sed "s|/Applications|$apps|g" > "$T/install.sh"
  (cd "$T" && PATH="$base/bin:$PATH" bash install.sh > said 2>&1) 2>/dev/null
  runs=$(cat "$T/runs")
  if [ "$runs" != "$5" ] || { [ "$5" != no ] && [ "$(cat "$apps/Drawbridge.app/id" 2>&1)" != "$5" ]; } || [ -e "$apps/.Drawbridge.old" ] || [ -n "$(find "$apps"/Drawbridge.app/* -type d 2>/dev/null)" ] || { [ -e "$apps/.Drawbridge.lock" ] && [ "$4" != no-rm ] && [ "${LOCK:-}" != $$ ]; } || [ "$([ -s "$T/allow" ] && echo forgotten || echo kept)" != "$6" ]; then
    failures=$((failures+1)); echo "FAILED: $1: $runs runs"; sed 's/^/   /' "$T/said"; ls -A "$apps" | sed 's/^/   /'
  fi
}
try "a new build"                       old  new  ""         new forgotten
try "the same certificate"              cert cert ""         cert kept
try "the first one ever"                ""   new  ""         new forgotten
try "the first one ever does not start" ""   new  bad        no  forgotten
try "the new one does not start"        old  new  bad        old forgotten
try "the copy fails"                    old  new  no-ditto   old kept
try "the old one can't be moved"        old  new  no-mv-app  old kept
try "the new one can't be moved"        old  new  no-mv-new  old forgotten
try "stopped before anything moved"     old  new  killed-1   old kept
try "stopped while the new one opens"   old  new  killed-3   old forgotten
try "macOS keeps the old answer"        old  new  no-tccutil new forgotten
try "nothing can be deleted"            old  new  no-rm      new forgotten
LEFT=good NOW=bad try "one still waits, and what stands there is broken; the new one too" unproven new bad good forgotten
LEFT=good NOW=bad try "one still waits, and the new one is fine" unproven new "" new forgotten
LEFT=good NOW=bad try "one still waits, and the copy fails" unproven new no-ditto good forgotten
# Two at once: the second leaves everything alone. A lock whose install is long dead doesn't count.
export LOCK=$$;    try "another install is running" old new "" old kept
export LOCK=99999999; try "a lock left behind"      old new "" new forgotten
unset LOCK
grep -q "NOT DONE" "$base/11/said" || { failures=$((failures+1)); echo "FAILED: it says when macOS keeps the old answer"; }
[ $failures = 0 ] && echo "the install holds, $n ways"
exit $failures
