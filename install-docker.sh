#!/bin/bash
set -eux
sudo apt-get update

# Remove conflicting docker-compose-v2 package from Ubuntu repo if present
sudo apt-get remove -y docker-compose-v2 2>/dev/null || true

# Add Docker's official GPG key:
sudo apt-get update
sudo apt-get install ca-certificates curl
sudo install -m 0755 -d /etc/apt/keyrings
sudo curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc
sudo chmod a+r /etc/apt/keyrings/docker.asc

# Add the repository to Apt sources:
echo \
  "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/ubuntu \
  $(. /etc/os-release && echo "${UBUNTU_CODENAME:-$VERSION_CODENAME}") stable" | \
  sudo tee /etc/apt/sources.list.d/docker.list > /dev/null
sudo apt-get update

# Install Docker latest version
sudo apt-get install docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin -y

# Install docker-compose
sudo curl -L "https://github.com/docker/compose/releases/download/v5.8.1/docker-compose-$(uname -s)-$(uname -m)" -o /usr/local/bin/docker-compose && \
    sudo chmod +x /usr/local/bin/docker-compose

# Add user to docker group and start docker service
sudo usermod -aG docker $USER
sudo systemctl enable docker
sudo systemctl start docker

# Use sg to run docker commands with new group immediately
sg docker -c "docker version"
sg docker -c "docker compose version"