# coding: utf-8
lib = File.expand_path('../lib', __FILE__)
$LOAD_PATH.unshift(lib) unless $LOAD_PATH.include?(lib)
require 'apartment/active_job/version'

Gem::Specification.new do |spec|
  spec.name          = "ros-apartment-activejob"
  spec.version       = Apartment::ActiveJob::VERSION
  spec.authors       = ["Zulfiqar Ali"]
  spec.email         = ["zulfiqar@influitive.com"]
  spec.summary       = %q{ActiveJob support for Apartment, to be deprecated by ros-apartment v4}
  spec.description   = %q{Enable ActiveJob to work with Apartment multi-tenancy. This gem will soon be deprecated: ros-apartment v4 is planned to handle ActiveJob tenants itself.}
  spec.homepage      = "https://github.com/rails-on-services/apartment-activejob"
  spec.license       = "MIT"

  spec.files         = Dir["lib/**/*.rb", "README.md", "LICENSE"]
  spec.require_paths = ["lib"]

  # CI runs the oldest supported pair: Rails 7.1 with ros-apartment 3.0.4.
  # ros-apartment is capped below the next major because v4 moved the current
  # tenant into CurrentAttributes, which silently broke the switch this gem
  # relied on.
  spec.add_dependency "activejob", ">= 7.1"
  spec.add_dependency "ros-apartment", ">= 3.0", "< 5"
end
