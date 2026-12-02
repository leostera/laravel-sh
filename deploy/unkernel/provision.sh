#!/bin/sh
# Installs Laravel Bash in an unkernel-worker VM: Alpine Linux on the Linux
# kernel compiled to WebAssembly, inside a Durable Object. Run it as the VM's
# user, through POST /run/<vm>; the disk, and so all of this, persists.
# Then GET /vm/<vm>/http/ serves the app.
set -eu
APP=/data/app/laravel-sh

# The guest's apk does not trust the CDN's certificate chain. Packages are
# signed, so plain HTTP loses nothing.
sudo sed -i 's#https://#http://#' /etc/apk/repositories
grep -q community /etc/apk/repositories ||
  echo http://dl-cdn.alpinelinux.org/alpine/v3.24/community | sudo tee -a /etc/apk/repositories >/dev/null
sudo apk update -q
sudo apk add -q bash coreutils findutils jq sqlite git ucspi-tcp6

sudo mkdir -p /data/app /data/web
sudo chown user:user /data/app /data/web
if [ -d "$APP/.git" ]; then
  git -C "$APP" pull -q --ff-only
else
  git clone -q https://github.com/leostera/laravel-sh "$APP"
fi

cd "$APP"
[ -f .env ] || { cp .env.example .env && ./artisan key:generate >/dev/null; }
if [ -f database/database.sqlite ]; then ./artisan migrate; else ./artisan migrate --seed; fi

# The Durable Object runs /data/web/start.sh when it boots the web kernel.
cp deploy/unkernel/start.sh /data/web/start.sh
chmod 755 /data/web/start.sh
echo provisioned
