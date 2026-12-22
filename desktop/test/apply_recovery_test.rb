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

  def test_history_and_feedback_agree_when_a_preview_finds_no_changes
    @workspace.trust
    finish(:inspect)
    assert_equal 'Verified', @workspace.events.first.status
    def @client.request(_request)
      { identity: { target: 'user@cedar:22' }, changes: [] }
    end
    finish(:preview)
    assert_equal 'No changes', @workspace.events.first.status
    assert_equal 'No changes needed.', @workspace.message
    assert_equal @workspace.message, @workspace.events.first.message
    refute @workspace.enabled?(:apply)
  end

  def test_a_failed_apply_clears_the_inspection_and_the_plan
    @workspace.trust
    finish(:inspect)
    finish(:preview)
    def @client.request(_request)
      { error: 'Connection lost.', plan: 'stale', changes: ['file'] }
    end
    finish(:apply)
    assert_equal 'Connection lost. Check host state before retrying.', @workspace.message
    assert_equal 'Failed', @workspace.events.first.status
    assert_equal @workspace.message, @workspace.events.first.message
    assert_nil @workspace.identity
    assert_nil @workspace.changes
    assert_equal [:inspect], @workspace.available_actions
    assert_nil @workspace.start(:apply)
  end

  def test_restart_after_lost_reply_shows_unconfirmed_apply_without_replay
    @workspace.trust
    finish(:inspect)
    finish(:preview)
    @workspace.start(:apply).join
    assert_equal Ecmo::Store::UNCONFIRMED, @workspace.events.first.message
    @workspace.close # deliberately lose the reply before polling
    @workspace = Ecmo::Workspace.new(client: @client)
    assert_equal Ecmo::Store::UNCONFIRMED, @workspace.message
    assert_equal 'Unconfirmed', @workspace.events.first.status
    assert_nil @workspace.events.first.duration_ms
    assert_equal ['Apply', 'default.rb'], @workspace.events.first.values.values_at(:action, :recipe)
    assert_equal [:inspect], @workspace.available_actions
    refute @workspace.poll
    finish(:inspect)
    finish(:preview)
    finish(:apply)
    assert_equal 2, @client.requests.count('apply')
    assert_match(/Applied/, @workspace.events.first.message)
    assert_equal %w[Applied Planned Verified Unconfirmed], @workspace.events.first(4).map(&:status)
    assert_operator @workspace.events.first.duration_ms, :>=, 0
    assert_equal Ecmo::Store::UNCONFIRMED, @workspace.events[3].message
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

  def test_full_sqlite_database_stops_dispatch_and_recovers_without_losing_trust
    @workspace.trust
    finish(:inspect)
    finish(:preview)
    db = @store.instance_variable_get(:@db)
    db.run('PRAGMA max_page_count = 1') # SQLite clamps this to the current size
    error = assert_raises(Sequel::DatabaseError) do
      100.times do
        @store.record(path: @path, host: 'cedar', action: 'Apply', recipe: 'default.rb',
                      revision: @workspace.repository.revision, message: Ecmo::Store::UNCONFIRMED)
      end
    end
    assert_instance_of SQLite3::FullException, error.wrapped_exception
    assert_nil @workspace.start(:apply)
    assert_equal %w[inspect preview], @client.requests
    assert_equal [:inspect], @workspace.available_actions
    assert_equal 'ok', db.fetch('PRAGMA integrity_check').first.values.first
    @workspace.close
    @workspace = Ecmo::Workspace.new(client: @client)
    assert @workspace.trusted?
    finish(:inspect)
    finish(:preview)
    finish(:apply)
    assert_equal 1, @client.requests.count('apply')
  end

  def test_abrupt_exit_after_dispatch_leaves_one_unconfirmed_entry
    @workspace.trust
    @workspace.close
    program = <<~RUBY
      require_relative 'ui/workspace'
      client = Object.new
      def client.request(payload)
        exit! 42 if payload.fetch(:action) == 'apply'
        { identity: { target: 'test' }, changes: ['directory'], plan: 'temporary' }
      end
      ui = Ecmo::Workspace.new(client: client)
      %i[inspect preview apply].each do |action|
        ui.start(action).join
        ui.poll
      end
    RUBY
    _, status = Open3.capture2(RbConfig.ruby, '-e', program, chdir: File.expand_path('..', __dir__))
    assert_equal 42, status.exitstatus
    @workspace = Ecmo::Workspace.new(client: @client)
    assert_equal Ecmo::Store::UNCONFIRMED, @workspace.message
    assert_equal 'Unconfirmed', @workspace.events.first.status
    assert_nil @workspace.events.first.duration_ms
    assert_equal(%w[Apply Preview Inspect], @workspace.events.map(&:action))
    assert_equal [:inspect], @workspace.available_actions
    assert_empty @client.requests
  end

  def test_database_failure_after_dispatch_preserves_uncertainty
    @workspace.trust
    finish(:inspect)
    finish(:preview)
    def @store.finish_apply(*) = raise(Sequel::Error)

    finish(:apply)
    assert_match(/Activity could not be saved/, @workspace.message)
    assert_equal Ecmo::Store::UNCONFIRMED, @store.history(@path, 'cedar').first.message
    assert_equal Ecmo::Store::UNCONFIRMED, @workspace.events.first.message
    refute @workspace.enabled?(:apply)
  end
end
