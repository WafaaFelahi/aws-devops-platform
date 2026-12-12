data "aws_ssm_parameter" "al2023" {
  name = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64"
}

locals {
  # Source ranges of GitHub webhooks (https://api.github.com/meta)
  github_hook_cidrs = ["192.30.252.0/22", "185.199.108.0/22", "140.82.112.0/20", "143.55.64.0/20"]
}

resource "aws_security_group" "jenkins" {
  name        = "shopops-jenkins-sg"
  description = "Jenkins: SSH and UI for the admin, port 8080 for GitHub webhooks"
  vpc_id      = aws_vpc.main.id

  ingress {
    description = "SSH from admin"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [var.admin_cidr]
  }

  ingress {
    description = "Jenkins UI and GitHub webhooks"
    from_port   = 8080
    to_port     = 8080
    protocol    = "tcp"
    cidr_blocks = concat([var.admin_cidr], local.github_hook_cidrs)
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

resource "aws_vpc_security_group_ingress_rule" "jenkins_to_eks_api" {
  security_group_id            = aws_eks_cluster.shopops.vpc_config[0].cluster_security_group_id
  referenced_security_group_id = aws_security_group.jenkins.id
  from_port                    = 443
  to_port                      = 443
  ip_protocol                  = "tcp"
}

resource "aws_instance" "jenkins" {
  ami                    = data.aws_ssm_parameter.al2023.value
  instance_type          = "t3.small"
  subnet_id              = aws_subnet.public[0].id
  vpc_security_group_ids = [aws_security_group.jenkins.id]
  key_name               = var.key_name
  iam_instance_profile   = "LabInstanceProfile" # the instance profile of LabRole
  user_data              = replace(file("${path.module}/jenkins-userdata.sh.tpl"), "\r\n", "\n")

  metadata_options {
    http_tokens = "required"
  }

  root_block_device {
    volume_size = 30
    volume_type = "gp3"
  }

  tags = { Name = "shopops-jenkins" }

  lifecycle {
    ignore_changes = [ami]
  }
}

# Keeps the same address (and webhook URL) when the lab stops and restarts
resource "aws_eip" "jenkins" {
  instance   = aws_instance.jenkins.id
  domain     = "vpc"
  depends_on = [aws_internet_gateway.main]
}
