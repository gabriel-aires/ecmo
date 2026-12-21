# frozen_string_literal: true

module Ecmo
  # The JSON buffer is the only draft. Role buttons make the same edits a
  # user could make by hand and never write to disk or select a recipe.
  class RoleEditor
    include Glimmer

    def build(&replace)
      @replace = replace
      horizontal_box {
        stretchy false
        padded true
        @picker = combobox {
          items ['No roles']
          on_selected { update_buttons }
        }
        @add = button('Add role') { on_clicked { edit(:add) } }
        @remove = button('Remove') { on_clicked { edit(:remove) } }
        @up = button('Earlier') { on_clicked { edit(:up) } }
        @down = button('Later') { on_clicked { edit(:down) } }
        @format = button('Format JSON') { on_clicked { edit(:format) } }
      }
      @buttons = { add: @add, remove: @remove, up: @up, down: @down, format: @format }
      @summary = label('') { stretchy false }
    end

    def refresh(repo, text, writable:)
      @data = nil
      @writable = writable
      populate(Array(repo&.role_names))
      @data = repo.validate_parameters(text) if repo
      @summary.text = repo ? summary : 'Choose a host with a committed recipe.'
    rescue Problem => e
      @summary.text = e.message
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

    def populate(names)
      options = names.empty? ? ['No roles'] : names
      @picker.items = options if @picker.items != options
      @picker.selected = 0 if @picker.selected.negative?
      @picker.enabled = @writable && names.any?
    end

    def summary
      roles = @data.fetch('roles', [])
      return 'No roles selected. Custom recipes can still run.' if roles.empty?

      order = roles.join('  →  ')
      "Role order    #{order.length > 75 ? "#{order[0, 74]}…" : order}"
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
