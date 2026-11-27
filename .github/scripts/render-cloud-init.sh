#!/usr/bin/env bash
set -euo pipefail
template=${1:?template required}
out=${2:?output required}
[[ ${JIT:?} =~ ^[A-Za-z0-9+/=]+$ && ${RUNNER_VERSION:?} =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] ||
  { echo 'invalid JIT encoding or runner version' >&2; exit 2; }
case "${ARCH:?}" in x64|arm64) ;; *) exit 2;; esac
umask 077
sed -e "s|__ARCH__|$ARCH|g" -e "s|__JIT__|$JIT|g" -e "s|__RUNNER_VERSION__|$RUNNER_VERSION|g" "$template" > "$out"
