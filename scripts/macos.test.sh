#!/usr/bin/env zsh

set -uo pipefail

REPO="${0:A:h:h}"

pass=0 fail=0
ok()  { print "  ok   $1"; (( pass++ )); }
bad() { print "  FAIL $1"; (( fail++ )); }
check() { if eval "$2"; then ok "$1"; else bad "$1"; fi }

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/bin"

# Stub defaults: a key per file under $STATE, writes logged to $WRITES. Like the real tool,
# -currentHost is only accepted before the verb and -bool only accepts true or false.
cat > "$work/bin/defaults" <<'STUB'
#!/bin/sh
host=all
if [ "$1" = -currentHost ]; then host=host; shift; fi
verb=$1 dom=$2 key=$3
file="$STATE/$host.$dom.$key"
case $verb in
  read) [ -f "$file" ] && cat "$file" || exit 1 ;;
  write)
    flag=$4 val=$5
    if [ "$flag" = -bool ]; then
      case $val in true) val=1 ;; false) val=0 ;; *) echo "Could not parse: $val" >&2; exit 1 ;; esac
    fi
    echo "$host $dom $key $flag $5" >> "$WRITES"
    echo "$val" > "$file" ;;
  *) echo "Unknown verb: $verb" >&2; exit 1 ;;
esac
STUB
cat > "$work/bin/killall" <<'STUB'
#!/bin/sh
echo "$@" >> "$RESTARTS"
STUB
chmod +x "$work/bin/"*

reset_state() { rm -rf "$work/state"; mkdir -p "$work/state"; : > "$work/writes"; : > "$work/restarts"; }
run() {
  STATE="$work/state" WRITES="$work/writes" RESTARTS="$work/restarts" PATH="$work/bin:$PATH" \
    MACOS_TABLE="$work/table" MACOS_FORCE="$1" zsh "$REPO/scripts/macos.sh" 2>&1
}
writes() { wc -l < "$work/writes" | tr -d ' '; }

cat > "$work/table" <<'TABLE'
# domain|key|type|value
-g|KeyRepeat|int|2
-g|ApplePressAndHoldEnabled|bool|0
-g|com.apple.trackpad.scaling|float|0.875
com.apple.finder|ShowPathbar|bool|1
-currentHost com.apple.controlcenter|BatteryShowPercentage|bool|1
com.knollsoft.Rectangle|launchOnLogin|bool|1
TABLE

print "show: reports differing rows and writes nothing"
reset_state
out=$(run 0)
check "lists a differing row" '[[ $out == *"KeyRepeat: (unset) -> 2"* ]]'
check "prints the count" '[[ $out == *"6 rows, 6 to change"* ]]'
check "writes nothing" '[[ $(writes) == 0 ]]'
check "restarts nothing" '[[ ! -s $work/restarts ]]'
out=$(run yes)
check "FORCE other than 1 still only shows" '[[ $(writes) == 0 ]]'

print "\napply: writes only the rows that differ"
reset_state
print 2 > "$work/state/all.-g.KeyRepeat"
print 0.875 > "$work/state/all.-g.com.apple.trackpad.scaling"
print 1 > "$work/state/all.com.knollsoft.Rectangle.launchOnLogin"
out=$(run 1)
check "writes the 3 differing rows" '[[ $(writes) == 3 ]]'
check "skips rows that already match" '! grep -q "KeyRepeat\|trackpad.scaling\|launchOnLogin" "$work/writes"'
check "reports the write count" '[[ $out == *"6 rows, 3 to change, 3 written"* ]]'

print "\nsecond apply: writes nothing"
: > "$work/writes"
out=$(run 1)
check "no writes" '[[ $(writes) == 0 ]]'
check "reports 0 to change" '[[ $out == *"6 rows, 0 to change, 0 written"* ]]'

