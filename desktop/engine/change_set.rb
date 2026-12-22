# frozen_string_literal: true

require 'itamae'
require 'digest'
require 'json'
require_relative 'resource_change'

module Ecmo
  # Track Itamae's resource events without returning commands or file contents.
  class ChangeSet < Itamae::Handler::Base
    attr_reader :changes, :details

    def initialize
      super({})
      @changes = []
      @details = []
      @pending = []
      @evidence = Digest::SHA256.new
    end

    def event(type, payload = {})
      super
      track_resource(type, payload)
      case type
      when :resource_started, :action_started, :attribute_changed, :file_content_changed
        @evidence.update(JSON.generate([type, stable(payload)]))
      end
    end

    def summary
      { changes: changes, details: details }
    end

    def preview_summary(context)
      summary.merge(plan: plan_for(context))
    end

    def plan_for(context)
      return if changes.empty?

      Digest::SHA256.hexdigest(JSON.generate([context, @evidence.hexdigest]))
    end

    private

    # Notifications can start another resource before the parent is updated.
    def track_resource(type, payload)
      current = @pending.last
      case type
      when :resource_started then @pending << ResourceChange.new(payload)
      when :attribute_changed
        current&.observe(payload.fetch(:from), payload.fetch(:to), actions.last&.fetch(:action))
      when :resource_updated
        row = current.row
        @details << row
        @changes << row.fetch(:kind)
      when :resource_completed, :resource_failed then @pending.pop
      end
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
