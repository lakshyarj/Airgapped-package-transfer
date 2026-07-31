#!/usr/bin/env bash
set -Eeuo pipefail
DEST="${1:?usage: $0 <dest-dir>}"
mkdir -p "$DEST"
K3S_VERSION="${K3S_VERSION:-v1.30.5+k3s1}"
BASE="https://github.com/k3s-io/k3s/releases/download/${K3S_VERSION}"
curl -fsSL "${BASE}/k3s"                              -o "$DEST/k3s"
curl -fsSL "${BASE}/k3s-airgap-images-amd64.tar.zst" -o "$DEST/k3s-airgap-images-amd64.tar.zst"
curl -fsSL "https://get.k3s.io"                      -o "$DEST/k3s-install.sh"
chmod +x "$DEST/k3s" "$DEST/k3s-install.sh"
echo "[fetch-k3s] $K3S_VERSION staged at $DEST"
