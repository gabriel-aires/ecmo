# frozen_string_literal: true

module Ecmo
  # Keep actions at their native size so nearby fields can use spare width.
  module CompactButton
    private

    def compact_button(caption, &)
      button(caption) do
        stretchy false
        on_clicked(&)
      end
    end
  end
end
