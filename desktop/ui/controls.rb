# frozen_string_literal: true

module Ecmo
  # Build the native menus and toolbar together so both use the same action callbacks.
  module Controls
    HELP = <<~TEXT
      1. Configure non-root SSH aliases and verify host keys outside ECMO.
      2. Open a local Git clone, or enter aliases separated by commas
          and choose New repo to initialize an empty folder.
      3. Read the committed files in Source. Only trust reviewed Ruby.
      4. Select a host, inspect it, then preview and apply one recipe.

      Commit edits with Git and reload. Only committed content runs.
      Preview evaluates local Ruby and may run remote guards.
    TEXT

    def repository_menu
      menu('Repository') {
        @new_menu = menu_item('Initialize empty folder…') { on_clicked { create_repository } }
        @open_menu = menu_item('Open local clone…') { on_clicked { open_repository } }
        @reload_menu = menu_item('Reload HEAD') { on_clicked { reload_repository } }
        @revoke = menu_item('Revoke trust') { on_clicked { change { @workspace.revoke } } }
        @close = menu_item('Close repository') { on_clicked { change { @workspace.close_repository } } }
        separator_menu_item
        @quit = quit_menu_item
      }
    end

    def host_menus
      menu('Host') {
        command_item(:inspect, 'Inspect')
        @pin = menu_item('Pin or unpin alias') { on_clicked { change { @workspace.toggle_pin } } }
        @add = menu_item('Add to repository') { on_clicked { change { @workspace.add_host } } }
      }
      menu('Recipe') {
        command_item(:preview, 'Preview changes')
        command_item(:apply, 'Apply changes')
      }
      menu('Help') {
        menu_item('Getting started') { on_clicked { msg_box('Using ECMO', HELP) } }
      }
    end

    def command_item(key, caption)
      @commands[key] = menu_item(caption) { on_clicked { perform(key) } }
    end

    def repository_bar
      horizontal_box {
        padded true
        stretchy false
        @new = compact_button('New repo…') { create_repository }
        @open = compact_button('Open…') { open_repository }
        @reload = compact_button('Reload') { reload_repository }
        @revision = label('')
      }
    end

    def compact_button(caption, &)
      button(caption) {
        stretchy false
        on_clicked(&)
      }
    end

    def create_repository
      aliases = @entry.text.strip
      if aliases.empty?
        msg_box('New repository', 'Enter one or more SSH aliases separated by commas, then choose New repo again.')
        return
      end
      path = open_folder
      change { @workspace.create(path, aliases) } if path
    end

    def open_repository
      path = open_folder
      change { @workspace.open_repository(path) } if path
    end

    def reload_repository
      change { @workspace.open_repository(@workspace.repository.path) }
    end

    def toolbar
      horizontal_box {
        padded true
        stretchy false
        label('SSH alias') { stretchy false }
        @entry = entry {
          text @workspace.host
          on_changed do
            change { @workspace.select_host(@entry.text) } if !@rendering && @editor.switchable?
          end
        }
        action_button(:inspect)
        label('Recipe') { stretchy false }
        recipe_selector
        action_button(:preview)
        action_button(:apply)
      }
    end

    def recipe_selector
      @recipe = combobox {
        items ['No recipe']
        on_selected do
          change { @workspace.choose(@recipe.selected_item) } unless @rendering || @workspace.busy
        end
      }
    end

    def action_button(key)
      @buttons[key] = compact_button(Workspace::ACTIONS.fetch(key)) { perform(key) }
    end
  end
end
