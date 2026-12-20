# frozen_string_literal: true

module Ecmo
  # Present literal SSH aliases and the latest health snapshot without toolkit dependencies.
  module HostInfo
    # Only list literal aliases from the primary file. Net::SSH handles the
    # full connection profile in the worker, including manually typed aliases.
    def aliases
      path = ENV.fetch('ECMO_SSH_CONFIG', File.expand_path('~/.ssh/config'))
      names = [host]
      begin
        File.foreach(path, encoding: 'ASCII-8BIT') do |line|
          next unless line.match?(/\A\s*Host[\s=]/i)

          names.concat(line.partition('#').first.split(/[\s=]+/).reject(&:empty?).drop(1))
        end
      rescue SystemCallError
        # A missing or unreadable config still allows manual entry.
      end
      names.grep(/\A[a-zA-Z0-9][\w.-]{0,127}\z/).uniq.sort_by(&:downcase)
    end

    def properties
      readings = health || {}
      [
        ['SSH destination', target],
        ['Operating system', readings[:os]],
        ['System state', readings[:system]],
        ['Uptime', readings[:uptime]],
        ['Logical processors', readings[:cpu]],
        ['Memory used', health && "#{readings[:ram_detail]} (#{readings[:memory]}%)"],
        ['Root disk used', health && "#{readings[:disk_detail]} (#{readings[:disk]}%)"]
      ].map { |key, value| [key, value ? value.to_s : '—'] }
    end
  end
end
