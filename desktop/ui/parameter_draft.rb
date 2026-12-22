# frozen_string_literal: true

require 'json'
require_relative '../engine/problem'

module Ecmo
  # A parsed snapshot of the editor text. Invalid edits replace the previous
  # snapshot immediately so a role click cannot resurrect old values.
  class ParameterDraft
    attr_reader :error

    def initialize(repository, text)
      @data = repository&.validate_parameters(text)
    rescue Problem => e
      @error = e.message
    end

    def valid?
      @data.is_a?(Hash)
    end

    def roles
      @data&.fetch('roles', [])
    end

    def formatted(roles = nil)
      return unless valid?

      data = roles ? @data.merge('roles' => roles) : @data
      "#{JSON.pretty_generate(data)}\n"
    end
  end
end
