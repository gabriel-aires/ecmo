# frozen_string_literal: true

require 'json'
require 'open3'
require 'rbconfig'
require 'timeout'

module Ecmo
  # Send exactly one request to a fresh process. Recipe logs stay off the JSON channel.
  class Client
    WORKER = File.expand_path('worker.rb', __dir__)
    # On macOS RbConfig can retain the build host's installation prefix.
    # An extracted package must use its own interpreter, even after a move.
    RUBY = if File.file?(File.expand_path('../libui.gemfile.lock', __dir__))
             File.expand_path(Gem.win_platform? ? '../runtime/bin/ruby.exe' : '../runtime/bin/ruby', __dir__)
           else
             RbConfig.ruby
           end

    # Allow the 120-second SSH deadline to unwind before the parent intervenes.
    def initialize(deadline: 150)
      @deadline = deadline
    end

    def request(payload)
      Open3.popen2({ 'SUDO_PASSWORD' => nil }, RUBY, WORKER, err: File::NULL) do |input, output, child|
        exchange(input, output, child, payload)
      end
    end

    private

    def exchange(input, output, child, payload)
      Timeout.timeout(@deadline) do
        input.write(JSON.generate(payload))
        input.close
        reply = output.read
        raise 'Worker stopped' unless child.value.success?

        JSON.parse(reply, symbolize_names: true)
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
