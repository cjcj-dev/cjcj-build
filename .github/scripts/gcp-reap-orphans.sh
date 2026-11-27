#!/usr/bin/env bash
set -euo pipefail
: "${GCP_PROJECT_ID:?}" "${GITHUB_REPOSITORY:?}" "${GH_TOKEN:?}"
age=${MAX_AGE_HOURS:-6}
[[ $age =~ ^[1-9][0-9]*$ ]] || exit 2
cutoff=$(( $(date -u +%s) - 3600*age ))
instances=$(gcloud compute instances list --project="$GCP_PROJECT_ID" \
  --filter='labels.app=cjcj-build AND labels.managed-by=github-actions' --format=json)
rows=$(jq -r --arg repo "$GITHUB_REPOSITORY" '.[] |
  (.metadata.items // [] | from_entries) as $m |
  select($m.github_repository == $repo and $m.runner_label == .name and $m.created_at
    and (.labels["github-run-id"] // "" | test("^[0-9]+$"))) |
  [.name,.labels["github-run-id"],$m.created_at] | @tsv' <<< "$instances")
rc=0
while IFS=$'\t' read -r name run created; do
  [[ -n $name ]] || continue
  [[ -n $run && -n $created ]] || { echo "Invalid metadata for $name" >&2; rc=1; continue; }
  ts=$(date -u -d "$created" +%s) || { echo "Invalid creation time for $name" >&2; rc=1; continue; }
  (( ts < cutoff )) || continue
  # An active build is not an orphan. Only act on an authoritative run result.
  if ! state=$(gh api "/repos/$GITHUB_REPOSITORY/actions/runs/$run" --jq .status 2>&1); then
    # A deleted run is also an orphan. Confirm the token can still read this
    # repository's runs before interpreting a 404 as a missing owner.
    if [[ $state == *"(HTTP 404)"* ]] && gh api "/repos/$GITHUB_REPOSITORY/actions/runs?per_page=1" --silent; then
      state=completed
    else
      echo "Cannot confirm owner run $run for $name: $state" >&2
      rc=1
      continue
    fi
  fi
  if [[ $state == completed ]]; then
    "$(dirname "$0")/gcp-teardown.sh" "$GITHUB_REPOSITORY" "$name" "$run" || rc=1
  fi
done <<< "$rows"
exit "$rc"
