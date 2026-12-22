# frozen_string_literal: true

require 'tmpdir'
require_relative '../../ui/workspace'
require_relative '../../engine/connection'

os = { 'openbsd' => 'OpenBSD 8.0', 'freebsd' => 'FreeBSD 15.2-RELEASE' }.fetch(ARGV.fetch(0))
abort 'Only run inside the disposable VM lab' unless ENV['ECMO_DISPOSABLE_LAB'] == 'yes' && ENV['ECMO_SSH_CONFIG']
$stdout.sync = true

def step(workspace, action)
  thread = workspace.start(action)
  raise "Disabled #{action}" unless thread

  thread.join
  workspace.poll
  puts "#{workspace.host} · #{workspace.recipe} · #{action} · #{workspace.message}"
  raise 'Action failed' unless workspace.identity
end

def converge(workspace)
  step(workspace, :preview)
  step(workspace, :apply)
  step(workspace, :preview)
  raise 'Expected an empty second preview' unless workspace.changes.empty? && !workspace.enabled?(:apply)
end

def check_guest(workspace, command)
  Ecmo::Connection.new(workspace.host).open do |remote, target, key|
    raise 'Guest changed' unless workspace.identity == { target: target, key: key }
    raise 'Guest verification failed' unless remote.run_command(command).success?
  end
end

Dir.mktmpdir('ecmo-bsd-') do |dir|
  ENV['ECMO_DATA_DIR'] = File.join(dir, 'state')
  path = File.join(dir, 'infra')
  Dir.mkdir(path)
  workspace = Ecmo::Workspace.new(ARGV.first)
  begin
    workspace.create(path, workspace.host)
    workspace.trust
    step(workspace, :inspect)
    raise 'Wrong guest' unless workspace.health[:os] == os
    raise 'Missing inventory' unless workspace.health.values_at(:memory, :disk).all? { |n| n.between?(1, 100) }

    converge(workspace)
    check_guest(workspace, 'test ! -e ecmo-staging && chmod 750 ecmo-backups')
    converge(workspace)
    workspace.choose('staging.rb')
    converge(workspace)
    check_guest(workspace, <<~SH)
      set -e
      test "$(cat ecmo-host.txt)" = "Managed host: #{workspace.host}"
      test "$(stat -f %Mp%Lp ecmo-host.txt)" = 0600
      test "$(stat -f %Mp%Lp ecmo-backups)" = 0700
      test "$(stat -f %Mp%Lp ecmo-staging)" = 0700
      test -z "$(find /tmp -name 'ecmo.*' -user deploy -print)"
    SH
  ensure
    workspace.close
  end
end
