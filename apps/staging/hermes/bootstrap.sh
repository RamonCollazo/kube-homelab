#!/bin/sh
set -eu
umask 077

home=/opt/data
py=/opt/hermes/.venv/bin/python

{ cat /secrets/env; echo; cat /config/managed.env; } > /etc/hermes-managed/.env
cp /config/config.yaml /etc/hermes-managed/config.yaml

for f in config.yaml SOUL.md .env; do
  if [ -L "$home/$f" ]; then
    echo "bootstrap: refusing symlinked $home/$f" >&2
    exit 1
  fi
done

mkdir -p /tmp/hermes-runtime
for d in backups cron sessions logs hooks memories skills skins plans workspace home pairing platforms/pairing; do
  mkdir -p "$home/$d"
done

[ -f "$home/config.yaml" ] || cp /opt/hermes/cli-config.yaml.example "$home/config.yaml"
[ -f "$home/SOUL.md" ] || cp /opt/hermes/docker/SOUL.md "$home/SOUL.md"

"$py" /opt/hermes/scripts/docker_config_migrate.py \
  || echo "bootstrap: config migration failed, continuing" >&2

"$py" -c '
from pathlib import Path
from hermes_cli.runtime_state import collect_generations
from pm.environments import install_state_dir
from pm.recovery import refresh_dependencies
from pm.runtime import collect_runtime_generations
root = Path("/opt/hermes")
print("bootstrap: dependency environment:", refresh_dependencies(root))
collect_generations(root)
collect_runtime_generations(install_state_dir(root) / "pm-runtime")
' || echo "bootstrap: dependency refresh failed, continuing" >&2

"$py" -m hermes_cli.default_plugins ensure --json --timeout 300 \
  || echo "bootstrap: default plugins not settled, continuing" >&2

"$py" /opt/hermes/tools/skills_sync.py \
  || echo "bootstrap: skills sync failed, continuing" >&2

echo "bootstrap: done"
