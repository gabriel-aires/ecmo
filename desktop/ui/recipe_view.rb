# frozen_string_literal: true

require_relative 'report'

module Ecmo
  # Keep the verified destination in view and the complete identity one click away.
  class RecipeView
    include Glimmer
    include Report

    def build
      tab_item('Recipe') {
        vertical_box {
          padded true
          horizontal_box {
            stretchy false
            padded true
            yield
          }
          target_bar
          @table = report(%w[Action Resource Path Details], [90, 115, 205], &method(:select))
          footer
        }
      }
    end

    def refresh(workspace)
      @workspace = workspace
      target = workspace.target
      @destination.text = target ? "Target    #{target}" : 'Inspect to verify the SSH destination.'
      @summary.text = summary(workspace)
      replace_rows(Array(workspace.details))
    end

    def description
      return '' unless @selected

      action, kind, path, facts = columns(@selected)
      ["#{action}    #{kind}", path == '—' ? 'No displayable path' : path, facts,
       'Review Source for exact behavior. Commands and file contents stay hidden.'].reject(&:empty?).join("\n\n")
    end

    def target_details
      path = @workspace.entry_path
      entry = path ? File.join(@workspace.repository.path, path) : 'No recipe selected'
      ["SSH destination\n#{@workspace.target || 'Inspect first'}",
       "Host key\n#{@workspace.identity&.fetch(:key, nil) || '—'}",
       "Entry point\n#{entry}", "Commit\n#{@workspace.repository&.revision || '—'}"].join("\n\n")
    end

    private

    def target_bar
      horizontal_box {
        stretchy false
        @destination = label('')
        button('Target details…') {
          stretchy false
          on_clicked { msg_box('Recipe target', target_details) }
        }
      }
    end

    def footer
      horizontal_box {
        stretchy false
        @summary = label('')
        @details = button('Change details…') {
          stretchy false
          on_clicked { msg_box('Resource change', description) }
        }
      }
    end

    def summary(workspace)
      changes = workspace.changes
      return 'Preview changes to see the affected resources.' unless changes
      return 'No changes needed.' if changes.empty?

      "#{workspace.previewed? ? 'Planned' : 'Applied'} changes    ·    #{changes.length}"
    end

    def columns(row)
      path = row.fetch(:path)
      [row.fetch(:operation), row.fetch(:kind), path.empty? ? '—' : path, row.fetch(:facts).join(' · ')]
    end

    def select(row)
      @selected = row
      @details.enabled = !row.nil?
    end
  end
end
