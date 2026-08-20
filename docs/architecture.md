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

<!-- TODO: after making a manual change in the GCP Console (don't apply it),
     run `terraform plan -out=plan-drift.tfplan`,
     `terraform show -no-color plan-drift.tfplan > docs/plan-drift.txt`,
     and link it here the same way as plan (a). -->

_(pending — drift exercise not yet run)_

## Plan (c): Reconciled plan

<!-- TODO: after fixing the .tf config to match (or deliberately override)
     the drift, run plan again and save it as docs/plan-reconciled.txt. -->

_(pending)_

## What the drift plan showed

<!-- TODO: one paragraph, written after the drift exercise, covering:
     - what you changed by hand in the console
     - what `terraform plan` reported as a result (added/changed/destroyed)
     - what would have happened if someone had blindly run `terraform apply`
       on that plan without reading it first -->

_(pending)_
