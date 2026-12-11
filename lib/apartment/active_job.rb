require 'active_support/concern'

module Apartment
  # Runs each job in the tenant that was current when the job was created.
  module ActiveJob
    extend ActiveSupport::Concern

    class_methods do
      # ros-apartment v4 keeps the tenant in CurrentAttributes. When no
      # executor is active (the :inline and :async adapters, a rake task),
      # Rails wraps execute in a fresh executor that clears them on exit, so
      # code that performed a job inline would lose its own tenant afterwards;
      # this switch's ensure restores it.
      #
      # ros-apartment v3 keeps the tenant on the database connection instead,
      # and the same executor returns that connection to the pool on exit.
      # Switching here would hand the pool a connection still on the job's
      # tenant, so on v3 only perform_now switches, inside the executor.
      def execute(job_data)
        return super unless defined?(Apartment::Current)

        Apartment::Tenant.switch(job_data['tenant']) { super }
      end
    end

    # Capture the tenant now: Rails can enqueue the job later, when the
    # surrounding transaction commits (enqueue_after_transaction_commit,
    # perform_all_later), by which time the caller may have left the tenant.
    def initialize(...)
      super(...)
      @apartment_tenant = Apartment::Tenant.current
    end

    def serialize
      super.merge('tenant' => @apartment_tenant)
    end

    def deserialize(job_data)
      super
      @apartment_tenant = job_data['tenant']
    end

    # When no executor is active, Rails' fresh executor around execute drops
    # the CurrentAttributes where ros-apartment v4 keeps the tenant, so the
    # switch around execute does not reach the job. Switch again here:
    # perform_now runs inside the executor and loads the arguments before
    # perform, so GlobalID arguments load from the job's tenant. A job that
    # arrives already in its tenant (v4 under Sidekiq or Solid Queue, whose
    # executor keeps the switch around execute) is not switched twice.
    def perform_now
      return super if Apartment::Tenant.current.to_s == @apartment_tenant.to_s

      Apartment::Tenant.switch(@apartment_tenant) { super }
    end
  end
end
