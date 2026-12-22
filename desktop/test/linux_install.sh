#!/bin/bash
# Integration check against the actual archive. Never install into the user's home.
set -euo pipefail
umask 077
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
export HOME="$tmp/home with spaces"
export ECMO_RELEASE_SIGNERS="$HOME/.ssh/ecmo-release-signers"
mkdir -p "$HOME/.ssh" "$HOME/.local/share/ecmo"
state="$HOME/.local/share/ecmo/desktop.sqlite3"
printf 'untouched' > "$state"
ssh-keygen -q -t ed25519 -N '' -f "$tmp/fixture"
printf 'ecmo-desktop %s\n' "$(cat "$tmp/fixture.pub")" > "$ECMO_RELEASE_SIGNERS"
link="$HOME/.local/bin/ecmo-desktop"
file=ecmo-libui-linux-x86_64.tar.gz

expect_failure() {
  if bash packaging/install-linux.sh "$@" >"$tmp/log" 2>&1; then
    echo "Unexpected installation success for $1" >&2
    exit 1
  fi
}

for version in 0.1.0 0.1.1; do
  ruby packaging/release.rb prepare linux "$version" dist "$tmp/$version" "$tmp/fixture"
  ruby packaging/release.rb verify linux "$version" "$tmp/$version"
done
expect_failure 0.1.1 "$tmp/0.1.0"
[[ ! -e $link ]]
bash packaging/install-linux.sh 0.1.0 "$tmp/0.1.0"
first=$(readlink "$link")
expect_failure 0.1.0 "$tmp/0.1.0"
cp -r "$tmp/0.1.1" "$tmp/bad"
printf 'tampered' >> "$tmp/bad/$file"
expect_failure 0.1.1 "$tmp/bad"
grep -q 'Check the publisher' "$tmp/log"
mkdir -p "$tmp/broken/ecmo-libui"
printf '#!/bin/sh\nexit 1\n' > "$tmp/broken/ecmo-libui/ecmo"
chmod 700 "$tmp/broken/ecmo-libui/ecmo"
tar -czf "$tmp/broken/$file" -C "$tmp/broken" ecmo-libui
ruby packaging/signature.rb sign 0.1.1 "$tmp/broken/$file" "$tmp/fixture"
expect_failure 0.1.1 "$tmp/broken"
grep -q 'current launcher is unchanged' "$tmp/log"
[[ $(readlink "$link") == "$first" ]]
"$link" --check
bash packaging/install-linux.sh 0.1.1 "$tmp/0.1.1"
[[ $(readlink "$link") != "$first" && -x $first ]]
"$link" --check
expect_failure 0.1.0 "$tmp/0.1.0"
# Remove the old copy so the version check alone has to reject rollback.
mv "$HOME/.local/opt/ecmo-desktop/0.1.0" "$tmp/old"
expect_failure 0.1.0 "$tmp/0.1.0"
grep -q 'Refusing downgrade' "$tmp/log"
unlink "$link"
[[ $(cat "$state") == untouched ]]
printf 'other program' > "$link"
expect_failure 0.1.2 "$tmp/0.1.1"
[[ $(cat "$link") == 'other program' ]]
echo 'Signed Linux installation, upgrade, refusal and retained state checks passed.'
