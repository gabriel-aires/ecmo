# frozen_string_literal: true

require 'glimmer-dsl-libui'
require_relative 'source_view'
require_relative 'parameter_editor'
require_relative 'controls'

module Ecmo
  # Native widgets and callbacks. Workspace owns the action lifecycle.
  class Window
    include Glimmer
    include Controls

    def initialize(workspace)
      @workspace = workspace
      @source = SourceView.new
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
          repository_bar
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
      tab {
        left 1
        xspan 2
        top 0
        hexpand true
        vexpand true
        tab_item('System') { @properties = report(%w[Property Value]) }
        tab_item('Recipe') {
          @details = report(%w[Property Value])
          label('Changed resources') { stretchy false }
          @resources = report(%w[Resource Path])
        }
        parameter_tab
        @source.build { change { @workspace.trust } }
        tab_item('Activity') { @log = report(%w[Time Action Recipe Commit Result]) }
      }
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

    def report(headers)
      table {
        headers.each { |name| text_column(name) }
        sortable false
        cell_rows []
      }
    end

    def configure_tables
      ::LibUI.table_column_set_width(@list.libui, 0, 80)
      [@properties, @details, @resources].each { |view| ::LibUI.table_column_set_width(view.libui, 0, 165) }
      [128, 68, 90, 96, 450].each_with_index { |width, index| ::LibUI.table_column_set_width(@log.libui, index, width) }
    end

    def perform(key)
      change { @workspace.start(key) }
    end

    def update_actions(trusted: nil)
      @editor.update
      update_navigation
      ready = @editor.ready?
      trusted = @workspace.trusted? if ready && trusted.nil?
      actions = @workspace.available_actions(trusted: ready && trusted)
      @buttons.each do |key, widget|
        widget.enabled = @commands[key].enabled = actions.include?(key)
      end
      @status.text = @editor.status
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
      render_repository(@workspace.repository, trusted)
      @editor.refresh
      @source.refresh(@workspace, trusted: trusted)
      @resources.cell_rows = @workspace.details || []
      @properties.cell_rows = @workspace.properties
      @log.cell_rows = @workspace.events.map(&:dup)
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

    def render_repository(repo, trusted)
      trust = trusted ? 'Trusted' : 'Review in Source'
      @revision.text = if repo
                         "#{File.basename(repo.path)}    #{repo.revision[0, 12]}    #{trust}"
                       else
                         'Enter SSH aliases separated by commas, then choose New repo or open a clone.'
                       end
      render_hosts(repo)
      render_selector
      render_details(repo)
    end

    def render_hosts(repo)
      hosts = @workspace.hosts
      rows = hosts.map { |name|
        [@workspace.pinned?(name) ? "★ #{name}" : name, repo ? repo.recipes(name).size.to_s : '—']
      }
      @list.cell_rows = rows if @list.cell_rows != rows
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

    def render_details(repo)
      @details.cell_rows = [
        ['Repository', repo&.path || 'None'], ['Commit', repo&.revision || '—'],
        ['SSH destination', @workspace.target || 'Inspect first'],
        ['Host key', (@workspace.identity || {}).fetch(:key, '—')],
        ['Entry point', @workspace.entry_path || 'None'],
        ['Execution', 'Itamae over SSH as the configured user'],
        ['Changes', Array(@workspace.changes).join(', ')]
      ]
    end
  end
end
