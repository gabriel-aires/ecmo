# frozen_string_literal: true

require 'minitest/autorun'
require_relative '../engine/change_set'

class ResourceChangeTest < Minitest::Test
  def test_classifies_transitions_without_exposing_payloads
    change = Ecmo::ResourceChange.new(resource_type: :template, resource_name: 'label')
    change.observe({ exist: false }, { exist: true, path: 'config/app', mode: '0640', content: 'SECRET' }, :create)
    assert_equal({ kind: 'template', operation: 'Create', path: 'config/app', facts: ['Mode 0640'] }, change.row)
    change.observe({ exist: true, mode: '0640' }, { exist: true, mode: '0600', modified: true }, :create)
    assert_equal ['Mode 0640', 'Contents differ', 'Mode 0640 → 0600'], change.row[:facts]
    assert_equal 'Create + Update', change.row[:operation]
    refute_includes change.row.to_s, 'SECRET'
  end

  def test_reports_nested_notifications_independently
    handler = Ecmo::ChangeSet.new
    handler.event(:resource_started, resource_type: :file, resource_name: 'old')
    handler.event(:attribute_changed, from: { exist: true }, to: { exist: false })
    handler.event(:resource_started, resource_type: :service, resource_name: 'SECRET')
    handler.event(:action_started, action: :restart)
    handler.event(:attribute_changed, from: {}, to: { command: 'SECRET' })
    handler.event(:action_completed)
    2.times do
      handler.event(:resource_updated)
      handler.event(:resource_completed)
    end
    assert_equal(%w[Restart Delete], handler.details.map { |row| row[:operation] })
    refute_includes handler.details.to_s, 'SECRET'
  end

  def test_gem_installation_uses_installed_even_if_the_file_already_exists
    change = Ecmo::ResourceChange.new(resource_type: :gem_package, resource_name: 'private')
    change.observe({ installed: false, exist: true }, { installed: true, exist: true }, :install)
    assert_equal 'Install', change.row[:operation]
    assert_empty change.row[:path]
  end

  def test_package_changes_and_unknown_actions
    change = Ecmo::ResourceChange.new(resource_type: :package, resource_name: 'hidden')
    change.observe({ installed: false }, { installed: true }, :install)
    change.observe({ installed: true }, { installed: false }, :remove)
    assert_equal 'Install + Remove', change.row[:operation]
    assert_equal '', change.row[:path]
    change = Ecmo::ResourceChange.new(resource_type: :file, resource_name: 'hidden name')
    change.observe({}, { mode: 'invalid' }, :custom)
    assert_equal 'Update', change.row[:operation]
    assert_empty change.row[:facts]
  end
end
