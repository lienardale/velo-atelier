/**
 * The Dockerfile keeps the promises `scripts/vercel-build.sh` makes on Vercel.
 *
 * `scripts/ci/docker-image.sh` proves the images work. What it cannot show is a
 * guard that went missing while everything still works: a build that no longer
 * counts as a deployment, a bundle nobody checked, a `.env` file in a layer.
 */

import { readFileSync } from "node:fs";
import { join } from "node:path";

import { describe, expect, it } from "vitest";

// eslint-disable-next-line security/detect-non-literal-fs-filename -- every caller passes a literal repo path
const read = (path: string) => readFileSync(join(process.cwd(), path), "utf8");

/** Each stage's instructions, comments dropped and continued lines joined. */
const stages = new Map(
  read("Dockerfile")
    .replace(/^#.*\n/gm, "")
    .replace(/\\\n\s*/g, "")
    .split(/^(?=FROM )/m)
    .slice(1)
    .map((stage) => [/ AS (\S+)/.exec(stage)?.[1] ?? "", stage] as const),
);
const stage = (name: string) => stages.get(name) ?? "";

describe("Dockerfile", () => {
  it("runs the Node major of .nvmrc", () => {
    expect(/^FROM node:(\d+)-/.exec(stage("base"))?.[1]).toBe(read(".nvmrc").trim());
  });

  it.each(["builder", "migrate", "runner"])("is a production deployment in `%s`", (name) => {
    // lib/env.ts and bundle-guard.ts refuse the test flags only when it is set.
    expect(stage(name)).toMatch(/^ENV .*\bVERCEL_ENV=production\b/m);
  });

  it("checks the bundle it has just built, and ships only that one", () => {
    expect(stage("builder")).toMatch(
      /^RUN npm run build && npx --no-install tsx scripts\/bundle-guard\.ts$/m,
    );
    expect(stage("runner")).toContain("COPY --from=builder");
  });

  it("offers no way to turn a test flag on, or to bake a secret in", () => {
    const args = [...read("Dockerfile").matchAll(/^ARG (\w+)/gm)].map((match) => match[1]);
    expect(new Set(args)).toEqual(new Set(["NEXT_PUBLIC_SITE_URL"]));
    expect(read(".dockerignore").split("\n")).toContain(".env*");
  });

  it("checks the environment contract before it migrates, and stops there if it fails", () => {
    expect(stage("migrate")).toMatch(
      /^CMD .*tsx scripts\/check-env\.ts && exec \S*prisma migrate deploy"\]$/m,
    );
  });

  it.each(["migrate", "runner"])("does not run `%s` as root", (name) => {
    expect(stage(name)).toMatch(/^USER node$/m);
  });
});
