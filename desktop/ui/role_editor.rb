# frozen_string_literal: true

require_relative 'compact_button'
require_relative 'role_order'

module Ecmo
  # Role controls propose a new order. Only ParameterEditor writes the buffer.
  class RoleEditor
    include Glimmer
    include CompactButton

    def build(&replace)
      @replace = replace
      @tools = horizontal_box {
        stretchy false
        padded true
        @picker = combobox {
          items ['No roles']
          on_selected { update_buttons }
        }
        @buttons = {
          add: compact_button('Add role') { edit(:add) },
          remove: compact_button('Remove') { edit(:remove) },
          up: compact_button('Earlier') { edit(:up) },
          down: compact_button('Later') { edit(:down) }
        }
      }
      @order = label('') { stretchy false }
    end

    def visible=(value)
      @tools.visible = @order.visible = value
    end

    def refresh(names, roles, writable:)
      @roles = roles
      @picker.enabled = writable && names.any?
      populate(names)
      @order.text = roles ? role_order(roles) : ''
      update_buttons
    end

    def edit(action)
      updated = selection.edit(action)
      @replace.call(updated) if updated
    end

    private

    def selection
      selected = @picker.selected_item if @roles && @picker.enabled?
      RoleOrder.new(@roles || [], selected)
    end

    def role_order(roles)
      return 'No roles selected.' if roles.empty?

      order = roles.join('  →  ')
      "Role order    #{order.length > 64 ? "#{order[0, 63]}…" : order}"
    end

    def populate(names)
      options = names.empty? ? ['No roles'] : names
      @picker.items = options if @picker.items != options
      @picker.selected = 0 if @picker.selected.negative?
    end

    def update_buttons
      actions = selection.actions
      @buttons.each { |action, button| button.enabled = actions.include?(action) }
    end
  end
end
