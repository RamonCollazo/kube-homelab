variable "oci_profile" {
  description = "Profile in ~/.oci/config used to authenticate."
  type        = string
  default     = "homelab-tofu"
}

variable "tenancy_ocid" {
  description = "Tenancy OCID, used to look up the compartment, availability domains and namespace."
  type        = string
}

variable "compartment_name" {
  description = "Existing compartment that holds every resource in this configuration."
  type        = string
  default     = "homelab-oci"
}

variable "availability_domain" {
  description = "Suffix of the availability domain the quota policy allows, e.g. AD-1."
  type        = string
  default     = "AD-1"
}

variable "name" {
  description = "Prefix for resource names."
  type        = string
  default     = "homelab-oci"
}

variable "vcn_cidr" {
  type    = string
  default = "10.70.0.0/16"
}

variable "subnet_cidr" {
  type    = string
  default = "10.70.0.0/24"
}

variable "public_tcp_ports" {
  description = "TCP ports open to the internet: HTTP/HTTPS gateway, UniFi inform, UniFi UI and guest portal passthrough."
  type        = list(number)
  default     = [80, 443, 8080, 8443, 8843]
}

variable "public_udp_ports" {
  description = "UDP ports open to the internet: UniFi STUN and discovery."
  type        = list(number)
  default     = [3478, 10001]
}

variable "image_file" {
  description = "Path to the .oci image archive produced by build-image.sh."
  type        = string
}

variable "ocpus" {
  description = "Talos node OCPUs. A1 Always Free is 4 OCPU across all instances, shared with the host."
  type        = number
  default     = 2
}

variable "memory_gbs" {
  description = "Talos node memory. A1 Always Free is 24 GB across all instances, shared with the host."
  type        = number
  default     = 12
}

variable "boot_volume_gbs" {
  description = "Boot volume size. Always Free allows 200 GB of block storage in total."
  type        = number
  default     = 100
}

variable "data_volume_gbs" {
  description = "Data volume for local-path PVCs. Counts toward the same 200 GB as the boot volume."
  type        = number
  default     = 50
}

variable "fcos_image_file" {
  description = "Path to the Fedora CoreOS oraclecloud aarch64 .qcow2 produced by fetch-fcos.sh."
  type        = string
}

variable "ssh_authorized_keys" {
  description = "SSH public keys for the host's core user."
  type        = list(string)
}

variable "host_ssh_cidrs" {
  description = "Sources allowed to reach SSH on the host. Empty once the host is reachable over NetBird."
  type        = list(string)
  default     = ["0.0.0.0/0"]
}

variable "host_tcp_ports" {
  description = "TCP ports open to the internet on the host: HTTP/HTTPS (Traefik for NetBird and its proxy), Omni SideroLink."
  type        = list(number)
  default     = [80, 443, 8090]
}

variable "host_udp_ports" {
  description = "UDP ports open to the internet on the host: NetBird STUN, Omni WireGuard."
  type        = list(number)
  default     = [3478, 50180]
}

variable "host_ocpus" {
  description = "Host OCPUs. A1 Always Free is 4 OCPU across all instances, shared with the Talos node."
  type        = number
  default     = 2
}

variable "host_memory_gbs" {
  description = "Host memory. A1 Always Free is 24 GB across all instances, shared with the Talos node."
  type        = number
  default     = 12
}

variable "host_boot_volume_gbs" {
  description = "Host boot volume. Counts toward the same 200 GB as the Talos boot and data volumes."
  type        = number
  default     = 50
}

variable "host_secrets" {
  description = "Vault secrets the container host reads, each stored as oci-host-<name>."
  type        = list(string)
  default = [
    "netbird-auth-secret",
    "netbird-store-encryption-key",
    "netbird-session-cookie-key",
    "netbird-owner-email",
    "netbird-owner-password",
    "authentik-secret-key",
    "authentik-postgres-password",
    "authentik-akadmin-password",
    "authentik-home-source-secret",
  ]
}
