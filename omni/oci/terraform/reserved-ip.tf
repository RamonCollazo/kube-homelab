data "oci_core_vnic_attachments" "node" {
  compartment_id = local.compartment_id
  instance_id    = oci_core_instance.node.id
}

# A second private IP on the node's VNIC carries the reserved public IP, so both public IPs reach
# the node while DNS moves over. Talos configures it from patches/reserved-ip.yaml.
resource "oci_core_private_ip" "reserved" {
  vnic_id      = one(data.oci_core_vnic_attachments.node.vnic_attachments).vnic_id
  display_name = "${var.name}-reserved"
  ip_address   = var.reserved_private_ip
}

moved {
  from = oci_core_public_ip.host
  to   = oci_core_public_ip.reserved
}

resource "oci_core_public_ip" "reserved" {
  compartment_id = local.compartment_id
  display_name   = "${var.name}-host"
  lifetime       = "RESERVED"
  private_ip_id  = oci_core_private_ip.reserved.id

  # Public DNS, including a third party's zone, points at this address.
  lifecycle {
    prevent_destroy = true
  }
}