print "\nvalue forms"
reset_state
run 1 > /dev/null
check "bool 0 is written as false" 'grep -q "ApplePressAndHoldEnabled -bool false" "$work/writes"'
check "bool 1 is written as true" 'grep -q "ShowPathbar -bool true" "$work/writes"'
check "no bool is written as 1 or 0" '! grep -q -- "-bool [01]$" "$work/writes"'
check "-currentHost goes before the verb" 'grep -q "^host com.apple.controlcenter BatteryShowPercentage" "$work/writes"'
out=$(run 0)
check "stored bool reads back equal" '[[ $out == *"6 rows, 0 to change"* ]]'
print 0.8750 > "$work/state/all.-g.com.apple.trackpad.scaling"
out=$(run 0)
check "float compares by number" '[[ $out == *"6 rows, 0 to change"* ]]'

print "\nrestarts: only a changed Dock or Finder row"
cat > "$work/table" <<'TABLE'
com.apple.dock|autohide|bool|1
com.apple.finder|ShowPathbar|bool|1
-g|KeyRepeat|int|2
TABLE
reset_state
print 1 > "$work/state/all.com.apple.dock.autohide"
run 1 > /dev/null
check "Finder row changed: Finder restarts" '[[ $(<"$work/restarts") == Finder ]]'
reset_state
print 1 > "$work/state/all.com.apple.finder.ShowPathbar"
run 1 > /dev/null
check "Dock row changed: Dock restarts" '[[ $(<"$work/restarts") == Dock ]]'
run 1 > /dev/null
check "nothing changed: no restart" '[[ $(wc -l < "$work/restarts" | tr -d " ") == 1 ]]'
reset_state
print 1 > "$work/state/all.com.apple.dock.autohide"
print 1 > "$work/state/all.com.apple.finder.ShowPathbar"
run 1 > /dev/null
check "only an unrelated row changed: no restart" '[[ ! -s $work/restarts ]]'

print "\nFORCE: only the exact value 1 applies"
for v in 0 false yes '' '1 no' '1 1'; do
  out=$(env -u FORCE make -s -n -C "$REPO" macos FORCE="$v" 2>&1)
  check "FORCE='$v' shows" '[[ $out == "MACOS_FORCE=0 "* ]]'
done
out=$(env -u FORCE make -s -n -C "$REPO" macos FORCE=1 2>&1)
check "FORCE=1 applies" '[[ $out == "MACOS_FORCE=1 "* ]]'
out=$(env -u FORCE make -s -n -C "$REPO" macos 2>&1)
check "FORCE unset shows" '[[ $out == "MACOS_FORCE=0 "* ]]'

print "\nMacosfile: every row is well formed"
bad_rows=$(grep -v '^#' "$REPO/Macosfile" | grep -v '^$' | awk -F'|' 'NF != 4 || $3 !~ /^(string|int|float|bool)$/ || ($3 == "bool" && $4 !~ /^[01]$/)')
check "four fields, a known type, bool as 1 or 0" '[[ -z $bad_rows ]]'
dupes=$(grep -v '^#' "$REPO/Macosfile" | cut -d'|' -f1,2 | sort | uniq -d)
check "no setting is listed twice" '[[ -z $dupes ]]'
cp "$REPO/Macosfile" "$work/table"
reset_state
out=$(run 1)
rows=$(grep -cv '^#\|^$' "$REPO/Macosfile")
check "an empty Mac gets every row" '[[ $(writes) == $rows ]]'
check "and a rerun changes nothing" '[[ $(run 1) == *"$rows rows, 0 to change, 0 written"* ]]'

print "\nbad row: reported, never written"
print -- '-g|AppleShowAllExtensions|bool|true' > "$work/table"
reset_state
out=$(run 1); rc=$?
check "a bool that is not 1 or 0 fails the run" '[[ $rc != 0 && $out == *"bool must be 1 or 0"* ]]'
check "and writes nothing" '[[ $(writes) == 0 ]]'

print "\n$pass passed, $fail failed"
(( fail == 0 ))
