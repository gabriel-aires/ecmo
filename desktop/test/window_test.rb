# frozen_string_literal: true

require 'minitest/autorun'
require 'timeout'
require_relative 'parameter_checks'

# Exercise actual GTK controls on a virtual display without connecting over SSH.
class WindowTest < Minitest::Test
  include ParameterChecks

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
      check_history(store)
      check_role_tools
      edit_parameters
      check_switch_and_close
    ensure
      ENV['ECMO_SSH_CONFIG'] = previous
      @workspace&.close
    end
  end

  private

  def check_history(store)
    store.record(path: @workspace.repository.path, host: 'cedar', recipe: 'default.rb',
                 revision: 'abc', action: 'Apply', message: 'Connection lost.', duration_ms: 1520, status: 'Failed')
    @workspace.select_host('cedar')
    @window.render
    view = control(:history)
    rows = view.instance_variable_get(:@table).cell_rows
    assert_equal ['Failed', '1.52 s'], rows.first[2..3]
    assert_equal(%w[Failed Applied Planned Verified Verified], rows.map { |row| row[2] })
    assert_match(/partial changes/, view.instance_variable_get(:@guidance).text)
    assert view.instance_variable_get(:@guidance).visible?
    refute control(:buttons)[:apply].enabled?
  end

  def inspection_client
    client = Object.new
    def client.request(payload)
      result = { identity: { target: payload.fetch(:host), key: 'example-key' }, health: { memory: 82, disk: 24 } }
      return result if payload[:action] == 'inspect'

      row = { kind: 'directory', operation: 'Create', facts: ['Mode 0700'], path: 'backups' }
      result.merge(plan: 'preview', changes: ['directory'], details: [row])
    end
    client
  end

  def check_preview
    plan = control(:plan)
    assert_empty plan.description
    system = control(:system)
    %i[inspect preview apply].each do |action|
      @workspace.start(action).join
      assert @workspace.poll
      @window.render
      assert_includes plan.target_details, 'example-key'
      assert_includes plan.target_details, @workspace.repository.revision
      assert_includes plan.target_details, 'hosts/cedar/default.rb'
      refute control(:history).instance_variable_get(:@guidance).visible?
      refute control(:history).instance_variable_get(:@details).visible?
      assert_equal 82, system.instance_variable_get(:@ram_bar).value
      assert_equal 24, system.instance_variable_get(:@disk_bar).value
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
    refute control(:new).visible?
    assert control(:reload).visible?
    assert_includes control(:revision).text, @workspace.repository.revision[0, 10]
    source = control(:source)
    source.show_plain(true)
    assert source.instance_variable_get(:@plain).visible?
    assert_includes source.instance_variable_get(:@plain).text, 'include_recipe'
    source.show_plain(false)
    refute source.instance_variable_get(:@plain).visible?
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
    assert_empty control(:history).instance_variable_get(:@table).cell_rows
    assert control(:system).instance_variable_get(:@intro).visible?
    refute control(:system).instance_variable_get(:@meters).visible?
    assert_equal 0, control(:system).instance_variable_get(:@ram_bar).value
    @workspace.close_repository
    @window.render
    refute control(:reload).enabled?
    refute control(:reload).visible?
    assert_equal 'Git', control(:revision).text
    assert control(:new).visible?
    assert control(:open).visible?
    refute_includes control(:plan).target_details, 'example-key'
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
    assert_includes control(:revision).text, 'Trusted'
    refute control(:source).instance_variable_get(:@approval).visible?
    assert control(:buttons)[:preview].enabled?
    refute control(:commands)[:apply].enabled?
    store.revoke(@workspace.repository.path)
    assert_nil @workspace.start(:preview)
    @window.render
    assert_includes control(:revision).text, 'Review in Source'
    refute control(:commands)[:preview].enabled?
    assert control(:source).instance_variable_get(:@consent).enabled?
    assert control(:source).instance_variable_get(:@approval).visible?
  end

  def control(name)
    @window.instance_variable_get("@#{name}")
  end
end
