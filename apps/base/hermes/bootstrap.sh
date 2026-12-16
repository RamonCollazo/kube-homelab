#!/bin/sh
set -eu
umask 077

home=/opt/data/hermes
py=/opt/hermes/.venv/bin/python

mkdir -p "$home"
chmod 0700 "$home"
if [ "$(stat -c %u "$home")" != "$(id -u)" ]; then
  echo "bootstrap: $home is not owned by uid $(id -u)" >&2
  exit 1
fi

{ cat /secrets/env; echo; cat /config/instance.env; echo; cat /config/managed.env; } > /etc/hermes-managed/.env
cp /config/gitconfig /etc/hermes-managed/gitconfig
cd /opt/hermes
"$py" -c '
import json
from pathlib import Path
from utils import fast_safe_load

def merge(base, top):
    for key, value in top.items():
        if isinstance(value, dict) and isinstance(base.get(key), dict):
            merge(base[key], value)
        else:
            base[key] = value
    return base

instance = fast_safe_load(Path("/config/instance.yaml").read_text()) or {}
shared = fast_safe_load(Path("/config/config.yaml").read_text()) or {}
Path("/etc/hermes-managed/config.yaml").write_text(json.dumps(merge(instance, shared), indent=2) + "\n")
'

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

if [ ! -f "$home/config.yaml" ]; then
  "$py" -c 'from hermes_cli.config_defaults import DEFAULT_CONFIG; print("_config_version:", int(DEFAULT_CONFIG["_config_version"]))' > "$home/.config.yaml.seed"
  mv "$home/.config.yaml.seed" "$home/config.yaml"
fi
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

for list in /config/plugins-base /config/plugins; do
  [ -f "$list" ] || continue
  while read -r name ref; do
    case "$name" in "" | \#*) continue ;; esac
    marker="$home/plugins/.$name.ref"
    if [ -d "$home/plugins/$name" ] && [ "$(cat "$marker" 2>/dev/null)" = "$ref" ]; then
      continue
    fi
    force=""
    [ -d "$home/plugins/$name" ] && force="--force"
    if /opt/hermes/.venv/bin/hermes plugins install "$name" --ref "$ref" --enable --yes-deps $force </dev/null; then
      echo "$ref" > "$marker"
    else
      echo "bootstrap: plugin $name install failed, continuing" >&2
    fi
  done < "$list"
done

if ls "$home"/plugins/*/pyproject.toml >/dev/null 2>&1; then
  "$py" -c 'import pm; pm.sync_venv(explicit=True)'
fi

"$py" -m hermes_cli.default_plugins ensure --json --timeout 300 \
  || echo "bootstrap: default plugins not settled, continuing" >&2

"$py" /opt/hermes/tools/skills_sync.py \
  || echo "bootstrap: skills sync failed, continuing" >&2

echo "bootstrap: done"
