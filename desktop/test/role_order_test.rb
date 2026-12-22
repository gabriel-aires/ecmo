# frozen_string_literal: true

require 'minitest/autorun'
require_relative '../ui/role_order'

class RoleOrderTest < Minitest::Test
  def test_every_move_is_reversible_and_never_wraps_or_mutates_the_draft
    %w[app db logs].permutation do |roles|
      roles.freeze
      roles.each_with_index do |role, index|
        selection = Ecmo::RoleOrder.new(roles, role)
        assert_nil selection.edit(:add)
        assert_equal roles - [role], selection.edit(:remove)
        { up: -1, down: 1 }.each do |move, offset|
          position = index + offset
          updated = selection.edit(move)
          unless position.between?(0, roles.size - 1)
            assert_nil updated
            next
          end

          assert_equal role, updated[position]
          inverse = move == :up ? :down : :up
          assert_equal roles, Ecmo::RoleOrder.new(updated, role).edit(inverse)
        end
      end
    end
  end

  def test_missing_selection_and_new_role
    disabled = Ecmo::RoleOrder.new([], nil)
    assert_empty disabled.actions
    assert_nil disabled.edit(:add)
    available = Ecmo::RoleOrder.new([], 'app')
    assert_equal [:add], available.actions
    assert_equal ['app'], available.edit(:add)
    assert_nil available.edit(:remove)
  end
end
