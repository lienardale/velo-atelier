/**
 * The dependencies of the `migrate` image (Dockerfile, stage `migrate-deps`).
 *
 *   keep <package>…   reduce package.json to these packages, and set the
 *                     lockfile aside to compare with. `npm install` then drops
 *                     the rest of the lockfile and installs what is left of it.
 *   verify            fail if anything installed is not at the version the
 *                     committed lockfile has for it.
 *
 * Installing everything and pruning gives the same result, and took minutes: in a
 * layered file system npm copies each package out before it deletes it.
 */
import { copyFileSync, readFileSync, writeFileSync } from "node:fs";

const COMMITTED = "package-lock.committed.json";
const read = (path) => JSON.parse(readFileSync(path, "utf8"));
const [command, ...names] = process.argv.slice(2);

if (command === "keep") {
  const pkg = read("package.json");
  const declared = { ...pkg.devDependencies, ...pkg.dependencies };
  for (const name of names) {
    if (!declared[name]) throw new Error(`package.json does not declare ${name}`);
  }
  copyFileSync("package-lock.json", COMMITTED);
  writeFileSync(
    "package.json",
    JSON.stringify({
      name: pkg.name,
      private: true,
      dependencies: Object.fromEntries(names.map((name) => [name, declared[name]])),
      overrides: pkg.overrides,
    }),
  );
} else if (command === "verify") {
  const committed = read(COMMITTED).packages;
  const installed = Object.entries(read("node_modules/.package-lock.json").packages);
  const moved = installed.filter(([path, { version }]) => committed[path]?.version !== version);
  if (installed.length === 0 || moved.length > 0) {
    throw new Error(`not at the lockfile's version: ${moved.map(([path]) => path).join(", ")}`);
  }
  console.log(`${installed.length} packages, each at the lockfile's version`);
} else {
  throw new Error(`unknown command: ${command}`);
}
