# frozen_string_literal: true

require_relative '../ui/workspace'

# A disposable workstation, local state and a recording client only.
abort 'Use ECMO_DISPOSABLE_LAB=yes and prepare or verify' unless
  ENV['ECMO_DISPOSABLE_LAB'] == 'yes' && ARGV.size == 1 && %w[prepare verify].include?(ARGV.first)

root = File.expand_path('ecmo-restart-test', Dir.home)
ENV['ECMO_DATA_DIR'] = File.join(root, 'state')
marker = File.join(root, 'dispatched')

if ARGV.first == 'prepare'
  Dir.mkdir(root, 0o700)
  repo = File.join(root, 'repo')
  Dir.mkdir(repo)
  client = Object.new
  client.define_singleton_method(:request) do |payload|
    if payload.fetch(:action) == 'apply'
      File.write(marker, 'once', mode: 'wx')
      sleep 300
      raise 'Lab did not stop the guest'
    end
    { identity: { target: 'fixture' }, changes: ['directory'], plan: 'temporary' }
  end

  workspace = Ecmo::Workspace.new('cedar', client: client)
  workspace.create(repo, 'cedar')
  workspace.trust
  %i[inspect preview apply].each do |action|
    workspace.start(action).join
    workspace.poll
  end
  abort 'Stop the guest when the dispatch marker appears'
end

abort 'No dispatch marker' unless File.read(marker) == 'once'
client = Object.new
def client.request(*)
  abort 'Unexpected replay'
end
workspace = Ecmo::Workspace.new(client: client)
raise 'Unexpected actions' unless workspace.available_actions == [:inspect] && !workspace.busy
raise 'Wrong outcome' unless workspace.events.map(&:status) == %w[Unconfirmed Planned Verified]
raise 'Missing recovery message' unless workspace.message == Ecmo::Store::UNCONFIRMED
raise 'Approval lost' unless workspace.trusted?

workspace.close
Sequel.sqlite(File.join(ENV.fetch('ECMO_DATA_DIR'), 'desktop.sqlite3')) do |db|
  raise 'Database damaged' unless db.fetch('PRAGMA integrity_check').first.values.first == 'ok'
end
puts 'Unconfirmed Apply, no replay, trust retained and SQLite integrity OK'
