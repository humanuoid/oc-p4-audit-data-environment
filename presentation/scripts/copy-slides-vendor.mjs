// Copie les fichiers nécessaires de reveal.js depuis node_modules vers
// presentation/vendor/ afin que le support de présentation fonctionne sans
// bundler. Le deck ne référence jamais node_modules : les plugins vivent
// dans vendor/, les polices sont construites par esbuild (npm run slides:fonts).
//
// Usage : npm run slides:vendor

import { cp, mkdir, rm } from "node:fs/promises";
import { existsSync } from "node:fs";
import { fileURLToPath } from "node:url";
import { dirname, join } from "node:path";

// Ce script vit dans presentation/scripts/ : la racine du projet est deux
// niveaux au-dessus.
const scriptDir = dirname(fileURLToPath(import.meta.url));
const projectRoot = join(scriptDir, "..", "..");
const presentationDir = join(scriptDir, "..");
const vendor = join(presentationDir, "vendor");

if (!existsSync(join(projectRoot, "node_modules", "reveal.js"))) {
  console.error(
    "Les dépendances npm sont absentes : lance d'abord `npm install`."
  );
  process.exit(1);
}

await rm(vendor, { recursive: true, force: true });
await mkdir(join(vendor, "reveal", "plugin"), { recursive: true });

// reveal.js 6.x : CSS principal, build UMD et plugins utiles
// (surlignage de code, notes présentateur, zoom), livrés en fichiers simples.
const revealDist = join(projectRoot, "node_modules", "reveal.js", "dist");
await cp(join(revealDist, "reveal.css"), join(vendor, "reveal", "reveal.css"));
await cp(join(revealDist, "reveal.js"), join(vendor, "reveal", "reveal.js"));
for (const plugin of ["highlight", "notes", "zoom"]) {
  await cp(
    join(revealDist, `plugin`, `${plugin}.js`),
    join(vendor, "reveal", "plugin", `${plugin}.js`)
  );
}
// Thèmes de surlignage du plugin highlight.
await cp(
  join(revealDist, "plugin", "highlight"),
  join(vendor, "reveal", "plugin", "highlight"),
  { recursive: true }
);

console.log("Vendor mis à jour dans presentation/vendor/ :");
console.log("  - reveal.js (dist + plugins highlight, notes, zoom)");
