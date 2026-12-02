import { defineConfig, exports } from "cf/config";

/**
 * laravel-sh.leostera.dev: Laravel Bash in a Durable Object. The Worker
 * bundles unkernel's kernel (Linux compiled to WebAssembly) and a root file
 * system with the app (image/build.sh); the Durable Object boots one and
 * forwards every request to the app's port 80.
 */
export default defineConfig(({ mode }) => {
  const local = mode === "development";
  return {
    accountId: "0f436d2aabf1f872be90b8dd9d5715e6",
    worker: {
      name: "laravel-sh-site",
      compatibilityDate: "2026-11-23",
      compatibilityFlags: ["nodejs_compat"],
      entrypoint: "./src/worker.ts",
      domains: local ? [] : ["laravel-sh.leostera.dev"],
      workersDev: false,
      previewUrls: false,
      // The guest's CPU is interpreted: a boot takes real CPU time.
      limits: { cpuMs: 300000 },
      exports: {
        LaravelSh: exports.durableObject({ storage: "sqlite" }),
        // The first deploy's Durable Object class, retired with its storage.
        VM: { type: "durable-object", state: "deleted" },
      },
      observability: { enabled: true, logs: { enabled: true, invocationLogs: true, persist: true } },
    },
  };
});
