# frozen_string_literal: true

require_relative 'report'

module Ecmo
  # Show only the worker's redacted resource summary. Keep verification
  # information visible beside the plan, including the full host key.
  class RecipeView
    include Glimmer
    include Report

    def build
      tab_item('Recipe') {
        vertical_box {
          padded true
          @heading = caption
          @destination = caption
          @key = caption
          @commit = caption
          horizontal_separator { stretchy false }
          @summary = caption
          @table = report(%w[Action Resource Path Details], [100, 130, 230], &method(:select))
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
      replace_rows(Array(workspace.details))
    end

    def description
      return '' unless @selected

      action, kind, path, facts = columns(@selected)
      ["#{action}    #{kind}", path == '—' ? 'No displayable path' : path, facts,
       'Review Source for exact behavior. Commands and file contents stay hidden.'].reject(&:empty?).join("\n\n")
    end

    private

    def entry_label(workspace)
      path = workspace.entry_path
      return 'Choose a host with a committed recipe.' unless path

      File.join(workspace.repository.path, path)
    end

    def show_identity(workspace)
      @heading.text = entry_label(workspace)
      target = workspace.target
      @destination.text = target ? "SSH    #{target}" : 'Inspect to verify the SSH destination.'
      @key.text = "Host key    #{workspace.identity&.fetch(:key, nil) || '—'}"
      @commit.text = "Commit    #{workspace.repository&.revision || '—'}"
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
