# frozen_string_literal: true

require 'specinfra'
require 'net/scp'
require_relative 'problem'

module Ecmo
  # Adapt Specinfra to an existing, verified, unprivileged session.
  class SshBackend < Specinfra::Backend::Ssh
    MAX_OUTPUT_BYTES = 4 * 1024 * 1024

    def initialize(session, user, host)
      super(ssh: session, ssh_options: { user: user }, host: host, disable_sudo: true, ssh_without_env: true)
      set_config(:scp, Net::SCP.new(session))
      self.stdout_handler = self.stderr_handler = nil
    end

    # Itamae installs fresh logging callbacks before every command.
    def stdout_handler=(handler)
      super(bounded(handler))
    end

    def stderr_handler=(handler)
      super(bounded(handler))
    end

    private

    def bounded(handler)
      lambda do |chunk|
        count_output(chunk)
        handler&.call(chunk)
      end
    end

    # Specinfra invokes these callbacks while accumulating each command's
    # output. Stop reading both streams once their shared budget is spent.
    def count_output(chunk)
      @received += chunk.bytesize
      return if @received <= MAX_OUTPUT_BYTES

      get_config(:ssh).shutdown!
      raise Problem, 'SSH command output exceeded 4 MiB. Inspect the host and reduce command output.'
    end

    # Specinfra normally uploads to /tmp/<basename> and then moves the file.
    # Itamae already supplied a destination under the private scratch directory.
    def scp_upload!(from, to, options = {})
      get_config(:scp).upload!(from, to, options)
    end

    # Check the raw reply before CommandResult defaults a missing status to 0.
    def ssh_exec!(command)
      @received = 0
      reply = super
      return reply if reply[:exit_status].is_a?(Integer) && !reply[:exit_signal]

      raise Problem, 'Remote command ended without a confirmed result. Inspect before retrying.'
    end
  end
end
