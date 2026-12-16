#!/usr/bin/env zsh

set -uo pipefail

REPO="${0:A:h:h}"

pass=0 fail=0
ok()  { print "  ok   $1"; (( pass++ )); }
bad() { print "  FAIL $1"; (( fail++ )); }
check() { if eval "$2"; then ok "$1"; else bad "$1"; fi }

if ! command -v chezmoi > /dev/null; then print "  FAIL chezmoi is not installed"; exit 1; fi

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

SUPPORT="Library/Application Support"
CURSOR="$SUPPORT/Cursor/User/settings.json"
CODE="$SUPPORT/Code/User/settings.json"

apply() { env HOME="$1" chezmoi apply --source "$REPO" --destination "$1" "$1/Library" "$1/.vimrc" 2>&1 | grep -v "config file template has changed"; return ${pipestatus[1]}; }
drift() { env HOME="$1" chezmoi diff --source "$REPO" --destination "$1" "$1/Library" "$1/.vimrc" 2>&1 | grep -v "config file template has changed"; }
get() { env HOME="$work" chezmoi execute-template --with-stdin "{{ index (.chezmoi.stdin | fromJsonc) $2 | toJson }}" < "$1"; }
has() { env HOME="$work" chezmoi execute-template --with-stdin "{{ hasKey (.chezmoi.stdin | fromJsonc) $2 }}" < "$1"; }
mode() { stat -f %Lp "$1"; }

print "existing files: private keys and editor-written keys survive, tracked keys take the repo's value"
live="$work/live"
mkdir -p "$live/$SUPPORT/Cursor/User" "$live/$SUPPORT/Code/User"
cat > "$live/$CURSOR" <<'JSON'
{
    "editor.fontSize": 99,
    "editor.minimap.enabled": true,
    "cSpell.userWords": ["example-word"],
    "remote.SSH.remotePlatform": {"example-host": "linux"},
    "some.extension.key": {"a": 1},
    "[python]": {"editor.formatOnType": false, "extension.nested": "kept"},
    "yaml.customTags": ["!stale scalar"]
}
JSON
cat > "$live/$CODE" <<'JSON'
{
    // owner comment
    "editor.fontSize": 99,
    "cSpell.userWords": ["example-word"],
}
JSON
apply "$live" > /dev/null; rc=$?
check "apply exits 0" '[[ $rc == 0 ]]'
for f in $CURSOR $CODE; do
  name=$f:h:h:t
  check "$name: private word list survives" '[[ $(get "$live/$f" '\''"cSpell.userWords"'\'') == "[\"example-word\"]" ]]'
  check "$name: tracked scalar takes the repo value" '[[ $(get "$live/$f" '\''"editor.fontSize"'\'') == 14 ]]'
done
check "Cursor: tracked false beats live true" '[[ $(get "$live/$CURSOR" '\''"editor.minimap.enabled"'\'') == false ]]'
check "Cursor: private host map survives" '[[ $(get "$live/$CURSOR" '\''"remote.SSH.remotePlatform"'\'') == "{\"example-host\":\"linux\"}" ]]'
check "Cursor: editor-written key survives" '[[ $(get "$live/$CURSOR" '\''"some.extension.key"'\'') == "{\"a\":1}" ]]'
check "Cursor: nested key inside a tracked object survives" '[[ $(get "$live/$CURSOR" '\''"[python]"'\'') == "{\"editor.formatOnType\":true,\"extension.nested\":\"kept\"}" ]]'
check "Cursor: tracked array is replaced" '[[ $(get "$live/$CURSOR" '\''"yaml.customTags"'\'') == "[\"!encrypted/pkcs1-oaep scalar\",\"!vault scalar\"]" ]]'
check "Cursor: home path is rendered, not tracked" '[[ $(get "$live/$CURSOR" '\''"sops.defaults.ageKeyFile"'\'') == "\"$live/.config/sops/age/keys.txt\"" ]]'
check "Code: Cursor-only keys stay out" '[[ $(has "$live/$CODE" '\''"cursor.composer.queueMessageDefaultBehavior"'\'') == false ]]'
check "second apply leaves the files byte for byte" 'cksum "$live/$CURSOR" "$live/$CODE" > "$work/sum1"; apply "$live" > /dev/null; cksum "$live/$CURSOR" "$live/$CODE" | cmp -s - "$work/sum1"'
check "chezmoi sees no drift" '[[ -z $(drift "$live") ]]'

print "\nfresh Mac: empty destination gets the tracked keys"
fresh="$work/fresh"
mkdir -p "$fresh"
apply "$fresh" > /dev/null; rc=$?
check "apply exits 0" '[[ $rc == 0 ]]'
for f in $CURSOR $CODE; do
  name=$f:h:h:t
  check "$name: file is created with the tracked keys" '[[ $(get "$fresh/$f" '\''"editor.fontSize"'\'') == 14 && $(get "$fresh/$f" '\''"explorer.confirmDelete"'\'') == false ]]'
  check "$name: file is created without private keys" '[[ $(has "$fresh/$f" '\''"cSpell.userWords"'\'') == false && $(has "$fresh/$f" '\''"remote.SSH.remotePlatform"'\'') == false ]]'
done
check "Code: its own key is tracked" '[[ $(get "$fresh/$CODE" '\''"git.addAICoAuthor"'\'') == "\"off\"" ]]'
check ".vimrc is created" 'grep -q "autocmd FileType yaml" "$fresh/.vimrc"'
check "second apply changes nothing" 'cksum "$fresh/$CURSOR" "$fresh/$CODE" > "$work/sum2"; apply "$fresh" > /dev/null; cksum "$fresh/$CURSOR" "$fresh/$CODE" | cmp -s - "$work/sum2" && [[ -z $(drift "$fresh") ]]'
check "Library stays private" '[[ $(mode "$fresh/Library") == 700 && $(mode "$fresh/$SUPPORT") == 700 ]]'
check "editor folders: app folder private, User folder open" '[[ $(mode "$fresh/$SUPPORT/Cursor") == 700 && $(mode "$fresh/$SUPPORT/Cursor/User") == 755 ]]'

print "\nhand-edited file: a file that already matches is left as written"
{ print "// comment an editor keeps"; cat "$live/$CODE"; } > "$work/code.commented"
cp "$work/code.commented" "$live/$CODE"
apply "$live" > /dev/null
check "comments survive when nothing needs to change" 'cmp -s "$live/$CODE" "$work/code.commented"'

print "\nbroken file: apply fails and leaves it alone"
broken="$work/broken"
mkdir -p "$broken/$SUPPORT/Cursor/User"
print '{ "editor.fontSize": ' > "$broken/$CURSOR"
apply "$broken" > /dev/null; rc=$?
check "apply fails" '[[ $rc != 0 ]]'
check "file is untouched" '[[ $(<"$broken/$CURSOR") == "{ \"editor.fontSize\": " ]]'

print "\ntracked files: no private values"
tracked=("$REPO"/home/.chezmoitemplates/*settings.jsonc)
check "no home path" '! grep -l "/Users/\|/home/" $tracked'
check "no private-key names" '! grep -l "cSpell.userWords\|remote.SSH.remotePlatform" $tracked'

print "\n$pass passed, $fail failed"
(( fail == 0 ))
