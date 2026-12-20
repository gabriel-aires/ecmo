# frozen_string_literal: true

require 'open3'
require 'fileutils'

# Resolve the native dependency closure on the build host. The extracted
# app must load only macOS system libraries and its own packaged files.
class MacLibraries
  def initialize(resources)
    @root = File.realpath(resources)
    @lib = File.join(@root, 'runtime/lib')
    @sources = {}
  end

  def relocate
    queue = binaries
    until queue.empty?
      file = queue.shift
      changes = dependencies(file).flat_map { |dependency| rewrite(file, dependency, queue) }
      next if changes.empty?

      system 'install_name_tool', *changes, file, exception: true
      system 'codesign', '--force', '--sign', '-', file, exception: true
    end
    verify
  end

  def verify
    binaries.each do |file|
      dependencies(file).each do |path|
        next if path.start_with?('/usr/lib/', '/System/Library/')

        actual = path.sub(%r{\A@loader_path/}, '')
        resolved = File.realpath(actual, File.dirname(file))
        abort "External library #{path} in #{file}" unless path.start_with?('@loader_path/') &&
                                                           resolved.start_with?("#{@root}/")
      end
    end
  end

  private

  def binaries
    [File.join(@root, 'runtime/bin/ruby'), *Dir["#{@root}/**/*.{bundle,dylib}"]]
  end

  def dependencies(file)
    output, status = Open3.capture2('otool', '-arch', RbConfig::CONFIG.fetch('host_cpu'), '-L', file)
    abort "Cannot inspect #{file}" unless status.success?

    lines = output.lines.drop(1)
    lines.shift if file.end_with?('.dylib') # LC_ID_DYLIB is the library's own name
    lines.filter_map { |line| line.strip[/\A(.+) \(compatibility version/, 1] }
  end

  def rewrite(file, path, queue)
    return [] if path.start_with?('/usr/lib/', '/System/Library/', '@loader_path/')

    source = path.sub(%r{\A@rpath/}, "#{RbConfig::CONFIG.fetch('libdir')}/")
    target = stage_library(File.realpath(source), queue)
    relative = Pathname(target).relative_path_from(Pathname(File.dirname(file)))
    ['-change', path, "@loader_path/#{relative}"]
  end

  def stage_library(source, queue)
    target = File.join(@lib, File.basename(source))
    return target if @sources[target] == source

    abort "Conflicting library #{source}" if File.exist?(target)

    FileUtils.cp(source, target)
    File.chmod(0o755, target)
    @sources[target] = source
    queue << target
    target
  end
end
