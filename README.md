# 🏡 Kubernetes Homelab

This repository is the **single source of truth** for my personal Kubernetes homelab clusters, managed entirely through **GitOps**. Every piece of infrastructure, every operator, and every application is defined as code right here.

## Introduction

As a Kubernetes enthusiast, my homelab is where I:

  * **Test and validate** modern, production-grade tools.
  * **Take ownership** of the entire application lifecycle, from deployment to backup and security.
  * **Enforce best practices** like infrastructure immutability, GitOps principles, and automated dependency management.

If you are on your own homelab journey, I hope this repository serves as a valuable resource and source of inspiration\!

-----

## Cluster Architecture

This repository manages **three clusters**, all reconciled by the same Flux GitOps workflow from this monorepo:

  * **staging**: the multi-node Talos cluster at home that runs most apps.
  * **oci**: a single-node Talos cluster on Oracle Cloud Always Free for apps that need a direct public IP or must stay up independently of the home network.
  * **racknerd**: a single-node k3s VPS that acts as the public HTTPS entry point, proxying traffic to the staging cluster's gateway.

### ⚙️ Core Technologies & Principles

| Category | Tool / Technology | Purpose |
| :--- | :--- | :--- |
| **Operating System** | **Talos Linux** | Immutable, minimal, and secure OS designed specifically for Kubernetes (staging and oci). |
| **Cluster Management** | **Omni** | Manages the Talos clusters, their machine config patches, and upgrades. |
| **GitOps Engine** | **FluxCD** | Continuously reconciles the cluster state with this repository. |
| **CNI & Gateway** | **Cilium** | eBPF-based networking, and acting as the **Gateway Controller**. |
| **Storage (CSI)** | **Rook-Ceph** | Provides highly available, distributed storage across my nodes. |
| **Database** | **CloudNativePG** | Postgres operator for reliable, declarative PostgreSQL clusters, backed up to RustFS with the barman-cloud plugin. |
| **Cache / Queue** | **Valkey** | Redis-compatible in-memory store for cache, queues, and sessions, one instance per app. |
| **Zero Trust Access** | **Cloudflare Zero Trust** | Secure remote access/tunneling to internal services without exposing the network. |
| **Identity & Access** | **Authentik** | SSO/IdP for centralized authentication and fine-grained authorization. |
| **Secrets Management** | **SOPS** and **OpenBao** | SOPS encrypts secrets in Git with an Age key; OpenBao serves runtime secrets through the Secrets Store CSI driver. |
| **TLS** | **cert-manager** | Automated certificate issuance and renewal. |

### 📂 Repository Structure (Monorepo)

The cluster state is defined using a **monorepo** structure, which allows for a clear separation between core cluster components and end-user applications.

```
.
├── apps/
│   ├── base/          # App HelmRelease + HelmRepository definitions
│   ├── staging/       # Staging overlays: secrets, DB clusters, Valkey, routes, values
│   ├── oci/           # OCI overlays: WordPress sites and the Unifi Network Application
│   └── racknerd/      # Racknerd overlays: the public HTTPS proxy to staging
├── infrastructure/
│   ├── controllers/
│   │   ├── base/      # Shared operators (Cilium, CNPG, Rook-Ceph, cert-manager, etc.)
│   │   ├── staging/   # Staging-specific controller overrides
│   │   ├── oci/       # OCI-specific controllers (local-path, MariaDB, MongoDB, etc.)
│   │   └── racknerd/  # Racknerd-specific controller overrides
│   └── configs/
│       ├── staging/   # Staging cluster config (gateway, cloudflared, OpenBao, etc.)
│       ├── oci/       # OCI cluster config (gateway, TLS)
│       └── racknerd/  # Racknerd cluster config (gateway, TLS)
├── monitoring/
│   └── controllers/
│       ├── base/      # Monitoring stack (kube-prometheus-stack, smartctl-exporter, Hubble UI)
│       └── staging/   # Staging-specific monitoring values and overrides
├── omni/
│   ├── staging/       # Staging cluster template and Talos machine config patches
│   └── oci/           # OCI cluster template, Talos image build, and Terraform
├── clusters/
│   ├── staging/       # Flux entrypoint for the staging cluster
│   ├── oci/           # Flux entrypoint for the oci cluster
│   └── racknerd/      # Flux entrypoint for the racknerd cluster
├── machines/          # Host-level Docker Compose apps outside Flux (self-hosted Omni)
└── scripts/           # Repo tooling (SOPS encryption check, setup)
```

