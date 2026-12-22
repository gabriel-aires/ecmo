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
          @table = report(%w[Time Action Outcome Duration Recipe Commit], [132, 80, 110, 90, 125], &method(:select))
          @details = vertical_box {
            stretchy false
            horizontal_separator { stretchy false }
            @message = caption
            @guidance = caption
          }
        }
      }
    end

    def refresh(workspace)
      replace_rows(workspace.events)
    end

    def status=(text)
      @status = text
      update_details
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
      @selected = event
      @message.text = event ? event.message : 'No activity for this host yet.'
      failed = event&.status == 'Failed'
      @guidance.visible = failed
      @guidance.text = RECOVERY.fetch(event.action) if failed
      update_details
    end

    def update_details
      @details.visible = @selected&.status == 'Failed' || @selected&.message != @status
    end
  end
end
