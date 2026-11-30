path "secret/data/netbox" {
  capabilities = ["read"]
}

path "secret/data/netbox/*" {
  capabilities = ["read"]
}
