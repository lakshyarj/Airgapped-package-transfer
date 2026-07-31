#!/usr/bin/env bash
set -Eeuo pipefail
DEST="${1:?usage: $0 <dest-dir>}"
mkdir -p "$DEST"
HELM_VERSION="${HELM_VERSION:-v3.16.4}"
curl -fsSL "https://get.helm.sh/helm-${HELM_VERSION}-linux-amd64.tar.gz" \
    | tar -xz -C "$DEST" --strip-components=1 linux-amd64/helm
chmod +x "$DEST/helm"
echo "[fetch-helm] $HELM_VERSION staged at $DEST"
