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

Live at <https://laravel-sh.leostera.dev>.

[unkernel](https://github.com/pithings/unkernel) is the Linux kernel compiled
to WebAssembly. The Worker in `sites/laravel-sh.leostera.dev` bundles it with
an Alpine Linux root file system that already holds Laravel Bash, its
packages (bash, findutils, jq, sqlite, ucspi-tcp6) and a migrated, seeded
database. One Durable Object boots that Linux on its first request (about
1 s), its init starts `artisan serve` on port 80 and the queue worker, and
every request is forwarded to port 80. Bash Stack and Laravel Bash run
unmodified: real bash, `tcpserver`, FIFOs and `sqlite3`, on an aarch64 guest
emulated in wasm in workerd.

```sh
cd sites/laravel-sh.leostera.dev
npm install
npm run dev      # builds the kernel and the image, then cf dev
npm run deploy   # the same build, then cf deploy
```

`image/build.sh` builds the image in an arm64 Alpine container (Docker or
OrbStack), so the database is migrated with the binaries that will serve it.

The root is a tmpfs over the read-only image, so whatever visitors register
lasts until the Durable Object is evicted, then the seeded database comes
back. The live SSE list is off there (`BROADCAST_CONNECTION=none`): an open
SSE connection would hold the guest's only request turn.

## Disclaimer

Bash Stack says it is "riddled with security issues". We built a framework on
it. Do not run this in production. Do not run this.
