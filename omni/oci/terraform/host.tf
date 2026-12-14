resource "oci_objectstorage_object" "fcos" {
  namespace = local.namespace
  bucket    = oci_objectstorage_bucket.images.name
  object    = basename(var.fcos_image_file)
  source    = var.fcos_image_file
}

resource "oci_core_image" "fcos" {
  compartment_id = local.compartment_id
  display_name   = trimsuffix(basename(var.fcos_image_file), ".qcow2")
  launch_mode    = "PARAVIRTUALIZED"

  image_source_details {
    source_type       = "objectStorageTuple"
    namespace_name    = local.namespace
    bucket_name       = oci_objectstorage_bucket.images.name
    object_name       = oci_objectstorage_object.fcos.object
    source_image_type = "QCOW2"
    operating_system  = "Linux"
  }

  timeouts {
    create = "60m"
  }
}

resource "oci_core_shape_management" "fcos_a1" {
  compartment_id = local.compartment_id
  image_id       = oci_core_image.fcos.id
  shape_name     = "VM.Standard.A1.Flex"
}

data "oci_core_compute_global_image_capability_schemas" "global" {}

# A QCOW2 import defaults to BIOS, which A1 (arm64) cannot boot, and an
# instance cannot override the firmware, so the image itself declares UEFI.
resource "oci_core_compute_image_capability_schema" "fcos" {
  compartment_id                                      = local.compartment_id
  image_id                                            = oci_core_image.fcos.id
  compute_global_image_capability_schema_version_name = data.oci_core_compute_global_image_capability_schemas.global.compute_global_image_capability_schemas[0].current_version_name

  schema_data = {
    "Compute.Firmware" = jsonencode({
      descriptorType = "enumstring"
      source         = "IMAGE"
      defaultValue   = "UEFI_64"
      values         = ["UEFI_64"]
    })
  }
}

data "ct_config" "host" {
  strict = true
  content = templatefile("${path.module}/host.bu", {
    hostname            = "${var.name}-host"
    ssh_authorized_keys = var.ssh_authorized_keys
  })
}

resource "oci_core_network_security_group" "host" {
  compartment_id = local.compartment_id
  vcn_id         = oci_core_vcn.this.id
  display_name   = "${var.name}-host"
}

resource "oci_core_network_security_group_security_rule" "host_egress" {
  network_security_group_id = oci_core_network_security_group.host.id
  direction                 = "EGRESS"
  protocol                  = "all"
  destination               = "0.0.0.0/0"
  destination_type          = "CIDR_BLOCK"
}

resource "oci_core_network_security_group_security_rule" "host_ssh" {
  for_each = toset(var.host_ssh_cidrs)

  network_security_group_id = oci_core_network_security_group.host.id
  description               = "tcp/22 from ${each.value}"
  direction                 = "INGRESS"
  protocol                  = "6"
  source                    = each.value
  source_type               = "CIDR_BLOCK"

  tcp_options {
    destination_port_range {
      min = 22
      max = 22
    }
  }
}

resource "oci_core_network_security_group_security_rule" "host_tcp" {
  for_each = toset([for p in var.host_tcp_ports : tostring(p)])

  network_security_group_id = oci_core_network_security_group.host.id
  description               = "tcp/${each.value}"
  direction                 = "INGRESS"
  protocol                  = "6"
  source                    = "0.0.0.0/0"
  source_type               = "CIDR_BLOCK"

  tcp_options {
    destination_port_range {
      min = tonumber(each.value)
      max = tonumber(each.value)
    }
  }
}

resource "oci_core_network_security_group_security_rule" "host_udp" {
  for_each = toset([for p in var.host_udp_ports : tostring(p)])

  network_security_group_id = oci_core_network_security_group.host.id
  description               = "udp/${each.value}"
  direction                 = "INGRESS"
  protocol                  = "17"
  source                    = "0.0.0.0/0"
  source_type               = "CIDR_BLOCK"

  udp_options {
    destination_port_range {
      min = tonumber(each.value)
      max = tonumber(each.value)
    }
  }
}

resource "oci_core_instance" "host" {
  compartment_id      = local.compartment_id
  availability_domain = local.availability_domain
  display_name        = "${var.name}-host"
  shape               = "VM.Standard.A1.Flex"

  shape_config {
    ocpus         = var.host_ocpus
    memory_in_gbs = var.host_memory_gbs
  }

  source_details {
    source_type             = "image"
    source_id               = oci_core_image.fcos.id
    boot_volume_size_in_gbs = var.host_boot_volume_gbs
  }

  create_vnic_details {
    subnet_id        = oci_core_subnet.public.id
    assign_public_ip = false
    hostname_label   = "${var.name}-host"
    nsg_ids          = [oci_core_network_security_group.host.id]
  }

  metadata = {
    user_data = base64encode(data.ct_config.host.rendered)
  }

  agent_config {
    are_all_plugins_disabled = true
    is_management_disabled   = true
    is_monitoring_disabled   = true
  }

  defined_tags = { "homelab.role" = "container-host" }

  preserve_boot_volume = false

  # Ignition runs on first boot only and Zincati updates FCOS in place, so neither a newer image
  # nor an edited Butane config may replace the host.
  lifecycle {
    ignore_changes = [source_details[0].source_id, metadata, defined_tags["Oracle-Tags.CreatedBy"], defined_tags["Oracle-Tags.CreatedOn"]]
  }

  # The Talos node must shrink before the host fits in the A1 free quota.
  depends_on = [oci_core_shape_management.fcos_a1, oci_core_compute_image_capability_schema.fcos, oci_core_instance.node]
}

data "oci_core_vnic_attachments" "host" {
  compartment_id = local.compartment_id
  instance_id    = oci_core_instance.host.id
}

data "oci_core_private_ips" "host" {
  vnic_id = one(data.oci_core_vnic_attachments.host.vnic_attachments).vnic_id
}

resource "oci_core_public_ip" "host" {
  compartment_id = local.compartment_id
  display_name   = "${var.name}-host"
  lifetime       = "RESERVED"
  private_ip_id  = one([for ip in data.oci_core_private_ips.host.private_ips : ip.id if ip.is_primary])

  # Public DNS, including a third party's zone, points at this address.
  lifecycle {
    prevent_destroy = true
  }
}
