#!/usr/bin/env bash
# Builds the Talos Oracle arm64 image as an .oci archive (qcow2 + image_metadata.json)
# whose kernel args make the machine join Omni with the given join token.
set -euo pipefail

talos_version="${1:?usage: build-image.sh <talos version, e.g. v1.14.7>}"
token_name="${OMNI_JOIN_TOKEN_NAME:-oci}"
out_dir="${OUT_DIR:-$HOME/.local/share/homelab-oci/images}"

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

read -r -a kernel_args <<<"$(omnictl jointoken kernel-args --token-name "$token_name")"

{
  echo "customization:"
  echo "  extraKernelArgs:"
  for arg in "${kernel_args[@]}"; do
    printf '    - "%s"\n' "$arg"
  done
} >"$work/schematic.yaml"

schematic_id="$(curl -fsS -X POST --data-binary @"$work/schematic.yaml" https://factory.talos.dev/schematics | jq -r .id)"

curl -fsSL -o "$work/oracle-arm64.qcow2" \
  "https://factory.talos.dev/image/${schematic_id}/${talos_version}/oracle-arm64.qcow2"

cat >"$work/image_metadata.json" <<EOF
{
  "version": 2,
  "externalLaunchOptions": {
    "firmware": "UEFI_64",
    "networkType": "PARAVIRTUALIZED",
    "bootVolumeType": "PARAVIRTUALIZED",
    "remoteDataVolumeType": "PARAVIRTUALIZED",
    "localDataVolumeType": "PARAVIRTUALIZED",
    "launchOptionsSource": "PARAVIRTUALIZED",
    "pvAttachmentVersion": 2,
    "pvEncryptionInTransitEnabled": true,
    "consistentVolumeNamingEnabled": true
  },
  "imageCapabilityData": null,
  "imageCapsFormatVersion": null,
  "operatingSystem": "Talos",
  "operatingSystemVersion": "${talos_version#v}",
  "additionalMetadata": {
    "shapeCompatibilities": [
      {
        "internalShapeName": "VM.Standard.A1.Flex",
        "ocpuConstraints": null,
        "memoryConstraints": null
      }
    ]
  }
}
EOF

mkdir -p "$out_dir"
chmod 700 "$out_dir"
archive="$out_dir/talos-${talos_version}-${schematic_id:0:8}-oracle-arm64.oci"
tar -C "$work" -zcf "$archive" oracle-arm64.qcow2 image_metadata.json
chmod 600 "$archive"
echo "$archive"
