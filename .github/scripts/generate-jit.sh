#!/usr/bin/env bash
set -euo pipefail
repo=${1:?owner/repo required}
name=${2:?runner name required}
: "${GH_TOKEN:?set GH_TOKEN to the registration token}"
case "${OS:?}:${ARCH:?}" in Linux:X64|Linux:ARM64|Windows:X64) ;; *) echo 'unsupported runner OS/ARCH' >&2; exit 2;; esac

gh api --method POST "/repos/$repo/actions/runners/generate-jitconfig" \
  -f "name=$name" -F runner_group_id=1 -f work_folder=_work \
  -f 'labels[]=self-hosted' -f "labels[]=$OS" -f "labels[]=$ARCH" -f "labels[]=$name" \
  --jq .encoded_jit_config
