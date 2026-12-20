# frozen_string_literal: true

require 'json'
require 'open3'
require 'rbconfig'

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

    def request(payload)
      output, status = Open3.capture2({ 'SUDO_PASSWORD' => nil }, RUBY, WORKER,
                                      stdin_data: JSON.generate(payload), err: File::NULL)
      raise 'Worker stopped' unless status.success?

      JSON.parse(output, symbolize_names: true)
    end
  end
end
