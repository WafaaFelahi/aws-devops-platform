# Prometheus + Grafana compared with CloudWatch

| Criterion | Prometheus + Grafana | CloudWatch (as used here) |
|---|---|---|
| What is measured | Pods, containers, deployments, HPA, nodes | EC2 node CPU |
| Granularity | About 30 seconds | 5 minutes (basic EC2 monitoring) |
| Kubernetes awareness | Yes, for example CrashLoopBackOff | No, unless Container Insights is added |
| Alerting | PrometheusRule and Alertmanager | Alarm to SNS to Lambda |
| Storage | gp3 volumes in the cluster, 2 days kept | Managed by AWS |
| Operation | Installed and maintained with Helm | Nothing to run |
| If the cluster fails | Monitoring can fail with it | Keeps working |
| Cost | Node capacity and EBS volumes | Per alarm, metric and log |

**Conclusion:** Prometheus explains what happens inside Kubernetes. CloudWatch watches the
infrastructure from outside and triggers the AWS remediation. The project uses both.
