# frozen_string_literal: true

require 'fileutils'
require_relative 'problem'

module Ecmo
  # Verify the approval database before handing its path to SQLite.
  class PrivateStorage
    def initialize(directory)
      @file = File.expand_path('desktop.sqlite3', directory)
    end

    def prepare
      if Gem.win_platform?
        check_windows_directory(File.dirname(@file))
      else
        check_posix_storage
      end
      @file
    rescue SystemCallError
      raise Problem, 'Cannot prepare the private activity database. Check permissions and retry.'
    end

    private

    def private_to_user?(stat)
      stat.owned? && stat.mode.nobits?(0o077)
    end

    def check_windows_directory(dir)
      script = File.expand_path('private_state.ps1', __dir__)
      powershell = 'C:/Windows/System32/WindowsPowerShell/v1.0/powershell.exe'
      return if system(powershell, '-NoProfile', '-NonInteractive', '-File', script, dir,
                       out: File::NULL, err: File::NULL)

      raise Problem, 'Cannot verify private Windows storage. Check PowerShell policy and folder permissions.'
    end

    def check_posix_storage
      dir = File.dirname(@file)
      FileUtils.mkdir_p(dir, mode: 0o700)
      stat = File.lstat(dir)
      unless stat.directory? && private_to_user?(stat)
        raise Problem, 'ECMO needs a private data directory owned by you (0700).'
      end

      check_database_files(@file)
    end

    # A writable approval database can authorize local Ruby. Check existing
    # files before SQLite opens them, including files used for crash recovery.
    def check_database_files(file)
      [file, "#{file}-journal", "#{file}-wal", "#{file}-shm"].each do |path|
        check_private_file(path)
      end
      File.write(file, '', mode: 'wx', perm: 0o600) unless File.exist?(file)
    end

    def check_private_file(path)
      stat = File.lstat(path)
      return if stat.file? && stat.nlink == 1 && private_to_user?(stat)

      raise Problem, 'Use private SQLite files owned by your account (0600), without links.'
    rescue Errno::ENOENT
      # SQLite creates temporary recovery files only as needed.
    end
  end
end
