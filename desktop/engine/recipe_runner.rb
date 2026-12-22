# frozen_string_literal: true

require 'securerandom'

module Ecmo
  # Give each Itamae run a private remote workspace.
  class RecipeRunner
    # Reuse the exact connection whose fingerprint the operator inspected.
    class Backend < Itamae::Backend::Base
      # Specinfra 2.95.2 inherits GNU stat for OpenBSD ownership and drops
      # special mode bits. Its FreeBSD file queries work on both systems.
      BSD_STAT = %i[get_file_owner_user get_file_owner_group get_file_mode].freeze

      def get_command(type, *)
        return super unless BSD_STAT.include?(type) && @backend.os_info[:family] == 'openbsd'

        Specinfra::CommandFactory.new(family: 'freebsd').get(type, *)
      end

      def create_specinfra_backend
        @options.fetch(:remote)
      end
    end

    # Itamae sets its workspace to 0777, including during previews.
    # Create a private parent. Only clean up the path we created ourselves.
    def self.open(remote, preview:, nodes: [])
      dir = "/tmp/ecmo.#{SecureRandom.hex(16)}"
      made = remote.run_command(['mkdir', '-m', '700', '--', dir])
      raise Problem, 'Cannot create private scratch space.' unless made.success?

      interrupted = false
      begin
        backend = Backend.new(remote: remote, sudo: false)
        yield Itamae::Runner.new(backend, tmp_dir: "#{dir}/work", dry_run: preview, node_json: nodes)
      rescue Connection::Deadline
        interrupted = true
        raise Connection::Deadline, "SSH timed out. Check running jobs and inspect #{dir} for leftover files."
      ensure
        clean_up(remote, dir) unless interrupted
      end
    end

    def self.clean_up(remote, dir)
      result = begin
        remote.run_command(['rm', '-rf', '--', dir])
      rescue Connection::Deadline
        raise Connection::Deadline, "SSH cleanup timed out. Inspect #{dir} before retrying."
      rescue StandardError, SystemExit
        raise Problem, "Connection interrupted. Check host state and inspect #{dir} for leftover files."
      end
      return if result.success?

      raise Problem, "Scratch cleanup failed. Inspect #{dir} before retrying."
    end
  end
end
