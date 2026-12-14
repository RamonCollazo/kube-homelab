#!/usr/bin/env bash
set -euo pipefail

: "${OCI_HOST_VAULT_ID:?set OCI_HOST_VAULT_ID (from /etc/oci-host/host.env)}"

SRC="$(dirname "$(readlink -f "$0")")"
STATE=/var/lib/oci-host
QUADLETS=/etc/containers/systemd
ROUTES="$STATE/traefik-dynamic"

OCI_CLI_IMAGE=ghcr.io/oracle/oci-cli:20261209

vault_secret() {
  local value
  value="$(podman run --rm --network host "$OCI_CLI_IMAGE" \
    secrets secret-bundle get-secret-bundle-by-name \
    --auth instance_principal \
    --vault-id "$OCI_HOST_VAULT_ID" \
    --secret-name "oci-host-$1" \
    --query 'data."secret-bundle-content".content' \
    --raw-output | base64 -d)" || return 1
  if [ -z "$value" ] || [ "$value" = "unset" ]; then
    echo "vault secret oci-host-$1 has no value" >&2
    return 1
  fi
  printf '%s' "$value"
}

# Placeholders sit inside double-quoted YAML strings, so values are escaped for that context.
render_template() {
  local content name value names
  content="$(cat "$1")" || return 1
  mapfile -t names < <(grep -o '{{secret:[a-z0-9-]*}}' "$1" | sort -u | sed 's/^{{secret:\(.*\)}}$/\1/')
  for name in "${names[@]}"; do
    value="$(vault_secret "$name")" || return 1
    value="${value//\\/\\\\}"
    value="${value//\"/\\\"}"
    content="${content//"{{secret:$name}}"/"$value"}"
  done
  printf '%s\n' "$content"
}

install -d -m 0755 "$STATE/apps" "$STATE/hashes" "$ROUTES" "$QUADLETS"

changed=()
for app in "$SRC"/apps/*/; do
  name="$(basename "$app")"
  hash="$(cd "$app" && find . -type f -print0 | sort -z | xargs -0 sha256sum | sha256sum | cut -c1-16)"
  if [ "$hash" = "$(cat "$STATE/hashes/$name" 2>/dev/null || true)" ]; then
    continue
  fi

  echo "converging $name"
  rm -rf "$STATE/apps/$name"
  cp -a "$app" "$STATE/apps/$name"

  for unit in "$app"*.container "$app"*.volume "$app"*.network; do
    if [ -e "$unit" ]; then
      install -m 0644 "$unit" "$QUADLETS/"
    fi
  done

  if [ -f "${app}routes.yaml" ]; then
    install -m 0644 "${app}routes.yaml" "$ROUTES/$name.yaml"
    # Traefik relabels this mount only when it starts; a file written later must be labelled here.
    chcon -t container_file_t "$ROUTES/$name.yaml"
  fi

  for template in "$app"*.vault.*; do
    if [ -e "$template" ]; then
      base="$(basename "$template")"
      if ! rendered="$(render_template "$template")"; then
        echo "cannot render $base, leaving $name unchanged" >&2
        exit 1
      fi
      printf '%s\n' "$rendered" | podman secret create --replace "$name-${base%%.vault.*}" - >/dev/null
    fi
  done

  changed+=("$name:$hash")
done

if [ "${#changed[@]}" -eq 0 ]; then
  exit 0
fi

systemctl daemon-reload

for entry in "${changed[@]}"; do
  name="${entry%%:*}"
  for unit in "$SRC/apps/$name/"*.container; do
    if [ -e "$unit" ]; then
      systemctl restart "$(basename "${unit%.container}").service"
    fi
  done
  echo "${entry#*:}" > "$STATE/hashes/$name"
done
