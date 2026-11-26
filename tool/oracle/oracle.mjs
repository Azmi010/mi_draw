import fs from "node:fs";
import http from "node:http";
import path from "node:path";
import { fileURLToPath } from "node:url";
import puppeteer from "puppeteer-core";
import { buildOracleBundle } from "./scripts/prepare.mjs";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const repoRoot = path.resolve(__dirname, "../..");
const generatedDir = path.join(__dirname, ".generated");

const MIME_MAP = {
  ".html": "text/html; charset=utf-8",
  ".js": "application/javascript; charset=utf-8",
  ".woff2": "font/woff2",
  ".json": "application/json; charset=utf-8",
};

function parseArgs(argv) {
  const args = {
    input: path.join(repoRoot, "test", "fixtures"),
    out: null,
    skipSvg: false,
    skipPng: false,
    rebuild: false,
  };

  for (let i = 0; i < argv.length; i++) {
    const arg = argv[i];
    if (arg === "--input" && argv[i + 1]) {
      args.input = path.resolve(argv[++i]);
    } else if (arg === "--out" && argv[i + 1]) {
      args.out = path.resolve(argv[++i]);
    } else if (arg === "--skip-svg") {
      args.skipSvg = true;
    } else if (arg === "--skip-png") {
      args.skipPng = true;
    } else if (arg === "--rebuild") {
      args.rebuild = true;
    } else if (arg === "--help" || arg === "-h") {
      console.log(
        `Usage: node tool/oracle/oracle.mjs [options]
  --input <path>   File or directory of .excalidraw files (default: test/fixtures)
  --out <path>     Output directory (default: <input-dir>/oracle)
  --skip-svg       Skip SVG generation
  --skip-png       Skip PNG generation
  --rebuild        Force rebuild of the Excalidraw v0.18.1 oracle bundle`,
      );
      process.exit(0);
    }
  }

  if (!args.out) {
    const baseDir = fs.existsSync(args.input) && fs.statSync(args.input).isFile()
      ? path.dirname(args.input)
      : args.input;
    args.out = path.join(baseDir, "oracle");
  }

  return args;
}

function findChromeExecutable() {
  const candidates = [
    process.env.PUPPETEER_EXECUTABLE_PATH,
    process.env.CHROME_PATH,
    "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome",
    "/Applications/Chromium.app/Contents/MacOS/Chromium",
    "/usr/bin/google-chrome",
    "/usr/bin/chromium",
    "/usr/bin/chromium-browser",
  ].filter(Boolean);

  for (const candidate of candidates) {
    if (fs.existsSync(candidate)) {
      return candidate;
    }
  }
  throw new Error(
    "Chrome/Chromium executable not found. Set CHROME_PATH or PUPPETEER_EXECUTABLE_PATH.",
  );
}

function collectExcalidrawFiles(inputPath, outDir) {
  if (!fs.existsSync(inputPath)) {
    throw new Error(`Input path does not exist: ${inputPath}`);
  }
  const stat = fs.statSync(inputPath);
  if (stat.isFile()) {
    return [{ filePath: inputPath, relPath: path.basename(inputPath) }];
  }

  const results = [];
  const normalizedOut = path.resolve(outDir);

  function walk(dir) {
    for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
      const fullPath = path.join(dir, entry.name);
      if (path.resolve(fullPath) === normalizedOut) {
        continue;
      }
      if (entry.isDirectory()) {
        walk(fullPath);
      } else if (entry.isFile() && entry.name.endsWith(".excalidraw")) {
        results.push({
          filePath: fullPath,
          relPath: path.relative(inputPath, fullPath),
        });
      }
    }
  }

  walk(inputPath);
  results.sort((a, b) => a.relPath.localeCompare(b.relPath));
  return results;
}

