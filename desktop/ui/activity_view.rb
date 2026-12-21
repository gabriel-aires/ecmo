# frozen_string_literal: true

module Ecmo
  # History is evidence about a past attempt. Only a fresh plan can be run.
  class ActivityView
    include Glimmer

    RECOVERY = {
      'Apply' => 'Check running jobs and partial changes on the host. Inspect and preview before retrying.',
      'Preview' => 'Review the selected commit and local edits, then inspect and preview again.',
      'Inspect' => 'Check the SSH alias, connectivity and verified host key before inspecting again.'
    }.freeze

    def build
      tab_item('Activity') {
        vertical_box {
          padded true
          @heading = label('') { stretchy false }
          history_table
          horizontal_separator { stretchy false }
          @message = label('') { stretchy false }
          @guidance = label('') { stretchy false }
        }
      }
    end

    def refresh(workspace)
      @events = workspace.events
      @heading.text = @events.empty? ? 'No activity for this host yet.' : "Recent runs    ·    #{workspace.host}"
      @table.cell_rows = @events.map { |event| columns(event) }
      @table.selection = @events.empty? ? [] : 0
      select(@events.first)
    end

    private

    def history_table
      @table = table {
        %w[Time Action Outcome Duration Recipe Commit].each { |name| text_column(name) }
        sortable false
        cell_rows []
        on_selection_changed do |_, index|
          select(@events[index]) if index.is_a?(Integer) && index >= 0
        end
      }
      [140, 80, 120, 95, 135].each_with_index { |width, index|
        ::LibUI.table_column_set_width(@table.libui, index, width)
      }
    end

    def columns(event)
      status = event.status || (event.message == Store::UNCONFIRMED ? 'Unconfirmed' : 'Recorded')
      [Time.at(event.time).strftime('%m-%d %H:%M:%S'), event.action, status, duration(event.duration_ms),
       event.recipe.to_s, event.revision[0, 10]]
    end

    def duration(milliseconds)
      return '—' unless milliseconds

      milliseconds < 1000 ? "#{milliseconds} ms" : format('%.2f s', milliseconds / 1000.0)
    end

    def select(event)
      @message.text = event&.message.to_s
      @guidance.text = if event&.status == 'Failed'
                         RECOVERY.fetch(event.action)
                       elsif event
                         'History is local. A past preview cannot authorize Apply.'
                       else
                         'Choose Inspect to verify the SSH connection.'
                       end
    end
  end
end
