# frozen_string_literal: true

require 'minitest/autorun'
require_relative '../engine/scaffold'

class RepositoryTest < Minitest::Test
  def setup
    @path = Dir.mktmpdir
    @repo = Ecmo::Scaffold.create(@path, %w[oak pine])
  end

  def teardown
    FileUtils.remove_entry(@path)
  end

  def test_invalid_source_and_host_names
    Dir.mktmpdir do |empty|
      assert_raises(Ecmo::Problem) { Ecmo::Scaffold.create(empty, []) }
      assert_raises(Ecmo::Problem) { Ecmo::Repository.new(empty) }
      assert_raises(Ecmo::Problem) { Ecmo::Repository.new(File.join(empty, 'missing')) }
      File.symlink(@path, File.join(empty, 'hosts'))
      assert_raises(Ecmo::Problem) { Ecmo::Scaffold.add_host(empty, 'oak') }
    end
    assert_raises(Ecmo::Problem) { @repo.save_parameters('missing', '{}') }
    refute @repo.parameters_current?('missing')
  end

  def test_invalid_blobs_and_size_limit
    ["bad\0", "ab\u202ecd", 'a' * Ecmo::Repository::MAX_BYTES].each do |content|
      File.write(File.join(@path, 'note'), content)
      commit
      assert_raises(Ecmo::Problem) { Ecmo::Repository.new(@path) }
    end
  end

  def test_single_recipe_without_role_or_node
    entry = File.join(@path, 'hosts', 'oak')
    FileUtils.remove_entry(entry)
    Dir.mkdir(entry)
    File.write(File.join(entry, 'rotate.rb'), '# manually selected')
    commit
    repo = Ecmo::Repository.new(@path)
    assert_equal ['rotate.rb'], repo.recipes('oak')
    repo.materialize('oak', 'rotate.rb') do |file, nodes|
      assert_equal '# manually selected', File.read(file)
      assert_empty nodes
    end
    repo.save_parameters('oak', '{}')
    refute repo.parameters_current?('oak')
    assert_raises(Ecmo::Problem) { repo.materialize('oak', 'rotate.rb') }
  end

  def test_oversize_parameter_draft_is_rejected
    oversized = JSON.generate(value: 'a' * Ecmo::Repository::MAX_BYTES)
    assert_raises(Ecmo::Problem) { @repo.save_parameters('oak', oversized) }
    assert @repo.parameters_current?('oak')
  end

  def test_absent_host_tree_blocks_draft
    FileUtils.remove_entry(File.join(@path, 'hosts'))
    refute @repo.parameters_current?('pine')
    commit
    assert_raises(Ecmo::Problem) { Ecmo::Repository.new(@path) }
  end

  private

  def commit
    Ecmo::Repository.git(@path, 'add', '-A')
    Ecmo::Repository.git(@path, '-c', 'user.name=Lab', '-c', 'user.email=lab@localhost', 'commit', '-m', 'test')
  end
end
