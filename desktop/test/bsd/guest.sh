#!/usr/bin/env bash
# Run from desktop/ with the runtime bundle installed. No root, shared mounts or production SSH keys.
set -euo pipefail
umask 077
os=${1:?pass openbsd or freebsd}
desktop=$PWD
lab=$(mktemp -d)
cleanup() {
  if [[ $? != 0 && -f $lab/console.log ]]; then
    tail -c 1200 "$lab/console.log" | LC_ALL=C tr -cd '\11\12\40-\176' >&2
  fi
  if [[ -n ${pid:-} ]]; then
    kill "$pid" 2>/dev/null || true
    wait "$pid" || true
  fi
  rm -rf -- "$lab"
}
trap cleanup EXIT
cd "$lab"
ssh-keygen -q -t ed25519 -N '' -C lab -f client

download() {
  curl --fail --location --proto '=https' --retry 2 --silent --show-error -o "$1" "$2"
  printf '%s  %s\n' "$3" "$1" | sha256sum --check -
}

case "$os" in
  openbsd)
    download install.iso https://cdn.openbsd.org/pub/OpenBSD/8.0/amd64/install80.iso \
      bc85d747c6ee4354d14fbfeee38087500386a2e9d86fa7b5ab13d840d902aa33
    # Rebuild the boot CD with a serial console and the base system only.
    mkdir -p media/{8.0/amd64,etc}
    for file in base80.tgz bsd bsd.rd cdboot cdbr SHA256 INSTALL.amd64; do
      isoinfo -R -i install.iso -x "/8.0/amd64/$file" > "media/8.0/amd64/$file"
      test -s "media/8.0/amd64/$file"
    done
    printf 'set tty com0\nboot /8.0/amd64/bsd.rd\n' > media/etc/boot.conf
    genisoimage -quiet -R -D -N -d -iso-level 3 -b 8.0/amd64/cdbr \
      -no-emul-boot -boot-load-size 4 -o boot.iso media
    truncate -s 8G disk.raw
    boot=(-boot once=d)
    ;;
  freebsd)
    release=https://download.freebsd.org/releases/VM-IMAGES/15.2-RELEASE/amd64/Latest
    download disk.raw.xz "$release/FreeBSD-15.2-RELEASE-amd64-BASIC-CLOUDINIT-ufs.raw.xz" \
      0a163002c31149591c02e95eafa1c6ef72578f2f51cce79d466d321140669c0d
    xz -d disk.raw.xz
    mkdir seed
    echo 'instance-id: ecmo' > seed/meta-data
    cat >seed/user-data <<EOF
#!/bin/sh
set -eu
pw useradd deploy -m -s /bin/sh
install -d -o deploy -g deploy -m 700 /home/deploy/.ssh
echo '$(cat client.pub)' >/home/deploy/.ssh/authorized_keys
chown deploy:deploy /home/deploy/.ssh/authorized_keys
chmod 600 /home/deploy/.ssh/authorized_keys
ssh-keygen -q -t ed25519 -N '' -f /etc/ssh/ssh_host_ed25519_key
echo 'HostKey /etc/ssh/ssh_host_ed25519_key' >> /etc/ssh/sshd_config
cat /etc/ssh/ssh_host_ed25519_key.pub >/dev/ttyu0
EOF
    genisoimage -quiet -output boot.iso -volid cidata -joliet -rock seed
    boot=()
    ;;
  *) echo 'Expected openbsd or freebsd' >&2; exit 2 ;;
esac

cpu=(-cpu Nehalem)
if [[ -r /dev/kvm && -w /dev/kvm ]]; then cpu=(-accel kvm -cpu host); fi
echo "Booting $os with ${cpu[*]}"
touch console.log
qemu-system-x86_64 -m 1024 "${cpu[@]}" -smp 1 -display none -monitor none \
  -chardev socket,id=console,path=console.sock,server=on,wait=off,logfile=console.log \
  -serial chardev:console -device virtio-rng-pci -device virtio-net-pci,netdev=net0 \
  -netdev user,id=net0,restrict=on,hostfwd=tcp:127.0.0.1:23223-:22 \
  -drive file=disk.raw,if=virtio,format=raw "${boot[@]}" -cdrom boot.iso &
pid=$!
if [[ $os == openbsd ]]; then ruby "$desktop/test/bsd/install.rb"; fi

export ECMO_SSH_CONFIG="$lab/config"
cat >config <<EOF
Host $os
  HostName 127.0.0.1
  Port 23223
  User deploy
  IdentityFile "$lab/client"
  IdentitiesOnly yes
  UserKnownHostsFile "$lab/known"
  StrictHostKeyChecking yes
  BatchMode yes
EOF

# Trust only the guest's public key from the private console, never a network scan.
for _ in {1..240}; do
  kill -0 "$pid"
  awk '/^ssh-ed25519 / {print "[127.0.0.1]:23223",$1,$2; exit}' console.log >known
  if [[ -s known ]] && ssh -F config -o ConnectTimeout=3 "$os" true 2>ssh.log; then
    cd "$desktop"
    export ECMO_DISPOSABLE_LAB=yes
    bundle exec ruby test/bsd/journey.rb "$os"
    bundle exec ruby test/bsd/disconnect.rb "$os"
    exit 0
  fi
  sleep 2
done
echo 'Timed out waiting for verified SSH' >&2
if [[ -s ssh.log ]]; then tail -c 300 ssh.log | LC_ALL=C tr -cd '\11\12\40-\176' >&2; fi
exit 1
