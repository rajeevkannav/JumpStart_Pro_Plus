# /staff/audit — the append-only log of staff actions, newest first, for
# staff only (everyone else gets a 404). The action filter only accepts
# actions that have been recorded; anything else shows the whole log.
module Staff
  class AuditEventsController < ApplicationController
    require_staff
    rate_limit to: 120, within: 1.minute

    def index
      @actions = StaffAuditEvent.recorded_actions
      @action = params[:filter_action].presence_in(@actions)
      @page = Staff::Pagination.page_from(params[:page])

      events = StaffAuditEvent.includes(:staff_user).newest_first
      events = events.where(action: @action) if @action
      @events, @next_page = Staff::Pagination.paginate(events, page: @page, per_page: StaffAuditEvent::PER_PAGE)
    end
  end
end
