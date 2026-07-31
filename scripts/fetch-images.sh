#!/usr/bin/env bash
set -euo pipefail

DEST="${1:?usage: $0 <destination>}"

mkdir -p "$DEST"

IMAGES="
ghcr.io/cloudnative-pg/cloudnative-pg:1.30.0
"

for image in $IMAGES
do
    echo "Pulling $image"

    docker pull "$image"

    name=$(echo "$image" | tr '/:' '_')

    docker save \
        "$image" \
        -o "$DEST/${name}.tar"
done

echo "Images stored in $DEST"