# frozen_string_literal: true

module Ecmo
  # An operator-facing failure with a message safe to display and retain locally.
  class Problem < StandardError; end

  HOST_NAME = /\A[a-zA-Z0-9][\w.-]{0,127}\z/
end
