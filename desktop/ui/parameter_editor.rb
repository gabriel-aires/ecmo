# frozen_string_literal: true

module Ecmo
  # Keep unsaved editor text separate from a draft already saved in the checkout.
  class ParameterEditor
    include Glimmer

    def initialize(workspace)
      @workspace = workspace
    end

    def build(&)
      tab_item('Parameters') {
        vertical_box {
          padded true
          @roles = label('') { stretchy false }
          label('Edit node.json from this commit. Save a draft, then commit with Git. Keep secrets out of Git.') {
            stretchy false
          }
          @params = non_wrapping_multiline_entry { on_changed(&) }
          controls(&)
        }
      }
    end

    def refresh
      repo = @workspace.repository
      host = @workspace.host
      key = [repo, host]
      dirty = @workspace.recipe && !repo.parameters_current?(host)
      # Never replace unsaved text on a repaint, even if another editor wrote to disk.
      reset if key != @key || (@dirty && !dirty && !@editing)
      @dirty = dirty
      @key = key
      @roles.text = repo ? "Available roles    #{repo.role_names.join(', ')[0, 85]}" : 'Open a repository first.'
    end

    def save
      return if @workspace.busy || !@workspace.recipe

      text = @params.text
      @workspace.save_parameters(text)
      @baseline = text
    end

    def reset
      @baseline = @workspace.recipe ? @workspace.repository.parameters(@workspace.host) : ''
      @params.text = @baseline
    end

    def update
      idle = !@workspace.busy
      @editing = @params.text != @baseline
      writable = idle && !@dirty
      @restore.enabled = idle && @editing
      @save.enabled = writable && @editing
      @params.enabled = (writable || (idle && @editing)) && !@workspace.recipe.nil?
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

    def controls(&changed)
      horizontal_box {
        stretchy false
        @restore = button('Reset editor to commit') {
          on_clicked do
            reset
            changed.call
          end
        }
        @save = button('Save local draft') {
          on_clicked { changed.call(:save) }
        }
      }
    end
  end
end
