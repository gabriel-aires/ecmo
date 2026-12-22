# frozen_string_literal: true

require 'glimmer-dsl-libui'
require_relative 'source_view'
require_relative 'parameter_editor'
require_relative 'controls'
require_relative 'recipe_view'
require_relative 'activity_view'
require_relative 'system_view'

module Ecmo
  # Native widgets and callbacks. Workspace owns the action lifecycle.
  class Window
    include Glimmer
    include Controls

    def initialize(workspace)
      @workspace = workspace
      @source = SourceView.new
      @plan = RecipeView.new
      @history = ActivityView.new
      @system = SystemView.new
      @editor = ParameterEditor.new(workspace)
      @buttons = {}
      @commands = {}
    end

    def launch
      repository_menu
      host_menus
      main = build_window
      configure_tables
      render
      Glimmer::LibUI.timer(0.1) do
        render if @workspace.poll
        true
      end
      main.show
    end

    def build_window
      window('ECMO', 980, 680) {
        margined true
        on_closing { false unless @editor.switchable? }
        vertical_box {
          padded true
          toolbar
          browser
          horizontal_separator { stretchy false }
          @status = label('') { stretchy false }
        }
      }
    end

    def browser
      grid {
        padded true
        host_list
        tabs
      }
    end

    def host_list
      @list = table {
        left 0
        top 0
        vexpand true
        hexpand true
        text_column('SSH host')
        text_column('Recipes')
        sortable false
        cell_rows []
        on_selection_changed do |_, index|
          if !@rendering && @editor.switchable? && index.is_a?(Integer) && index >= 0
            change { @workspace.select_host(@workspace.hosts.fetch(index)) }
          end
        end
      }
    end

    def tabs
      pane = tab {
        left 1
        xspan 2
        top 0
        hexpand true
        vexpand true
        @system.build
        @plan.build { recipe_controls }
        parameter_tab
        @source.build { change { @workspace.trust } }
        @history.build
      }
      native = pane.libui
      ::LibUI.tab_num_pages(native).times { |index| ::LibUI.tab_set_margined(native, index, 1) }
    end

    def parameter_tab
      @editor.build do |action|
        if action == :save
          change { @editor.save }
        elsif !@rendering
          update_actions
        end
      end
    end

    def configure_tables
      ::LibUI.table_column_set_width(@list.libui, 0, 80)
    end

    def perform(key)
      change { @workspace.start(key) }
    end

    def update_actions(trusted: nil)
      @editor.update
      update_navigation
      update_commands(trusted)
      @status.text = @history.status = @editor.status
    end

    def update_commands(trusted)
      trusted = false unless @editor.ready?
      trusted = @workspace.trusted? if trusted.nil?
      actions = @workspace.available_actions(trusted: trusted)
      @buttons.each do |key, widget|
        widget.enabled = @commands[key].enabled = actions.include?(key)
      end
    end

    def update_navigation
      switchable = @editor.switchable?
      [@entry, @list, @new, @new_menu, @open, @open_menu, @quit].each { |control| control.enabled = switchable }
      can_reload = switchable && @workspace.repository_open?
      [@reload, @reload_menu, @close].each { |control| control.enabled = can_reload }
    end

    def change
      yield
      render
    rescue Problem => e
      msg_box('ECMO', e.message)
    rescue Sequel::Error
      msg_box('ECMO', 'Cannot access the local database. Check permissions and disk space.')
    end

    def render
      @rendering = true
      trusted = @workspace.trusted?
      render_header(trusted)
      render_repository(trusted)
      render_hosts(@workspace.repository)
      render_selector
      @editor.refresh
      @source.refresh(@workspace, trusted: trusted)
      @plan.refresh(@workspace)
      @system.refresh(@workspace, trusted: trusted)
      @history.refresh(@workspace)
      update_actions(trusted: trusted)
    ensure
      @rendering = false
    end

    def render_header(trusted)
      host = @workspace.host
      idle = !@workspace.busy
      valid = idle && HOST_NAME.match?(host)
      @entry.text = host if @entry.text != host
      @pin.enabled = valid
      @revoke.enabled = idle && trusted
      @add.enabled = valid && @workspace.repository_open? && @workspace.recipes.empty?
    end

    def render_repository(trusted)
      opened = @workspace.repository_open?
      @new.visible = @open.visible = !opened
      @reload.visible = opened
      @revision.text = opened ? revision_label(@workspace.repository, trusted) : 'Git'
    end

    def revision_label(repo, trusted)
      trust = trusted ? 'Trusted' : 'Review in Source'
      name = File.basename(repo.path)
      "#{name[0, 30]}    ·    #{repo.revision[0, 10]}    ·    #{trust}"
    end

    def render_hosts(repo)
      hosts = @workspace.hosts
      rows = hosts.map { |name|
        [@workspace.pinned?(name) ? "★ #{name}" : name, repo ? repo.recipes(name).size.to_s : '—']
      }
      Report.replace(@list, rows) if @list.cell_rows != rows
      index = hosts.index(@workspace.host)
      @list.selection = index || [] if @list.selection != index
    end

    def render_selector
      options = @workspace.recipes
      available = options.any?
      names = available ? options : ['No recipe']
      @recipe.items = names if @recipe.items != names
      @recipe.selected = options.index(@workspace.recipe) || 0
      @recipe.enabled = available && !@workspace.busy
    end
  end
end
