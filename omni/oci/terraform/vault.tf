resource "oci_kms_vault" "host" {
  compartment_id = local.compartment_id
  display_name   = "${var.name}-host"
  vault_type     = "DEFAULT"

  lifecycle {
    prevent_destroy = true
  }
}

resource "oci_kms_key" "host" {
  compartment_id      = local.compartment_id
  display_name        = "${var.name}-host-secrets"
  management_endpoint = oci_kms_vault.host.management_endpoint
  protection_mode     = "SOFTWARE"

  key_shape {
    algorithm = "AES"
    length    = 32
  }

  lifecycle {
    prevent_destroy = true
  }
}

# Terraform creates each secret with a placeholder and never reads it back; the real value is
# set out of band as a new secret version, so it stays out of the state file.
resource "oci_vault_secret" "cluster" {
  for_each = toset(var.cluster_secrets)

  compartment_id = local.compartment_id
  vault_id       = oci_kms_vault.host.id
  key_id         = oci_kms_key.host.id
  secret_name    = "oci-k8s-${each.value}"

  secret_content {
    content_type = "BASE64"
    content      = base64encode("unset")
  }

  lifecycle {
    ignore_changes = [secret_content]
  }
}
