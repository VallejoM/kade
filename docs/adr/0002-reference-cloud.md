# ADR-0002: Local mode on kind, cloud mode on Amazon EKS with self-managed Karpenter

- Status: accepted
- Deciders: Kade maintainers

## Context and problem statement

Kade needs a Kubernetes cluster for daily development without a GPU, and a cloud cluster with a spot GPU for real inference, benchmarks and demos. Which environments, and which cloud?

## Decision drivers

- Relevance to the roles the project targets (AI platform, ML platform, observability) in the Netherlands.
- Learning depth on the new parts (GPU scheduling, inference) rather than on the cloud itself.
- Cost per working session on a personal budget.
- Portability: the platform layer must not depend on one cloud.
- Speed: the maintainer already operates EKS, Terraform and Argo CD daily.

## Considered options

1. Amazon EKS with self-managed Karpenter and the NVIDIA GPU Operator
2. EKS Auto Mode
3. GKE Standard with GKE Inference Gateway
4. Nebius Managed Kubernetes
5. k3s on a single GPU virtual machine

## Decision outcome

Chosen option: **kind for local mode, and Amazon EKS with self-managed Karpenter for cloud mode**, created and destroyed per session.

- AWS is the most common cloud among teams running AI platforms on Kubernetes, and Karpenter with spot GPU NodePools is a pattern those teams use.
- Self-managed Karpenter and the GPU Operator expose exactly what Kade is meant to teach: node provisioning, interruption handling, device plugins and GPU metrics.
- Familiarity with EKS is used on purpose: time goes to the GPU and AI layers, not to learning a new cloud console.

### Consequences

- Good: the platform layer (Gateway API, Inference Extension, Helm, Argo CD, OpenTelemetry) stays portable; only `platform/infra` and the secret store are AWS-specific.
- Good: local mode is always available and free, and is the CI target.
- Bad: EKS charges for the control plane for every hour the cluster exists (0.10 USD per hour), so cloud mode must be session-based.
- Bad: this choice is partly driven by the maintainer's background. Mitigated by keeping the platform layer cloud-agnostic and tracking a portability overlay in "Later".

### Confirmation

- Local mode passes the CI smoke test on every pull request.
- `just cloud-up` and `just cloud-down` work from an empty account; idle cost is the control plane only.

### If this turns out to be wrong

If spot L4 capacity is consistently unavailable or too expensive, move the GPU workload to another provider (Nebius or GKE) behind the same gateway, keeping EKS for the CPU platform, or move cloud mode entirely; only `platform/infra` changes.

## Pros and cons of the options

### EKS with self-managed Karpenter

- Good: widest relevance; spot GPU NodePools with instance-family fallback; interruption handling via Karpenter's queue.
- Good: reference implementations exist ([AI on EKS](https://github.com/awslabs/ai-on-eks), [terraform-aws-modules/eks](https://github.com/terraform-aws-modules/terraform-aws-eks)).
- Bad: control plane fee; more moving parts to destroy cleanly.

### EKS Auto Mode

- Good: [managed Karpenter and accelerated AMIs](https://aws.amazon.com/blogs/containers/how-to-run-ai-model-inference-with-gpus-on-amazon-eks-auto-mode), less to operate.
- Bad: hides node management and GPU enablement, which are learning goals.

### GKE Standard with GKE Inference Gateway

- Good: one zonal cluster's management fee is covered by the [GKE free tier credit](https://cloud.google.com/kubernetes-engine/pricing); first-class managed inference gateway.
- Bad: the managed gateway hides the upstream components Kade wants to operate; less common in the industry.

### Nebius Managed Kubernetes

- Good: [managed Kubernetes and egress are free](https://nebius.com/prices); GPUs with more memory (L40S, 48 GB).
- Bad: higher GPU price per hour than a spot L4 (L40S [from 1.55 USD per hour on demand](https://markaicode.com/pricing/nebius-pricing/)); no Karpenter.
- Kept as a candidate for the portability overlay.

### k3s on a GPU virtual machine

- Good: cheapest.
- Bad: no managed control plane, no node autoscaling; teaches little that AI platform roles ask for.

## More information

- [EKS pricing](https://aws.amazon.com/eks/pricing/)
- [Karpenter](https://karpenter.sh)
- [Cost model](../architecture.md#cost-model)
