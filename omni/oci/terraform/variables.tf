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
  type    = number
  default = 2
}

variable "memory_gbs" {
  type    = number
  default = 12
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
