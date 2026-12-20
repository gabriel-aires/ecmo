# frozen_string_literal: true

module Ecmo
  # Collect a single snapshot using fixed Ubuntu commands.
  class Health
    # One snapshot per new session. Do not cache Specinfra inventory between refreshes.
    READINGS = <<~'SH'
      set -e
      export LC_ALL=C
      . /etc/os-release
      printf '%s %s\n' "$ID" "$VERSION_ID"
      nproc
      awk '/^MemTotal:/ {t=$2} /^MemAvailable:/ {a=$2} END {print t,a}' /proc/meminfo
      df -Pk / | awk 'NR==2 {print $2,$3}'
      cut -d. -f1 /proc/uptime
      systemctl is-system-running || true
    SH

    def self.read(remote)
      result = remote.run_command(READINGS)
      raise Problem, 'Could not read Ubuntu health.' unless result.success?

      parse(result.stdout)
    end

    def self.parse(output)
      os, cpu, ram, disk, seconds, state = output.lines.map(&:strip)
      raise Problem, 'This preview needs an Ubuntu host.' unless os&.match?(/\Aubuntu \d+\.\d+\z/)

      total, available = pair(ram)
      consumed = total - available
      volume, used = pair(disk)
      uptime = duration(seconds)
      { os: os.capitalize, cpu: Integer(cpu, 10), uptime: uptime,
        system: %w[running degraded starting maintenance].include?(state) ? state : 'unknown',
        memory: percent(consumed, total), disk: percent(used, volume),
        ram_detail: "#{consumed / 1024} of #{total / 1024} MiB",
        disk_detail: disk_detail(used, volume) }
    end

    def self.duration(seconds)
      minutes = Integer(seconds, 10) / 60
      "#{minutes / 60}h #{minutes % 60}m"
    end

    def self.disk_detail(used, volume)
      format('%<used>.1f of %<total>.1f GiB', used: used / 1_048_576.0, total: volume / 1_048_576.0)
    end

    def self.pair(line)
      total, count = line.split.map { |part| Integer(part, 10) }
      raise Problem, 'Unexpected capacity reading.' unless total.positive? && count.between?(0, total)

      [total, count]
    end

    def self.percent(value, total)
      (100.0 * value / total).round
    end
  end
end
