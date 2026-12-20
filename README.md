# AWS DevOps platform: automated deployment of an e-commerce platform on Amazon EKS

DevOps & AWS Cloud mini-project (Prof. Meriem Belguidoum), for the AWS Academy Learner Lab.
Application: [aws-containers/retail-store-sample-app](https://github.com/aws-containers/retail-store-sample-app)
(see [LICENSE](LICENSE)).

## Architecture

![Architecture of the AWS DevOps platform](docs/images/aws-devops-platform-architecture.png)

| Layer | Components |
|---|---|
| CI/CD | GitHub webhook → Jenkins (EC2 t3.small) → Docker build → Trivy → ECR → EKS |
| Network and compute | VPC 10.0.0.0/16, 2 public subnets (no NAT Gateway), EKS 1.35, 2 t3.medium nodes |
| Application (`retail`) | ui, catalog (MySQL), carts (DynamoDB), orders (PostgreSQL, RabbitMQ), checkout (Redis) |
| Observability | Prometheus + Grafana on gp3 volumes; CloudWatch alarm → SNS → Lambda → DynamoDB + S3 |

```mermaid
flowchart LR
  dev[Developer] -->|git push| gh[GitHub]
  gh -->|webhook| jk[Jenkins on EC2]
  jk -->|docker build| tv[Trivy scan]
  tv --> ecr[(Amazon ECR)]
  ecr -->|kubectl apply| eks

  subgraph aws[AWS - VPC 10.0.0.0/16]
    subgraph eks[EKS cluster - 2 t3.medium nodes]
      ui[ui] --> catalog[catalog / MySQL]
      ui --> carts[carts / DynamoDB]
      ui --> checkout[checkout / Redis]
      checkout --> orders[orders / PostgreSQL + RabbitMQ]
      prom[Prometheus + Grafana]
    end
    cw[CloudWatch alarm] --> sns[SNS] --> lam[Lambda] --> inc[(DynamoDB + S3 incident log)]
  end
  user[Customer] --> ui
  prom -. scrapes .-> eks
  eks -. node CPU .-> cw
```

Every push is scanned and deployed by the pipeline. If a node is overloaded, an alarm records the incident
automatically. The same diagram is editable in [docs/diagrams.drawio.xml](docs/diagrams.drawio.xml).

All AWS roles are the existing `LabRole`. No IAM resource is created and no AWS key is stored in Git.

## Requirements

AWS CLI, Terraform, kubectl, [Helm](https://helm.sh) (`winget install Helm.Helm`), Python, Git Bash.
Start the lab, then copy **AWS Details → AWS CLI** into `~/.aws/credentials`
(if you name the profile, run `export AWS_PROFILE=<name>`).

## Deploy

**Step 1 - State storage and budget**
```bash
./scripts/bootstrap.sh you@example.com
```

**Step 2 - Infrastructure** (about 15-20 minutes; charges start here)
```bash
cd terraform
terraform init -backend-config=backend.hcl
terraform apply -var "admin_cidr=$(curl -s https://checkip.amazonaws.com)/32"
cd ..
```

**Steps 3 and 5 - Application and monitoring**
```bash
./scripts/deploy.sh
```
It prints the shop URL and writes `jenkins-kubeconfig` for Jenkins.

**Step 4 - Jenkins**
1. Open the `jenkins_url` output. Get the first password over SSH (key: **AWS Details → Download PEM**):
   `sudo cat /var/lib/jenkins/secrets/initialAdminPassword`
2. Install the suggested plugins and create your admin user.
3. Credentials → add **Secret file**, ID `eks-kubeconfig`, file `jenkins-kubeconfig`.
4. New item → Pipeline → *Pipeline script from SCM* → this repository, branch `main`, path `Jenkinsfile`.
   Enable *GitHub hook trigger for GITScm polling*, then run **Build Now** once.
5. GitHub → Settings → Webhooks: `http://<jenkins-ip>:8080/github-webhook/`, content type JSON.

**Step 6 - Alerts and serverless remediation**

Prometheus alert (wait about 3 minutes, then check *Alerting* in Grafana):
```bash
kubectl -n retail run crash-test --image=public.ecr.aws/docker/library/busybox:stable -- sh -c "exit 1"
kubectl -n retail delete pod crash-test
```
CloudWatch → SNS → Lambda, without waiting for real load:
```bash
aws cloudwatch set-alarm-state --alarm-name shopops-node-cpu-high --state-value ALARM --state-reason "test"
aws dynamodb scan --table-name shopops-incidents
aws s3 ls s3://shopops-incidents-$(aws sts get-caller-identity --query Account --output text) --recursive
```

**Step 7 - Resilience and cleanup**
```bash
./scripts/loadtest.sh                                  # HPA goes from 2 up to 5
kubectl -n retail rollout history deployment/ui
kubectl -n retail rollout undo deployment/ui
./scripts/cleanup.sh                                   # before closing every session
```
Write the post-mortem in [docs/post-mortem.md](docs/post-mortem.md), and see
[Prometheus vs CloudWatch](docs/monitoring-comparison.md).

## Differences from the project sheet

| Sheet | This project | Reason |
|---|---|---|
| `;` inside HCL blocks | One argument per line | Invalid Terraform syntax |
| Carts table with `id` only | Adds index `idx_global_customerId` | The cart service queries it |
| EKS 1.30 | EKS 1.35 | 1.30 is no longer offered |
| Jenkins uses `aws eks update-kubeconfig` | Limited Kubernetes ServiceAccount | Nodes already use LabRole, so EKS treats it as a node |
| Default metadata settings | Launch template with hop limit 2 | Pods need LabRole to reach DynamoDB |
| UI rolling update | No extra pod (`maxSurge: 0`) | Two t3.medium nodes are full at 5 replicas |
| "MySQL/Redis" | Also PostgreSQL and RabbitMQ | Used by the orders service |

## Security notes

- Jenkins port 8080 is open only to your IP and GitHub's webhook ranges; it uses HTTP, which is a lab limitation.
- Pods can use `LabRole` through instance metadata, because the lab does not allow per-pod IAM roles.
- Database passwords are generated at deploy time. In-cluster databases lose their data when a pod restarts.
