# frozen_string_literal: true

# Runs inside the single LibUI event loop shared by WindowTest.
module ParameterChecks
  private

  def check_role_tools
    editor = control(:editor)
    roles = editor.instance_variable_get(:@roles)
    field = editor.instance_variable_get(:@params)
    original = field.text
    refute field.visible?
    refute editor.instance_variable_get(:@footer).visible?
    editor.toggle(:roles)
    assert roles.instance_variable_get(:@tools).visible?
    roles.edit(:down)
    assert_includes roles.instance_variable_get(:@order).text.force_encoding('UTF-8'), 'identity  →  backups'
    refute editor.switchable?
    assert_equal %w[identity backups], JSON.parse(field.text)['roles']
    roles.edit(:up)
    assert_equal original, field.text
    roles.edit(:remove)
    assert_equal ['identity'], JSON.parse(field.text)['roles']
    roles.edit(:add)
    assert_equal %w[identity backups], JSON.parse(field.text)['roles']
    assert_equal original, @workspace.repository.parameters('cedar')
    editor.toggle(:edit)
    assert field.visible?
    refute roles.instance_variable_get(:@tools).visible?
    field.text = '{"label":"café","ratio":1.000000000000000001,"roles":[]}'
    @window.update_actions
    editor.format_json
    refute JSON.parse(field.text).key?('settings')
    roles.edit(:add)
    assert_equal ['backups'], JSON.parse(field.text)['roles']
    assert_includes field.text, "1.000000000000000001,\n"
    editor.toggle(:edit)
    refute field.visible?
    assert editor.instance_variable_get(:@footer).visible?
    code = editor.instance_variable_get(:@code)
    listing = code.instance_variable_get(:@listing)
    assert_includes listing.runs.map(&:first).join, '1.000000000000000001'
    assert_includes listing.runs.map(&:first).join, 'café'
    editor.toggle(:edit)
    field.text = '{"roles":['
    @window.update_actions
    refute editor.instance_variable_get(:@save).enabled?
    assert_match(/syntax/, editor.instance_variable_get(:@title).text)
    refute roles.instance_variable_get(:@buttons).values.any?(&:enabled?)
    editor.format_json
    roles.edit(:add)
    assert_equal '{"roles":[', field.text
    editor.reset
    @window.update_actions
    assert editor.ready?
  end

  def edit_parameters
    editor = control(:editor)
    field = editor.instance_variable_get(:@params)
    field.text = field.text.sub('Managed host', 'Edge')
    @window.update_actions
    refute editor.switchable?
    assert editor.instance_variable_get(:@save).enabled?
    check_external_change(editor, field)
    @window.change { editor.save }
    refute editor.ready?
    assert editor.switchable?
    assert field.read_only?
    refute editor.instance_variable_get(:@format).visible?
    editor.toggle(:edit)
    assert_equal 'Plain text', editor.instance_variable_get(:@edit).text
    repo = @workspace.repository
    File.write(File.join(repo.path, 'hosts/cedar/node.json'), repo.parameters('cedar'))
    @window.render
    assert editor.ready?
    assert_equal @workspace.repository.parameters('cedar'), field.text
  end

  def check_external_change(editor, field)
    path = File.join(@workspace.repository.path, 'hosts/cedar/node.json')
    committed = File.read(path)
    File.write(path, '{}')
    @window.render
    refute editor.switchable?
    refute editor.instance_variable_get(:@save).enabled?
    assert editor.instance_variable_get(:@restore).enabled?
    assert_match(/Copy your edits/, editor.status)
    assert_raises(Ecmo::Problem) { editor.save }
    assert_equal '{}', File.read(path)
    File.write(path, committed)
    @window.render
    refute editor.switchable?
    assert_includes field.text, 'Edge'
    assert editor.instance_variable_get(:@save).enabled?
  end
end
