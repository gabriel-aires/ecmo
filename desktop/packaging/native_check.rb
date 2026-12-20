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

require_relative '../engine/scaffold'

Dir.mktmpdir('ecmo native ') do |dir|
  repo = Ecmo::Scaffold.create(dir, %w[cedar birch])
  repo.materialize('cedar', 'default.rb') do |entry, nodes|
    abort 'Recipe bytes changed' unless File.binread(entry) == repo.files.fetch('hosts/cedar/default.rb').b
    abort 'Node bytes changed' unless File.binread(nodes.fetch(0)) == repo.parameters('cedar').b
  end
  repo.save_parameters('cedar', "{}\n")
  abort 'Draft bytes changed' unless File.binread(File.join(dir, 'hosts/cedar/node.json')) == "{}\n"
end
