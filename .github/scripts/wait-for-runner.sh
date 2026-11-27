#!/usr/bin/env bash
set -euo pipefail
repo=${1:?owner/repo required}
name=${2:?runner name required}
: "${GH_TOKEN:?}"
deadline=$((SECONDS + ${3:-900}))
while ((SECONDS < deadline)); do
  names=$(gh api --paginate "/repos/$repo/actions/runners?per_page=100" --jq '.runners[] | select(.status == "online") | .name')
  if grep -Fxq -- "$name" <<< "$names"; then echo "$name online"; exit 0; fi
  sleep 15
done
echo "::error::$name did not come online before the deadline" >&2
exit 1
