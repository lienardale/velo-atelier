# 021 — Self-hosted, Next does not know the site's address: half the English pages answered 500

**Date** 2027-01-01 · **Status** fixed ·
**Touches** `proxy.ts`, `lib/i18n/internal-rewrite.ts`, `app/api/session-expired/route.ts`,
`scripts/ci/docker-image.sh`

Found by the first run of the Docker image's smoke test. Never live: on Vercel,
and in CI, the two addresses below are the same.

## Symptom

In the image, behind the headers Caddy sends:

- `/en/shop`, and every path whose English name differs from the French one,
  answered 500. `/fr/acheter` and `/en/guides` answered 200. The log:
  `Failed to proxy https://velo.alienard.fr/en/acheter Error: getaddrinfo ENOTFOUND`.
- `/api/session-expired` sent the visitor to `https://0.0.0.0:3000/en/sign-in`.

## Cause

A self-hosted Next builds the request's URL from the address it LISTENS on, and
takes only the scheme from `X-Forwarded-Proto`
(`next/dist/server/lib/router-utils/resolve-routes.js`, `initUrl`). `Host` counts
only under `experimental.trustHostHeader`, which Next turns on by itself on
Vercel. So `request.nextUrl.origin` is `https://0.0.0.0:3000`.

Auth.js's `auth()` wrapper then replaces that origin with `AUTH_URL`'s
(`reqWithEnvURL`), and next-intl writes its rewrite from what it is handed:
`x-middleware-rewrite: https://velo.alienard.fr/en/acheter`. Next compares it
with its own origin, finds another site, and proxies to it over the network. On
the server that would have been a request to itself through Caddy.

CI could not see it: `AUTH_URL` there is `http://localhost:3100`, which is also
where Next listens.

## Fix

- `proxy.ts` puts a rewrite back on `request.nextUrl.origin`
  (`keepRewriteInternal`). Redirects keep `AUTH_URL`'s origin, which is right.
- `/api/session-expired` answers with a path, not a URL.
- `trustHostHeader` was not used: it is experimental, it writes `https://`
  whatever the scheme, and it would have to differ between CI and the image.

## Rule

Never build a URL for a visitor from `request.nextUrl.origin` or `request.url` in
a route handler. Inside `auth()`'s callbacks the origin is `AUTH_URL`'s and is
fine. `scripts/ci/docker-image.sh` runs the site on an address that is not its
public one, and is the only check that does.
