# frozen_string_literal: true

require 'glimmer/libui/syntax_highlighter'

module Ecmo
  # Show a bounded syntax preview and the complete committed text.
  class SourceView
    include Glimmer

    LANGUAGES = { '.rb' => 'ruby', '.erb' => 'erb', '.json' => 'json' }.freeze

    def build(&)
      tab_item('Source') {
        vertical_box {
          padded true
          @files = combobox {
            stretchy false
            items ['Open a repository']
            on_selected { display unless @updating }
          }
          code_tabs
          consent_controls(&)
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
        }
      }
    end

    def consent_controls
      @consent = checkbox('I trust this commit to run Ruby on my computer and commands on the host.') {
        stretchy false
        on_toggled { @trust.enabled = @consent.checked? && @consent.enabled? }
      }
      @trust = button('Trust this commit') {
        stretchy false
        on_clicked { yield if @consent.checked? && @consent.enabled? }
      }
    end

    def refresh(workspace)
      repo = workspace.repository
      selected = "hosts/#{workspace.host}/#{workspace.recipe}"
      select_file(repo, selected)
      @consent.checked = false
      @consent.enabled = !repo.nil? && !workspace.trusted? && !workspace.busy
      @trust.enabled = false
      @trust.text = workspace.trusted? ? 'Commit trusted' : 'Trust this commit'
    end

    private

    def select_file(repo, selected)
      return unless @repo != repo || @selected != selected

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
      path = @paths&.fetch(@files.selected, nil) if @files.selected >= 0
      source = path ? @repo.files.fetch(path) : 'Open or create a repository to review its committed files.'
      @plain.text = source
      # Bound lexer and layout work. Plain text always holds the full blob.
      source = 'Large file. See Plain text for the complete source.' if source.bytesize > 32_768
      @tokens = highlight(path, source)
      resize(source.lines)
      @area.redraw
    end

    def resize(lines)
      width = [(lines.map(&:length).max.to_i * 11) + 40, 610].max
      @area.set_size([width, 32_000].min, ((lines.size * 23) + 50).clamp(215, 32_000))
    end

    def highlight(path, source)
      language = LANGUAGES.fetch(File.extname(path.to_s), 'plaintext')
      tokens = SyntaxHighlighter.new(language: language, theme: 'glimmer').syntax_highlighting(source)
      return tokens if tokens.size <= 2500

      [{ token_text: source, token_style: {} }]
    rescue StandardError
      [{ token_text: source, token_style: {} }]
    end

    def draw_code
      rectangle(0, 0, 32_000, 32_000) { fill :white }
      text(10, 8, 32_000) {
        default_font family: 'Monospace', size: 11, weight: :normal, italic: :normal, stretch: :normal
        @tokens&.each do |token|
          string(token[:token_text]) { color token[:token_style][:fg] || :black }
        end
      }
    end
  end
end
