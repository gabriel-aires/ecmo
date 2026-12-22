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

  def test_bsd_readings_distinguish_cache_and_omit_systemd
    %w[OpenBSD:8.0 FreeBSD:15.2-RELEASE FreeBSD:15.2-RELEASE-p1].each do |version|
      os = version.tr(':', ' ')
      data = Ecmo::Health.parse(SAMPLE.sub('ubuntu 24.04', os).sub('running', 'unavailable'))
      assert_equal os, data[:os]
      assert_nil data[:system]
      assert_equal '768 of 1024 MiB (incl. cache)', data[:ram_detail]
    end
  end

  def test_invalid_readings_are_rejected
    ['FreeBSD 15.2-CURRENT', 'OpenBSD 8.0;id', 'Linux 5.0'].each do |os|
      assert_raises(Ecmo::Problem) { Ecmo::Health.parse(SAMPLE.sub('ubuntu 24.04', os)) }
    end
    ['-1', 'NaN', '1' * 20, ''].each do |value|
      assert_raises(Ecmo::Problem) { Ecmo::Health.parse(SAMPLE.sub('3660', value)) }
    end
    assert_raises(Ecmo::Problem) { Ecmo::Health.parse("OpenBSD 8.0\n2\n12") }
    assert_raises(Ecmo::Problem) { Ecmo::Health.parse(SAMPLE.sub('262144', '1 2')) }
  end

  def test_openbsd_uses_escaped_bsd_stat_for_existing_files
    remote = Specinfra::Backend::Base.new
    def remote.os_info = { family: 'openbsd', release: '8.0' }

    backend = Ecmo::RecipeRunner::Backend.new(remote: remote)
    assert_equal 'stat -f%Su my\\ file', backend.get_command(:get_file_owner_user, 'my file')
    assert_equal 'stat -f%Sg my\\ file', backend.get_command(:get_file_owner_group, 'my file')
    assert_includes backend.get_command(:get_file_mode, 'a'), '%Mp%Lp'
    assert_equal remote.command.get(:get_file_size, 'a'), backend.get_command(:get_file_size, 'a')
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
