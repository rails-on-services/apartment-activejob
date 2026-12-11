source 'https://rubygems.org'

gemspec

# The test matrix picks versions through these variables; see .github/workflows/test.yml.
rails = Gem::Version.new(ENV.fetch('RAILS_VERSION', '8.1'))

gem 'activejob', "~> #{rails}.0"
gem 'activerecord', "~> #{rails}.0"
gem 'railties', "~> #{rails}.0"
gem 'ros-apartment', ENV.fetch('APARTMENT_VERSION', '~> 4.0.0.alpha15')
gem 'sqlite3', rails < Gem::Version.new('7.2') ? '~> 1.4' : '>= 2.1'

gem 'minitest'
gem 'rake'
