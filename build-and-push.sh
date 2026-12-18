#!/bin/bash
set -e
DOCKER_USER="$1"
if [ -z "$DOCKER_USER" ]; then
  echo "Usage: ./build-and-push.sh <YOUR_DOCKERHUB_USERNAME>"
  exit 1
fi
SERVICES=(patient-service doctor-service appointment-service billing-service pharmacy-service lab-service room-service staff-service inventory-service ambulance-service)
for svc in "${SERVICES[@]}"; do
  echo "=== Building & Pushing $svc ==="
  docker build -t "$DOCKER_USER/$svc:v1" "./$svc"
  docker push "$DOCKER_USER/$svc:v1"
done
echo "All 10 images built and pushed!"
