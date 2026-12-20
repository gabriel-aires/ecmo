# frozen_string_literal: true

require_relative 'converge'

module Ecmo
  # Only controlled messages cross the process boundary. SSH errors may contain secrets.
  module Worker
    def self.call(request)
      report { Converge.call(request) }
    end

    def self.report
      yield
    rescue Problem => e
      { error: e.message }
    rescue Net::SSH::HostKeyError
      { error: 'Host key missing or changed. Verify it independently before reconnecting.' }
    rescue Net::SSH::AuthenticationFailed
      { error: 'Key refused. Check User, IdentityFile and your SSH agent.' }
    rescue Timeout::Error, Net::SSH::Timeout, Net::SSH::ConnectionTimeout
      { error: 'SSH timed out. Inspect the host to check the actual state.' }
    rescue Net::SSH::Disconnect
      { error: 'SSH disconnected. Inspect the host to check the actual state.' }
    rescue StandardError, SystemExit
      { error: 'Request failed. Check the SSH alias and connection, then inspect again.' }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  channel = $stdout.dup
  $stdout.reopen(File::NULL, 'w')
  Itamae.logger = Logger.new(File::NULL)
  channel.puts JSON.generate(Ecmo::Worker.call(JSON.parse($stdin.read, symbolize_names: true)))
end
