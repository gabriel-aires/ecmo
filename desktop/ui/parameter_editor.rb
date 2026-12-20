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
      key = [@workspace.repository, @workspace.host]
      return if key == @key

      @key = key
      @params.text = original
      repo = @workspace.repository
      @roles.text = repo ? "Available roles    #{repo.role_names.join(', ')[0, 85]}" : 'Open a repository first.'
    end

    def update
      @dirty = @workspace.recipe && !@workspace.repository.parameters_current?(@workspace.host)
      @editing = @params.text != original && !@dirty
      @save.enabled = @restore.enabled = @editing && !@workspace.busy
      @params.enabled = !@workspace.recipe.nil? && !@dirty && !@workspace.busy
    end

    def switchable?
      !@workspace.busy && !@editing
    end

    def ready?
      switchable? && !@dirty
    end

    def status
      return @workspace.message if @workspace.busy
      return 'Local node.json differs from this commit. Commit or restore it in Git, then reload.' if @dirty
      return 'Unsaved parameters. Save a draft or reset the editor before switching hosts or running.' if @editing

      @workspace.message
    end

    private

    def original
      @workspace.recipe ? @workspace.repository.parameters(@workspace.host) : ''
    end

    def controls(&changed)
      horizontal_box {
        stretchy false
        @restore = button('Reset editor to commit') {
          on_clicked do
            @params.text = original
            changed.call
          end
        }
        @save = button('Save local draft') {
          on_clicked { changed.call(:save, @params.text) }
        }
      }
    end
  end
end
