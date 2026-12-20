#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
mkdir -p vendor/ruby
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
curl -fsSL --proto '=https' https://cache.ruby-lang.org/pub/ruby/4.0/ruby-4.0.9.tar.gz -o "$tmp/ruby.tar.gz"
expected=c35350682ff050b79702d57ade4516e7336063f510155d19fb2fb5b3f3909511
if command -v sha256sum >/dev/null; then
  echo "$expected  $tmp/ruby.tar.gz" | sha256sum -c -
else
  echo "$expected  $tmp/ruby.tar.gz" | shasum -a 256 -c -
fi
tar -xzf "$tmp/ruby.tar.gz" --strip-components=1 -C vendor/ruby ruby-4.0.9/BSDL ruby-4.0.9/COPYING ruby-4.0.9/LEGAL
