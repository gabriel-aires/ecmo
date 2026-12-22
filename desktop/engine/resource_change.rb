# frozen_string_literal: true

module Ecmo
  # Only allowlisted evidence crosses the worker boundary. An Itamae resource
  # name can be a command, and a friendly name can differ from the real path.
  class ResourceChange
    FILE_TYPES = %w[file template remote_file directory remote_directory].freeze
    ACTIONS = %w[run start stop restart reload enable disable].freeze

    def initialize(resource)
      @kind = resource.fetch(:resource_type).to_s
      @path = safe_path(resource[:resource_name])
      @operations = []
      @facts = []
    end

    def observe(from, to, action)
      @operations << operation(from, to, action.to_s)
      return unless FILE_TYPES.include?(@kind)

      @path = safe_path(to.fetch(:path, @path))
      @facts << 'Contents differ' if to[:modified] == true
      mode = permissions(from[:mode], to[:mode])
      @facts << mode if mode
    end

    def row
      label = @operations.empty? ? 'Change' : @operations.uniq.join(' + ')
      { kind: @kind, path: @path, operation: label, facts: @facts.uniq }
    end

    private

    def operation(from, to, action)
      key, added, removed = if %w[package gem_package].include?(@kind)
                              [:installed, 'Install', 'Remove']
                            else
                              [:exist, 'Create', 'Delete']
                            end
      case [from[key], to[key]]
      when [false, true] then added
      when [true, false] then removed
      else ACTIONS.include?(action) ? action.capitalize : 'Update'
      end
    end

    def permissions(before, after)
      return unless after.to_s.match?(/\A[0-7]{3,4}\z/) && before != after

      return "Mode #{after}" unless before.to_s.match?(/\A[0-7]{3,4}\z/)

      "Mode #{before} → #{after}"
    end

    def safe_path(value)
      return '' unless FILE_TYPES.include?(@kind)

      path = value.to_s
      %r{\A[\w./-]{1,180}\z}.match?(path) ? path : ''
    end
  end
end
