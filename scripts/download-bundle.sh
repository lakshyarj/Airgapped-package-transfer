#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PKG_FILE="$ROOT_DIR/config/packages.txt"
USB_DIR="$ROOT_DIR/usb/release-0.1"
REPO_DIR="$USB_DIR/repo"
META_DIR="$USB_DIR/metadata"
POOL_DIR="$USB_DIR/pool"
TMP_DIR="$(mktemp -d)"
APT_ROOT="$TMP_DIR/apt-root"
BIN_DIR="$USB_DIR/bin"
IMAGE_DIR="$USB_DIR/images"

mkdir -p \
    "$BIN_DIR" \
    "$IMAGE_DIR"

cleanup() {
  rm -rf "$TMP_DIR"
}
trap cleanup EXIT

mkdir -p "$REPO_DIR" "$META_DIR" "$POOL_DIR" \
  "$APT_ROOT/etc/apt" "$APT_ROOT/var/lib/apt/lists/partial" "$APT_ROOT/var/cache/apt/archives/partial"

if [[ ! -f "$PKG_FILE" ]]; then
  echo "Package list not found: $PKG_FILE"
  exit 1
fi

for bin in apt-get dpkg-scanpackages apt-ftparchive apt-rdepends gpg; do
    if ! command -v "$bin" >/dev/null 2>&1; then
        echo "Missing dependency: $bin"
        exit 1
    fi
done

mapfile -t packages < <(grep -vE '^\s*#|^\s*$' "$PKG_FILE" | sort -u)

{
  echo "Packages:"
  printf '%s\n' "${packages[@]}"
} > "$META_DIR/manifest.txt"
cp "$PKG_FILE" "$META_DIR/packages.txt"

CODENAME="$(lsb_release -sc)"

cat > "$APT_ROOT/etc/apt/sources.list" <<EOF
deb http://archive.ubuntu.com/ubuntu ${CODENAME} main universe multiverse restricted
deb http://archive.ubuntu.com/ubuntu ${CODENAME}-updates main universe multiverse restricted
deb http://archive.ubuntu.com/ubuntu ${CODENAME}-security main universe multiverse restricted
EOF

echo "Updating APT metadata..."
apt-get \
  -o Dir::Etc::SourceList="$APT_ROOT/etc/apt/sources.list" \
  -o Dir::Etc::SourceParts="$APT_ROOT/etc/apt/sources.list.d" \
  -o Dir::State="$APT_ROOT/var/lib/apt" \
  -o Dir::Cache="$APT_ROOT/var/cache/apt" \
  update >/dev/null

download_pkg() {
  local pkg="$1"
  if ! apt-cache show "$pkg" >/dev/null 2>&1; then
    echo "Skipping unknown package: $pkg"
    return 0
  fi

  echo "  - $pkg"

  mapfile -t deps < <(
    apt-rdepends "$pkg" 2>/dev/null |
      awk '/^[[:alnum:]][[:alnum:]+.-]*$/ { print $1 }' |
      grep -vE '^(Depends|PreDepends|Conflicts|Breaks|Replaces|Suggests|Enhances|Recommends)$' |
      sort -u
  )

  for dep in "${deps[@]}"; do
    if apt-cache show "$dep" >/dev/null 2>&1; then
      apt-get download "$dep" >/dev/null 2>&1 || true
    fi
  done

  apt-get download "$pkg" >/dev/null 2>&1 || true
}

echo "Downloading packages..."
(
  cd "$TMP_DIR"
  for pkg in "${packages[@]}"; do
    download_pkg "$pkg"
  done
)

shopt -s nullglob
for deb in "$TMP_DIR"/*.deb; do
  cp -n "$deb" "$POOL_DIR/"
done

if [[ ! -f "$META_DIR/repo.gpg" ]]; then
  echo "Creating repository GPG key..."

  KEY_NAME="Offline Repo"
  KEY_EMAIL="offline@example.com"

  # Generate a key only if one doesn't already exist
  if ! gpg --list-keys "$KEY_EMAIL" >/dev/null 2>&1; then
    cat > "$TMP_DIR/gpg-batch" <<EOF
%no-protection
Key-Type: RSA
Key-Length: 4096
Subkey-Type: RSA
Subkey-Length: 4096
Name-Real: ${KEY_NAME}
Name-Email: ${KEY_EMAIL}
Expire-Date: 0
%commit
EOF

    gpg --batch --generate-key "$TMP_DIR/gpg-batch"
  fi

  # Export the public key
  gpg --armor --export "$KEY_EMAIL" > "$META_DIR/repo.asc"
  gpg --output "$META_DIR/repo.gpg" --export "$KEY_EMAIL"
fi


echo "Building repo metadata..."
(
  cd "$REPO_DIR"

  # Generate package indexes
  dpkg-scanpackages ../pool /dev/null > Packages
  gzip -kf Packages

  # Generate a proper Release file with hashes and metadata
  apt-ftparchive \
    -o APT::FTPArchive::Release::Origin="usb-release-0.1" \
    -o APT::FTPArchive::Release::Label="usb-release-0.1" \
    -o APT::FTPArchive::Release::Suite="release-0.1" \
    -o APT::FTPArchive::Release::Codename="release-0.1" \
    -o APT::FTPArchive::Release::Architectures="amd64" \
    -o APT::FTPArchive::Release::Components="main" \
    -o APT::FTPArchive::Release::Description="Offline apt repo for release-0.1" \
    release . > Release

  # Sign the Release file
  if [[ -f "$META_DIR/repo.gpg" ]]; then
    gpg --batch --yes --detach-sign -o Release.gpg Release
    gpg --batch --yes --clearsign -o InRelease Release
  fi
)

sha256sum "$POOL_DIR"/*.deb > "$META_DIR/SHA256SUMS" || true

echo "Done."
echo "Repo: $REPO_DIR"
echo "Metadata: $META_DIR"

echo "Fetching K3s..."
"$ROOT_DIR/scripts/fetch-k3s.sh" "$BIN_DIR"

mv \
    "$BIN_DIR/k3s-airgap-images-amd64.tar.zst" \
    "$IMAGE_DIR/"

echo "Fetching Helm..."
"$ROOT_DIR/scripts/fetch-helm.sh" "$BIN_DIR"