# frozen_string_literal: true

require 'minitest/autorun'
require_relative '../engine/client'
require_relative '../engine/worker'
require_relative '../engine/scaffold'

# Use real Itamae events. The fake transport only records commands and returns fixed readings.
class ConvergeTest < Minitest::Test
  class Remote
    attr_accessor :stdout_handler, :stderr_handler, :status
    attr_reader :commands

    Result = Data.define(:exit_status, :stdout, :stderr) do
      def success?
        exit_status.zero?
      end
    end

    def initialize
      @commands = []
      @status = 0
    end

    def run_command(command)
      commands << command
      Result.new(status, "ubuntu 24.04\n2\n100 25\n50 10\n3600\nrunning\n", '')
    end

    def open
      yield self, 'deploy@cedar:22', 'SHA256:lab'
    end
  end

  def setup
    @remote = Remote.new
    @tmp = Dir.mktmpdir
    @old_data = ENV.fetch('ECMO_DATA_DIR', nil)
    ENV['ECMO_DATA_DIR'] = File.join(@tmp, 'state')
    @file = File.join(@tmp, 'task.rb')
    @job = Ecmo::Converge.new(@remote, @file, [])
    @logger = Itamae.logger
    Itamae.logger = Logger.new(File::NULL)
  end

  def teardown
    ENV['ECMO_DATA_DIR'] = @old_data
    Itamae.logger = @logger
    FileUtils.remove_entry(@tmp)
  end

  def test_scratch_is_private_and_removed_even_when_ruby_fails
    File.write(@file, "raise 'sensitive'")
    error = assert_raises(Ecmo::Problem) { @job.preview([]) }
    assert_match(/Itamae failed/, error.message)
    refute_includes error.message, 'sensitive'
    command = @remote.commands.first
    assert_equal %w[mkdir -m 700 --], command.take(4)
    assert_match(%r{\A/tmp/ecmo\.[a-f0-9]{32}\z}, command.last)
    assert_equal ['rm', '-rf', '--', command.last], @remote.commands.last
  end

  def test_preview_compares_before_execution_and_hides_commands
    request = planned_request
    assert_raises(Ecmo::Problem) { perform(request.merge(plan: nil)) }
    assert_raises(Ecmo::Problem) { perform(request.merge(plan: 'different')) }
    refute_executed
    assert_equal ['execute'], perform(request)[:changes]
    assert_equal(1, @remote.commands.count { |command| command.to_s.include?('hidden') })
  end

  def test_revocation_during_repeated_preview_prevents_apply
    request = planned_request
    path = request[:repository][:path]
    after_preview do
      store = Ecmo::Store.new
      store.revoke(path)
      store.close
    end
    assert_match(/trust revoked/, assert_raises(Ecmo::Problem) { perform(request) }.message)
    refute_executed
  end

  def test_external_draft_during_repeated_preview_prevents_apply
    request = planned_request
    path = File.join(request[:repository][:path], 'hosts/cedar/node.json')
    after_preview { File.write(path, '{"changed":true}') }
    assert_match(/local node/, assert_raises(Ecmo::Problem) { perform(request) }.message)
    refute_executed
  end

  def test_dry_run_edits_are_discarded_before_apply
    request = planned_request(<<~RECIPE)
      File.write(__FILE__, "raise 'old snapshot reused'")
      execute 'echo hidden'
    RECIPE
    assert_equal ['execute'], perform(request)[:changes]
  end

  def test_unchanged_and_invalid_recipes
    File.write(@file, '# empty')
    assert_nil @job.preview([])[:plan]
    File.write(@file, '(')
    assert_match(/syntax/, assert_raises(Ecmo::Problem) { @job.preview([]) }.message)
    File.write(@file, "include_recipe 'missing.rb'")
    assert_match(/missing/, assert_raises(Ecmo::Problem) { @job.preview([]) }.message)
    File.write(@file, 'raise Timeout::Error')
    assert_raises(Timeout::Error) { @job.preview([]) }
  end

  def test_failed_scratch_creation_does_not_remove_an_unknown_directory
    @remote.status = 1
    assert_raises(Ecmo::Problem) { @job.preview([]) }
    assert_equal 1, @remote.commands.size
    assert_raises(Ecmo::Problem) { Ecmo::Health.read(@remote) }
  end

  def test_cleanup_failure_cannot_be_reported_as_a_success
    error = assert_raises(Ecmo::Problem) do
      Ecmo::RecipeRunner.open(@remote, preview: false) { @remote.status = 1 }
    end
    assert_match(/cleanup failed/, error.message)
    assert_equal @remote.commands.first.last, @remote.commands.last.last
  end

  def test_resource_events_only_expose_safe_paths
    handler = Ecmo::ChangeSet.new
    ['logs/report', 'echo secret'].each do |name|
      handler.event(:resource_started, resource_type: :file, resource_name: name, attributes: [1])
      handler.event(:resource_updated)
      handler.event(:resource_completed)
    end
    assert_equal(['logs/report', ''], handler.details.map { |row| row[:path] })
  end

  def test_disconnected_cleanup_reports_only_the_generated_path
    def @remote.run_command(command)
      raise Net::SSH::Disconnect, 'private details' if command.first == 'rm'
    end
    dir = '/tmp/ecmo.example'
    error = assert_raises(Ecmo::Problem) { Ecmo::RecipeRunner.clean_up(@remote, dir) }
    assert_includes error.message, dir
    refute_includes error.message, 'private details'
  end

  def test_worker_boundaries
    assert_equal 'Unknown action.', Ecmo::Client.new.request(action: 'unknown')[:error]
    assert_match(/SSH alias/, Ecmo::Worker.call(action: 'inspect', host: '-F')[:error])
    assert_match(/Request failed/, Ecmo::Worker.call(action: 'apply')[:error])
  end

  def test_apply_uses_the_inspected_destination_and_preview
    repo = approved_repo("execute 'echo hidden'")
    request = { host: 'cedar', action: 'inspect' }
    identity = Ecmo::Converge.call(request, connection: @remote).fetch(:identity)
    request.merge!(action: 'preview', recipe: 'default.rb', repository: repo.identity, identity: identity)
    preview = Ecmo::Converge.call(request, connection: @remote)
    request.merge!(action: 'apply', plan: preview.fetch(:plan))
    result = Ecmo::Converge.call(request, connection: @remote)
    assert_equal [{ kind: 'execute', path: '', operation: 'Run', facts: [] }], result[:details]
    refute result.key?(:plan)
    assert_equal(1, @remote.commands.count { |command| command.to_s.include?('hidden') })
  end

  def test_inspected_host_key_must_still_match
    repo = approved_repo
    request = { host: 'cedar', action: 'inspect' }
    inspected = Ecmo::Converge.call(request, connection: @remote)
    assert_equal 75, inspected[:health][:memory]
    request.merge!(action: 'preview', recipe: 'default.rb', repository: repo.identity, identity: inspected[:identity])
    assert_nil Ecmo::Converge.call(request, connection: @remote)[:plan]
    request[:identity][:key] = 'different'
    error = assert_raises(Ecmo::Problem) { Ecmo::Converge.call(request, connection: @remote) }
    assert_match(/host key changed/, error.message)
  end

  def test_plan_ignores_proc_addresses_but_binds_values
    signature = lambda do |mode|
      changes = Ecmo::ChangeSet.new
      changes.event(:attribute_changed, from: { mode: mode }, to: { mode: '700', block: proc {} })
      changes.event(:resource_started, resource_type: :file, resource_name: 'logs/report')
      changes.event(:resource_updated)
      changes.plan_for(['cedar'])
    end
    assert_equal signature.call('755'), signature.call('755')
    refute_equal signature.call('755'), signature.call('777')
  end

  private

  def perform(request)
    Ecmo::Converge.call(request, connection: @remote)
  end

  def planned_request(recipe = "execute 'echo hidden'")
    repo = approved_repo(recipe)
    identity = perform(host: 'cedar', action: 'inspect').fetch(:identity)
    request = { host: 'cedar', action: 'preview', recipe: 'default.rb', repository: repo.identity, identity: identity }
    plan = perform(request)
    assert_equal [{ kind: 'execute', path: '', operation: 'Run', facts: [] }], plan[:details]
    refute_nil plan[:plan]
    request.merge(action: 'apply', plan: plan[:plan])
  end

  def after_preview(&edit)
    @remote.define_singleton_method(:run_command) do |command|
      super(command).tap { edit.call if command.is_a?(Array) && command.first == 'rm' }
    end
  end

  def refute_executed
    refute(@remote.commands.any? { |command| command.to_s.include?('hidden') })
  end

  def approved_repo(recipe = nil)
    path = File.join(@tmp, 'repo')
    Dir.mkdir(path)
    Ecmo::Git.run(path, 'init', '--template=')
    Ecmo::Scaffold.add_host(path, 'cedar')
    File.write(File.join(path, 'hosts/cedar/default.rb'), recipe) if recipe
    Ecmo::Git.run(path, 'add', 'hosts')
    Ecmo::Git.run(path, '-c', 'user.name=Lab', '-c', 'user.email=lab@localhost', 'commit', '-m', 'test')
    repo = Ecmo::Repository.new(path)
    store = Ecmo::Store.new
    store.trust(repo)
    repo
  ensure
    store&.close
  end
end

class RecipeRunnerTest < Minitest::Test
  def setup
    @remote = ConvergeTest::Remote.new
  end

  def test_deadline_never_starts_another_command_on_the_busy_session
    commands_at_timeout = nil
    error = assert_raises(Ecmo::Connection::Deadline) do
      Ecmo::RecipeRunner.open(@remote, preview: true) do
        commands_at_timeout = @remote.commands.dup
        raise Ecmo::Connection::Deadline, 'private details'
      end
    end
    assert_equal commands_at_timeout, @remote.commands
    assert_includes error.message, @remote.commands.first.last
    refute_includes error.message, 'private details'
  end

  def test_deadline_during_cleanup_preserves_the_path_and_aborts_the_session
    def @remote.run_command(_command)
      raise Ecmo::Connection::Deadline, 'private details'
    end

    error = assert_raises(Ecmo::Connection::Deadline) do
      Ecmo::RecipeRunner.clean_up(@remote, '/tmp/ecmo.example')
    end
    assert_includes error.message, '/tmp/ecmo.example'
    refute_includes error.message, 'private details'
  end
end
