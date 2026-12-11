module Apartment
  module ActiveJob
    extend ActiveSupport::Concern

    class_methods do
      # Covers what execute runs before perform_now (deserialize overrides,
      # execute callbacks), and restores the caller's tenant after a job
      # performed inline, whose executor wrap clears CurrentAttributes on exit.
      def execute(job_data)
        Apartment::Tenant.switch(job_data['tenant']) do
          super
        end
      end
    end

    def serialize
      super.merge('tenant' => Apartment::Tenant.current)
    end

    def deserialize(job_data)
      super
      @apartment_tenant = job_data['tenant']
    end

    # Rails runs execute's body inside app.reloader.wrap. When no executor is
    # active, the wrap starts a fresh ActiveSupport::ExecutionContext, which
    # drops CurrentAttributes (where ros-apartment v4 keeps the tenant), so the
    # switch around execute is lost. Switch again here: perform_now runs inside
    # the wrap and loads the arguments before perform, so GlobalID arguments
    # load from the tenant. A job that was never deserialized
    # (MyJob.perform_now) keeps the caller's tenant.
    def perform_now
      return super unless defined?(@apartment_tenant)
      return super if Apartment::Tenant.current.to_s == @apartment_tenant.to_s

      Apartment::Tenant.switch(@apartment_tenant) { super }
    end
  end
end
