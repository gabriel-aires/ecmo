# frozen_string_literal: true

require 'securerandom'

module Ecmo
  # Give each Itamae run a private remote workspace.
  class RecipeRunner
    # Reuse the exact connection whose fingerprint the operator inspected.
    class Backend < Itamae::Backend::Base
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

      begin
        backend = Backend.new(remote: remote, sudo: false)
        yield Itamae::Runner.new(backend, tmp_dir: "#{dir}/work", dry_run: preview, node_json: nodes)
      ensure
        clean_up(remote, dir)
      end
    end

    def self.clean_up(remote, dir)
      result = begin
        remote.run_command(['rm', '-rf', '--', dir])
      rescue StandardError, SystemExit
        raise Problem, "Connection interrupted. Check host state and inspect #{dir} for leftover files."
      end
      return if result.success?

      raise Problem, "Scratch cleanup failed. Inspect #{dir} before retrying."
    end
  end
end
