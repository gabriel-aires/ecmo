# frozen_string_literal: true

require_relative 'stage'
require_relative 'macos_libraries'

# Build one architecture at a time on a native runner.
module MacPackage
  extend Stage

  module_function

  APP = 'build/ECMO Desktop.app'
  CONTENTS = "#{APP}/Contents".freeze
  RESOURCES = "#{CONTENTS}/Resources".freeze

  def build(version)
    abort 'Use macOS Ruby 4.0.9' unless RUBY_PLATFORM.include?('darwin') && RUBY_VERSION == '4.0.9'
    abort 'Use a numeric version' unless /\A\d+\.\d+\.\d+\z/.match?(version)

    mkdir_p %w[build dist]
    mkdir APP
    mkdir_p ["#{CONTENTS}/MacOS", RESOURCES]
    write_plist(version)
    stage_application(RESOURCES)
    stage_ruby(RESOURCES)
    MacLibraries.new(RESOURCES).relocate
    install 'packaging/macos.sh', "#{CONTENTS}/MacOS/ecmo", mode: 0o755
    system 'plutil', '-lint', "#{CONTENTS}/Info.plist", exception: true
    system 'ditto', '-c', '-k', '--keepParent', APP,
           "dist/ecmo-desktop-macos-#{RbConfig::CONFIG.fetch('host_cpu')}.zip", exception: true
  end

  def write_plist(version)
    File.write("#{CONTENTS}/Info.plist", <<~XML)
      <?xml version="1.0" encoding="UTF-8"?>
      <plist version="1.0">
      <dict>
        <key>CFBundleIdentifier</key><string>io.github.gabriel-aires.ecmo</string>
        <key>CFBundleName</key><string>ECMO Desktop</string>
        <key>CFBundleExecutable</key><string>ecmo</string>
        <key>CFBundlePackageType</key><string>APPL</string>
        <key>CFBundleShortVersionString</key><string>#{version}</string>
        <key>CFBundleVersion</key><string>#{version}</string>
        <key>NSHighResolutionCapable</key><true/>
      </dict>
      </plist>
    XML
  end
end

MacPackage.build(ARGV.fetch(0))
