# frozen_string_literal: true

# The examples only manage simple, owned entries in the SSH user's home.
# No parameter is accepted as a command, absolute path or permission expression.
module StarterPath
  def self.directory(context, settings)
    checked(context, settings, '-d', %w[0700 0750])
  end

  def self.file(context, settings)
    checked(context, settings, '-f', %w[0600 0640])
  end

  def self.checked(context, settings, kind, modes)
    name = settings.fetch('name')
    mode = settings.fetch('mode')
    unless name.is_a?(String) && /\Aecmo-[a-zA-Z0-9][\w.-]{0,80}\z/.match?(name) && modes.include?(mode)
      raise ArgumentError, 'Invalid starter name or mode'
    end

    context.run_command(<<~SH)
      set -e
      test ! -L #{name}
      if test -e #{name}; then
        test #{kind} #{name}
        case "$(uname -s)" in
          Linux) owner=$(stat -c %u #{name}); links=$(stat -c %h #{name}) ;;
          OpenBSD|FreeBSD) owner=$(stat -f %u #{name}); links=$(stat -f %l #{name}) ;;
          *) exit 1 ;;
        esac
        test "$owner" = "$(id -u)"
        if test -f #{name}; then test "$links" = 1; fi
      fi
    SH
    [name, mode]
  end

  def self.verify(name, mode)
    <<~SH
      test ! -L #{name} || exit 1
      case "$(uname -s)" in
        Linux) test "$(stat -c %a #{name})" = #{mode.delete_prefix('0')} ;;
        OpenBSD|FreeBSD) test "$(stat -f %Mp%Lp #{name})" = #{mode} ;;
        *) exit 1 ;;
      esac
    SH
  end
end
