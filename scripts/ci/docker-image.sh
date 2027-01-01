#!/usr/bin/env bash
# Build the two images the VPS runs (Dockerfile) and prove they work against a
# throwaway Postgres 18, in the shape the server gives them: the migration in a
# network with no way out, and the site behind a proxy's headers.
#
# Needs Docker and nothing else. Everything it starts is removed on exit; the
# images stay.
#
#   IMAGE_PLATFORM=linux/arm64   build for this machine instead of the server
#   IMAGE_ARCHIVE=<file>         then write both images to <file>, as
#                                scripts/ci/deploy-vps.sh sends them
source "$(dirname -- "${BASH_SOURCE[0]}")/_lib.sh"
cd "$PROJECT_ROOT"
require_cmd docker "https://docs.docker.com/get-docker/"

SHA="$(git rev-parse HEAD)"
PLATFORM="${IMAGE_PLATFORM:-linux/amd64}"
POSTGRES_IMAGE="postgres:18-alpine"
SITE="velo.alienard.fr"
SITE_IMAGE="velo:$SHA"
MIGRATE_IMAGE="velo-migrate:$SHA"

log_step "docker build ($PLATFORM)"
docker build --platform "$PLATFORM" --target runner --tag "$SITE_IMAGE" .
docker build --platform "$PLATFORM" --target migrate --tag "$MIGRATE_IMAGE" .

work="$(mktemp -d "${TMPDIR:-/tmp}/velo-image.XXXXXX")"
run="velo-smoke-$$"

cleanup() {
  docker rm --force --volumes "$run-site" "$run-db" >/dev/null 2>&1 || true
  docker network rm "$run" >/dev/null 2>&1 || true
  rm -rf -- "${work:?}"
}
trap cleanup EXIT

fail() {
  log_err "$*"
  docker logs --tail 60 "$run-site" >&2 2>/dev/null || true
  exit 1
}

# Every variable the images need, and no other: what docs/deploy.md lists for
# the server's env file. Nothing here is a credential.
cat >"$work/env" <<ENV
POSTGRES_URL=postgresql://velo:velo@$run-db:5432/velo
POSTGRES_URL_NON_POOLING=postgresql://velo:velo@$run-db:5432/velo
AUTH_SECRET=ci-only-secret-32-chars-minimum-abcdef
AUTH_URL=https://$SITE
AUTH_TRUST_HOST=true
AUTH_GOOGLE_ID=ci-dummy
AUTH_GOOGLE_SECRET=ci-dummy
ENV

log_step "postgres ($POSTGRES_IMAGE)"
# `--internal`: the server's database network has no way out either, so a
# migration that downloads anything fails here first.
docker network create --internal "$run" >/dev/null
docker run --detach --name "$run-db" --network "$run" \
  --env POSTGRES_USER=velo --env POSTGRES_PASSWORD=velo --env POSTGRES_DB=velo \
  "$POSTGRES_IMAGE" >/dev/null
ready=0
for _ in $(seq 1 60); do
  # Over TCP: the first start answers on the socket before it is really ready.
  if docker exec "$run-db" pg_isready -qU velo -h 127.0.0.1; then
    ready=1
    break
  fi
  sleep 1
done
[[ "$ready" == "1" ]] || fail "postgres did not start"

migrate() {
  docker run --rm --platform "$PLATFORM" --network "$run" --env-file "$work/env" "$@" "$MIGRATE_IMAGE"
}
sql() { docker exec "$run-db" psql -U velo -d velo -tAc "$1"; }

log_step "a wrong environment migrates nothing"
if migrate --env ENABLE_TEST_PAGES=1; then
  fail "the migration ran with a test flag on"
fi
[[ "$(sql "select to_regclass('_prisma_migrations') is null")" == "t" ]] ||
  fail "the refused migration still touched the database"

log_step "migrate, twice"
migrate
migrate | tee "$work/second-run"
grep -q "No pending migrations" "$work/second-run" || fail "the second run was not a no-op"
[[ "$(sql "select count(*) from _prisma_migrations where finished_at is not null")" == \
  "$(find prisma/migrations -name migration.sql | wc -l | tr -d ' ')" ]] ||
  fail "not every migration was applied"

log_step "start the site"
docker create --name "$run-site" --platform "$PLATFORM" --init --cap-drop ALL \
  --security-opt no-new-privileges:true --env-file "$work/env" \
  --publish 127.0.0.1::3000 "$SITE_IMAGE" >/dev/null
