# frozen_string_literal: true

require 'simplecov'

SimpleCov.start do
  coverage_dir 'build/coverage'
  coverage :line, minimum: 94
  coverage :branch, minimum: 80
  cover '{engine,ui}/**/*.rb'
  cover 'packaging/distribution.rb'
  cover 'packaging/signature.rb'
  cover 'packaging/release.rb'
  cover 'packaging/application_files.rb'
  skip '/test/'
  skip '/build/'
end

Dir[File.join(__dir__, '*_test.rb')].each { |file| require file }