function startStaticServer(rootDir) {
  return new Promise((resolve, reject) => {
    const server = http.createServer((req, res) => {
      const reqPath = (req.url || "/").split("?")[0];
      const safeRel = reqPath === "/" ? "index.html" : reqPath.replace(/^\/+/, "");
      const target = path.resolve(rootDir, safeRel);
      if (!target.startsWith(path.resolve(rootDir))) {
        res.writeHead(403);
        res.end("Forbidden");
        return;
      }
      if (!fs.existsSync(target) || fs.statSync(target).isDirectory()) {
        res.writeHead(404);
        res.end("Not found");
        return;
      }
      const ext = path.extname(target);
      res.writeHead(200, {
        "Content-Type": MIME_MAP[ext] || "application/octet-stream",
      });
      fs.createReadStream(target).pipe(res);
    });

    server.on("error", reject);
    server.listen(0, "127.0.0.1", () => {
      const addr = server.address();
      resolve({ server, port: addr.port });
    });
  });
}

async function main() {
  const args = parseArgs(process.argv.slice(2));
  const bundlePath = path.join(generatedDir, "oracle-bundle.js");
  if (args.rebuild || !fs.existsSync(bundlePath)) {
    await buildOracleBundle();
  }

  const files = collectExcalidrawFiles(args.input, args.out);
  if (files.length === 0) {
    console.warn(`No .excalidraw files found in ${args.input}`);
    process.exit(0);
  }

  fs.mkdirSync(args.out, { recursive: true });

  const executablePath = findChromeExecutable();
  const { server, port } = await startStaticServer(generatedDir);
  const browser = await puppeteer.launch({
    executablePath,
    headless: true,
    args: ["--no-sandbox", "--disable-setuid-sandbox"],
  });

  const summary = [];

  try {
    const page = await browser.newPage();
    await page.goto(`http://127.0.0.1:${port}/`, {
      waitUntil: "networkidle0",
    });
    await page.waitForFunction(() => Boolean(window.__EXCALIDRAW_ORACLE__));

    for (const { filePath, relPath } of files) {
      const rawJsonText = fs.readFileSync(filePath, "utf8");
      const result = await page.evaluate(
        async (jsonText, opts) => {
          return window.__EXCALIDRAW_ORACLE__.processScene(jsonText, opts);
        },
        rawJsonText,
        {
          includeSvg: !args.skipSvg,
          includePng: !args.skipPng,
        },
      );

      const baseName = relPath.replace(/\.excalidraw$/, "");
      const outBase = path.join(args.out, baseName);
      fs.mkdirSync(path.dirname(outBase), { recursive: true });

      const svgOutRel = result.svgText ? `${baseName}.svg` : null;
      const pngOutRel = result.pngDataUrl ? `${baseName}.png` : null;

      if (result.svgText) {
        fs.writeFileSync(`${outBase}.svg`, result.svgText, "utf8");
      }
      if (result.pngDataUrl) {
        const base64 = result.pngDataUrl.replace(/^data:image\/png;base64,/, "");
        fs.writeFileSync(`${outBase}.png`, Buffer.from(base64, "base64"));
      }

      const oraclePayload = {
        oracleVersion: result.oracleVersion,
        excalidrawVersion: result.excalidrawVersion,
        sourceFile: relPath,
        svgFile: svgOutRel,
        pngFile: pngOutRel,
        sceneBounds: result.sceneBounds,
        elementCount: result.elementCount,
        nonDeletedCount: result.nonDeletedCount,
        elements: result.elements,
      };

      fs.writeFileSync(
        `${outBase}.oracle.json`,
        JSON.stringify(oraclePayload, null, 2),
        "utf8",
      );

      summary.push({
        sourceFile: relPath,
        oracleJson: `${baseName}.oracle.json`,
        svgFile: svgOutRel,
        pngFile: pngOutRel,
        elementCount: result.elementCount,
        nonDeletedCount: result.nonDeletedCount,
      });

      console.log(
        `[oracle] ${relPath} -> ${result.nonDeletedCount}/${result.elementCount} elements`,
      );
    }

    fs.writeFileSync(
      path.join(args.out, "index.json"),
      JSON.stringify(
        {
          oracleVersion: 1,
          excalidrawVersion: "0.18.1",
          generatedAt: new Date().toISOString(),
          files: summary,
        },
        null,
        2,
      ),
      "utf8",
    );
  } finally {
    await browser.close();
    server.close();
  }
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
