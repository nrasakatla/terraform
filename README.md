# AWS EKS platform with a compliance-ready data layer

Terraform for a production-style AWS foundation: a private-by-default Amazon EKS cluster that scales with Karpenter on Spot and On-Demand capacity, an encrypted S3 data lake with a Glue catalog, and an audit baseline (CloudTrail and AWS Config) for environments where you have to prove who changed what.

This is a personal reference implementation by [Naveen Rasakatla](https://www.linkedin.com/in/naveenrasakatla/), built to show how I structure this kind of platform. It is not a copy of any employer's infrastructure.

## Architecture

```mermaid
flowchart TB
    subgraph aws["AWS account / region"]
        subgraph vpc["VPC across 3 AZs"]
            subgraph pub["Public subnets"]
                nat["NAT gateway"]
                lb["Load balancers"]
            end
            subgraph priv["Private subnets"]
                sys["System node group<br/>CoreDNS, Karpenter"]
                kn["Karpenter nodes<br/>Spot pool + On-Demand pool"]
            end
            subgraph intra["Intra subnets, no internet route"]
                cp["EKS control plane ENIs"]
            end
            s3ep["S3 gateway endpoint"]
        end
        subgraph lake["Data lake"]
            raw[("raw bucket")]
            cur[("curated bucket")]
            glue["Glue Data Catalog"]
            alog[("S3 access logs")]
        end
        subgraph audit["Audit baseline"]
            ct["CloudTrail, all regions"]
            cfg["AWS Config + managed rules"]
            ab[("audit bucket, KMS")]
        end
    end
    sys --> cp
    kn --> cp
    priv --> s3ep --> lake
    priv --> nat
    raw --> alog
    cur --> alog
    cur --> glue
    ct --> ab
    cfg --> ab
```

## What it builds

| Module | What you get |
|---|---|
| `modules/network` | VPC across 2–3 AZs with private /20 subnets for nodes and pods, public /24 subnets for load balancers and intra /24 subnets for the control plane. NAT gateway (one shared in dev, one per AZ in prod), VPC flow logs to CloudWatch, a locked-down default security group, and an S3 gateway endpoint so S3 traffic skips the NAT. |
| `modules/eks` | EKS with the private endpoint always on and the public endpoint off unless you allow specific CIDRs. Kubernetes secrets are encrypted with KMS, all five control-plane log types go to CloudWatch, and access is managed with access entries. Includes core add-ons and the EBS CSI driver through EKS Pod Identity, plus a small AL2023 managed node group (IMDSv2, encrypted gp3) for system pods. Karpenter (IAM, Spot interruption queue, Helm release) runs alongside an EC2NodeClass and **Spot and On-Demand NodePools** from `charts/karpenter-nodepools`. |
| `modules/data-lake` | One bucket per zone (`raw`, `curated` by default), SSE-KMS with a dedicated rotating key, versioning, TLS-only policy, public access blocked, server access logs to a separate bucket, Standard-IA tiering, and a Glue Data Catalog database. |
| `modules/audit` | Multi-region CloudTrail with log file validation, the AWS Config recorder with 10 managed rules (public S3, TLS-only S3, encrypted volumes, root MFA, root access keys, CloudTrail on, log validation, VPC flow logs, EKS secrets encryption, EKS public endpoint), all delivered to one KMS-encrypted bucket that archives to Glacier and expires on a retention you set. Also turns on EBS encryption by default. |
| `modules/s3-secure-bucket` | The bucket pattern every bucket above uses: owner-enforced, public access blocked, versioned, encrypted, TLS-only, lifecycle rules and an abort rule for incomplete multipart uploads. |
| `bootstrap/` | The S3 bucket for Terraform state (run once per account). |
| `envs/dev`, `envs/prod` | The same modules with different defaults: dev is cheaper (single NAT, t3 system nodes, public API limited to your IP, `force_destroy` on). Prod uses a NAT per AZ, a private API, larger limits and longer log retention. |

```
.
├── bootstrap/                    # state bucket
├── charts/karpenter-nodepools/   # EC2NodeClass + Spot / On-Demand NodePools
├── envs/
│   ├── dev/                      # main.tf, variables.tf, *.example
│   └── prod/
├── kubernetes/examples/          # inflate.yaml to watch Karpenter scale
├── modules/
│   ├── audit/
│   ├── data-lake/
│   ├── eks/
│   ├── network/
│   └── s3-secure-bucket/
└── .github/workflows/            # CI checks and a manual plan
```

## Design decisions

- **Karpenter with two NodePools.** Spot has the higher weight, so stateless and batch work lands on cheaper capacity first. On-Demand is the fallback when Spot is short, and the place to pin anything that shouldn't be interrupted (`nodeSelector: karpenter.sh/capacity-type: on-demand`). Each pool has a vCPU limit as a cost guardrail. Consolidation packs pods onto fewer nodes, and `expireAfter` replaces nodes every 30 days so they pick up new AMIs. Karpenter runs on the managed node group, never on the nodes it manages.
- **Private by default.** The API server is reachable inside the VPC. Dev opens the public endpoint only to the CIDRs you list, and a variable validation refuses `0.0.0.0/0`. Nodes have no SSH; use SSM Session Manager.
- **KMS everywhere it matters.** Separate keys for EKS secrets, the data lake and audit logs, all with rotation on, so access to each can be granted and revoked on its own.
- **Audit trail you can hand to an auditor.** CloudTrail with log file validation answers who did what and proves the logs weren't altered. AWS Config records configuration history and flags drift from the rules continuously, not just at review time.
- **State per environment.** Each environment has its own state file and S3 native locking (`use_lockfile`), so a dev change can never lock or corrupt prod state, and no DynamoDB table is needed.
- **Official modules where they're good.** `terraform-aws-modules/vpc` and `terraform-aws-modules/eks` (with its Karpenter submodule) are pinned by version. The code here is the opinionated layer on top.

## Deploy

Requirements: Terraform 1.11 or later, the AWS CLI with credentials for the target account, and `kubectl`.

```bash
# 1. State bucket (once per account)
cd bootstrap
terraform init && terraform apply -var="region=ap-south-1"

# 2. Configure the environment
cd ../envs/dev
cp backend.hcl.example backend.hcl            # set bucket = output of step 1
cp terraform.tfvars.example terraform.tfvars  # set region and admin_cidrs (your IP /32)

# 3. Plan and apply
terraform init -backend-config=backend.hcl
terraform plan -out tfplan
terraform apply tfplan

# 4. Use the cluster
$(terraform output -raw configure_kubectl)
kubectl get nodepools,ec2nodeclasses
kubectl apply -f ../../kubernetes/examples/inflate.yaml
kubectl scale deployment inflate --replicas 10   # Karpenter adds Spot nodes
kubectl get nodeclaims -w
```

If dev and prod share one AWS account and region, leave `enable_cloudtrail` and `enable_config` on in one environment only. An account needs one trail, and a region can only have one Config recorder.

Prod keeps the API endpoint private, so run Terraform from somewhere inside the VPC (a self-hosted runner or over VPN) to install the Karpenter Helm releases.

## Destroy

Karpenter launches nodes that Terraform doesn't track, so remove them first or the VPC can't be deleted:

```bash
kubectl delete deployment inflate --ignore-not-found
kubectl delete nodepools --all        # Karpenter drains and terminates its nodes
kubectl get nodeclaims                # wait until this is empty
terraform destroy
```

## Cost

Running 24/7, dev costs a few hundred US dollars a month before data transfer. The main pieces are the EKS control plane ($0.10 per hour in standard support), the NAT gateway (hourly plus per GB), two `t3.large` system nodes, and whatever Karpenter launches. Check current prices for your region in the [AWS Pricing Calculator](https://calculator.aws/). **Destroy dev when you're not using it.** Keep the Kubernetes version in EKS standard support too, because extended support costs considerably more per cluster-hour.

## CI

`.github/workflows/terraform-ci.yml` runs on every pull request with no AWS credentials:

- `terraform fmt -check`
- `terraform validate` for `bootstrap`, `envs/dev` and `envs/prod`
- `tflint` with the AWS ruleset
- `checkov` security scan
- `helm lint` and `helm template` for the NodePool chart

`.github/workflows/terraform-plan.yml` is a manual plan for one environment. It signs in to AWS through GitHub OIDC, so no access keys are stored. It never applies. The workflow file explains the setup.

### Security scan exceptions

Checkov runs with these checks skipped, each for a stated reason (see `.checkov.yaml` and the inline `#checkov:skip` comments):

| Check | Why it's skipped |
|---|---|
| CKV_TF_1 | Registry modules are pinned by version and lock file rather than commit hash. |
| CKV_AWS_394 | The network takes the first N AZs; a new AZ in the region doesn't change that. |
| CKV_AWS_144 | Cross-region replication doubles storage cost; enable it per bucket when DR requires it. |
| CKV2_AWS_62 | S3 event notifications are wired up by the consumers (ingestion jobs, alerts). |
| CKV_AWS_252, CKV2_AWS_10 | CloudTrail goes to S3 with log file validation. SNS and CloudWatch Logs delivery are left as a later step for alerting. |
| CKV_GHA_7 | A build-provenance rule for release pipelines. The manual plan workflow only takes a dev/prod choice and builds nothing. |
| CKV_AWS_109/111/356 (KMS key policies only) | `"*"` in a key policy means the key itself. The account-root statement is the AWS default. |

## Next steps

- Argo CD for GitOps delivery of workloads onto the cluster
- CloudTrail to CloudWatch Logs with metric filters and alarms (root login, IAM policy changes, console sign-in without MFA)
- Security Hub and GuardDuty, aggregated in a security account
- Lake Formation permissions on top of the Glue catalog
- Pinning the node AMI (`amiAlias`) per environment, and promoting it from dev to prod
