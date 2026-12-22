# frozen_string_literal: true

require 'fileutils'
require 'open3'

module Stage
  # Never ship a checkout's untracked files, even ignored local configuration.
  module ApplicationFiles
    PATHS = %w[start.rb engine ui recipes ../LICENSE packaging/libui.gemfile.lock].freeze

    module_function

    def copy(destination)
      files = tracked_files
      files.each do |source|
        unless File.file?(source) && !File.symlink?(source) && File.realpath(source) == File.expand_path(source)
          raise 'Expected regular application files'
        end

        relative = source.start_with?('../', 'packaging/') ? File.basename(source) : source
        target = File.join(destination, relative)
        FileUtils.mkdir_p(File.dirname(target))
        FileUtils.cp(source, target)
      end
    end

    def tracked_files
      command = %w[git diff --quiet HEAD --]
      raise 'Commit application changes before packaging' unless system(*command, *PATHS)

      names, status = Open3.capture2('git', 'ls-files', '-z', '--error-unmatch', '--', *PATHS, binmode: true)
      raise 'Build from a complete ECMO checkout' unless status.success?

      names.split("\0")
    end
  end
end
