# frozen_string_literal: true

require_relative 'compact_button'
require_relative 'role_editor'
require_relative 'parameter_draft'
require_relative 'code_view'
require_relative 'editor_font'

module Ecmo
  # Keep unsaved editor text separate from a draft already saved in the checkout.
  class ParameterEditor
    include Glimmer
    include CompactButton

    def initialize(workspace)
      @workspace = workspace
      @mode = :read
      @roles = RoleEditor.new
      @code = CodeView.new
    end

    def build(&changed)
      @changed = changed
      tab_item('Parameters') {
        vertical_box {
          padded true
          toolbar
          @roles.build { |roles| format_json(roles) }
          @code.build
          @params = non_wrapping_multiline_entry { on_changed(&changed) }
          EditorFont.apply(@params)
          controls
        }
      }
    end

    def refresh
      repo = @workspace.repository
      host = @workspace.host
      key = [repo, host]
      switched = key != @key
      dirty = @workspace.recipe && !repo.parameters_current?(host)
      # Never replace unsaved text on a repaint, even if another editor wrote to disk.
      @mode = :read if switched
      reset if switched || (@dirty && !dirty && !@editing)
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
      repo = @workspace.repository if @workspace.recipe
      available = !repo.nil?
      writable = idle && available && !@dirty
      @params.enabled = idle && available
      @params.read_only = !writable
      @edit.enabled = available
      @restore.enabled = idle && @editing
      @draft = ParameterDraft.new(repo, text)
      update_tools(repo ? repo.role_names : [], writable)
      update_view(text)
    end

    def format_json(roles = nil)
      return if @workspace.busy || @dirty || !@draft.valid?

      @params.text = @draft.formatted(roles)
      @changed.call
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

    def update_tools(names, writable)
      valid = writable && @draft.valid?
      @roles.refresh(names, @draft.roles, writable: valid)
      @title.text = @draft.error || title
      @manage.enabled = writable && names.any?
      @format.enabled = valid
      @save.enabled = valid && @editing
      @mode = :read if @mode == :roles && !@manage.enabled?
    end

    def toolbar
      horizontal_box {
        stretchy false
        padded true
        @title = label('')
        @manage = compact_button('Manage roles') { toggle(:roles) }
        @format = compact_button('Format JSON') { format_json }
        @edit = compact_button('Edit JSON') { toggle(:edit) }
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

    def update_view(text = draft_text)
      editing_json = @mode == :edit
      managing_roles = @mode == :roles
      @edit.text = editing_json ? 'View JSON' : edit_label
      @manage.text = managing_roles ? 'Hide roles' : 'Manage roles'
      @roles.visible = managing_roles
      @format.visible = editing_json && !@dirty
      @params.visible = editing_json
      @code.visible = !editing_json
      @code.display('node.json', text) unless editing_json
      @footer.visible = @editing || @format.visible?
    end

    def controls
      @footer = horizontal_box {
        stretchy false
        padded true
        label('Commit drafts with Git. Keep secrets out of Git.')
        @restore = compact_button('Reset to commit') do
          reset
          @changed.call
        end
        @save = compact_button('Save local draft') { @changed.call(:save) }
      }
    end
  end
end
