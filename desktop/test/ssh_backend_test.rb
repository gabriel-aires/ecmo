# frozen_string_literal: true

require 'minitest/autorun'
require_relative '../engine/connection'

class SshBackendTest < Minitest::Test
  # Supply only the channel callbacks used by the pinned Specinfra version.
  class Session
    attr_accessor :reply
    attr_reader :logger

    def open_channel
      yield self
    end

    def exec(_command)
      yield self, true
    end

    def on_request(event)
      yield self, Net::SSH::Buffer.from(:long, reply.last) if reply && event == reply.first
    end

    def on_data; end
    def on_extended_data; end
    def loop; end
  end

  def setup
    @session = Session.new
    @backend = Ecmo::SshBackend.new(@session, 'deploy', 'cedar')
  end

  def test_exit_status_is_required_even_for_commands_that_allow_failure
    @session.reply = ['exit-status', 0]
    assert @backend.run_command('true').success?
    @session.reply = ['exit-status', 1]
    assert_equal 1, @backend.run_command('false').exit_status
    @session.reply = nil
    assert_raises(Ecmo::Problem) { @backend.run_command('true') }
    @session.reply = ['exit-signal', 9]
    assert_raises(Ecmo::Problem) { @backend.run_command('true') }
  end

  def test_uploads_go_straight_to_the_requested_destination
    scp = @backend.get_config(:scp)
    def scp.upload!(*args) = args

    destination = '/tmp/ecmo.example/work/123.4'
    assert_equal ['source', destination, {}], @backend.send_file('source', destination)
    assert_equal ['tree', destination, { recursive: true }], @backend.send_directory('tree', destination)
  end
end
