# frozen_string_literal: true

# Role order and parameters belong to this host's node.json.
roles = node.fetch('roles')
raise ArgumentError, 'Expected a unique list of roles' unless roles.is_a?(Array) && roles == roles.uniq

roles.each do |role|
  raise ArgumentError, 'Invalid role' unless role.is_a?(String) && /\A[a-zA-Z0-9][\w-]*\z/.match?(role)

  include_recipe "../../roles/#{role}/default.rb"
end
