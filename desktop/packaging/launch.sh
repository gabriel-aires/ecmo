#!/bin/sh
set -eu
umask 077
PATH=/usr/bin:/bin
export PATH
# Resolve the Homebrew link to its versioned installation.
launcher=$(readlink -f -- "$0")
base=$(CDPATH='' cd -- "$(dirname -- "$launcher")" && pwd -P)
unset RUBYOPT RUBYLIB RUBYGEMS_GEMDEPS LIBUIDIR BUNDLE_GEMFILE BUNDLE_BIN_PATH BUNDLE_PATH
export GEM_HOME="$base/gems" GEM_PATH="$base/gems"
exec "$base/runtime/bin/ruby" "$base/start.rb" "$@"
