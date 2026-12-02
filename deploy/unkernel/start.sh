#!/bin/sh
# Run by unkernel-worker (as root) when it boots the VM's web kernel. It
# forwards /vm/<vm>/http/* to port 80, with X-Forwarded-Prefix set, so the
# app's links and redirects stay under that prefix.
cd /data/app/laravel-sh || exit 1
PORT=80 setsid ./artisan serve </dev/null >/data/web/serve.log 2>&1 &
setsid ./artisan queue:work </dev/null >/data/web/queue.log 2>&1 &

# Ready once something listens on port 80 (0050 in /proc/net/tcp, state 0A).
i=0
until grep -q ':0050 00000000:0000 0A' /proc/net/tcp; do
  i=$((i + 1))
  [ "$i" -le 200 ] || { echo "artisan serve did not start"; cat /data/web/serve.log; exit 1; }
  sleep 0.05
done
echo "Laravel Bash is up"
