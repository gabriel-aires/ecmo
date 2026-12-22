# frozen_string_literal: true

require_relative 'source_listing'

module Ecmo
  # Read-only rendering shared by the source browser and the current JSON draft.
  # Native text entries remain responsible for editing, selection and copying.
  class CodeView
    include Glimmer

    def build
      @area = scrolling_area(600, 220) { on_draw { draw_code } }
    end

    def visible=(value)
      @area.visible = value
    end

    def display(path, source, columns: SourceListing::WRAPPED_COLUMNS)
      key = [path, source, columns]
      return if key == @key

      @listing = SourceListing.new(path, source, columns: columns)
      @key = key
      width = ((@listing.width + 7) * 10) + 25
      @area.set_size(width.clamp(600, 32_000), ((@listing.height * 23) + 50).clamp(215, 32_000))
      @area.redraw
    end

    private

    def draw_code
      rectangle(0, 0, 32_000, 32_000) { fill :white }
      text(10, 10, 32_000) {
        default_font family: 'Monospace', size: 11, weight: :normal, italic: :normal, stretch: :normal
        @listing&.runs&.each { |part, ink| string(part) { color ink } }
      }
    end
  end
end
