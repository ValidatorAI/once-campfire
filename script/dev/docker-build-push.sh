#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<'EOF'
Build, tag, and push a Docker image to a custom registry.

Usage:
  script/dev/docker-build-push.sh \
    -r <registry> \
    -i <image_name> \
    -t <tag> \
    [-f <dockerfile>] \
    [-c <build_context>] \
    [-p <platform>] \
    [--build-arg <KEY=VALUE>]... \
    [--extra-tag <tag>]...

Required:
  -r, --registry      Registry hostname/path (example: registry.example.com/team)
  -i, --image         Image name (example: once-campfire)
  -t, --tag           Image tag (example: v1.0.0)

Optional:
  -f, --dockerfile    Dockerfile path (default: Dockerfile)
  -c, --context       Docker build context (default: .)
  -p, --platform      Build platform, passed to docker build --platform
      --build-arg     Build argument, can be used multiple times
      --extra-tag     Additional tag(s) to apply and push
  -h, --help          Show this help

Examples:
  script/dev/docker-build-push.sh -r registry.example.com/apps -i once-campfire -t v1.2.3

  script/dev/docker-build-push.sh \
    -r registry.example.com/apps \
    -i once-campfire \
    -t 2026.08.13 \
    --extra-tag latest \
    --build-arg RAILS_ENV=production
EOF
}

require_command() {
  local cmd="$1"
  if ! command -v "$cmd" >/dev/null 2>&1; then
    echo "Error: required command not found: $cmd" >&2
    exit 1
  fi
}

REGISTRY=""
IMAGE_NAME=""
TAG=""
DOCKERFILE="Dockerfile"
BUILD_CONTEXT="."
PLATFORM=""
declare -a BUILD_ARGS=()
declare -a EXTRA_TAGS=()

while [[ $# -gt 0 ]]; do
  case "$1" in
    -r|--registry)
      REGISTRY="${2:-}"
      shift 2
      ;;
    -i|--image)
      IMAGE_NAME="${2:-}"
      shift 2
      ;;
    -t|--tag)
      TAG="${2:-}"
      shift 2
      ;;
    -f|--dockerfile)
      DOCKERFILE="${2:-}"
      shift 2
      ;;
    -c|--context)
      BUILD_CONTEXT="${2:-}"
      shift 2
      ;;
    -p|--platform)
      PLATFORM="${2:-}"
      shift 2
      ;;
    --build-arg)
      BUILD_ARGS+=("${2:-}")
      shift 2
      ;;
    --extra-tag)
      EXTRA_TAGS+=("${2:-}")
      shift 2
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "Error: unknown argument: $1" >&2
      usage
      exit 1
      ;;
  esac
done

if [[ -z "$REGISTRY" || -z "$IMAGE_NAME" || -z "$TAG" ]]; then
  echo "Error: --registry, --image, and --tag are required." >&2
  usage
  exit 1
fi

if [[ ! -f "$DOCKERFILE" ]]; then
  echo "Error: Dockerfile not found at: $DOCKERFILE" >&2
  exit 1
fi

if [[ ! -d "$BUILD_CONTEXT" ]]; then
  echo "Error: build context directory not found: $BUILD_CONTEXT" >&2
  exit 1
fi

for arg in "${BUILD_ARGS[@]}"; do
  if [[ -z "$arg" ]]; then
    echo "Error: --build-arg requires a non-empty value." >&2
    exit 1
  fi
done

for extra_tag in "${EXTRA_TAGS[@]}"; do
  if [[ -z "$extra_tag" ]]; then
    echo "Error: --extra-tag requires a non-empty value." >&2
    exit 1
  fi
done

require_command docker

# Prevent accidental double slashes when registry value ends with '/'.
REGISTRY="${REGISTRY%/}"
MAIN_IMAGE="${REGISTRY}/${IMAGE_NAME}:${TAG}"

echo "Building image: ${MAIN_IMAGE}"

build_cmd=(docker build -f "$DOCKERFILE" -t "$MAIN_IMAGE")

if [[ -n "$PLATFORM" ]]; then
  build_cmd+=(--platform "$PLATFORM")
fi

for arg in "${BUILD_ARGS[@]}"; do
  build_cmd+=(--build-arg "$arg")
done

build_cmd+=("$BUILD_CONTEXT")

"${build_cmd[@]}"

echo "Pushing image: ${MAIN_IMAGE}"
docker push "$MAIN_IMAGE"

for extra_tag in "${EXTRA_TAGS[@]}"; do
  EXTRA_IMAGE="${REGISTRY}/${IMAGE_NAME}:${extra_tag}"
  echo "Tagging image: ${EXTRA_IMAGE}"
  docker tag "$MAIN_IMAGE" "$EXTRA_IMAGE"
  echo "Pushing image: ${EXTRA_IMAGE}"
  docker push "$EXTRA_IMAGE"
done

echo "Done."
