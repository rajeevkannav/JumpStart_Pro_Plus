require "test_helper"

# Mission Control Jobs is mounted at /staff/jobs behind
# Staff::JobsBaseController: staff get in, everyone else gets a 404, and
# retries/discards are recorded in the staff audit log.
class Staff::JobsControllerTest < ActionDispatch::IntegrationTest
  class FailingTestJob < ActiveJob::Base
    def perform; end
  end

  setup do
    @staff = User.create!(email_address: "jobs-staff@example.com", password: valid_password)
    @staff.update!(staff: true)
    @app_id = MissionControl::Jobs.applications.first.id
  end

  # A Solid Queue job that has failed, as a worker would leave it.
  def create_failed_job
    active_job = FailingTestJob.new
    job = SolidQueue::Job.create!(queue_name: "default", class_name: FailingTestJob.name,
      active_job_id: active_job.job_id, arguments: active_job.serialize)
    job.ready_execution&.destroy!
    SolidQueue::FailedExecution.create!(job: job, exception: RuntimeError.new("boom"))
    job
  end

  # Mission Control's paths under the /staff/jobs mount (the engine's route
  # proxy can't build them in an integration test before a request).
  def app_path(path = "")
    "/staff/jobs/applications/#{@app_id}#{path}"
  end

  # Every GET page Mission Control serves.
  def read_paths(job)
    [
      "/staff/jobs",
      "/staff/jobs/queues",
      app_path("/queues"),
      app_path("/queues/default"),
      app_path("/failed/jobs"),
      app_path("/pending/jobs"),
      app_path("/jobs/#{job.active_job_id}"),
      app_path("/workers"),
      app_path("/recurring_tasks")
    ]
  end

  # Every state-changing action Mission Control serves.
  def write_requests(job)
    [
      [ :post, app_path("/jobs/#{job.active_job_id}/retry") ],
      [ :post, app_path("/jobs/#{job.active_job_id}/discard") ],
      [ :post, app_path("/jobs/#{job.active_job_id}/dispatch") ],
      [ :post, app_path("/jobs/bulk_retries") ],
      [ :post, app_path("/jobs/bulk_discards") ],
      [ :post, app_path("/queues/default/pause") ],
      [ :delete, app_path("/queues/default/pause") ],
      [ :patch, app_path("/recurring_tasks/clear_solid_queue_finished_jobs") ]
    ]
  end

  def assert_all_not_found(job)
    (read_paths(job) + [ app_path("/batches"), app_path("/workers/1") ]).each do |path|
      get path
      assert_response :not_found, path
      assert_nil response.headers["WWW-Authenticate"], path
    end
    write_requests(job).each do |verb, path|
      public_send(verb, path)
      assert_response :not_found, "#{verb} #{path}"
    end
    assert SolidQueue::FailedExecution.exists?(job_id: job.id)
    assert_not SolidQueue::Pause.exists?(queue_name: "default")
    assert_equal 0, StaffAuditEvent.count
  end

  test "signed-out visitors get a 404 on every page and action, with no basic-auth prompt" do
    job = create_failed_job
    assert_all_not_found(job)
  end

  test "signed-in non-staff get a 404 on every page and action" do
    job = create_failed_job
    sign_in_as users(:one)
    assert_all_not_found(job)
  end

  test "a staff user who was soft-deleted gets a 404" do
    sign_in_as @staff
    @staff.update_column(:deleted_at, Time.current)
    get "/staff/jobs"
    assert_response :not_found
  end

  test "staff can open every page without basic auth" do
    job = create_failed_job
    sign_in_as @staff
    read_paths(job).each do |path|
      get path
      assert_response :success, path
      assert_nil response.headers["WWW-Authenticate"], path
    end
    get app_path("/failed/jobs")
    assert_match FailingTestJob.name, response.body
    assert_select "main"
    assert_select "a[href=?]", "/staff", text: "Staff dashboard"
  end

  test "the staff dashboard links to Jobs" do
    sign_in_as @staff
    get staff_dashboard_path
    assert_select "a[href=?]", "/staff/jobs", text: "Jobs"
  end

  test "staff can pause and resume a queue" do
    create_failed_job
    sign_in_as @staff
    post app_path("/queues/default/pause")
    assert_response :redirect
    assert SolidQueue::Pause.exists?(queue_name: "default")
    delete app_path("/queues/default/pause")
    assert_response :redirect
    assert_not SolidQueue::Pause.exists?(queue_name: "default")
  end

  test "staff retrying a failed job records jobs.retry in the audit log" do
    job = create_failed_job
    sign_in_as @staff

    assert_difference -> { StaffAuditEvent.where(action: "jobs.retry").count }, 1 do
      post app_path("/jobs/#{job.active_job_id}/retry")
    end
    assert_response :redirect
    assert_not SolidQueue::FailedExecution.exists?(job_id: job.id)

    event = StaffAuditEvent.newest_first.first
    assert_equal @staff, event.staff_user
    assert_equal job.active_job_id, event.metadata["job_id"]
    assert_equal FailingTestJob.name, event.metadata["job_class"]
  end

  test "staff discarding a failed job records jobs.discard in the audit log" do
    job = create_failed_job
    sign_in_as @staff

    assert_difference -> { StaffAuditEvent.where(action: "jobs.discard").count }, 1 do
      post app_path("/jobs/#{job.active_job_id}/discard")
    end
    assert_response :redirect
    assert_not SolidQueue::Job.exists?(job.id)
    assert_equal job.active_job_id, StaffAuditEvent.newest_first.first.metadata["job_id"]
  end

  test "staff bulk retry and bulk discard are audited" do
    retried = create_failed_job
    sign_in_as @staff

    assert_difference -> { StaffAuditEvent.where(action: "jobs.retry").count }, 1 do
      post app_path("/jobs/bulk_retries")
    end
    assert_response :redirect
    assert_not SolidQueue::FailedExecution.exists?(job_id: retried.id)
    assert_equal true, StaffAuditEvent.newest_first.first.metadata["bulk"]

    discarded = create_failed_job
    assert_difference -> { StaffAuditEvent.where(action: "jobs.discard").count }, 1 do
      post app_path("/jobs/bulk_discards")
    end
    assert_response :redirect
    assert_not SolidQueue::Job.exists?(discarded.id)
  end

  test "retrying a job that doesn't exist is not audited" do
    sign_in_as @staff
    assert_no_difference -> { StaffAuditEvent.count } do
      post app_path("/jobs/#{SecureRandom.uuid}/retry")
    end
    assert_response :redirect
  end
end
