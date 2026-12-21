# frozen_string_literal: true

require_relative 'source_listing'
require_relative 'editor_font'

module Ecmo
  # Show a bounded syntax preview and the complete committed text.
  class SourceView
    include Glimmer

    def build(&)
      tab_item('Source') {
        vertical_box {
          padded true
          file_picker
          code_tabs
          consent_controls(&)
        }
      }
    end

    def file_picker
      horizontal_box {
        stretchy false
        padded true
        @files = combobox {
          items ['Open a repository']
          on_selected { display unless @updating }
        }
        @wrap = checkbox('Wrap long lines') {
          stretchy false
          checked true
          on_toggled { display }
        }
      }
    end

    def code_tabs
      tab {
        tab_item('Highlight') {
          @area = scrolling_area(600, 220) { on_draw { draw_code } }
        }
        tab_item('Plain text') {
          @plain = non_wrapping_multiline_entry { read_only true }
          EditorFont.apply(@plain)
        }
      }
    end

    def consent_controls
      @consent = checkbox('I trust this commit to run Ruby on my computer and commands on the host.') {
        stretchy false
        on_toggled { @trust.enabled = consented? }
      }
      @trust = button('Trust this commit') {
        stretchy false
        on_clicked { yield if consented? }
      }
    end

    def refresh(workspace, trusted:)
      select_file(workspace.repository, workspace.entry_path)
      @consent.checked = false
      @consent.enabled = !trusted && !workspace.busy && workspace.repository_open?
      @trust.enabled = false
      @trust.text = trusted ? 'Commit trusted' : 'Trust this commit'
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
      @listing = SourceListing.new(path, source, wrap: @wrap.checked?)
      width = ((@listing.width + 7) * 11) + 25
      @area.set_size(width.clamp(600, 32_000), ((@listing.height * 23) + 50).clamp(215, 32_000))
      @area.redraw
    end

    def draw_code
      rectangle(0, 0, 32_000, 32_000) { fill :white }
      text(10, 8, 32_000) {
        default_font family: 'Monospace', size: 11, weight: :normal, italic: :normal, stretch: :normal
        @listing&.runs&.each { |part, ink| string(part) { color ink } }
      }
    end
  end
end
