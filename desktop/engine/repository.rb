# frozen_string_literal: true

require 'open3'
require 'tmpdir'
require 'tempfile'
require 'fileutils'
require 'digest'
require 'json'
require_relative 'problem'

module Ecmo
  # Treat the checkout as data. Never use git checkout, archive attributes,
  # filters, hooks, or local filesystem paths for executing reviewed files.
  class Repository
    MAX_FILES = 512
    MAX_BYTES = 2 * 1024 * 1024
    attr_reader :path, :revision, :files, :digest

    class << self
      def git(dir, *, input: '', env: {})
        clean = { 'PATH' => '/usr/bin:/bin', 'LC_ALL' => 'C', 'GIT_CONFIG_NOSYSTEM' => '1',
                  'GIT_CONFIG_GLOBAL' => File::NULL, 'GIT_TERMINAL_PROMPT' => '0',
                  'GIT_ALLOW_PROTOCOL' => '', 'GIT_NO_REPLACE_OBJECTS' => '1' }
        data, _, status = Open3.capture3(clean.merge(env), 'git', '-c', 'core.hooksPath=/dev/null',
                                         '-C', dir, *, unsetenv_others: true, stdin_data: input, binmode: true)
        raise Problem, 'Cannot read Git data. Use a complete local clone with a committed HEAD.' unless status.success?

        data
      rescue Errno::ENOENT
        raise Problem, 'Install Git and check the repository path.'
      end
    end

    def initialize(path)
      @path = File.realpath(path)
      git_dir = File.join(@path, '.git')
      unless File.directory?(git_dir) && !File.symlink?(git_dir)
        raise Problem, 'Choose the root of a regular local Git clone.'
      end

      @revision = self.class.git(@path, 'rev-parse', '--verify', 'HEAD').strip
      unless /\A(?:[a-f0-9]{40}|[a-f0-9]{64})\z/.match?(@revision)
        raise Problem,
              'Use a full SHA-1 or SHA-256 Git revision.'
      end

      @files = read_tree(File.join(git_dir, 'objects')).freeze
      @entries = index_recipes
      raise Problem, 'No hosts found. Add hosts/<alias>/default.rb and commit.' if hosts.empty?

      @digest = Digest::SHA256.hexdigest(JSON.generate(@files))
    rescue SystemCallError
      raise Problem, 'Cannot open this repository. Check the folder and permissions.'
    end

    def hosts
      @entries.keys.sort
    end

    def recipes(host)
      @entries.fetch(host, []).sort_by { |name| [name == 'default.rb' ? 0 : 1, name] }
    end

    def identity
      { path: path, revision: revision, digest: digest }
    end

    def parameters(host)
      files.fetch("hosts/#{host}/node.json", "{}\n")
    end

    def validate_parameters(text)
      data = JSON.parse(text, allow_duplicate_key: false)
      raise Problem, 'Host parameters must be a JSON object.' unless data.is_a?(Hash)
      return data unless data.key?('roles')

      roles = data['roles']
      raise Problem, 'Use a unique list of existing role names from roles/<name>/default.rb.' unless valid_roles?(roles)

      data
    rescue JSON::ParserError
      raise Problem, 'Check node.json syntax and remove duplicate keys.'
    end

    def role_names
      @role_names ||= files.keys.filter_map { |name| name[%r{\Aroles/([a-zA-Z0-9][\w-]*)/default\.rb\z}, 1] }.sort
    end

    def parameters_current?(host)
      return false unless hosts.include?(host)

      relative = "hosts/#{host}/node.json"
      file = File.join(path, relative)
      dir = File.dirname(file)
      return false unless File.realpath(dir) == dir && !File.symlink?(file)
      return !File.exist?(file) unless files.key?(relative)

      expected = files.fetch(relative).b
      File.file?(file) && File.binread(file, expected.bytesize + 1) == expected
    rescue SystemCallError
      false
    end

    # Write a draft only. Never commit automatically or replace local edits.
    def save_parameters(host, text)
      raise Problem, 'Select a repository host first.' unless hosts.include?(host)

      validate_parameters(text)
      raise Problem, 'HEAD changed. Reload before editing.' unless self.class.new(path).identity == identity

      relative = "hosts/#{host}/node.json"
      raise Problem, 'These edits exceed the repository size limit of 2 MiB.' if exceeds_limit?(relative, text)

      file = File.join(path, relative)
      unless parameters_current?(host)
        raise Problem, 'Local node.json differs from HEAD. Commit or move your local changes first.'
      end

      write_draft(file, text, files.key?(relative))
    rescue SystemCallError
      raise Problem, 'Cannot write node.json. Check the host folder, permissions and local changes.'
    end

    def materialize(host, recipe)
      raise Problem, 'Choose a committed recipe for this host.' unless recipes(host).include?(recipe)
      raise Problem, 'Commit or discard local node.json changes and reload.' unless parameters_current?(host)

      validate_parameters(parameters(host))

      Dir.mktmpdir('ecmo-snapshot-') do |dir|
        write_snapshot(dir)
        root = File.join(dir, 'hosts', host)
        node = File.join(root, 'node.json')
        yield File.join(root, recipe), File.exist?(node) ? [node] : []
      end
    end

    private

    def exceeds_limit?(relative, text)
      text.bytesize + files.except(relative).values.sum(&:bytesize) > MAX_BYTES
    end

    def write_snapshot(dir)
      files.each do |name, content|
        file = File.join(dir, name)
        FileUtils.mkdir_p(File.dirname(file), mode: 0o700)
        File.open(file, 'wx', 0o600) { |io| io.write(content) }
      end
    end

    def write_draft(file, text, replace)
      dir = File.dirname(file)
      if replace
        Tempfile.create('ecmo-', dir) do |tmp|
          tmp.write(text)
          tmp.flush
          File.rename(tmp.path, file)
        end
      else
        File.open(file, 'wx', 0o600) { |io| io.write(text) }
      end
    end

    def valid_roles?(roles)
      roles.is_a?(Array) && roles.uniq == roles && (roles - role_names).empty?
    end

    def index_recipes
      files.keys.each_with_object({}) do |name, entries|
        next unless (match = %r{\Ahosts/([^/]+)/([\w.-]+\.rb)\z}.match(name))

        (entries[match[1]] ||= []) << match[2]
      end
    end

    # Read objects in an isolated bare repo so local config cannot trigger a
    # lazy fetch or external object filters. Keep file count and contents bounded.
    def read_tree(objects)
      Dir.mktmpdir('ecmo-objects-') do |dir|
        format = revision.size == 64 ? 'sha256' : 'sha1'
        self.class.git(dir, 'init', '--bare', '--template=', "--object-format=#{format}")
        env = { 'GIT_OBJECT_DIRECTORY' => objects }
        raw = self.class.git(dir, 'ls-tree', '-rlz', revision, env: env)
        entries = raw.split("\0").map { |record| parse_entry(record) }
        if entries.size > MAX_FILES || entries.sum { |_, _, size| size } > MAX_BYTES
          raise Problem, 'Use a dedicated IaC repository with at most 512 files and 2 MiB of text.'
        end

        ids = entries.map { |_, id| id }.join("\n")
        data = self.class.git(dir, 'cat-file', '--batch', input: "#{ids}\n", env: env)
        unpack(entries, data)
      end
    end

    def parse_entry(record)
      info, name = record.split("\t", 2)
      mode, type, id, size = info.split
      unless %w[100644 100755].include?(mode) && type == 'blob' &&
             name.split('/').all? { |part| HOST_NAME.match?(part) || %w[.gitignore .gitattributes].include?(part) }
        raise Problem, 'Use plain text files with simple names. Links, submodules and hidden files are excluded.'
      end

      [name, id, Integer(size)]
    end

    def unpack(entries, data)
      offset = 0
      entries.to_h do |name, id, size|
        header = "#{id} blob #{size}\n"
        raise Problem, 'Incomplete Git snapshot.' unless data.byteslice(offset, header.size) == header

        offset += header.size
        value = data.byteslice(offset, size).force_encoding('UTF-8')
        offset += size + 1
        unless value.valid_encoding? && !value.match?(/[\x00-\x08\x0b\x0c\x0e-\x1f\x7f\u202a-\u202e\u2066-\u2069]/)
          raise Problem, 'Only UTF-8 text without binary data or direction overrides can be reviewed.'
        end

        [name, value.freeze]
      end
    end
  end
end
