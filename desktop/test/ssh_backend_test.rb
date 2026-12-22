# frozen_string_literal: true

require 'minitest/autorun'
require_relative '../engine/connection'

class SshBackendTest < Minitest::Test
  # Supply only the channel callbacks used by the pinned Specinfra version.
  class Session
    attr_accessor :reply, :stdout, :stderr
    attr_reader :closed, :logger

    def open_channel
      yield self
    end

    def exec(_command)
      yield self, true
    end

    def on_request(event)
      yield self, Net::SSH::Buffer.from(:long, reply.last) if reply && event == reply.first
    end

    def on_data
      yield self, stdout if stdout
    end

    def on_extended_data
      yield self, 1, stderr if stderr
    end

    def shutdown!
      @closed = true
    end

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

  def test_output_budget_is_per_command_and_shared_across_streams
    @session.reply = ['exit-status', 0]
    @session.stdout = 'a' * (Ecmo::SshBackend::MAX_OUTPUT_BYTES - 2)
    @session.stderr = 'é'
    2.times { assert @backend.run_command('check').success? }
    refute @session.closed
    @session.stderr = 'private data'
    error = assert_raises(Ecmo::Problem) { @backend.run_command('check') }
    assert @session.closed
    refute_includes error.message, 'private data'
  end

  def test_replacing_log_handlers_cannot_remove_the_limit
    logged = []
    @backend.stdout_handler = ->(chunk) { logged << [:out, chunk] }
    @backend.stderr_handler = ->(chunk) { logged << [:err, chunk] }
    @session.reply = ['exit-status', 0]
    @session.stdout = 'ok'
    @session.stderr = 'warning'
    @backend.run_command('first')
    @session.stderr = 'x' * Ecmo::SshBackend::MAX_OUTPUT_BYTES
    assert_raises(Ecmo::Problem) { @backend.run_command('second') }
    assert_equal [[:out, 'ok'], [:err, 'warning'], [:out, 'ok']], logged
    assert @session.closed
  end

  def test_uploads_go_straight_to_the_requested_destination
    scp = @backend.get_config(:scp)
    def scp.upload!(*args) = args

    destination = '/tmp/ecmo.example/work/123.4'
    assert_equal ['source', destination, {}], @backend.send_file('source', destination)
    assert_equal ['tree', destination, { recursive: true }], @backend.send_directory('tree', destination)
  end
end
