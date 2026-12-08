# omni

Omni cluster templates for the Talos clusters, one directory per cluster, and the script that turns
a synced template into a Flux-managed cluster.

| Path | Cluster |
|---|---|
| `staging/` | `homelab-staging`, home (3 Raspberry Pi control planes, 3 workers) |
| `oci/` | `homelab-oci`, Oracle Cloud Always Free (single arm64 node); Terraform in `oci/terraform/` |

## bootstrap.sh

```sh
omni/bootstrap.sh --dry-run <cluster>   # check inputs, print the plan
omni/bootstrap.sh <cluster>
```

`<cluster>` is the directory name used across the repo: it reads `omni/<cluster>/cluster-template.yaml`,
installs Cilium from `infrastructure/controllers/<cluster>/cilium/values.yaml` at the chart version
in `infrastructure/controllers/base/cilium/release.yaml`, and bootstraps Flux at `clusters/<cluster>`.
Every path, version and the Git URL can be overridden; see `--help`.

Steps, each safe to re-run:

1. Validate and sync the Omni template, then wait for the Kubernetes API. Nodes stay NotReady
   until a CNI exists, so it does not wait for the cluster to be ready.
2. Write `~/.kube/<cluster>.yaml` with an Omni-issued service account. Works with a normal omniconfig
   or with `OMNI_ENDPOINT` + `OMNI_SERVICE_ACCOUNT_KEY` (devpods, CI), no browser login.
3. Install the Gateway API experimental CRDs and Cilium with Helm. Same chart and values as the
   Flux HelmRelease, so Flux adopts the release without changing it.
4. Create `flux-system/sops-age` from an age key file (`--age-key-file`, default
   `$SOPS_AGE_KEY_FILE` or `~/.config/sops/age/keys.txt`). Pass `-` to read the key from stdin
   (devpods hold no age key, so pipe it in for the run; it is never written to disk), or `none` to skip.
   Example, reusing another cluster's key:
   `kubectl --context <src> -n flux-system get secret sops-age -o jsonpath='{.data.age\.agekey}' | base64 -d | omni/bootstrap.sh --age-key-file - <cluster>`
5. `flux bootstrap` against the origin remote. GitHub token from `GITHUB_TOKEN`, `GH_TOKEN` or `gh auth token`.

Needs `omnictl`, `kubectl`, `helm`, `flux` and `git` (all in `mise.toml`).
