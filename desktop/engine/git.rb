# frozen_string_literal: true

require 'open3'
require 'stringio'
require 'tmpdir'
require_relative 'problem'

module Ecmo
  # Read committed blobs without running checkout filters, hooks or lazy fetches.
  module Git
    # The byte count from ls-tree determines how much of the batch belongs to each path.
    Entry = Data.define(:path, :id, :size)
    MAX_FILES = 512
    MAX_BYTES = 2 * 1024 * 1024
    EXECUTABLE = Gem.win_platform? ? 'C:/Program Files/Git/cmd/git.exe' : '/usr/bin/git'

    module_function

    def environment
      clean = { 'PATH' => File.dirname(EXECUTABLE), 'LC_ALL' => 'C', 'GIT_CONFIG_NOSYSTEM' => '1',
                'GIT_CONFIG_GLOBAL' => File::NULL, 'GIT_TERMINAL_PROMPT' => '0',
                'GIT_ALLOW_PROTOCOL' => '', 'GIT_NO_REPLACE_OBJECTS' => '1' }
      clean.merge!(ENV.slice('SystemRoot', 'TEMP', 'TMP')) if Gem.win_platform?
      clean
    end

    def run(dir, *, input: '', env: {})
      data, _, status = Open3.capture3(environment.merge(env), EXECUTABLE, '-c', 'core.hooksPath=/dev/null',
                                       '-c', 'core.autocrlf=false', '-C', dir, *,
                                       unsetenv_others: true, stdin_data: input, binmode: true)
      raise Problem, 'Cannot read Git data. Use a complete local clone with a committed HEAD.' unless status.success?

      data
    rescue Errno::ENOENT
      raise Problem, 'Install Git and check the repository path.'
    end

    def head(path)
      revision = run(path, 'rev-parse', '--verify', 'HEAD').strip
      return revision if /\A(?:[a-f0-9]{40}|[a-f0-9]{64})\z/.match?(revision)

      raise Problem, 'Use a full SHA-1 or SHA-256 Git revision.'
    end

    def read_tree(objects, revision)
      Dir.mktmpdir('ecmo-objects-') do |dir|
        format = revision.size == 64 ? 'sha256' : 'sha1'
        run(dir, 'init', '--bare', '--template=', "--object-format=#{format}")
        read_blobs(dir, revision, { 'GIT_OBJECT_DIRECTORY' => objects })
      end
    end

    def read_blobs(dir, revision, env)
      raw = run(dir, 'ls-tree', '-rlz', revision, env: env)
      entries = raw.split("\0").map { |record| parse_entry(record) }
      check_size(entries.map(&:size))
      check_paths(entries.map(&:path))
      return {} if entries.empty?

      ids = entries.map(&:id).join("\n")
      data = run(dir, 'cat-file', '--batch', input: "#{ids}\n", env: env)
      unpack(entries, data)
    end

    # Validate directory components too. A case-insensitive checkout can merge
    # two distinct host trees even if their leaf filenames never collide.
    def check_paths(paths)
      seen = {}
      paths.each { |path| check_path_components(path, seen) }
    end

    def check_path_components(path, seen)
      prefix = ''
      path.split('/').each do |part|
        prefix = "#{prefix}/#{part}"
        original = seen[prefix.downcase] ||= prefix
        raise Problem, 'Use consistent filename casing in this repository.' if original != prefix
      end
    end

    def check_size(sizes)
      return if sizes.size <= MAX_FILES && sizes.sum <= MAX_BYTES

      raise Problem, 'Use a dedicated IaC repository with at most 512 files and 2 MiB of text.'
    end

    def parse_entry(record)
      info, name = record.split("\t", 2)
      mode, type, id, size = info.split
      unless %w[100644 100755].include?(mode) && type == 'blob' &&
             name.split('/').all? { |part| portable_name?(part) || %w[.gitignore .gitattributes].include?(part) }
        raise Problem, 'Use plain text files with simple names. Links, submodules and hidden files are excluded.'
      end

      Entry.new(name, id, Integer(size))
    end

    def portable_name?(part)
      HOST_NAME.match?(part) && !part.end_with?('.') && !/\A(?:con|prn|aux|nul|com\d|lpt\d)(?:\.|\z)/i.match?(part)
    end

    # --batch records have a header, an exact byte count and a separate newline.
    def unpack(entries, data)
      stream = StringIO.new(data.b)
      files = entries.to_h { |entry| [entry.path, read_blob(stream, entry)] }
      raise Problem, 'Unexpected Git snapshot data.' unless stream.eof? && files.size == entries.size

      files
    end

    def read_blob(stream, entry)
      size = entry.size
      header = stream.gets
      text = stream.read(size)
      raise Problem, 'Incomplete Git snapshot.' unless header == "#{entry.id} blob #{size}\n" && stream.getc == "\n"

      check_text(text.force_encoding('UTF-8'))
      text.freeze
    end

    def check_text(value)
      return if value.valid_encoding? && !value.match?(/[\x00-\x08\x0b\x0c\x0e-\x1f\x7f\u202a-\u202e\u2066-\u2069]/)

      raise Problem, 'Only UTF-8 text without binary data or direction overrides can be reviewed.'
    end
  end
end
