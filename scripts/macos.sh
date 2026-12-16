#!/usr/bin/env zsh
# ============================================================
# macOS settings — show or apply the rows in Macosfile
# ============================================================
# Usage: macos.sh   (invoked via `make macos`; MACOS_FORCE=1 writes, anything else shows)
#   MACOS_TABLE  override the table path (tests)
# ============================================================

set -uo pipefail

REPO="${0:A:h:h}"
TABLE="${MACOS_TABLE:-$REPO/Macosfile}"
apply=${MACOS_FORCE:-0}

CYAN=$'\033[36m'; GREEN=$'\033[32m'; YELLOW=$'\033[33m'; RED=$'\033[31m'; RESET=$'\033[0m'

typeset -A restart=(com.apple.dock Dock com.apple.finder Finder)
typeset -A changed
total=0 differ=0 written=0 failed=0

while IFS='|' read -r dom key type want; do
  [[ -z $dom || $dom == \#* ]] && continue
  total=$(( total + 1 ))
  case $type in
    string|int|float) ;;
    bool) [[ $want == [01] ]] || { print "${RED}bool must be 1 or 0: $dom $key${RESET}" >&2; failed=$(( failed + 1 )); continue; } ;;
    *) print "${RED}bad type '$type' for $dom $key${RESET}" >&2; failed=$(( failed + 1 )); continue ;;
  esac

  host=(); words=(${=dom})
  if [[ $words[1] == -currentHost ]]; then host=(-currentHost); words=($words[2,-1]); fi

  have=$(defaults $host read $words "$key" 2>/dev/null) || have='(unset)'
  have_cmp=$have want_cmp=$want
  case $type in
    float) [[ $have != '(unset)' ]] && have_cmp=$(printf '%g' $have); want_cmp=$(printf '%g' $want) ;;
    bool)  case $have in true|yes) have_cmp=1 ;; false|no) have_cmp=0 ;; esac ;;
  esac
  [[ $have_cmp == $want_cmp ]] && continue

  differ=$(( differ + 1 ))
  print "  $dom $key: $have -> $want"
  [[ $apply == 1 ]] || continue

  val=$want
  [[ $type == bool ]] && { [[ $want == 1 ]] && val=true || val=false; }
  if defaults $host write $words "$key" -$type "$val"; then
    written=$(( written + 1 ))
    changed[$words[-1]]=1
  else
    print "${RED}write failed: $dom $key${RESET}" >&2
    failed=$(( failed + 1 ))
  fi
done < "$TABLE"

for domain app in ${(kv)restart}; do
  [[ -n ${changed[$domain]:-} ]] || continue
  print "${YELLOW}→ Restarting $app...${RESET}"
  killall $app || print "${RED}could not restart $app${RESET}" >&2
done

if [[ $apply == 1 ]]; then
  (( failed )) && color=$RED || color=$GREEN
  print "${color}$total rows, $differ to change, $written written${RESET}"
else
  print "$total rows, $differ to change"
  (( differ == 0 )) || print "Run ${CYAN}make macos FORCE=1${RESET} to apply."
fi
(( failed == 0 ))
