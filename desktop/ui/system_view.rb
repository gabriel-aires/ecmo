# frozen_string_literal: true

module Ecmo
  # Health is sampled once on connection, before any remote recipe work.
  class SystemView
    include Glimmer

    def build
      tab_item('System') {
        vertical_box {
          padded true
          @heading = label('') { stretchy false }
          @properties = table {
            text_column('Property')
            text_column('Value')
            sortable false
            cell_rows []
          }
          capacity
          @next_step = label('') { stretchy false }
        }
      }
      ::LibUI.table_column_set_width(@properties.libui, 0, 175)
    end

    def refresh(workspace, trusted:)
      values = workspace.health || {}
      @properties.cell_rows = workspace.properties
      @heading.text = heading(workspace)
      @memory.text = reading('Memory', values[:memory], values[:ram_detail])
      @disk.text = reading('Root disk', values[:disk], values[:disk_detail])
      @ram_bar.value = values.fetch(:memory, 0)
      @disk_bar.value = values.fetch(:disk, 0)
      @next_step.text = guidance(workspace, trusted)
    end

    private

    def capacity
      @memory = label('') { stretchy false }
      @ram_bar = progress_bar { stretchy false }
      @disk = label('') { stretchy false }
      @disk_bar = progress_bar { stretchy false }
      horizontal_separator { stretchy false }
    end

    def reading(name, percent, detail)
      return "#{name}    —" unless percent

      "#{name}    #{percent}% used    ·    #{detail}"
    end

    def heading(workspace)
      return 'Host overview' unless workspace.health

      "Connection snapshot    ·    #{workspace.host}    ·    Choose Inspect to refresh."
    end

    def guidance(workspace, trusted)
      return 'Enter the SSH alias from your local configuration.' if workspace.host.empty?
      return 'Choose Inspect to verify the destination and read host capacity.' unless workspace.health
      return 'Open or create a Git repository to manage recipes.' unless workspace.repository
      return 'Choose Host → Add to repository to create a draft for this alias.' unless workspace.recipe
      return 'Review the commit in Source before trusting recipes.' unless trusted
      return 'Review the planned changes in Recipe before applying.' if workspace.previewed?

      'Choose a recipe and preview its changes. Preview runs Ruby on this computer.'
    end
  end
end
