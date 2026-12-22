# frozen_string_literal: true

module Ecmo
  # One fixed, read-only probe per session. No host data becomes shell code.
  class Health
    READINGS = <<~'SH'
      set -e
      export LC_ALL=C
      case "$(uname -s)" in
        Linux)
          . /etc/os-release
          printf '%s %s\n' "$ID" "$VERSION_ID"
          nproc
          awk '/^MemTotal:/ {t=$2} /^MemAvailable:/ {a=$2} END {print t,a}' /proc/meminfo
          df -Pk / | awk 'NR==2 {print $2,$3}'
          cut -d. -f1 /proc/uptime
          systemctl is-system-running || true
          ;;
        OpenBSD|FreeBSD)
          uname -sr
          sysctl -n hw.ncpu
          if [ "$(uname -s)" = OpenBSD ]; then
            vmstat -s | awk '/bytes per page$/ {p=$1} /pages managed$/ {t=$1} /pages free$/ {f=$1}
              END {if (p && t && f != "") print t*(p/1024),f*(p/1024)}'
          else
            sysctl -n vm.stats.vm.v_page_count vm.stats.vm.v_free_count vm.stats.vm.v_page_size |
              awk 'NR==1 {t=$1} NR==2 {f=$1} NR==3 {print t*($1/1024),f*($1/1024)}'
          fi
          df -Pk / | awk 'NR==2 {print $2,$3}'
          sysctl -n kern.boottime | awk -v now="$(date +%s)" '{print now-($1=="{" ? $4 : $1)}'
          echo unavailable
          ;;
        *) exit 1 ;;
      esac
    SH

    def self.read(remote)
      result = remote.run_command(READINGS)
      raise Problem, 'Could not inspect host. Check the OS and required base commands.' unless result.success?

      parse(result.stdout)
    end

    def self.parse(output)
      os, cpu, ram, disk, seconds, state = output.lines.map(&:strip)
      platform = platform_name(os)
      total, available = pair(ram)
      consumed = total - available
      volume, used = pair(disk)
      detail = "#{consumed / 1024} of #{total / 1024} MiB"
      detail += ' (incl. cache)' unless platform.start_with?('Ubuntu')
      { os: platform, cpu: number(cpu, minimum: 1), uptime: duration(seconds),
        system: system_state(state), memory: percent(consumed, total), disk: percent(used, volume),
        ram_detail: detail, disk_detail: disk_detail(used, volume) }
    end

    def self.system_state(state)
      return if state == 'unavailable'

      %w[running degraded starting maintenance].include?(state) ? state : 'unknown'
    end

    def self.platform_name(os)
      case os
      when /\Aubuntu \d{2}\.\d{2}\z/ then os.capitalize
      when /\AOpenBSD \d{1,2}\.\d{1,2}\z/, /\AFreeBSD \d{1,2}\.\d{1,2}-RELEASE(?:-p\d{1,4})?\z/ then os
      else raise Problem, 'Use an Ubuntu, OpenBSD or FreeBSD release host.'
      end
    end

    def self.number(value, minimum: 0)
      return value.to_i if value&.match?(/\A\d{1,16}\z/) && value.to_i >= minimum

      raise Problem, 'Unexpected host measurement.'
    end

    def self.duration(seconds)
      minutes = number(seconds) / 60
      "#{minutes / 60}h #{minutes % 60}m"
    end

    def self.disk_detail(used, volume)
      format('%<used>.1f of %<total>.1f GiB', used: used / 1_048_576.0, total: volume / 1_048_576.0)
    end

    def self.pair(line)
      fields = line.to_s.split
      raise Problem, 'Unexpected capacity reading.' unless fields.size == 2

      total = number(fields.first, minimum: 1)
      count = number(fields.last)
      raise Problem, 'Unexpected capacity reading.' if count > total

      [total, count]
    end

    def self.percent(value, total)
      (100.0 * value / total).round
    end
  end
end
