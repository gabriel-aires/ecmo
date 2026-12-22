# frozen_string_literal: true

require 'sequel'
require_relative 'private_storage'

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
      file = PrivateStorage.new(dir).prepare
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
