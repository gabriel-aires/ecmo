# frozen_string_literal: true

require_relative 'repository'

module Ecmo
  # Create a local Git repository or add a new host without replacing existing files.
  class Scaffold
    ROOT = File.expand_path('../recipes/starter', __dir__)

    def self.create(path, hosts)
      names = hosts.uniq
      validate_names(names)
      raise Problem, 'Select an empty folder for the new repository.' unless File.directory?(path) && Dir.empty?(path)

      Repository.git(path, 'init', '--initial-branch=main', '--template=')
      FileUtils.cp_r(Dir.glob("#{ROOT}/*"), path)
      File.write(File.join(path, '.gitignore'), ".env\n.env.*\n*.key\n*.pem\n")
      names.each { |name| add_host(path, name, starter: true) }
      Repository.git(path, 'add', '--', 'hosts', 'roles', 'README.md', '.gitignore')
      Repository.git(path, '-c', 'user.name=ECMO', '-c', 'user.email=ecmo@localhost',
                     'commit', '--no-gpg-sign', '-m', 'Initialize host configuration')
      Repository.new(path)
    rescue SystemCallError
      raise Problem, 'Setup incomplete. Check the destination and permissions before retrying.'
    end

    def self.validate_names(names)
      return if names.length.between?(1, 100) && names.all? { |name| HOST_NAME.match?(name) }

      raise Problem, 'Enter one to 100 SSH aliases using letters, digits, dots, underscores or hyphens.'
    end

    def self.add_host(path, name, starter: false)
      raise Problem, 'Enter a valid SSH alias.' unless HOST_NAME.match?(name)

      root = File.join(path, 'hosts')
      raise Problem, 'The hosts folder cannot be a link.' if File.symlink?(root)

      Dir.mkdir(root, 0o700) unless File.directory?(root)
      dir = File.join(root, name)
      Dir.mkdir(dir, 0o700)
      data = host_files(dir, name, starter)
      File.write(File.join(dir, 'node.json'), "#{JSON.pretty_generate(data)}\n")
    rescue Errno::EEXIST
      raise Problem, 'This host folder already exists. No existing files were replaced.'
    rescue SystemCallError
      raise Problem, 'Cannot create host files. Check the repository and permissions.'
    end

    def self.host_files(dir, name, starter)
      data = { host: name, roles: [], settings: {}, tasks: {} }
      if starter
        data[:roles] = %w[backups identity]
        data[:settings] = {
          backups: { name: 'ecmo-backups', mode: '0700' },
          identity: { name: 'ecmo-host.txt', mode: '0600', label: 'Managed host' }
        }
        data[:tasks] = { staging: { name: 'ecmo-staging', mode: '0700' } }
        FileUtils.cp(Dir.glob(File.expand_path('../recipes/host/*.rb', __dir__)), dir)
      else
        FileUtils.cp(File.expand_path('../recipes/host/default.rb', __dir__), dir)
      end
      data
    end
  end
end
