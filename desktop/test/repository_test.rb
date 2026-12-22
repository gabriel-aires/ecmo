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
    ["bad\0", "ab\u202ecd", 'a' * Ecmo::Git::MAX_BYTES].each do |content|
      File.write(File.join(@path, 'note'), content)
      commit
      assert_raises(Ecmo::Problem) { Ecmo::Repository.new(@path) }
    end
  end

  def test_portable_host_and_path_rules
    %w[con NUL.rb prn.txt COM1 lpt9 aux trailing.].each do |name|
      assert_raises(Ecmo::Problem) { Ecmo::Git.parse_entry("100644 blob abc 1\troles/#{name}") }
      assert_raises(Ecmo::Problem) { Ecmo::Scaffold.add_host(@path, name) }
    end
    assert_raises(Ecmo::Problem) { Ecmo::Git.check_paths(%w[hosts/Oak/a.rb hosts/oak/b.rb]) }
    assert_raises(Ecmo::Problem) { Ecmo::Scaffold.add_host(@path, 'OAK', available: @repo.files.keys) }
    assert_raises(Ecmo::Problem) { Ecmo::Scaffold.validate_names(%w[West west]) }
    assert Ecmo::Git.portable_name?('console.rb')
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
    oversized = JSON.generate(value: 'a' * Ecmo::Git::MAX_BYTES)
    assert_raises(Ecmo::Problem) { @repo.save_parameters('oak', oversized) }
    assert @repo.parameters_current?('oak')
  end

  def test_first_draft_must_fit_the_same_file_limit_as_a_committed_tree
    node = File.join(@path, 'hosts/oak/node.json')
    File.unlink(node)
    (Ecmo::Git::MAX_FILES - @repo.files.size + 1).times { |index| File.write(File.join(@path, "file#{index}"), '') }
    commit
    repo = Ecmo::Repository.new(@path)
    assert_equal Ecmo::Git::MAX_FILES, repo.files.size
    assert_raises(Ecmo::Problem) { repo.save_parameters('oak', '{}') }
    refute File.exist?(node)
    repo.save_parameters('pine', '{}')
    assert_equal '{}', File.read(File.join(@path, 'hosts/pine/node.json'))
  end

  def test_first_draft_cannot_introduce_a_case_collision
    other = 'hosts/oak/Node.json'
    Ecmo::Git.run(@path, 'mv', 'hosts/oak/node.json', other)
    commit
    repo = Ecmo::Repository.new(@path)

    error = assert_raises(Ecmo::Problem) { repo.save_parameters('oak', '{}') }
    assert_match(/casing/, error.message)
    assert_equal @repo.parameters('oak'), File.read(File.join(@path, other))
    assert_empty Ecmo::Git.run(@path, 'status', '--porcelain')
  end

  def test_draft_must_also_be_reviewable_text
    assert_raises(Ecmo::Problem) { @repo.save_parameters('oak', JSON.generate(label: "a\u202eb")) }
    assert @repo.parameters_current?('oak')
  end

  def test_git_batch_records_have_exact_byte_boundaries
    entries = [Ecmo::Git::Entry.new('note', 'abc', 2), Ecmo::Git::Entry.new('empty', 'def', 0)]
    batch = "abc blob 2\né\ndef blob 0\n\n"
    assert_equal({ 'note' => 'é', 'empty' => '' }, Ecmo::Git.unpack(entries, batch))
    [batch.chop, batch.sub('abc', 'def'), batch.sub("é\n", 'x'), "#{batch}extra"].each do |data|
      assert_raises(Ecmo::Problem) { Ecmo::Git.unpack(entries, data) }
    end
  end

  def test_empty_commit_has_no_hosts
    Dir.mktmpdir do |dir|
      Ecmo::Git.run(dir, 'init', '--template=')
      Ecmo::Git.run(dir, '-c', 'user.name=Lab', '-c', 'user.email=lab@localhost', 'commit', '--allow-empty', '-m',
                    'test')
      error = assert_raises(Ecmo::Problem) { Ecmo::Repository.new(dir) }
      assert_match(/No hosts/, error.message)
    end
  end

  def test_absent_host_tree_blocks_draft
    FileUtils.remove_entry(File.join(@path, 'hosts'))
    refute @repo.parameters_current?('pine')
    commit
    assert_raises(Ecmo::Problem) { Ecmo::Repository.new(@path) }
  end

  def test_links_are_never_materialized
    File.symlink('/etc/passwd', File.join(@path, 'roles/link.rb'))
    commit
    assert_raises(Ecmo::Problem) { Ecmo::Repository.new(@path) }
  end

  def test_roles_are_ordered_unique_existing_names_and_optional_for_standalone_recipes
    assert_equal %w[backups identity], @repo.role_names
    ['[]', '{"roles":null}', '{"roles":["../x"]}', '{"roles":["unknown"]}',
     '{"roles":["identity","identity"]}', '{"roles":[],"roles":[]}'].each do |invalid|
      assert_raises(Ecmo::Problem) { @repo.save_parameters('oak', invalid) }
    end
    assert_equal({}, @repo.validate_parameters('{}'))
    assert_equal [], @repo.validate_parameters('{"roles":[]}')['roles']
    assert @repo.parameters_current?('oak')
  end

  def test_draft_never_follows_a_link
    file = File.join(@path, 'hosts/oak/node.json')
    File.rename(file, "#{file}.copy")
    File.symlink("#{file}.copy", file)
    assert_raises(Ecmo::Problem) { @repo.save_parameters('oak', '{}') }
    assert_equal @repo.parameters('oak'), File.read("#{file}.copy")
  end

  private

  def commit
    Ecmo::Git.run(@path, 'add', '-A')
    Ecmo::Git.run(@path, '-c', 'user.name=Lab', '-c', 'user.email=lab@localhost', 'commit', '-m', 'test')
  end
end
