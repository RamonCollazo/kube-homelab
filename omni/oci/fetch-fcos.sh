#!/usr/bin/env bash
# Downloads the latest Fedora CoreOS Oracle Cloud aarch64 image for a stream, verifies both checksums
# from the stream metadata, and decompresses it to a .qcow2 for terraform's fcos_image_file.
set -euo pipefail

stream="${1:-stable}"
out_dir="${OUT_DIR:-$HOME/.local/share/homelab-oci/images}"

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

disk="$(curl -fsSL "https://builds.coreos.fedoraproject.org/streams/${stream}.json" |
  jq -er '.architectures.aarch64.artifacts.oraclecloud.formats["qcow2.xz"].disk')"
url="$(jq -r .location <<<"$disk")"
sha="$(jq -r .sha256 <<<"$disk")"
raw_sha="$(jq -r '."uncompressed-sha256"' <<<"$disk")"
name="$(basename "$url" .xz)"

mkdir -p "$out_dir"
chmod 700 "$out_dir"

if [[ -f "$out_dir/$name" ]] && echo "$raw_sha  $out_dir/$name" | sha256sum -c --status; then
  echo "$out_dir/$name"
  exit 0
fi

curl -fsSL -o "$work/$name.xz" "$url"
echo "$sha  $work/$name.xz" | sha256sum -c --quiet
xz -dc "$work/$name.xz" >"$work/$name"
echo "$raw_sha  $work/$name" | sha256sum -c --quiet
mv "$work/$name" "$out_dir/$name"
chmod 600 "$out_dir/$name"

echo "$out_dir/$name"
