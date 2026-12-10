# Cloud infrastructure (Terraform)

Creates and destroys cloud mode on AWS, per session ([ADR-0002](../../../docs/adr/0002-reference-cloud.md)).

- Milestone: M3
- Reuses: [terraform-aws-modules/eks](https://github.com/terraform-aws-modules/terraform-aws-eks) and its Karpenter submodule; patterns from [AI on EKS](https://github.com/awslabs/ai-on-eks)
- Builds: the composition for Kade

## Scope

- VPC sized for a lab, without NAT gateway costs where avoidable
- EKS cluster with a small on-demand system node group
- Karpenter with NodePools: CPU spot, and GPU spot (L4 g6 family first, fallback families, taint `nvidia.com/gpu`)
- Karpenter interruption queue for spot notices
- S3 bucket for model weights
- EKS Pod Identity roles: Karpenter, External Secrets, vLLM (read weights), Alloy
- GitHub OIDC role for CI, least privilege
- Tags on every resource: `project=kade`, for cost tracking

## Done when

- `just cloud-up` goes from an empty account to a ready cluster; `just cloud-down` leaves nothing billable behind except the Terraform state bucket.
- A scheduled workflow destroys the environment every night.
- AWS Budgets alarms exist at 25, 50 and 100 EUR.
