resource "aws_eks_cluster" "shopops" {
  name     = var.cluster_name
  role_arn = data.aws_iam_role.lab_role.arn
  version  = var.cluster_version

  vpc_config {
    subnet_ids              = aws_subnet.public[*].id
    endpoint_public_access  = true
    endpoint_private_access = true
  }

  # Gives the lab user who runs Terraform admin rights on the cluster
  access_config {
    authentication_mode                         = "API_AND_CONFIG_MAP"
    bootstrap_cluster_creator_admin_permissions = true
  }

  # Avoid the more expensive extended support
  upgrade_policy {
    support_type = "STANDARD"
  }

  depends_on = [aws_route_table_association.public]
}

# Hop limit 2 lets pods (cart) get LabRole credentials from instance metadata.
# Without IAM permissions we cannot use IRSA.
resource "aws_launch_template" "workers" {
  name_prefix = "shopops-workers-"

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 2
  }

  block_device_mappings {
    device_name = "/dev/xvda"
    ebs {
      volume_size = 20
      volume_type = "gp3"
    }
  }

  tag_specifications {
    resource_type = "instance"
    tags          = { Name = "shopops-worker" }
  }
}

resource "aws_eks_node_group" "workers" {
  cluster_name    = aws_eks_cluster.shopops.name
  node_group_name = "shopops-workers"
  node_role_arn   = data.aws_iam_role.lab_role.arn
  subnet_ids      = aws_subnet.public[*].id
  instance_types  = ["t3.medium"]

  launch_template {
    id      = aws_launch_template.workers.id
    version = aws_launch_template.workers.latest_version
  }

  scaling_config {
    desired_size = 2
    max_size     = 3
    min_size     = 1
  }
}

resource "aws_eks_addon" "ebs_csi" {
  cluster_name = aws_eks_cluster.shopops.name
  addon_name   = "aws-ebs-csi-driver"
  depends_on   = [aws_eks_node_group.workers]
}

# Required by the HorizontalPodAutoscaler
resource "aws_eks_addon" "metrics_server" {
  cluster_name = aws_eks_cluster.shopops.name
  addon_name   = "metrics-server"
  depends_on   = [aws_eks_node_group.workers]
}
