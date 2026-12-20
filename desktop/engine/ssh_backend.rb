# frozen_string_literal: true

require 'specinfra'
require 'net/scp'
require_relative 'problem'

module Ecmo
  # Adapt Specinfra to an existing, verified, unprivileged session.
  class SshBackend < Specinfra::Backend::Ssh
    def initialize(session, user, host)
      super(ssh: session, ssh_options: { user: user }, host: host, disable_sudo: true, ssh_without_env: true)
      set_config(:scp, Net::SCP.new(session))
    end

    private

    # Specinfra normally uploads to /tmp/<basename> and then moves the file.
    # Itamae already supplied a destination under the private scratch directory.
    def scp_upload!(from, to, options = {})
      get_config(:scp).upload!(from, to, options)
    end

    # Check the raw reply before CommandResult defaults a missing status to 0.
    def ssh_exec!(command)
      reply = super
      return reply if reply[:exit_status].is_a?(Integer) && !reply[:exit_signal]

      raise Problem, 'Remote command ended without a confirmed result. Inspect before retrying.'
    end
  end
end
