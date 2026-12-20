# frozen_string_literal: true

require 'tmpdir'
require 'fileutils'
require 'digest'
require 'rbconfig'
require 'bundler'

# Local evaluation bundles. Run with the Ruby used to compile native extensions.
module Package
  extend FileUtils

  module_function

  NAME = 'ecmo-libui'

  def build
    abort 'Requires x86-64 Linux CRuby' unless RUBY_PLATFORM.start_with?('x86_64-linux')
    abort 'Use CRuby 4.0.9 for this bundle' unless RUBY_VERSION == '4.0.9'

    mkdir_p %w[build dist]
    Dir.mktmpdir('stage-', 'build') do |stage|
      dir = File.join(stage, NAME)
      mkdir dir
      cp_r %w[start.rb engine ui recipes ../LICENSE], dir
      install 'packaging/launch.sh', "#{dir}/ecmo", mode: 0o755
      ruby_runtime(dir)
      gems(dir)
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
    version = RbConfig::CONFIG.fetch('ruby_version')
    src = RbConfig::CONFIG.fetch('rubylibprefix')
    dest = "#{dir}/runtime"
    specs = "gems/#{version}/specifications"
    mkdir_p ["#{dest}/bin", "#{dest}/lib/ruby/#{specs}"]
    cp_r 'vendor/ruby', "#{dest}/notices"
    cp RbConfig.ruby, "#{dest}/bin/ruby"
    cp_r "#{src}/#{version}", "#{dest}/lib/ruby"
    cp_r "#{src}/#{specs}/default", "#{dest}/lib/ruby/#{specs}"
    strip("#{dest}/bin/ruby")
    Dir["#{dest}/**/*.so"].each { |lib| strip(lib) }
  end

  def strip(file)
    system 'strip', '--strip-unneeded', file, exception: true
    system 'patchelf', '--remove-rpath', file, exception: true
  end

  def gems(dir)
    dest = "#{dir}/gems"
    mkdir_p ["#{dest}/gems", "#{dest}/specifications"]
    lock = 'packaging/libui.gemfile.lock'
    cp lock, dir
    Bundler::LockfileParser.new(File.read(lock)).specs.each do |dependency|
      copy_gem(dependency, dest)
    end
    Dir["#{dest}/**/*.so"].each { |lib| strip(lib) }
  end

  def copy_gem(dependency, dest)
    spec = Gem::Specification.find_by_name(dependency.name, dependency.version.to_s)
    return if spec.default_gem?

    cp spec.loaded_from, "#{dest}/specifications"
    base = "#{dest}/gems/#{spec.full_name}"
    cp_r spec.full_gem_path, base
    native_marker(spec, dest, base) unless spec.extensions.empty?
  end

  def native_marker(spec, dest, base)
    # RubyGems installed native libraries under lib/. Keep its completion marker.
    rm_rf "#{base}/ext"
    source = spec.gem_build_complete_path
    marker = source.delete_prefix("#{spec.base_dir}/")
    raise 'Unexpected gem layout' unless marker.start_with?('extensions/')

    target = File.join(dest, marker)
    mkdir_p File.dirname(target)
    cp source, target
  end
end

Dir.chdir(File.expand_path('..', __dir__))
ENV['BUNDLE_GEMFILE'] = File.expand_path('packaging/libui.gemfile')
abort 'Usage: ruby packaging/linux.rb [libui]' unless ARGV.empty? || ARGV == ['libui']
Package.build
