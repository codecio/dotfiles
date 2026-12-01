_AWS_VARS=(AWS_PROFILE AWS_DEFAULT_PROFILE AWS_REGION AWS_DEFAULT_REGION
  AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN AWS_SECURITY_TOKEN
  AWS_SESSION_EXPIRATION AWS_CREDENTIAL_EXPIRATION AWS_VAULT)

_AWS_REGIONS=(us-east-1 us-east-2 us-west-1 us-west-2 ca-central-1
  eu-west-1 eu-west-2 eu-west-3 eu-central-1 eu-north-1
  ap-south-1 ap-southeast-1 ap-southeast-2 ap-northeast-1 ap-northeast-2
  sa-east-1)

_AWS_REGION_PATTERN='^[a-z]{2}(-[a-z]+)+-[0-9]+$'

_AWS_AWK_BLOCK_MATCH='((NF==2 && $1=="[profile" && $2==p "]") || (NF==1 && $1=="[" p "]"))'

_aws_profiles() {
  local cfg="${AWS_CONFIG_FILE:-$HOME/.aws/config}"
  local cred="${AWS_SHARED_CREDENTIALS_FILE:-$HOME/.aws/credentials}"
  # macOS awk aborts on a missing file, which would drop the other file's profiles too
  local -a files=($cfg(N) $cred(N))
  (( $#files )) || return 0
  awk -v cf="$cred" '
    FNR==1 { incred = (FILENAME == cf) }
    /^[[:space:]]*\[/ {
      s=$0; sub(/^[[:space:]]*\[[[:space:]]*/, "", s); sub(/[[:space:]]*\].*$/, "", s)
      if (incred || s == "default") print s
      else if (s ~ /^profile[[:space:]]+/) { sub(/^profile[[:space:]]+/, "", s); print s }
    }' $files 2>/dev/null | awk '!seen[$0]++'
}

_aws_profile_known() {
  local want="$1" p
  while IFS= read -r p; do
    [[ "$p" == "$want" ]] && return 0
  done < <(_aws_profiles)
  return 1
}

_aws_profile_is_sso() {
  local profile="$1"
  local cfg="${AWS_CONFIG_FILE:-$HOME/.aws/config}"
  [[ -f "$cfg" ]] || return 1
  awk -v p="$profile" "${_AWS_AWK_BLOCK_MATCH} {f=1; next} /^[[:space:]]*\[/ {f=0} f && /^[[:space:]]*(sso_session|sso_start_url)[[:space:]]*=/{ s=1 } END{ exit s?0:1 }" "$cfg"
}

_aws_valid_region() {
  [[ "$1" =~ $_AWS_REGION_PATTERN ]]
}

_aws_account_names_cache() {
  print -r -- "${XDG_CACHE_HOME:-$HOME/.cache}/aws/account-names.tsv"
}

_aws_account_names_refresh() {
  local cache_file cache_dir f content token region tmp out
  cache_file=$(_aws_account_names_cache)
  for f in "$HOME/.aws/sso/cache"/*.json(N.om); do
    content=$(<"$f")
    [[ $content =~ '"accessToken"[[:space:]]*:[[:space:]]*"([^"]+)"' ]] || continue
    token=$match[1]
    [[ $content =~ '"region"[[:space:]]*:[[:space:]]*"([^"]+)"' ]] || continue
    region=$match[1]
    break
  done
  [[ -n $token && -n $region ]] || return 1
  out=$(aws sso list-accounts --region "$region" --access-token "$token" \
    --query 'accountList[].[accountId,accountName]' --output text 2>/dev/null) &&
    [[ -n $out ]] || return 1
  cache_dir="${cache_file:h}"
  mkdir -p "$cache_dir" || return 1
  tmp="${cache_file}.$$"
  (umask 077; print -r -- "$out" >"$tmp") || { rm -f "$tmp"; return 1 }
  mv -f "$tmp" "$cache_file" || { rm -f "$tmp"; return 1 }
}

_aws_account_names_menu() {
  local cfg="${AWS_CONFIG_FILE:-$HOME/.aws/config}"
  local cache=$(_aws_account_names_cache)
  _aws_profiles | awk -v cfg="$cfg" -v cache="$cache" '
    BEGIN {
      while ((getline line < cache) > 0) { split(line, a, "\t"); names[a[1]] = a[2] }
      while ((getline line < cfg) > 0) {
        if (line ~ /^[[:space:]]*\[/) {
          p = line; sub(/^[[:space:]]*\[[[:space:]]*(profile[[:space:]]+)?/, "", p); sub(/[[:space:]]*\].*$/, "", p)
        } else if (line ~ /^[[:space:]]*sso_account_id[[:space:]]*=/) {
          id = line; sub(/^[^=]*=[[:space:]]*/, "", id); sub(/[[:space:]]+$/, "", id); acct[p] = id
        }
      }
    }
    { prof[NR] = $0; name[NR] = names[acct[$0]]; if (length(name[NR]) > w) w = length(name[NR]) }
    END { for (i = 1; i <= NR; i++) printf "%s\t%-*s%s%s\n", prof[i], w, name[i], (w ? "  " : ""), prof[i] }'
}

