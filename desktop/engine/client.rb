# frozen_string_literal: true

require 'json'
require 'open3'
require 'rbconfig'
require 'timeout'

module Ecmo
  # Send exactly one request to a fresh process. Recipe logs stay off the JSON channel.
  class Client
    MAX_REPLY_BYTES = 2 * 1024 * 1024
    WORKER = File.expand_path('worker.rb', __dir__)
    # On macOS RbConfig can retain the build host's installation prefix.
    # An extracted package must use its own interpreter, even after a move.
    RUBY = if File.file?(File.expand_path('../libui.gemfile.lock', __dir__))
             File.expand_path(Gem.win_platform? ? '../runtime/bin/ruby.exe' : '../runtime/bin/ruby', __dir__)
           else
             RbConfig.ruby
           end

    # Give the 120-second SSH operation time to unwind before the parent intervenes.
    def initialize(deadline: 150)
      @deadline = deadline
    end

    def request(payload)
      Open3.popen2({ 'SUDO_PASSWORD' => nil }, RUBY, WORKER, err: File::NULL) do |input, output, child|
        exchange(input, output, child, payload)
      end
    end

    private

    def parse_reply(reply)
      result = JSON.parse(reply.to_s, symbolize_names: true)
      case result
      in { error: String => message, **nil } then { error: message }
      in { identity: { target: String, key: String }, health: Hash } unless result.key?(:error) then result
      else raise JSON::ParserError
      end
    rescue JSON::ParserError
      { error: 'Worker returned an unreadable result. Inspect the host before retrying.' }
    end

    def exchange(input, output, child, payload)
      Timeout.timeout(@deadline) do
        input.write(JSON.generate(payload))
        input.close
        reply = output.read(MAX_REPLY_BYTES + 1)
        if reply && reply.bytesize > MAX_REPLY_BYTES
          return { error: 'Worker reply exceeded 2 MiB. Check host state and split large recipes.' }
        end
        raise 'Worker stopped' unless child.value.success?

        parse_reply(reply)
      end
    rescue Timeout::Error
      { error: 'Worker timed out. Check for running jobs and inspect the host before retrying.' }
    ensure
      # Open3 joins its child on block exit. Stop a stuck worker before that
      # join, including one which closed stdout but never exited.
      stop(child) if child.alive?
    end

    def stop(child)
      Process.kill('KILL', child.pid)
    rescue Errno::ESRCH
      # Worker exited between the liveness check and signal.
      nil
    end
  end
end
