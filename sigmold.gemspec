# frozen_string_literal: true

require_relative "lib/sigmold/version"

Gem::Specification.new do |spec|
  spec.name = "sigmold"
  spec.version = Sigmold::VERSION
  spec.summary = "Shape a Ruby class in RBS and tests first, and find where the shape does not yet decide the code"
  spec.authors = ["meganemura"]
  spec.homepage = "https://github.com/meganemura/sigmold"
  spec.required_ruby_version = ">= 3.3"
  spec.files = Dir["lib/**/*.rb", "sig/**/*.rbs", "exe/*", "README*.md"]
  spec.bindir = "exe"
  spec.executables = ["sigmold"]
end
