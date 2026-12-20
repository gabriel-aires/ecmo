# frozen_string_literal: true

# Host-only task. This does not run as part of default.rb.
require_relative '../../roles/helpers'

settings = node.fetch('tasks').fetch('staging')
path, permissions = StarterPath.directory(self, settings)
directory path do
  mode permissions
  verify StarterPath.verify(path, permissions)
end
