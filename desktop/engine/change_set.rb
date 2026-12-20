# frozen_string_literal: true

require 'itamae'
require 'digest'
require 'json'

module Ecmo
  # Track Itamae's resource events without returning commands or file contents.
  class ChangeSet < Itamae::Handler::Base
    attr_reader :changes, :details

    def initialize
      super({})
      @changes = []
      @details = []
      @evidence = Digest::SHA256.new
    end

    def event(type, payload = {})
      super
      case type
      when :resource_started, :action_started, :attribute_changed, :file_content_changed
        @evidence.update(JSON.generate([type, stable(payload)]))
      when :resource_updated
        record_update(resources.last)
      end
    end

    def summary
      { changes: changes, details: details }
    end

    def plan_for(context)
      return if changes.empty?

      Digest::SHA256.hexdigest(JSON.generate([context, @evidence.hexdigest]))
    end

    private

    def record_update(resource)
      kind = resource[:resource_type].to_s
      @changes << kind
      @details << [kind, display_path(kind, resource[:resource_name].to_s)]
    end

    # Execute names can contain entire commands. Only show simple paths.
    def display_path(kind, label)
      return '' unless %w[file remote_file template directory].include?(kind)

      %r{\A[\w./-]{1,180}\z}.match?(label) ? label : ''
    end

    # Itamae includes callbacks in resource attributes. Their Ruby object
    # addresses change across processes. The commit already binds the code.
    def stable(value)
      case value
      when Hash then value.to_h.transform_values { |item| stable(item) }
      when Array then value.map { |item| stable(item) }
      when Proc then :callback
      else value
      end
    end
  end
end
