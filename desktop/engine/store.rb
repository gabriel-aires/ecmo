# frozen_string_literal: true

require 'fileutils'
require 'sequel'
require_relative 'problem'

module Ecmo
  # Only local preferences and outcomes. No SSH credentials, plan tokens,
  # raw diffs, recipe bodies or authoritative host configuration.
  class Store
    def initialize(dir = ENV.fetch('ECMO_DATA_DIR', File.expand_path('~/.local/share/ecmo')))
      FileUtils.mkdir_p(dir, mode: 0o700)
      stat = File.lstat(dir)
      unless stat.directory? && stat.owned? && stat.mode.nobits?(0o077)
        raise Problem, 'ECMO needs a private data directory owned by you (0700).'
      end

      file = File.join(dir, 'desktop.sqlite3')
      raise Problem, 'The activity database cannot be a symlink.' if File.symlink?(file)

      @db = Sequel.sqlite(file, timeout: 3000, max_connections: 1)
      File.chmod(0o600, file)
      create_schema
      @runs = Sequel::Model(@db[:runs])
    end

    def close
      @db.disconnect
    end

    def preferences
      @db[:workspace].first || {}
    end

    def remember(path, host)
      @db[:workspace].insert_conflict(target: :id, update: { path: path, host: host })
                     .insert(id: 1, host: host, path: path)
    end

    def saved_hosts
      @db[:hosts].order(:name).select_map(:name)
    end

    def save_host(name)
      raise Problem, 'Enter a valid SSH alias.' unless HOST_NAME.match?(name)

      @db[:hosts].insert_conflict.insert(name: name)
    end

    def forget_host(name)
      @db[:hosts].where(name: name).delete
    end

    def trust(repository)
      id = repository.identity
      @db[:approvals].insert_conflict(target: :path, update: id).insert(id)
    end

    def revoke(path)
      @db[:approvals].where(path: path).delete
    end

    def trusted?(repository)
      !@db[:approvals].where(repository.identity).empty?
    end

    def record(path:, host:, **outcome)
      @db.transaction do
        @runs.create(**outcome, path: path, host: host, time: Time.now.utc.to_i)
        scope = @runs.where(path: path, host: host)
        scope.exclude(id: scope.reverse(:id).limit(100).select(:id)).delete
      end
    end

    def history(path, host)
      @runs.where(path: path, host: host).reverse(:id).all.map do |run|
        [Time.at(run.time).strftime('%m-%d %H:%M:%S'), run.action, run.recipe,
         run.revision[0, 10], run.message]
      end
    end

    private

    def create_schema
      @db.create_table?(:hosts) do
        String :name, primary_key: true
      end
      @db.create_table?(:workspace) do
        primary_key :id
        String :path
        String :host
      end
      @db.create_table?(:approvals) do
        String :path, primary_key: true
        String :revision, null: false
        String :digest, null: false
      end
      create_history
    end

    def create_history
      @db.create_table?(:runs) do
        primary_key :id
        Integer :time, null: false
        String :path
        String :host, null: false
        String :recipe
        String :revision, null: false
        String :action, null: false
        String :message, null: false
        index %i[path host id]
      end
    end
  end
end
