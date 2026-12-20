# frozen_string_literal: true

require 'json'
require 'open3'
require 'rbconfig'

module Ecmo
  # Send exactly one request to a fresh process. Recipe logs stay off the JSON channel.
  class Client
    WORKER = File.expand_path('worker.rb', __dir__)

    def request(payload)
      output, status = Open3.capture2({ 'SUDO_PASSWORD' => nil }, RbConfig.ruby, WORKER,
                                      stdin_data: JSON.generate(payload), err: File::NULL)
      raise 'Worker stopped' unless status.success?

      JSON.parse(output, symbolize_names: true)
    end
  end
end
