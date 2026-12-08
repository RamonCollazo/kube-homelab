# homelab-oci

Single-node Talos cluster on Oracle Cloud Always Free (VM.Standard.A1.Flex, arm64), managed by Omni.
It replaces the racknerd k3s VPS.

| Path | Holds |
|---|---|
| `build-image.sh` | Builds the Talos `oracle-arm64` image with Omni join kernel args, as an `.oci` archive |
| `terraform/` | VCN, subnet, security list, image and state buckets, image import, the instance, the data volume |
| `cluster-template.yaml`, `patches/` | Omni cluster template, applied once the machine has joined |

## Outside the repo

- OCI user `homelab-tofu`, profile `homelab-tofu` in `~/.oci/config`. Its policy allows
  `manage all-resources in compartment homelab-oci` only.
- Quota policy `free-tier-cap` (root) zeroes compute and block storage, then allows A1 4 OCPU / 24 GB /
  200 GB in one availability domain. A1 also has region-wide quotas (`standard-a1-core-regional-count`,
  `standard-a1-memory-regional-count`) that the zero lines cover too; they must be set to 4 / 24 or every
  launch fails with `QuotaExceeded`. Budget `free-tier-alarm` alerts at $1.
- State, tfvars and built images: `~/.local/share/homelab-oci/`.

## Build

```sh
export PATH="$HOME/.local/share/mise/shims:$PATH"
omnictl jointoken create oci                  # once
./build-image.sh v1.14.7                      # prints the archive path

cd terraform
terraform init -backend-config="path=$HOME/.local/share/homelab-oci/terraform.tfstate"
terraform apply -var-file="$HOME/.local/share/homelab-oci/terraform.tfvars" \
  -var image_file=<archive path>
```

`terraform.tfvars` holds `tenancy_ocid`. The machine appears in Omni (`omnictl get machines`)
within a few minutes of boot; then put its UUID in `cluster-template.yaml` and sync it.

The ingress ports mirror racknerd: 80/443 for the gateway, 8080 UniFi inform, 8443 and 8843 UniFi
passthrough, 3478 and 10001 UDP. Talos (50000) and Kubernetes (6443) stay closed: the node talks
to Omni over SideroLink.

## Storage

PVCs use local-path-provisioner (default StorageClass `local-path`) on a separate 50 GB block
volume. Talos mounts it as the user volume `local-path-provisioner` at
`/var/mnt/local-path-provisioner` (`patches/local-path-volume.yaml`). The boot disk cannot hold PVCs:
EPHEMERAL already fills it, and the kubelet sees `/var/mnt` read-only except for user volumes.
Boot and data volume together use 150 of the 200 GB Always Free block storage.

Once the cluster runs, the state moves to the `homelab-oci-tfstate` bucket.
