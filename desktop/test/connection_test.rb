# frozen_string_literal: true

require 'minitest/autorun'
require 'tempfile'
require_relative '../engine/worker'

class ConnectionTest < Minitest::Test
  Key = Data.define(:ssh_type, :to_blob)
  Session = Data.define(:host_keys)

  def test_only_verified_sha256_fingerprints_can_identify_a_session
    verifier = Ecmo::Connection::VerifiedKey.new
    key = Key.new('ssh-ed25519', 'fixture')
    args = { key: key, session: Session.new([key]) }
    refute verifier.verify(**args, fingerprint: 'invalid')
    assert_nil verifier.fingerprint
    assert verifier.verify(**args, fingerprint: 'SHA256:fixture')
    assert_equal 'SHA256:fixture', verifier.fingerprint
    unknown = []
    def unknown.host = 'cedar'

    assert_raises(Net::SSH::HostKeyUnknown) do
      verifier.verify(**args, session: Session.new(unknown), fingerprint: 'SHA256:unknown')
    end
    assert_nil verifier.fingerprint
  end

  def test_worker_errors_are_actionable_and_redacted
    errors = {
      Net::SSH::AuthenticationFailed => 'Key refused',
      Net::SSH::HostKeyUnknown => 'Host key missing',
      Net::SSH::Disconnect => 'disconnected',
      Net::SSH::ConnectionTimeout => 'timed out',
      Net::SSH::Timeout => 'timed out',
      Timeout::Error => 'timed out',
      RuntimeError => 'Request failed'
    }
    errors.each do |type, hint|
      result = Ecmo::Worker.report { raise type, 'sensitive details' }
      assert_includes result[:error], hint
      refute_includes result[:error], 'sensitive'
    end
  end
end
