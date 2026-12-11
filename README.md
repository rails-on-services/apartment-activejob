# Apartment::Activejob

ActiveJob support for [Apartment](https://github.com/rails-on-services/apartment): a job performs in the tenant that was current when it was created (for `perform_later`, the tenant it was called in).

**Deprecation:** this gem will soon be deprecated. ros-apartment v4 is planned to handle ActiveJob tenants itself, and this gem will be retired as part of that upgrade.

## Installation

Add this line to your application's Gemfile:

```ruby
gem 'ros-apartment-activejob'
```

And then execute:

    $ bundle

Or install it yourself as:

    $ gem install ros-apartment-activejob

It needs Rails 7.1 or newer and ros-apartment 3 or 4.

## Usage

Create a new initialization file active_job.rb in your project with the contents

```ruby
class ActiveJob::Base
  include Apartment::ActiveJob
end
```

You will need to restart your rails server for this to take effect.

- Creating a job records the current tenant, and the job carries it when enqueued, even when Rails holds the job until a transaction commits.
- Performing the job from the queue switches to that tenant before the job's arguments are loaded, so a record passed as an argument loads from that tenant.
- Calling a job directly with `MyJob.perform_now(...)` runs it in the caller's tenant.

## Contributing

Issues and pull requests are welcome at https://github.com/rails-on-services/apartment-activejob.

Run the tests with `bundle exec rake test`. They run against Rails 8.1 and ros-apartment 4 by default; set `RAILS_VERSION` and `APARTMENT_VERSION` to test another pair, as the CI workflow does:

    $ RAILS_VERSION=8.0 APARTMENT_VERSION='~> 3.4' bundle update
    $ RAILS_VERSION=8.0 APARTMENT_VERSION='~> 3.4' bundle exec rake test
