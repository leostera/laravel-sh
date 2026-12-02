#!/bin/sh
# The container half of build.sh: an arm64 Alpine container, so the stage
# can be chrooted into to prepare the app with the binaries that will run it.
set -eu
# What Bash Stack and Laravel Bash need beyond busybox. No coreutils: it pulls
# in OpenSSL's libcrypto (4.4 MiB). busybox covers the rest, and
# rootfs/usr/local/bin/realpath adds the --relative-to Bash Stack uses.
PACKAGES="alpine-baselayout busybox musl bash findutils jq sqlite ucspi-tcp6"
COMPRESS=${COMPRESS:-}  # the kernel reads zstd only, which this mkfs.erofs lacks: none

apk add -q --no-cache erofs-utils

stage=/stage
mkdir -p $stage/etc/apk
cp -a /etc/apk/keys $stage/etc/apk/
cp /etc/apk/repositories $stage/etc/apk/
apk add -q --root $stage --initdb --no-cache --no-scripts $PACKAGES
chroot $stage /bin/busybox --install -s
rm -rf $stage/etc/apk $stage/lib/apk $stage/usr/lib/bash $stage/usr/share/man $stage/usr/share/doc $stage/usr/share/apk
cp -a /image/rootfs/. $stage/

# The app, migrated, seeded and warmed in the stage itself.
mkdir -p $stage/srv
cp -a /app $stage/srv/laravel-sh
mount -t proc proc $stage/proc
mount --rbind /dev $stage/dev
chroot $stage /bin/sh -eu -c '
  cd /srv/laravel-sh
  sed -e "s/^BROADCAST_CONNECTION=.*/BROADCAST_CONNECTION=none/" \
    -e "s#^APP_URL=.*#APP_URL=https://laravel-sh.leostera.dev#" .env.example > .env
  ./artisan key:generate >/dev/null
  ./artisan migrate --seed >/dev/null
  for path in / /about /up /oops /nope /static/app.css /static/../.env; do
    printf "GET %s HTTP/1.1\r\nHost: localhost\r\n\r\n" "$path" |
      PROJECT_ROOT=$PWD CORE_SH=$PWD/vendor/bashstack/core.sh CONFIG_SH=$PWD/bootstrap/bashstack.sh \
        bash vendor/bashstack/core.sh 2>/dev/null | head -1 | sed "s#^#  warm $path: #"
  done
  rm -rf sessions/* storage/logs/*.log storage/framework/jobs
'
umount -l $stage/dev $stage/proc

mkfs.erofs --quiet ${COMPRESS:+-z"$COMPRESS"} -L kwroot /out/laravel-sh.erofs.bin $stage
