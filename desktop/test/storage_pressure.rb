# frozen_string_literal: true

require 'tmpdir'
require_relative '../ui/workspace'

# Only run on a dedicated, size-limited mount in a disposable Linux guest.
mount = '/mnt/ecmo-test'
abort 'Requires a disposable, dedicated 2 MiB tmpfs' unless
  ENV['ECMO_DISPOSABLE_LAB'] == 'yes' && File.read('/proc/mounts').lines.any? do |line|
    _, path, type, options = line.split
    path == mount && type == 'tmpfs' && options.split(',').include?('size=2048k')
  end

class RecordingClient
  attr_reader :requests

  def initialize
    @requests = []
  end

  def request(payload)
    requests << payload.fetch(:action)
    { identity: { target: 'fixture' }, changes: ['directory'], plan: 'temporary' }
  end
end

def finish(workspace, action)
  workspace.start(action).join
  raise 'No worker result' unless workspace.poll
end

def exhaust_space(path)
  File.open(path, 'wx') { |file| file.write('x' * (3 * 1024 * 1024)) }
  raise 'Expected a full mount'
rescue Errno::ENOSPC
  puts 'Confirmed ENOSPC on isolated volume'
end

Dir.mktmpdir('ecmo-', mount) do |state|
  ENV['ECMO_DATA_DIR'] = state
  client = RecordingClient.new
  Dir.mktmpdir('checkout-') do |repo|
    workspace = Ecmo::Workspace.new('cedar', client: client)
    workspace.create(repo, 'cedar')
    workspace.trust
    finish(workspace, :inspect)
    finish(workspace, :preview)
    filler = File.join(state, 'filler')
    exhaust_space(filler)
    raise 'Apply dispatched on full disk' if workspace.start(:apply) || client.requests.include?('apply')
    raise 'Preview retained' unless workspace.available_actions == [:inspect]

    puts workspace.message
    File.unlink(filler)
    workspace.close
    Sequel.sqlite(File.join(state, 'desktop.sqlite3')) do |db|
      raise 'Damaged database' unless db.fetch('PRAGMA integrity_check').first.values.first == 'ok'
    end
    workspace = Ecmo::Workspace.new(client: client)
    raise 'Trust lost' unless workspace.trusted?

    finish(workspace, :inspect)
    finish(workspace, :preview)
    finish(workspace, :apply)
    raise 'Incorrect delivery count' unless client.requests.count('apply') == 1

    puts 'Integrity, trust and one fresh Apply confirmed'
  ensure
    workspace&.close
  end
end
