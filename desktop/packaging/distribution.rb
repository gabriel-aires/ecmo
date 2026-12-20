# frozen_string_literal: true

require 'digest'
require 'json'
require 'open3'
require 'uri'

module Distribution
  HOMEPAGE = 'https://github.com/gabriel-aires/ecmo'
  LINUX = 'ecmo-libui-linux-x86_64.tar.gz'
  MAC = 'ecmo-desktop-macos-universal.zip'
  WINDOWS = 'ecmo-desktop-windows-x86_64.zip'

  # Generate manifests from specific archives and their actual checksums.
  class Release
    def initialize(version, dir, local: false)
      raise ArgumentError, 'Use a numeric release version such as 0.1.0' unless /\A\d+\.\d+\.\d+\z/.match?(version)

      @version = version
      @dir = File.realpath(dir)
      @local = local
    end

    def cask(mac: false)
      linux = artifact(LINUX, 'ecmo-libui/ecmo')
      platform = if mac
                   apple = artifact(MAC, 'ECMO Desktop.app/Contents/Info.plist')
                   <<~OS
                     on_linux do
                       depends_on arch: :x86_64
                       sha256 "#{linux[:hash]}"
                       url "#{linux[:url]}"
                       binary "ecmo-libui/ecmo", target: "ecmo-desktop"
                     end

                     on_macos do
                       sha256 "#{apple[:hash]}"
                       url "#{apple[:url]}"
                       app "ECMO Desktop.app"
                     end
                   OS
                 else
                   <<~OS
                     sha256 "#{linux[:hash]}"
                     url "#{linux[:url]}"
                     depends_on :linux
                     depends_on arch: :x86_64
                     binary "ecmo-libui/ecmo", target: "ecmo-desktop"
                   OS
                 end
      <<~CASK
        cask "ecmo-desktop" do
          version "#{@version}"
          name "ECMO Desktop"
          desc "Manage Ubuntu hosts over SSH with reviewed Itamae recipes"
          homepage "#{HOMEPAGE}"

        #{platform.gsub(/^(.+)/, '  \1')}end
      CASK
    end

    def scoop
      exe = 'ecmo-desktop.exe'
      download = artifact(WINDOWS, "ecmo-desktop/#{exe}")
      JSON.pretty_generate(
        version: @version, description: 'Manage Ubuntu hosts over SSH with reviewed Itamae recipes',
        homepage: HOMEPAGE, license: 'MPL-2.0', depends: 'git',
        architecture: { '64bit' => download }, extract_dir: 'ecmo-desktop',
        bin: exe, shortcuts: [[exe, 'ECMO Desktop']]
      )
    end

    private

    def artifact(name, entry)
      path = File.join(@dir, name)
      raise ArgumentError, "Missing release archive #{name}" unless File.file?(path)

      command = name.end_with?('.zip') ? %w[unzip -Z1] : %w[tar -tzf]
      entries, status = Open3.capture2(*command, path)
      unless status.success? && entries.lines(chomp: true).include?(entry)
        raise ArgumentError, "#{name} must contain #{entry}"
      end

      url = if @local
              "file://#{URI::DEFAULT_PARSER.escape(path, %r{[^a-zA-Z0-9_./-]})}"
            else
              "#{HOMEPAGE}/releases/download/desktop-v#{@version}/#{name}"
            end
      { url: url, hash: Digest::SHA256.file(path).hexdigest }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  local = ARGV.delete('--local')
  channel, version, directory = ARGV
  abort 'Usage: ruby packaging/distribution.rb brew|brew-mac|scoop VERSION DIST [--local]' unless ARGV.size == 3
  release = Distribution::Release.new(version, directory, local: local)
  case channel
  when 'brew', 'brew-mac' then print release.cask(mac: channel == 'brew-mac')
  when 'scoop' then puts release.scoop
  else abort 'Unknown distribution channel'
  end
end
