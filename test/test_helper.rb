# Boots a minimal Rails app so jobs run through the same executor and reloader
# hooks they do in an application: Rails wraps ActiveJob::Base.execute in
# app.reloader.wrap, and that wrap is where the tenant used to be lost.
ENV['RAILS_ENV'] = 'test'

require 'minitest/autorun'
require 'tmpdir'
require 'rails'
require 'active_record/railtie'
require 'active_job/railtie'
require 'apartment'
require 'ros-apartment-activejob'

APARTMENT_V4 = Gem.loaded_specs['ros-apartment'].version >= Gem::Version.new('4.0.0.a')
TENANT = 'acme'
DB_DIR = Dir.mktmpdir('apartment-activejob')
Minitest.after_run { FileUtils.rm_rf(DB_DIR) }
ENV['DATABASE_URL'] = "sqlite3:#{DB_DIR}/default.sqlite3"

class TestApp < Rails::Application
  config.load_defaults Rails::VERSION::STRING.to_f
  config.root = __dir__
  config.eager_load = false
  config.logger = Logger.new(nil)
  config.secret_key_base = 'test'
  config.active_job.queue_adapter = :test

  initializer 'test.apartment' do
    if APARTMENT_V4
      Apartment.configure do |c|
        c.tenant_strategy = :database_name
        c.tenants_provider = -> { [TENANT] }
        c.check_pending_migrations = false
      end
    else
      Apartment.configure do |c|
        c.tenant_names = [TENANT]
        c.database_schema_file = nil
      end
    end
  end
end

# As the README instructs.
ActiveJob::Base.include(Apartment::ActiveJob)

# ros-apartment v4 needs fiber isolation. Set it directly: Rails applies
# config.active_support.isolation_level in an after_initialize hook that runs
# after ros-apartment's own boot check, which would then warn.
ActiveSupport::IsolatedExecutionState.isolation_level = :fiber

TestApp.initialize!

ActiveRecord::Schema.verbose = false
create_widgets = -> { ActiveRecord::Schema.define { create_table(:widgets) { |t| t.string(:name) } } }

class Widget < ActiveRecord::Base; end

# Each database holds a widget with id 1, so a GlobalID argument loaded from the
# wrong one finds a record with the wrong name instead of raising.
create_widgets.call
Widget.create!(id: 1, name: 'default widget')
Apartment::Tenant.create(TENANT)
Apartment::Tenant.switch(TENANT) do
  create_widgets.call
  Widget.create!(id: 1, name: 'acme widget')
end

class WidgetJob < ActiveJob::Base
  class_attribute :seen

  def perform(widget)
    self.class.seen = { tenant: Apartment::Tenant.current, widget: widget.name }
  end
end

# Rails 7.2 and later can hold a job until the transaction around it commits.
class AfterCommitWidgetJob < WidgetJob
  if respond_to?(:enqueue_after_transaction_commit=)
    # Rails 8.0 deprecated 7.2's :always in favour of true.
    self.enqueue_after_transaction_commit = ActiveJob.gem_version >= Gem::Version.new('8.0') ? true : :always
  end
end

class KeywordJob < ActiveJob::Base
  class_attribute :seen

  def perform(name:)
    self.class.seen = name
  end
end

class FlakyJob < ActiveJob::Base
  retry_on RuntimeError, wait: 0, attempts: 2
  class_attribute :tenants, default: []

  def perform
    self.class.tenants += [Apartment::Tenant.current]
    raise 'first attempt fails' if executions == 1
  end
end

class FailingJob < ActiveJob::Base
  def perform
    raise 'job failed'
  end
end
