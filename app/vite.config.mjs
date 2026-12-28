import react from "@vitejs/plugin-react";
import { copyFileSync, existsSync, mkdirSync, readdirSync } from "fs";
import path from "path";
import { fileURLToPath } from "url";
import { defineConfig } from "vite";
import { moduleAnalyzerPlugin, resumeStdinPlugin } from "./assets/custom-vite-plugins.mjs";

const isProd = process.env.NODE_ENV === "production";
const isDev = process.env.NODE_ENV === "development";
const __dirname = path.dirname(fileURLToPath(import.meta.url));
const devHost = process.env.OPERATELY_DEV_HOST;
const portOffset = Number.parseInt(process.env.PORT_OFFSET || "4000", 10);
const phoenixPort = portOffset;
const viteClientPort = portOffset + 5;

const remoteDevServer = devHost
  ? {
      hmr: {
        host: devHost,
        clientPort: viteClientPort,
      },
      cors: {
        origin: [`http://${devHost}:${phoenixPort}`, `http://localhost:${phoenixPort}`, `http://127.0.0.1:${phoenixPort}`],
      },
      allowedHosts: [devHost, "localhost", "127.0.0.1"],
    }
  : {
      hmr: true,
    };

// Plugin to copy static assets from assets/static to build output
const copyStaticAssetsPlugin = () => ({
  name: "copy-static-assets",
  writeBundle() {
    const staticDir = path.resolve(__dirname, "assets/static");
    const outDir = path.resolve(__dirname, "priv/static");

    if (existsSync(staticDir)) {
      mkdirSync(outDir, { recursive: true });

      readdirSync(staticDir).forEach((file) => {
        const src = path.join(staticDir, file);
        const dest = path.join(outDir, file);
        copyFileSync(src, dest);
        console.log(`Copied ${file} to build output`);
      });
    }
  },
});

export default defineConfig({
  plugins: [resumeStdinPlugin, moduleAnalyzerPlugin, react(), copyStaticAssetsPlugin()],

  root: __dirname,

  build: {
    outDir: "priv/static",
    emptyOutDir: true,
    minify: isProd,
    sourcemap: isProd && process.env.MIX_ENV !== "test" ? "inline" : isDev,
    target: "es2020",
    manifest: true,
    rolldownOptions: {
      output: {
        codeSplitting: {
          // Keep vendor assets cacheable without pulling lazy dependencies into the app entry.
          groups: [{ name: "vendor", test: /node_modules/, entriesAware: true }],
        },
      },
      input: {
        app: path.resolve(__dirname, "assets/js/app.tsx"),
      },
    },
  },

  resolve: {
    dedupe: ["react", "react-dom", "react-router", "i18next", "react-i18next"],

    alias: [
      { find: /^@\/ee\/(.*)$/, replacement: path.resolve(__dirname, "ee/assets/js/$1") },
      { find: /^@\/(.*)$/, replacement: path.resolve(__dirname, "assets/js/$1") },
      { find: /^turboui$/, replacement: path.resolve(__dirname, "../turboui/src") },
    ],
  },

  // Vite has built-in watch mode via the dev server
  server: {
    watch: {
      usePolling: false,
      // Scope exclusions to this root. Imported TurboUI sources live outside it.
      ignored: ["_build", "deps", "lib", "priv", "test", "testreports", "tmp", "ee/lib", "ee/test"].map((dir) =>
        path.resolve(__dirname, dir),
      ),
    },
    ...remoteDevServer,
    port: 4005,
    host: "0.0.0.0",
  },
});
