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
        current = resources.last
        kind = current[:resource_type].to_s
        @changes << kind
        # Execute names can contain entire commands. Only show simple paths.
        label = current[:resource_name].to_s
        safe_path = %w[file remote_file template directory].include?(kind) && %r{\A[\w./-]{1,180}\z}.match?(label)
        @details << [kind, safe_path ? label : '']
      end
    end

    def signature
      @evidence.hexdigest
    end

    private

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
