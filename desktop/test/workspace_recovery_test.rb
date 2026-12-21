# frozen_string_literal: true

require 'minitest/autorun'
require_relative '../ui/workspace'

class WorkspaceRecoveryTest < Minitest::Test
  class Unavailable
    def request(_request)
      raise 'sensitive exception'
    end
  end

  def setup
    @dir = Dir.mktmpdir
    @previous = ENV.fetch('ECMO_SSH_CONFIG', nil)
    ENV['ECMO_SSH_CONFIG'] = File.join(@dir, 'config')
    File.write(ENV.fetch('ECMO_SSH_CONFIG'), "Host oak cedar # notes\n Host *.test !ignored\n host=ash\n")
    @store = Ecmo::Store.new(File.join(@dir, 'state'))
    @workspace = Ecmo::Workspace.new(store: @store, client: Unavailable.new)
  end

  def teardown
    ENV['ECMO_SSH_CONFIG'] = @previous
    @workspace.close
    FileUtils.remove_entry(@dir)
  end

  def test_empty_workspace_and_alias_discovery
    assert_equal %w[ash cedar oak], @workspace.hosts
    refute @workspace.enabled?(:inspect)
    refute @workspace.poll
    assert_nil @workspace.start(:apply)
    assert_nil @workspace.save_parameters('{}')
    assert_nil @workspace.trust
    assert_nil @workspace.revoke
    assert_nil @workspace.add_host
    assert_nil @workspace.choose('missing.rb')
  end

  def test_failed_worker_returns_control_and_hides_exception
    @workspace.select_host('oak')
    @workspace.start(:inspect).join
    refute @workspace.enabled?(:inspect)
    assert_nil @workspace.toggle_pin
    assert_nil @workspace.close_repository
    assert_nil @workspace.create(@dir, 'bad')
    assert_nil @workspace.open_repository(@dir)
    assert @workspace.poll
    assert_match(/Worker stopped/, @workspace.message)
    assert_equal 'Failed', @workspace.events.first.status
    refute_includes @workspace.events.first.message, 'sensitive'
    assert @workspace.enabled?(:inspect)
    refute @workspace.enabled?(:apply)
  end

  def test_missing_checkout_on_relaunch
    @store.remember(File.join(@dir, 'gone'), 'oak')
    @workspace = Ecmo::Workspace.new(store: @store)
    assert_nil @workspace.repository
    assert_equal 'oak', @workspace.host
    assert_match(/Cannot open/, @workspace.message)
    assert @workspace.enabled?(:inspect)
  end

  def test_unavailable_history_does_not_repeat_an_action
    @workspace.select_host('oak')
    @workspace.start(:inspect).join
    def @store.record(**)
      raise Sequel::Error
    end
    assert @workspace.poll
    assert_match(/Activity could not be saved/, @workspace.message)
    refute @workspace.poll
  end
end
