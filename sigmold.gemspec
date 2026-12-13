# frozen_string_literal: true

require_relative "lib/sigmold/version"

Gem::Specification.new do |spec|
  spec.name = "sigmold"
  spec.version = Sigmold::VERSION
  spec.summary = "Shape a Ruby class in RBS and tests first, and find where the shape does not yet decide the code"
  spec.authors = ["meganemura"]
  spec.homepage = "https://github.com/meganemura/sigmold"
  spec.license = "MIT"
  spec.metadata = {
    "source_code_uri" => spec.homepage,
    "changelog_uri" => "#{spec.homepage}/blob/main/CHANGELOG.md",
    "bug_tracker_uri" => "#{spec.homepage}/issues",
    "rubygems_mfa_required" => "true"
  }
  spec.required_ruby_version = ">= 3.4"
  spec.files = Dir["lib/**/*.rb", "sig/**/*.rbs", "sig/manifest.yaml", "exe/*", "README.md", "README.ja.md", "LICENSE", "CHANGELOG.md"]
  spec.bindir = "exe"
  spec.executables = ["sigmold"]
end
