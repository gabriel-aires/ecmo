# frozen_string_literal: true

require 'net/ssh'
require 'timeout'
require 'specinfra'
require 'itamae'
require_relative 'problem'
require_relative 'ssh_backend'

module Ecmo
  # Open a verified SSH session with a dedicated non-root identity.
  class Connection
    # Raise inside the SSH block so a deadline can interrupt cleanup too.
    class Deadline < Timeout::Error; end

    # Record the fingerprint only after the standard known-hosts check.
    class VerifiedKey < Net::SSH::Verifiers::Always
      attr_reader :fingerprint

      def verify(arguments)
        @fingerprint = nil
        return false unless super

        fingerprint = arguments.fetch(:fingerprint)
        return false unless fingerprint.start_with?('SHA256:')

        @fingerprint = fingerprint
        true
      end
    end

    # Read only connection data from a trusted workstation profile. Never
    # inherit a proxy command, forwarding, or relaxed host key verification.
    def initialize(name)
      raise Problem, 'Enter an SSH alias such as staging.' unless HOST_NAME.match?(name)

      path = ENV.fetch('ECMO_SSH_CONFIG', File.expand_path('~/.ssh/config'))
      profile = Net::SSH::Config.for(name, [path])
      @host = profile.fetch(:host_name, name)
      @user = profile[:user]
      raise Problem, 'Set a non-root User for this alias in your SSH config.' if !@user || @user == 'root'
      raise Problem, 'Use a direct SSH connection. Proxies are unsupported.' if profile[:proxy]

      @options = profile.slice(:keys, :keys_only, :user_known_hosts_file, :port)
      @options.merge!(config: false, verify_host_key: :always, auth_methods: ['publickey'],
                      non_interactive: true, forward_agent: false, timeout: 6)
    end

    def open
      verifier = VerifiedKey.new
      Timeout.timeout(120, Deadline, 'SSH timed out. Inspect the host before retrying.') do
        Net::SSH.start(@host, @user, **@options, verify_host_key: verifier) do |ssh|
          key = verifier.fingerprint
          raise Problem, 'SSH host verification did not return a fingerprint.' unless key

          backend = verified_backend(ssh)
          yield backend, "#{@user}@#{@host}:#{@options.fetch(:port, 22)}", key
        rescue Deadline
          ssh.shutdown! unless ssh.closed?
          raise
        end
      end
    rescue Deadline => e
      raise Problem, e.message
    end

    private

    def verified_backend(ssh)
      backend = SshBackend.new(ssh, @user, @host)
      verify_account(backend)
      backend
    end

    def verify_account(backend)
      check = backend.run_command('test "$PWD" = "$HOME" && test -w . && id -u')
      return if check.success? && check.stdout.strip.match?(/\A[1-9]\d*\z/)

      raise Problem, 'Use a non-root account with a writable home directory.'
    end
  end
end
