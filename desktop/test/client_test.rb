# frozen_string_literal: true

require 'minitest/autorun'
require 'io/wait'
require_relative '../engine/client'

class ClientTest < Minitest::Test
  def test_stalled_worker_is_reaped_even_when_stdout_is_closed
    %w[open closed].each do |state|
      result, pid = Timeout.timeout(8) { exchange("STDOUT.close if '#{state}' == 'closed'; sleep 60") }
      assert_match(/Worker timed out/, result.fetch(:error))
      assert_raises(Errno::ECHILD) { Process.wait(pid, Process::WNOHANG) }
    end
  end

  def test_continuous_output_is_stopped_without_waiting_for_eof
    reply, pid = Timeout.timeout(8) { exchange("loop { print 'x' * 16_384 }") }
    assert_match(/exceeded/, reply.fetch(:error))
    assert_raises(Errno::ECHILD) { Process.wait(pid, Process::WNOHANG) }
  end

  def test_accepts_a_complete_inspection
    reply, = exchange(%q(puts '{"identity":{"target":"host","key":"fingerprint"},"health":{}}'))
    assert_equal 'host', reply.dig(:identity, :target)
  end

  def test_missing_or_invalid_json_is_not_displayed
    ['exit 0', 'puts "private data"', 'puts "[]"', 'puts "{}"'].each do |source|
      reply, = exchange(source)
      assert_match(/unreadable/, reply.fetch(:error))
      refute_includes reply.to_s, 'private data'
    end
  end

  def test_nonzero_exit_discards_an_apparently_successful_reply
    error = assert_raises(RuntimeError) { exchange(%q(puts '{"changes":[]}'; exit 1)) }
    assert_equal 'Worker stopped', error.message
  end

  private

  def exchange(source)
    client = Ecmo::Client.new(deadline: 1)
    # Measure the pipe exchange independently of interpreter startup under load.
    script = "STDOUT.sync = true\nputs :ready\nSTDIN.read\n#{source}"
    Open3.popen2(RbConfig.ruby, '--disable-gems', '-e', script) do |input, output, child|
      unless output.wait_readable(5) && output.gets == "ready\n"
        input.close
        raise 'Child failed to initialize'
      end

      result = client.send(:exchange, input, output, child, { action: 'inspect' })
      [result, child.pid]
    end
  end
end
