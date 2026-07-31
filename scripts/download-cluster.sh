#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

USB_DIR="$ROOT_DIR/usb/release-0.1"

CHART_DIR="$USB_DIR/charts"
MANIFEST_DIR="$USB_DIR/manifests"

mkdir -p \
    "$CHART_DIR" \
    "$MANIFEST_DIR"

if ! command -v helm >/dev/null; then
    echo "helm is required"
    exit 1
fi

echo "Adding Helm repositories..."

helm repo add cnpg https://cloudnative-pg.github.io/charts
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts

helm repo update

echo
echo "Downloading CloudNativePG..."

helm pull \
    cnpg/cloudnative-pg \
    --untar \
    --untardir "$CHART_DIR"

echo
echo "Downloading kube-prometheus-stack..."

helm pull \
    prometheus-community/kube-prometheus-stack \
    --untar \
    --untardir "$CHART_DIR"

echo
echo "Writing example manifests..."

cat > "$MANIFEST_DIR/namespaces.yaml" <<EOF
apiVersion: v1
kind: Namespace
metadata:
  name: cnpg-system
---
apiVersion: v1
kind: Namespace
metadata:
  name: monitoring
EOF

echo
echo "Cluster bundle ready."