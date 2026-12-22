# frozen_string_literal: true

require 'tmpdir'
require 'fileutils'
require_relative 'distribution'

module Distribution
  # Stage only named artifacts. Generate metadata from the verified copies.
  # Verification also checks that the manifest describes these exact archives.
  class ReleaseSet
    CHANNELS = {
      'linux' => [LINUX],
      'brew' => [LINUX, MAC_ARM, MAC_INTEL],
      'scoop' => [WINDOWS],
      'all' => [LINUX, MAC_ARM, MAC_INTEL, WINDOWS]
    }.freeze

    def initialize(channel, version, signers)
      @archives = CHANNELS.fetch(channel) { raise ArgumentError, 'Choose linux, brew, scoop or all' }
      @version = version
      @signers = File.expand_path(signers)
    end

    def prepare(source, destination, key)
      parent = File.dirname(File.expand_path(destination))
      raise ArgumentError, 'Choose a new output directory' if File.exist?(destination) || File.symlink?(destination)

      Dir.mktmpdir('ecmo-release-', parent) do |tmp|
        stage = File.join(tmp, 'assets')
        Dir.mkdir(stage, 0o700)
        @archives.each { |name| stage_archive(source, stage, name, key) }
        manifests(stage).each do |name, content|
          File.binwrite(File.join(stage, name), content)
          sign(stage, name, key)
        end
        verify(stage)
        File.rename(stage, destination)
      end
    end

    def verify(directory)
      expected = manifests(directory)
      expected.each do |name, content|
        file = File.join(directory, name)
        Signature.new(@version, file).verify(@signers)
        raise ArgumentError, "Archive metadata mismatch in #{name}" unless File.binread(file) == content
      end
      names = @archives + expected.keys
      files = names + names.map { |name| "#{name}.sig" }
      raise ArgumentError, 'Unexpected files in release directory' unless Dir.children(directory).sort == files.sort

      true
    end

    private

    def stage_archive(source, stage, name, key)
      file = File.join(source, name)
      raise ArgumentError, "Missing regular file #{name}" unless File.file?(file) && !File.symlink?(file)

      FileUtils.copy_file(file, File.join(stage, name))
      sign(stage, name, key)
    end

    def sign(directory, name, key)
      signature = Signature.new(@version, File.join(directory, name))
      signature.sign(key)
      signature.verify(@signers)
    end

    def manifests(directory)
      release = Release.new(@version, directory, signers: @signers)
      files = {}
      files['ecmo-desktop.json'] = "#{release.scoop}\n" if @archives.include?(WINDOWS)
      if @archives.include?(LINUX)
        files['ecmo-desktop.rb'] = @archives.include?(MAC_ARM) ? release.portable_cask : release.linux_cask
      end
      files
    end
  end
end

if $PROGRAM_NAME == __FILE__
  action, channel, version, dir, output, key = ARGV
  unless (action == 'prepare' && ARGV.size == 6) || (action == 'verify' && ARGV.size == 4)
    abort "Usage: release.rb prepare CHANNEL VERSION SOURCE OUTPUT KEY\n       release.rb verify CHANNEL VERSION DIR"
  end
  begin
    signers = ENV.fetch('ECMO_RELEASE_SIGNERS') { abort 'Set ECMO_RELEASE_SIGNERS to a trusted file' }
    release = Distribution::ReleaseSet.new(channel, version, signers)
    action == 'prepare' ? release.prepare(dir, output, key) : release.verify(dir)
    puts "Verified #{channel} v#{version} in #{output || dir}"
  rescue ArgumentError, SystemCallError => e
    abort "Release stopped. #{e.message}"
  end
end
