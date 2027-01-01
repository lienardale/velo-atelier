# The two images the VPS runs (docs/deploy.md, "Docker images for the VPS"):
#
#   docker build --target runner  -t velo:<sha> .
#   docker build --target migrate -t velo-migrate:<sha> .
#
# They keep the checks of scripts/vercel-build.sh, in the same order around the
# database: a deployment-shaped build and the bundle guard here, then the
# environment contract and `prisma migrate deploy` in the migrate image, which
# the server runs to completion before it starts the new site.

# Inlined into the pages (canonical, hreflang, og:url), so it is fixed per image.
ARG NEXT_PUBLIC_SITE_URL=https://velo.alienard.fr

# The Node major follows .nvmrc (tests/unit/deploy/docker-image.test.ts).
FROM node:24-trixie-slim AS base
WORKDIR /app
ENV NEXT_TELEMETRY_DISABLED=1 CHECKPOINT_DISABLE=1
# Prisma's schema engine links OpenSSL, and picks its binary by looking for it.
RUN apt-get update \
  && apt-get install -y --no-install-recommends ca-certificates openssl \
  && rm -rf /var/lib/apt/lists/*

FROM base AS deps
COPY package.json package-lock.json prisma.config.ts ./
# `postinstall` runs `prisma generate`, which needs these.
COPY prisma ./prisma
COPY lib/env.ts ./lib/env.ts
COPY lib/db/env.ts ./lib/db/env.ts
RUN npm ci --no-audit --no-fund

FROM deps AS builder
ARG NEXT_PUBLIC_SITE_URL
# VERCEL_ENV marks a deployment for lib/env.ts and scripts/bundle-guard.ts, on
# the VPS as on Vercel: without it both accept the test flags.
ENV VERCEL_ENV=production NEXT_PUBLIC_SITE_URL=$NEXT_PUBLIC_SITE_URL
COPY . .
RUN npm run build && npx --no-install tsx scripts/bundle-guard.ts

# Only what the migration needs, at the versions the lockfile pins: the last
# command fails the build if npm moved one.
FROM base AS migrate-deps
COPY package.json package-lock.json ./
COPY scripts/docker/migrate-dependencies.mjs ./scripts/docker/
RUN node scripts/docker/migrate-dependencies.mjs keep prisma dotenv tsx zod \
  && npm install --no-audit --no-fund \
  && node scripts/docker/migrate-dependencies.mjs verify

FROM base AS migrate
ARG NEXT_PUBLIC_SITE_URL
ENV NODE_ENV=production VERCEL_ENV=production NEXT_PUBLIC_SITE_URL=$NEXT_PUBLIC_SITE_URL
COPY --from=migrate-deps /app/node_modules ./node_modules
COPY --from=migrate-deps /app/package.json ./
COPY prisma.config.ts ./
COPY prisma/schema.prisma ./prisma/schema.prisma
COPY prisma/migrations ./prisma/migrations
COPY lib/env.ts ./lib/env.ts
COPY lib/db/env.ts ./lib/db/env.ts
COPY scripts/check-env.ts ./scripts/check-env.ts
USER node
# The contract first: a wrong environment stops the deploy with nothing migrated.
CMD ["sh", "-c", "node_modules/.bin/tsx scripts/check-env.ts && exec node_modules/.bin/prisma migrate deploy"]

FROM base AS runner
ARG NEXT_PUBLIC_SITE_URL
ENV NODE_ENV=production VERCEL_ENV=production NEXT_PUBLIC_SITE_URL=$NEXT_PUBLIC_SITE_URL
ENV HOSTNAME=0.0.0.0 PORT=3000
# Owned by `node`: Next writes its page and image caches under .next.
COPY --from=builder --chown=node:node /app/.next/standalone ./
COPY --from=builder --chown=node:node /app/.next/static ./.next/static
COPY --from=builder --chown=node:node /app/public ./public
USER node
EXPOSE 3000
HEALTHCHECK --interval=30s --timeout=5s --start-period=60s --start-interval=1s \
  CMD ["node", "-e", "fetch('http://127.0.0.1:3000/api/health').then(r=>process.exit(r.ok?0:1),()=>process.exit(1))"]
CMD ["node", "server.js"]
