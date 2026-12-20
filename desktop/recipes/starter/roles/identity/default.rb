# frozen_string_literal: true

require_relative '../helpers'

settings = node.fetch('settings').fetch('identity')
path, permissions = StarterPath.file(self, settings)
label = settings.fetch('label')
raise ArgumentError, 'Invalid label' unless label.is_a?(String) && /\A[\w .-]{1,80}\z/.match?(label)

host = node.fetch('host')
raise ArgumentError, 'Invalid host label' unless host.is_a?(String) && /\A[a-zA-Z0-9][\w.-]{0,127}\z/.match?(host)

template path do
  source 'templates/identity.erb'
  variables label: label
  mode permissions
  verify StarterPath.verify(path, permissions)
end
