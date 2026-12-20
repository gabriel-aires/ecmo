#!/bin/sh
set -eu
umask 077
PATH=/usr/bin:/bin
export PATH
unset RUBYOPT RUBYLIB RUBYGEMS_GEMDEPS LIBUIDIR BUNDLE_GEMFILE BUNDLE_BIN_PATH BUNDLE_PATH
base=$(CDPATH='' cd "$(dirname "$0")/../Resources" && pwd -P)
export GEM_HOME="$base/gems" GEM_PATH="$base/gems"
exec "$base/runtime/bin/ruby" "$base/start.rb" "$@"
