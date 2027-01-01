/**
 * `scripts/ci/deploy-vps.sh` holds the key to a production server. Each case
 * EXECUTES it against a stand-in `ssh` that records its arguments, the files
 * they name and its stdin, so the contract with the server (`deploy@<host>
 * <sha>`, the archive on stdin) and the strict host key check are read from
 * what ran, not from the script's text.
 */

import { spawnSync } from "node:child_process";
import {
  chmodSync,
  existsSync,
  mkdirSync,
  mkdtempSync,
  readdirSync,
  readFileSync,
  rmSync,
  writeFileSync,
} from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";

import { afterEach, beforeEach, describe, expect, it } from "vitest";

const root = process.cwd();
const SHA = "0123456789abcdef0123456789abcdef01234567";
/** Far above a run's cost; Vitest cannot interrupt a `spawnSync`. */
const SPAWN_TIMEOUT_MS = 60_000;

const STAND_IN = `#!${process.execPath}
const fs = require("node:fs");
const args = process.argv.slice(2);
const key = args[args.indexOf("-i") + 1];
const hosts = args.find((arg) => arg.startsWith("UserKnownHostsFile=")).split("=")[1];
fs.writeFileSync(process.env.STUB_LOG, JSON.stringify({
  args,
  key: fs.readFileSync(key, "utf8"),
  keyMode: (fs.statSync(key).mode & 0o777).toString(8),
  hosts: fs.readFileSync(hosts, "utf8"),
  stdin: fs.readFileSync(0, "utf8"),
}));
process.exit(Number(process.env.STUB_EXIT ?? 0));
`;

interface Call {
  args: string[];
  key: string;
  keyMode: string;
  hosts: string;
  stdin: string;
}

let sandbox: string;

/* eslint-disable security/detect-non-literal-fs-filename -- every path below is built from mkdtemp */
beforeEach(() => {
  sandbox = mkdtempSync(join(tmpdir(), "velo-deploy-vps-"));
  for (const dir of ["bin", "home", "runner"]) mkdirSync(join(sandbox, dir));
  writeFileSync(join(sandbox, "bin", "ssh"), STAND_IN);
  chmodSync(join(sandbox, "bin", "ssh"), 0o755);
  writeFileSync(join(sandbox, "images.tar.gz"), "the images");
});

afterEach(() => {
  rmSync(sandbox, { recursive: true, force: true });
});

function deploy(changes: Record<string, string> = {}) {
  const log = join(sandbox, "ssh.json");
  const result = spawnSync("bash", [join(root, "scripts/ci/deploy-vps.sh")], {
    cwd: root,
    encoding: "utf8",
    timeout: SPAWN_TIMEOUT_MS,
    env: {
      // An empty HOME: `_lib.sh` sources nvm when it finds one.
      HOME: join(sandbox, "home"),
      PATH: `${join(sandbox, "bin")}:/usr/bin:/bin`,
      NODE_ENV: "test",
      RUNNER_TEMP: join(sandbox, "runner"),
      STUB_LOG: log,
      GITHUB_REF: "refs/heads/main",
      GITHUB_SHA: SHA,
      IMAGE_ARCHIVE: join(sandbox, "images.tar.gz"),
      VPS_HOST: "vps.example.test",
      VPS_SSH_KEY: "dummy key",
      VPS_KNOWN_HOSTS: "vps.example.test ssh-ed25519 dummy",
      ...changes,
    },
  });
  return {
    status: result.status,
    output: `${result.stdout}${result.stderr}`,
    call: existsSync(log) ? (JSON.parse(readFileSync(log, "utf8")) as Call) : undefined,
    leftovers: readdirSync(join(sandbox, "runner")),
  };
}
/* eslint-enable security/detect-non-literal-fs-filename */

describe("scripts/ci/deploy-vps.sh", () => {
  it("sends the archive to the deploy user, with the commit as the only command", () => {
    const { status, call, output } = deploy();
    expect(status, output).toBe(0);
    expect(call?.args.slice(-2)).toEqual(["deploy@vps.example.test", SHA]);
    expect(call?.stdin).toBe("the images");
  });

  it("accepts only the host key it was given, and asks nobody anything", () => {
    const { call } = deploy();
    expect(call?.args).toEqual(
      expect.arrayContaining([
        "StrictHostKeyChecking=yes",
        "GlobalKnownHostsFile=/dev/null",
        "BatchMode=yes",
        "IdentitiesOnly=yes",
      ]),
    );
    expect(call?.args.slice(0, 2)).toEqual(["-F", "/dev/null"]);
    expect(call?.hosts).toBe("vps.example.test ssh-ed25519 dummy\n");
  });

  it("keeps the key private, out of the log, and off the disk afterwards", () => {
    const { call, output, leftovers } = deploy();
    expect(call).toMatchObject({ key: "dummy key\n", keyMode: "600" });
    expect(output).not.toContain("dummy key");
    expect(leftovers).toEqual([]);
  });

  it("is red when the server says the deploy failed", () => {
    const { status, output, leftovers } = deploy({ STUB_EXIT: "1" });
    expect(status).not.toBe(0);
    expect(output).not.toContain("deployed");
    expect(leftovers).toEqual([]);
  });

  it.each([
    ["another ref", { GITHUB_REF: "refs/heads/feature" }],
    ["a short sha", { GITHUB_SHA: "0123456" }],
    ["no host", { VPS_HOST: "" }],
    ["a host ssh would read as an option", { VPS_HOST: "-oProxyCommand=true" }],
    ["no key", { VPS_SSH_KEY: "" }],
    ["no known host", { VPS_KNOWN_HOSTS: "" }],
    ["no archive", { IMAGE_ARCHIVE: "/nonexistent/images.tar.gz" }],
  ])("connects to nothing with %s", (_case, changes) => {
    const { status, call } = deploy(changes);
    expect(status).not.toBe(0);
    expect(call).toBeUndefined();
  });
});
