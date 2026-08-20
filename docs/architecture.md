# Architecture & Design Notes

This doc is the Part 2 design deliverable for the Week 5 capstone: module
structure, the three `terraform plan` outputs, and what the drift exercise
showed.

## Module structure and topology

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
                vm["VM: dev-checkout-api (e2-micro)<br/>no public IP<br/>— container: checkout-api :3000→8080<br/>— container: postgres :5432"]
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

**Why module vs. plain resource, per piece:**

- **`module.network`** (VPC, 2 subnets, Cloud Router, Cloud NAT) — extracted
  because this pattern doesn't change based on what's deployed inside it. Any
  environment that needs private compute with internet egress needs exactly
  this shape. It's called with a `subnets` list variable rather than
  hardcoded CIDR blocks, so a second environment can reuse it with different
  ranges.
- **`module.backend`** (2 firewall rules, the VM, the UMIG) — kept as one
  unit because these resources only make sense together: the firewall rules
  exist specifically to let the load balancer's health checker and IAP SSH
  reach *this* VM, and the UMIG exists specifically to expose *this* VM to a
  load balancer. Nothing here is meaningful in isolation.
- **`module.lb`** (static IP, health check, backend service, URL map, HTTP
  proxy, forwarding rule) — GCP's global HTTP load balancer is six resources
  minimum even for the simplest case. Wrapping it means the root config
  states *what* it's fronting (one variable: the backend instance group) and
  never has to repeat the boilerplate chain.
- **Root `environments/dev/main.tf`** is composition only — three module
  blocks, wired together with `module.network.vpc_id`,
  `module.network.subnet_ids[...]`, and `module.backend.instance_group_id`.
  No plain resources live at root at all.

## Plan (a): Initial plan — before anything exists

Full output: [`plan-initial.txt`](plan-initial.txt)

Summary: **15 to add, 0 to change, 0 to destroy** — 2 firewall rules, the VM,
the UMIG, all 6 load-balancer resources, and 5 networking resources (VPC,
router, NAT, 2 subnets). This matches the module design above with no
surprises, which is what you want to see on a from-scratch plan.

## Plan (b): Drift plan

Full output: [`plan-drift.txt`](plan-drift.txt)

To manufacture drift, the load balancer's health check `check_interval_sec`
was changed by hand in the GCP Console, from `5` to `10` — a plausible,
realistic ops action (tuning probe frequency), made with no corresponding
change to the Terraform config. Running `terraform plan` afterward (without
touching any `.tf` file) produced:

```
Plan: 0 to add, 1 to change, 0 to destroy.
```

A single `~ update in-place` on `module.lb.google_compute_health_check.backend_health_check`,
proposing to change `check_interval_sec` from `10` back to `5`.

## Plan (c): Reconciled plan

Full output: [`plan-reconciled.txt`](plan-reconciled.txt)

The reconciliation direction chosen here was to **revert**, not adopt: the
code was left as-is (`check_interval_sec = 5`), and the plan captured in
step (b) was applied as-is, bringing the real health check back in line with
what's declared in `modules/lb/main.tf`. Running `terraform plan` again
afterward came back clean:

```
No changes. Your infrastructure matches the configuration.
```

## What the drift plan showed

The drift plan is Terraform noticing that someone changed real infrastructure
outside of it, and proposing to overwrite that change back to whatever the
`.tf` files declare — Terraform has no way to know whether a manual change
was a deliberate, informed fix or an accident, so it treats both identically:
as a deviation from source of truth to be corrected. In this case the manual
edit was a completely reasonable one (loosening how often GCP probes the
backend), and if someone on the team had seen that `terraform plan` wanted
to change something and had run `terraform apply` without reading the diff
first, that reasonable tuning change would have been silently discarded and
the health check reset to probe every 5 seconds again — with no record of
who reverted it or why, since from Terraform's state's perspective nothing
ever changed. That's the actual risk drift plans exist to catch: not that
`apply` does something destructive, but that a one-line diff most people
would skim past can quietly erase someone else's real, working decision.

## Stretch goal: a second environment (staging)

Full output: [`plan-staging.txt`](plan-staging.txt)

Adding `staging` required **zero changes to any module** — `modules/network`,
`modules/backend`, and `modules/lb` are unchanged from what `dev` uses. The
only new thing is `environments/staging/`, a second root config that calls
the same three modules with different inputs:

| | `dev` | `staging` |
|---|---|---|
| State | `env/dev` prefix, same GCS bucket | `env/staging` prefix, same bucket |
| VPC | `freshcart-dev-vpc`, `10.0.x.x` | `freshcart-staging-vpc`, `10.1.x.x` |
| Instance | `e2-micro` | `e2-small` |

Plan (a) for `dev` and the staging plan both show **15 to add, 0 to change,
0 to destroy** — same resource count, same shape, because it's the same
three modules being called twice. The differences that actually show up in
the diff are exactly the ones that should: `machine_type = "e2-small"` vs
`"e2-micro"`, `staging-*` names instead of `dev-*`, and `10.1.x.x` subnets
instead of `10.0.x.x`. Everything structural — the firewall rules, the
health check path, the load balancer chain — is identical, because it's
generated from the same module code both times. That's the actual payoff of
the module split from earlier in this doc: a second environment is a new
`terraform.tfvars`, not new Terraform.
