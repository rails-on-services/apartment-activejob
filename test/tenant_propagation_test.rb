require 'test_helper'

class TenantPropagationTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  setup { WidgetJob.seen = nil }

  test 'a job performed as it is enqueued runs in, and loads its arguments from, the enqueuing tenant' do
    perform_enqueued_jobs do
      Apartment::Tenant.switch(TENANT) { WidgetJob.perform_later(Widget.find(1)) }
    end

    assert_equal({ tenant: TENANT, widget: 'acme widget' }, WidgetJob.seen)
  end

  test 'a job performed after it was enqueued runs in, and loads its arguments from, the enqueuing tenant' do
    Apartment::Tenant.switch(TENANT) { WidgetJob.perform_later(Widget.find(1)) }

    perform_enqueued_jobs

    assert_equal({ tenant: TENANT, widget: 'acme widget' }, WidgetJob.seen)
  end

  test 'a job called with perform_now keeps the caller tenant' do
    Apartment::Tenant.switch(TENANT) { WidgetJob.perform_now(Widget.find(1)) }

    assert_equal({ tenant: TENANT, widget: 'acme widget' }, WidgetJob.seen)
  end
end
