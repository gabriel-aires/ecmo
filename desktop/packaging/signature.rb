# frozen_string_literal: true

require 'English'

module Distribution
  LINUX = 'ecmo-libui-linux-x86_64.tar.gz'
  MAC_ARM = 'ecmo-desktop-macos-arm64.zip'
  MAC_INTEL = 'ecmo-desktop-macos-x86_64.zip'
  WINDOWS = 'ecmo-desktop-windows-x86_64.zip'

  # The namespace binds the release and artifact name even when a download
  # URL is reused. Only OpenSSH handles keys and signature formats.
  class Signature
    IDENTITY = 'ecmo-desktop'
    FILES = [LINUX, MAC_ARM, MAC_INTEL, WINDOWS, 'ecmo-desktop.rb', 'ecmo-desktop.json'].freeze

    def self.run(arguments)
      action, version, file, key = arguments
      abort 'Usage: signature.rb sign|verify VERSION FILE KEY_OR_ALLOWED_SIGNERS' unless arguments.size == 4
      signature = new(version, file)
      case action
      when 'sign' then signature.sign(key)
      when 'verify' then signature.verify(key)
      else abort 'Unknown signature operation'
      end
      puts "#{action} succeeded for #{File.basename(file)} v#{version}"
    end

    def initialize(version, file)
      raise ArgumentError, 'Use a numeric release version' unless /\A\d+\.\d+\.\d+\z/.match?(version)

      @file = File.expand_path(file)
      name = File.basename(@file)
      raise ArgumentError, 'Unknown release artifact' unless FILES.include?(name)

      @namespace = "ecmo-desktop-v#{version}-#{name}"
    end

    def sign(key)
      require_regular(@file)
      # Exclusive creation also refuses dangling symlinks. Never overwrite
      # an existing release signature or let ssh-keygen prompt to replace it.
      signature = IO.popen(['ssh-keygen', '-Y', 'sign', '-f', File.expand_path(key), '-n', @namespace, '-'],
                           'rb', in: @file, &:read)
      raise ArgumentError, 'OpenSSH signing failed' unless $CHILD_STATUS.success? && !signature.empty?

      File.write("#{@file}.sig", signature, mode: 'wbx', perm: 0o644)
    end

    def verify(signers)
      signature = "#{@file}.sig"
      require_regular(@file)
      require_regular(signature)
      require_regular(signers)
      valid = system('ssh-keygen', '-Y', 'verify', '-f', File.expand_path(signers), '-I', IDENTITY,
                     '-n', @namespace, '-s', signature, in: @file, out: File::NULL, err: File::NULL)
      raise ArgumentError, 'Release signature missing or invalid' unless valid

      true
    end

    private

    def require_regular(path)
      return if File.file?(path) && !File.symlink?(path) && File.size?(path)

      raise ArgumentError, 'Expected a regular, nonempty file'
    end
  end
end

Distribution::Signature.run(ARGV) if $PROGRAM_NAME == __FILE__
