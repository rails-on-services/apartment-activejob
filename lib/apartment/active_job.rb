module Apartment
  module ActiveJob
    def serialize
      super.merge('tenant' => Apartment::Tenant.current)
    end

    def deserialize(job_data)
      super
      @apartment_tenant = job_data['tenant']
    end

    # Switch here rather than around ActiveJob::Base.execute. Rails runs a job
    # inside app.reloader.wrap, and when no executor is active the wrap starts a
    # fresh ActiveSupport::ExecutionContext, which drops CurrentAttributes (where
    # ros-apartment v4 keeps the tenant). perform_now runs inside the wrap and
    # deserializes arguments before perform, so GlobalID arguments load from the
    # tenant. A job that was never deserialized (MyJob.perform_now) keeps the
    # caller's tenant.
    def perform_now
      return super unless defined?(@apartment_tenant)

      Apartment::Tenant.switch(@apartment_tenant) { super }
    end
  end
end
