import { bindings, defineConfig, exports } from "cf/config";

/**
 * laravel-sh.leostera.dev: Laravel Bash running in Alpine Linux, on the Linux
 * kernel compiled to WebAssembly (unkernel), inside a Durable Object.
 *
 * The VM Durable Object is unkernel-worker's (vendor/unkernel-worker). Only its
 * class is used: this Worker's own entrypoint exposes nothing of it but the
 * guest's HTTP server, plus a token-gated POST /_provision.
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
      // The guest is an interpreted aarch64 CPU: booting it and provisioning take real CPU time.
      limits: { cpuMs: 300000 },
      exports: {
        VM: exports.durableObject({ storage: "sqlite" }),
      },
      env: {
        // unkernel-worker tells a run that died across a deploy apart from one that died on its own.
        VERSION: bindings.versionMetadata(),
      },
      observability: { enabled: true, logs: { enabled: true, invocationLogs: true, persist: true } },
    },
  };
});
