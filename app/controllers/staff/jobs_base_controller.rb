# Base class for every Mission Control Jobs controller mounted at /staff/jobs
# (config.mission_control.jobs.base_controller_class). Only staff get in;
# everyone else, signed in or not, gets a 404. Mission Control's own HTTP
# basic auth is turned off in config/initializers/mission_control.rb, so this
# staff check is the only gate.
#
# Mission Control has no callbacks of its own for job actions, but because
# its controllers inherit from this one, an after_action here sees each
# successful retry or discard (single or bulk) and appends a jobs.retry /
# jobs.discard event to the staff audit log. Other Mission Control actions
# (pausing queues, dispatching scheduled jobs, running recurring tasks) are
# not audited.
module Staff
  class JobsBaseController < ApplicationController
    AUDITED_ACTIONS = {
      "MissionControl::Jobs::RetriesController" => "jobs.retry",
      "MissionControl::Jobs::BulkRetriesController" => "jobs.retry",
      "MissionControl::Jobs::DiscardsController" => "jobs.discard",
      "MissionControl::Jobs::BulkDiscardsController" => "jobs.discard"
    }.freeze

    require_staff
    rate_limit to: 120, within: 1.minute

    after_action :record_job_audit_event, only: :create

    private
      def record_job_audit_event
        audit_action = AUDITED_ACTIONS[self.class.name]
        return unless audit_action && response.redirect?

        record_staff_audit!(audit_action, metadata: job_audit_metadata)
      end

      def job_audit_metadata
        if @job
          { job_id: @job.job_id, job_class: @job.job_class_name, queue: @job.queue_name }.compact
        else
          { bulk: true, filters: (@job_filters || {}).compact.transform_values(&:to_s) }
        end
      end
  end
end
