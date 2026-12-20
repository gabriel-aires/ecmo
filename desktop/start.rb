# frozen_string_literal: true

require_relative 'ui/workspace'

if ARGV == ['--check']
  require_relative 'engine/converge'
  require 'rouge'
  require 'libui'
  require 'ed25519'
  require 'bcrypt_pbkdf'
  Dir.mktmpdir('ecmo-check-') do |dir|
    Ecmo::Store.new(File.join(dir, 'state')).close
    repo = File.join(dir, 'infra')
    Dir.mkdir(repo)
    Ecmo::Scaffold.create(repo, ['sample'])
  end
  puts 'ECMO Desktop runtime, Git, starter files and SQLite OK'
  exit
end

require_relative 'ui/libui'
workspace = Ecmo::Workspace.new(ARGV.shift.to_s)
begin
  Ecmo::Window.new(workspace).launch
ensure
  workspace.close
end
