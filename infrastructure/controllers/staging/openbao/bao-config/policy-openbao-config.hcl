path "sys/mounts" {
  capabilities = ["read"]
}

path "sys/mounts/secret" {
  capabilities = ["create", "update", "read"]
}

path "sys/policies/acl/*" {
  capabilities = ["create", "update", "read", "list"]
}

path "auth/kubernetes/role/*" {
  capabilities = ["create", "update", "read", "list"]
}
