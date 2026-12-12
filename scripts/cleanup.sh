#!/usr/bin/env bash
# Run before closing every Learner Lab session. The EKS control plane keeps
# costing money even after the lab timer stops.
set -euo pipefail
cd "$(dirname "$0")/.."
export AWS_REGION=us-east-1 AWS_PAGER=""

if aws eks update-kubeconfig --name eks-shopops; then
  # Load balancer and EBS volumes are created by Kubernetes: delete them first
  kubectl delete svc ui -n retail --ignore-not-found
  helm uninstall monitoring -n monitoring || true
  kubectl delete pvc --all -n monitoring --ignore-not-found
  echo "Waiting for AWS to remove the load balancer and volumes..."
  sleep 90
fi

ACCOUNT=$(aws sts get-caller-identity --query Account --output text | tr -d '\r')
aws s3 rm "s3://shopops-incidents-$ACCOUNT" --recursive || true

MY_IP=$(curl -s https://checkip.amazonaws.com | tr -d '\r\n')
terraform -chdir=terraform destroy -auto-approve -var "admin_cidr=$MY_IP/32"

echo "--- Check: these lists should be empty (no EKS cluster, no running instance) ---"
aws eks list-clusters --output text
aws ec2 describe-instances --filters Name=instance-state-name,Values=running,pending,stopped \
  Name=tag:Project,Values=shopops --query 'Reservations[].Instances[].InstanceId' --output text
aws elb describe-load-balancers --query 'LoadBalancerDescriptions[].LoadBalancerName' --output text
aws ec2 describe-volumes --filters Name=status,Values=available --query 'Volumes[].VolumeId' --output text
