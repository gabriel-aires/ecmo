# frozen_string_literal: true

require 'minitest/autorun'
require 'timeout'

# Exercise actual GTK controls on a virtual display without connecting over SSH.
class WindowTest < Minitest::Test
  def test_native_review_and_draft
    skip 'Use xvfb-run for native controls' unless ENV['DISPLAY']

    require_relative '../ui/workspace'
    require_relative '../ui/libui'
    Dir.mktmpdir do |dir|
      previous = ENV.fetch('ECMO_SSH_CONFIG', nil)
      ENV['ECMO_SSH_CONFIG'] = File.join(dir, 'ssh')
      store = Ecmo::Store.new(File.join(dir, 'data'))
      count_trust_reads(store)
      @workspace = Ecmo::Workspace.new('cedar', store: store, client: inspection_client)
      path = File.join(dir, 'infra')
      Dir.mkdir(path)
      @workspace.create(path, 'cedar,birch')
      launch_and_inspect
      check_render_trust(store)
      check_repository_controls(path)
      check_preview
      check_role_tools
      edit_parameters
      check_switch_and_close
    ensure
      ENV['ECMO_SSH_CONFIG'] = previous
      @workspace&.close
    end
  end

  private

  def check_role_tools
    editor = control(:editor)
    roles = editor.instance_variable_get(:@roles)
    field = editor.instance_variable_get(:@params)
    original = field.text
    roles.edit(:down)
    refute editor.switchable?
    assert_equal %w[identity backups], JSON.parse(field.text)['roles']
    roles.edit(:up)
    assert_equal original, field.text
    roles.edit(:remove)
    assert_equal ['identity'], JSON.parse(field.text)['roles']
    roles.edit(:add)
    assert_equal %w[identity backups], JSON.parse(field.text)['roles']
    assert_equal original, @workspace.repository.parameters('cedar')
    field.text = '{"ratio":1.000000000000000001,"roles":[]}'
    @window.update_actions
    roles.edit(:format)
    assert_includes field.text, "1.000000000000000001,\n"
    field.text = '{"roles":['
    @window.update_actions
    refute roles.instance_variable_get(:@add).enabled?
    roles.edit(:add)
    assert_equal '{"roles":[', field.text
    editor.reset
    @window.update_actions
    assert editor.ready?
  end

  def inspection_client
    client = Object.new
    def client.request(payload)
      result = { identity: { target: payload.fetch(:host) }, health: {} }
      return result if payload[:action] == 'inspect'

      row = { kind: 'directory', operation: 'Create', facts: ['Mode 0700'], path: 'backups' }
      result.merge(plan: 'preview', changes: ['directory'], details: [row])
    end
    client
  end

  def check_preview
    plan = control(:plan)
    assert_empty plan.description
    %i[inspect preview apply].each do |action|
      @workspace.start(action).join
      assert @workspace.poll
      @window.render
      next if action == :inspect

      assert_includes plan.description, 'Mode 0700'
      assert_includes plan.description, 'backups'
      assert_equal action == :preview, control(:buttons)[:apply].enabled?
    end
  end

  def count_trust_reads(store)
    def store.trusted?(repository)
      @trust_reads = trust_reads + 1
      super
    end

    def store.trust_reads
      @trust_reads || 0
    end
  end

  def launch_and_inspect
    @window = Ecmo::Window.new(@workspace)
    Glimmer::LibUI.timer(0.3) do
      ::LibUI.quit
      false
    end
    @window.launch
    @window.perform(:inspect)
    Timeout.timeout(3) { Thread.pass until @workspace.poll }
  end

  def check_repository_controls(path)
    assert_equal 'cedar', @workspace.target
    assert_equal 'cedar', control(:entry).text
    assert_equal 'default.rb', control(:recipe).selected_item
    assert_equal 2, control(:list).cell_rows.size
    refute control(:buttons)[:preview].enabled?
    assert control(:source).instance_variable_get(:@plain).text.include?('include_recipe')
    def @window.open_folder
      @workspace.repository.path
    end
    @window.open_repository
    assert_equal path, @workspace.repository.path
    @window.reload_repository
    @workspace.trust
    @window.render
  end

  def check_switch_and_close
    @workspace.select_host('birch')
    @window.render
    assert_equal 'birch', control(:entry).text
    @workspace.close_repository
    @window.render
    refute control(:reload).enabled?
    refute control(:add).enabled?
    refute control(:revoke).enabled?
    refute control(:source).instance_variable_get(:@consent).enabled?
    refute control(:editor).instance_variable_get(:@params).enabled?
  end

  def check_render_trust(store)
    @workspace.trust
    reads = store.trust_reads
    @window.render
    assert_equal reads + 1, store.trust_reads
    assert control(:buttons)[:preview].enabled?
    refute control(:commands)[:apply].enabled?
    store.revoke(@workspace.repository.path)
    assert_nil @workspace.start(:preview)
    @window.render
    refute control(:commands)[:preview].enabled?
    assert control(:source).instance_variable_get(:@consent).enabled?
  end

  def edit_parameters
    editor = control(:editor)
    field = editor.instance_variable_get(:@params)
    field.text = field.text.sub('Managed host', 'Edge')
    @window.update_actions
    refute editor.switchable?
    assert editor.instance_variable_get(:@save).enabled?
    check_external_change(editor, field)
    @window.change { editor.save }
    refute editor.ready?
    assert editor.switchable?
    refute field.enabled?
    repo = @workspace.repository
    File.write(File.join(repo.path, 'hosts/cedar/node.json'), repo.parameters('cedar'))
    @window.render
    assert editor.ready?
    assert_equal @workspace.repository.parameters('cedar'), field.text
  end

  def check_external_change(editor, field)
    path = File.join(@workspace.repository.path, 'hosts/cedar/node.json')
    committed = File.read(path)
    File.write(path, '{}')
    @window.render
    refute editor.switchable?
    refute editor.instance_variable_get(:@save).enabled?
    assert editor.instance_variable_get(:@restore).enabled?
    assert_match(/Copy your edits/, editor.status)
    assert_raises(Ecmo::Problem) { editor.save }
    assert_equal '{}', File.read(path)
    File.write(path, committed)
    @window.render
    refute editor.switchable?
    assert_includes field.text, 'Edge'
    assert editor.instance_variable_get(:@save).enabled?
  end

  def control(name)
    @window.instance_variable_get("@#{name}")
  end
end
