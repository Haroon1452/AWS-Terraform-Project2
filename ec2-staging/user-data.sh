#!/bin/bash
set -euxo pipefail

# Update installed packages
dnf update -y

# Install Docker
dnf install -y docker

# Start Docker automatically
systemctl enable --now docker

# Allow ec2-user to run Docker
usermod -aG docker ec2-user

# Configure Docker log rotation
mkdir -p /etc/docker

cat > /etc/docker/daemon.json <<'EOF'
{
  "log-driver": "json-file",
  "log-opts": {
    "max-size": "10m",
    "max-file": "3"
  }
}
EOF

# Restart Docker to apply configuration
systemctl restart docker

# Verify Docker installation
docker --version

# Create deployment directory
mkdir -p /opt/aws-cicd-app

echo "Docker installation completed" \
  > /opt/aws-cicd-app/setup-status.txt


# Install AWS CLI if not already available
if ! command -v aws >/dev/null 2>&1; then
  dnf install -y awscli-2
fi


# AWS ECR configuration
AWS_REGION="eu-north-1"
AWS_ACCOUNT_ID="294488969775"
ECR_REPOSITORY="aws-cicd-app"
ECR_REGISTRY="${AWS_ACCOUNT_ID}.dkr.ecr.${AWS_REGION}.amazonaws.com"

# Authenticate Docker to ECR using the EC2 IAM role
aws ecr get-login-password --region "$AWS_REGION" \
  | docker login --username AWS --password-stdin "$ECR_REGISTRY"

# Deploy a specific Git commit image
IMAGE_TAG="1c71660ac5bf738cd280408d40fe27673fa8eba9"
IMAGE_URI="${ECR_REGISTRY}/${ECR_REPOSITORY}:${IMAGE_TAG}"

# Pull the Docker image

docker pull "$IMAGE_URI"

# Start the Node.js application
docker run -d \
  --name aws-cicd-app \
  --restart unless-stopped \
  -p 3000:3000 \
  "$IMAGE_URI"

# Verify the application locally
for attempt in $(seq 1 12); do
  if curl --fail --silent http://localhost:3000/health; then
    echo "Application health check passed"
    exit 0
  fi
  sleep 5
done

echo "Application health check failed"
exit 1
