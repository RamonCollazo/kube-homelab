resource "oci_objectstorage_bucket" "images" {
  compartment_id = local.compartment_id
  namespace      = local.namespace
  name           = "${var.name}-images"
  access_type    = "NoPublicAccess"
}

resource "oci_objectstorage_bucket" "tfstate" {
  compartment_id = local.compartment_id
  namespace      = local.namespace
  name           = "${var.name}-tfstate"
  access_type    = "NoPublicAccess"
  versioning     = "Enabled"
}

resource "oci_objectstorage_object" "talos" {
  namespace = local.namespace
  bucket    = oci_objectstorage_bucket.images.name
  object    = basename(var.image_file)
  source    = var.image_file
}

resource "oci_core_image" "talos" {
  compartment_id = local.compartment_id
  display_name   = trimsuffix(basename(var.image_file), ".oci")

  image_source_details {
    source_type    = "objectStorageTuple"
    namespace_name = local.namespace
    bucket_name    = oci_objectstorage_bucket.images.name
    object_name    = oci_objectstorage_object.talos.object
  }

  timeouts {
    create = "60m"
  }
}
