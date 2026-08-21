# freshcart-tf

Terraform recreation of the FreshCart two-tier architecture on Google Cloud —
Week 5 capstone. This project takes the infrastructure that was built by hand
in [`freshcart-twotier`](https://github.com/Mikey064/freshcart-twotier)
(Week 3) and provisions it as code instead, and runs the real
[`checkout-api`](https://github.com/Mikey064/freshcart-docker-mikey) container
from Week 4 on it via a startup script.

## Architecture

```mermaid
flowchart TB
    subgraph Internet
        client[Client]
    end

    subgraph LB["module.lb"]
        fr[Global Forwarding Rule<br/>dev-forwarding-rule :80]
        proxy[Target HTTP Proxy<br/>dev-http-proxy]
        urlmap[URL Map<br/>dev-url-map]
        bs[Backend Service<br/>dev-backend-service]
        hc[Health Check<br/>dev-backend-health-check<br/>GET /healthz :8080]
    end

    subgraph VPC["module.network — freshcart-dev-vpc"]
        subgraph Sub1["freshcart-dev-priv-sub1 (10.0.1.0/24)"]
            subgraph Backend["module.backend"]
                umig[Unmanaged Instance Group<br/>dev-backend-umig]
                vm["VM: dev-checkout-api (e2-micro)<br/>no public IP<br/>— container: checkout-api :3000 →8080<br/>— container: postgres :5432"]
            end
        end
        subgraph Sub2["freshcart-dev-priv-sub2 (10.0.2.0/24)"]
            reserved[reserved for future tiers]
        end
        router[Cloud Router<br/>freshcart-dev-vpc-router]
        nat[Cloud NAT<br/>freshcart-dev-vpc-nat]
    end

    client --> fr --> proxy --> urlmap --> bs
    bs -.health checks.-> hc
    hc -.probes.-> vm
    bs --> umig --> vm
    vm -. outbound only .-> nat --> router --> Internet
```

**Data path:** client → forwarding rule → HTTP proxy → URL map → backend
service → UMIG → `checkout-api` container on the VM. The VM has no public IP;
its only egress is through Cloud NAT (for pulling the container image and
package installs), and its only ingress is the load balancer's health-check
range and IAP's SSH range — both enforced by firewall rules scoped to the
`backend-api` network tag.

## Repository layout

```
.
├── docs/                        # plan outputs + design notes (this file's companions)
├── environments/
│   ├── dev/                     # root module: wires network + backend + lb together
│   │   ├── backend.tf           # GCS remote state
│   │   ├── main.tf              # the three module calls
│   │   ├── variables.tf
│   │   ├── outputs.tf
│   │   ├── providers.tf
│   │   ├── versions.tf
│   │   └── terraform.tfvars.example
│   └── staging/                 # same three modules, different tfvars - see below
└── modules/
    ├── network/                 # VPC, subnets, Cloud Router, Cloud NAT
    ├── backend/                 # firewall rules, VM, startup script, UMIG
    └── lb/                      # static IP, health check, backend service, URL map, proxy, forwarding rule
```

## Multiple environments

`environments/staging/` calls the exact same three modules as `dev` — no
module code differs between them. Only the inputs change: a separate state
prefix in the same GCS bucket (`env/staging` vs `env/dev`), its own VPC and
CIDR range, and a larger instance type (`e2-small` vs `e2-micro`) to show a
real size difference. See [`docs/architecture.md`](docs/architecture.md#stretch-goal-a-second-environment-staging)
for the dev/staging plan comparison.

## Why these module boundaries

| Module | Owns | Why a module, not root resources |
|---|---|---|
| `network` | VPC, subnets, Cloud Router, Cloud NAT | This is the one piece of the stack that's genuinely reusable as-is across environments or even other projects — "give me a VPC with N subnets and NAT egress" doesn't change based on what's running inside it. |
| `backend` | Firewall rules scoped to the instance, the VM, the UMIG | These three resources are tightly coupled — the firewall rules exist *because* the VM exists and needs specific ingress paths, and the UMIG exists to expose that specific VM to a load balancer. Grouping them keeps "what does the backend tier look like" as one unit instead of scattered across the root config. |
| `lb` | Static IP, health check, backend service, URL map, proxy, forwarding rule | The full chain of resources GCP requires to get a single public IP routing to a backend is verbose and mostly boilerplate. Isolating it means the root config only has to decide *what* it's fronting, not *how* an HTTP(S) load balancer is assembled. |

The root `environments/dev/main.tf` is intentionally thin — three module
blocks and nothing else. All environment-specific values (instance size,
container image, DB credentials) come from `terraform.tfvars`.

## Prerequisites

- Terraform >= 1.15.0
- A GCP project with the Compute Engine API enabled
- A pre-existing GCS bucket for remote state (referenced in `backend.tf`)
- The `checkout-api` image already pushed to Artifact Registry
- `gcloud` authenticated locally (`gcloud auth application-default login`)

## Setup

```bash
cp environments/dev/terraform.tfvars.example environments/dev/terraform.tfvars
# edit terraform.tfvars: set project_id, backend_container_image, db_password, etc.

cd environments/dev
terraform init
terraform validate
terraform plan -out=plan.tfplan
terraform apply plan.tfplan
```

## Variables

| Name | Description | Default |
|---|---|---|
| `project_id` | GCP project ID | *(required)* |
| `region` | GCP region | `us-central1` |
| `zone` | GCP zone | `us-central1-a` |
| `environment` | Environment name, used in resource naming | `dev` |
| `instance_type` | Backend VM machine type | `e2-micro` |
| `backend_container_image` | Full Artifact Registry image path for checkout-api | *(required)* |
| `backend_port` | Host port the container is published on; also what the LB talks to | `8080` |
| `db_name` | Postgres database name | `freshcart` |
| `db_user` | Postgres user | `freshcart` |
| `db_password` | Postgres password | *(required, sensitive, no default)* |

## Outputs

| Name | Description |
|---|---|
| `load_balancer_public_ip` | Public IP address to hit the app on |
| `backend_instance_id` | GCP instance ID of the private backend VM |

## Known limitations

- **Postgres data lives on the VM's boot disk**, inside the container's
  writable layer — there's no attached persistent disk or volume mount for
  `/var/lib/postgresql/data`. Replacing the VM (e.g. via `terraform taint` or
  a machine-type change that forces recreation) wipes the database back to
  whatever `init.sql` seeds. Fine for this capstone's scope; not how you'd run
  this for real.
- **Demo credentials.** `db_password` has no default so it can't leak into
  version control, but it's still passed as a plain environment variable to
  the container, not pulled from Secret Manager.
- Only one environment (`dev`) is currently deployed. See the stretch goal
  section in the capstone brief for adding `staging`.

## Design deliverables

See [`docs/architecture.md`](docs/architecture.md) for the module/topology
diagram walkthrough, the three `terraform plan` outputs (initial, drift,
reconciled), and the drift-scenario writeup.

## Blog post

["Codifying FreshCart: Building a Reproducible Two-Tier GCP Architecture with Terraform"](https://michaelokpu.medium.com/codifying-freshcart-building-a-reproducible-two-tier-gcp-architecture-with-terraform-e4370a4c04cb)

