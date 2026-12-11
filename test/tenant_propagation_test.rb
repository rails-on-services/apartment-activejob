require 'test_helper'

class TenantPropagationTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  V3_SQLITE_TRANSACTION = 'ros-apartment v3 switches SQLite databases by reconnecting, ' \
                          'which leaves the transaction on the old connection'

  setup do
    WidgetJob.seen = nil
    AfterCommitWidgetJob.seen = nil
    KeywordJob.seen = nil
    FlakyJob.tenants = []
  end

  # The test adapter performs the job through ActiveJob::Base.execute, inside
  # Rails' reloader wrap, as soon as it is enqueued.
  test 'a job performed as it is enqueued runs in, and loads its arguments from, the enqueuing tenant' do
    perform_enqueued_jobs do
      Apartment::Tenant.switch(TENANT) { WidgetJob.perform_later(Widget.find(1)) }
    end

    assert_equal({ tenant: TENANT, widget: 'acme widget' }, WidgetJob.seen)
  end

  # Flushing deserializes the job and calls perform_now, without execute.
  test 'a job performed after it was enqueued runs in, and loads its arguments from, the enqueuing tenant' do
    Apartment::Tenant.switch(TENANT) { WidgetJob.perform_later(Widget.find(1)) }

    perform_enqueued_jobs

    assert_equal({ tenant: TENANT, widget: 'acme widget' }, WidgetJob.seen)
  end

  # Sidekiq and Solid Queue run each job inside the application's executor, so
  # Rails' wrap around execute does not start a fresh one.
  test 'a job performed inside the application executor runs in, and loads its arguments from, the enqueuing tenant' do
    Apartment::Tenant.switch(TENANT) { WidgetJob.perform_later(Widget.find(1)) }
    job_data = enqueued_jobs.pop

    Rails.application.executor.wrap { ActiveJob::Base.execute(job_data) }

    assert_equal({ tenant: TENANT, widget: 'acme widget' }, WidgetJob.seen)
  end

  # Rails enqueues the job when the transaction commits, after the block that
  # switched into the tenant has exited.
  test 'a job enqueued inside a transaction runs in the tenant it was enqueued from' do
    skip 'Rails 7.1 enqueues jobs immediately' if ActiveJob.gem_version < Gem::Version.new('7.2')
    skip V3_SQLITE_TRANSACTION unless APARTMENT_V4

    ActiveRecord::Base.transaction do
      Apartment::Tenant.switch(TENANT) { AfterCommitWidgetJob.perform_later(Widget.find(1)) }

      assert_no_enqueued_jobs
    end
    perform_enqueued_jobs

    assert_equal({ tenant: TENANT, widget: 'acme widget' }, AfterCommitWidgetJob.seen)
  end

  # perform_all_later never calls the job's enqueue, so the tenant has to be
  # captured when the job is created.
  test 'jobs enqueued together inside a transaction run in the tenant they were created in' do
    skip 'Rails defers perform_all_later from 8.1' if ActiveJob.gem_version < Gem::Version.new('8.1')
    skip V3_SQLITE_TRANSACTION unless APARTMENT_V4

    ActiveRecord::Base.transaction do
      Apartment::Tenant.switch(TENANT) { ActiveJob.perform_all_later(AfterCommitWidgetJob.new(Widget.find(1))) }

      assert_no_enqueued_jobs
    end
    perform_enqueued_jobs

    assert_equal({ tenant: TENANT, widget: 'acme widget' }, AfterCommitWidgetJob.seen)
  end

  # As a dashboard's retry button does: rebuild the job from its payload and
  # enqueue it again.
  test 'a job enqueued again from outside its tenant keeps its tenant' do
    Apartment::Tenant.switch(TENANT) { WidgetJob.perform_later(Widget.find(1)) }
    ActiveJob::Base.deserialize(enqueued_jobs.pop).enqueue

    perform_enqueued_jobs

    assert_equal({ tenant: TENANT, widget: 'acme widget' }, WidgetJob.seen)
  end

  test 'a job enqueued outside any tenant performs in the default tenant' do
    WidgetJob.perform_later(Widget.find(1))

    Apartment::Tenant.switch(TENANT) { perform_enqueued_jobs }

    assert_equal 'default widget', WidgetJob.seen[:widget]
    refute_equal TENANT, WidgetJob.seen[:tenant]
  end

  test 'a retried job performs again in the enqueuing tenant' do
    Apartment::Tenant.switch(TENANT) { FlakyJob.perform_later }

    2.times { perform_enqueued_jobs } # the first attempt, then the retry it enqueued

    assert_equal [TENANT, TENANT], FlakyJob.tenants
  end

  test 'a job that raises does not leave its tenant behind' do
    Apartment::Tenant.switch(TENANT) { FailingJob.perform_later }

    assert_raises(RuntimeError) { perform_enqueued_jobs }

    refute_equal TENANT, Apartment::Tenant.current
  end

  test 'code that performs a job inline keeps its own tenant afterwards' do
    skip 'ros-apartment v3 keeps the tenant outside CurrentAttributes' unless APARTMENT_V4

    without_nested_execution_contexts do
      perform_enqueued_jobs do
        Apartment::Tenant.switch(TENANT) do
          WidgetJob.perform_later(Widget.find(1))

          assert_equal TENANT, Apartment::Tenant.current
          assert_equal 'acme widget', Widget.find(1).name
        end
      end
    end
  end

  test 'a job called with perform_now keeps the caller tenant' do
    Apartment::Tenant.switch(TENANT) { WidgetJob.perform_now(Widget.find(1)) }

    assert_equal({ tenant: TENANT, widget: 'acme widget' }, WidgetJob.seen)
  end

  test 'a job keeps its keyword arguments' do
    Apartment::Tenant.switch(TENANT) { KeywordJob.perform_later(name: 'acme') }

    perform_enqueued_jobs

    assert_equal 'acme', KeywordJob.seen
  end

  private

  # Rails nests execution contexts only around test cases. Elsewhere, such as a
  # rake task using the :inline adapter, the executor wrap around a job clears
  # the caller's CurrentAttributes. Reproduce that for the block.
  def without_nested_execution_contexts
    nestable = ActiveSupport::ExecutionContext.nestable
    record = ActiveSupport::IsolatedExecutionState[:active_support_execution_context]
    ActiveSupport::ExecutionContext.nestable = false
    yield
  ensure
    ActiveSupport::ExecutionContext.nestable = nestable
    ActiveSupport::IsolatedExecutionState[:active_support_execution_context] = record
  end
end