### 🔒 Secrets Management

All sensitive configuration data is committed to this public repository in an **encrypted** state using **SOPS (Secrets OPerationS)** with **Age Encryption**. The Flux controllers securely decrypt these files at runtime using a private key stored only within the cluster. On staging, some apps read their secrets at runtime from **OpenBao** through the **Secrets Store CSI driver** instead.

---

## 💻 Hardware

### Staging Cluster (Home)

A hybrid architecture balancing a low-power control plane with dedicated worker nodes for stateful and resource-intensive workloads.

| Device | CPU & Memory | Storage | OS | Role |
| :--- | :--- | :--- | :--- | :--- |
| **Raspberry Pi 4** | 8GB RAM | 1 x 256GB SD | **Talos Linux** | **Control Plane** |
| **Raspberry Pi 4** | 8GB RAM | 1 x 256GB SD | **Talos Linux** | **Control Plane** |
| **Raspberry Pi 4** | 8GB RAM | 1 x 256GB SD | **Talos Linux** | **Control Plane** |
| **Lenovo ThinkStation Mini P330** | i7-8700T / 64GB RAM | 1 x 128GB NVME, 1 x 1TB NVME | **Talos Linux** | **Worker Node** |
| **Lenovo ThinkStation Mini P330** | i7-8700T / 16GB RAM | 1 x 128GB NVME, 1 x 1TB NVME | **Talos Linux** | **Worker Node** |
| **Lenovo ThinkStation Mini P330** | i7-8700T / 16GB RAM | 1 x 128GB NVME, 1 x 1TB NVME | **Talos Linux** | **Worker Node** |

### OCI Cluster (Oracle Cloud Always Free)

A single-node cluster that works around CGNAT at home. It hosts applications that require direct public IP access (which Cloudflare tunnels cannot provide, e.g. UDP-based protocols) and services that must stay online independently of the home network.

| Device | CPU & Memory | Storage | OS | Role |
| :--- | :--- | :--- | :--- | :--- |
| **VM.Standard.A1.Flex (arm64)** | 4 OCPU / 24GB RAM | 100GB boot, 50GB data volume | **Talos Linux** | **Single-node cluster** |

### Racknerd Cluster (VPS)

A single-node cloud VPS that serves as the public HTTPS entry point and proxies requests to the staging cluster's gateway.

| Device | CPU & Memory | OS | Role |
| :--- | :--- | :--- | :--- |
| **KVM VPS (RackNerd)** | 6 vCPU / 8GB RAM | **Ubuntu 24.04** | **Single-node k3s** |

---

## 🚀 Installed Apps & Infrastructure

### Staging Apps

These are the end-user applications currently deployed on the staging cluster.

