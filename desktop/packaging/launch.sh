#!/bin/sh
set -eu
# Resolve the Homebrew link to its versioned installation.
launcher=$(readlink -f -- "$0")
base=$(CDPATH='' cd -- "$(dirname -- "$launcher")" && pwd -P)
unset RUBYOPT RUBYLIB BUNDLE_GEMFILE BUNDLE_BIN_PATH BUNDLE_PATH
export GEM_HOME="$base/gems" GEM_PATH="$base/gems"
exec "$base/runtime/bin/ruby" "$base/start.rb" "$@"
