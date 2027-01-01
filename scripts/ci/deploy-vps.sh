#!/usr/bin/env bash
# Send the tested images to the VPS, which migrates, restarts the site, waits
# for its health check and goes back to the previous image on failure.
#
#   bash scripts/ci/deploy-vps.sh        (the `deploy` job of ci.yml, on main)
#
# The server's SSH key can run one thing, its deploy script for this app, and
# that script reads the commit from the command and the images from stdin:
# exactly what `docker save velo:<sha> velo-migrate:<sha> | gzip` writes, which
# is the file scripts/ci/docker-image.sh left after testing those two images.
source "$(dirname -- "${BASH_SOURCE[0]}")/_lib.sh"
cd "$PROJECT_ROOT"

fail() {
  log_err "$*"
  exit 1
}

[[ "${GITHUB_REF:-}" == "refs/heads/main" ]] || fail "only main is deployed (ref: ${GITHUB_REF:-none})"
[[ "${GITHUB_SHA:-}" =~ ^[0-9a-f]{40}$ ]] || fail "GITHUB_SHA is not a full commit sha"
for name in VPS_HOST VPS_SSH_KEY VPS_KNOWN_HOSTS IMAGE_ARCHIVE; do
  [[ -n "${!name:-}" ]] || fail "$name is not set"
done
# A value that starts with a dash would be read by ssh as an option.
[[ "$VPS_HOST" =~ ^[A-Za-z0-9][A-Za-z0-9.:-]*$ ]] || fail "VPS_HOST is not a host name or an address"
[[ -s "$IMAGE_ARCHIVE" ]] || fail "$IMAGE_ARCHIVE is missing or empty"

umask 077
ssh_dir="$(mktemp -d "${RUNNER_TEMP:-${TMPDIR:-/tmp}}/velo-ssh.XXXXXX")"
trap 'rm -rf -- "${ssh_dir:?}"' EXIT
printf '%s\n' "$VPS_SSH_KEY" >"$ssh_dir/key"
printf '%s\n' "$VPS_KNOWN_HOSTS" >"$ssh_dir/known_hosts"

log_step "deploy ${GITHUB_SHA:0:7}"
# `-F /dev/null`: nothing from the machine's own configuration applies, so the
# only host key accepted is the one in VPS_KNOWN_HOSTS.
ssh -F /dev/null -T \
  -i "$ssh_dir/key" \
  -o IdentitiesOnly=yes \
  -o BatchMode=yes \
  -o StrictHostKeyChecking=yes \
  -o UserKnownHostsFile="$ssh_dir/known_hosts" \
  -o GlobalKnownHostsFile=/dev/null \
  -o ConnectTimeout=20 \
  -o ServerAliveInterval=15 \
  -o ServerAliveCountMax=8 \
  "deploy@$VPS_HOST" "$GITHUB_SHA" <"$IMAGE_ARCHIVE"

log_ok "deployed ${GITHUB_SHA:0:7}"
