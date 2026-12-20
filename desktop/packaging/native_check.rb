# frozen_string_literal: true

require_relative '../engine/converge'
require 'sqlite3'
require 'ed25519'
require 'bcrypt_pbkdf'
require 'libui'

# Check the dynamic libraries on the actual target without opening a display.
abort 'Unexpected native toolkit' unless File.file?(LibUI.ffi_lib)
SQLite3::Database.new(':memory:') do |db|
  abort 'SQLite check failed' unless db.get_first_value('SELECT 42') == 42
end
puts "Loaded #{File.basename(LibUI.ffi_lib)} and SQLite #{SQLite3::SQLITE_VERSION} on #{RUBY_PLATFORM}"
