#!/bin/bash
# Run this script from a trusted checkout, as the desktop user.
set -euo pipefail
umask 077
export PATH=/usr/bin:/bin
unset TAR_OPTIONS GZIP

fail() { printf 'ECMO installation stopped. %s\n' "$*" >&2; exit 1; }

[[ $EUID != 0 ]] || fail 'Run as your desktop user, without sudo.'
[[ $(uname -sm) == 'Linux x86_64' ]] || fail 'This package requires Linux x86-64.'
[[ $# == 2 && $1 =~ ^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$ ]] ||
  fail 'Usage: bash install-linux.sh VERSION DOWNLOAD_DIRECTORY'
[[ $HOME == /* && -d $HOME && -O $HOME ]] || fail 'Use a home directory owned by your account.'
[[ -x /usr/bin/git ]] || fail 'Install Git at /usr/bin/git first.'
version=$1
file=ecmo-libui-linux-x86_64.tar.gz
signers="$HOME/.ssh/ecmo-release-signers"
link="$HOME/.local/bin/ecmo-desktop"
root="$HOME/.local/opt/ecmo-desktop"
target="$root/$version"
for input in "$signers" "$2/$file" "$2/$file.sig"; do
  [[ -f $input && ! -L $input && -s $input ]] || fail "Missing regular file: $input"
done
[[ -O $signers && $(stat -c %a -- "$signers") =~ ^[46]00$ ]] ||
  fail 'Keep your independently verified allowed-signers file private (0600 or 0400).'

for dir in "$HOME" "$HOME/.ssh" "$HOME/.local" "$HOME/.local/bin" "$HOME/.local/opt" "$root"; do
  [[ -e $dir ]] || mkdir -- "$dir"
  [[ -d $dir && -O $dir && ! -L $dir ]] || fail "Expected a directory owned by you: $dir"
  mode=$(stat -c %a -- "$dir")
  (( (8#$mode & 0022) == 0 )) || fail "Group or other users can write to $dir"
done
exec 9<"$root"
flock -n 9 || fail 'Another installation is in progress.'
[[ $mode == 700 ]] ||
  fail 'Use a private installation directory (0700).'
installed=''
[[ ! -e $target && ! -L $target ]] || fail "Version $version already exists. Choose a new version."
if [[ -L $link ]]; then
  current=$(readlink -- "$link")
  [[ $current == "$root/"*"/ecmo" ]] || fail "Unrelated launcher at $link"
  installed=${current%/ecmo}
  installed=${installed##*/}
  [[ $current == "$root/$installed/ecmo" && $installed =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] ||
    fail "Unrecognized launcher at $link"
  [[ $(printf '%s\n' "$installed" "$version" | sort -V | tail -1) == "$version" ]] ||
    fail "Refusing downgrade from $installed to $version."
elif [[ -e $link ]]; then
  fail "Existing file at $link"
fi

# Verify a private copy. Extraction must use the bytes that OpenSSH checked.
stage=$(mktemp -d -- "$root/.install.XXXXXXXX")
trap 'rm -rf -- "$stage"' EXIT
cp -- "$2/$file" "$stage/archive"
cp -- "$2/$file.sig" "$stage/signature"
ssh-keygen -Y verify -f "$signers" -I ecmo-desktop -n "ecmo-desktop-v$version-$file" \
  -s "$stage/signature" < "$stage/archive" || fail 'Check the publisher, version and download.'
tar --no-same-owner --no-same-permissions -xzf "$stage/archive" -C "$stage" ecmo-libui
"$stage/ecmo-libui/ecmo" --check || fail 'Check Git, GTK 3 and the system libraries. The current launcher is unchanged.'
mv -Tn -- "$stage/ecmo-libui" "$target"
[[ ! -e $stage/ecmo-libui ]] || fail 'Version already installed.'
ln -s -- "$target/ecmo" "$stage/launcher"
if [[ -n $installed ]]; then
  mv -Tf -- "$stage/launcher" "$link"
else
  mv -Tn -- "$stage/launcher" "$link"
  [[ ! -L $stage/launcher ]] || fail 'Launcher path is occupied.'
fi
printf 'Installed ECMO Desktop %s. Launch with "%s".\n' "$version" "$link"
