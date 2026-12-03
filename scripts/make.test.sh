#!/usr/bin/env zsh

set -uo pipefail

REPO="${0:A:h:h}"

pass=0 fail=0
ok()  { print "  ok   $1"; (( pass++ )); }
bad() { print "  FAIL $1"; (( fail++ )); }

expect_force() {
  local want=$1 label=$2 out; shift 2
  out=$(env -u FORCE make -s -n -C "$REPO" ext-prune "$@" 2>&1)
  if [[ $out == "EXT_PRUNE_FORCE=$want "* ]]; then ok "$label -> $want"; else bad "$label -> want $want, got: $out"; fi
}

print "ext-prune: only FORCE=1 uninstalls"
expect_force 1 "FORCE=1" FORCE=1
for v in 0 false yes '' '1 no' '1 1'; do expect_force 0 "FORCE='$v'" FORCE="$v"; done
expect_force 0 "FORCE unset"

stub=$(mktemp -d)
trap 'rm -rf "$stub"' EXIT
chezmoi_exits() { print -l '#!/bin/sh' "exit $1" > "$stub/chezmoi" && chmod +x "$stub/chezmoi"; }

print "\ndiff and status: only a successful chezmoi run reports no drift"
for t in diff status; do
  chezmoi_exits 0
  out=$(PATH="$stub:$PATH" make -s -C "$REPO" $t 2>&1) && rc=0 || rc=$?
  if (( rc == 0 )) && [[ $out == *"no drift"* ]]; then ok "$t: clean run says no drift"; else bad "$t: clean run, rc=$rc, got: $out"; fi
  chezmoi_exits 1
  out=$(PATH="$stub:$PATH" make -s -C "$REPO" $t 2>&1) && rc=0 || rc=$?
  if (( rc != 0 )) && [[ $out != *"no drift"* ]]; then ok "$t: chezmoi failure fails"; else bad "$t: chezmoi failure, rc=$rc, got: $out"; fi
done

print "\n$pass passed, $fail failed"
(( fail == 0 ))