awsu() {
  unset "${_AWS_VARS[@]}"
  echo "AWS env cleared"
}

awsp() {
  local profile="$1" region="$2"

  if [[ -z "$profile" ]]; then
    local cfg="${AWS_CONFIG_FILE:-$HOME/.aws/config}"
    local cache=$(_aws_account_names_cache)
    [[ -f "$cache" ]] || _aws_account_names_refresh
    local preview="awk -v p={1} '${_AWS_AWK_BLOCK_MATCH} {f=1; print; next} /^[[:space:]]*\[/ {f=0} f' ${(q)cfg}"
    profile=$(_aws_account_names_menu | fzf --delimiter=$'\t' --with-nth=2 --accept-nth=1 \
      --prompt='AWS profile> ' --height=40% --reverse \
      --preview "$preview" --preview-window=right,60%)
  fi
  [[ -z "$profile" ]] && return 1

  if ! _aws_profile_known "$profile"; then
    print -u2 "awsp: unknown profile '$profile'"
    return 1
  fi

  if [[ -n "$region" ]] && ! _aws_valid_region "$region"; then
    print -u2 "awsp: invalid region '$region'"
    return 1
  fi

  if _aws_profile_is_sso "$profile"; then
    if ! aws sts get-caller-identity --profile "$profile" >/dev/null 2>&1; then
      print "SSO session expired, logging in..."
      aws sso login --profile "$profile" || return 1
      _aws_account_names_refresh
    fi
  fi

  unset "${_AWS_VARS[@]}"
  export AWS_PROFILE="$profile"
  if [[ -n "$region" ]]; then
    export AWS_REGION="$region" AWS_DEFAULT_REGION="$region"
  fi

  echo "→ $AWS_PROFILE${AWS_REGION:+ ($AWS_REGION)}"
}

awsr() {
  local region="$1"
  if [[ -z "$region" ]]; then
    region=$(printf '%s\n' "${_AWS_REGIONS[@]}" |
      fzf --prompt='AWS region> ' --height=40% --reverse)
  fi
  [[ -z "$region" ]] && return 1
  if ! _aws_valid_region "$region"; then
    print -u2 "awsr: invalid region '$region'"
    return 1
  fi
  export AWS_REGION="$region" AWS_DEFAULT_REGION="$region"
  echo "→ region $AWS_REGION"
}

awsw() {
  echo "profile: ${AWS_PROFILE:-<none>}"
  echo "region:  ${AWS_REGION:-$(aws configure get region 2>/dev/null)}"
  aws sts get-caller-identity --query '[Account, Arn]' --output text 2>/dev/null ||
    echo "not authenticated"
}

_awsp() {
  local -a profiles=("${(@f)$(_aws_profiles)}")
  _arguments '1:profile:compadd -a profiles' '2:region:compadd -a _AWS_REGIONS'
}

_awsr() {
  _arguments '1:region:compadd -a _AWS_REGIONS'
}

if (( $+functions[compdef] )); then
  compdef _awsp awsp
  compdef _awsr awsr
fi
