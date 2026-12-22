# frozen_string_literal: true

# Opt-in. A read-only guard is allowed to outlive the client's SSH deadline.
require 'tmpdir'
require_relative '../ui/workspace'

host = ARGV.first
abort 'Use one disposable SSH alias and ECMO_DISPOSABLE_LAB=yes' unless
  ENV['ECMO_DISPOSABLE_LAB'] == 'yes' && ARGV.size == 1 && Ecmo::Git.portable_name?(host)

def run_step(workspace, action)
  workspace.start(action).join
  raise 'Missing reply' unless workspace.poll

  puts workspace.message
end

Dir.mktmpdir('ecmo-stall-') do |dir|
  ENV['ECMO_DATA_DIR'] = File.join(dir, 'state')
  path = File.join(dir, 'infra')
  Dir.mkdir(path)
  workspace = Ecmo::Workspace.new(host)
  workspace.create(path, host)
  entry = "hosts/#{host}/default.rb"
  File.write(File.join(path, entry), <<~RECIPE)
    execute 'true' do
      not_if 'sleep 180'
    end
  RECIPE
  Ecmo::Git.run(path, 'add', '--', entry)
  Ecmo::Git.run(path, '-c', 'user.name=Lab', '-c', 'user.email=lab@localhost', 'commit', '-m', 'Stalled guard')
  workspace.open_repository(path)
  workspace.trust
  run_step(workspace, :inspect)
  started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
  run_step(workspace, :preview)
  elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC) - started
  raise 'Expected SSH deadline' unless elapsed.between?(115, 140) && workspace.events.first.status == 'Failed'
  raise 'Missing cleanup path' unless workspace.message.match?(%r{SSH timed out.*?/tmp/ecmo\.[0-9a-f]{32}})
  raise 'Preview survived interruption' unless workspace.available_actions == [:inspect]

  run_step(workspace, :inspect)
  raise 'Fresh inspection failed' unless workspace.enabled?(:preview) && !workspace.enabled?(:apply)

  puts "Recovered after #{elapsed.round(1)} seconds with no applicable plan"
ensure
  workspace&.close
end
