# frozen_string_literal: true

require 'minitest/autorun'
require_relative '../ui/workspace'
require_relative '../engine/converge'

class WorkspaceTest < Minitest::Test
  class Client
    attr_reader :requests

    def initialize
      @requests = []
    end

    def request(request)
      requests << request
      result = { identity: { target: "user@#{request[:host]}:22", key: 'example' }, health: {} }
      return result if request[:action] == 'inspect'

      result.merge(changes: ['directory'], plan: 'plan')
    end
  end

  def setup
    @tmp = Dir.mktmpdir
    @path = File.join(@tmp, 'infra with spaces')
    @data = File.join(@tmp, 'state')
    @client = Client.new
    @previous = ENV.values_at('ECMO_DATA_DIR', 'ECMO_SSH_CONFIG')
    ENV['ECMO_DATA_DIR'] = @data
    ENV['ECMO_SSH_CONFIG'] = File.join(@tmp, 'config')
    Dir.mkdir(@path)
    @workspace = Ecmo::Workspace.new('cedar', client: @client)
    @workspace.create(@path, 'cedar, birch')
    @repo = @workspace.repository
  end

  def teardown
    @workspace.close
    ENV['ECMO_DATA_DIR'], ENV['ECMO_SSH_CONFIG'] = @previous
    FileUtils.remove_entry(@tmp)
  end

  def test_scaffold_is_local_and_never_overwrites
    assert_equal %w[birch cedar], @repo.hosts
    assert_equal %w[default.rb backups.rb staging.rb], @repo.recipes('cedar')
    assert_equal [], @repo.recipes('unknown')
    assert_raises(Ecmo::Problem) { @workspace.create(@path, 'other') }
    assert_raises(Ecmo::Problem) { Ecmo::Scaffold.add_host(@path, '../invalid') }
    assert_raises(Ecmo::Problem) { Ecmo::Scaffold.add_host(@path, 'cedar') }
    assert_empty Ecmo::Git.run(@path, 'remote')
    assert_empty Ecmo::Git.run(@path, 'status', '--porcelain')
    @workspace.select_host('maple')
    @workspace.add_host
    assert_equal %w[backups.rb default.rb staging.rb], Dir.glob('*.rb', base: File.join(@path, 'hosts/maple')).sort
    params = JSON.parse(File.read(File.join(@path, 'hosts/maple/node.json')))
    assert_equal JSON.parse(@repo.parameters('cedar')).merge('host' => 'maple'), params
    assert_empty @workspace.recipes
  end

  def test_partial_starter_uses_only_the_minimal_host_even_with_uncommitted_files
    template = File.join(@path, 'roles/identity/templates/identity.erb')
    contents = File.read(template)
    File.unlink(template)
    commit
    File.write(template, contents)
    @workspace.open_repository(@path)
    @workspace.select_host('maple')
    @workspace.add_host
    dir = File.join(@path, 'hosts/maple')
    assert_equal %w[default.rb node.json], Dir.children(dir).sort
    params = JSON.parse(File.read(File.join(dir, 'node.json')))
    assert_empty params.fetch('roles')
    assert_empty params.fetch('tasks')
  end

  def test_no_worktree_code_or_unreviewed_paths_are_loaded
    file = File.join(@path, 'hosts/cedar/default.rb')
    File.write(file, "raise 'dirty'\n")
    @workspace.trust
    checked = Ecmo::Converge.reviewed(@repo.identity)
    checked.materialize('cedar', 'default.rb') do |entry, nodes|
      assert_equal @repo.files['hosts/cedar/default.rb'], File.read(entry)
      assert_equal 'cedar', JSON.parse(File.read(nodes.first))['host']
      refute File.exist?(File.join(File.dirname(entry), '../../.git'))
    end
    assert_raises(Ecmo::Problem) { checked.materialize('cedar', '../birch/default.rb') }
    assert_raises(Ecmo::Problem) { checked.materialize('../cedar', 'default.rb') }
  end

  def test_new_commit_and_revocation_fail_closed
    refute @workspace.enabled?(:preview)
    assert_raises(Ecmo::Problem) { Ecmo::Converge.reviewed(@repo.identity) }
    @workspace.trust
    assert @workspace.trusted?
    @workspace.revoke
    assert_raises(Ecmo::Problem) { Ecmo::Converge.reviewed(@repo.identity) }
    @workspace.trust
    File.write(File.join(@path, 'roles/backups/default.rb'), "raise 'never evaluate while reviewing'\n")
    commit
    assert_raises(Ecmo::Problem) { Ecmo::Converge.reviewed(@repo.identity) }
    assert_raises(Ecmo::Problem) { @workspace.trust }
    @workspace.open_repository(@path)
    refute @workspace.trusted?
    refute @workspace.enabled?(:apply)
  end

  def test_host_and_recipe_change_discard_preview
    @workspace.trust
    finish(:inspect)
    finish(:preview)
    assert @workspace.enabled?(:apply)
    @workspace.choose('backups.rb')
    refute @workspace.enabled?(:apply)
    finish(:preview)
    finish(:apply)
    assert_equal 'plan', @client.requests.last[:plan]
    assert_equal 'backups.rb', @client.requests.last[:recipe]
    refute @workspace.enabled?(:apply)
    finish(:preview)
    @workspace.select_host('birch')
    refute @workspace.enabled?(:apply)
    refute @workspace.enabled?(:preview)
    assert_empty @workspace.events
    @workspace.select_host('cedar')
    assert_equal 5, @workspace.events.length
  end

  def test_persistence_is_local_and_does_not_restore_a_plan
    @workspace.toggle_pin
    @workspace.trust
    finish(:inspect)
    finish(:preview)
    @workspace.close
    @workspace = Ecmo::Workspace.new
    assert_equal 'cedar', @workspace.host
    assert @workspace.trusted?
    assert @workspace.pinned?
    assert_equal 2, @workspace.events.size
    refute @workspace.enabled?(:apply)
    refute @workspace.enabled?(:preview)
    @workspace.toggle_pin
    refute @workspace.pinned?
    assert_equal 0o600, File.stat(File.join(@data, 'desktop.sqlite3')).mode & 0o777
  end

  def test_links_are_never_materialized
    File.symlink('/etc/passwd', File.join(@path, 'roles/link.rb'))
    commit
    assert_raises(Ecmo::Problem) { Ecmo::Repository.new(@path) }
  end

  def test_parameters_are_host_local_and_only_committed_values_run
    @workspace.trust
    finish(:inspect)
    finish(:preview)
    node = JSON.parse(@repo.parameters('cedar'))
    node['roles'] = %w[identity backups]
    node['settings']['identity']['label'] = 'Edge'
    node['tasks']['staging']['mode'] = '0750'
    draft = JSON.pretty_generate(node)
    @workspace.save_parameters(draft)
    refute @workspace.enabled?(:apply)
    refute @repo.parameters_current?('cedar')
    assert @repo.parameters_current?('birch')
    assert_raises(Ecmo::Problem) { @workspace.save_parameters('{}') }
    assert_raises(Ecmo::Problem) { @repo.materialize('cedar', 'default.rb') }
    commit
    @workspace.open_repository(@path)
    refute @workspace.trusted?
    assert_equal draft, @workspace.repository.parameters('cedar')
    assert_equal @repo.parameters('birch'), @workspace.repository.parameters('birch')
    assert_raises(Ecmo::Problem) { @repo.save_parameters('cedar', '{}') }
  end

  def test_roles_are_ordered_unique_existing_names_and_optional_for_standalone_recipes
    assert_equal %w[backups identity], @repo.role_names
    ['[]', '{"roles":null}', '{"roles":["../x"]}', '{"roles":["unknown"]}',
     '{"roles":["identity","identity"]}', '{"roles":[],"roles":[]}'].each do |invalid|
      assert_raises(Ecmo::Problem) { @workspace.save_parameters(invalid) }
    end
    assert_equal({}, @repo.validate_parameters('{}'))
    assert_equal [], @repo.validate_parameters('{"roles":[]}')['roles']
    assert @repo.parameters_current?('cedar')
  end

  def test_draft_never_follows_a_link
    file = File.join(@path, 'hosts/cedar/node.json')
    File.rename(file, "#{file}.copy")
    File.symlink("#{file}.copy", file)
    assert_raises(Ecmo::Problem) { @workspace.save_parameters('{}') }
    assert_equal @repo.parameters('cedar'), File.read("#{file}.copy")
  end

  private

  def finish(action)
    task = @workspace.start(action)
    assert task
    @workspace.select_host('maple')
    assert_equal 'cedar', @workspace.host
    task.join
    assert @workspace.poll
  end

  def commit
    Ecmo::Git.run(@path, 'add', '--', 'roles', 'hosts')
    Ecmo::Git.run(@path, '-c', 'user.name=Lab', '-c', 'user.email=lab@localhost', 'commit', '-m', 'test')
  end
end
