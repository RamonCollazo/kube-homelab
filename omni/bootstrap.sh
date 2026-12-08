#!/usr/bin/env bash
# Bootstraps a Talos cluster managed by Omni into a Flux-managed cluster:
#   1. sync the Omni cluster template and wait for the Kubernetes API
#   2. write a kubeconfig (Omni service account, works with omniconfig or OMNI_SERVICE_ACCOUNT_KEY)
#   3. install Gateway API CRDs and Cilium from the same chart and values Flux will manage
#   4. create the SOPS age secret from a key file
#   5. flux bootstrap
# Every step is safe to re-run. Run with --help for options.
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo_root="$(dirname "$script_dir")"

usage() {
  cat <<EOF
Usage: $(basename "$0") [options] <cluster>

<cluster> is the directory name used across the repo:
  omni/<cluster>/cluster-template.yaml                   Omni cluster template
  clusters/<cluster>                                     Flux path
  infrastructure/controllers/<cluster>/cilium/values.yaml Cilium values (the ones Flux uses)

Options (defaults in brackets):
  --template FILE           Omni cluster template [omni/<cluster>/cluster-template.yaml]
  --flux-path PATH          Flux path in the repo [clusters/<cluster>]
  --cilium-values FILE      Cilium Helm values [infrastructure/controllers/<cluster>/cilium/values.yaml]
  --cilium-version VERSION  Cilium chart version [from infrastructure/controllers/base/cilium/release.yaml]
  --gateway-api TAG|none    Gateway API experimental CRDs [from infrastructure/controllers/base/gateway-api/repository.yaml]
  --age-key-file FILE|-|none
                            age private key for SOPS; - reads stdin, so the key never
                            touches disk [\$SOPS_AGE_KEY_FILE or ~/.config/sops/age/keys.txt]
  --sops-secret NAME        Secret in flux-system holding the age key [sops-age]
  --git-url URL             Repo Flux syncs from [origin remote, as https]
  --branch BRANCH           Branch Flux syncs from [main]
  --kube-user NAME          Kubernetes service account Omni creates for the kubeconfig [omni-bootstrap]
  --kubeconfig FILE         Where to write the kubeconfig [~/.kube/<cluster>.yaml]
  --timeout SECONDS         Wait for the Kubernetes API [1800]
  --dry-run                 Check inputs and print the plan, change nothing
  -h, --help

Credentials:
  Omni     omniconfig, or OMNI_ENDPOINT + OMNI_SERVICE_ACCOUNT_KEY (devpods, CI)
  Git      GitHub: GITHUB_TOKEN, else GH_TOKEN, else 'gh auth token'
           other hosts: GIT_USERNAME (default git) + GIT_PASSWORD
EOF
}

log() { printf '\n==> %s\n' "$*"; }
die() { printf 'error: %s\n' "$*" >&2; exit 1; }

need() {
  for cmd in "$@"; do
    command -v "$cmd" >/dev/null 2>&1 || die "missing dependency: $cmd"
  done
}

yaml_field() {
  # yaml_field <file> <key>: first "key: value" in the file, quotes stripped
  sed -nE "s/^[[:space:]]*$2:[[:space:]]*['\"]?([^'\"[:space:]]+)['\"]?.*/\1/p" "$1" | head -n1
}

cluster=""
template=""
flux_path=""
cilium_values=""
cilium_version=""
gateway_api=""
age_key_file="${SOPS_AGE_KEY_FILE:-$HOME/.config/sops/age/keys.txt}"
sops_secret="sops-age"
git_url=""
branch="main"
kube_user="omni-bootstrap"
kubeconfig=""
timeout=1800
dry_run=false

while [[ $# -gt 0 ]]; do
  case "$1" in
    --template) template="$2"; shift 2 ;;
    --flux-path) flux_path="$2"; shift 2 ;;
    --cilium-values) cilium_values="$2"; shift 2 ;;
    --cilium-version) cilium_version="$2"; shift 2 ;;
    --gateway-api) gateway_api="$2"; shift 2 ;;
    --age-key-file) age_key_file="$2"; shift 2 ;;
    --sops-secret) sops_secret="$2"; shift 2 ;;
    --git-url) git_url="$2"; shift 2 ;;
    --branch) branch="$2"; shift 2 ;;
    --kube-user) kube_user="$2"; shift 2 ;;
    --kubeconfig) kubeconfig="$2"; shift 2 ;;
    --timeout) timeout="$2"; shift 2 ;;
    --dry-run) dry_run=true; shift ;;
    -h | --help) usage; exit 0 ;;
    -*) die "unknown option: $1 (see --help)" ;;
    *) [[ -z "$cluster" ]] || die "only one cluster at a time"; cluster="$1"; shift ;;
  esac
done
[[ -n "$cluster" ]] || { usage >&2; exit 1; }

template="${template:-$repo_root/omni/$cluster/cluster-template.yaml}"
flux_path="${flux_path:-clusters/$cluster}"
cilium_values="${cilium_values:-$repo_root/infrastructure/controllers/$cluster/cilium/values.yaml}"
kubeconfig="${kubeconfig:-$HOME/.kube/$cluster.yaml}"

if [[ -z "$cilium_version" ]]; then
  release="$repo_root/infrastructure/controllers/base/cilium/release.yaml"
  [[ -f "$release" ]] || die "no --cilium-version and $release not found"
  cilium_version="$(yaml_field "$release" version)"
