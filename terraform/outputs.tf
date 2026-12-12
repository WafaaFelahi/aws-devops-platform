output "cluster_name" {
  value = aws_eks_cluster.shopops.name
}

output "jenkins_url" {
  value = "http://${aws_eip.jenkins.public_ip}:8080"
}

output "jenkins_ssh" {
  value = "ssh -i labsuser.pem ec2-user@${aws_eip.jenkins.public_ip}"
}

output "ecr_repositories" {
  value = { for name, repo in aws_ecr_repository.service : name => repo.repository_url }
}

output "incidents_bucket" {
  value = local.incidents_bucket
}
