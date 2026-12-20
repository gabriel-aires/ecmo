# frozen_string_literal: true

require_relative 'repository'

module Ecmo
  # Create a local Git repository or add a new host without replacing existing files.
  module Scaffold
    ROOT = File.expand_path('../recipes/starter', __dir__)
    HOST = File.expand_path('../recipes/host', __dir__)
    STARTER_FILES = Dir.glob('roles/**/*', base: ROOT).select { |file| File.file?(File.join(ROOT, file)) }.freeze

    module_function

    def create(path, hosts)
      names = hosts.uniq
      validate_names(names)
      raise Problem, 'Select an empty folder for the new repository.' unless File.directory?(path) && Dir.empty?(path)

      Git.run(path, 'init', '--initial-branch=main', '--template=')
      FileUtils.cp_r(Dir.glob("#{ROOT}/*"), path)
      File.binwrite(File.join(path, '.gitignore'), ".env\n.env.*\n*.key\n*.pem\n")
      names.each { |name| add_host(path, name, available: STARTER_FILES) }
      commit_initial_files(path)
      Repository.new(path)
    rescue SystemCallError
      raise Problem, 'Setup incomplete. Check the destination and permissions before retrying.'
    end

    def commit_initial_files(path)
      Git.run(path, 'add', '--', 'hosts', 'roles', 'README.md', '.gitignore')
      Git.run(path, '-c', 'user.name=ECMO', '-c', 'user.email=ecmo@localhost',
              'commit', '--no-gpg-sign', '-m', 'Initialize host configuration')
    end

    def validate_names(names)
      Git.check_paths(names)
      return if names.length.between?(1, 100) && names.all? { |name| Git.portable_name?(name) }

      raise Problem, 'Enter one to 100 SSH aliases using letters, digits, dots, underscores or hyphens.'
    end

    def add_host(path, name, available: [])
      Git.check_paths(available + ["hosts/#{name}"])
      dir = create_host_directory(path, name)
      if !STARTER_FILES.empty? && (STARTER_FILES - available).empty?
        FileUtils.cp(Dir.glob("#{HOST}/*.rb"), dir)
        data = starter_parameters(name)
      else
        FileUtils.cp(File.join(HOST, 'default.rb'), dir)
        data = { host: name, roles: [], settings: {}, tasks: {} }
      end
      File.binwrite(File.join(dir, 'node.json'), "#{JSON.pretty_generate(data)}\n")
    rescue Errno::EEXIST
      raise Problem, 'This host folder already exists. No existing files were replaced.'
    rescue SystemCallError
      raise Problem, 'Cannot create host files. Check the repository and permissions.'
    end

    def create_host_directory(path, name)
      raise Problem, 'Enter a portable SSH alias.' unless Git.portable_name?(name)

      root = File.join(path, 'hosts')
      raise Problem, 'The hosts folder cannot be a link.' if File.symlink?(root)

      Dir.mkdir(root, 0o700) unless File.directory?(root)
      dir = File.join(root, name)
      Dir.mkdir(dir, 0o700)
      dir
    end

    def starter_parameters(name)
      {
        host: name,
        roles: %w[backups identity],
        settings: {
          backups: { name: 'ecmo-backups', mode: '0700' },
          identity: { name: 'ecmo-host.txt', mode: '0600', label: 'Managed host' }
        },
        tasks: { staging: { name: 'ecmo-staging', mode: '0700' } }
      }
    end
  end
end