| | Name | Description |
| :---: | :--- | :--- |
| <img src="https://cdn.jsdelivr.net/gh/walkxcode/dashboard-icons/png/actual-budget.png" height="40"/> | **ActualBudget** | Local-first personal finance and budgeting tool. |
| <img src="https://cdn.jsdelivr.net/gh/walkxcode/dashboard-icons/png/forgejo.png" height="40"/> | **Forgejo** | Self-hosted Git forge with OIDC login via Authentik. |
| <img src="https://cdn.jsdelivr.net/gh/walkxcode/dashboard-icons/png/freshrss.png" height="40"/> | **FreshRSS** | Lightweight, multi-user RSS aggregator and reader. |
| <img src="https://cdn.jsdelivr.net/gh/walkxcode/dashboard-icons/png/gramps.png" height="40"/> | **GrampsWeb** | Web frontend for the Gramps genealogy application. |
| <img src="https://github.com/NousResearch.png" height="40"/> | **Hermes Agent** | Self-hosted AI companion agent with persistent memory. |
| <img src="https://github.com/vectorize-io.png" height="40"/> | **Hindsight** | Long-term memory service for AI agents, backed by PostgreSQL with pgvector. |
| <img src="https://cdn.jsdelivr.net/gh/walkxcode/dashboard-icons/png/homepage.png" height="40"/> | **Homepage** | Self-hosted homelab dashboard with service tiles, widgets, and health checks. |
| <img src="https://cdn.jsdelivr.net/gh/walkxcode/dashboard-icons/png/immich.png" height="40"/> | **Immich** | Self-hosted photo and video backup with ML-powered search and face recognition. |
| <img src="https://cdn.jsdelivr.net/gh/walkxcode/dashboard-icons/png/jellyfin.png" height="40"/> | **Jellyfin** | Media server with NVIDIA GPU transcoding and live TV guide data. |
| <img src="https://cdn.jsdelivr.net/gh/walkxcode/dashboard-icons/png/kavita.png" height="40"/> | **Kavita** | Self-hosted digital library for manga, comics, and books. |
| <img src="https://cdn.jsdelivr.net/gh/walkxcode/dashboard-icons/png/kiwix.png" height="40"/> | **Kiwix** | Offline reader for Wikipedia and other ZIM content. |
| <img src="https://cdn.jsdelivr.net/gh/walkxcode/dashboard-icons/png/linkwarden.png" height="40"/> | **Linkwarden** | Self-hosted, collaborative bookmark manager with archiving and tags. |
| <img src="https://cdn.jsdelivr.net/gh/walkxcode/dashboard-icons/png/mattermost.png" height="40"/> | **Mattermost** | Open-source team messaging and collaboration platform. |
| <img src="https://cdn.jsdelivr.net/gh/walkxcode/dashboard-icons/png/n8n.png" width="64"/> | **n8n** | Workflow automation platform with a visual node editor. |
| <img src="https://cdn.jsdelivr.net/gh/walkxcode/dashboard-icons/png/netbox.png" height="40"/> | **NetBox** | Network source of truth for IPAM, DCIM, and infrastructure documentation. |
| <img src="https://cdn.jsdelivr.net/gh/walkxcode/dashboard-icons/png/nextcloud.png" width="64"/> | **Nextcloud** | Self-hosted file sync, sharing, and collaboration platform. |
| <img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/notebook-lm.png" height="40"/> | **NotebookLM MCP** | MCP server that gives AI agents access to Google NotebookLM. |
| <img src="https://cdn.jsdelivr.net/gh/walkxcode/dashboard-icons/png/obsidian.png" height="40"/> | **Obsidian LiveSync** | CouchDB backend for syncing Obsidian vaults across devices. |

Open WebUI and Paperless-ngx are defined in `apps/` but currently disabled.

### OCI Apps

Applications running on `homelab-oci` (single Talos node on OCI Always Free), requiring a direct public IP or high availability independent of the home network.

| | Name | Description |
| :---: | :--- | :--- |
| <img src="https://cdn.jsdelivr.net/gh/walkxcode/dashboard-icons/png/unifi.png" height="40"/> | **Unifi Network Application** | Manages and monitors Unifi network devices at home over a direct public IP (bypasses CGNAT), backed by the MongoDB operator. |
| <img src="https://cdn.jsdelivr.net/gh/walkxcode/dashboard-icons/png/wordpress.png" height="40"/> | **WordPress** | Three always-on WordPress sites (capstone, smartrenergy, sietejoyeria) on the MariaDB operator. |

### Racknerd Apps

| | Name | Description |
| :---: | :--- | :--- |
| <img src="https://cdn.jsdelivr.net/gh/walkxcode/dashboard-icons/png/cilium.png" height="40"/> | **Staging Cluster Proxy** | Gateway API route that forwards public HTTPS traffic to the staging cluster's gateway. |

### Infrastructure

These are the essential cluster-wide services and operators that enable the entire environment.

