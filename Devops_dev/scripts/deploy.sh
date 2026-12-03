#!/usr/bin/env bash
# Manual build + deploy, equivalent to the CI/CD pipeline.
#
# Usage:  scripts/deploy.sh <dev|staging|prod>
# Needs:  aws CLI logged in, docker, kubectl pointed at the EKS cluster.
# Optional env vars: AWS_REGION (default ap-south-1), ECR_REPOSITORY (default observability-app)
set -euo pipefail

ENVIRONMENT="${1:-}"
case "$ENVIRONMENT" in
  dev|staging|prod) ;;
  *) echo "Usage: $0 <dev|staging|prod>" >&2; exit 1 ;;
esac

# Resolve paths relative to this script so it works from any directory.
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

AWS_REGION="${AWS_REGION:-ap-south-1}"
ECR_REPOSITORY="${ECR_REPOSITORY:-observability-app}"
AWS_ACCOUNT_ID="$(aws sts get-caller-identity --query Account --output text)"
REGISTRY="${AWS_ACCOUNT_ID}.dkr.ecr.${AWS_REGION}.amazonaws.com"
TAG="$(git -C "$ROOT_DIR" rev-parse --short HEAD)"
export IMAGE="${REGISTRY}/${ECR_REPOSITORY}:${TAG}"

echo "==> Logging in to ECR"
aws ecr get-login-password --region "$AWS_REGION" \
  | docker login --username AWS --password-stdin "$REGISTRY"

echo "==> Building $IMAGE"
docker build -f "$ROOT_DIR/docker/Dockerfile" -t "$IMAGE" "$ROOT_DIR"

echo "==> Pushing $IMAGE"
docker push "$IMAGE"

echo "==> Deploying to namespace '$ENVIRONMENT'"
kubectl apply -f "$ROOT_DIR/kubernetes/cluster/namespaces.yaml"
for f in "$ROOT_DIR"/kubernetes/*.yaml; do
  envsubst '${IMAGE}' < "$f"
done | kubectl apply -n "$ENVIRONMENT" -f -

if ! kubectl rollout status deployment/observability-app -n "$ENVIRONMENT" --timeout=180s; then
  echo "==> Rollout failed, rolling back" >&2
  kubectl rollout undo deployment/observability-app -n "$ENVIRONMENT"
  exit 1
fi

echo "==> Deploying monitoring stack"
kubectl apply -f "$ROOT_DIR/monitoring/"

echo "==> Done: $IMAGE is live in '$ENVIRONMENT'"
