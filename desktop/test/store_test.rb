# frozen_string_literal: true

require 'minitest/autorun'
require 'tmpdir'
require_relative '../engine/store'

class StoreTest < Minitest::Test
  def test_old_history_survives_upgrade_and_reopen
    Dir.mktmpdir do |dir|
      store = Ecmo::Store.new(dir)
      store.save_host('oak')
      store.record(path: nil, host: 'oak', action: 'Apply', recipe: 'a.rb', revision: 'abc',
                   message: Ecmo::Store::UNCONFIRMED)
      store.close
      Sequel.sqlite(File.join(dir, 'desktop.sqlite3')) do |db|
        db.drop_column(:runs, :duration_ms)
        db.drop_column(:runs, :status)
      end
      2.times do
        store = Ecmo::Store.new(dir)
        assert_equal ['oak'], store.saved_hosts
        event = store.history(nil, 'oak').fetch(0)
        assert_equal Ecmo::Store::UNCONFIRMED, event.message
        assert_nil event.duration_ms
        assert_nil event.status
        store.close
      end
    end
  end

  def test_windows_check_fails_closed_when_policy_blocks_the_script
    storage = Ecmo::PrivateStorage.new('C:/Example Folder')
    def storage.system(*, **)
      nil
    end
    error = assert_raises(Ecmo::Problem) { storage.send(:check_windows_directory, 'C:/Example Folder') }
    assert_match(/PowerShell policy/, error.message)
  end

  def test_unusable_data_directory_is_reported_without_overwriting_a_file
    Dir.mktmpdir do |dir|
      path = File.join(dir, 'state')
      File.write(path, 'existing data')
      error = assert_raises(Ecmo::Problem) { Ecmo::Store.new(path) }
      assert_match(/permissions/, error.message)
      assert_equal 'existing data', File.read(path)
    end
  end

  def test_linked_directory_is_rejected_before_creating_a_database
    Dir.mktmpdir do |dir|
      link = File.join(dir, 'alias')
      File.symlink(dir, link)
      assert_raises(Ecmo::Problem) { Ecmo::Store.new(link) }
      refute File.exist?(File.join(dir, 'desktop.sqlite3'))
    end
  end

  def test_approval_storage_must_be_private_before_sqlite_opens_it
    Dir.mktmpdir do |dir|
      path = File.join(dir, 'desktop.sqlite3')
      store = Ecmo::Store.new(dir)
      store.close
      assert_equal 0o600, File.stat(path).mode & 0o777
      File.chmod(0o644, path)
      assert_raises(Ecmo::Problem) { Ecmo::Store.new(dir) }
      assert_equal 0o644, File.stat(path).mode & 0o777
      File.chmod(0o600, path)
      File.link(path, File.join(dir, 'second-name'))
      assert_raises(Ecmo::Problem) { Ecmo::Store.new(dir) }
    end
  end

  def test_sqlite_sidecar_links_are_rejected_before_recovery
    Dir.mktmpdir do |dir|
      path = File.join(dir, 'desktop.sqlite3')
      %w[journal wal shm].each do |suffix|
        link = "#{path}-#{suffix}"
        File.symlink('absent', link)
        assert_raises(Ecmo::Problem) { Ecmo::Store.new(dir) }
        refute File.exist?(path)
        File.unlink(link)
      end
    end
  end

  def test_rejects_public_directory_and_linked_database
    Dir.mktmpdir do |dir|
      File.chmod(0o755, dir)
      assert_raises(Ecmo::Problem) { Ecmo::Store.new(dir) }
      File.chmod(0o700, dir)
      File.symlink('other', File.join(dir, 'desktop.sqlite3'))
      assert_raises(Ecmo::Problem) { Ecmo::Store.new(dir) }
    end
  end

  def test_history_is_scoped_and_bounded
    Dir.mktmpdir do |dir|
      store = Ecmo::Store.new(dir)
      assert_raises(Ecmo::Problem) { store.save_host('../outside') }
      outcome = { path: nil, action: 'Inspect', recipe: '', revision: '' }
      store.record(**outcome, host: 'pine', message: 'unrelated')
      101.times { |index| store.record(**outcome, host: 'oak', message: index.to_s) }
      history = store.history(nil, 'oak')
      assert_equal 100, history.length
      assert_equal '100', history.first.message
      assert_equal '1', history.last.message
      assert_equal 'unrelated', store.history(nil, 'pine').first.message
    ensure
      store&.close
    end
  end
end
