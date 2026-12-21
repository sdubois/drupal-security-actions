#!/usr/bin/env bash
# Usage: core-support.sh COMPOSER_LOCK RELEASE_HISTORY_XML
# Prints core-version= and core-supported= (true, false, or empty when unknown).
set -euo pipefail

lock=${1:?usage: core-support.sh COMPOSER_LOCK RELEASE_HISTORY_XML}
history=${2:?usage: core-support.sh COMPOSER_LOCK RELEASE_HISTORY_XML}
# BEGIN embedded in receiver.yml
core_version=$(jq -r '[(.packages // [])[], (."packages-dev" // [])[] | select(.name == "drupal/core") | .version][0] // ""' "$lock" 2>/dev/null || true)
core_version=${core_version#v}
core_supported=""
if [[ "$core_version" =~ ^([0-9]+)\.([0-9]+)\.[0-9]+ ]]; then
  core_branch="${BASH_REMATCH[1]}.${BASH_REMATCH[2]}."
  supported_branches=$(sed -n 's:.*<supported_branches>\([0-9.,]*\)</supported_branches>.*:\1:p' "$history" 2>/dev/null | head -n 1 || true)
  if [[ -n "$supported_branches" ]]; then
    if [[ ",$supported_branches," == *",$core_branch,"* ]]; then core_supported=true; else core_supported=false; fi
  fi
else
  core_version=""
fi
echo "core-version=$core_version"
echo "core-supported=$core_supported"
# END embedded in receiver.yml
