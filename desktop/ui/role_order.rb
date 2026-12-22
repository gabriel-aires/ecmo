# frozen_string_literal: true

module Ecmo
  # Button state and edits share the same bounds for a validated role list.
  class RoleOrder
    def initialize(roles, selected)
      @roles = roles
      @selected = selected
      @index = roles.index(selected)
    end

    def actions
      return [] unless @selected
      return [:add] unless @index

      moves = [:remove]
      moves << :up if @index.positive?
      moves << :down if @index < @roles.length - 1
      moves
    end

    def edit(action)
      return unless actions.include?(action)

      roles = @roles.dup
      return roles << @selected if action == :add

      roles.delete_at(@index)
      roles.insert(@index - 1, @selected) if action == :up
      roles.insert(@index + 1, @selected) if action == :down
      roles
    end
  end
end
