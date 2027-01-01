# CLAUDE.md

Guidance for Claude Code (claude.ai/code) working in this repository.

> **Rule: update this file in the same commit as any architecture change.**
> A new folder contract, a new naming contract, a changed script, a changed
> ownership boundary — it lands here or it did not happen.

---

## Environment

The Bash tool does **not** load `~/.zshrc`, so `node`/`npm`/`npx` are not on the
PATH by default. Prefix every shell call with:

```bash
source "$HOME/.nvm/nvm.sh" && nvm use 24 >/dev/null && cd /Users/alienard/Code/velo-atelier &&
```

`node -v` must print `v24.x` (`.nvmrc` = `24`, `engines.node` = `24.x`; a CI job
fails if the two disagree). Docker Desktop must be running for anything that
touches the database. The GitHub account is **`lienardale`** (the macOS user is
`alienard` — never use it as a GitHub handle).

**npm only.** No `pnpm`, no `yarn`, no `bun`, no committed `.npmrc`, and never
`--legacy-peer-deps`. `bun.lock` and `pnpm-lock.yaml` are gitignored on purpose:
a stray `/Users/alienard/Code/pnpm-lock.yaml` one directory up is why
`next.config.ts` pins `turbopack: { root: process.cwd() }`.

**Renovate writes `package-lock.json` with npm 11** — `constraints.npm` in
`renovate.json`, the major Node 24 bundles and the one CI's `npm ci` reads the
lockfile with. Unpinned, the hosted Renovate ran npm 12 (inferred from the
error, not read from its log), whose default `allow-remote=none` refuses this
tree under `--package-lock-only`: npm opens `@tailwindcss/oxide-wasm32-wasi`'s
`bundleDependencies` by fetching its tarball URL (npm/cli#9800, open). The
failure does not depend on the version bumped (reproduced on npm 12.2.0), so
every Renovate PR that touches the lockfile would carry `package.json` alone
and go red on every job that runs `npm ci` — PR #28 was the first
(`.debug/019`). Move the constraint with `.nvmrc`, and drop it once
npm/cli#9800 ships a fix. A Renovate PR whose diff has no `package-lock.json`
is this again: its "Artifact update problem" comment names the npm error.

**The current overrides and allowlist are in `package.json` and
`audit-ci.json`; the paragraphs below are dated.** On 2026-12-22 one update
removed six overrides (`@modelcontextprotocol/sdk`, `@hono/node-server`, `vite`,
`jsdom > undici`, `qs`, `systeminformation`) and three allowlist entries, added
`effect`, and held `radix-ui` below 1.7. The first section of
[`audit-ci-allowlist.md`](./audit-ci-allowlist.md) has the reasons.

**Renovate merges patch and minor updates itself** through their pull request
once the required checks are green (`platformAutomerge: false`). Majors, 0.x
minors and the packages with their own `automerge: false` rule (Next, React,
Prisma, Auth.js, next-intl, `pg`, three, Vitest, Playwright,
content-collections) wait for a person.

**`overrides` in `package.json` is the security fix; the audit allowlist is the
last resort.** A transitive dependency whose patched release its parent's
declared range excludes is pinned there — `toml`, `uuid`, `tmp`, `mysql2` and
`basic-ftp` today, plus the scoped `argparse` entry, the exact
`@modelcontextprotocol/sdk` and `vite` pins, the scoped exact
`jsdom > undici` pin, and since 2026-11-02 the exact `qs`,
`systeminformation` and `@hono/node-server` pins and the ranged
`express@^4` pin described below — and its
GHSA id is then **removed** from `audit-ci.json`,
so a regression fails the `audit` job instead of passing it silently. Every
override is an untested version for its parent, so each one carries a
compatibility note and a green `bash scripts/ci.sh` + `npm run build` in
[`audit-ci-allowlist.md`](./audit-ci-allowlist.md), which also justifies every
id that stays. A dependency whose parent already admits the patched release
needs no override, only `npm update <pkg>` — **unless the newest release that
range admits is inside the 7-day hold**: `npm update` takes the newest, so the
lowest clearing release is then pinned exactly (`mysql2`;
`@modelcontextprotocol/sdk` at 1.31.0 while 1.32.1 was a day old, raised to
1.32.0 on 2026-10-22; `vite` at 8.2.4 while 8.3.5 was a day old; `undici`
at 8.12.2 while 8.12.3 was five days old, scoped to `jsdom` because `shadcn`
and `@dotenvx/dotenvx` are on the 7.x line, which an unscoped pin would hand
a major they never declared).
**Resolve such a change one edit at a time and read the lockfile diff**: on
2026-10-22, one `npm install` over four edits also floated `rolldown` and
`@oxc-project/types` — seventeen entries, all inside the hold, none named by
an advisory — while the same edits applied in sequence moved thirteen
(`audit-ci-allowlist.md`, “How the lockfile was resolved”). The first five are written **unscoped**
(`"toml": "^5.0.1"`, not `"mdx-bundler": { "toml": … }`) on purpose — and the
reason is what the unscoped form _did_, not what the tree already looked like.
`main` resolved two of them TWICE: `uuid@8.3.2` beside
`mdx-bundler/node_modules/uuid@9.0.1`, and `tmp@0.1.0` beside
`external-editor/node_modules/tmp@0.0.33`. The unscoped entry is what collapsed
each pair to a single copy, which also moved `mdx-bundler` off uuid@9 and
`external-editor` off tmp@0.0.33 — larger jumps than the one top-level number
suggests, which is why
[`audit-ci-allowlist.md`](./audit-ci-allowlist.md) names and checks every call
site. A scoped entry would have pinned one copy and left the duplicate
vulnerable; an unscoped one also covers a second parent arriving later, which
is the direction that matters for a security pin. Scope one the day two parents
need different majors.

**The first scoped override was that day, and a different shape** (the
second, `jsdom > undici` since 2026-10-24, is the plain one: two parents on
two majors, above):
`"js-yaml@^3": { "argparse": "^2.0.1" }` pins a package that is not vulnerable
in order to remove one that is. `sprintf-js` (GHSA-hp3w-g68c-fv3c) has no
patched release, its only parent in the lockfile is `argparse@1`, and
`argparse@1` is required by nothing but `js-yaml@3`'s command-line tool, which
nothing here runs — so the edge is swapped for the dependency-free `argparse@2`
that `js-yaml@4` already installs. It is scoped because the two `js-yaml`
majors do need different `argparse` majors, and because of what each form does
the day another `argparse@1` consumer arrives: unscoped, that package silently
gets the v2 shim; scoped, `sprintf-js` returns and `audit` goes red. Reach for
this shape only when the swapped package is provably not loaded by its parent's
library code — the proof, and the one flag of the CLI it costs, are in
[`audit-ci-allowlist.md`](./audit-ci-allowlist.md), with the two things a
scoped key does that are easy to miss: a ranged key (`js-yaml@^3`) also
rewrites every `js-yaml` range that intersects it to `^3`, and **Renovate reads
an override as a dependency** — it would have proposed `argparse` 3, so
`renovate.json` caps it below 3. An override that must not float needs its cap
there in the same commit.

**A shipped direct dependency is bumped — never overridden, never
allow-listed.** `overrides` exists for a transitive whose parent pins it too
low, and the allowlist for a transitive **under** a dev tool that cannot reach
a request. Every entry in the array today is one of those: `deepmerge-ts`
under `prisma`, `extract-zip` under `@lhci/cli`, `minimatch` under the ESLint,
typescript-eslint, `ts-morph` and LHCI chains, and — by dependency
**path**, never by id — the two dev-only `zod@3.25.76` copies under `shadcn`
and under `@lhci/cli > lighthouse > puppeteer-core > chromium-bidi`. (`braces`
left on 2026-10-24: its advisory was withdrawn; the two `qs` ids left on
2026-11-02, fixed.) No entry is on a direct
dependency of any kind. GHSA-mrhx-c7xc-m3w5 is also the shipped `zod`'s id,
which is why its entries are paths: an id entry would pass a `zod` back at
4.5.4 in silence, and with the root reverted the gate fails on
`GHSA-mrhx-c7xc-m3w5|zod` (measured). The `shadcn>zod` entry is on `shadcn`'s
own copy of `zod`, not on `shadcn`: whether a direct `devDependency` could
itself be allow-listed has never come up here — do not read one out of this
rule. A
`dependencies` entry has neither excuse: it ships, and this repository owns
its version, so an advisory on one is answered by changing that version.
`next` is the worked example: GHSA-vcvr-r3jv-pc5j
(critical, CVSS v4 9.5, RCE in `next/og` `ImageResponse`, range
`>=16.2.0 <16.3.6`) went
live against the 16.3.4 pin while this branch was open, and both
`app/[locale]/opengraph-image.tsx` and
`app/[locale]/guides/[slug]/opengraph-image.tsx` build their card with exactly
that API. The answer was `next` **and** `eslint-config-next` to 16.3.6
together — the two are one pin, and the Stack table is where the number lives.

**Take the LOWEST release that clears the advisory, not the newest.**
`renovate.json` holds every update for 7 days — "a freshly published version
can be a compromised one" — and waives the hold only under
`vulnerabilityAlerts`, so that a security response is never _delayed_ by it.
The waiver is not a licence to skip the hold when nothing is delayed:
16.3.6 was the first patched release and 8 days old, so it cleared the
advisory **and** the hold. 16.3.7 (1 day old) and 16.3.8 (published 79 minutes
_after_ the advisory went public) fix nothing this tree needs and sit squarely
inside the window the hold exists for, on the largest single body of code the
site ships. Reach past the first patched release only when a later one fixes
something this tree needs — and when you do, record the skipped hold in
`audit-ci-allowlist.md` so it is a decision and not an oversight.

**The pin moved again on 2026-10-09, to 16.3.8, by the same rule.** Six
advisories GitHub published within two minutes of each other on 2026-10-07
(from 20:30:55Z) — one high, GHSA-cjq9-62q9-8jv4, SSRF in Image Optimization,
which `trivy` reports as CVE-2026-94483; four moderate; one low — all end at
`<16.3.8`. 16.3.8 is therefore the first patched release for every one of
them, and at 8 d 21 h old it had cleared the hold on its own, four hours
before the first of them was public. **`npm audit` proposes 16.4.0**, then
2 d 19 h old: its `fixAvailable` is the newest release, never the lowest, so
read the advisory's range and not the proposal. The paragraph above was
written on 2026-09-30, when no published advisory named a version above
16.3.6: "fixes nothing this tree needs" can only be judged on what is public,
and 16.3.8 turned out to be the vendor's fix for these six a week before they
were. [`audit-ci-allowlist.md`](./audit-ci-allowlist.md) has the table, the
exposure facts and what the bump changed in the build.

**And again on 2026-10-23, to 16.4.1 — a minor — by the same rule.** Two
CRITICAL advisories, unauthenticated remote code execution in the Image
Optimization API with SVG files (GHSA-2464-fhr4-w9xw) and in `use cache`
functions returning typed arrays (GHSA-673q-mjm6-r5xr), and one high, a Server
Actions DoS (GHSA-p3m5-59mp-jv5r), were published on 2026-10-22 from 15:50Z
against every 16.x up to 16.4.0. 16.4.1 is the first patched release and was
8 d 15 h old, past the hold. A minor changes what the boot hook rests on: all
four files those facts were checked against differ from 16.3.8, so the
refusal was measured again by behaviour (below, "A boot refusal is NOT an exit
code"), not by identity. The same change moved the `toml` override to
`^5.0.1` (a major; three DoS ids) and `ip-address` to 10.7.4. The allowlist's
"Seven advisories of 2026-10-22" section has the table, the exposure as read
and the gates.

**The same rule moved `zod` on 2026-10-24, 4.5.4 → 4.6.6**, the exact pin
kept. GHSA-mrhx-c7xc-m3w5 (high: memory exhaustion validating an oversized
constrained collection, `<4.6.6`) entered the feed on 2026-10-23 with nine
ids on other packages, and the scheduled check found `main` red. 4.6.6 is the
first patched release and was 13 d old; the diff was read for what this tree
uses (no export removed; a size-capped array, set or map now fails its cap
before any element is parsed). The guest import's contract is that case for
its arrays: a 200 KB payload inside every budget made 100 001 issues on 4.5.4
and one on 4.6.6 (measured). Not for its records, whose cap is a refine that
runs after their entries are parsed: one record inside the 256 KB budget
still makes about 33 000 issues on either version, and the uncapped records
of three signed-in actions (`fit`, `attributes`, `refinement`) about 57 000
inside the 512 KB body limit (measured; `docs/backlog.md` has it). The two dev-only copies of zod 3 have no patched
release, and an override to zod 4 broke `shadcn` at load — hence the path
entries above. The same change pinned `undici` under `jsdom`, took
`body-parser` 1.20.9 / 2.4.0 and `fast-uri` 3.1.9 **inside** the hold on the
maintainer's ruling, recorded with the date each clears it, and left the low
`serialize-javascript` id for after the hold, since it delays nothing. The
allowlist's "Ten advisories of 2026-10-23" and "`zod@3.25.76`, two dev-only
copies" sections have the tables, the proofs and the gates.

**Issue #41 (2026-11-02) answered five ids, none on a shipped package, by the
same rules.** `systeminformation` (one high), `@hono/node-server` and `qs`
are pinned EXACTLY at the lowest release that clears them, because what
`npm update` takes is inside the hold (5.33.19, 2.1.6 — published that
morning — and 6.16.2). `qs` needed `express@4.22.3` first: 4.22.2 declares
`~6.15.1`, and **`npm update express` does not move an `express@4` node that
two parents share** (it bumped the SDK's `express@5` instead, measured), so a
ranged `express@^4` override moves it. With that, one `qs@6.16.1` sits inside
every parent's range and the two older `qs` ids leave the array. `minimatch`
has no patched release short of 11.0.1 — inside the hold, and a major that
breaks ESLint, which calls `require("minimatch")` as a function (the 3.x API;
10 and 11 export an object) — so it is allow-listed, **by id**: audit-ci's
path for it changes between runs of the SAME tree (ESLint's dependency
cycles; three runs, 3, 1 and 3 unmatched paths), and a path entry that flakes
is a gate that measures the run. `npm ls minimatch --omit=dev` is empty. Each
new override has its cap in `renovate.json`. The deferred low
`serialize-javascript` id was taken by `npm update` (7.1.4, past the hold).
The allowlist's "Five advisories of 2026-10-27 to 30" has the tables, the
lockfile resolution and the gates.

---

## Stack

| Layer      | Choice                                               | Notes                                                                             |
| ---------- | ---------------------------------------------------- | --------------------------------------------------------------------------------- |
| Framework  | Next.js **16.5.1** (App Router, Turbopack)           | `eslint-config-next` pinned to the same exact version                             |
| Language   | TypeScript **5.9.x**                                 | capped `<7`; the TS 7 Go port breaks `next build` and `@typescript-eslint`        |
| Runtime    | Node **24**                                          | `.nvmrc`, `engines.node`, CI `node-version-file`                                  |
| i18n       | next-intl **v4**                                     | `localePrefix: 'always'`, `localeDetection: false`                                |
| Styling    | Tailwind **v4**, CSS-first                           | tokens in `styles/globals.css`; no `tailwind.config.*`, no `dark:` variants       |
| UI         | shadcn/ui + hand-rolled `components/ui-ext/`         | no `vaul`; `MobileSheet` is hand-rolled                                           |
| 3D         | React Three Fiber 9 + drei 10                        | **parametric geometry in code**, no glTF assets                                   |
| Database   | PostgreSQL 16 + Prisma **7.10.1**                    | driver adapter `@prisma/adapter-pg`; client generated into `lib/generated/prisma` |
| Auth       | Auth.js **v5** (beta)                                | Credentials + Google, JWT sessions                                                |
| Validation | zod **4**                                            | classic `zod` server/test-side, `zod/mini` in bundled code                        |
| Tests      | Vitest **4.1**, Playwright **1.63.0**, Lighthouse CI | coverage gate 80 %                                                                |
| Hosting    | Vercel (`cdg1`) + Neon Postgres                      | `vercel-build.sh` migrates production; `migrate-preview.yml` the `preview` branch |
| Next host  | Docker images for an OVH VPS (`Dockerfile`)          | built and tried by CI on every run, deployed only while `VPS_DEPLOY` is `true`    |

---

## Commands

```bash
npm run dev            # tree drawings, content:generate (lib/content/generated), then Turbopack dev server on :3000
npm run build          # tree drawings, content:generate (structural check + lib/content/generated), next build
npm run start          # next start: a PRODUCTION server — refused (500s, EnvValidationError in its log) while
                       # AUTH_GOOGLE_ID / AUTH_GOOGLE_SECRET are empty, as .env.example ships them (dev is fine)
npm run drawings       # render the decision tree's drawings to public/tree-drawings.json
npm run drawings:check # fail if that file is stale (runs in scripts/ci/content.sh)
npm run lint           # ESLint (flat config)
npm run format:check   # Prettier
npm run typecheck      # prisma generate, content-collections build, content:generate, tsc --noEmit
npm test               # every Vitest project (integration is dropped, with a warning, when no _test DB answers)
                       # WARNING: `boot` joins whenever .next/BUILD_ID exists — i.e. in any worktree that has
                       # built. It spawns `next start` four times against the build ON DISK (a stale .next
                       # is what it tests, not your working tree) and NEEDS a reachable database; unlike
                       # integration it has no graceful drop: without one, two of its four cases fail at
                       # once on a 503 (about half a second each, not a 90 s wait).
                       # `rm -rf .next` or `--project=unit …` to run without it.
npm run test:coverage  # Vitest + the coverage thresholds (this is the gate, not a report) — same boot caveat
npm run e2e            # Playwright, every project (needs a production build first; pass --project=<name>)
npm run e2e:mobile     # Playwright on the mobile profiles
npm run e2e:docker     # Playwright in the amd64 CI image: the Linux reproducer (scripts/ci/e2e-docker.sh)
npm run perf           # Playwright perf + perf-mobile (hard WebGL counters + the @soft timings)
RUN_LOCAL_PERF=1 npm run perf:local  # the real-GPU gate: p95 frame cost <= 16.7 ms, writes .perf/local-<date>.json
npm run lhci           # Lighthouse CI = bash scripts/ci/lighthouse.sh (needs a build; audits a server on
                       # .env.test's _test database unless the shell exports POSTGRES_URL[_NON_POOLING])
npm run db:up          # docker compose up -d --wait (main checkout only)
npm run db:setup       # docker compose + migrate + seed (localhost only)
npm run db:seed        # prisma db seed — idempotent upserts; refuses a non-local host unless ALLOW_REMOTE_SEED=1
npm run db:reset       # destroy the volume and rebuild from scratch
npm run content:check  # validate content/** (--strict)
npm run content:new    # scaffold content/guides/<kind>-<slug>/{fr,en}.mdx; --part flags go after a --
npm run ci:local       # bash scripts/ci.sh, the local mirror of the GitHub Actions pipeline
```

---

## Folder layout

No `src/`. The `@` alias is the repository root.

```
app/[locale]/…       routes (FR default, EN via routing.pathnames)
auth.ts auth.config.ts proxy.ts     Auth.js split; proxy.ts is Node-only in Next 16
lib/domain/          pure TS data + engine — zero React, zero Prisma
lib/bike3d/          pure geometry (three imports allowed, no React)
lib/content|checkup|shop|geometry|bike|guest|auth|security|db|actions|i18n|hooks|seo|a11y|testing
lib/env.ts           the environment contract — checked at the Vercel build, enforced again at every boot
instrumentation.ts   register() calls getEnv() once per server start; Next never runs it during a build
components/ui/       generated shadcn — do not hand-edit
components/ui-ext/   hand-rolled primitives (Stepper, Callout, MobileSheet, …)
components/i18n/     ClientMessages — the per-route next-intl provider
components/bike3d/   R3F scene; components/bike3d/parts/** are declarative only
content/             MDX guides + YAML data (CC BY-SA 4.0)
messages/{fr,en}/    one JSON file per namespace
prisma/              schema, migrations, seed
tests/               unit, ui, bike3d, integration, security, e2e, perf
scripts/             ci/, db/, perf/, docker/, content tooling; vercel-build.sh + check-env.ts are the Vercel build
Dockerfile           the two VPS images: `runner` (the site) and `migrate` (contract, then migrate deploy)
docs/                contributor and operator docs — every one is linked from README.md
.debug/              NNN-*.md investigation notes, indexed in .debug/README.md
```

---

## Contracts to respect

- **Part identity** — `PartId` is kebab-case with a position suffix when paired
  (`brake-caliper-front`). Every `PartDefinition` carries exactly one of
  `meshId` (it is rendered) or `hostPartId` (it is clickable through its host).
- **Bike state** — `answers` is the source of truth and is persisted; `spec` and
  `parts` are derived (`buildBikeSpec`, `partsForSpec`) and recomputed on every
  write. `validateBuild(unknown)` is the only entry point for user-supplied JSON.
- **Guide frontmatter** — the discriminator field is `kind`
  (`check | replace | clean | adjust | measure`), never `type`.
- **Server actions** — always `withUser()` (which runs `auth()` +
  `assertSameOrigin()`), a `.strict()` zod schema, an ownership predicate that
  nests `bike: { userId }`, and an `ActionResult<T>` return. Expected failures
  are returned, never thrown. Messages are **keys**, never French strings.
- **Not-found over forbidden** — another user's resource returns 404, not 403.
- **Session cookie** — the `jwt` callback drops a token whose `sessionVersion`
  differs from the row on EVERY trigger, `update` included (a stolen cookie must
  not adopt a new number). `changePasswordAction` keeps its own device signed in by
  re-issuing the cookie (`lib/auth/session-cookie.ts`), never via `unstable_update()`.
  Background requests must never write OR delete it — a late answer for an old
  token would overwrite or delete a newer cookie. Auth.js writes the JWT cookie on
  every read, so `proxy.ts` keeps that refresh only on a document navigation with a
  token at least 24 h old (`sessionRefreshPolicy`, the plan's `updateAge`), drops
  every session cookie on router/prefetch requests and action POSTs, and
  `GET /api/auth/session` writes none (`withoutSessionWrites`). See `.debug/003`.
- **Protected pages** are guarded by `authorized()` in `proxy.ts`, and read the user
  with `requireSignedInUser(locale, page)` / `redirectToSignIn()` — never a bare
  redirect to `/connexion`: a session the proxy still believes but `@/auth` rejects
  must go through `/api/session-expired` (clears the cookie) or it loops.
- **Adding a first password** (Google-only accounts) requires a Google sign-in within
  10 minutes (`lib/auth/reauth.ts`, `authAt` / `authProvider` claims) and signs
  every other device out.
- **Domain data** — `validateBuild` is hand-written (zod-free barrel); rule messages
  are keyed per rule group (`rules.<group>.{message,fix}`); `parts.units.*` messages
  take `{ value }`.
- **Messages** — next-intl keys are leaves: a key is either a string or an
  object, never both; ids that become key segments never contain `.`. Every
  user-facing string exists in **both** `messages/fr/` and `messages/en/`;
  `tests/unit/i18n/messages-parity.test.ts` enforces it.
- **The catalogue the SERVER reads is whole; what reaches the BROWSER is
  declared per route.** `lib/i18n/request.ts` still merges all 16 namespaces
  (`lib/i18n/namespaces.ts`) for `getTranslations`. `NextIntlClientProvider`
  does not: every route mounts
  `components/i18n/ClientMessages.tsx` with its own entry of
  `lib/i18n/client-namespaces.ts` — the locale layout for the shell, a segment
  layout where one exists (`velo/[id]`, `(protected)`, so their `error.tsx` is
  covered), the page otherwise, wrapping everything it returns. Handing the
  provider the merged catalogue cost every page 86 116 B of RSC flight, 46 % of
  the home document (`.debug/008`).
  **A nested provider REPLACES messages, it never merges**, so a namespace left
  out is a component rendering its keys at the visitor, not a smaller payload.
  `tests/unit/i18n/client-namespaces.test.ts` is what makes that unshippable: it
  walks each route's client module graph and fails with the exact set to
  declare. It resolves every uncertainty against the payload — an import it
  cannot resolve fails the run, and a `useTranslations()` with **no literal
  namespace** requires all 16 — so client code never uses a root translator.
  A message key chosen at RUNTIME (an action's `fieldErrors`, a part's
  `labelKey`, a build-list line's reason or compatibility rule) is resolved with
  `translateScopedKey` (`lib/i18n/scoped-key.ts`) inside translators bound by
  literal `useTranslations("…")` calls: `usePartsText()` (`parts`),
  `useBikeActionText()` (`bike`, `errors`), `form-parts.tsx`'s
  `useActionMessage()` (`errors`, `auth`) and `useListText()`
  (`components/build-list/list-text.ts`: `guides`, `rules`); a key outside those
  namespaces is reported missing, never resolved elsewhere. No route declares
  the whole catalogue any more (W4). `app/[locale]/velo/[id]/controle` and
  `app/[locale]/velo/[id]/liste` mount their own `ClientMessages` inside the `velo/[id]`
  layout's, and a nested provider replaces messages, so each declares
  everything its subtree reads. `useDecisionText()`
  (`components/decision-tree/decision-text.ts`) is the one-namespace version of
  the same idea.
- **Navigation** — always import `Link`, `redirect`, `usePathname`, `useRouter`
  and `getPathname` from `@/lib/i18n/navigation`, never from `next/link` or
  `next/navigation`.
- **URL state** — the App Router has no shallow routing. Decision-tree answers
  and `?part=` are written with `history.replaceState` / `pushState`, and every
  `useSearchParams` consumer sits inside a `<Suspense>` boundary. **That
  boundary is not free, so keep what is inside it small.** A `useSearchParams()`
  read during render on a statically prerendered route makes Next render the
  fallback into the HTML and mark the boundary for client rendering — React then
  DISCARDS the prerendered DOM and builds that subtree again instead of
  hydrating it. The decision tree used to be inside one, and that second render
  was the home page's extra long task and the 7 % `/fr` and `/en` were over
  their 300 ms TBT budget by, plus 59 % of their CLS budget in the
  fallback-to-content swap (`.debug/008` measured it, `.debug/011` removed it).
  The tree reads `window.location.search` through
  `components/decision-tree/location-search.ts` (a `useSyncExternalStore` with
  an empty **server snapshot**, so the prerendered HTML and the first client
  render agree), subscribes to `popstate`, and calls
  `notifyLocationSearchChanged()` after its own history writes, which fire no
  event. Its one surviving `useSearchParams` consumer is `RouterSearch`, which
  renders `null` and exists only to notice a router navigation that changes the
  query without leaving the route (the header logo): an empty fallback means
  React discards nothing.
  **A prerendered tree is on screen before it is listening**, so it sets
  `data-hydrated="true"` on its `<section>` from a ref callback and e2e waits
  for that, not for the element: a click in that window is dropped, and
  `networkidle` is not "Next has finished prefetching" either (`.debug/011`).
  **A controlled input whose value comes from `useSearchParams` reverts until
  the router catches up.** Next applies our `replaceState` to
  `useSearchParams` in a transition, and React puts a controlled input back to
  its prop at the end of the event. From Next 16.4.1 that transition landed
  34–133 ms after a click on `/guides`' "for my bike" checkbox (CI Linux image,
  page prefetches in flight), and Playwright's `check()` failed on the
  unchecked box. `GuideFilters` therefore also keeps the query it wrote in
  state, set in the handler and read only until `useSearchParams` moves — and
  dropped then, or a later navigation back to the old query would show it
  again (`components/guides/GuideFilters.test.tsx`, `.debug/017` §2.7). A new
  filter of that shape does the same.
- **`server-only`** is imported only in `app/**` server files,
  `components/mdx/index.ts` (the MDX rendering boundary: importing that barrel
  from a client component fails the build), `lib/auth/password-policy.ts` and
  `lib/actions/with-user.ts`. Everything reachable from `prisma/seed.ts` and
  `scripts/**` must be plain Node (`tests/unit/no-server-only-in-scripts.test.ts`
  walks the graph).
- **Prisma** — import the client from `@/lib/generated/prisma/client`, never
  from `@prisma/client` (ESLint enforces it; a type-only import is allowed for
  the adapter cast in `auth.ts`).
  **Errors are EVENTS, not stdout**: the client is built with
  `log: [{ emit: "event", level: "error" }]` and `lib/db/prisma.ts` prints them
  itself, dropping exactly one line — `lib/db/log.ts`'s
  `isExpectedNotFoundLog`, which matches the target `authAttempt.update` +
  P2025's "required but not found" **on the last non-empty line of the
  message**, the engine's own sentence. Never the whole message: outside
  production Prisma's `colorless` format opens with the caller's source lines,
  and a comment quoting the wording above an `update(` made a P1001 — the
  database unreachable — on that target read as the expected miss under
  `NODE_ENV=development` and `test` (measured on Prisma 7.10.0 from a probe
  written that way; `rate-limit.ts` holds no such comment, and production's
  `minimal` format has no frame to match). Prisma logs where it THROWS
  (`handleAndLogRequestError`), so `createPrismaRateLimiter`'s two conditional
  `UPDATE`s — which read "no row" as their verdict, not as a failure — wrote
  two P2025s to the log per fresh key (both statements miss), one per expired
  window and none for an open one: up to six on a first sign-in, which
  consumes three fresh buckets (`lib/auth/authorize.ts`; all counted on
  PostgreSQL with Prisma 7.10.0). A `catch` downstream could not stop it:
  the filter has to be in the listener. Do NOT widen it into "ignore P2025",
  and do not add a read to avoid the miss — the single conditional `UPDATE` is
  what makes the limiter correct under a burst. Register the listener on the
  freshly constructed value: the `PrismaClient` annotation collapses the log
  generic to `never`, so `prisma.$on(…)` off the export does not typecheck.
  Neither literal is ours, so
  `tests/integration/prisma-error-log.test.ts` drives the real limiter against
  real PostgreSQL and checks that what Prisma emits is still what the filter
  recognises, last line included — and fails loudly if Prisma ever stops
  emitting it at all, which would make the filter dead code to delete rather
  than keep. (That tier runs with `NODE_ENV=test`, so it holds the FRAMED
  format; production's frameless one is held by the recorded messages in
  `tests/unit/db/log.test.ts`.)
  **Taking the events made our listener the only thing that prints a Prisma
  error**, so silencing it is now a silent outage rather than a noisy one: a
  `() => {}` in place of the body dropped 43 real `[prisma]` lines from a
  local run with all 389 integration tests still green (found in review, W5 —
  the commit that recorded it says "a CI run", on a branch that had never run
  on GitHub Actions). The
  body is therefore `lib/db/log.ts`'s `reportPrismaError` — one call, so it
  can be unit-tested in both directions — and the WIRING is pinned separately
  on the shared singleton, by two tests in `prisma-error-log.test.ts` that
  listen differently ON PURPOSE. That it still SPEAKS: `console.error`, our
  `[prisma]` prefix, exactly one line for a `bike.update` on an absent row — a
  unit test of the function alone stays green with the `$on` deleted. That the
  noise has not COME BACK: the real limiter through the singleton on a fresh
  key, with `console.log`, `info`, `warn` and `error` all recorded, every
  argument joined, no prefix filter, and not one line carrying the wording.
  That second recorder is what fails when `"error"` or
  `{ emit: "stdout", level: "error" }` goes back into the client's `log` —
  instead of the event entry or, the quiet mistake, BESIDE it, where `tsc`,
  ESLint, the unit tests and the speaking test all stay green (measured) and
  two `prisma:error` lines per fresh key return. Prisma's own print is
  `console.log("prisma:error", message)`: stdout, two arguments, no `[prisma]`
  prefix — which is why the first version of that test, `console.error` plus
  our prefix, passed with the very line this change removes back in the log.
  Keep both; either on its own proves nothing about the other.
  `event.message` is Prisma's text, printed verbatim: for a
  `PrismaClientValidationError` it includes the call's arguments, so the
  `[prisma]` line must not be forwarded unredacted to a third-party sink
  (unchanged from `log: ["error"]`, which printed the same message). And the
  listener belongs to the client, which outlives a hot reload on `globalThis`:
  an edit to `lib/db/log.ts` needs a dev-server restart to take effect (shown
  by re-evaluating both modules — same client, same listener — not observed
  under `next dev` itself).
- **No logic in `components/bike3d/parts/**`** — no `if`, no `switch`, no
  ternary, no `&&` / `||` / `??`, no loops. Decide in `lib/bike3d/**`, pass a
  prop. ESLint enforces it via `no-restricted-syntax` scoped to that folder.
- **Illustrations are RSC-rendered** — `components/illustrations/index.ts` is the
  generated barrel of all 91 drawings (95 exports: the 91, the placeholder, the
  props type, and the name → component map with its lookup;
  `docs/illustrations.md`). Only server files may import
  it: guides go through `components/mdx/Illustration.tsx`, the decision tree
  through `components/decision-tree/tree-illustrations.tsx`, which hands the
  client tree already-rendered nodes, and the build list's "Comment mesurer"
  through `components/build-list/measure-drawings.tsx` (ids registered in
  `lib/shop/measure-drawings.ts`). A `"use client"` file that imports the
  barrel puts all 91 drawings in the route's first-load JS. A drawing with numbered
  `data-callout`s always ships with its legend (`illustrations.<id>.callouts.<n>`),
  in the guide renderer and in the tree's `HelpFigure` alike.
- **The decision tree's drawings are split: frame here, shapes over the wire**
  (`.debug/007`). The tree navigates on the client, so every drawing it can
  reach has to be in the browser before the visitor asks for it — and putting
  all 54 in the page's RSC payload cost the home page 139 kB of shapes for the
  one drawing the first screen shows (LCP 3.6 s, TBT 336 ms, perf 0.81).
  `scripts/gen-tree-drawings.ts` (`npm run drawings`, run by `build` and `dev`)
  renders them with `components/illustrations/tree-geometry.tsx` into
  **`public/tree-drawings.json`**, which is **committed** — the `lighthouse` and
  `e2e` jobs restore only `.next/` from the build artifact while `next start`
  serves `public/` from the checkout — and kept fresh by
  `gen-tree-drawings --check` in `scripts/ci/content.sh`.
  `components/decision-tree/TreeDrawing.tsx` (client) draws the `<svg>` frame,
  the `<title>` and the callout legend, and fetches the map once after
  hydration. `treeFrameAttrs()` is the one definition of that frame, shared with
  `TreeIllustrationFrame` and pinned by `tree-geometry.test.tsx`. The rendering
  cannot move into `app/**`: Turbopack refuses `react-dom/server` there, and the
  RSC runtime cannot run the synchronous DOM renderer at all.
- **That artifact is data over a closed vocabulary, never markup.**
  `components/illustrations/tree-drawing-node.ts` lists the tags, attributes and
  `style` properties a drawing may use; `renderTreeGeometry()` parses its own
  renderer's output with a narrow tokenizer that throws on anything else, and
  asserts every tag, attribute, value and declaration against those lists, so
  the build fails the day a drawing introduces something new. Adding to either
  list is a security decision: the tag must be inert and the attribute must not
  be able to reference anything outside the drawing. This is what lets
  `TreeDrawing` replay the shapes as ordinary React elements — the repository
  uses React's raw-HTML escape hatch nowhere outside `components/mdx/`, and
  `tests/security/xss-form-inputs.test.ts` greps every source file, comments
  included, to keep it that way.
- **The home page's `<h1>` block is rendered by the SERVER and handed to
  `DecisionTreeFrame` as a node** (`app/[locale]/page.tsx` → `hero=`), never
  imported by it. Two reasons: `DecisionTreeHero` has no `"use client"`, so that
  way it ships no JavaScript on the site's tightest first-load budget; and it is
  the LCP element, so it must be a node nothing re-renders — `.debug/007` is
  LCP 3.6 s on a 1.7 s FCP, caused by Chrome reporting a re-created node as a
  second, much later candidate. Every other page of the site has LCP == FCP; the
  home page did not. `tests/e2e/decision-tree.spec.ts` asserts on the raw
  document, with no JavaScript run, that the hero AND the tree's first question
  are both in it.
- **Build-time flags must be literals** — Next only inlines a `NEXT_PUBLIC_*`
  variable that EXISTS at build time; an unset one stays a runtime lookup, so
  `process.env.X === "1" ? dynamic(…) : null` keeps its `import()` in the graph
  and the "gated" code ships. `next.config.ts` therefore normalises
  `NEXT_PUBLIC_TEST_HOOKS` to `"1"`/`"0"` in `env`, and `scripts/bundle-guard.ts`
  asserts on the build output that `window.__va` is present iff the flag is on
  (and that no `new Function`/`eval` ships at all). It runs after every build:
  `scripts/ci/build.sh` and `scripts/vercel-build.sh`. **`scripts/ci/build.sh`
  exports `NEXT_PUBLIC_TEST_HOOKS=0` unless the caller set one** — `.env.example`
  ships `1` for `npm run dev` and `next build` reads `.env.local`, so without
  that pin every local build had the hooks on and `ci:local` asserted the
  _present_ direction, the same one CI's `build` job asserts (`.debug/009`).
- **`window.__va.bike.camera()` is a read.** `CameraState`
  (`lib/testing/e2e-hooks.ts`) has `position`/`target` as the last frame drew
  them and `endPosition`/`endTarget` where camera-controls is heading. Unlike
  `screenPositionOf`, it never calls `update()`. `reduced-motion.spec.ts`
  asserts on the gap between the two, sampled per rendered frame
  (`renderFrames(1)`), never per wall-clock second: under `reduce` it is below
  1e-4 one frame after a focus (measured 0); with motion it is above 1e-3 and
  closes over more than one frame. A frame count is an annotation only — it
  measures the machine (`.debug/015` §3, §10).
- **`lib/env.ts` is the environment contract, and two things run it** (W5):
  `scripts/check-env.ts` during the Vercel build, and `instrumentation.ts`
  every time a server starts. `register()` calls `getEnv()` once, gated on
  `NEXT_RUNTIME === "nodejs"`. **Next does NOT run it during a build**
  (`NEXT_PHASE=phase-production-build` returns early), so `next build` — and
  with it `npm run build` and `scripts/ci/build.sh` — still needs no database
  and no secret. That same fact is why the hook alone was not enough: a scope's
  VALUES (a 31-character `AUTH_SECRET`, an `AUTH_URL` without its scheme, a
  forbidden flag) would first be evaluated by the DEPLOYED server, after a
  green build and, on production, after `prisma migrate deploy` — a live
  deployment whose pages answer 500, not a failed deploy (the 500s measured
  under `next start`; on Vercel expected, not observed — "No refusal has been
  observed on Vercel", below). And a pull request's preview only ever
  evaluates the Preview scope, so Production's values would be met for the
  first time by production.
  **So `scripts/vercel-build.sh` refuses first, in this order, before the
  database is touched**: (1) a `VERCEL_ENV` that is not `production`,
  `preview` or `development`, unset included; (2) `NEXT_PUBLIC_TEST_HOOKS`;
  (3) the whole contract — `npx tsx scripts/check-env.ts`, which is
  `parseEnv(process.env)`, unweakened. Only then (4) `prisma migrate deploy`
  (production only), `npm run build`, `scripts/bundle-guard.ts`. A violation
  fails the BUILD with the variable's name (never its value) and nothing is
  migrated. Vercel's documentation says the production domains move only to a
  deployment that succeeded, so the previous one should keep serving — that
  half is documented, NOT observed: the preflight has run on Vercel since
  (2026-10-06, a preview build and a production build, both satisfied), and
  no build has been refused there. `check-env` has TWO callers: this script,
  and the `migrate` image's command (below, "Two hosts, one repository"). It
  is not in `npm run build` and not in
  `scripts/ci/build.sh`, because CI builds without a production secret
  (`migrate-on-deploy.test.ts` keeps it out); `vercel-build-guard.test.ts`
  executes the script and the preflight for real — its `npx` stub passes that
  one command through, or a broken preflight would be swallowed green. A
  MISSING variable stops zod before the cross-field rules, so one refused
  build may not name the forbidden flag or the absent `AUTH_URL` beside it;
  `check-env` says so when that can be the case ("the next build may name
  more").
  **Step 1 exists because every guard keys off `VERCEL_ENV`** — the hooks
  refusal, the contract's flag refusal and its production requirements,
  `bundle-guard`, the migrate gate — and without the variable all of them
  failed OPEN at once: run with it unset, this script built with
  `NEXT_PUBLIC_TEST_HOOKS=1` and exited 0, having skipped the migration with
  one log line (measured in review). Vercel documents `VERCEL_ENV` as present
  only while the project's "Enable access to System Environment Variables"
  setting is on; what a build sees with it off was not observed, and step 1 is
  what makes that not matter. Nothing but `vercel.json`'s `buildCommand` runs
  that script — a local or CI build is `npm run build` /
  `bash scripts/ci/build.sh`.
  **A boot refusal is NOT an exit code** (Next 16.3.6, measured with
  `next start`, and again on 16.3.8 and on 16.4.1 when the pin moved — the W5
  plan assumed otherwise). `prepareImpl()` awaits
  `register()`, but `NextNodeServer`'s constructor fires
  `this.prepare().catch(err => console.error("Failed to prepare server", err))`,
  so the rejection is logged and swallowed there and `start-server.js`'s
  `process.exit(1)` is never reached. Next prints "Ready" all the same, the
  socket stays bound, and for as long as the process lives **every page, route
  handler and metadata route answers 500** — `/api/health`, `/fr`,
  `/fr/connexion`, `/robots.txt`, `/sitemap.xml` and `/favicon.ico` were the
  ones polled — **while files under `/_next/static` and `public/` are still
  served**: Next's router server answers those itself, before a request
  reaches the server whose `prepare()` rejected. "Serves nothing" would be one
  word too many, and the difference is the real reason the hooks flag has to
  be refused at BUILD time: a boot refusal keeps every page from loading a
  poisoned bundle and leaves the chunk itself one URL away (on a refused
  hooks-on build the 4 862-character chunk carrying `__va` answered 200).
  `scripts/ci/build.sh`'s boot check (curl `/api/health`) is what turns a
  refusal into a failed step, and `tests/boot/**` samples the status instead
  of waiting for an exit.
  **A 500 from `/api/health` is a verdict, never a boot race.** A request that
  arrives while `register()` is still running is HELD and answered once it
  settles (`start-server.js` awaits its handlers, `handleRequest` awaits
  `prepare()`); before the port is bound the connection is refused, and that
  is the only thing worth retrying. A healthy server never answered 500 on its
  way up — none in the 2 700 to 3 000 answers each of three servers gave four
  clients polling from the moment of spawn, and none in review with
  `register()` held open for four seconds — and the route itself only returns
  200 or 503.
  **No refusal has been observed on Vercel — only the passing path**, on
  2026-10-06: the preview `dpl_4MS8nEKgrqYoUoVVrkoWeD5wh17f` and production's
  `dpl_8fUtvWonaB42YUxGCwha8aBsmn8F` each showed the preflight's
  `check-env: environment contract satisfied (…)` in the build log, the `[env]`
  line below in the runtime log (one per function cold start) and a 200 from
  `/api/health` (`docs/deploy.md` §2, "Read on Vercel"). Of a refusal, expect
  LESS than "everything is down" there:
  static assets and prerendered routes are normally served
  from the CDN without invoking a function, so a refused deployment may well
  go on answering 200 for a page. `/api/health` answering 500 is the
  diagnostic, the runtime log has the variable's name, and
  [`docs/deploy.md`](./docs/deploy.md) has the recovery (Instant Rollback).
  **On a deployment, a passing check prints one line** —
  `[env] contract enforced (VERCEL_ENV=…)`, once per process. Next loads the
  hook from its own build output and treats a missing file as "no
  instrumentation" without a word, so a 200 alone cannot tell "the contract
  passed" from "the hook never shipped"; the runtime log can. A local or CI
  server (no `VERCEL_ENV`) prints nothing: the line would be noise in every
  Playwright run. `tests/unit/deploy/instrumentation.test.ts` holds what the
  hook itself does (the line on each of the three scopes, silence locally, the
  rejection, the `NEXT_RUNTIME` guard) — the boot tier cannot stand in for it,
  because it tests a BUILD.
  **The three test flags are refused when `VERCEL_ENV` is SET, not when
  `isProduction`**, and that distinction is what made the wiring possible: the
  `next` CLI defaults `NODE_ENV` to `production` for every command but `dev`,
  so the CI boot check, Playwright's web server, Lighthouse and perf all start
  a production server ON PURPOSE with `ENABLE_TEST_PAGES=1`. `VERCEL_ENV` is
  set by Vercel, and to `production` by the `Dockerfile`, and by nothing else.
  The flags are refused on every value it can hold — a PREVIEW URL is public,
  and `development` is pinned too — and in every spelling `flag` reads as on (`1 | true | yes`, any case). The converse
  is the sharp edge: with `VERCEL_ENV` ABSENT the refusal is off, by design
  for a local production server and by accident for a deployment that has
  lost the variable. Nothing in `lib/env.ts` can tell those two apart, which
  is what step 1 of `vercel-build.sh` is for; a production server that is
  neither on Vercel nor one of our images accepts the three flags, and that is
  the rule, not an oversight.
  `VERCEL_ENV` itself is an enum that fails CLOSED: `staging` is an
  `EnvValidationError` (pinned in `tests/unit/db/env.test.ts`), never "not
  production". Do not widen it — an unknown value read as non-production
  would drop the `AUTH_URL` and Google requirements without anyone having
  chosen to. Vercel documents three values for it and puts a Custom
  Environment's name in `VERCEL_TARGET_ENV`, which nothing here reads; what
  `VERCEL_ENV` actually holds on such a deployment was not observed (the
  project has Production and Preview only), so read the first one's build
  log rather than assuming either way. `AUTH_URL` and the Google pair are
  unchanged: required when `isProduction`.
  `NEXT_PUBLIC_TEST_HOOKS` is inlined by the bundler, so no boot check can take
  it back: **`scripts/vercel-build.sh` exits 1 on it before the contract
  preflight and before `prisma migrate deploy`** (step 2 — its message says
  what the flag DOES, and it needs nothing installed), and
  `scripts/bundle-guard.ts` refuses the same pair again after the compile
  instead of following the flag
  (`tests/unit/deploy/bundle-guard-deployment.test.ts` executes it). The two
  read the flag differently ON PURPOSE: vercel-build.sh takes `1 | true | yes`
  like `lib/env.ts` does, because it is asking what an operator MEANT;
  bundle-guard takes `"1"` only, because it is asking what is in the bytes,
  and `next.config.ts` inlines the literal `"1"` for nothing else — on `true`
  the hooks are never compiled and the ABSENCE rule is the correct one to run.
  Consequence for every step that starts a server: the environment has to be
  complete. **`npm run dev` works with the Google pair empty; `npm run start`
  does not.** From the README's `.env.local` a `next start` prints "Ready" and
  then answers 500 for every page, and the reason is only in its log:
  `EnvValidationError`, `AUTH_GOOGLE_ID is required in production` (measured).
  A local production server needs a non-empty pair — any value, as `.env.test`
  has — and `AUTH_URL`; `.env.example` says so beside the pair.
  `scripts/ci/{build,lighthouse}.sh` call
  `load_env_contract_defaults` (`scripts/ci/_lib.sh`), which fills unset
  variables from the committed `.env.test` — **never the three test flags**,
  which a step sets deliberately or not at all
  (`tests/unit/deploy/env-contract-defaults.test.ts` runs the function and
  checks both halves, and pins the wiring below). **`npm run lhci` is
  `bash scripts/ci/lighthouse.sh`** for that reason: a bare `lhci autorun`
  starts `npm run start` from whatever the shell holds and takes "Ready" as
  its cue, so from that `.env.local` it would go on to audit a server that
  answers 500 (the server's half measured; lhci itself was not run against
  it). The price is WHICH DATABASE: the defaults include the database URLs,
  and an exported variable beats every `.env*` file `next start` loads, so a
  local `npm run lhci` audits a server on `.env.test`'s `_test` database, not
  `.env.local`'s — export `POSTGRES_URL` and `POSTGRES_URL_NON_POOLING` to
  point it elsewhere. Arguments after `npm run lhci --` are not forwarded to
  lhci. Playwright (and so perf) already load `.env.test` in
  `playwright.config.ts` and need nothing.
  `tests/boot/env-contract.test.ts` spawns the real server for four cases; see
  the `boot` project under "Quality gates".
- **Two hosts, one repository.** Vercel + Neon serves the site; the `Dockerfile`
  prepares its move to a VPS, on no fixed date, and **every change has to work on
  both** until then. What the move relies on:
  - `next.config.ts` has `output: "standalone"` and traces `content/` into it.
    Vercel ignores the first; `next start` prints a warning about it and works,
    so CI, Playwright and Lighthouse still use `npm run start`.
  - **`GET /api/health` queries the database, so no uptime monitor while Neon
    serves it**: polled, it would keep Neon awake around the clock and burn its
    compute quota. On the VPS the container's health check polls it every 30 s,
    against a Postgres on the same machine.
  - The `migrate` image runs `scripts/check-env.ts` before the migration, in
    `vercel-build.sh`'s order. It is therefore given the site's WHOLE
    environment, not only the database URLs. `bundle-guard.ts` runs in the
    image build, where `VERCEL_ENV=production` is set as it is at run time.
  - **There, `request.nextUrl.origin` is the address Next listens on**
    (`https://0.0.0.0:3000`), not the site's: never build a visitor's URL from it
    in a route handler, answer with a path. `proxy.ts` puts next-intl's rewrites
    back on it (`keepRewriteInternal`), or Next proxies them to the public
    address. CI's servers cannot show either, the image's smoke test can
    (`.debug/021`).
  - `clientIp()` reads `x-real-ip` there, because Caddy strips what a visitor
    sends as `x-vercel-*` and writes `X-Real-IP` itself
    (`tests/security/client-ip.test.ts`).
  - `scripts/ci/docker-image.sh` builds both images and tries them against a
    throwaway Postgres 18 (`docker image` in `ci.yml`). `deploy (VPS)` sends
    THOSE images with `scripts/ci/deploy-vps.sh`: a push to `main`, every other
    job green, and the repository variable `VPS_DEPLOY` at `true`.
    `docs/deploy.md` §6 has the variables and the day of the move.
- **The `/velo/[id]` route** — no `generateStaticParams` and no `loading.tsx`
  under `app/[locale]/velo/[id]/`, and both absences are load-bearing (see
  `.debug/006`). Enumerating `demo` makes every UUID render in Next's on-demand
  _static_ mode, where reading the session is `DYNAMIC_SERVER_USAGE` (a 500); a
  `loading.tsx` streams the response, so the `notFound()` for a foreign bike can
  no longer set a 404. A route-level `loading.tsx` anywhere must also be
  **silent**: it gets no `params`, so it cannot `setRequestLocale`, and one
  `useTranslations` in it turns the whole segment dynamic.
  **§6.8 AC2, as amended** (W4 ruling — the plan's third clause also wanted
  `/[locale]/velo/demo` static, which cannot hold beside §4.7's 404 for a
  foreign bike, and the 404 wins; `.debug/010` §7): the criterion reads
  "`/[locale]` and `/[locale]/guides/[slug]` static; `/velo/[id]` dynamic by
  design (§4.7)". `npm run build` prints `●` for `/fr`, `/en` and every guide
  path, and `ƒ` for `/[locale]/velo/[id]` and its sub-routes. **§6.8 AC9's
  LCP-element clause, as found** (W4): Chrome never takes an inline `<svg>` as an
  LCP candidate, so the bike page's LCP element is the server-rendered `<h1>` —
  painted in the first frame, never the canvas, which is what the clause is for.
- **Nothing the 3D viewer paints after the first paint may be text larger than
  the page's `<h1>`.** LCP is the largest text painted before input, so a late
  line moves LCP to whenever it appeared: `/en/bike/demo`'s LCP was the
  transient "Loading the 3D view…" notice (4 520 ms on CI). That notice is
  `sr-only` — announced, not painted (`BikeViewer`, `.debug/014`): 2 179 ms.
- **The checkup is planned on the server, answered in the browser** (W3-T1).
  `planCheckup(build, scope, guides)` (`lib/checkup/plan.ts`) is a pure function
  of the bike and the corpus, recomputed on every request; the client sends back
  a step KEY and nothing else (§4.4). What is STORED is answers, never questions
  — `StoredCheckup` has no `steps` and no `cursor`, and `reconcile()` marries
  the stored answers to a freshly computed plan on load, so a corpus that grew a
  question costs nobody the fourteen they already answered — a plan that holds
  every answer the run has, as it was given, never a narrower one (the resume
  rule below). The payload's
  vocabulary is pinned to the GENERATED enums (`lib/content/generated/slugs`
  and `reason-keys`), which is why `scripts/ci/test-unit.sh` generates them like
  `test-integration.sh` does. `lib/checkup/**` is zod/mini-only (ESLint) and
  carries a 100 % statements/branches gate.
- **A checkup limited to some parts is about the parts inside its scope, and
  nothing else** (the maintainer's ruling of 2026-10-22, `.debug/017` §5.11).
  "Inside" has ONE definition, `partsInScope` (`lib/checkup/scope.ts`): the
  picked parts, the host each is reached through, and the parts a picked host
  carries — pick the rear caliper and its pads are inside, pick a tyre and its
  tube is; picking the chainring does NOT put the bottom bracket inside,
  although both hang off the crankset. `planCheckup` applies it, and is the
  only thing that does: a step is asked when it names a part inside AND, if it
  has findings at all, one finding about a part inside (`hose-leak` names the
  calipers and sends its only finding to the brake LINES, so a caliper-only
  checkup does not ask it); the step is then NARROWED — `partIds` the hosts of
  the parts inside it names, `ko` the findings about parts inside, and
  `coveredParts` set when anything was left out, which the wizard turns into
  "Contrôle partiel — votre réponse ne comptera que pour : …" under the prompt
  and "Ne compte que pour : …" on the summary (`step.covered`,
  `summary.covered`; FR and EN). A part none of whose questions has a finding
  inside its scope asks nothing: the left shifter alone plans no question and
  gets "Rien à contrôler ici" (`.debug/017` §5.12, RA-5; a question for the
  maintainer in `docs/backlog.md`) — and an unfinished run on such parts is
  carried on as the full checkup (the resume rule below, §5.14). Every
  reader takes a step's parts and findings from the plan, so the rule
  reaches all of them at once: the part a
  `CheckupItem` names (`answeredItems`, `partIds[0]`), the statuses
  (`statusByPart` → `writePartStates`), the lines closed (`recheckedLines` →
  `closeRecheckedItems` and the guest merge) and derived (`deriveBuildList`),
  and the import (`lib/guest/import.ts`, which marries a `PARTIAL` checkup to
  the scoped plan). A FULL checkup has no such set and is unchanged, field for
  field (`tests/unit/checkup/plan-corpus.test.ts` writes the old rule out and
  compares). Before, the scope chose the QUESTIONS and nothing after: a
  rear-caliper checkup stored its items against the front caliper, wrote
  "Bon état" on it and on the front lever, and a front-tyre KO listed both
  tyres. Rows written before the fix are not rewritten (§5.11 says what they
  look like).
- **An unfinished run is never trimmed, and no stored answer is deleted or
  stripped of its symptom for a page's sake. A page holds a run only where it
  asks each answer about the parts it was given for; anywhere else the run
  goes back to those parts or carries on as the full checkup — when that
  checkup takes it over, when nothing can tell its parts, or when they ask
  nothing on the bike today. Only on the full checkup can an answer count for
  more parts than it was given for (one side's, for both); a saved bike's
  rows then move to their whole question's first part, verdict, note and
  symptoms kept, and the visitor is told: the notice names the answers
  concerned, and the wizard puts the first back in front of them where it
  may (below)** (`.debug/017` §5.10, §5.12, §5.13, §5.14; the maintainer's
  rulings of 2026-10-22; until §5.14 this sentence said answers were never
  moved and rows never rewritten, which the last paragraph of this very
  bullet contradicted). Since the scope rule above, ONE question key is
  about different parts under different scopes — the pads' question asked
  for the rear caliper is about the rear pads — so a page HOLDS a run only if
  it asks every answer about what it was given for: `holds`
  (`lib/checkup/scope.ts`) — the page asks the question, still offers the
  symptom a KO was given with (`scopeFacts().withheld`), and, for a saved
  bike's row, would record it against the SAME part (`CheckupItem.partId`,
  its question's first part there). "The part is inside the page" is not
  that: a rear caliper's row is not held by both calipers, whose row would
  name the front one — until §5.13 it was, and a rear-only OK closed the
  front pads' line. An OK or a skip to a question the scope only TOUCHES
  (`scopeFacts().touched`: the planner of before 2026-10-22 asked it there,
  `hose-leak` for a caliper; today's does not) does not by itself take the
  run off its parts, and is KEPT, never acted on by the partial checkup — in
  a guest's storage (the wizard's `keepTouched`), as a saved bike's row, as
  an imported row (§5.13, V1-3: a guest's copy used to lose it at the next
  save). A run whose only answers are such has none narrowed on its parts,
  and where it resumes then differs by path, by the two rules below: a
  GUEST's is held by its own parts' page alone and carried on as the full
  checkup from any other; a SAVED bike's is held by any page that holds it
  and asks every answer as its parts did, which a touched answer is on every
  page that touches its question — an imported rear-caliper run whose one
  answer is the leak question's OK is held by the front caliper's page, and
  by the rear caliper's with the chain — and carried on as the full checkup
  from the others, the banner and `?parts=chain` among them (§5.14,
  V3-TOUCHED-ONLY and V4). Finished as the full checkup, those answers are
  a full checkup's: on a saved bike the leak question's OK closed both brake
  lines' open lines. A KO there widens, its finding acted on by the full
  checkup. Where an
  unfinished run resumes:
  - **a GUEST's run** knows its parts — its scope is stored whole — and
    resumes on them and nowhere else (`guestResumeTarget`): opened anywhere
    else it goes back to them (`?parts=…&resume=own`, "Un contrôle limité
    à : … est déjà en cours…", `resumed.ownParts`), and on from there to the
    full checkup (`?parts=<its own>&resume=full`) only when the full checkup
    takes it over (`carriedOnWhole`: no answer asked there of some of its
    question's parts, or its own parts no longer hold it). `?resume=` is
    never taken at its word — a run on OTHER parts than the address's goes
    back to its own, and the full page plans the parts of its own address
    (`widenedFrom`) to check the run again: a stale history entry once held
    a front-caliper run on the rear caliper (V1-1) and carried a rear-only OK
    on as the full checkup (V1-2). Its own parts may ask NOTHING on the bike
    today — the left shifter's run of before 2026-10-22, a 2x bike's front
    derailleur once the guest bike is rebuilt as a 1x in the tree: the page
    plans `?parts=<them>&resume=own` as `?resume=full` on them, the full
    checkup for the run, which takes it over (their empty plan narrows no
    answer) — never the empty page, whose one link is the full checkup, which
    sent the run back to it, for ever (§5.14, V2-1);
  - **a SAVED bike's run** does not: its `PARTIAL` row stores no parts, and
    `loadStoredCheckup` reads it as a scope naming NO part — a marker, never
    posted and never planned. The page decides on the server
    (`savedResumeTarget`) from two things that can say them. `?run=` — the
    run's `startedAt` in milliseconds, which the wizard writes beside
    `?parts=` on the page that shows the run (it writes a saved bike's
    address as what is on screen: `parts`, `run`, never `resume`) — keeps a
    run on its own page through a reload, Back or Forward, when that page
    gives every row back its part. And the rows, when they tell
    (`recordedScope`): each names the FIRST part its question reported on,
    so it says its part was picked and every host its question names before
    it was not; the parts are told when every later host of every answered
    row is named or excluded by some row. A row on the rear caliper — the
    last of the pads' question's two — is the rear pads' alone; one on the
    front caliper is the front pads' or both pads', and one written before
    2026-10-22 named the first host whatever was picked.
    `tests/unit/checkup/recorded-scope.test.ts` replays every one- and
    two-part pick of the seven presets and holds the reading to never a
    wrong scope. Told, the run resumes on the page when the page asks every
    answer as those parts did, otherwise on those parts — planned by the
    page itself (`resumedOwn`, the own-parts sentence, the address
    rewritten) — or on the full checkup when that checkup takes it over;
    not told, on the full checkup.
    A full run with answers is never narrowed. A partial run carried on as the
    full checkup loses nothing and is said: "Ce contrôle avait commencé sur
    quelques pièces…" (`resumed.partialAsFull`), which NAMES the answered
    questions that name several parts — their answers now count for each of
    them (`resumed.partialAsFullNamed`) — and a saved bike's wizard opens no
    later than the first of them, so the visitor sees it again before going on
    (§5.13, RA-3), as does a guest's whenever the page of its own parts would
    not hold it or does not ask one of its answers (`showsNamedFirst` →
    `outgrowsParts`, §5.14): those parts ask nothing on the bike, or no
    longer ask one of its answers since the guest bike was replaced — a 2x's
    front derailleur and front caliper on a 1x, whose front-only pads'
    answer then counts for both calipers (V3-2) — or the run, of before
    2026-10-22, went beyond them or holds a touched answer or a withheld
    symptom (given whole, but a stored run cannot say so); or its parts are
    unknown to the catalogue.
    A guest's taken over otherwise opens where it was: its parts' page holds
    it, asks every answer and narrows none, and the full checkup asks each
    exactly as that page does; "Un contrôle complet est déjà en cours…"
    (`resumed.fullInProgress`) for a full run. Every leave is a full navigation
    (`components/checkup/replace-document.ts`: a soft `router.replace` never
    committed in Chromium), a question the corpus dropped decides nothing, and
    a run is sent back only by parts the page reads back the same way
    (`knownParts`) and never to parts that ask nothing (a saved bike's
    `savedResumeTarget` sends a run to its parts only when an answer is
    narrowed there; a guest's is planned as above), so nothing loops:
    `tests/integration/checkup-resume.test.ts` walks every stored scope that
    asks nothing on a preset, from six addresses, and fails on an address
    seen twice. The empty page is still where `?parts=` on such parts lands
    without `?resume=` — the bike page's "Reprendre le contrôle" included —
    and its one link, the full checkup, then resumes the run. The actions
    refuse a `parts` scope naming no part (`VALIDATION`, before any query —
    an old tab's payload); accept the
    payload with every stored answer of the run it does not carry, against the
    plan those answers bear out (`effectiveScope`, by `holds`), and write
    `Checkup.scope` from it on every save and finish; write the rows of the
    questions the payload answers and NO other — a stored row it does not
    carry stays exactly as it is, part and symptom included; on the full
    checkup that is every answer restored on the page, so a run carried on
    there has its rows on their whole question's first part, as a full
    checkup's always are — and delete a `CheckupItem` only when the bike's FULL
    plan no longer asks its question — never on a plan that came back empty.
    **What it still does not do, for want of a column** (`docs/backlog.md`,
    `.debug/017` §5.13): tell, on a visit that is not the run's own address —
    the parts panel, the resume banner, another device — a front-side run
    from a both-sides one, or a row written before 2026-10-22 from either: such
    a run carries on as the full checkup, its answers counting for every part
    their question names, said, and shown first. `?run=` is the browser's word
    and is taken only where the page gives every row back its part: a
    hand-edited one could hold a both-sides run on its front side.
    `tests/integration/checkup-resume.test.ts` drives the real page, wizard and
    actions on PostgreSQL through each sequence that lost or moved answers;
    `tests/e2e/checkup-resume.spec.ts` does it in a browser.
- **A checkup run is its `startedAt`.** The server's `existingCheckup` treats the
  same `startedAt` as the same run, so a re-finish updates its own lines —
  and, since W5, a re-finish is the ONLY thing allowed to delete one: a run
  that is already the open list's `checkupId` may drop the rows it wrote and
  no longer derives (the visitor withdrew the verdict), while every other
  finish only adds, reopens or closes. The
  wizard stamps every NEW run with `createCheckupState`'s now — including after
  a finished checkup reached through `?step=`, which only positions the new run
  — and resumes only an unfinished stored run (`tests/e2e/checkup-second-run.spec.ts`).
  Before W4 a second checkup reused the finished one's `startedAt` and was
  written INTO it (`.debug/013` §6).
- **Quotas (§4.2 c), literally**: 20 bikes/user, 50 checkups/bike, 10
  lists/bike, 50 lines/list, each `TOO_MANY`, each checked BEFORE the first
  write. `finishCheckupAction` names the limit in `fieldErrors.form`
  (`checkup.finish.tooMany{Checkups,Lists,Lines}`); the wizard shows it as
  `role="alert"` and stays on the summary. Since W5 the two list limits are
  counted over the bike's OPEN list, not over the checkup: `listsPerBike` only
  on the path that would CREATE one, which a bike with an open list never
  takes — so ten lists is reachable only by a bike whose lists something
  closed, and nothing writes `BuildList` `DONE`/`ARCHIVED` yet
  (`docs/backlog.md`) — and `itemsPerList` over the union of the lines that
  list already holds and the pairs this checkup derives (less the ones a
  re-finish prunes), so the 50 cannot be walked past one checkup at a time.
- **One OPEN build list per bike** (W5 ruling). `finishCheckupAction` does not
  open a list of its own: it merges into the bike's newest `OPEN` `BuildList`
  — by the very rule `/liste` renders with (`loadBuildList`) — and creates one
  only when the bike has none. `BuildList.checkupId` is no longer unique; it
  records the LAST checkup that wrote there. A derived pair updates its row
  (`reasonKey`, `guideSlug`, `checkupItemId`, `sortOrder`) and REOPENS it,
  never touching the `refinement` / `chosenProduct` the visitor typed; a pair
  `recheckedLines` names is closed `recheck-ok` on that same list — the
  old "every list but the current one" exclusion is gone, and is not needed
  because `recheckedLines` already excludes what this state's KOs derive; a
  hand tick survives only a re-finish of its own run. Everything else
  survives, across as many checkups as the bike has. This is the guest's
  `mergeGuestBuildList` semantics, and
  `tests/unit/checkup/line-identity.test.ts` now asserts the two paths produce
  the SAME list, line for line, over all seven presets.
- **A build-list line is an `(action, partId)` pair, never a part.**
  `recheckedLines(state)` (`lib/checkup/build-list.ts`) is the ONE rule for what
  a checkup closes: the pairs an OK step's `ko[]` names, minus every pair a KO of
  the same state derives — and a step's `ko[]` is its PLANNED one, so a checkup
  limited to some parts closes only lines about parts inside its scope (the
  scope rule above): the rear pads' OK no longer closes the front pads' line.
  The guest merge and `closeRecheckedItems` both apply
  it and write `doneReason: 'recheck-ok'`; a hand tick is `manual`
  (`setBuildListItemDoneAction`). `tests/unit/checkup/line-identity.test.ts`
  holds both paths to it over all seven presets' real plans — full ones, and
  since 2026-10-22 one limited to each side of every pair a question names,
  where it also asserts that no line about a part outside the scope moved.
- **`CheckupItem.reasonKeys` and `BuildListItem.doneReason`** arrive in
  migration `20260921090547_checkup_symptoms_done_reason`, written with
  `prisma migrate diff --from-schema <previous schema> --to-schema prisma/schema.prisma --script`
  (no database needed). Symptoms survive a reload of a saved bike's checkup
  (`writeItems` → `loadStoredCheckup`); `toItem` (`app/[locale]/velo/[id]/liste/load.ts`) reads
  `doneReason` back.
  **`BuildList.checkupId` stopped being unique** in
  `20260930094543_one_open_build_list_per_bike` (W5), written the same way from
  the schema as `origin/main` had it: `DROP INDEX "BuildList_checkupId_key"` +
  `CREATE INDEX "BuildList_checkupId_idx"`, and `Checkup.buildList BuildList?`
  became `buildLists BuildList[]`. No data migration — a bike that already
  holds one list per checkup keeps them, and its newest OPEN one is the one
  every later checkup writes into. `tests/integration/schema.test.ts` holds
  both indexes and the `SetNull` that still fires for two lists at once.
- **The `/velo/[id]` sub-routes read through owner-scoped `load.ts` files**
  beside their `actions.ts` (`app/[locale]/velo/[id]/controle/load.ts`,
  `app/[locale]/velo/[id]/liste/load.ts`), for the reason
  below. The §7.3 budget (≤ 3 queries) covers `/velo/[id]`, `/liste` and
  `/controle` in `tests/unit/bike/load-bike.test.ts`, and
  `tests/integration/query-budget.test.ts` counts the same loads on Postgres
  through `countingClient`.
- **`/acheter?item=` pre-fills from the build-list line.** A guest's line is
  read through `readGuestBuildList`, loaded with a dynamic `import()` only when a
  guest `?item=` is present (a static import put `zod/mini` and the checkup
  storage in `/acheter`'s first load, +24 KB over its pin); a saved bike's line
  through `loadBuildListItemAction` (owner- and bike-scoped), handed down by the
  static page as a prop — an action passed as a prop is a reference, so the route
  stays `●`. The panel is `aria-busy` until the read answers.
- **Server-side data reaches the list's client form only as props.** `/liste`
  passes the brand tiers of THIS bike's parts (`content/brands.yaml`, read per
  request — safe because Turbopack traces `content/` into the route's
  `page.js.nft.json`) and the "Comment mesurer" drawings rendered by
  `components/build-list/measure-drawings.tsx`, a SERVER module (it imports the
  illustration barrel) that no `"use client"` file may import.
- **`chosenProduct`'s link rule lives once**, in `lib/shop/chosen-product.ts`:
  https, no credentials, on the named retailer's hosts — or `vendor: 'other'`;
  any other vendor is refused. The guest import applies it on write; the
  `/liste` loader and the guest list's parser apply it on read, and so does
  the import's collector (`chosenProductOf`), before it sends a stored
  product at all.
- **A line's `refinement` has one cap, one key, one count and one reader, and
  nothing a visitor typed costs the list** (`lib/shop/refinement.ts`, `.debug/017`
  §5.9). One answer is at most `MAX_REFINEMENT_VALUE_LENGTH` (64) UTF-16 code
  units, wherever an answer is bounded: the list form's text inputs
  (`maxLength`), the guest list's parser, the saved bike's action — its
  schema, and the reader behind its `/acheter` prefill — and loader, the
  guest's prefill, the wizard's merge, the import's collector and contract.
  Until 2026-10-13 that was SIX literals and one absence — five said 64
  (the parser, the action's schema, the action's own reader, the loader, the
  guest's prefill), the import's contract said 120, the INPUT said nothing —
  and the parser held the bound inside its item schema: a product title
  pasted into "Référence des plaquettes" hid a guest's whole list, on
  production, and over 120 characters made the bike impossible to import.
  **A KEY has one definition, `isRefinementKey`**: the catalogue's id shape
  (1 to 64 of `[a-z0-9-]`) and none of `__proto__`, `constructor`,
  `prototype`. The action's schema asks it, and so does the import's
  contract (which also stops at 40 characters). The contract used to hold a
  key to the shape alone, which the two lowercase names pass: a line
  imported with `constructor` among its keys could never be edited again,
  because the list's form sends back the WHOLE refinement it was handed and
  the action refuses that name (measured in review, on PostgreSQL).
  **A line holds at most `MAX_REFINEMENT_ENTRIES` (24) answers**: the
  action refuses more (`TOO_MANY`), the import's contract refuses more
  (`GUEST_CAPS.refinementEntries` IS that constant), and the reader hands
  over no more. Until 2026-10-22 the 24 was written twice (the action, the
  contract) and only the action's own reader applied it — the one whose
  answer is never sent back — so a row holding 25 answers, which the import
  could write while production's contract had no cap on entries (until
  PR #27), was a line every edit of which the action refused, and at 30
  clearing one was refused too (measured on PostgreSQL in review, V1-1).
  **Every reader of a stored refinement IS `refinementOf`** — the loader,
  the action's `storedRefinement` (which has no rule of its own any more),
  the guest list's parser, the guest's prefill, the merge, the collector. It
  keeps the entries that are a short string under such a key and DROPS the
  others one by one; it never fails and never shortens; past 24 it keeps
  the first 24 BY KEY (code-unit order), never the store's first 24 — a
  `jsonb` column hands keys back shortest first, `localStorage` in the
  order they were written — and a row at or under the count is read in its
  stored order. No form writes a 25th answer (no part has that many
  questions: `tests/unit/checkup/list-refinement.test.ts`); which of a
  hand-written row's answers survive cannot be chosen by meaning in a
  module that knows no part. The reader applies the WRITER's rules on
  purpose: what a reader hands the page comes back with the next edit, so
  an entry the action would refuse must not be read — nor a count of them.
  For a saved bike that changed two things in what its pages are handed: an
  entry under a key the action refuses — `constructor`, in a row the import
  wrote — is no longer read by the loader, and neither is a 25th answer.
  (The action's own reader was, until then, the one copy of the rule no test
  held: its bound set to 5 000 characters left every tier green.) A new
  place that reads or bounds a refinement imports that module: another copy
  of the number, or of the key's pattern, is how this happened.
  **What a bad value of a stored guest line costs is a table** (the header
  of `components/build-list/BuildList.tsx`): a `refinement` entry costs
  that entry, a `chosenProduct` the product, an unknown part the line; the
  fields only the application gives a FORM to (`id`, `action`,
  `sortOrder`, …) and the envelope still cost the list. `done` and
  `doneReason` are among them although a control writes them — the list
  page's own tick — because the visitor decides when and never what: a
  checkbox yields a boolean, and the page writes `manual` beside it or
  nothing (the merge's word is `recheck-ok`). "Only the application gives
  it a form" is a claim about writers, so `BuildList.long-answer.test.tsx`
  runs every one of them and reads the result back whole: the seven
  presets' full plans derived, those lines closed by a later checkup, and
  the tick made, unmade and cleared through the real page. A new field
  whose VALUE a visitor shapes — text, digits — is read after the schema,
  like `refinement`, never bounded inside it; a new word in a closed
  vocabulary (a third reason, a sixth action) is read leniently one release
  before anything writes it, or a tab still on the old parser shows no list.
  **The form is the first wall, not the only one**: a text input's
  `maxLength`, a cut behind it (`clipRefinementText`, never through a
  surrogate pair), and `set` handing up nothing over the cap — which is what
  holds a NUMBER field, where `maxlength` does not apply and the 65th digit
  hid the list just the same (measured in Chromium 153 on the unfixed
  build).
  **A read never writes.** A dropped entry stays in `localStorage` until
  the list is next written — an edit on the page, the next checkup's merge,
  or the import clearing the key — because a page that is only looked at
  must not delete bytes. Nothing shows them and nothing sends them.
  **A test of the list's form types into its text fields**, through the
  real `BuildList` over a storage the wizard's writers filled
  (`tests/_helpers/guest-work.ts`: `writeGuestList`, and `listPageEdit` for
  "an edit as the list page writes it", which
  `BuildList.long-answer.test.tsx` holds to the real page). user-event
  rewrites a number field's value through `Number()`: 65 digits typed that
  way are 22 characters, so a number field is given its raw value with
  `fireEvent`, and typed for real in `tests/e2e/build-list-long-answer.spec.ts`.
- **`clientIp()` returns a rate-limit bucket, not an address.** IPv4 as is; an
  IPv4-mapped IPv6 address becomes its IPv4; any other IPv6 address its /64.
  Ports and zone ids are stripped. Header precedence is still §4.3's; a
  trusted-proxy switch is post-MVP.
- **`loadClientMessages` narrows its import specifier at run time**: an unknown
  locale becomes the default, an unknown namespace throws.
- **Every server action needs a row in `tests/security/csrf-and-actions.test.ts`.**
  The test reads the exports of every `"use server"` module under `app/`,
  whatever the file is called: a `withUser` export needs a row in
  `EVERY_WITH_USER_ACTION`, every other export (sign-in, sign-up, sign-out,
  Google) one in `ANONYMOUS_ACTIONS`, and an export it cannot name or an inline
  `"use server"` fails the run.
- **A `use server` file cannot hold a function that takes a `userId`.** Every
  export becomes a callable server reference, so
  `app/[locale]/velo/[id]/controle/load.ts` sits NEXT TO `actions.ts` rather
  than inside it: the page needs to read a checkup during a document GET, which
  `withUser` refuses (no `Origin` header, `lib/security/origin.ts`).
- **`"use server"` files export only async functions.** A zod schema next to an
  action fails the module at request time (`found object`), with `tsc` and
  `next build` both green. Keep input schemas module-private.
- **What is typed in a fit card is the visitor's until that card is saved.**
  The fit page draws one `MeasurementForm` per card, all over ONE bike, so the
  record under a form changes without it: another card is saved, another tab
  saves, the guest bike is read out of storage after hydration. The form
  compares each input's TEXT with what the record showed (`follow()`): a field
  still showing it follows the record; a field showing anything else — emptied
  by hand included — is left exactly as typed, and only its own card's save
  changes it, to what was stored, in the fields left alone since the save was
  sent. The one change that re-seeds a whole card is ANOTHER bike taking the
  record's place (`Card.owner`: a guest bike's own id, never the `local` of
  its route). Leaving `LOCAL_BIKE_PENDING`, the first read, is not one, and
  neither is the guest bike's removal: nothing has taken its place. Do not go
  back to "the record changed, re-seed the card" (`stored !== known`). A
  guest's save writes `va:bike:local` in the same tab, which fires no `storage`
  event, so the next card noticed at its own next render — the visitor's next
  keystroke there — and "72" typed after another card's save read "2"; a saved
  bike's `updateBikeFitAction` revalidates, its answer hands EVERY card a fresh
  `fit`, and "38" typed in another card was gone at the save itself (both in
  Chromium, `.debug/018`). Two pieces of `Card` look redundant and are not.
  `shown`, what an untouched field shows, is kept apart from `known`, the
  record as read and compared by identity, because a card's own save is ahead
  of the record: with one value for both, a saved bike's card went back to the
  `fit` it was mounted with whenever nothing rendered the page again (jsdom).
  And `sent`, what the inputs held when a save was sent, is moved with the
  record like the inputs are: a field the save sent untouched and the record
  moved meanwhile is not "typed since", and without that it kept the record's
  value under "Enregistré" instead of what was stored (found in review, in
  jsdom; no path to it was found in the app). A test of this types with
  `pressSequentially`, never `fill` — one event carrying the whole value cannot
  show which key was eaten — and a saved bike's case waits to SEE the page
  rendered again (a value written to the row from outside) before it asserts:
  "Enregistré" is the action's answer, not that render. Text typed BEFORE React
  holds the field is still lost, on this page as on every prerendered one
  (`docs/backlog.md`).
- **State updaters never read an event.** `event.currentTarget` is `null` by the
  time a `setState(prev => …)` updater runs; read the value in the handler.
- **The part edit form is ONE part's** (`components/bike/PartEditForm.tsx`,
  `.debug/017` §5.8). The panel does not unmount when the selection changes: a
  part picked on the bike — a mesh, the silhouette, `?part=` on a history move
  — changes `partId` under an open "Infos" tab. Until 2026-10-09 the form had
  no identity, and its uncontrolled fields kept the previous part's value
  (React sets `element.value` at mount, so the field stops following
  `defaultValue`) and wrote it to the new part on the next blur: a stock
  dropper post's travel went from 170 to 140 with nothing typed. Three rules,
  each held by tests that go THROUGH the panel
  (`components/bike/{PartsPanel,BikeWorkspace}.test.tsx`,
  `tests/integration/part-form.test.ts`, `tests/e2e/part-panel.spec.ts`):
  (1) the form renders its fields under `key={partId}`, inside `PartEditForm`
  and not at the call site, so every write carries the part the field was
  rendered for; (2) a number or text field writes only what was typed since
  its last commit, and only if that is not what is stored — leaving an
  untouched field is never a write (the retry of a REFUSED value on the next
  blur is the one exception, kept from before); (3) text typed and not left is
  committed from a layout-effect cleanup when the field is removed. React runs
  no `onBlur` for a node it removes, and the `blur` Chromium fires during the
  removal arrives inside React's commit, where events are ignored: 45 typed
  and the "Pièces" tab pressed stored 42 in Chromium 153, mouse and touch
  (measured on the unfixed build). The rules overlap on purpose — with the key
  alone removed the nothing-typed sequence still passes in a browser — so a
  green run after dropping one of them proves nothing about the other two.
  **What rule 3 commits is what leaving the field would — a value, or a clear
  for a field the visitor EMPTIED — and never text the browser cannot read as
  a number.** A number input reports `4e` or a lone minus — and, in the
  macOS Chromium this was measured on, `45.` on the way to 45.5 — as an EMPTY
  `value`, with `validity.badInput` the only sign that the field holds
  anything (CI's Linux Chromium reads `45.` as 45: which strings are
  unreadable is the engine's, so the e2e cases about them ask the browser
  first, `unreadableHere` in `tests/e2e/part-panel.spec.ts`, and fail when
  none is left); the first version of rule 3 sent that as a clear,
  so the stored width was deleted, the write answered ok and nothing was said,
  on exits where the value had survived before the rule existed (measured in
  Chromium 153, guest and saved; found by review the day the fix was written).
  The field records `badInput` beside the text on EVERY native `input` event
  (`onInput` as well as `onChange`: React fires `onChange` only when the value
  it tracks has moved, and "emptied" and "emptied, then a minus typed" are the
  same empty value — with `onChange` alone the second was still on record as
  a field the visitor had cleared, and its removal deleted the stored value;
  seen on the first repair's own build). A field removed holding
  unreadable text sends NOTHING and raises the notice. LEAVING such a field
  still clears the attribute, as on `main`: that exit awaits a ruling
  (`docs/backlog.md`) — do not read a rule out of it. **"What is stored", in
  rule 2, is only what the form was last told**, so the form keeps a record
  of its own writes (`lib/bike/own-writes.ts`): each is on it from before it
  leaves, and stays there past its answer with what it LEFT in the field.
  What the form is handed for a field is IN DOUBT — an edit of it is sent
  whatever it compares to — while a write of it is in flight, and for as long
  as the page does not say what this document's last write of it left. With
  45 on its way, 42 typed back into a field still showing 42 used to be
  "unchanged", and the bike ended at 45. Four things about that record were
  each wrong once; two of them — the object it was keyed by, and its being
  emptied by an answer — lost that 42 again on a route left and come straight
  back to (`.debug/017` §5.8, "Second review" and "Third review"). **It is
  keyed by the BIKE — `repo.bikeKey()` — never by the repo
  object**: `BikeWorkspace` builds its repo when it mounts, so the page come
  back to is a second object over the same bike while the first one's write
  is still on its way (8 runs of 8 in Chromium, keyed by the object). **Nor
  by the route's `[id]` segment**, which it was keyed by next: `/velo/local`
  names a SLOT, and the guest bike in it is replaced by a new one, with an id
  of its own, when the visitor takes the demo's local copy or generates a
  bike again from the tree — in the same document. Keyed by the word `local`,
  the new bike inherited what had been written to the one before it: its
  width typed away and back was sent, "Enregistré" under a field nothing had
  changed (after the demo's copy: 8 runs of 8 in Chromium on the build of
  `19ab8b8`, both projects; after the tree — its summary, its dialog and its
  `router.push`, first driven in a browser by the fourth review — 4 runs of
  4 on a build with the key put back to `local`; harmless — the value sent is
  the one the bike holds — and untrue of every sentence here that said "per
  bike"). A guest bike's key is `local:` and the id of the bike its repo was
  BUILT FOR, for as long as that bike is the one in storage — looked up each
  time it is asked (`peekLocalBikeId`, which removes nothing, unlike the
  read: it is asked when a field is left). It is `null` once the slot holds
  no bike that can be read, or ANOTHER guest bike, and a field of no bike is
  on no record — the write is sent, the repo refuses it in the same turn, and
  nothing is kept of it: a guest bike's record is only ever written by a form
  of that very bike. **It is not
  emptied by a write's ANSWER**:
  the answer's build is handed to the workspace that sent the write
  (`onSaved`), which after a route change is gone, and the one mounted again
  goes on showing the page the router kept until Next has fetched it again —
  one more request, on the connection that made the write slow (8 runs of 8
  with that fetch held; 1 of 12 without). **Nor the first time a page agrees
  with it**: a page rendered before a write can be delivered after one
  rendered after it (reasoned, and made to happen in jsdom; not seen in a
  browser). What a write left is compared as pages say it: a clear leaves
  nothing, which the answered build says by having no such attribute and a
  page rendered later by showing the catalogue's default; and of several
  writes of one field it is what the last one SENT left, since an earlier
  answer can come back later. Kept by name and for good, the record needs
  what an object dropped at the answer gave for free, each with a test:
  another bike's write is not this bike's — two saved bikes, and two guest
  bikes one after the other under `/velo/local`; a write that failed or was
  refused leaves nothing on it; one that answered casts no doubt on a page
  that says what it left. **Its price is a write too many — doubt is resolved
  towards sending**: when a field this document has written was changed
  since by something else (another tab, another device), the first value
  typed back to what the page shows is sent although it changes nothing —
  pinned by a case for a saved bike and one for a guest bike, so that it
  stays a decision. Focusing a field and leaving it is still never a write.
  **Every case of a test file that renders the form starts from an empty
  record** (`forgetWrites()` in `beforeEach`): the record is one document's,
  the module is shared by the file's cases, and two cases share a saved
  bike's fixed UUID and nothing else (a guest bike has a new id in every
  case: without the reset, the 2 cases of `PartsPanel.test.tsx` that then
  fail are both a saved bike's). **A case about TWO bikes of one document
  calls no `forgetWrites()` between them** — that reset is what a browser
  does not have, and it is what kept the guest bikes' shared name from ever
  showing in the suite. What the
  record does NOT do is order two writes: after a navigation Next's client
  has both in transit together (measured), the server applies them in the
  order they arrive, and delivered the other way round the bike ends at the
  first one typed — with the page saying so in the end (`docs/backlog.md`).
  And it knows what THIS document sent, nothing else: not a write from
  another tab, and nothing after a reload. A write that answers
  after its form is gone hands its build up (`onSaved`) and reports a refusal
  as a notice naming the part and the field (`bike.panel.unsaved`), never
  under another part's field; an untouched field follows the stored value
  when it changes under it, and text being typed — or a value being saved —
  is never replaced. NOT covered: the
  page unloaded with the caret in the field (a reload, a closed tab) — nothing
  is unmounted, and a saved bike's write would be a request the browser may
  drop. **Rule 3's write goes to the bike the form was MOUNTED FOR, or
  nowhere.** The guest bike can be replaced under a form that is on screen —
  another page of the same browser takes the demo's copy or confirms the
  tree's replacement — and this page is then told by the `storage` event:
  its workspace is mounted again for the new bike (it is keyed on the guest
  bike's id), and the field holding text typed for the FIRST bike is removed,
  which commits it. The guest repo used to write whichever bike it found in
  the slot, so 45 typed for bike A's front tyre was stored for bike B's, B's
  own 42 gone, nothing said — on `main` that text was only dropped (found by
  the fourth review; measured in jsdom and, with two pages of one context
  driven at once, in Chromium 153: 8 runs of 8 on the build of `258de61`,
  both projects, both languages, the new bike stored each of the two ways).
  The repo is built for one bike now (`lib/bike/repo.ts`; three bullets
  down, under "Bike writes"), the write is
  refused, and it ends in the "not saved" notice naming the part and the
  field — as it always did for an EMPTIED slot, which is what the guest
  import leaves. A person's tab switch is not that case: it takes the focus
  out of the field, which commits the text to the bike that is still there
  (measured by that review's verifier in the full Chromium build; WebKit and
  Firefox not run). **Any form
  that edits "the selected X" inside a container that
  outlives the selection follows the same three rules, and is tested through
  that container** — `PartInfo.test.tsx` rendered the form with a part set by
  hand and could not see any of this — **and its number fields are tried with
  text a number input cannot read**: jsdom has no `badInput`, so a jsdom test
  gives the node one (as Chromium reports it) and the browser test types the
  real thing. **A case that needs a write IN FLIGHT holds the write and
  answers it itself** (`savedWorld(…, { held: true })`, `world.answer()` in
  `PartsPanel.test.tsx`), never a timer against the clicks that have to fit
  before it: the 60 ms version failed once under the whole suite's load. And
  every held write is released in `afterEach` — React entangles async
  transitions, so one that never settles (a case that failed half-way) makes
  the cases after it wait for ever on theirs.
- **A notice that must be said when the network may be down is raised through
  `loadToast()`** (`components/ui-ext/Notices.tsx`), never through an
  `import("sonner")` at the call site. The bundler gives each dynamic import
  its own chunk, and the one a page's component asks for is not the one the
  layout's host loaded: the part form's "not saved" notice was raised that way
  and, offline — the first reason a write does not answer — the import failed,
  the visitor was told nothing and the rejection went unhandled (measured,
  Chromium 153; `.debug/017` §5.8). The host now keeps `toast` when its own
  chunk arrives, and `loadToast()` answers from memory from a moment after
  hydration. **Keeping what the import resolved to is the fix, not where the
  import is written**: with that one assignment removed the offline e2e cases
  fail again while every jsdom test passes (a mocked module is always
  importable). `loadToast()` REJECTS when sonner cannot be had at all, and the
  caller says it some other way: the part form through `UnsavedNotices`, a
  plain-text `role="alert"` the workspace owns, fixed to the bottom of the
  viewport above the sheet (in the flow of the workspace it is painted UNDER a
  fully open sheet on a phone: measured). That notice is `toast.error` with
  `richColors: false`: sonner's rich error colours are #e60000 on #fff0f0,
  4.34:1 at 13 px, a serious axe violation that `a11y.spec.ts` cannot see
  because the page it opens raises no notice — `part-panel.spec.ts` runs axe
  on the notice's own region. The two other notices (`BikeWorkspace`,
  `GuestImport`) are raised while the network is demonstrably up and still
  import at the call site.
- **`updateBikePartAction` takes the bike row's lock BEFORE it reads the row.**
  The edit is read-modify-write on one JSON column, and two calls for one bike
  DO overlap: Next's client sends server actions one at a time only while the
  page stays put — a navigation takes the pending action's turn and the next
  action is sent at once
  (`next/dist/client/components/app-router-instance.js`, read), which is
  exactly when the part form's write on removal is dispatched. Unlocked, each
  call wrote its own edit over the other's and both answered ok: a select
  changed, a width typed, then history back lost one of the two in five runs
  of six (`.debug/017` §5.8). So the whole edit is ONE interactive
  `$transaction` whose first statement is an `UPDATE` of the bike row with the
  ownership predicate — that is the lock; a second call waits on it and, under
  READ COMMITTED (pinned in the call: under REPEATABLE READ the waiting call
  fails instead), reads what the first wrote. No raw `SELECT … FOR UPDATE`
  (`tests/security/sql-injection.test.ts`; `expectScopedToUser` could not read
  one), no retry loop. A refusal found after the lock is THROWN as far as the
  transaction's edge (a module-private `Refusal`) so that the lock's own write
  — a newer `updatedAt`, which "Mes vélos" sorts by — rolls back with it; the
  action still RETURNS the failure. Inside the callback every query goes
  through `tx`, never `prisma`: the pool has three connections, and a
  transaction that asks the pool for another while its siblings wait on the
  lock deadlocks until Prisma's timeouts (seen under a mutation).
  `tests/integration/bikes.test.ts` holds it on PostgreSQL with twelve edits
  sent together; its calls are started one event-loop turn apart, because of
  several `import()` of a mocked module issued in one tick Vitest 4.1.11 gives
  the mock to the first only. `updateBikeFitAction` and `updateBikeAction`
  still read and write with nothing held (`docs/backlog.md`).
- **Bike writes go through `lib/bike/rules.ts`** — `deriveBike(answers,
previousParts)` is the only way a `Bike` row's `answers`/`spec`/`parts` are
  produced, in the server actions, in the guest repo and in `prisma/seed.ts`
  alike. `lib/bike/repo.ts` is the one interface over the three destinations
  (demo = read-only, local = `localStorage`, db = server actions), so no
  component branches on the ref kind. **A repo says which bike it writes —
  `bikeKey()`: `demo`, a saved bike's UUID, or `local:` and the id of the
  guest bike the repo was built for (`null` once that bike is not the one in
  storage) — because neither a repo OBJECT nor the route's `[id]` segment is
  the bike**: `BikeWorkspace` builds a repo each time it mounts, and
  `/velo/local` is a slot whose bike is replaced by another while the
  document lives. Whatever is remembered about a bike from one mount to the
  next is keyed by that key, never by the object and never by the segment
  (the part form's record of its own writes, above, was keyed by each in
  turn). **A guest repo is built for ONE bike, and no write made for guest
  bike A may land on guest bike B**: `localBikeRepo(bikeId)` /
  `bikeRepoFor("local", { bikeId })` takes the id of the guest bike its
  caller is showing — `BikeWorkspace` its `localBike.id`, `MeasurementForm`
  the id of the snapshot its inputs were seeded from — and BOTH writes,
  `setAttribute` and `setFit`, answer `NOT_FOUND` and write nothing once the
  slot holds another id, exactly as for an empty slot. Until 2026-10-12 it
  read the slot before every write and wrote back under whatever id it
  found; the read-before-write is still there, and is still what keeps two
  tabs editing the SAME bike from overwriting each other. There is no way to
  build a guest repo that follows the slot: `null` for the id (the fit form
  before storage is read, or with nothing stored) is a repo of no bike, which
  refuses every write. The fit form is bound for the same reason and not
  because it was seen failing in a browser: a save pressed between another
  page's replacement and this page hearing of it was bike A's measurement in
  bike B (in jsdom, under a mutation of the repo); once the page HAS been
  told, its inputs are re-seeded from the new bike, the repo is built again
  for it, and a save is the new bike's — pinned, so that it stays a
  decision. What the binding does NOT reach is every other writer of that
  slot: the two controls that store a NEW guest bike (that is what they are
  for), and the guest import's clear, which removes the key and not the bike
  it sent — a bike stored by another page during the import's round trip is
  removed un-imported (measured in jsdom by a probe; `docs/backlog.md`, with
  the fit page's cards and the slot's two other keys, for a ruling).
- **The guest import is a contract, not three storage shapes forwarded — and a
  checkup travels as ANSWERS, never as steps.** `/import` is a server page
  (`auth()` + `buildMetadata`, like its `(protected)` siblings) wrapping one
  client component, which is what reads `localStorage`: it projects
  `va:bike:local`, `va:checkup:local` and `va:buildlist:local` onto the
  `GuestState` payload of `lib/guest/schema.ts` (`zod/mini`; `strictObject` at
  every level; a cap on every array AND every record — a checkup's three, and
  a list line's `refinement` (24 answers, the account's own
  `MAX_REFINEMENT_ENTRIES`, each of at most `MAX_REFINEMENT_VALUE_LENGTH`
  characters: the list page's cap, 64, where the contract said 120 until
  2026-10-13; each under a key the account's action takes too,
  `isRefinementKey`, of at most 40 characters) —
  because a `maxLength` says nothing about a map; ids matched by PATTERN at
  their column's length, never against the generated enums, which stay out of
  the bundle), and `importGuestStateAction` validates only that — `withUser`,
  then 256 KB, then the shape, then 3 an hour, in that order. The 256 KB are
  measured BEFORE `parseGuestState` is called — a test spies on the parser,
  because the answer is `TOO_MANY` either way — and the measure never throws:
  a value with no JSON size (a `BigInt`, which the action decoder can build)
  is over every budget.
  **What PostgreSQL is KNOWN not to store, the contract refuses**, because
  past it a refusal is a transaction that throws — a 500 and a page left on
  its spinner. It is a list of measured cases, not a proof that nothing else
  exists: the sentence here used to be "what PostgreSQL would refuse, the
  contract refuses", and it was one case short the day it was written.
  U+0000 in ANY string is a `VALIDATION` (`text` answers 22021, `jsonb`
  22P05), and so is a LONE SURROGATE — half of a pair, what a cut in the
  middle of an emoji leaves. `jsonb` refuses the insert (P2007,
  `invalid input syntax for type json`: the half arrives as a JSON escape and
  PostgreSQL refuses the escape); a `text` column ends up holding U+FFFD in
  its place, a row that no longer says what the payload said (and that
  `accountHolds` then never finds equal to the copy). **That U+FFFD is the
  driver's, not PostgreSQL's**: UTF-8 has no encoding for half a pair, and
  node-postgres writes the bytes EF BF BD on its socket BEFORE PostgreSQL
  sees anything (measured with the socket recorded, node-postgres 8.23.0);
  handed the surrogate's own bytes, PostgreSQL refuses them in `text` too
  (22021, invalid byte sequence). Both rules hold in
  names, notes, refinement values, a chosen product's fields, and anywhere
  inside the two untyped values, `parts` and `fit`, keys included —
  `validateBuild` takes a part's free-text attribute by length alone. A date
  must be ISO 8601 with an offset AND an instant Postgres has a year for
  (`0001-01-01T00:00:00Z` or later: zod accepts year 0000 and Postgres
  answers 22008 to it) — not "a plausible date": a reset clock writes 1970.
  `tests/integration/guest-import.test.ts` sends each of those past the
  contract to the real database, and through it. A new free-text field goes
  through `text(max)`, never a bare `z.string()`.
  **The collector hands over no lone surrogate**: `collectGuestState` replaces
  each with U+FFFD in every string it projects (`wellFormed`), because a half
  pair is what honest use can leave — the wizard caps a note with
  `slice(0, 2000)`, which counts code units — and the server refuses a payload
  WHOLE. So a note or a product name cut that way is imported, with the
  character the driver was found to send for it anyway, and the
  contract's refusal is for a payload the page did not build. Storage itself
  is never rewritten. U+0000 is NOT replaced: nothing a person does produces
  one, and there is no character to put in its place.
  **The collector sends a list line's `refinement` entry by entry**
  (`collectRefinement`): the list page's own reader first (`refinementOf`,
  `lib/shop/refinement.ts`) — an answer the page would not show is not sent,
  so the import carries the list the visitor sees and no value the page
  would hide lands in the column — then the contract's own two schemas and
  its cap on entries, so that nothing in a line's refinement can sink the
  payload. Until 2026-10-13 it forwarded what was stored, the list's form
  had no limit, and one answer over 120 characters was a `VALIDATION` on
  every retry with every key kept: a guest bike that could not be imported
  (`.debug/017` §5.9). A line's answer must never cost the bike. The dropped
  answer is lost to the account — and was shown nowhere before either.
  **And a line's `chosenProduct` the same way** (`collectChosenProduct`):
  the page's reader (`chosenProductOf`), then the contract's schema; a
  product that fails costs the product, and the line is sent without it.
  The collector's guard on the stored list takes both fields as `unknown`
  for that reason: typed there, one bad value fails the parse of the WHOLE
  stored list, the bike is sent with no list, and the list's key is then
  cleared — which is what a stored product that was not five strings did
  until the review of 2026-10-13, while the list page showed every line
  (measured, on PostgreSQL through the real action too). No control writes
  a guest's `chosenProduct` today.
  **A tab loaded before that date** forwards the stored answer still: from
  65 characters its payload is now refused whole (65 to 120 used to be
  accepted, into a column whose only reader dropped it), nothing is written
  and every key is kept, until a reload brings the collector that drops the
  entry. `GUEST_STATE_VERSION` 2's reasoning, and its caveat: whether such a
  tab can reach the new action was not observed. The REST of a stored line
  — `partId`, `action`, `reasonKey`, `guideSlug`, `done`, `sortOrder`, the
  checkup's own output — is still checked by no contract on the browser's
  side: a `sortOrder` of −1 or a `reasonKey` that is not an id is a payload
  refused whole, and a `done` that is not a boolean is a bike sent with no
  list (measured by a probe, `docs/backlog.md`). What holds that the
  application never writes one is `lib/guest/schema.test.ts`: the seven
  presets' full plans, everything broken, stored by the wizard's writers,
  collected and handed to the contract.
  **`lib/guest/schema.ts` is loaded in the browser** (a dynamic `import()` in
  `GuestImport.tsx`) and `lib/guest/import.ts` is plain Node, and
  `tests/unit/guest/module-graph.test.ts` is the ONLY thing that holds either:
  it walks both files' runtime imports and fails on classic `zod`, a generated
  enum or anything server-side from the first, and on `server-only`, `next/*`,
  the corpus or the database client from the second. ESLint's client-bundle
  block does not list `lib/guest/`, and the bundle budget measures first-load
  JS while this module is a lazy chunk: a build with classic zod in that chunk
  (43 class names, 43 054 B against 26 186 B) ended "Bundle budget respected".
  That copy came from importing `KO_ACTIONS` as a VALUE from
  `lib/domain/schema/procedure.ts`; the array now lives in
  `lib/domain/data/conventions.ts`, like the rest of the vocabulary a client
  module may need, and `procedure.ts` re-exports it. From `schema/**`, a
  browser-loaded module imports types only.
  **The stored checkup has ONE definition**: `StoredCheckupSchema`
  (`lib/checkup/storage.ts`), which is what `toStored` writes — no `steps`, no
  `cursor`. The import reads the key through `peekStoredCheckup`, which removes
  nothing; `readStoredCheckup` is the WIZARD's read and does remove a value it
  cannot parse. Until 2026-10-07 `lib/guest/schema.ts` held a private copy of
  that shape which still required `steps`: no real checkup parsed, the import
  went through without it and then cleared it from the browser — on production,
  with every test green, because every fixture hand-wrote a state with `steps`
  (`.debug/017` §5.6). Hence the rule for tests: **a guest-import fixture is
  made by the code that makes the real thing** — `tests/_helpers/guest-work.ts`
  (the plan over the guides on disk, the reducer's own events, `toStored`,
  `writeStoredCheckup`, `writeGuestBuildList`, then `collectGuestState`); a
  hostile payload is a collected one with exactly one thing broken; and three
  tests of `tests/e2e/guest-import.spec.ts` have no checkup fixture at all —
  the guest answers in the real wizard — and read the imported rows from
  Postgres, which no e2e assertion did before. **A run the guest LEFT and came
  back to is made by `resumeGuestRun`**, the resume of the wizard of BEFORE
  2026-10-22 (`readStoredCheckup`, then `fromStored` against the plan of the
  NEW link, under the stored scope), that plan made by the planner of then
  (`planBeforeTheScopeRule`, its default; `guestRun` takes the same
  `planner`): that is where a stale scope comes from, browsers still hold
  such states — `hose-leak` answered in a caliper's checkup among them — and
  a fixture that sets `scope` and `answers` to agree, or plans with today's
  planner, describes a browser that does not exist. Today's wizard's resume
  is held by `tests/integration/checkup-resume.test.ts`.
  **What the payload carries**, per checkup: the state id (`guestKey`), the
  scope WITH its `partIds`, `answers` / `symptoms` / `notes` keyed by step key,
  `startedAt` and `completedAt` — no step, and no part or guide per answer.
  `GUEST_STATE_VERSION` is **2** and version 1 is refused outright: the
  collector of before the fix sends `checkups: []` (a payload both shapes
  accept) and then clears the key, so a payload from it has to be a
  `VALIDATION` that writes nothing and keeps every key (whether a tab loaded
  before a deploy can still reach the new action was not observed).
  **The server re-plans** (§5.4). `importGuestState` derives the bike, asks
  the planner for THAT build's FULL plan, and marries the payload to it with
  `fromStored` (`reconcile`), the call `acceptedState` makes for a saved bike:
  an answer whose key is not in the plan is dropped, and so is a symptom the
  step does not offer.
  **The scope the payload names is NOT what the answers are accepted
  against.** The wizard resumes an unfinished run against the plan of the URL
  (`restore` → `fromStored(stored, props.steps)`) and keeps the scope the run
  was FIRST opened with, so a run opened on the chain and finished through
  "Contrôle complet" is stored with 34 answers and `scope: parts[chain]`.
  Planning that scope imported 1 answer of 34, reported the checkup
  `imported`, and the browser cleared the rest (found in review, in a browser
  and on PostgreSQL; `.debug/017` §5.6, R1). The full plan asks every question
  any scope of the same bike asks, and is the server's own just as much. The
  named scope decides the `Checkup.scope` column: `PARTIAL` while every KEPT
  answer is one that scope asks or only touches, `FULL` as soon as one is
  neither, or when the scope names no part — which also means an unfinished
  run that went beyond its parts is resumed on the account over the full
  plan. A `PARTIAL` checkup is married to the SCOPED plan, so its items, part
  states and links obey the scope rule above. Two kinds of answer a browser
  holds from before 2026-10-22 have no place in that plan — any verdict to a
  question the scope only touches (the planner of then asked `hose-leak` of
  a caliper), and a KO with a symptom the narrowed question withholds (a worn
  rim, in a caliper's checkup) — and each is imported as a ROW and never
  acted on: against the part the scope picked (`touchedPart`) or the part
  the narrowed question reports on, with its verdict, note and symptoms, no
  part state and no link; its finding is on the list the payload brings.
  Until §5.13 a KO of either kind widened the checkup to `FULL`, whose part
  states land on each item's first part — a rear-caliper checkup's leak, or
  worn rear rim, made the FRONT caliper, or the front wheel, `BROKEN` (B6) —
  and an OK or a skip there was left out, a checkup with nothing else
  reported `nothing-kept` (V1-3). Today's wizard no longer writes such a stale
  scope — it resumes on the page's, on the run's own parts, or as the full
  checkup (the resume rule above) — but browsers already hold such states. The planner is `planForBuild`
  (`lib/content/checkup-plan.ts`), the ONE plan every server-side write uses
  (`controle/actions.ts` too); it is INJECTED into `lib/guest/import.ts`
  because it reaches `content-collections`, so that module stays plain Node
  with the database and the corpus both passed in. The rows are
  `answeredItems(state)` (`lib/checkup/items.ts`), the function `writeItems`
  uses: one per answered planned step, `partId` = the step's FIRST part
  (inside the scope, for a `PARTIAL` one), `reasonKeys` only on a KO — and,
  for a `PARTIAL` one, the unacted rows above. A checkup none of whose answers is a question
  this bike is asked writes no row (`nothing-kept`).
  **`COMPLETED` if and only if the payload carries `completedAt`** — NOT
  `reconcile`'s verdict, which drops the date as soon as today's plan asks a
  question the checkup did not answer. A checkup the visitor finished stays
  finished when the corpus has grown since, as it does for the wizard (a
  stored checkup with a `completedAt` is history, never resumed) and for an
  account's own rows. The date is all the payload decides: rows, part states
  and links are still the plan's, for the answered questions only.
  **A COMPLETED imported checkup** does what "Créer ma liste" does (§4.2 b):
  part states — KO → `BROKEN`, OK → `OK` + `lastServicedAt`, SKIPPED →
  unchanged, on the part each ITEM names and on no other part of a multi-part
  step; a KO is never undone by an OK of the same checkup — and the list's
  links: `BuildList.checkupId`, and `checkupItemId` on every line whose
  `(action, partId)` `deriveBuildList(state)` derives. The LINES still come
  from the payload — they hold the visitor's `refinement`, `chosenProduct` and
  ticks — and a line the checkup does not derive keeps `checkupItemId` null.
  An IN_PROGRESS one writes its row and items and nothing else (no link, no
  part state: it has not written to the list yet), and keeps its `startedAt`
  to the millisecond, which is how `existingCheckup` finds it: a FULL checkup
  resumed and finished on the account is the SAME `Checkup` row
  (`tests/integration/guest-import.test.ts`). The parts a PARTIAL checkup was
  scoped to have no column (`Checkup.scope` is `FULL | PARTIAL`): the import
  uses them to decide that column and to narrow its steps, and they are then
  gone, exactly as for a partial checkup started on the account, save for
  what each row's part says of them — which the account resumes by the
  saved-bike rule above (a rear-caliper run's rows, a touched OK's included,
  name the rear caliper): on the page itself when that page holds the run
  and asks every answer as those parts did; otherwise on those parts, when
  one of its answers is narrowed there; otherwise as the full checkup, the
  SAME row, its answers kept and its column then `FULL`
  (`tests/integration/checkup-resume.test.ts`). So a run whose one answer is
  a touched OK — none narrowed — is held by every page that touches the leak
  question (the rear caliper's, the front caliper's, both calipers', the
  rear caliper's with the chain) and carried on as the full checkup from the
  others (the banner, `?parts=chain`), where the guest's own browser holds
  it on its rear caliper's page alone; finished as the full checkup its OK
  is a full checkup's, closing both brake lines' open lines (§5.14,
  V3-TOUCHED-ONLY and V4). An
  UNFINISHED one holding a KO to a question its scope only touches, or a KO
  whose symptom the narrowed question withholds, is not held even by its
  parts' page, which cannot hold that KO: the account's first page carries
  it on as the full checkup — said, the answers named and the first shown —
  and, finished there, its findings count for both sides, exactly as the
  guest's own browser carries the same run on (`guestResumeTarget`;
  VI-B6KO-UNFINISHED, §5.14, V2-3). "Never acted on" is the IMPORT's: it
  writes no part state and no link from such a row. Until 2026-10-22 the
  resume banner's first click deleted every item an imported partial run
  held.
  (`finishCheckupAction` writes a KO as `ATTENTION`, host-expanded through
  `statusByPart`; the two are deliberately NOT aligned — a separate ruling.)
  **All or nothing per bike**: the bike, its part states, checkups, items,
  lists and lines are one `$transaction`, with the row ids the links need
  generated in Node (`randomUUID`). A bike row never exists without the
  checkup the server accepted — otherwise every later import would answer
  "already imported" and the checkup could never arrive.
  Idempotency is a database fact: a bike is created only when
  `(userId, guestLocalId)` is absent, so a second device's older copy is
  answered `skipped: 'already-imported'` with **nothing written** — never a
  merge — and a lost race (P2002) is the same answer.
  `Checkup.guestKey` is globally unique, so it is stored user-scoped
  (`${userId}:${CheckupState.id}`): two people importing from one shared
  browser hold the same state id; and a checkup the ACCOUNT already holds
  under that key is never written twice, whichever bike carries it.
  **`already-imported`, said of a CHECKUP, is a statement about its content,
  never about its id** — the browser forgets its copy on that word. On a bike
  that is already in the account it is said only if the row under the key is
  on THAT bike and already has every answer the import would have written
  from this copy (same verdict, note and symptoms) and is `COMPLETED` if the
  copy is finished (`accountHolds`, one read, no write; a row with MORE
  answers still holds the copy). Otherwise `skipped: 'bike-already-imported'`.
  The device that LOSES a race (P2002) is answered by that same comparison, of
  its own copy against what the winner committed — two devices need not hold
  the same copy. The tests of that path race DIFFERING copies
  (`lib/guest/import.test.ts`; on PostgreSQL through a store whose first
  ownership read misses, so the create is really refused by the constraint):
  racing identical ones, as both tiers first did, holds nothing — for them
  `already-imported` is true however it is decided, and the losing path could
  answer on the key alone with every test green.
  On a NEW bike a held key is `skipped: 'other-bike'` — no second row, and no
  claim that the account has what this copy says. Until this was so, an import
  whose RESPONSE was lost, followed by more answers in the same run, ended
  with those answers in neither place (`.debug/017` §5.6, R2). What it does
  not do is write them: a bike already there is never written to, so they stay
  in the browser, and the visitor is told.
  **The answer says what became of each checkup, and the browser clears on
  that answer and nothing else** (`settleGuestImport` → `clearGuestKeys`;
  there is no "clear everything" any more). `imported` or `already-imported`:
  `va:checkup:local` goes. `skipped` (`nothing-kept`,
  `bike-already-imported`, `other-bike`), unreadable in the browser, or not
  named by the answer: it STAYS, and the toast says so in the visitor's
  language — one sentence per reason, the union type makes `GuestImport.tsx`
  fail to compile without it (`account.import.checkupKept.*`). A stored
  checkup the contract would refuse (too many answers, a U+0000, a year-0
  date) is reported `unreadable` by the collector, so it stays in the browser
  instead of sinking the bike (half a surrogate pair is not such a case: the
  collector replaces it, above). No stored checkup, or one with no answer
  at all: there was nothing to import. The bike and list keys go once the bike
  is in the account; a refused import keeps every key. That wiring is the
  PAGE's, so it has a test of its own: `tests/ui/guest-import.test.tsx` mounts
  `GuestImport` over a storage the wizard's writers filled and checks, for
  each answer the server can give and in both languages, what was sent, which
  keys are left and which sentence is shown. Only the `local` keys
  are read and cleared — `va:*:demo` belongs to the demo bike, which no
  account owns.
- **Two content collections, one import.** `content-collections.ts` compiles
  `guides` (`content/guides/<slug>/{fr,en}.mdx`) and `legalPage`
  (`content/legal/<id>.{fr,en}.mdx`, schema and accessors in
  `lib/content/legal.ts`); the generated module's export is `all` + the
  collection name pluralised, and `lib/content/collection.ts` is the single
  place that imports it (`GUIDES`, `LEGAL`). Both bodies are rendered in RSC —
  `components/mdx/{GuideContent,LegalContent}.tsx` — which is what keeps
  `script-src` free of `'unsafe-eval'`. The legal pages import `LegalContent`
  **by path**, never through `components/mdx/index.ts`: the barrel also exports
  `Step`, `StepScope` and `Measure`, and pulling it in adds `guides` and `parts`
  to a legal page's browser payload for components it never renders
  (`client-namespaces` fails with exactly that list).
- **A file-convention `opengraph-image` must sit in the SAME segment as the page
  it is for.** `lib/seo/metadata.ts` gives every page an explicit `openGraph`
  object, and on Next 16.3.4 — re-checked on 16.3.6 and 16.3.8, where the built
  `/fr` and `/en` documents still carry the `app/[locale]` card — an explicit
  `openGraph` in a descendant segment replaces the parent's, images included. An
  `app/opengraph-image.tsx` at the app root (where §1.1 draws it) therefore
  reached exactly one route, Next's own `/_not-found`, which then warned five
  times per build that it had no `metadataBase` to resolve it against, while
  `/fr` and `/en` built with no `og:image` at all. The site card lives in
  `app/[locale]/`; the guide card already lived beside its page, which is why
  that one always worked. An image route inherits no `params` from the layout
  above it either — both spell out their own `generateStaticParams`.
  **Nor does it inherit a segment option from its page**: an image route is a
  route handler of its own, so the guide page's `dynamicParams = false` never
  reached its card, and the card drew any unknown slug on demand and cached
  it on disk. Both cards export `dynamicParams = false` themselves, and the
  site card needs it as much as the guide card: `proxy.ts`'s matcher lets any
  path with a dot through as a file, so `/de.x/opengraph-image` reaches the
  image route with no proxy in front of it (`.debug/017` §2.7, measured on
  16.3.8 and again on 16.4.1 under Turbopack: neither release applies the
  page's option to the card).
- **Generated trees** — `lib/generated/**`, `.content-collections/**` and
  `lib/content/generated/**` are gitignored and excluded from ESLint, `tsc` and
  coverage. Escape `[locale]` in globs (`app/\\[locale\\]/**`) or they silently
  match nothing.
  **Every CI job is a fresh checkout, so a job that compiles or runs code which
  imports one of these must generate it first** — `prisma generate`,
  `content-collections build`, `content-check --emit`. Locally these trees
  survive from an earlier build, so the mistake always looks green here and red
  on CI: `prisma/seed.ts` importing `lib/content/generated/*` took down
  typecheck, integration and build at the W2 integration. To check a gate
  honestly, delete the tree first (`rm -rf lib/content/generated`) and run it.
  **Since W5 `npm run dev` generates the content tree too**
  (`npm run drawings && npm run content:generate && next dev`): a clean clone
  is the same fresh checkout one step earlier, and on one the README's quick
  start answered 500 on the first checkup page, then on every route, until
  the tree existed (2026-10-07, `.debug/017` §5.6) —
  `tests/unit/deploy/dev-script.test.ts` holds `dev` and `build` to generating
  it before `next`.
- **A generator never decides whether to touch someone else's file by asking
  first.** `scripts/gen-illustration-placeholders.ts` writes a placeholder with
  the exclusive `wx` flag (catching `EEXIST`) and reads the barrel and the
  component folder with `ENOENT` caught as a value — no `existsSync` anywhere.
  For a placeholder, test and use are one syscall, so "a real drawing is never
  touched" stops being a convention the script follows and becomes one the
  kernel enforces (CodeQL `js/file-system-race`). The barrel is still
  read-compare-write, two syscalls apart, and that is fine: the generator is its
  only writer, and rewriting its own output is not a race over anyone's work. **No CI job runs it**, so the table under
  "What it prints" in [`docs/illustrations.md`](./docs/illustrations.md) is the
  only guard its output has: change a line there in the commit that changes it
  here.
- **Nothing in `scripts/gen-common-passwords.ts` names a line of the list
  `password`.** CodeQL's `js/clear-text-logging` takes the identifier as its
  source and follows `.length` into `console.log`, so a script that only ever
  prints counts still raised three high alerts. The names are `entry` /
  `entries`, in `normalizeList`, `renderModule` and `main` alike — renaming one
  and not the others only moves the alert. `lib/auth/common-passwords.ts` is
  byte-identical output: `npx tsx scripts/gen-common-passwords.ts --check` is
  the proof.

---

## Quality gates

Every gate but CodeQL is a `scripts/ci/*.sh` script that runs the same way
locally. `npm run ci:local` chains them all except the browser tiers (e2e, perf,
Lighthouse), which need a production build and run on their own, the two VPS
scripts (`docker-image.sh`, `deploy-vps.sh`), and the four
workflows that sit outside the PR gate set: `visual-baseline-guard`,
`renovate-config-validator`, `migrate-preview` (not a gate at all — it
deploys) and `advisories` (the PR set's `audit` and `trivy` again, on `main`
on a schedule, plus a job that writes an issue). `scripts/ci/_lib.sh`, which every step sources first, no
longer sources nvm when a Node of the right major (24) is already on `PATH` —
as it is under an `npm run <script>` started on Node 24 — because under
`npm run` npm exports
`npm_config_prefix`, nvm refuses to work beside a prefix that is not under
`$NVM_DIR` (the case when `~/.nvm` is a symlink to another volume) and, in
refusing, takes node and npx off `PATH`: `npm run ci:local` and `npm run lhci`
exited 127 (`npx: command not found`) that way on 2026-10-06, while the same
scripts called with `bash` ran (`.debug/017`;
`tests/unit/deploy/lib-nvm.test.ts` holds both directions).

- ESLint + Prettier, `tsc --noEmit`, content validation. `npm run content:check`
  runs `--strict` (the corpus-level ★ rules) since the W2-T4 guides landed.
- **The `boot` Vitest project** (`tests/boot/**`) spawns `next start` against
  the build ON DISK and asserts the environment contract on a real server, in
  four cases. `VERCEL_ENV=production ENABLE_TEST_PAGES=1` never answers
  `/api/health` — three 500s on Next 16.3.6, 16.3.8 and 16.4.1 — and logs the
  `EnvValidationError` with the variable's name. That same refused server
  still serves `/tree-drawings.json`: an observation the design leans on, not
  a requirement, held so it cannot quietly stop being true — it is why the
  BUILD refuses the hooks. The same build with all three flags on and no
  `VERCEL_ENV` boots, serves `/api/health` and prints no `[env]` line. And a
  clean deployment boots and logs
  `[env] contract enforced (VERCEL_ENV=production)`.
  **The two cases that must boot take the FIRST answer `/api/health` gives.**
  A 500 there is a verdict (see the contract above), so it fails the case at
  once with the server log in the message — about 0.4 s, where the retry loop
  this replaced polled to a 90 s deadline. Only a refused connection, "the
  port is not bound yet", is retried; never assert on an exit code, because
  Next keeps the process alive after `register()` throws.
  **It tests the build, not the working tree**: it builds nothing itself, so
  with `getEnv()` removed from `instrumentation.ts` and `.next` left as it was
  it stays green (`tests/unit/deploy/instrumentation.test.ts` is what fails on
  the edit). `scripts/ci/build.sh` always builds first and runs it after the
  boot check — ONE line, the only link between `tests/boot/` and any gate,
  which `tests/unit/deploy/boot-tier-gate.test.ts` holds in place.
  `vitest.config.ts` defines the project only when `.next/BUILD_ID` exists
  (or `--project boot` names it — without a build that fails in the spec's own
  guard), so `npm test` in a fresh clone never sees
  it — and it is NOT in `tests/integration/`, where the CI `integration` job's
  buildless checkout would have made it skip vacuously.
  **It needs a reachable database**, like `build.sh`'s own boot check one step
  earlier: without one the two must-boot cases fail in about half a second
  each on a 503 — the contract accepted the server, the route could not reach
  its database.
  **Its child servers read `.env.local`** (and `.env.production.local`,
  `.env.production`, `.env`) for every variable the spawn environment LACKS:
  `next start` fills those in, and never overrides one that is defined. So
  REMOVING a flag from a child's environment does not turn it off in a
  checkout set up as the README says — `.env.example` ships all three as `1`,
  and the "clean deployment" case was refused in exactly such a checkout
  (reproduced in review: green wherever there is no `.env.local` — a fresh
  worktree, a simulated CI job environment — and red beside the documented
  `.env.local`; the tier itself had not run on GitHub Actions). That case pins
  the three to `"0"` instead; a new case that needs a variable off must do the
  same.
- Vitest projects `unit | ui | bike3d | integration | security | boot`; coverage
  thresholds (`vitest.config.ts`, never lowered to pass): 80 % overall; 100 % on
  `lib/domain/**`; 100 % statements and branches on `lib/checkup/**`; `lib/**`
  90 % lines / functions / statements and 85 % branches; `components/**` 75 %
  lines / functions / statements and 70 % branches. CI's two test jobs write
  blob reports and `scripts/ci/coverage.sh` evaluates the thresholds on the
  merge. The glob thresholds are live on their own: `lib/checkup/**` at 99.59 %
  branches failed a run whose global numbers all passed, so run the full
  `npx vitest run --coverage` after touching `lib/checkup/**` or
  `lib/domain/**`. `coverage.include` also takes `components/**/*.ts`,
  `app/**/load.ts` and `app/{sitemap,robots}.ts` (`components/bike3d/types.ts`,
  declarations only, is excluded); coverage-v8 honours both `c8 ignore` and
  `v8 ignore` (seen on 4.1.11; on 4.1.12 the hint parser, `ast-v8-to-istanbul`
  1.0.6, is unchanged). Node-tier tests build localized URLs with
  `tests/_fakes/routes.ts`. §7.6 AC3's raw-SQL / `dangerouslySetInnerHTML` grep
  runs over TRACKED sources (`git grep … -- app lib components`): after
  `prisma generate`, the gitignored client under `lib/generated/` declares
  `$queryRawUnsafe`.
- Playwright on desktop, Pixel 7, landscape, 320 px, WebKit (non-blocking) and
  a no-WebGL profile; axe sweep with zero serious/critical violations. e2e runs a
  production build (`ENABLE_TEST_PAGES=1 NEXT_PUBLIC_TEST_HOOKS=1 bash scripts/ci/build.sh`
  first — not a bare `npm run build`, which bakes `.env.local`'s `:3000` origin
  into the canonicals `seo.spec.ts` and Lighthouse check on `:3100`) and reuses a
  running server locally — stop stale servers on :3100. Each
  test gets its own `x-real-ip` so rate limits never collide between tests. Use
  `--project=<name>` (equals form): `--project` is variadic and eats a spec path.
  `PLAYWRIGHT_PORT` moves the whole run (one per worktree): `AUTH_URL` and
  `NEXT_PUBLIC_SITE_URL` are derived from it, and `.env.test`'s pinned `:3100`
  never wins — only a value exported in the shell does. A test database's name
  must end in `_test` (`assertTestDatabaseUrl`).
- **Every e2e spec runs in FR and EN** (`forEachLocale`, hrefs from `href()`),
  including subjects with no locale of their own (the viewer, the sheet, the
  camera). A test stays single only when there is nothing locale-specific to
  visit, and its spec header says why: the bare-origin redirect (`smoke`),
  `sitemap.xml`/`robots.txt` and an unknown locale's Open Graph card (`seo`),
  the scan of the built client chunks (`csp`), the prerender-manifest check
  (`shop`), auth-login's EN-cookie case, locale-switch's pathnames meta-test,
  and the 7 preset images of `visual.spec.ts` (the canvas draws no text).
- **Visual baselines are Linux-rendered and recorded only by CI.**
  `tests/e2e/visual.spec.ts` (`@snapshot`, `colorScheme: light` +
  `reducedMotion: reduce`, the canvas after `renderFrames(3)`) takes 20 images:
  the 7 presets through `/dev/bike3d?preset=` on desktop-chromium and
  mobile-chromium (`maxDiffPixelRatio` 0.02), and home, a guide and the
  checkup's tool list in FR and EN on mobile (0.03). It skips unless
  `process.platform === "linux"`; only those two projects hold baselines, every
  other one inverts `@snapshot`. To record: `gh workflow run perf.yml --ref
<branch> -f update_snapshots=true` — `e2e.sh` with `UPDATE_SNAPSHOTS=1` runs
  `--grep @snapshot --update-snapshots=changed` only, in the read-only
  `record-snapshots` job, and `update-snapshots` — the write-token job, which
  runs no project code and commits nothing but PNGs — opens a bot PR labelled
  `visual-baseline`. A PR opened with `GITHUB_TOKEN`
  starts no workflow: close and reopen it to run CI. Compare locally with
  `npm run e2e:docker -- --grep @snapshot`; never `-u` on the host, never a PNG
  made on macOS. `.github/workflows/visual-baseline-guard.yml` is its own
  workflow (`opened|synchronize|reopened|labeled|unlabeled`, paths
  `tests/e2e/__screenshots__/**`): it fails a baseline change without the label,
  re-runs when the label changes, and is never a required check.
- **Two path-filtered workflows, neither of them a required context.**
  `renovate-config.yml` runs `renovate-config-validator`
  (`scripts/ci/renovate-config.sh`, which also takes a path) on a pull request,
  and on a push to `main`, that touches any of THREE paths: `renovate.json`,
  that script, and the workflow file itself. Nothing else here reads
  `renovate.json` against Renovate's schema — not ESLint, not `tsc`, not
  `$schema`; Prettier formats it and one unit test parses it as JSON — and an
  invalid one stops Renovate dead, with no PRs and not even a dependency
  dashboard (`.debug/016` §4). The other two paths are the test of the test:
  the validator's version is pinned IN the script and Renovate bumps it by a
  pull request that edits the script alone, so filtered on `renovate.json`
  only — as the job first was, under a comment that said "validated by this
  very job" — it would not have started on its own bump. Expect that bump, and
  its cold install, about weekly (inferred in review from Renovate's source
  and release cadence; no such PR exists yet). It passes **`--no-global`**,
  and must: handed a filename the validator applies the self-hosted GLOBAL
  schema, which is WIDER than the repository schema the service applies —
  `baseDir` and `redisUrl` pass as a global config and are refused in a
  repository one — so without the flag the gate is quietly weaker than the
  thing it stands in for. That validator is also **pinned**
  (`RENOVATE_VERSION`, kept current by a `customManagers` entry in
  `renovate.json`, which is why nothing but the regex may share that line): it
  is downloaded by `npx` rather than installed, because it is the whole
  ~350 MB of Renovate for one path-filtered job — but never `@latest`, which
  would run whatever the registry served that minute, outside the lockfile,
  invisible to `audit-ci` and never held the seven days `minimumReleaseAge`
  holds everything else (Renovate ships several releases a day, so the pin is
  a version at least that old). `tests/unit/ci/renovate-config.test.ts` holds
  THREE facts — the flag, the pin and the VERDICT: it runs the script against
  a stand-in `npx` that exits 1 and expects the script to exit 1 with it,
  because `|| true` after the validator, an `if !` around it, or
  `continue-on-error` on the job each left every test green. A weakened
  validator and a working one print the same green tick. **A test that puts a
  stand-in `npx` on `PATH` spawns the script with an empty `HOME`**:
  `scripts/ci/_lib.sh` runs `nvm use` when `$HOME/.nvm/nvm.sh` exists and no
  Node 24 is already on `PATH` (a stub-only `PATH` has none), nvm
  then puts its own `bin` first, and the real `npx` wins (measured) — which
  for this script is a unit test downloading all of Renovate. **And every
  spawn of that script goes through the stand-in**, the case that expects the
  script to stop BEFORE `npx` included: it asserts the stand-in's marker
  ABSENT, so a regressed guard reaches a three-line shell script and never the
  real `npx` (the missing-file case used to run with the inherited
  environment). And green is not the service's acceptance: the validator does
  not resolve top-level `extends` presets (read from 44.108.1's source, not
  from a run), and since the context is not required GitHub merges past a red
  one.
  `migrate-preview.yml` runs `prisma migrate deploy`
  (`scripts/ci/migrate-preview.sh`) against the shared Neon `preview` branch on
  a push to `main` touching `prisma/migrations/**`, and on `workflow_dispatch`
  — which is also the bootstrap. `scripts/vercel-build.sh` migrates only when
  `VERCEL_ENV=production`, so nothing else ever migrates `preview` and W5
  found it with no `_prisma_migrations` table at all (`.debug/016` §3).
  **That push trigger has a silent limit**: per GitHub's documentation, not
  observed, a `paths:` filter is evaluated on the first 300 changed files of
  a push, and a migration outside them starts NO run — not red, not green.
  The filter stays (without it every push to `main` hands the connection
  string to a run with nothing to migrate), so after a merge of more than
  about 300 files that carries a migration, check
  `gh run list --workflow=migrate-preview.yml` and dispatch if no run
  started. The largest merge so far changed 343 files and carried none.
  **No documented command takes the connection string as an argument, and none
  may**: a command line is a line of the shell's history file. The
  maintainer's procedure is `docs/deploy.md` §4.5; the one by-hand form left
  reads the string from a prompt and costs a rotation.
  **Its inputs are one secret and two variables, on the `env:` of the migrate
  STEP and nowhere else**: `NEON_PREVIEW_DIRECT_URL` (secret),
  `PREVIEW_MIGRATIONS_ENABLED` (`1`) and `NEON_PREVIEW_ENDPOINT` (the first
  label of the preview host minus its trailing `-<id>` — public, `.debug/016`
  §3 prints it; read it from there or from `docs/deploy.md` §4.5, never from
  the panel the string is copied from, where a wrong branch selector agrees
  with itself). The job's own `env:` is `HUSKY` alone, so the checkout,
  `setup-node` and `npm ci` — ten dependencies' install scripts and this
  project's `postinstall` — never hold the string, and the checkout keeps no
  token (`persist-credentials: false`). A narrowing, not an isolation: that
  step still runs `prisma`, `dotenv` and `lib/db/env.ts` with it. `npm ci` keeps
  its lifecycle scripts, unlike the `--ignore-scripts` install in `perf.yml`:
  whether `migrate deploy` finds its schema engine without them was not
  verified.
  **The script refuses, in this order and before anything is contacted**: any
  ref but `refs/heads/main` (a dispatch on a feature branch would apply THAT
  branch's unmerged migrations to the database every open PR reads); a switch
  value other than `1`, whatever the secret; an empty secret once the switch
  is `1`; a secret WITHOUT the switch; an empty or malformed
  `NEON_PREVIEW_ENDPOINT` (it fails closed); a value that is not a well-formed
  connection URL — exactly one `@`, a username, a hostname within
  `[A-Za-z0-9.-]`, a path that is a bare database name, no `host` query
  parameter (Prisma 7.10.0 dials `?host=` instead of the URL's host) — all
  answered by ONE generic line that prints nothing from the value; a host that
  is not the named endpoint (production is in the same Neon project, one
  branch selector away, and the first version migrated a production-shaped
  host green under a summary that said `preview`); and a `-pooler` host (an
  advisory migration lock does not survive a transaction pooler). Two of
  those orders decide an answer and are each held by a case: the ref guard
  comes before the bootstrap's skip (a dispatch on a feature ref with nothing
  set up is red, not a green skip), and the endpoint before the pooled check
  (production's POOLED string is "not the preview endpoint", never "fetch the
  DIRECT one"). The refusals echo nothing they have not cut or held to a
  charset: a mistyped switch is printed only when it is letters and digits,
  eight at most, otherwise by its length — a variable is a field somebody
  pastes a connection string into — and when both sides of an endpoint
  mismatch are cut to the same 14 characters the message says the difference
  is past them.
  **One refusal comes AFTER the run: Prisma must not have CREATED the
  database.** The endpoint is asserted; the database NAME is not, and
  `migrate deploy` creates a database that is missing. On 7.10.0, against the
  local test server, a path naming one that did not exist printed
  `PostgreSQL database <name> created at <host>:<port>`, applied every
  migration to it and exited 0 — green, with the database the previews read
  untouched. `preview` never has a database to create, so the script greps
  Prisma's (already redacted) output for that line and exits 1, with no
  summary. The match is Prisma's wording, which is why
  `tests/integration/migrate-preview.test.ts` has the real Prisma create a
  scratch `_test` database (and drops it): a stand-in would go on printing
  the old line through an upgrade that reworded it. **Not caught**: a path
  naming ANOTHER database that already exists on the endpoint — migrated,
  green; the `→ <host>/<name>` line is the only tell, and a fourth input
  naming the database is the fix nobody has made.
  **Exactly one path is green without running `migrate deploy`**: no secret
  AND no switch, the bootstrap's skip. Every other green run is Prisma
  exiting 0 on the endpoint asserted, on a database that already existed —
  the one the secret's path names. GitHub hands a step the empty string for a
  secret that does not exist, so the switch is what stops that skip coming
  back the day the secret is deleted or renamed — and it is read on EVERY
  run: read only when the secret was empty, as it first was, a typo or a
  forgotten variable was green and silent with the secret present.
  **"`main` only" is the dispatched ref's own copy of the script**: it stops
  an accidental `--ref`, not a branch that edits the script; GitHub hands that
  run the repository secret all the same; outside Actions the guard says
  nothing. A GitHub Environment restricted to `main` is the upgrade, and it is
  not set up.
  **The log is public, `$GITHUB_STEP_SUMMARY` included**, so it shows the
  first 14 CHARACTERS of the host and the database name and no more — the
  endpoint's two words only because both endpoints are `ep-` + 5 + 5 letters.
  Truncating the script's own line is not what achieves that, and on its own
  it achieved nothing: `migrate deploy` prints
  `Datasource "db": … at "<the whole host>"` on the very next line and repeats
  the host in a P1001, so its output (both streams) is piped through `sed` —
  the full host and, when it is longer than 14 characters, its first label on
  its own, dots escaped; the hostname charset above is what keeps that
  program a literal match — and then through `tee`, which keeps the redacted
  text for the summary. The summary is written only on exit 0 and is Prisma's
  own words under one factual sentence: the script never says "applied".
  `pipefail`, set in `scripts/ci/_lib.sh`, is load-bearing through both
  filters: it is what still reds a failed migration, and a run with the pipe
  and without it is green on P1001.
  **Its concurrency block holds one run in progress and ONE pending.**
  `cancel-in-progress: false` on one fixed group means never cancelled in
  flight and never two at once; per GitHub's documentation a newly queued run
  replaces the pending one. Harmless between pushes to `main`, since
  `migrate deploy` applies everything not yet applied; a mistaken `--ref`
  dispatch can displace a pending `main` run (read from the documentation,
  not observed). Until the two VPS jobs it was the only job in the repository
  with a `timeout-minutes`, because its queue is a database's
  migrations: other workflows queue their `main` runs too, and a hung run
  there delays a CI result, where one hung here on a connection or a DDL
  statement would block the preview SCHEMA for GitHub's six-hour default
  (Prisma's advisory-lock wait has a timeout of its own and is not what this
  bounds).
  Neither workflow may ever join `REQUIRED_CHECKS`: every `ci.yml`
  job runs on every PR precisely because a path-filtered required context never
  reports on most of them and blocks the merge for ever (`.debug/016` §2,
  PR #8). `tests/unit/ci/required-checks.test.ts` parses both files, holds
  `renovate-config-validator` in `NON_BLOCKING_CONTEXTS` and the RULE behind
  it (no workflow whose pull-request trigger carries `paths` or `paths-ignore`
  produces a required context), and asserts on the PARSED YAML that neither
  the validator's job nor any of its steps carries `if` or
  `continue-on-error` (a text pattern did not see `- if: false`). For
  `migrate-preview` it asserts that the workflow is never triggered by a pull
  request and never a required context — a dispatch aimed at a PR's branch
  still leaves a red, non-required check on its head commit — that the job
  has no `if:`, that its migrate step is EXACTLY `run` + `env` (a step-level
  `if:` is a green job that migrated nothing; `continue-on-error`, `shell`
  and `working-directory` fail it too), that it keeps its concurrency block
  and its read-only token, and that nothing else in the file holds the word
  `secrets` at all (`toJSON(secrets)` and `secrets[…]` got past a search for
  `secrets.`), and — a `run:` being a string nothing resolves — **stats every
  `scripts/…` path any workflow names**, since deleting one used to leave
  every test green. `tests/unit/deploy/migrate-on-deploy.test.ts` EXECUTES
  `migrate-preview.sh` for every refusal above and for the success path,
  against a stand-in `npx` that answers 0: a guard that merely warns then ends
  in a green "migration" and fails its test (the first version's ref and
  pooled tests stayed green with the guard's `exit 1` deleted, because a later
  step supplied the exit code). One case runs the real `prisma migrate deploy`
  against an unresolvable `.invalid` host (RFC 2606), because only Prisma's
  own output can show that the redaction still matches it; and
  `tests/integration/migrate-preview.test.ts` runs the unmodified script with
  the real Prisma against the tier's `_test` database — the one green run with
  nothing stubbed — and into a scratch database that does not exist, the one
  red run Prisma itself calls a success. A grep would pass against a script
  that never branched on the variable at all.
- **`mobile-webkit` is non-blocking, but read.** `continue-on-error` carries its
  reason next to the key in `ci.yml`. Its `@webgl` specs do run (WebGL without a
  GPU). Two WebKit behaviours a Chromium run never shows (`.debug/015`):
  `page.mouse.wheel` throws on a mobile WebKit descriptor (scroll by script),
  and a `page.goto` issued while a `router.push` is in flight is overruled —
  WebKit cancels the RSC fetch and Next 16 falls back to a browser navigation to
  the push target, so after a click that navigates, wait for that URL. On this
  Mac's emulated amd64 container every WebKit sign-up hangs: it is not the local
  WebKit for sign-up flows.
- **A controlled input on a prerendered page drops text typed before
  hydration** (react-dom 19.2.8 keeps it in the DOM, never in state), and on a
  guest bike's fit page the render that reads `va:bike:local` then writes the
  form's state back over it. e2e types only once React owns the field
  (`fit.spec.ts` waits for the header's "Mon vélo" link, `shop.spec.ts` for its
  search box); the product fix is open (`docs/backlog.md`). What
  `MeasurementForm` no longer does is wipe a field typed in AFTER React had
  attached (`.debug/018`).
- **Compose runs from the main checkout only.** `docker-compose.yml` pins
  `container_name`, so `docker compose up` from a linked worktree creates a
  second project fighting over that name, or — with the project name forced —
  recreates the container every checkout shares. `bash scripts/ci.sh` (and so
  the pre-push hook) therefore skips `npm run db:up` when the integration
  database already answers and refuses to run it from a worktree; a worktree
  exports its own `POSTGRES_URL`/`POSTGRES_URL_NON_POOLING` (two separate
  `export`s — `export A=… B=$A` leaves `B` empty) pointing at its own `*_test`
  database on the shared container.
- **A green local e2e run does not mean CI is green.** CI's Linux Chromium is a
  different browser build with software GL, and at least one input API scrolls
  on macOS while doing nothing there (`.debug/005`). Reproduce a CI-only failure
  with `npm run e2e:docker -- <playwright args>` (`scripts/ci/e2e-docker.sh`).
  It joins the running Postgres container's network (host `db`) and takes the
  database NAME from the shell's `POSTGRES_URL` (a plain `*_test` name), so a
  worktree runs against its own database; its `node_modules`/`lib/generated`
  volumes are keyed by the lockfile (+ schema) hash and it never deletes one.
  Build on the host first.
- Bundle budget is a per-wave ratchet: `perf.budgets.json` ceilings are re-pinned
  at each wave integration to measured + 10 % (sizes print as KiB).
  `npx tsx scripts/perf/bundle-budget.ts --json` prints the raw gzip bytes and
  the `nextPin` to write; the pin history in `perf.budgets.json` says why each
  jump happened.
- **Lighthouse**: `scripts/ci/lighthouse.sh` — which is also what
  `npm run lhci` runs, never a bare `lhci autorun` (see the environment
  contract: the server lhci starts has to be given a complete environment) —
  runs `lhci autorun`, then
  `scripts/perf/lighthouse-report.ts` prints every run and the median per URL
  plus the bike-page pin proposal. The rule only tightens and works from the
  worse bike URL's median: performance `max(current, min(0.70, floor(median −
0.05)))` (floored on exact hundredths), LCP/TBT `min(current, max(target,
ceil50(median × 1.15)))`; the content bar is frozen. Pins come from a
  nightly's five-run medians, never a laptop's, and TBT from the worse of the
  nightlies available (same-day runs differ 20–40 %). Local lhci only on an idle
  machine: with the CI GL flags Chrome rasterises the page through SwiftShader
  (`.debug/014`).
- **Perf**: hard counters per tier (draw calls, triangles, programs, DPR, one
  context) fail the job; the `@soft` tier writes `.perf/<project>.json` —
  frame COST (`gl.render` + a 1-px `readPixels`; rAF intervals are
  display-pinned on a real GPU), long frames, build time, tap latency (the
  median of five taps between the two farthest-apart parts), counters, runner
  label and three version — and `scripts/perf/compare.ts` ladders it against
  `tests/perf/baselines/*.json` through `scripts/perf/ladder.ts`: warn > 150 %,
  fail > 300 %, long frames on `(run+1)/(baseline+1)` (the fail line sits two
  frames later than a plain ratio at every non-zero baseline) and **never above
  a warning on a software renderer** — the W4 ruling: on SwiftShader the count
  swings 0–6 between repetitions of identical code, and the first comparison
  failed at 6 against a median of 1 (`.debug/012` §12); the four durations keep
  their failure. `scripts/ci/perf.sh` runs the two projects
  serially (`--workers=1`), so no soft timing measures the other project.
  Baselines are recorded ONLY by `perf.yml` `workflow_dispatch update_baseline=true`,
  whose `perf baseline PR` job opens a bot PR. **A job holding a write token
  builds and tests nothing**: `perf.yml`'s two (`perf baseline PR`,
  `update-snapshots`) take what a read-only job recorded (`perf`,
  `record-snapshots`), validate it — `perf-baseline.sh` under node and a
  Prettier installed `--ignore-scripts`, or a PNG-only check — and open a PR,
  with `HUSKY=0` and a checkout that does not persist the token.
  `UPDATE_PERF_BASELINE=1` outside Actions exits 1.
- **`RUN_LOCAL_PERF=1 npm run perf:local`** swaps the SwiftShader flags for
  `--ignore-gpu-blocklist --enable-gpu` (headless reaches the GPU on Apple
  Silicon; `PERF_HEADED=1` otherwise), refuses any software or masked renderer
  (SwiftShader, llvmpipe, WARP, "Apple Software Renderer", a masked "WebKit
  WebGL"), requires p95 frame cost ≤ 16.7 ms on all 7 presets and writes
  `.perf/local-<date>.json` — the one committed perf file (`.gitignore`:
  `/.perf/*` + `!/.perf/local-*.json`), never compared, never a baseline.
  `PERF_PRESETS=<id>` is a local smoke knob, refused on CI.
- **Bundle budget** sizes print in KiB. `--budget '<route>=<bytes>'` overrides
  one ceiling for one run (§7.6 AC8's 1000 → exit 1).
  `scripts/perf/bundle-breakdown.ts '<route>'`, after
  `npx next experimental-analyze --output`, explains a route's first load per
  chunk and per package.
- gitleaks, `audit-ci`, semgrep, trivy, CodeQL.
  **`audit` fetches advisories live, so it can go red with nothing in the repo
  changed** — that is the design, not a flake. Fix first (`overrides`, or
  `npm update <pkg>` when the parent's range already admits the patch), and
  allow-list only what has no reachable patch, with the reason in
  `audit-ci-allowlist.md`. A CodeQL alert is either fixed in code or dismissed
  by the maintainer with a written reason: **an agent never runs a dismissal**,
  because it changes the repository's security record.
- **`audit` and `trivy` also run on `main` every day, and a red run writes an
  issue** (`.github/workflows/advisories.yml`: 05:23 UTC, off the hour, and
  `workflow_dispatch`). Before it only a push or a pull request ran them: six
  advisories on `next` published on 2026-10-07 left `main` red by its own rule
  and green on GitHub for 41 hours, and the alerts were no backstop —
  Dependabot raised four of the six 8 d 20 h after publication, and Renovate's
  security PR, which acts on them, came the next morning with its lockfile
  out of sync (`.debug/017` §2.7). Two read-only jobs run ci.yml's `audit` and
  `trivy` `run:` lists exactly — the test compares them — so the schedule
  checks the same thing the required gate does. The third,
  `advisory report (scheduled)`, is the only job holding a write token
  (`contents: read` + `issues: write`) and it builds and tests nothing: a
  checkout that keeps no token, then `scripts/ci/advisory-report.sh`, which
  calls `gh` and nothing else — no setup-node, no `npm ci`. On `main`'s first
  red run it opens ONE issue, "Scheduled advisory check: main is red"; on
  every later red run it comments there; **it never closes it** (one green run
  is not a verdict on a day an advisory lands, §2.6) — close it by hand once
  the fix is on `main`. Any result but `success` is red, an EMPTY one included
  (how a renamed job reaches `needs.<job>.result`); a red run on another ref
  writes nothing; outside Actions the script exits 1 rather than post with the
  shell's own `gh`. So a red REPORT job means one thing: the issue was not
  written. Its `if: ${{ !cancelled() }}` is the file's only `if:` — the
  default would skip it exactly when a gate failed.
  **None of its three contexts may ever be required**: only a schedule or a
  dispatch produces them, so none reports on a pull request — the path-filter
  reason above, taken to its limit — and none is named like a required check,
  because a dispatch on a PR's branch reports on that branch's head commit.
  `tests/unit/ci/required-checks.test.ts` holds the three in
  `NON_BLOCKING_CONTEXTS` (and every name in that list to a job that still
  produces it), and on the PARSED YAML: no `pull_request` trigger, one daily
  off-the-hour cron, no `if` / `continue-on-error` / `needs` / `env` on a gate
  or its steps, the report's `if`, `needs` and two steps exactly, the
  permissions, `persist-credentials: false` on every checkout, no `secrets`,
  and `cancel-in-progress: false`. `tests/unit/ci/advisory-report.test.ts`
  executes the script against a stand-in `gh` (a Node script by absolute
  path, `HOME` empty, a dummy `GH_TOKEN`). Per GitHub's documentation, not
  observed: a public repository's scheduled workflow is disabled after 60 days
  without activity, as quietly as the gap it closes —
  `gh workflow enable advisories.yml`. Between two runs, a green `main` is
  still a statement about its last run.

Husky runs the fast subset pre-commit and, pre-push, the local mirror without
its `build` step (`SKIP_BUILD=1`; `RUN_BUILD=1` keeps it).

---

## Debug notes

Non-obvious findings go in `.debug/NNN-description-YYYY-MM-DD.md` and are
indexed in [`.debug/README.md`](./.debug/README.md). Add the entry in the same
commit as the fix.

<!-- BEGIN:nextjs-agent-rules -->

# This is NOT the Next.js you know

This version has breaking changes — APIs, conventions, and file structure may all differ from your training data. Read the relevant guide in `node_modules/next/dist/docs/` (resolved from this file's directory; in monorepos the `next` package may not be visible from the repo root) before writing any code. Heed deprecation notices.

This block is written and re-added by `next dev` — verify at `node_modules/next/dist/server/lib/generate-agent-files.js`. Removing it from a diff only re-creates the uncommitted change; committing it with your work keeps the tree clean.

<!-- END:nextjs-agent-rules -->
