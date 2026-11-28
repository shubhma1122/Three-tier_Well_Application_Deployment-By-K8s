#!/bin/bash
set -e

deploy_service() {
  local service_tag=$1
  local image_name=$2
  local container_name=$3
  local port_mapping=$4

  echo "Deploying $image_name:$TAG to instances tagged Service=$service_tag..."

  aws ssm send-command \
    --document-name "AWS-RunShellScript" \
    --targets "Key=tag:Service,Values=$service_tag" \
    --parameters 'commands=[
      "docker pull '"$DOCKERHUB_USER/$image_name:$TAG"'",
      "docker stop '"$container_name"' || true",
      "docker rm '"$container_name"' || true",
      "docker run -d --restart unless-stopped --name '"$container_name"' -p '"$port_mapping"' '"$DOCKERHUB_USER/$image_name:$TAG"'"
    ]' \
    --query "Command.CommandId" \
    --output text
}

# Match each service to its EC2 tag, image name, container name, and host:container port
deploy_service "Frontend"     "web-frontend" "web-frontend" "80:80"
deploy_service "Backend"      "auth-service" "auth-service" "8080:8080"
deploy_service "Microservice" "user-service" "user-service" "8081:8081"
