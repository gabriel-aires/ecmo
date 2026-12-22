# frozen_string_literal: true

module Ecmo
  # Keep table order aligned with its backing records. Glimmer can emit
  # selection callbacks while a model is being replaced or deselected.
  module Report
    # Glimmer 0.13.1 notifies GTK of changes before deletions. Clear outgoing
    # rows while their indexes still exist so accessibility can read them.
    def self.replace(table, rows)
      table.selection = [] if table.selection
      removed = table.cell_rows.length - rows.length
      table.cell_rows = rows + Array.new(removed) if removed.positive?
      table.cell_rows = rows
    end

    private

    def caption
      label('') { stretchy false }
    end

    def report(headers, widths, &selected)
      widget = table {
        headers.each { |name| text_column(name) }
        sortable false
        cell_rows []
        if selected
          on_selection_changed do |_, index|
            selected.call(@records[index]) if @records && index.is_a?(Integer) && index >= 0
          end
        end
      }
      widths.each_with_index { |width, index| ::LibUI.table_column_set_width(widget.libui, index, width) }
      widget
    end

    def replace_rows(records)
      return if records == @records

      @records = records
      Report.replace(@table, records.map { |record| columns(record) })
      @table.selection = 0 unless records.empty?
      select(records.first)
    end
  end
end
