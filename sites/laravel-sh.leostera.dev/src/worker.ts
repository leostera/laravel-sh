// laravel-sh.leostera.dev: one Durable Object boots Linux (unkernel, the kernel
// compiled to WebAssembly) on a root file system bundled into this Worker
// (dist/laravel-sh.erofs.bin, built by image/build.sh), where Laravel Bash's
// `artisan serve` listens on port 80. Every request is forwarded to it.
import { DurableObject } from "cloudflare:workers";
import kernelModule from "../vendor/unkernel-worker/src/unkernel.wasm";
import image from "../dist/laravel-sh.erofs.bin";
import { createKernelOn, type KernelInstance, type Platform } from "../vendor/unkernel-worker/unkernel/js/core/instance.ts";
import { BaseDisk, type DiskBase } from "../vendor/unkernel-worker/unkernel/js/core/block.ts";
import { coreDevices } from "../vendor/unkernel-worker/unkernel/js/core/devices.ts";
import { vclock } from "../vendor/unkernel-worker/unkernel/js/core/wasi.ts";

/** Guest RAM. The isolate has 128 MB, the kernel's wasm memory included. */
const MEMORY_MIB = 80;
/** How long a boot may take to bring the server up before the request fails. */
const BOOT_TIMEOUT_MS = 60_000;

// workerd's clocks only move at I/O, so the guest's monotonic clock would
// stand still while it runs. This makes each read move it on (unkernel-worker).
vclock.minStepMs = 0.05;

const platform: Platform = {
  defaultKernel: () => kernelModule as WebAssembly.Module,
  defaultMemoryMiB: () => MEMORY_MIB,
  devices: coreDevices,
};

/** The bundled image, read in place. */
class ImageBase implements DiskBase {
  readonly identity = "laravel-sh.erofs";
  readonly size: number;
  readonly #bytes: Uint8Array;
  constructor(bytes: ArrayBuffer) {
    this.#bytes = new Uint8Array(bytes);
    this.size = this.#bytes.length;
  }
  read(off: number, len: number): Uint8Array {
    const out = new Uint8Array(len);
    out.set(this.#bytes.subarray(off, Math.min(off + len, this.size)));
    return out;
  }
}

export class LaravelSh extends DurableObject {
  #vm: Promise<KernelInstance> | undefined;
  /** The guest is one suspended wasm stack: requests drive it one at a time. */
  #turn: Promise<unknown> = Promise.resolve();

  async fetch(req: Request): Promise<Response> {
    const prev = this.#turn;
    let done!: () => void;
    this.#turn = new Promise<void>((r) => (done = r));
    await prev.catch(() => {});
    try {
      const vm = await (this.#vm ??= this.#boot());
      return await forward(vm, req);
    } catch (e) {
      console.error(`request failed: ${(e as Error).stack ?? e}`);
      return new Response(`Laravel Bash is not answering: ${(e as Error).message ?? e}\n`, { status: 502 });
    } finally {
      done();
    }
  }

  async #boot(): Promise<KernelInstance> {
    const t0 = Date.now();
    const vm = (await createKernelOn(platform, {
      jit: false,
      memoryMiB: MEMORY_MIB,
      distro: new BaseDisk(new ImageBase(image)),
      onOutput: consoleLines(),
      log: (m: string) => console.log(`[kernel] ${m}`),
    })) as KernelInstance;
    vm.exited.then((r) => {
      console.log(`guest exited: ${JSON.stringify(r)}`);
      this.#vm = undefined;
    });
    await waitForPort(vm, 80, t0 + BOOT_TIMEOUT_MS);
    console.log(`booted and serving in ${Date.now() - t0} ms`);
    return vm;
  }
}

/** The guest console's bytes as log lines. */
function consoleLines(): (bytes: Uint8Array) => void {
  const decoder = new TextDecoder();
  let pending = "";
  return (bytes) => {
    const lines = (pending + decoder.decode(bytes, { stream: true })).split(/\r?\n/);
    pending = lines.pop() ?? "";
    for (const line of lines) if (line.trim()) console.log(line);
  };
}

/** Resolves once something accepts connections on PORT in the guest. */
async function waitForPort(vm: KernelInstance, port: number, deadline: number): Promise<void> {
  for (;;) {
    try {
      const socket = await vm.connect(port);
      await socket.close();
      return;
    } catch (e) {
      if (Date.now() > deadline) throw new Error(`nothing listens on port ${port}: ${(e as Error).message ?? e}`);
      await new Promise((r) => setTimeout(r, 100));
    }
  }
}

/** The request to the guest's port 80, and its whole response, before the next request's turn. */
async function forward(vm: KernelInstance, req: Request): Promise<Response> {
  const url = new URL(req.url);
  const headers = new Headers(req.headers);
  headers.set("x-forwarded-proto", url.protocol.replace(":", ""));
  headers.set("x-forwarded-host", url.host);
  headers.set("x-forwarded-for", req.headers.get("cf-connecting-ip") ?? "");
  const body = req.method === "GET" || req.method === "HEAD" ? undefined : await req.arrayBuffer();
  const res = await vm.fetch(`http://127.0.0.1${url.pathname}${url.search}`, { method: req.method, headers, body, redirect: "manual" });
  return new Response(await res.arrayBuffer(), { status: res.status, headers: res.headers });
}

export default {
  async fetch(req: Request, _env: unknown, ctx: ExecutionContext): Promise<Response> {
    const ns = (ctx as unknown as { exports: { LaravelSh: DurableObjectNamespace<LaravelSh> } }).exports.LaravelSh;
    return ns.getByName("laravel-sh").fetch(req);
  },
} satisfies ExportedHandler;
