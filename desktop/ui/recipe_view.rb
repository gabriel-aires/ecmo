# frozen_string_literal: true

module Ecmo
  # Show only the worker's redacted resource summary. Keep verification
  # information visible beside the plan, including the full host key.
  class RecipeView
    include Glimmer

    def build
      tab_item('Recipe') {
        vertical_box {
          padded true
          @heading = label('') { stretchy false }
          @destination = label('') { stretchy false }
          @key = label('') { stretchy false }
          @commit = label('') { stretchy false }
          horizontal_separator { stretchy false }
          @summary = label('') { stretchy false }
          resource_table
          @details = button('Show selected change…') {
            stretchy false
            on_clicked { msg_box('Resource change', description) }
          }
        }
      }
    end

    def refresh(workspace)
      show_identity(workspace)
      @summary.text = summary(workspace)
      @rows = Array(workspace.details)
      @table.cell_rows = @rows.map { |row| columns(row) }
      @table.selection = @rows.empty? ? [] : 0
      select(@rows.first)
    end

    def description
      return '' unless @selected

      action, kind, path, facts = columns(@selected)
      ["#{action}    #{kind}", path == '—' ? 'No displayable path' : path, facts,
       'Review Source for exact behavior. Commands and file contents stay hidden.'].reject(&:empty?).join("\n\n")
    end

    private

    def entry_label(workspace)
      return 'Choose a host with a committed recipe.' unless workspace.entry_path

      File.join(workspace.repository.path, workspace.entry_path)
    end

    def show_identity(workspace)
      @heading.text = entry_label(workspace)
      @destination.text = workspace.target ? "SSH    #{workspace.target}" : 'Inspect to verify the SSH destination.'
      @key.text = "Host key    #{workspace.identity&.fetch(:key, nil) || '—'}"
      @commit.text = "Commit    #{workspace.repository&.revision || '—'}"
    end

    def summary(workspace)
      return 'Preview changes to see the affected resources.' unless workspace.changes
      return 'No changes needed.' if workspace.changes.empty?

      "#{workspace.previewed? ? 'Planned' : 'Applied'} changes    ·    #{workspace.changes.length}"
    end

    def resource_table
      @table = table {
        %w[Action Resource Path Details].each { |name| text_column(name) }
        sortable false
        cell_rows []
        on_selection_changed do |_, index|
          select(@rows[index]) if index.is_a?(Integer) && index >= 0
        end
      }
      [100, 130, 230].each_with_index { |width, index| ::LibUI.table_column_set_width(@table.libui, index, width) }
    end

    def columns(row)
      [row.fetch(:operation), row.fetch(:kind), row[:path].empty? ? '—' : row[:path], row.fetch(:facts).join(' · ')]
    end

    def select(row)
      @selected = row
      @details.enabled = !row.nil?
    end
  end
end
