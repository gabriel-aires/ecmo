# frozen_string_literal: true

require_relative 'code_view'
require_relative 'editor_font'

module Ecmo
  # Show a bounded syntax preview and the complete committed text.
  class SourceView
    include Glimmer

    def build(&)
      @code = CodeView.new
      tab_item('Source') {
        vertical_box {
          padded true
          file_picker
          @code.build
          @plain = non_wrapping_multiline_entry { read_only true }
          EditorFont.apply(@plain)
          show_plain(false)
          consent_controls(&)
        }
      }
    end

    def file_picker
      horizontal_box {
        stretchy false
        padded true
        file_selector
        @wrap = checkbox('Wrap long lines') {
          stretchy false
          checked true
          on_toggled { display }
        }
        @toggle = button('Plain text') {
          stretchy false
          on_clicked { show_plain(!@plain.visible?) }
        }
      }
    end

    def file_selector
      @files = combobox {
        items ['Open a repository']
        on_selected { display unless @updating }
      }
    end

    def show_plain(visible)
      @plain.visible = visible
      @code.visible = @wrap.enabled = !visible
      @toggle.text = visible ? 'Highlight' : 'Plain text'
    end

    def consent_controls
      @approval = horizontal_box {
        stretchy false
        padded true
        @consent = checkbox('I trust this commit to run local Ruby and remote commands.') {
          on_toggled { @trust.enabled = consented? }
        }
        @trust = button('Trust this commit') {
          stretchy false
          on_clicked { yield if consented? }
        }
      }
    end

    def refresh(workspace, trusted:)
      select_file(workspace.repository, workspace.entry_path)
      pending = workspace.repository_open? && !trusted
      @consent.checked = false
      @consent.enabled = pending && !workspace.busy
      @trust.enabled = false
      @approval.visible = pending
    end

    private

    def consented?
      @consent.checked? && @consent.enabled?
    end

    def select_file(repo, selected)
      return if @paths && @repo == repo && @selected == selected

      @updating = true
      @repo = repo
      @selected = selected
      @paths = repo ? repo.files.keys : []
      @files.items = @paths.empty? ? ['Open a repository'] : @paths
      @files.selected = @paths.index(selected) || 0
      @updating = false
      display
    end

    def display
      index = @files.selected
      path = @paths&.fetch(index, nil) if index >= 0
      source = path ? @repo.files.fetch(path) : 'Open or create a repository to review its committed files.'
      @plain.text = source
      columns = @wrap.checked? ? SourceListing::WRAPPED_COLUMNS : SourceListing::MAX_COLUMNS
      @code.display(path, source, columns: columns)
    end
  end
end
