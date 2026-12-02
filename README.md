# Laravel Bash

Laravel shipped [Laravel Go](https://laravel.com/go). This is the port nobody
asked for: Laravel, in Bash, on top of [Bash Stack](https://bashsta.cc).

It's a joke, but it runs: routing, Blade, Eloquent, validation, sessions, CSRF,
queues, mail, broadcasting, Artisan and feature tests, in about 1,600 lines of
Bash.

```sh
brew install ucspi-tcp coreutils findutils jq   # Bash Stack wants GNU tools and tcpserver
./artisan migrate --seed
./artisan serve          # http://127.0.0.1:8000
./artisan queue:work     # in another terminal, sends the welcome emails
./artisan test
```

## What it looks like

```sh
# routes/web.sh
Route::get / welcome::show
Route::name welcome

Route::post /users users::store
Route::get /users/{id} users::show

# handlers/users.sh
users::store() {
  validate 'name=required|max:255' 'email=required|email|unique:users,email'

  local user
  user=$(User::create name="$(request::input name)" email="$(request::input email)")
  Event::dispatch UserRegistered "$user"

  session::flash status "Welcome aboard!"
  redirect "$(route welcome)"
}

users::show() {
  view users.show user="$(User::find_or_fail "$1")"
}

# Eloquent's query builder is a pipeline
User::query | where email = taylor@laravel.com | latest | limit 5 | get
```

```html
<!-- resources/views/users/item.blade.html -->
@foreach($users as $user)
  <li><a href="/users/{{ $user->id }}">{{ $user->name }}</a></li>
@endforeach
```

## How it works

| Laravel | Laravel Bash |
| --- | --- |
| `public/index.php` | `pages/[[...uri]].sh`, a Bash Stack catch-all page every URL lands on |
| PHP-FPM | `tcpserver` forks Bash Stack's `core.sh` per connection; shared-nothing, like PHP |
| Router | `routes/*.sh`, matched with Bash regexes; named routes, method spoofing, fallback |
| Blade | Templates compile to Bash, cached in `storage/framework/views` |
| Eloquent | `sqlite3 -json`; SQL built and quoted by `jq`; the builder is a Unix pipeline |
| Validation | `validate 'field=rule\|rule'`: 422 JSON for APIs, flashed errors and `old()` for forms |
| Sessions, CSRF | Bash Stack sessions, plus a token and flash data; a bad token is a 419 |
| Queues | A file per job; a FIFO wakes `queue:work`, so it blocks instead of polling |
| Broadcasting | Bash Stack's FIFO pub/sub, streamed as Server-Sent Events to htmx |
| Ignition | A 500 page with the handler's stderr and `declare -f` of its source |
| Pest | `artisan test` pipes raw HTTP straight into `core.sh`; no server needed |

The framework lives in `vendor/laravel/framework/src/Illuminate/*.sh`. Bash
Stack is vendored unmodified in `vendor/bashstack` (MIT, by
[cgsdev0](https://github.com/cgsdev0/bash-stack)).

## Run it in a Durable Object

[unkernel](https://github.com/pithings/unkernel) is the Linux kernel compiled
to WebAssembly. [unkernel-worker](https://github.com/ivarvong/unkernel-worker)
runs it inside a Cloudflare Durable Object, with Alpine Linux on a disk stored
in the object's SQLite. Laravel Bash and Bash Stack run there unmodified: real
bash, `tcpserver`, FIFOs, `sqlite3` and `jq`, in an aarch64 guest emulated in
wasm in workerd.

```sh
# in a checkout of unkernel-worker, with its Worker running (cf dev or deployed)
URL=http://127.0.0.1:8787 RUN_TOKEN=... tools/run.sh laravel 96 \
  "cd /tmp && wget -qO- https://codeload.github.com/leostera/laravel-sh/tar.gz/refs/heads/main | tar xz && sh laravel-sh-main/deploy/unkernel/provision.sh"
open "$URL/vm/laravel/http/?v=<view key>"   # HMAC-SHA256(RUN_TOKEN, "http:laravel"), first 16 bytes, hex
```

The guest may only reach allowlisted hosts, which include codeload.github.com
but not raw.githubusercontent.com. On a fresh VM that command takes about 25 s.
`deploy/unkernel/provision.sh` installs the packages and the app on the VM's
disk, and `start.sh` starts `artisan serve` on port 80 and the queue worker
whenever the Durable Object boots the VM. The Worker proxies
`/vm/laravel/http/*` to port 80 with `X-Forwarded-Prefix` set, which `url`,
`route` and `redirect` honour. Under `cf dev` on an M-series Mac the VM boots
in about 1 s, a JSON route answers in about 0.5 s and the welcome page in
about 3 s. Registration, validation, CSRF, the queued welcome email and the
live SSE list all work.

One known problem: an open SSE connection keeps the VM busy after the browser
leaves, so `/run/laravel` answers "busy" until the Worker restarts.

## Disclaimer

Bash Stack says it is "riddled with security issues". We built a framework on
it. Do not run this in production. Do not run this.
