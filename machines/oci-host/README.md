# oci-host

Container host on the Oracle Cloud free tier: Fedora CoreOS (aarch64) with rootful Podman,
every app a set of [Quadlet](https://docs.podman.io/en/latest/markdown/podman-systemd.unit.5.html)
units. Not part of the Flux tree. The instance itself is Terraform in `omni/oci/terraform`
(`host.tf`).

## Layout

```
machines/oci-host/
├── deploy.sh             converges every app under apps/
├── deploy/               bootstrap, fetch script, systemd service and timer
└── apps/
    ├── traefik/          TLS (Let's Encrypt TLS-ALPN-01), routes from a file provider
    ├── netbird/          self-hosted NetBird: combined server and dashboard
    └── authentik/        Authentik (server, worker, PostgreSQL), the edge identity provider
```

## Continuous deployment

`oci-host-deploy.timer` runs every 5 minutes. `oci-host-fetch` downloads the `main` tarball
of this public repository from GitHub (Fedora CoreOS ships no git, and an anonymous download
needs no credentials) and unpacks this directory to `/var/lib/oci-host/src`. `deploy.sh` then
hashes each app directory and, for apps whose hash changed:

- copies the app to `/var/lib/oci-host/apps/<app>`, the stable path containers mount from
- installs its `.container`, `.volume` and `.network` files to `/etc/containers/systemd`
- installs its `routes.yaml` as `/var/lib/oci-host/traefik-dynamic/<app>.yaml`, which
  Traefik watches
- renders each `<file>.vault.<ext>` template from OCI Vault into the Podman secret `<app>-<file>`
- reloads systemd and restarts the app's containers

Merging to `main` lands on the host within about 5 minutes. Removing an app from the repo
does not remove it from the host.

## Secrets

Secret values live in OCI Vault, never in this repository. Terraform (`omni/oci/terraform/vault.tf`)
creates the vault, a software key and one secret per name in `var.host_secrets`, stored as
`oci-host-<name>` with a placeholder value. The real value is set out of band as a new
version, so it never enters the Terraform state:

```bash
oci vault secret update-base64 --secret-id <secret OCID> \
  --secret-content-content "$(printf '%s' "$VALUE" | base64 -w0)"
```

An app ships `<file>.vault.<ext>` templates whose values are `"{{secret:<name>}}"`, each inside a
double-quoted YAML string (a plain-text template such as `postgres-password.vault.txt` works
too, for values without `"` or `\`; rendered without a trailing newline, so one can feed a
`type=env` Podman secret). `deploy.sh` reads every referenced secret with the OCI CLI
container and the host's own identity (instance principal: the `oci-host` dynamic group matches
instances tagged `homelab.role = container-host`, and may read only `oci-host-*` secrets),
renders the file and stores it as the Podman secret `<app>-<file>`. A secret still holding the
placeholder stops the deploy before anything changes.

Rotating a value does not change the app's hash: delete `/var/lib/oci-host/hashes/<app>` to
redeploy it.

## Bootstrap

Once per host, as root, from a checkout of this directory:

```bash
sudo ./deploy/bootstrap.sh "$(terraform -chdir=omni/oci/terraform output -raw host_vault_id)"
```

It records the vault OCID in `/etc/oci-host/host.env`, installs the fetch script and enables
the timer. Rerun it after changing anything under `deploy/`: the timer updates apps, not itself.

## Exposure

The OCI network security group in `host.tf` admits 22/tcp (until NetBird access works),
80/tcp and 443/tcp (Traefik), 3478/udp (NetBird STUN), and 8090/tcp and 50180/udp (Omni).

## NetBird

- Dashboard and API: `https://netbird.raymondcollazo.com`
- The config has no `auth.owner`. NetBird passes `auth.owner.password` to its embedded Dex as
  a bcrypt hash, not a password, and rewrites the stored owner from it on every start, which
  would undo any password change made in the dashboard. The owner account already exists in
  `idp.db`. On a fresh data volume, add a bcrypt-hashed `auth.owner` for the first start only,
  or the dashboard's first visitor becomes the owner.
- `store.encryptionKey` cannot be recovered if lost. Its Vault secret is the only copy;
  OCI schedules secret deletion with a waiting period, so a deletion can still be cancelled.

## Authentik

- `https://sso.raymondcollazo.com`, the identity provider for services on this host
  (NetBird, later Omni). It runs here, not at home, so logins keep working when home is down.
- The compose setup from the Authentik docs as Quadlets: PostgreSQL on the `authentik`
  network only, the server on `authentik` and `edge`, the worker on `authentik`. No Docker
  socket: outposts, if ever needed, are deployed by hand.
- The secret key and database password come from Vault through `config.vault.yaml`, mounted
  in `/etc/authentik/config.d/`, and `postgres-password.vault.txt` for `POSTGRES_PASSWORD_FILE`.
- `akadmin` is the local break-glass admin; its password is the Vault secret
  `oci-host-authentik-akadmin-password`, passed as `AUTHENTIK_BOOTSTRAP_PASSWORD`. With it and
  `web.base_url` set, a fresh volume completes initial setup on first start; skipping the
  setup flow without them leaves `/` redirecting to a locked `/setup`. The staging Authentik
  is federated in as a login source, so day-to-day logins use the home accounts.
