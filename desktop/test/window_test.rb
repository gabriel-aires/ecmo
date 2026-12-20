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
      client = Object.new
      def client.request(payload)
        { identity: { target: payload.fetch(:host) }, health: {} }
      end
      @workspace = Ecmo::Workspace.new('cedar', store: store, client: client)
      path = File.join(dir, 'infra')
      Dir.mkdir(path)
      @workspace.create(path, 'cedar,birch')
      @window = Ecmo::Window.new(@workspace)
      Glimmer::LibUI.timer(0.3) do
        ::LibUI.quit
        false
      end
      @window.launch
      @window.perform(:inspect)
      Timeout.timeout(3) { Thread.pass until @workspace.poll }
      @window.render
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
      edit_parameters
      @workspace.select_host('birch')
      @window.render
      assert_equal 'birch', control(:entry).text
      @workspace.close_repository
      @window.render
      refute control(:reload).enabled?
    ensure
      ENV['ECMO_SSH_CONFIG'] = previous
      @workspace&.close
    end
  end

  private

  def edit_parameters
    editor = control(:editor)
    field = editor.instance_variable_get(:@params)
    field.text = field.text.sub('Managed host', 'Edge')
    @window.update_actions
    refute editor.switchable?
    assert editor.instance_variable_get(:@save).enabled?
    @window.change { @workspace.save_parameters(field.text) }
    refute editor.ready?
    assert editor.switchable?
  end

  def control(name)
    @window.instance_variable_get("@#{name}")
  end
end
