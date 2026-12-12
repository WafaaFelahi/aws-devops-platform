#!/usr/bin/env bash
# Generates traffic on the UI to make the HPA scale. Ctrl+C stops and removes it.
set -euo pipefail
cleanup() { kubectl -n retail delete pod load-generator --ignore-not-found --now; }
trap cleanup EXIT
kubectl -n retail run load-generator --image=public.ecr.aws/docker/library/busybox:stable --restart=Never -- \
  sh -c 'for i in $(seq 1 30); do while true; do wget -q -O /dev/null http://ui/; done & done; wait'
kubectl -n retail get hpa ui --watch
