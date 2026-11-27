#!/usr/bin/env bash
# Locate by deterministic name, including when create/wait failed before recording a zone.
set -euo pipefail
: "${GCP_PROJECT_ID:?set GCP_PROJECT_ID in repository variables}" "${GH_TOKEN:?}"
repo=${1:?repository required}
name=${2:?runner/VM name required}
run=${3:?owning run ID required}
[[ $name =~ ^[a-z][a-z0-9-]{0,61}[a-z0-9]$ && $run =~ ^[0-9]+$ ]] || exit 2
gce=(--project="$GCP_PROJECT_ID" --quiet)
remove_vms() {
  local zones zone vm
  zones=$(gcloud compute instances list "${gce[@]}" --filter="name=$name" --format='value(zone.basename())') || return 1
  for zone in $zones; do
    vm=$(gcloud compute instances describe "$name" "${gce[@]}" --zone="$zone" --format=json) || return 1
    if ! jq -e --arg repo "$repo" --arg name "$name" --arg run "$run" '
        (.metadata.items | map({key:.key,value:.value}) | from_entries) as $m |
        .name == $name and .labels.app == "cjcj-build" and .labels["managed-by"] == "github-actions"
        and .labels["github-run-id"] == $run and $m.github_repository == $repo and $m.runner_label == $name
        ' <<< "$vm" >/dev/null; then
      echo "::error::Ownership mismatch on $name/$zone; refusing deletion" >&2
      return 1
    fi
    gcloud compute instances delete "$name" "${gce[@]}" --zone="$zone" || return 1
  done
}
rc=0
remove_vms || rc=1
pages=$(gh api --paginate "/repos/$repo/actions/runners?per_page=100") || exit 1
ids=$(jq -r --arg name "$name" '.runners[] | select(.name==$name) | .id' <<< "$pages")
for id in $ids; do gh api --method DELETE "/repos/$repo/actions/runners/$id" || rc=1; done
exit "$rc"
