import { spawn } from "node:child_process";
import { once } from "node:events";
import { readFileSync, writeFileSync } from "node:fs";
import { createRequire } from "node:module";
import path from "node:path";
import { createInterface } from "node:readline";

const require = createRequire(import.meta.url);
const compiler = path.join(path.dirname(require.resolve("typescript/package.json")), "bin/tsc");

export async function buildDeclarations({ watch }) {
  const args = [compiler, "-p", "tsconfig.build.json", "--listEmittedFiles", "--pretty", "false"];
  if (watch) args.push("--watch", "--preserveWatchOutput");

  const child = spawn(process.execPath, args, { stdio: ["inherit", "pipe", "inherit"] });
  const output = createInterface({ input: child.stdout, crlfDelay: Infinity });
  const iconDeclaration = path.resolve("dist/icons/index.d.ts");

  output.on("line", (line) => {
    if (!line.startsWith("TSFILE: ")) {
      console.log(line);
    } else if (path.resolve(line.slice("TSFILE: ".length)) === iconDeclaration) {
      // Apply the same rewrite on the initial build and every watch-mode emit.
      rewriteIconImports(iconDeclaration);
    }
  });

  const [code, signal] = await once(child, "close");
  if (code !== 0) throw new Error(`Declaration build failed (${signal ?? code})`);
}

function rewriteIconImports(filename) {
  // The bundle embeds individual icon modules. Consumers use Tabler's public types.
  const declarations = readFileSync(filename, "utf8");
  const privateIconImport = /^import (\w+) from "@tabler\/icons-react\/dist\/esm\/icons\/(\w+)\.mjs";$/gm;
  const rewritten = declarations.replace(privateIconImport, (_, local, name) => {
    const specifier = local === name ? name : `${name} as ${local}`;
    return `import { ${specifier} } from "@tabler/icons-react";`;
  });
  if (rewritten !== declarations) writeFileSync(filename, rewritten);
}
