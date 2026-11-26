import { execFileSync } from "node:child_process";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { build } from "esbuild";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const oracleRoot = path.resolve(__dirname, "..");
const upstreamRoot = path.join(oracleRoot, ".upstream");
const excalidrawDir = path.join(upstreamRoot, "excalidraw-0.18.1");
const generatedDir = path.join(oracleRoot, ".generated");
const entryFile = path.join(oracleRoot, "src", "oracle-browser-entry.ts");

const EXCALIDRAW_TARBALL_URL =
  "https://github.com/excalidraw/excalidraw/archive/refs/tags/v0.18.1.tar.gz";

function ensureUpstream() {
  const pkgMarker = path.join(
    excalidrawDir,
    "packages",
    "excalidraw",
    "package.json",
  );
  if (fs.existsSync(pkgMarker)) {
    return;
  }

  fs.mkdirSync(upstreamRoot, { recursive: true });
  const localRef = process.env.EXCALIDRAW_UPSTREAM_DIR;
  if (localRef && fs.existsSync(path.join(localRef, "packages", "excalidraw"))) {
    console.log(`Copying Excalidraw v0.18.1 from ${localRef}...`);
    fs.cpSync(localRef, excalidrawDir, {
      recursive: true,
      filter: (src) => !src.includes(`${path.sep}.git`),
    });
    return;
  }

  const tgzPath = path.join(upstreamRoot, "excalidraw-v0.18.1.tar.gz");
  console.log(`Downloading ${EXCALIDRAW_TARBALL_URL}...`);
  execFileSync("curl", ["-fsSL", "-o", tgzPath, EXCALIDRAW_TARBALL_URL], {
    stdio: "inherit",
  });
  execFileSync("tar", ["-xzf", tgzPath, "-C", upstreamRoot], {
    stdio: "inherit",
  });
  fs.rmSync(tgzPath, { force: true });

  if (!fs.existsSync(pkgMarker)) {
    throw new Error(`Failed to extract Excalidraw v0.18.1 into ${excalidrawDir}`);
  }
}

export async function buildOracleBundle() {
  ensureUpstream();
  fs.rmSync(generatedDir, { recursive: true, force: true });
  fs.mkdirSync(generatedDir, { recursive: true });

  const packagesDir = path.join(excalidrawDir, "packages");
  const nodeModulesDir = path.join(oracleRoot, "node_modules");

  await build({
    entryPoints: [entryFile],
    outdir: generatedDir,
    entryNames: "oracle-bundle",
    bundle: true,
    format: "esm",
    splitting: false,
    sourcemap: false,
    target: "es2020",
    publicPath: "/",
    assetNames: "assets/[name]-[hash]",
    nodePaths: [nodeModulesDir],
    alias: {
      "@excalidraw/excalidraw": path.join(packagesDir, "excalidraw"),
      "@excalidraw/math": path.join(packagesDir, "math"),
      "@excalidraw/utils": path.join(packagesDir, "utils"),
    },
    define: {
      "import.meta.env": JSON.stringify({
        MODE: "test",
        DEV: false,
        PROD: true,
        PKG_NAME: "@excalidraw/excalidraw",
        PKG_VERSION: "0.18.1",
      }),
      "process.env.NODE_ENV": JSON.stringify("test"),
    },
    loader: {
      ".woff2": "file",
      ".css": "empty",
      ".scss": "empty",
    },
  });

  // Also expose HTML host page for headless Chrome
  const html = `<!DOCTYPE html>
<html>
<head>
  <meta charset="utf-8" />
  <title>mi_draw Excalidraw v0.18.1 Oracle</title>
  <script>
    window.EXCALIDRAW_ASSET_PATH = "/";
    window.EXCALIDRAW_EXPORT_SOURCE = "https://excalidraw.com";
  </script>
</head>
<body>
  <script type="module" src="/oracle-bundle.js"></script>
</body>
</html>
`;
  fs.writeFileSync(path.join(generatedDir, "index.html"), html, "utf8");
  console.log(`Built oracle bundle in ${generatedDir}`);
}

if (import.meta.url === `file://${process.argv[1]}`) {
  buildOracleBundle().catch((err) => {
    console.error(err);
    process.exit(1);
  });
}
