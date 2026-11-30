#!/bin/sh
set -eu
export BAO_ADDR=https://openbao-active.openbao.svc.cluster.local:8200
export BAO_CACERT=/ca/ca.crt

BAO_TOKEN=$(bao write -field=token auth/kubernetes/login role=openbao-config jwt="$(cat /var/run/secrets/openbao/token)")
export BAO_TOKEN

case "$(bao secrets list)" in
  *"secret/ "*) ;;
  *) bao secrets enable -path=secret -version=2 kv ;;
esac

for f in /config/policy-*.hcl; do
  name=${f##*/policy-}
  bao policy write "${name%.hcl}" "$f"
done

for f in /config/role-*.json; do
  name=${f##*/role-}
  bao write "auth/kubernetes/role/${name%.json}" "@$f"
done

bao token revoke -self
