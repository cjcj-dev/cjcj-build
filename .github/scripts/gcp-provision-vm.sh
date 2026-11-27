#!/usr/bin/env bash
set -euo pipefail
: "${GCP_PROJECT_ID:?set GCP_PROJECT_ID in repository variables}"
: "${INSTANCE_NAME:?}" "${RUNNER_LABEL:?}" "${GITHUB_RUN_ID:?}" "${GITHUB_REPOSITORY:?}"
: "${MACHINE_TYPE:?}" "${REGION:?}" "${CLOUD_INIT:?}"
case "${OS:?}:${ARCH:?}" in
  linux:x64) family=ubuntu-2404-lts-amd64; images=ubuntu-os-cloud; key=user-data;;
  linux:arm64) family=ubuntu-2404-lts-arm64; images=ubuntu-os-cloud; key=user-data;;
  windows:x64) family=windows-2025; images=windows-cloud; key=windows-startup-script-ps1;;
  *) echo "unsupported OS/ARCH: $OS/$ARCH" >&2; exit 2;;
esac
hardware=()
[[ $ARCH != arm64 ]] || hardware=(--network-interface=network=default,nic-type=GVNIC --boot-disk-interface=NVME)
model=()
case "${PROVISIONING_MODEL:-spot}" in
  spot) model=(--provisioning-model=SPOT --instance-termination-action=DELETE);;
  standard) model=(--provisioning-model=STANDARD);;
  *) echo 'expected spot or standard' >&2; exit 2;;
esac
identity=(--no-service-account --no-scopes)
if [[ -n ${SCCACHE_GCS_BUCKET:-} && $OS == linux ]]; then
  identity=(--scopes=https://www.googleapis.com/auth/devstorage.read_write)
  [[ -z ${CACHE_SERVICE_ACCOUNT:-} ]] || identity+=(--service-account="$CACHE_SERVICE_ACCOUNT")
fi
read -ra zones <<< "${ZONES:-a b c}"
created=$(date -u +%FT%TZ)
for z in "${zones[@]}"; do
  zone=$z
  [[ $z == "$REGION"-* ]] || zone="$REGION-$z"
  if gcloud compute instances create "$INSTANCE_NAME" --project="$GCP_PROJECT_ID" --zone="$zone" \
      --machine-type="$MACHINE_TYPE" --image-family="$family" --image-project="$images" \
      --boot-disk-size="${BOOT_DISK_SIZE_GB:-256}GB" --boot-disk-type="${BOOT_DISK_TYPE:-pd-ssd}" --boot-disk-auto-delete \
      --labels="app=cjcj-build,managed-by=github-actions,github-run-id=$GITHUB_RUN_ID" \
      --metadata="created_at=$created,runner_label=$RUNNER_LABEL,github_repository=$GITHUB_REPOSITORY" \
      --metadata-from-file="$key=$CLOUD_INIT" "${model[@]}" "${hardware[@]}" "${identity[@]}" --quiet >/dev/null; then
    echo "Created $INSTANCE_NAME in $zone"
    exit 0
  fi
done
echo "::error::No $MACHINE_TYPE capacity for $OS/$ARCH in $REGION (${zones[*]})" >&2
exit 1