docker network connect "$run" "$run-site"
docker start "$run-site" >/dev/null
origin="http://$(docker port "$run-site" 3000/tcp | head -1)"

healthy=0
for _ in $(seq 1 90); do
  state="$(docker inspect --format '{{.State.Health.Status}}' "$run-site")"
  if [[ "$state" == "healthy" ]]; then
    healthy=1
    break
  fi
  sleep 1
done
[[ "$healthy" == "1" ]] || fail "the site's own health check never passed"

# What Caddy sends for a visitor of the real address.
get() {
  curl -sS --max-time 30 --header "Host: $SITE" --header "X-Forwarded-Host: $SITE" \
    --header "X-Forwarded-Proto: https" --header "X-Real-IP: 203.0.113.9" "$@"
}
status_of() { get --output /dev/null --write-out '%{http_code}' "$origin$1"; }
expect_status() {
  local got
  got="$(status_of "$2")"
  printf "  %s %s\n" "$got" "$2"
  [[ "$got" == "$1" ]] || fail "$2 answered $got, expected $1"
}
expect_redirect() {
  local got
  got="$(get --output /dev/null --dump-header - "$origin$1" | tr -d '\r' | sed -n 's/^location: //Ip')"
  printf "  %s -> %s\n" "$1" "$got"
  # A path is as good: the browser resolves it against the address it asked.
  [[ "$got" == "https://$SITE$2"* || "$got" == "$2"* ]] ||
    fail "$1 redirects to '$got', expected $2 on https://$SITE"
}

log_step "health"
# The server empties .next/cache when it grows, by that relative path.
docker exec "$run-site" sh -c '[ "$(id -u)" = 1000 ] && [ -f server.js ] && mkdir -p .next/cache && [ -w .next/cache ]' ||
  fail "the site does not run as uid 1000 beside server.js, with a .next/cache it can write"
docker logs "$run-site" 2>&1 | grep -qF "[env] contract enforced (VERCEL_ENV=production)" ||
  fail "the environment contract did not run at boot"
[[ "$(get "$origin/api/health")" == '{"ok":true,"db":true}' ]] || fail "/api/health"

log_step "pages, in both languages"
for path in \
  /fr /fr/guides /fr/guides/check-brakes-disc /fr/acheter /fr/velo/demo /fr/velo/demo/controle \
  /fr/velo/demo/liste /fr/velo/demo/reglages /fr/connexion /fr/inscription \
  /fr/mentions-legales /fr/confidentialite /fr/opengraph-image \
  /en /en/guides /en/guides/check-brakes-disc /en/shop /en/bike/demo /en/bike/demo/checkup \
  /en/bike/demo/build-list /en/bike/demo/fit /en/sign-in /en/sign-up \
  /en/legal /en/privacy /en/opengraph-image \
  /robots.txt /sitemap.xml /tree-drawings.json; do
  expect_status 200 "$path"
done
expect_status 404 /fr/dev/bike3d
expect_status 404 /en/nope

log_step "redirects keep the public address"
expect_redirect / /fr
expect_redirect /fr/mes-velos /fr/connexion
expect_redirect /en/my-bikes /en/sign-in
expect_redirect "/api/session-expired?locale=en" /en/sign-in

log_step "content read from disk at run time"
# The list page is rendered per request with the brands of this bike's parts.
brand="$(sed -n '/^chain:/,/^ *entry:/s/^ *entry: \[\([^],]*\).*/\1/p' content/brands.yaml)"
[[ -n "$brand" ]] || fail "found no brand to look for in content/brands.yaml"
for path in /fr/velo/demo/liste /en/bike/demo/build-list; do
  get "$origin$path" >"$work/page"
  grep -qF "$brand" "$work/page" || fail "$path does not carry '$brand' from content/brands.yaml"
  printf "  '%s' in %s\n" "$brand" "$path"
done
get "$origin/fr" >"$work/page"
grep -qF "https://$SITE/fr" "$work/page" || fail "the pages are not built for https://$SITE"

log_step "the health route reports a lost database"
docker stop "$run-db" >/dev/null
expect_status 503 /api/health

docker image ls --format '  {{.Repository}} {{.Size}}' --filter "reference=velo*:$SHA"

if [[ -n "${IMAGE_ARCHIVE:-}" ]]; then
  log_step "write $IMAGE_ARCHIVE"
  docker save "$SITE_IMAGE" "$MIGRATE_IMAGE" | gzip >"$IMAGE_ARCHIVE"
  ls -lh "$IMAGE_ARCHIVE"
fi

log_ok "images passed"
