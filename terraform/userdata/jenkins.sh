#!/bin/bash
# Installs Java 21, Jenkins LTS, Docker, AWS CLI, kubectl, Trivy. Log: /var/log/cloud-init-output.log
set -euxo pipefail
export DEBIAN_FRONTEND=noninteractive

apt-get update
apt-get install -y fontconfig openjdk-21-jre git unzip curl wget ca-certificates docker.io docker-buildx

# Jenkins LTS
mkdir -p /etc/apt/keyrings
wget -O /etc/apt/keyrings/jenkins-keyring.asc https://pkg.jenkins.io/debian-stable/jenkins.io-2026.key
echo "deb [signed-by=/etc/apt/keyrings/jenkins-keyring.asc] https://pkg.jenkins.io/debian-stable binary/" \
  > /etc/apt/sources.list.d/jenkins.list
apt-get update
apt-get install -y jenkins

# AWS CLI v2
cd /tmp
curl -fsSL https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip -o awscliv2.zip
unzip -q awscliv2.zip
./aws/install

# kubectl (same minor version as the cluster)
KVER=$(curl -fsSL https://dl.k8s.io/release/stable-1.36.txt)
curl -fsSLo kubectl "https://dl.k8s.io/release/$KVER/bin/linux/amd64/kubectl"
install -m 0755 kubectl /usr/local/bin/kubectl

# Trivy: pinned version + checksum. Releases were compromised in March 2026,
# so never use "latest". Review the advisories before changing this number.
TRIVY=0.76.2
BASE="https://github.com/aquasecurity/trivy/releases/download/v$TRIVY"
curl -fsSLO "$BASE/trivy_${TRIVY}_Linux-64bit.tar.gz"
curl -fsSLO "$BASE/trivy_${TRIVY}_checksums.txt"
grep " trivy_${TRIVY}_Linux-64bit.tar.gz$" "trivy_${TRIVY}_checksums.txt" | sha256sum -c -
tar -xzf "trivy_${TRIVY}_Linux-64bit.tar.gz" trivy
install -m 0755 trivy /usr/local/bin/trivy

# Note: docker group membership is root-equivalent, so keep Jenkins private
usermod -aG docker jenkins
systemctl enable --now docker
systemctl enable jenkins
systemctl restart jenkins
