# frozen_string_literal: true

require 'minitest/autorun'
require 'tempfile'
require_relative '../engine/converge'

class EngineTest < Minitest::Test
  SAMPLE = "ubuntu 24.04\n2\n1048576 262144\n2097152 1048576\n3660\nrunning\n"

  def test_capacity_and_uptime
    data = Ecmo::Health.parse(SAMPLE)
    assert_equal 75, data[:memory]
    assert_equal 50, data[:disk]
    assert_equal '1h 1m', data[:uptime]
    assert_equal '768 of 1024 MiB', data[:ram_detail]
  end

  def test_invalid_capacity_and_platform
    assert_raises(Ecmo::Problem) { Ecmo::Health.parse(SAMPLE.sub('ubuntu', 'other')) }
    assert_raises(Ecmo::Problem) { Ecmo::Health.parse(SAMPLE.sub('262144', '2621440')) }
  end

  def test_invalid_ssh_alias
    ['', 'dev@host', '-F', 'two words', "a\nb"].each do |name|
      assert_raises(Ecmo::Problem) { Ecmo::Connection.new(name) }
    end
  end

  def test_ssh_policy
    previous = ENV.fetch('ECMO_SSH_CONFIG', nil)
    Tempfile.create('ecmo-config') do |file|
      file.write(<<~CONFIG)
        Host admin
          User root
        Host jump
          User deploy
          ProxyJump gateway
        Host cedar
          User deploy
          ForwardAgent yes
          StrictHostKeyChecking no
      CONFIG
      file.flush
      ENV['ECMO_SSH_CONFIG'] = file.path
      %w[admin jump missing].each do |name|
        assert_raises(Ecmo::Problem) { Ecmo::Connection.new(name) }
      end
      options = Ecmo::Connection.new('cedar').instance_variable_get(:@options)
      assert_equal :always, options[:verify_host_key]
      assert_equal ['publickey'], options[:auth_methods]
      refute options[:forward_agent]
      refute options[:config]
    end
  ensure
    ENV['ECMO_SSH_CONFIG'] = previous
  end
end
