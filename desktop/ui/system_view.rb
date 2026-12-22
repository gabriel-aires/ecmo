# frozen_string_literal: true

require_relative 'report'

module Ecmo
  # Health is sampled once on connection, before any remote recipe work.
  class SystemView
    include Glimmer
    include Report

    def build
      tab_item('System') {
        vertical_box {
          padded true
          @intro = label('')
          capacity
          @properties = report(%w[Property Value], [175])
          @next_step = caption
        }
      }
    end

    def refresh(workspace, trusted:)
      readings = workspace.health
      sampled = !readings.nil?
      @intro.visible = !sampled
      @intro.text = introduction(workspace) unless sampled
      @meters.visible = @properties.visible = sampled
      update_readings(readings || {})
      @properties.cell_rows = workspace.properties
      @next_step.text = guidance(workspace, trusted)
    end

    private

    def update_readings(values)
      @memory.text = reading('Memory', values[:memory], values[:ram_detail])
      @disk.text = reading('Root disk', values[:disk], values[:disk_detail])
      @ram_bar.value = values.fetch(:memory, 0)
      @disk_bar.value = values.fetch(:disk, 0)
    end

    def introduction(workspace)
      return 'Reading host information…' if workspace.busy
      if workspace.repository
        return "Host inspection\n\nUse Inspect to verify the SSH destination and read memory, disk and uptime.\n" \
               'Inspection leaves the host configuration unchanged.'
      end

      "Connect a server\n\nChoose a host or type an alias from your SSH config, then choose Inspect.\n" \
        "Verify the host key independently before the first connection.\n\n" \
        "Manage recipes\n\nOpen a local Git clone, or enter aliases separated by commas and choose New repo."
    end

    def capacity
      @meters = horizontal_box {
        stretchy false
        padded true
        @memory, @ram_bar = meter
        @disk, @disk_bar = meter
      }
    end

    def meter
      widgets = []
      vertical_box {
        widgets << caption
        widgets << progress_bar { stretchy false }
      }
      widgets
    end

    def reading(name, percent, detail)
      return "#{name}    —" unless percent

      "#{name}    #{percent}% used    ·    #{detail}"
    end

    def guidance(workspace, trusted)
      return 'See Help → Getting started for setup instructions.' unless workspace.health
      return 'Open or create a repository to manage recipes.' unless workspace.repository
      return 'Choose Host → Add to repository to create a draft for this alias.' unless workspace.recipe
      return 'Review the commit in Source before trusting recipes.' unless trusted
      return 'Open Recipe to review the plan before applying.' if workspace.previewed?

      'Open Recipe to preview changes. Inspect refreshes the snapshot.'
    end
  end
end
