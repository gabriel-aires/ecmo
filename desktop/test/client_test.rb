# frozen_string_literal: true

require 'minitest/autorun'
require_relative '../engine/client'

class ClientTest < Minitest::Test
  def test_stalled_worker_is_reaped_even_when_stdout_is_closed
    %w[open closed].each do |state|
      result, pid = Timeout.timeout(8) { exchange("STDOUT.close if '#{state}' == 'closed'; sleep 60") }
      assert_match(/Worker timed out/, result.fetch(:error))
      assert_raises(Errno::ECHILD) { Process.wait(pid, Process::WNOHANG) }
    end
  end

  def test_nonzero_exit_discards_an_apparently_successful_reply
    error = assert_raises(RuntimeError) { exchange(%q(puts '{"changes":[]}'; exit 1)) }
    assert_equal 'Worker stopped', error.message
  end

  private

  def exchange(source)
    client = Ecmo::Client.new(deadline: 1)
    Open3.popen2(RbConfig.ruby, '-e', "STDIN.read\n#{source}") do |input, output, child|
      result = client.send(:exchange, input, output, child, { action: 'inspect' })
      [result, child.pid]
    end
  end
end
