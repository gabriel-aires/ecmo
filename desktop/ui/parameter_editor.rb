# frozen_string_literal: true

require_relative 'role_editor'
require_relative 'code_view'
require_relative 'editor_font'

module Ecmo
  # Keep unsaved editor text separate from a draft already saved in the checkout.
  class ParameterEditor
    include Glimmer

    def initialize(workspace)
      @workspace = workspace
      @mode = :read
      @roles = RoleEditor.new
      @code = CodeView.new
    end

    def build(&changed)
      tab_item('Parameters') {
        vertical_box {
          padded true
          toolbar
          @roles.build(@format) do |text|
            @params.text = text
            changed.call
          end
          @code.build
          @params = non_wrapping_multiline_entry { on_changed(&changed) }
          EditorFont.apply(@params)
          controls(&changed)
        }
      }
    end

    def refresh
      repo = @workspace.repository
      host = @workspace.host
      key = [repo, host]
      dirty = @workspace.recipe && !repo.parameters_current?(host)
      # Never replace unsaved text on a repaint, even if another editor wrote to disk.
      @mode = :read if key != @key
      reset if key != @key || (@dirty && !dirty && !@editing)
      @dirty = dirty
      @key = key
    end

    def save
      return if @workspace.busy || !@workspace.recipe

      text = draft_text
      @workspace.save_parameters(text)
      @baseline = text
    end

    def reset
      @baseline = @workspace.recipe ? @workspace.repository.parameters(@workspace.host) : ''
      @params.text = @baseline
    end

    def update
      idle = !@workspace.busy
      text = draft_text
      @editing = text != @baseline
      writable = idle && !@dirty && !@workspace.recipe.nil?
      error = update_tools(text, writable)
      @restore.enabled = idle && @editing
      @save.enabled = writable && @editing && !error
      @params.enabled = idle && !@workspace.recipe.nil?
      @params.read_only = !writable
      update_view
    end

    def toggle(mode)
      @mode = @mode == mode ? :read : mode
      update_view
    end

    def switchable?
      !@workspace.busy && !@editing
    end

    def ready?
      switchable? && !@dirty
    end

    def status
      return 'Local node.json changed. Copy your edits before resetting the editor.' if @editing && @dirty
      return 'Unsaved parameters. Save a draft or reset the editor before switching hosts or running.' if @editing
      if @dirty && !@workspace.busy
        return 'Local node.json differs from this commit. Commit or restore it in Git, then reload.'
      end

      @workspace.message
    end

    private

    # LibUI returns UTF-8 bytes tagged as binary on some platforms.
    def draft_text
      @params.text.dup.force_encoding(Encoding::UTF_8)
    end

    def update_tools(text, writable)
      repo = @workspace.recipe ? @workspace.repository : nil
      error = @roles.refresh(repo, text, writable: writable)
      @title.text = error || title
      @manage.enabled = writable && repo.role_names.any?
      @edit.enabled = !repo.nil?
      @mode = :read if @mode == :roles && !@manage.enabled?
      error
    end

    def toolbar
      horizontal_box {
        stretchy false
        padded true
        @title = label('')
        @manage = tool('Manage roles') { toggle(:roles) }
        @format = tool('Format JSON') { @roles.edit(:format) }
        @edit = tool('Edit JSON') { toggle(:edit) }
      }
    end

    def tool(name, &)
      button(name) {
        stretchy false
        on_clicked(&)
      }
    end

    def title
      return 'Choose a host with a committed recipe.' unless @workspace.recipe

      state = if @editing
                'Unsaved draft'
              elsif @dirty
                'Local file differs'
              else
                'Committed'
              end
      "node.json    ·    #{state}"
    end

    def edit_label
      @dirty && !@editing ? 'Plain text' : 'Edit JSON'
    end

    def update_view
      editing_json = @mode == :edit
      managing_roles = @mode == :roles
      @edit.text = editing_json ? 'View JSON' : edit_label
      @manage.text = managing_roles ? 'Hide roles' : 'Manage roles'
      @roles.visible = managing_roles
      @format.visible = editing_json && !@dirty
      @params.visible = editing_json
      @code.visible = !editing_json
      @code.display('node.json', draft_text) unless editing_json
      @footer.visible = @editing || (editing_json && !@dirty)
    end

    def controls(&changed)
      @footer = horizontal_box {
        stretchy false
        padded true
        label('Commit drafts with Git. Keep secrets out of Git.')
        @restore = tool('Reset to commit') do
          reset
          changed.call
        end
        @save = tool('Save local draft') { changed.call(:save) }
      }
    end
  end
end
