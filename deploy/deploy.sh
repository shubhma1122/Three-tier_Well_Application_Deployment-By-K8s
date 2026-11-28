#!/usr/bin/env bash
# Runs in CodeBuild. Deploys to the three EC2 instances through SSM Run Command.
set -euo pipefail

: "${DOCKERHUB_USER:?}" "${TAG:?}"
: "${FRONTEND_ID:?}" "${BACKEND_ID:?}" "${DATA_ID:?}"
: "${BACKEND_IP:?}" "${DATA_IP:?}"

run_on() {  # run_on <instance-id> <shell script>
  local id=$1 params cmd status
  params=$(jq -n --arg s "$2" '{commands: [$s]}')
  cmd=$(aws ssm send-command --instance-ids "$id" \
    --document-name AWS-RunShellScript --parameters "$params" \
    --query Command.CommandId --output text)
  for _ in $(seq 60); do
    sleep 5
    status=$(aws ssm get-command-invocation --command-id "$cmd" --instance-id "$id" \
      --query Status --output text 2>/dev/null || echo Pending)
    case $status in
      Success) echo "$id: deployed"; return 0 ;;
      Failed|Cancelled|TimedOut)
        aws ssm get-command-invocation --command-id "$cmd" --instance-id "$id" \
          --query StandardErrorContent --output text
        return 1 ;;
    esac
  done
  echo "$id: timed out waiting for SSM"; return 1
}

# 1. Private subnet: MongoDB + user-service (MongoDB port is not published)
run_on "$DATA_ID" "set -e
docker network inspect app >/dev/null 2>&1 || docker network create app
docker inspect mongo >/dev/null 2>&1 || docker run -d --name mongo --network app --restart unless-stopped -v mongo-data:/data/db mongo:6
docker start mongo
n=0
until docker exec mongo mongosh --quiet --eval 'db.runCommand({ping:1})' >/dev/null 2>&1; do
  n=\$((n+1)); [ \$n -lt 30 ] || exit 1; sleep 2
done
docker pull $DOCKERHUB_USER/user-service:$TAG
docker rm -f user-service 2>/dev/null || true
docker run -d --name user-service --network app --restart unless-stopped -p 4000:4000 -e MONGO_URL=mongodb://mongo:27017/micro-users $DOCKERHUB_USER/user-service:$TAG"

# 2. Backend: auth-service
run_on "$BACKEND_ID" "set -e
docker pull $DOCKERHUB_USER/auth-service:$TAG
docker rm -f auth-service 2>/dev/null || true
docker run -d --name auth-service --restart unless-stopped -p 5000:5000 -e USER_SERVICE_URL=http://$DATA_IP:4000 $DOCKERHUB_USER/auth-service:$TAG"

# 3. Frontend: Nginx. --add-host makes the name in nginx.conf resolve to the backend EC2
run_on "$FRONTEND_ID" "set -e
docker pull $DOCKERHUB_USER/web-frontend:$TAG
docker rm -f web-frontend 2>/dev/null || true
docker run -d --name web-frontend --restart unless-stopped -p 80:80 --add-host auth-service:$BACKEND_IP $DOCKERHUB_USER/web-frontend:$TAG"
