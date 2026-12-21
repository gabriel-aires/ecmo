# frozen_string_literal: true

module Ecmo
  # The JSON buffer is the only draft. Role buttons make the same edits a
  # user could make by hand and never write to disk or select a recipe.
  class RoleEditor
    include Glimmer

    def build(format, &replace)
      @replace = replace
      @format = format
      build_controls
      @order = label('') { stretchy false }
      @buttons = { add: @add, remove: @remove, up: @up, down: @down, format: @format }
    end

    def visible=(value)
      @tools.visible = @order.visible = value
    end

    def build_controls
      @tools = horizontal_box {
        stretchy false
        padded true
        @picker = combobox {
          items ['No roles']
          on_selected { update_buttons }
        }
        @add = role_button('Add role', :add)
        @remove = role_button('Remove', :remove)
        @up = role_button('Earlier', :up)
        @down = role_button('Later', :down)
      }
    end

    def refresh(repo, text, writable:)
      @data = nil
      @writable = writable
      populate(Array(repo&.role_names))
      @data = repo.validate_parameters(text) if repo
      @order.text = role_order
      nil
    rescue Problem => e
      @order.text = ''
      e.message
    ensure
      update_buttons
    end

    def edit(action)
      return unless @buttons.fetch(action).enabled?

      role = @picker.selected_item
      roles = @data.fetch('roles', []).dup
      index = roles.index(role)
      case action
      when :add then roles << role
      when :remove then roles.delete(role)
      when :up then roles.insert(index - 1, roles.delete_at(index))
      when :down then roles.insert(index + 1, roles.delete_at(index))
      end
      data = action == :format ? @data : @data.merge('roles' => roles)
      @replace.call("#{JSON.pretty_generate(data)}\n")
    end

    private

    def role_order
      order = Array(@data&.fetch('roles', [])).join('  →  ')
      return 'No roles selected.' if order.empty?

      "Role order    #{order.length > 64 ? "#{order[0, 63]}…" : order}"
    end

    def populate(names)
      options = names.empty? ? ['No roles'] : names
      @picker.items = options if @picker.items != options
      @picker.selected = 0 if @picker.selected.negative?
      @picker.enabled = @writable && names.any?
    end

    def role_button(name, action)
      button(name) {
        stretchy false
        on_clicked { edit(action) }
      }
    end

    def update_buttons
      @format.enabled = @writable && !@data.nil?
      if @format.enabled? && @picker.enabled?
        enable_moves(@data.fetch('roles', []))
      else
        @add.enabled = @remove.enabled = @up.enabled = @down.enabled = false
      end
    end

    def enable_moves(roles)
      index = roles.index(@picker.selected_item)
      @add.enabled = index.nil?
      @remove.enabled = !index.nil?
      @up.enabled = index.to_i.positive?
      @down.enabled = !index.nil? && index < roles.length - 1
    end
  end
end
