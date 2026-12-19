#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
project_dir="$(cd -- "${script_dir}/.." && pwd)"

CHECK_ONLY=false
AUTO_YES=false
NO_CACHE=false
BRANCH="main"

usage() {
  cat <<USAGE
Usage: $0 [--check|--dry-run] [--yes|-y] [--no-cache]

Options:
  --check, --dry-run  Fetch remote and show pending commits and warnings without modifying anything.
  --yes, -y           Skip confirmation prompt before pulling and rebuilding.
  --no-cache          Pass --no-cache to docker compose build.
  -h, --help          Show this help message.
USAGE
}

for arg in "$@"; do
  case "$arg" in
    --check|--dry-run) CHECK_ONLY=true ;;
    --yes|-y) AUTO_YES=true ;;
    --no-cache) NO_CACHE=true ;;
    -h|--help) usage; exit 0 ;;
    *)
      printf 'Unknown argument: %s\n' "$arg" >&2
      usage >&2
      exit 2
      ;;
  esac
done

cd "${project_dir}"

printf '=== zamOS: checking updates (origin/%s) ===\n' "${BRANCH}"
git fetch --quiet origin "${BRANCH}"

LOCAL_SHA=$(git rev-parse --short HEAD)
REMOTE_SHA=$(git rev-parse --short "origin/${BRANCH}")
BEHIND=$(git rev-list --count "HEAD..origin/${BRANCH}")
AHEAD=$(git rev-list --count "origin/${BRANCH}..HEAD")
DIRTY=$(git status --porcelain)

printf '  local : %s\n' "${LOCAL_SHA}"
printf '  remote: %s\n' "${REMOTE_SHA}"

if [[ -n "${DIRTY}" ]]; then
  printf 'WARNING: working tree has uncommitted changes:\n'
  git status -sb
fi

if [[ "${AHEAD}" -gt 0 ]]; then
  printf 'WARNING: local branch is %s commit(s) ahead of origin/%s.\n' "${AHEAD}" "${BRANCH}"
fi

if [[ "${BEHIND}" -eq 0 ]]; then
  printf 'Status: already up to date with origin/%s.\n' "${BRANCH}"
else
  printf 'Pending commits (%s):\n' "${BEHIND}"
  git log --oneline "HEAD..origin/${BRANCH}"

  CHANGED_FILES=$(git diff --name-only "HEAD..origin/${BRANCH}")
  if printf '%s\n' "${CHANGED_FILES}" | grep -qE '^drizzle/'; then
    printf 'NOTE: database migrations changed under drizzle/ (applied automatically on startup).\n'
  fi
  if printf '%s\n' "${CHANGED_FILES}" | grep -qE '^(docker-compose\.yml|Dockerfile)$'; then
    printf 'NOTE: Docker configuration changed (docker-compose.yml or Dockerfile).\n'
  fi
fi

if [[ "${CHECK_ONLY}" == "true" ]]; then
  exit 0
fi

if [[ -n "${DIRTY}" ]]; then
  printf 'ERROR: refusing to pull/deploy with a dirty working tree. Clean or commit local changes first.\n' >&2
  exit 1
fi

if [[ "${AUTO_YES}" != "true" ]]; then
  if [[ "${BEHIND}" -eq 0 ]]; then
    read -r -p "Already up to date. Rebuild and recreate zamOS anyway? [y/N] " reply
  else
    read -r -p "Pull ${BEHIND} commit(s) and rebuild zamOS? [y/N] " reply
  fi
  if [[ ! "${reply}" =~ ^[Yy]$ ]]; then
    printf 'Aborted.\n'
    exit 0
  fi
fi

if [[ "${BEHIND}" -gt 0 ]]; then
  printf '==> Pulling origin/%s...\n' "${BRANCH}"
  git pull --ff-only origin "${BRANCH}"
fi

if [[ "${NO_CACHE}" == "true" ]]; then
  printf '==> Rebuilding image (--no-cache)...\n'
  docker compose build --no-cache
  printf '==> Starting container...\n'
  docker compose up -d
else
  printf '==> Building and recreating container...\n'
  docker compose up -d --build
fi

printf '==> Waiting for zamOS on http://127.0.0.1:3000...\n'
READY=false
for _ in $(seq 1 20); do
  if curl -fsS http://127.0.0.1:3000 >/dev/null 2>&1; then
    READY=true
    break
  fi
  sleep 1
done

if [[ "${READY}" != "true" ]]; then
  printf 'ERROR: zamOS did not respond on http://127.0.0.1:3000 in time. Recent logs:\n' >&2
  docker compose logs --tail 30 >&2
  exit 1
fi

printf '==> Cleaning up dangling images...\n'
docker image prune -f

printf 'Verified: zamOS is running at http://127.0.0.1:3000\n'
docker compose ps
