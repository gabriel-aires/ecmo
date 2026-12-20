# frozen_string_literal: true

require_relative '../helpers'

settings = node.fetch('settings').fetch('backups')
path, permissions = StarterPath.directory(self, settings)

directory path do
  mode permissions
  verify StarterPath.verify(path, permissions)
end
