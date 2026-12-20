# frozen_string_literal: true

require 'bundler'
require 'fileutils'

# All targets stage exactly the runtime bundle selected on the build machine.
module Stage
  include FileUtils

  def stage_application(dir)
    unless File.realpath(Bundler.default_gemfile) == File.realpath('packaging/libui.gemfile')
      abort 'Build with the runtime Gemfile'
    end

    cp_r %w[start.rb engine ui recipes ../LICENSE], dir
    cp_r 'vendor/ruby', "#{dir}/notices"
    dest = "#{dir}/gems"
    mkdir_p ["#{dest}/gems", "#{dest}/specifications"]
    lock = 'packaging/libui.gemfile.lock'
    cp lock, dir
    # The lock contains several native variants. Only stage this runtime's resolution.
    Bundler.load.specs.each { |spec| copy_gem(spec, dest) }
  end

  def stage_ruby(dir)
    version = RbConfig::CONFIG.fetch('ruby_version')
    src = RbConfig::CONFIG.fetch('rubylibprefix')
    dest = "#{dir}/runtime"
    specs = "gems/#{version}/specifications"
    mkdir_p ["#{dest}/bin", "#{dest}/lib/ruby/#{specs}"]
    cp RbConfig.ruby, "#{dest}/bin"
    cp_r "#{src}/#{version}", "#{dest}/lib/ruby"
    cp_r "#{src}/#{specs}/default", "#{dest}/lib/ruby/#{specs}"
    dest
  end

  def copy_gem(spec, dest)
    return if spec.default_gem? || spec.name == 'bundler'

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
