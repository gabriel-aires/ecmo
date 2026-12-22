# frozen_string_literal: true

# Opt-in, disposable account only. Run outside the offline test suite.
require 'tmpdir'
require_relative '../ui/workspace'
require_relative '../engine/worker'

# Deliberately lose one verified SSH connection after a real write has completed.
# Keep this fault entirely in the test process. No remote SSH settings change.
class DropAfterWrite
  def initialize(host)
    @connection = Ecmo::Connection.new(host)
  end

  def open
    @connection.open do |remote, target, key|
      remote.define_singleton_method(:run_command) do |command|
        result = super(command)
        if command == 'touch ecmo-recovery/once' && result.success?
          get_config(:ssh).shutdown!
          raise Net::SSH::Disconnect, 'simulated lost reply'
        end
        result
      end
      yield remote, target, key
    end
  end
end

# The first upload is the repeated dry run. Interrupt the second halfway
# through the actual transfer, before Itamae can install the staged file.
class DropDuringUpload
  attr_reader :interrupted

  def initialize(host)
    @connection = Ecmo::Connection.new(host)
  end

  def open
    @connection.open do |remote, target, key|
      ssh = remote.get_config(:ssh)
      scp = remote.get_config(:scp)
      uploads = 0
      disconnect = -> { @interrupted = true }
      scp.define_singleton_method(:upload!) do |*args|
        uploads += 1
        super(*args) do |_channel, _name, sent, total|
          next unless uploads == 2 && sent >= total / 2 && sent < total

          disconnect.call
          ssh.shutdown!
          raise Net::SSH::Disconnect, 'simulated interruption'
        end
      end
      yield remote, target, key
    end
  end
end

class RecoveryLab
  RECIPE = <<~RUBY
    directory 'ecmo-recovery' do
      mode '0700'
    end
    execute 'touch ecmo-recovery/once' do
      not_if 'test -f ecmo-recovery/once'
    end
    file 'ecmo-recovery/finished' do
      content "ready\\n" * 16_384
      mode '0600'
    end
  RUBY

  def initialize(host)
    @host = host
    @client = Ecmo::Client.new
  end

  def run(path, count)
    prepare(path)
    @ui = Ecmo::Workspace.new(@host, client: self)
    @ui.open_repository(path)
    @ui.trust
    step(:inspect)
    step(:preview)
    interrupt_apply
    interrupt_upload
    @ui.close
    @ui = Ecmo::Workspace.new
    raise 'Restart retained a plan' unless @ui.available_actions == [:inspect]

    recover
    exercise_repairs(count)
  ensure
    @ui&.close
  end

  def request(payload)
    return @client.request(payload) unless payload[:action] == 'apply'

    Ecmo::Worker.report { Ecmo::Converge.call(payload, connection: @fault) }
  end

  private

  def exercise_repairs(count)
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    rounds = 0
    loop do
      rounds += 1
      repair(rounds)
      verify_restart if (rounds % 10).zero?
      elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC) - started
      next unless count == 'soak' ? elapsed >= 7200 : rounds == count.to_i

      puts "Completed #{rounds} rounds in #{elapsed.round}s with #{@ui.events.size} activity rows"
      break
    end
  end

  def verify_restart
    before = @ui.events.map(&:id)
    @ui.close
    @ui = Ecmo::Workspace.new
    raise 'History changed across restart' unless before == @ui.events.map(&:id)
    raise 'Restart lost trust' unless @ui.trusted?
    raise 'Restart restored an action' unless @ui.available_actions == [:inspect]

    step(:inspect)
  end

  def prepare(path)
    check('test ! -e ecmo-recovery && test ! -L ecmo-recovery')
    Dir.mkdir(path)
    Ecmo::Scaffold.create(path, [@host])
    file = "hosts/#{@host}/default.rb"
    File.write(File.join(path, file), RECIPE)
    Ecmo::Git.run(path, 'add', '--', file)
    Ecmo::Git.run(path, '-c', 'user.name=Lab', '-c', 'user.email=lab@localhost', 'commit', '-m', 'Recovery lab')
  end

  def interrupt_apply
    @fault = DropAfterWrite.new(@host)
    step(:apply, failed: true)
    raise 'Missing cleanup guidance' unless @ui.message.match?(%r{/tmp/ecmo\.[0-9a-f]{32}})

    check('test -f ecmo-recovery/once && test ! -e ecmo-recovery/finished')
    raise 'Unexpected command in history' if @ui.events.to_s.include?('touch ecmo-recovery')
  end

  def interrupt_upload
    check('printf original > ecmo-recovery/finished')
    step(:inspect)
    step(:preview)
    @fault = DropDuringUpload.new(@host)
    step(:apply, failed: true)
    raise 'Upload fault missed' unless @fault.interrupted

    check('test "$(cat ecmo-recovery/finished)" = original')
    puts 'Interrupted transfer preserved the original destination'
  end

  def recover
    step(:inspect)
    step(:preview)
    raise 'Completed step would run twice' unless @ui.changes == ['file']

    step(:apply)
    verify
    puts 'Partial write recovered after restart'
  end

  def repair(index)
    check('chmod 0755 ecmo-recovery')
    step(:preview)
    check('chmod 0750 ecmo-recovery')
    step(:apply, failed: true)
    raise 'Expected changed plan' unless @ui.message.include?('plan changed')

    check_mode('0750')
    step(:inspect)
    step(:preview)
    step(:apply)
    verify
    puts "Repair #{index} converged"
  end

  def verify
    check_mode('0700')
    check('test "$(wc -c < ecmo-recovery/finished)" -eq 98304')
    step(:preview)
    raise 'Unexpected changes' if @ui.enabled?(:apply)
  end

  def check_mode(mode)
    check(<<~SH)
      case "$(uname -s)" in
        Linux) test "0$(stat -c %a ecmo-recovery)" = #{mode} ;;
        OpenBSD|FreeBSD) test "$(stat -f %Mp%Lp ecmo-recovery)" = #{mode} ;;
        *) exit 1 ;;
      esac
    SH
  end

  def check(command)
    Ecmo::Connection.new(@host).open do |remote|
      raise 'Disposable host assertion failed' unless remote.run_command(command).success?
    end
  end

  def step(action, failed: false)
    task = @ui.start(action)
    raise "Disabled #{action}" unless task

    task.join
    raise 'No reply' unless @ui.poll
    raise 'Unbounded activity history' if @ui.events.length > Ecmo::Store::HISTORY_LIMIT
    raise "#{action} failed: #{@ui.message}" unless failed == @ui.identity.nil?
    raise 'Retained failed plan' if failed && @ui.available_actions != [:inspect]
  end
end

host, count = ARGV
abort 'Use ECMO_DISPOSABLE_LAB=yes with one disposable alias and 1–100 rounds or soak.' unless
  ENV['ECMO_DISPOSABLE_LAB'] == 'yes' && ARGV.size == 2 && Ecmo::Git.portable_name?(host) &&
  /\A(?:[1-9]\d?|100|soak)\z/.match?(count)
$stdout.sync = true
Itamae.logger = Logger.new(File::NULL)
Dir.mktmpdir('ecmo-recovery-') do |dir|
  ENV['ECMO_DATA_DIR'] = File.join(dir, 'state')
  RecoveryLab.new(host).run(File.join(dir, 'infra'), count)
end
