# homelab-oci

Single-node Talos cluster on Oracle Cloud Always Free (VM.Standard.A1.Flex, arm64), managed by Omni.

| Path | Holds |
|---|---|
| `build-image.sh` | Builds the Talos `oracle-arm64` image with Omni join kernel args, as an `.oci` archive |
| `fetch-fcos.sh` | Downloads and verifies the Fedora CoreOS `oraclecloud` aarch64 image for the container host |
| `terraform/` | VCN, subnet, security list, image and state buckets, image imports, the Talos instance and data volume, the container host, its security group and reserved IP |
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

Ingress ports: 80/443 for the gateway, 8080 UniFi inform, 8443 and 8843 UniFi
passthrough, 3478 and 10001 UDP. Talos (50000) and Kubernetes (6443) stay closed: the node talks
to Omni over SideroLink.

## Storage

PVCs use local-path-provisioner (default StorageClass `local-path`) on a separate 50 GB block
volume. Talos mounts it as the user volume `local-path-provisioner` at
`/var/mnt/local-path-provisioner` (`patches/local-path-volume.yaml`). The boot disk cannot hold PVCs:
EPHEMERAL already fills it, and the kubelet sees `/var/mnt` read-only except for user volumes.
Boot and data volume together use 150 of the 200 GB Always Free block storage.

Once the cluster runs, the state moves to the `homelab-oci-tfstate` bucket.

## Container host (Fedora CoreOS)

A second A1 instance, `homelab-oci-host`, runs Fedora CoreOS (stable, aarch64) for self-hosted
NetBird and Omni. It replaces the Talos node, which is deleted once its apps run on staging.

- Image: `./fetch-fcos.sh [stream]` downloads Fedora's `oraclecloud` aarch64 build, checks both
  checksums from the stream metadata and prints the `.qcow2` path. Terraform uploads and imports it
  and marks it compatible with `VM.Standard.A1.Flex`. A newer image never replaces the host: Zincati
  updates it in place, in a Sunday 09:00 UTC window.
- Ignition comes from `terraform/host.bu` (Butane 1.5.0, rendered by the `poseidon/ct` provider).
  It runs on first boot only; later edits do not touch a running host.
- Public IP: a reserved IP (`oci_core_public_ip.host`, `prevent_destroy`). The VNIC has no ephemeral IP.
- Firewall: network security group `homelab-oci-host`. SSH (`host_ssh_cidrs`) is open until the host
  is on NetBird; then set it to `[]`. The subnet security list still opens the UniFi ports to every
  instance in the subnet until the Talos node goes.
- Free tier: A1 is 4 OCPU / 24 GB across all instances and block storage is 200 GB. The host takes
  2 / 12 and 50 GB, so the Talos node runs at 2 / 12 (`ocpus`, `memory_gbs`). Shrinking it is an
  in-place update that reboots the node; the host depends on it, so one apply shrinks the node first
  and then launches the host. Boot 100 + data 50 + host 50 = 200 GB.

```sh
./fetch-fcos.sh stable
cd terraform
terraform apply -var-file="$HOME/.local/share/homelab-oci/terraform.tfvars" \
  -var image_file="$(cat ~/.local/share/homelab-oci/last-image)" \
  -var fcos_image_file=<qcow2 path>
```

`terraform.tfvars` also holds `ssh_authorized_keys`.
