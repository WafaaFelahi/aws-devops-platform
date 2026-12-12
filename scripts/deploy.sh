#!/usr/bin/env bash
# Run after "terraform apply": deploys the shop, monitoring and the Jenkins account.
set -euo pipefail
cd "$(dirname "$0")/.."
export AWS_REGION=us-east-1 AWS_PAGER=""
CLUSTER=eks-shopops
random() { python -c 'import secrets; print(secrets.token_hex(12))' | tr -d '\r'; }

aws eks update-kubeconfig --name "$CLUSTER"
kubectl apply -f k8s/namespace.yaml -f k8s/storageclass.yaml

# Passwords are generated once, inside the cluster only
if ! kubectl -n retail get secret catalog-db >/dev/null 2>&1; then
  kubectl -n retail create secret generic catalog-db \
    --from-literal=RETAIL_CATALOG_PERSISTENCE_USER=catalog \
    --from-literal=RETAIL_CATALOG_PERSISTENCE_PASSWORD="$(random)" \
    --from-literal=MYSQL_ROOT_PASSWORD="$(random)"
fi
if ! kubectl -n retail get secret orders-db >/dev/null 2>&1; then
  kubectl -n retail create secret generic orders-db \
    --from-literal=RETAIL_ORDERS_PERSISTENCE_USERNAME=orders \
    --from-literal=RETAIL_ORDERS_PERSISTENCE_PASSWORD="$(random)"
fi
if ! kubectl -n monitoring get secret grafana-admin >/dev/null 2>&1; then
  kubectl -n monitoring create secret generic grafana-admin \
    --from-literal=admin-user=admin --from-literal=admin-password="$(random)"
fi

kubectl apply -n retail -f k8s/retail/retail-store.yaml -f k8s/retail/hpa.yaml
kubectl apply -f k8s/jenkins-rbac.yaml

helm repo add prometheus-community https://prometheus-community.github.io/helm-charts --force-update
helm upgrade --install monitoring prometheus-community/kube-prometheus-stack \
  -n monitoring -f monitoring/values.yaml --wait --timeout 10m
kubectl apply -f monitoring/alerts.yaml
kubectl -n monitoring create configmap shopops-dashboard \
  --from-file=monitoring/dashboards/shopops.json --dry-run=client -o yaml | kubectl apply -f -
kubectl -n monitoring label configmap shopops-dashboard grafana_dashboard=1 --overwrite

kubectl -n retail rollout status deployment/ui --timeout=5m

# Kubeconfig for Jenkins (ignored by Git): upload it as credential "eks-kubeconfig"
SERVER=$(aws eks describe-cluster --name "$CLUSTER" --query cluster.endpoint --output text | tr -d '\r')
CA=$(kubectl -n retail get secret jenkins-deployer-token -o jsonpath='{.data.ca\.crt}')
TOKEN=$(kubectl -n retail get secret jenkins-deployer-token -o jsonpath='{.data.token}' | base64 -d)
cat > jenkins-kubeconfig <<EOT
apiVersion: v1
kind: Config
clusters:
  - name: shopops
    cluster: { server: $SERVER, certificate-authority-data: $CA }
users:
  - name: jenkins-deployer
    user: { token: $TOKEN }
contexts:
  - name: shopops
    context: { cluster: shopops, user: jenkins-deployer, namespace: retail }
current-context: shopops
EOT

echo "Shop:    http://$(kubectl -n retail get svc ui -o jsonpath='{.status.loadBalancer.ingress[0].hostname}')"
echo "Grafana: kubectl -n monitoring port-forward svc/monitoring-grafana 3000:80"
echo "Grafana password: kubectl -n monitoring get secret grafana-admin -o jsonpath='{.data.admin-password}' | base64 -d"
