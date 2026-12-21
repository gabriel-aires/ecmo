# frozen_string_literal: true

require_relative 'report'

module Ecmo
  # History is evidence about a past attempt. Only a fresh plan can be run.
  class ActivityView
    include Glimmer
    include Report

    RECOVERY = {
      'Apply' => 'Check running jobs and partial changes on the host. Inspect and preview before retrying.',
      'Preview' => 'Review the selected commit and local edits, then inspect and preview again.',
      'Inspect' => 'Check the SSH alias, connectivity and verified host key before inspecting again.'
    }.freeze

    def build
      tab_item('Activity') {
        vertical_box {
          padded true
          @heading = caption
          @table = report(%w[Time Action Outcome Duration Recipe Commit], [140, 80, 120, 95, 135], &method(:select))
          horizontal_separator { stretchy false }
          @message = caption
          @guidance = caption
        }
      }
    end

    def refresh(workspace)
      events = workspace.events
      @heading.text = events.empty? ? 'No activity for this host yet.' : "Recent runs    ·    #{workspace.host}"
      replace_rows(events)
    end

    private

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
