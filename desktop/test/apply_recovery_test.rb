# frozen_string_literal: true

require 'minitest/autorun'
require_relative '../ui/workspace'

class ApplyRecoveryTest < Minitest::Test
  class Client
    attr_reader :requests

    def initialize
      @requests = []
    end

    def request(payload)
      requests << payload.fetch(:action)
      { identity: { target: 'test' }, changes: ['directory'], plan: 'temporary' }
    end
  end

  def setup
    @dir = Dir.mktmpdir
    @path = File.join(@dir, 'infra')
    Dir.mkdir(@path)
    @previous = ENV.fetch('ECMO_DATA_DIR', nil)
    ENV['ECMO_DATA_DIR'] = File.join(@dir, 'state')
    @store = Ecmo::Store.new
    @client = Client.new
    @workspace = Ecmo::Workspace.new('cedar', store: @store, client: @client)
    @workspace.create(@path, 'cedar')
  end

  def teardown
    @workspace.close
    ENV['ECMO_DATA_DIR'] = @previous
    FileUtils.remove_entry(@dir)
  end

  def finish(action)
    @workspace.start(action).join
    assert @workspace.poll
  end

  def test_restart_after_lost_reply_shows_unconfirmed_apply_without_replay
    @workspace.trust
    finish(:inspect)
    finish(:preview)
    @workspace.start(:apply).join
    @workspace.close # deliberately lose the reply before polling
    @workspace = Ecmo::Workspace.new(client: @client)
    assert_equal Ecmo::Store::UNCONFIRMED, @workspace.message
    assert_equal ['Apply', 'default.rb'], @workspace.events.first[1..2]
    assert_equal [:inspect], @workspace.available_actions
    refute @workspace.poll
    finish(:inspect)
    finish(:preview)
    finish(:apply)
    assert_equal 2, @client.requests.count('apply')
    assert_match(/Applied/, @workspace.events.first.last)
    assert_equal Ecmo::Store::UNCONFIRMED, @workspace.events[3].last
  end

  def test_no_apply_when_activity_cannot_be_started
    @workspace.trust
    finish(:inspect)
    finish(:preview)
    def @store.record(**) = raise(Sequel::Error)

    assert_nil @workspace.start(:apply)
    assert_match(/Nothing started/, @workspace.message)
    assert_equal [:inspect], @workspace.available_actions
    assert_equal 2, @client.requests.size
    refute @workspace.poll
  end

  def test_database_failure_after_dispatch_preserves_uncertainty
    @workspace.trust
    finish(:inspect)
    finish(:preview)
    def @store.finish_apply(*) = raise(Sequel::Error)

    finish(:apply)
    assert_match(/Activity could not be saved/, @workspace.message)
    assert_equal Ecmo::Store::UNCONFIRMED, @store.history(@path, 'cedar').first.last
    refute @workspace.enabled?(:apply)
  end
end
