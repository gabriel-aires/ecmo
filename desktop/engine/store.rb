# frozen_string_literal: true

require 'fileutils'
require 'sequel'
require_relative 'problem'

module Ecmo
  # Only local preferences and outcomes. No SSH credentials, plan tokens,
  # raw diffs, recipe bodies or authoritative host configuration.
  class Store
    HISTORY_LIMIT = 100
    UNCONFIRMED = 'Apply unconfirmed. Check for running jobs, inspect the host and preview again.'

    def self.default_directory
      return File.join(ENV.fetch('LOCALAPPDATA'), 'ECMO') if Gem.win_platform?

      File.expand_path('~/.local/share/ecmo')
    end

    def initialize(dir = ENV.fetch('ECMO_DATA_DIR') { Store.default_directory })
      file = File.expand_path('desktop.sqlite3', dir)
      Gem.win_platform? ? check_windows_directory(File.dirname(file)) : check_posix_storage(file)
      @db = Sequel.sqlite(file, timeout: 3000, max_connections: 1)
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
        run = @runs.create(**outcome, path: path, host: host, time: Time.now.utc.to_i)
        scope = @runs.where(path: path, host: host)
        scope.exclude(id: scope.reverse(:id).limit(HISTORY_LIMIT).select(:id)).delete
        run
      end
    end

    # Only the original activity row is updated. A lost response leaves a
    # visible warning across restarts, never a queued command.
    def finish_apply(id, message, status:, duration_ms:)
      pending = @runs.where(id: id, action: 'Apply', message: UNCONFIRMED)
      count = pending.update(message: message, status: status, duration_ms: duration_ms)
      raise Sequel::Error, 'Missing activity entry' unless count == 1
    end

    def history(path, host)
      @runs.where(path: path, host: host).reverse(:id).all
    end

    private

    def check_windows_directory(dir)
      script = File.expand_path('private_state.ps1', __dir__)
      powershell = 'C:/Windows/System32/WindowsPowerShell/v1.0/powershell.exe'
      return if system(powershell, '-NoProfile', '-NonInteractive', '-File', script, dir,
                       out: File::NULL, err: File::NULL)

      raise Problem, 'Cannot verify private Windows storage. Check PowerShell policy and folder permissions.'
    end

    def check_posix_storage(file)
      dir = File.dirname(file)
      FileUtils.mkdir_p(dir, mode: 0o700)
      stat = File.lstat(dir)
      unless stat.directory? && stat.owned? && stat.mode.nobits?(0o077)
        raise Problem, 'ECMO needs a private data directory owned by you (0700).'
      end

      check_database_files(file)
    end

    # A writable approval database can authorize local Ruby. Check existing
    # files before SQLite opens them, including files used for crash recovery.
    def check_database_files(file)
      [file, "#{file}-journal", "#{file}-wal", "#{file}-shm"].each do |path|
        check_private_file(path)
      end
      File.write(file, '', mode: 'wx', perm: 0o600) unless File.exist?(file)
    rescue SystemCallError
      raise Problem, 'Cannot prepare the private activity database. Check permissions and retry.'
    end

    def check_private_file(path)
      stat = File.lstat(path)
      return if stat.file? && stat.owned? && stat.nlink == 1 && stat.mode.nobits?(0o077)

      raise Problem, 'Use private SQLite files owned by your account (0600), without links.'
    rescue Errno::ENOENT
      # SQLite creates temporary recovery files only as needed.
    end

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
      prepare_history
    end

    def prepare_history
      @db.transaction(mode: :immediate) do
        create_history
        upgrade_history
      end
    end

    # Preserve pre-1.0 history and approvals. A missing outcome stays unknown.
    def upgrade_history
      columns = @db.schema(:runs, reload: true).map(&:first)
      @db.add_column(:runs, :status, String) unless columns.include?(:status)
      @db.add_column(:runs, :duration_ms, Integer) unless columns.include?(:duration_ms)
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
        String :status
        Integer :duration_ms
        index %i[path host id]
      end
    end
  end
end
