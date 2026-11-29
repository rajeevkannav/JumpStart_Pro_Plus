# /staff/users — a read-only directory of every user for staff. Like the rest
# of /staff it spans all accounts, so it's gated on the global staff flag
# (RequireStaff): everyone else gets a 404, for existing and missing ids alike.
# Only non-secret facts are loaded into the views (never password or token
# digests, OTP secrets, recovery codes or session ids).
module Staff
  class UsersController < ApplicationController
    PER_PAGE = 25
    MAX_QUERY_LENGTH = 254

    require_staff
    rate_limit to: 120, within: 1.minute

    def index
      @query = params[:q].to_s.strip.downcase.first(MAX_QUERY_LENGTH)
      @page = Staff::Pagination.page_from(params[:page])

      users = User.order(created_at: :desc, id: :desc)
      users = users.where("email_address LIKE ?", "#{User.sanitize_sql_like(@query)}%") if @query.present?
      @users, @next_page = Staff::Pagination.paginate(users, page: @page, per_page: PER_PAGE)
    end

    def show
      @user = User.find(params[:id])
      @memberships = @user.account_users.includes(:account).order(:created_at, :id)
      @session_count = @user.sessions.count
      @active_api_token_count = @user.api_tokens.active.count
    end
  end
end
