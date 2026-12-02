// The public face of the VM: every request goes to the guest's HTTP server
// (Laravel Bash's `artisan serve`, on port 80), except POST /_provision, which
// installs the app on the VM's disk and needs RUN_TOKEN.
import { VM } from "../vendor/unkernel-worker/src/index.ts";

export { VM };

/** What VM.selftest (POST /run/<vm> in unkernel-worker) answers, as far as this Worker reads it. */
interface RunResult {
  failed?: string;
  error?: string;
  results?: { cmd: string; code: number; ms: number; out: string }[];
  bootMs?: number;
  synced?: boolean;
}

interface Env {
  RUN_TOKEN?: string;
}

/** The VM class's namespace: cloudflare.config.ts exports it, and ctx.exports is its loopback binding. */
function vms(ctx: ExecutionContext): DurableObjectNamespace<VM> {
  return (ctx as unknown as { exports: { VM: DurableObjectNamespace<VM> } }).exports.VM;
}

/** One VM for the site. unkernel-worker keeps the disk of /run/<id> and /vm/<id>/http on the object run-<id>. */
const APP = "laravel";

const PROVISION = [
  "cd /tmp && rm -rf laravel-sh-main && wget -qO- https://codeload.github.com/leostera/laravel-sh/tar.gz/refs/heads/main | tar xz && sh laravel-sh-main/deploy/unkernel/provision.sh 2>&1 | tail -n 5",
  // Live updates hold the VM busy for as long as the guest's SSE connection stays open, so they stay off here.
  "cd /data/app/laravel-sh && sed -i '/^BROADCAST_CONNECTION=/d; /^APP_URL=/d' .env && printf 'BROADCAST_CONNECTION=none\\nAPP_URL=https://laravel-sh.leostera.dev\\n' >> .env && grep -E '^(APP_URL|BROADCAST_CONNECTION)=' .env",
];

export default {
  async fetch(req: Request, env: Env, ctx: ExecutionContext): Promise<Response> {
    const url = new URL(req.url);
    const ns = vms(ctx);
    const vm = ns.get(ns.idFromName(`run-${APP}`));

    if (url.pathname === "/_provision") {
      if (req.method !== "POST") return new Response("POST only\n", { status: 405 });
      if (!env.RUN_TOKEN || !(await sameSecret(req.headers.get("authorization") ?? "", `Bearer ${env.RUN_TOKEN}`))) {
        return new Response("unauthorized\n", { status: 401 });
      }
      const run = (await vm.selftest(PROVISION, 96, 900)) as unknown as RunResult;
      return Response.json({
        failed: run.failed,
        error: run.error,
        results: run.results?.map(({ code, ms, out }) => ({ code, ms, out })),
        bootMs: run.bootMs,
        synced: run.synced,
      });
    }

    // The guest sees the VM's prefix in X-Forwarded-Prefix; the public sees the root.
    const headers = new Headers(req.headers);
    headers.delete("authorization");
    headers.set("x-public-prefix", "/");
    const inner = new Request(`https://${url.host}/vm/${APP}/http${url.pathname}${url.search}`, {
      method: req.method,
      headers,
      body: req.method === "GET" || req.method === "HEAD" ? null : req.body,
      redirect: "manual",
    });
    return vm.fetch(inner);
  },
} satisfies ExportedHandler<Env>;

async function sameSecret(a: string, b: string): Promise<boolean> {
  const enc = new TextEncoder();
  const [x, y] = await Promise.all([crypto.subtle.digest("SHA-256", enc.encode(a)), crypto.subtle.digest("SHA-256", enc.encode(b))]);
  return crypto.subtle.timingSafeEqual(x, y);
}
