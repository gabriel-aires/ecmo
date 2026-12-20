# frozen_string_literal: true

require 'tmpdir'
require 'fileutils'
require 'digest'
require 'rbconfig'
require_relative 'stage'

# Local evaluation bundles. Run with the Ruby used to compile native extensions.
module Package
  extend Stage

  module_function

  NAME = 'ecmo-libui'

  def build
    abort 'Requires x86-64 Linux CRuby' unless RUBY_PLATFORM.start_with?('x86_64-linux')
    abort 'Use CRuby 4.0.9 for this bundle' unless RUBY_VERSION == '4.0.9'

    mkdir_p %w[build dist]
    Dir.mktmpdir('stage-', 'build') do |stage|
      dir = File.join(stage, NAME)
      mkdir dir
      stage_application(dir)
      install 'packaging/launch.sh', "#{dir}/ecmo", mode: 0o755
      ruby_runtime(dir)
      Dir["#{dir}/gems/**/*.so"].each { |lib| strip(lib) }
      system "#{dir}/ecmo", '--check', exception: true
      rm_rf "build/#{NAME}"
      mv dir, "build/#{NAME}"
    end
    archive
  end

  def archive
    path = "dist/#{NAME}-linux-x86_64.tar.gz"
    system 'tar', '-czf', path, '-C', 'build', NAME, exception: true
    File.write("#{path}.sha256", "#{Digest::SHA256.file(path)}  #{File.basename(path)}\n")
    puts path
  end

  def ruby_runtime(dir)
    dest = stage_ruby(dir)
    strip("#{dest}/bin/ruby")
    Dir["#{dest}/**/*.so"].each { |lib| strip(lib) }
  end

  def strip(file)
    system 'strip', '--strip-unneeded', file, exception: true
    system 'patchelf', '--remove-rpath', file, exception: true
  end
end

Dir.chdir(File.expand_path('..', __dir__))
ENV['BUNDLE_GEMFILE'] = File.expand_path('packaging/libui.gemfile')
abort 'Usage: ruby packaging/linux.rb [libui]' unless ARGV.empty? || ARGV == ['libui']
Package.build
