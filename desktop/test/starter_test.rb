# frozen_string_literal: true

require 'minitest/autorun'
require_relative '../recipes/starter/roles/helpers'

class StarterTest < Minitest::Test
  def test_unsafe_parameters_never_reach_the_remote
    invalid_names = ["ecmo-a\n", 'ecmo-$(id)', 'ecmo-a; echo', '../ecmo-dir', '/etc', 'ecmo-..', '', nil, 1]
    invalid_names.each do |name|
      assert_raises(ArgumentError) { StarterPath.directory(nil, 'name' => name, 'mode' => '0700') }
    end
    ['0777', '0700 && echo', '0600', 700, nil].each do |mode|
      assert_raises(ArgumentError) { StarterPath.directory(nil, 'name' => 'ecmo-home', 'mode' => mode) }
    end
    assert_raises(ArgumentError) { StarterPath.file(nil, 'name' => 'ecmo-home', 'mode' => '0750') }
  end

  def test_starter_roles_support_distinct_modes
    remote = Object.new
    def remote.run_command(_command)
      true
    end
    assert_equal %w[ecmo-web 0750], StarterPath.directory(remote, 'name' => 'ecmo-web', 'mode' => '0750')
    assert_equal %w[ecmo-1.txt 0640], StarterPath.file(remote, 'name' => 'ecmo-1.txt', 'mode' => '0640')
  end
end