| | Name | Category | Description |
| :---: | :--- | :--- | :--- |
| <img src="https://cdn.jsdelivr.net/gh/walkxcode/dashboard-icons/png/cilium.png" height="40"/> | **Cilium** | Networking/Gateway | Provides CNI capabilities and acts as the **Gateway Controller** for all incoming traffic via eBPF. |
| <img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/rook.png" height="40"/> | **Rook-Ceph** | Storage | Manages highly available, distributed storage layer using the disks on the worker nodes. |
| <img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/kubernetes.png" height="40"/> | **local-path-provisioner** | Storage | Node-local persistent volumes on the single-node OCI cluster. |
| <img src="https://cdn.brandfetch.io/id-MW8B1On/w/400/h/400/theme/dark/icon.png?c=1bxid64Mup7aczewSAYMX&t=1771339352186" height="40"/> | **CloudNativePG** | Database | Kubernetes-native PostgreSQL operator and HA clusters, with nightly backups and WAL archiving to RustFS through the barman-cloud plugin. |
| <img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/mariadb.png" height="40"/> | **MariaDB Operator** | Database | Declarative MariaDB databases for the WordPress sites on OCI. |
| <img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/mongodb.png" height="40"/> | **MongoDB Operator** | Database | MongoDB Community database for the Unifi Network Application on OCI. |
| <img src="https://avatars.githubusercontent.com/u/164458127?v=4" height="40"/> | **Valkey** | Cache/Queue | Redis-compatible in-memory store used for cache, session, and queue workloads, one instance per app from the official Valkey Helm chart. |
| <img src="https://cdn.jsdelivr.net/gh/walkxcode/dashboard-icons/png/cert-manager.png" height="40"/> | **cert-manager** | TLS | Automated TLS certificate management for internal and external services. |
| <img src="https://cdn.jsdelivr.net/gh/walkxcode/dashboard-icons/png/nvidia.png" height="40"/> | **NVIDIA Device Plugin** | GPU | Exposes GPU resources to Kubernetes workloads (used by Jellyfin for transcoding). |
| <img src="https://github.com/kubevirt.png" height="40"/> | **KubeVirt** | Virtualization | Runs virtual machines alongside containers on the staging cluster. |
| <img src="https://cdn.jsdelivr.net/gh/walkxcode/dashboard-icons/png/prometheus.png" height="40"/> | **kube-prometheus-stack** | Monitoring/Observability | Full Prometheus metrics and alerting stack with Grafana for visualization. |
| <img src="https://cdn.brandfetch.io/idY88QL3WO/w/150/h/40/theme/light/logo.png?c=1bxid64Mup7aczewSAYMX&t=1766799454821" width="64"/> | **smartctl-exporter** | Monitoring/Observability | Exports NVMe/disk SMART health metrics to Prometheus. |
| <img src="https://cdn.jsdelivr.net/gh/walkxcode/dashboard-icons/png/cilium.png" height="40"/> | **Hubble UI** | Monitoring/Observability | Visualizes Cilium network flows between workloads. |
| <img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/kubernetes.png" height="40"/> | **metrics-server** | Monitoring/Observability | Resource metrics for `kubectl top` and autoscaling. |
| <img src="https://cdn.jsdelivr.net/gh/walkxcode/dashboard-icons/png/cloudflare.png" width="64"/> | **Cloudflare Zero Trust** | Networking/Security | Secure, identity-aware access to internal apps over Cloudflare Tunnels. |
| <img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/netbird.png" height="40"/> | **NetBird** | Networking | WireGuard-based mesh VPN with in-cluster routing peers, managed by the NetBird operator, for private access to the cluster network. |
| <img src="https://cdn.jsdelivr.net/gh/walkxcode/dashboard-icons/png/authentik.png" height="40"/> | **Authentik** | Identity/Access | SSO/IdP for apps; OIDC/SAML providers with policy-driven access. |
| <img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/openbao.png" height="40"/> | **OpenBao** | Secrets | Secrets manager whose secrets reach pods through the Secrets Store CSI driver. |
| <img src="https://github.com/agentgateway.png" height="40"/> | **agentgateway** | AI Gateway | Gateway for LLM and MCP traffic, with client authentication and policies. |
| <img src="https://github.com/kagent-dev.png" height="40"/> | **kagent** | AI Agents | Kubernetes-native framework for running AI agents in the cluster. |
| <img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/rustfs.png" width="64"/> | **RustFS** | Storage | S3-compatible object storage for PostgreSQL backups, OpenBao snapshots, and application data. |
| <img src="https://cdn.jsdelivr.net/gh/walkxcode/dashboard-icons/png/renovate.png" height="40"/> | **Renovate** | Automation | Dependency discovery and automatic update PRs for charts, images, and manifests. |
| <img src="https://raw.githubusercontent.com/stakater/Reloader/master/assets/web/reloader.jpg" height="40"/> | **Reloader** | Automation | Triggers rolling restarts of workloads when ConfigMaps or Secrets change. |
