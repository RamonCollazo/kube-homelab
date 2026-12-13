#!/usr/bin/env bash
set -euo pipefail

if [ "$(id -u)" -ne 0 ]; then
  echo "run this as root" >&2
  exit 1
fi

if [ "$#" -ne 1 ]; then
  echo "usage: $0 <vault OCID, terraform output host_vault_id>" >&2
  exit 1
fi

HERE="$(dirname "$(readlink -f "$0")")"

install -d -m 0700 /etc/oci-host
printf 'OCI_HOST_VAULT_ID=%s\n' "$1" > /etc/oci-host/host.env
chmod 0600 /etc/oci-host/host.env

install -m 0755 "$HERE/oci-host-fetch" /usr/local/bin/oci-host-fetch
install -m 0644 "$HERE/oci-host-deploy.service" "$HERE/oci-host-deploy.timer" /etc/systemd/system/
systemctl daemon-reload
systemctl enable --now oci-host-deploy.timer
