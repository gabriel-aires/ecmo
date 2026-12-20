# frozen_string_literal: true

require 'minitest/autorun'
require 'tmpdir'
require 'fileutils'
require_relative '../packaging/distribution'

class DistributionTest < Minitest::Test
  def setup
    @dir = Dir.mktmpdir
    @release = Distribution::Release.new('0.1.0', @dir)
  end

  def teardown
    FileUtils.remove_entry(@dir)
  end

  def test_missing_or_malformed_artifacts_stop_generation
    assert_raises(ArgumentError) { Distribution::Release.new('../latest', @dir) }
    assert_raises(ArgumentError) { @release.scoop }
    assert_raises(ArgumentError) { @release.cask }
    archive(Distribution::WINDOWS, 'other.exe')
    assert_raises(ArgumentError) { @release.scoop }
  end

  def test_linux_only_and_portable_casks
    digest = archive(Distribution::LINUX, 'ecmo-libui/ecmo')
    assert_includes @release.cask, digest
    assert_includes @release.cask, 'depends_on :linux'
    assert_includes @release.cask, 'desktop-v0.1.0/'
    local = Distribution::Release.new('0.1.0', @dir, local: true)
    assert_includes local.cask, 'file://'
    assert_raises(ArgumentError) { @release.cask(mac: true) }

    apple = archive(Distribution::MAC, 'ECMO Desktop.app/Contents/Info.plist')
    cross_platform = @release.cask(mac: true)
    assert_includes cross_platform, apple
    assert_includes cross_platform, digest
    refute_includes cross_platform, 'depends_on :linux'
  end

  def test_scoop_hash_and_shortcut
    digest = archive(Distribution::WINDOWS, 'ecmo-desktop/ecmo-desktop.exe')
    manifest = JSON.parse(@release.scoop)
    assert_equal digest, manifest.dig('architecture', '64bit', 'hash')
    assert_equal 'ecmo-desktop.exe', manifest.fetch('bin')
    assert_equal [['ecmo-desktop.exe', 'ECMO Desktop']], manifest.fetch('shortcuts')
  end

  private

  # Fixtures only check manifest shape. They contain no executable programs.
  def archive(name, entry)
    Dir.chdir(@dir) do
      FileUtils.mkdir_p(File.dirname(entry))
      File.write(entry, 'fixture')
      command = name.end_with?('.zip') ? %w[zip -q] : %w[tar -czf]
      system(*command, name, entry, exception: true)
      Digest::SHA256.file(name).hexdigest
    end
  end
end
