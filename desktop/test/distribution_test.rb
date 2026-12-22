# frozen_string_literal: true

require 'minitest/autorun'
require 'tmpdir'
require 'fileutils'
require_relative '../packaging/release'

class DistributionTest < Minitest::Test
  def setup
    @dir = Dir.mktmpdir
    @key = File.join(@dir, 'fixture')
    @signers = File.join(@dir, 'allowed_signers')
    system('ssh-keygen', '-q', '-t', 'ed25519', '-N', '', '-f', @key, exception: true)
    File.write(@signers, "ecmo-desktop #{File.read("#{@key}.pub")}")
    @release = Distribution::Release.new('0.1.0', @dir, signers: @signers)
  end

  def teardown
    FileUtils.remove_entry(@dir)
  end

  def test_missing_or_malformed_artifacts_stop_generation
    assert_raises(ArgumentError) { Distribution::Release.new('../latest', @dir, local: true) }
    assert_raises(ArgumentError) { Distribution::Release.new('0.1.0', @dir) }
    assert_raises(ArgumentError) { @release.scoop }
    assert_raises(ArgumentError) { @release.linux_cask }
    archive(Distribution::WINDOWS, 'other.exe')
    assert_raises(ArgumentError) { @release.scoop }
  end

  def test_linux_only_and_portable_casks
    digest = archive(Distribution::LINUX, 'ecmo-libui/ecmo')
    linux = @release.linux_cask
    assert_includes linux, digest
    assert_includes linux, 'depends_on :linux'
    assert_includes linux, 'desktop-v0.1.0/'
    local = Distribution::Release.new('0.1.0', @dir, local: true)
    assert_includes local.linux_cask, 'file://'
    assert_raises(ArgumentError) { @release.portable_cask }

    apple = archive(Distribution::MAC_ARM, 'ECMO Desktop.app/Contents/Info.plist')
    assert_raises(ArgumentError) { @release.portable_cask }
    intel = archive(Distribution::MAC_INTEL, 'ECMO Desktop.app/Contents/Info.plist')
    cross_platform = @release.portable_cask
    assert_includes cross_platform, apple
    assert_includes cross_platform, digest
    refute_includes cross_platform, 'depends_on :linux'
    linux_block, mac_block = cross_platform.split('on_macos do')
    assert_includes linux_block, 'on_linux do'
    assert_includes mac_block, 'app "ECMO Desktop.app"'
    arm_block, intel_block = mac_block.split('on_intel do')
    assert_includes arm_block, Distribution::MAC_ARM
    assert_includes intel_block, Distribution::MAC_INTEL
    assert_includes intel_block, intel
    refute_includes mac_block, Distribution::LINUX
    shared = linux.lines.grep(/^  (?:sha256|url|depends_on arch|binary)/)
    assert_equal 4, shared.size
    assert_includes linux_block, shared.map { |line| "  #{line}" }.join
  end

  def test_unsigned_archives_are_local_only
    archive(Distribution::LINUX, 'ecmo-libui/ecmo')
    File.unlink(File.join(@dir, "#{Distribution::LINUX}.sig"))
    assert_raises(ArgumentError) { @release.linux_cask }
    local = Distribution::Release.new('0.1.0', @dir, local: true)
    assert_includes local.linux_cask, 'file://'
  end

  def test_prepare_isolated_release_and_verify_downloads
    archive(Distribution::LINUX, 'ecmo-libui/ecmo')
    output = File.join(@dir, 'release files')
    release = Distribution::ReleaseSet.new('linux', '0.1.0', @signers)
    release.prepare(@dir, output, @key)
    assert release.verify(output)
    assert_equal 4, Dir.children(output).size
    assert_raises(ArgumentError) { release.prepare(@dir, output, @key) }

    extra = File.join(output, 'private')
    File.write(extra, 'not for distribution')
    assert_raises(ArgumentError) { release.verify(output) }
    File.unlink(extra)

    # A separately signed manifest from the wrong build must also fail.
    manifest = File.join(output, 'ecmo-desktop.rb')
    File.write(manifest, 'another build')
    File.unlink("#{manifest}.sig")
    Distribution::Signature.new('0.1.0', manifest).sign(@key)
    assert_raises(ArgumentError) { release.verify(output) }
  end

  def test_partial_or_untrusted_release_never_reaches_destination
    archive(Distribution::WINDOWS, 'ecmo-desktop/ecmo-desktop.exe')
    output = File.join(@dir, 'release')
    assert_raises(ArgumentError) { Distribution::ReleaseSet.new('unknown', '0.1.0', @signers) }
    release = Distribution::ReleaseSet.new('all', '0.1.0', @signers)
    assert_raises(ArgumentError) { release.prepare(@dir, output, @key) }
    refute File.exist?(output)
    release = Distribution::ReleaseSet.new('scoop', '0.1.0', @signers)
    File.write(@signers, "wrong #{File.read("#{@key}.pub")}")
    assert_raises(ArgumentError) { release.prepare(@dir, output, @key) }
    refute File.exist?(output)
    File.write(@signers, "ecmo-desktop #{File.read("#{@key}.pub")}")
    release.prepare(@dir, output, @key)
    assert release.verify(output)
  end

  def test_scoop_hash_and_shortcut
    digest = archive(Distribution::WINDOWS, 'ecmo-desktop/ecmo-desktop.exe')
    manifest = JSON.parse(@release.scoop)
    refute manifest.key?('depends')
    assert_includes manifest.fetch('notes'), 'C:\Program Files\Git'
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
      Distribution::Signature.new('0.1.0', name).sign(@key)
      Digest::SHA256.file(name).hexdigest
    end
  end
end
