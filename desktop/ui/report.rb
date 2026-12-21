# frozen_string_literal: true

module Ecmo
  # Keep table order aligned with its backing records. Glimmer can emit
  # selection callbacks while a model is being replaced or deselected.
  module Report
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
      @records = records
      @table.cell_rows = records.map { |record| columns(record) }
      @table.selection = records.empty? ? [] : 0
      select(records.first)
    end
  end
end
