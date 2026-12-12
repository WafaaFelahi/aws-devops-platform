#!/bin/bash
# Installs Jenkins, Docker, Trivy and kubectl. Log: /var/log/cloud-init-output.log
set -euxo pipefail

# t3.small has 2 GB of RAM: the Maven build needs swap
fallocate -l 4G /swapfile && chmod 600 /swapfile && mkswap /swapfile && swapon /swapfile
echo '/swapfile none swap sw 0 0' >> /etc/fstab

# Jenkins marks itself offline if /tmp is too small
mount -o remount,size=4G /tmp
echo 'tmpfs /tmp tmpfs defaults,size=4G 0 0' >> /etc/fstab

dnf install -y docker git java-21-amazon-corretto fontconfig

curl -fsSL -o /etc/yum.repos.d/jenkins.repo https://pkg.jenkins.io/rpm-stable/jenkins.repo
dnf install -y jenkins

usermod -aG docker jenkins
systemctl enable --now docker
systemctl enable --now jenkins

curl -fsSL -o /usr/local/bin/kubectl https://dl.k8s.io/release/v1.35.12/bin/linux/amd64/kubectl
chmod +x /usr/local/bin/kubectl

curl -fsSL https://raw.githubusercontent.com/aquasecurity/trivy/main/contrib/install.sh | sh -s -- -b /usr/local/bin
