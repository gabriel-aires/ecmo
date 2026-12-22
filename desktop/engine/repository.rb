# frozen_string_literal: true

require 'tmpdir'
require 'tempfile'
require 'fileutils'
require 'digest'
require 'json'
require_relative 'git'

module Ecmo
  # Treat the checkout as data. Never use git checkout, archive attributes,
  # filters, hooks, or local filesystem paths for executing reviewed files.
  class Repository
    attr_reader :path, :revision, :files, :digest

    def initialize(path)
      @path = File.realpath(path)
      git_dir = File.join(@path, '.git')
      unless File.directory?(git_dir) && !File.symlink?(git_dir)
        raise Problem, 'Choose the root of a regular local Git clone.'
      end

      @revision = Git.head(@path)
      @files = Git.read_tree(File.join(git_dir, 'objects'), @revision).freeze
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
      # Retain exact decimal literals when the editor reformats a draft.
      data = JSON.parse(text, allow_duplicate_key: false, decimal_class: JSON::Fragment)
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
      return false unless @entries.key?(host)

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
      raise Problem, 'Select a repository host first.' unless @entries.key?(host)

      relative = "hosts/#{host}/node.json"
      check_draft(relative, text)
      raise Problem, 'HEAD changed. Reload before editing.' unless self.class.new(path).identity == identity

      unless parameters_current?(host)
        raise Problem, 'Local node.json differs from HEAD. Commit or move your local changes first.'
      end

      write_draft(relative, text)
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

    def write_snapshot(dir)
      files.each do |name, content|
        file = File.join(dir, name)
        FileUtils.mkdir_p(File.dirname(file), mode: 0o700)
        File.write(file, content, mode: 'wbx', perm: 0o600)
      end
    end

    def check_draft(relative, text)
      Git.check_paths(files.keys + [relative]) unless files.key?(relative)
      Git.check_size(files.except(relative).values.map(&:bytesize) << text.bytesize)
      Git.check_text(text)
      validate_parameters(text)
    end

    def write_draft(relative, text)
      file = File.join(path, relative)
      return File.write(file, text, mode: 'wbx', perm: 0o600) unless files.key?(relative)

      Tempfile.create('ecmo-', File.dirname(file)) do |tmp|
        tmp.binmode
        tmp.write(text)
        tmp.close
        File.rename(tmp.path, file)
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
  end
end
