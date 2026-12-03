#!/usr/bin/env zsh

set -uo pipefail

REPO="${0:A:h:h}"
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT

pass=0 fail=0
ok()  { print "  ok   $1"; (( pass++ )); }
bad() { print "  FAIL $1"; (( fail++ )); }

g() { git -C "$T" -c user.name=t -c user.email=t@t "$@" >/dev/null; }
scan() { (cd "$T" && pre-commit run gitleaks-history --all-files) >/dev/null 2>&1; }

print "lint: gitleaks reads committed files, not only the staged diff"
cp "$REPO/.pre-commit-config.yaml" "$REPO/.gitleaks.toml" "$T/"
git -C "$T" init -q -b main && g add -A && g commit -qm clean
if scan; then ok "clean repo passes"; else bad "clean repo passes"; fi
print "token = ghp_$(LC_ALL=C tr -dc 'a-zA-Z0-9' < /dev/urandom | head -c 36)" > "$T/leak.txt"
g add -A && g commit -qm leak
if scan; then bad "committed token fails"; else ok "committed token fails"; fi

print "\n$pass passed, $fail failed"
(( fail == 0 ))