fi
if [[ -z "$gateway_api" ]]; then
  gw_repo="$repo_root/infrastructure/controllers/base/gateway-api/repository.yaml"
  gateway_api="$([[ -f "$gw_repo" ]] && yaml_field "$gw_repo" tag || echo none)"
fi
if [[ -z "$git_url" ]]; then
  git_url="$(git -C "$repo_root" remote get-url origin 2>/dev/null)" ||
    die "cannot read the origin remote in $repo_root; pass --git-url"
  git_url="$(sed -E 's#^git@([^:]+):#https://\1/#; s#^ssh://git@([^/]+)/#https://\1/#; s#^(https?://)[^/@]*@#\1#; s#\.git$##' <<<"$git_url")"
fi

[[ -f "$template" ]] || die "template not found: $template"
[[ -f "$cilium_values" ]] || die "Cilium values not found: $cilium_values (Flux must manage Cilium with the same file)"
age_key=""
case "$age_key_file" in
  none) ;;
  -) age_key="$(cat)" ;;
  *)
    [[ -r "$age_key_file" ]] || die "age key file not readable: $age_key_file (use --age-key-file FILE, - for stdin, or none)"
    age_key="$(<"$age_key_file")"
    ;;
esac
if [[ "$age_key_file" != none ]]; then
  grep -q '^AGE-SECRET-KEY-' <<<"$age_key" || die "no AGE-SECRET-KEY in the age key input"
fi

cluster_name="$(awk '/^kind:[[:space:]]*Cluster/{c=1} c && /^name:/{print $2; exit}' "$template")"
[[ -n "$cluster_name" ]] || die "no 'kind: Cluster' name in $template"

need omnictl kubectl helm flux git

git_host="$(sed -E 's#^https?://([^/]+)/.*#\1#' <<<"$git_url")"
if [[ "$git_host" == github.com ]]; then
  export GITHUB_TOKEN="${GITHUB_TOKEN:-${GH_TOKEN:-$(gh auth token 2>/dev/null || true)}}"
  [[ -n "$GITHUB_TOKEN" ]] || die "no GitHub token: set GITHUB_TOKEN or log in with gh"
else
  [[ -n "${GIT_PASSWORD:-}" ]] || die "set GIT_PASSWORD (and GIT_USERNAME) for $git_host"
fi

cat <<EOF
cluster         $cluster_name
template        ${template#"$repo_root"/}
kubeconfig      $kubeconfig
cilium          $cilium_version, ${cilium_values#"$repo_root"/}
gateway api     $gateway_api
sops secret     $(case "$age_key_file" in none) echo skipped ;; -) echo "flux-system/$sops_secret from stdin" ;; *) echo "flux-system/$sops_secret from $age_key_file" ;; esac)
flux            $git_url $branch $flux_path
EOF
if $dry_run; then
  printf '\ndry run: nothing changed\n'
  exit 0
fi

log "Syncing Omni cluster template"
omnictl cluster template validate -f "$template"
omnictl cluster template sync -f "$template"

log "Waiting for the Kubernetes API (CNI comes later, so nodes stay NotReady for now)"
mkdir -p "$(dirname "$kubeconfig")"
deadline=$((SECONDS + timeout))
until omnictl kubeconfig "$kubeconfig" -c "$cluster_name" --service-account --user "$kube_user" \
  --force-context-name "$cluster" --merge=false --force >/dev/null 2>&1 &&
  kubectl --kubeconfig "$kubeconfig" get --raw /readyz >/dev/null 2>&1; do
  ((SECONDS < deadline)) || die "Kubernetes API not ready after ${timeout}s; check 'omnictl cluster status $cluster_name'"
  sleep 15
done
chmod 600 "$kubeconfig"
export KUBECONFIG="$kubeconfig"
kubectl get nodes -o wide

if [[ "$gateway_api" != none ]]; then
  log "Installing Gateway API $gateway_api CRDs (experimental channel)"
  kubectl apply --server-side --field-manager=kustomize-controller \
    -k "https://github.com/kubernetes-sigs/gateway-api//config/crd/experimental?ref=$gateway_api"
fi

log "Installing Cilium $cilium_version (Flux adopts this Helm release later)"
helm upgrade --install cilium cilium --repo https://helm.cilium.io \
  --version "$cilium_version" --namespace kube-system \
  --values "$cilium_values" --wait --timeout 15m
kubectl wait --for=condition=Ready nodes --all --timeout=10m

if [[ "$age_key_file" != none ]]; then
  log "Creating flux-system/$sops_secret from the age key file"
  kubectl create namespace flux-system --dry-run=client -o yaml | kubectl apply -f -
  printf '%s\n' "$age_key" |
    kubectl -n flux-system create secret generic "$sops_secret" \
      --from-file=age.agekey=/dev/stdin --dry-run=client -o yaml | kubectl apply -f -
fi

log "Bootstrapping Flux"
if [[ "$git_host" == github.com ]]; then
  repo_path="$(sed -E 's#^https://github.com/##' <<<"$git_url")"
  owner="${repo_path%%/*}"
  personal=()
  [[ "$(gh api "users/$owner" --jq .type 2>/dev/null || echo User)" == User ]] && personal=(--personal)
  flux bootstrap github --token-auth \
    --owner="$owner" --repository="${repo_path#*/}" --branch="$branch" --path="$flux_path" \
    "${personal[@]}"
else
  flux bootstrap git --token-auth --url="$git_url" --branch="$branch" --path="$flux_path" \
    --username="${GIT_USERNAME:-git}" --password="$GIT_PASSWORD"
fi

log "Done. Watch the rollout with: KUBECONFIG=$kubeconfig flux get kustomizations --watch"
