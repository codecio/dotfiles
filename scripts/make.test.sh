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

print "\nbootstrap: a fresh PATH reaches Homebrew's tools, and a second run skips the installer"
fresh=$(mktemp -d)
trap 'rm -rf "$stub" "$fresh"' EXIT
mkdir -p "$fresh/path" "$fresh/home" "$fresh/payload"
for tool in xcode-select git; do
  print -l '#!/bin/sh' 'case "$1" in clone) mkdir -p "$3";; esac' 'exit 0' > "$fresh/path/$tool"
done
for tool in brew chezmoi pre-commit; do
  print -l '#!/bin/sh' \
    "if [ \"\$1\" = init ]; then mkdir -p $fresh/home/.config/chezmoi; : > $fresh/home/.config/chezmoi/chezmoi.toml; fi" \
    "echo $tool \"\$@\" >> $fresh/calls" > "$fresh/payload/$tool"
done
print -l '#!/bin/sh' "echo run >> $fresh/installs" "mkdir -p $fresh/brewbin; cp $fresh/payload/* $fresh/brewbin/" > "$fresh/path/curl"
chmod +x "$fresh/path"/* "$fresh/payload"/*
fresh_bootstrap() {
  env -i HOME="$fresh/home" PATH="$fresh/path:/usr/bin:/bin:/usr/sbin:/sbin" \
    make -C "$REPO" bootstrap BREW_BIN="$fresh/brewbin" 2>&1
}

out=$(fresh_bootstrap) && rc=0 || rc=$?
if (( rc == 0 )) && [[ $out == *"Bootstrap complete"* ]]; then ok "first run exits 0"; else bad "first run, rc=$rc, got: $out"; fi
if [[ $(wc -l < "$fresh/installs" 2>/dev/null) -eq 1 ]]; then ok "first run starts the installer once"; else bad "installer runs: $(cat "$fresh/installs" 2>&1)"; fi
for want in "brew bundle" "chezmoi init" "chezmoi apply" "pre-commit install"; do
  if grep -q -- "$want" "$fresh/calls" 2>/dev/null; then ok "first run calls: $want"; else bad "first run never called: $want"; fi
done

out=$(fresh_bootstrap) && rc=0 || rc=$?
if (( rc == 0 )) && [[ $out == *"Bootstrap complete"* ]]; then ok "second run exits 0"; else bad "second run, rc=$rc, got: $out"; fi
if [[ $(wc -l < "$fresh/installs") -eq 1 ]]; then ok "second run never reaches the installer"; else bad "installer runs: $(cat "$fresh/installs")"; fi
for want in "Xcode CLT already installed" "Homebrew already installed" "chezmoi already initialized" "tmux TPM already installed"; do
  if [[ $out == *"$want"* ]]; then ok "second run: $want"; else bad "second run missing: $want"; fi
done
if [[ $out != *"Installing Homebrew"* && $out != *"Installing Xcode"* && $out != *"Installing tmux"* && $out != *"Initializing"* ]]; then ok "second run starts no install"; else bad "second run installs: $out"; fi

print "\n$pass passed, $fail failed"
(( fail == 0 ))
