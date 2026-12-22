# frozen_string_literal: true

require 'socket'
require 'io/wait'
require 'timeout'
require 'tmpdir'
require_relative '../../ui/workspace'

# A local TCP relay lets the lab drop the worker's actual SSH transport.
# A second, direct connection checks when the guarded write has landed.
abort 'Run only in the disposable guest lab' unless ENV['ECMO_DISPOSABLE_LAB'] == 'yes'
host = ARGV.first
abort 'Expected the BSD lab profile' unless %w[openbsd freebsd].include?(host)
$stdout.sync = true

def step(workspace, action)
  thread = workspace.start(action)
  raise "Disabled #{action}" unless thread

  thread.join
  workspace.poll
  puts workspace.message
  raise 'Unexpected failure' unless workspace.identity
end

def interrupt(workspace, direct, dir)
  TCPServer.open('127.0.0.1', 0) do |server|
    port = server.addr[1]
    profile = File.read(direct)
    known = File.join(File.dirname(direct), 'known')
    relay_key = File.join(dir, 'relay.known')
    File.write(relay_key, File.read(known).sub(']:23223 ', "]:#{port} "))
    ENV['ECMO_SSH_CONFIG'] = File.join(dir, 'relay.config')
    File.write(ENV.fetch('ECMO_SSH_CONFIG'), profile.sub('Port 23223', "Port #{port}").sub(known, relay_key))
    # Bind Inspect, Preview and Apply to the very same relay destination.
    %i[inspect preview apply].each do |action|
      thread = workspace.start(action)
      raise "Disabled #{action}" unless thread

      relay(server, thread, action, direct, workspace.host)
      thread.join
      workspace.poll
      puts workspace.message
      raise 'Unexpected result' unless (action == :apply) == workspace.identity.nil?
    end
  ensure
    ENV['ECMO_SSH_CONFIG'] = direct
  end
end

def relay(server, worker, action, direct, host)
  raise 'Worker did not connect' unless server.wait_readable(15)

  client = server.accept
  TCPSocket.open('127.0.0.1', 23_223) do |guest|
    copies = [forward(client, guest), forward(guest, client)]
    action == :apply ? await_write(worker, direct, host) : worker.join
  ensure
    [client, guest].each { |socket| disconnect(socket) }
    copies.each(&:join)
  end
ensure
  client&.close
end

def forward(from, to)
  Thread.new do
    IO.copy_stream(from, to)
  rescue IOError, SystemCallError
    # Expected when the relay is severed mid-command.
  end
end

def disconnect(socket)
  socket.shutdown
rescue Errno::ENOTCONN
  # The worker already closed its end.
end

def await_write(worker, direct, host)
  Timeout.timeout(100) do
    loop do
      break if system('ssh', '-F', direct, host, 'test -f ecmo-network-once')
      raise 'Apply ended before interruption' unless worker.alive?

      sleep 1
    end
  end
end

def create_fixture(workspace, path)
  Dir.mkdir(path)
  workspace.create(path, workspace.host)
  file = "hosts/#{workspace.host}/default.rb"
  File.write(File.join(path, file), <<~RECIPE)
    execute 'echo once >>ecmo-network-once && sleep 30' do
      not_if 'test -f ecmo-network-once'
    end
  RECIPE
  Ecmo::Git.run(path, 'add', '--', file)
  Ecmo::Git.run(path, '-c', 'user.name=Lab', '-c', 'user.email=lab@localhost', 'commit', '-m', 'Network lab')
  workspace.open_repository(path)
  workspace.trust
end

Dir.mktmpdir('ecmo-network-') do |dir|
  ENV['ECMO_DATA_DIR'] = File.join(dir, 'state')
  direct = ENV.fetch('ECMO_SSH_CONFIG')
  abort 'Expected a fresh lab' unless system('ssh', '-F', direct, host,
                                             'test ! -e ecmo-network-once && test ! -L ecmo-network-once')
  workspace = Ecmo::Workspace.new(host)
  create_fixture(workspace, File.join(dir, 'infra'))
  interrupt(workspace, direct, dir)
  raise 'Missing interruption guidance' unless workspace.message.include?('Check host state')
  raise 'Retained Apply' unless workspace.available_actions == [:inspect] && workspace.events.first.status == 'Failed'

  workspace.close
  workspace = Ecmo::Workspace.new
  raise 'Restart restored Apply' unless workspace.available_actions == [:inspect]

  step(workspace, :inspect)
  step(workspace, :preview)
  raise 'Guarded command would repeat' unless workspace.changes.empty? && !workspace.enabled?(:apply)
  raise 'Unexpected write count' unless system('ssh', '-F', direct, host, 'test "$(cat ecmo-network-once)" = once')
ensure
  workspace&.close
end
