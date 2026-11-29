class EmailConfirmationsController < ApplicationController
  allow_unauthenticated_access only: %i[ show ]
  before_action :require_authentication, only: %i[ create ]

  rate_limit to: 3, within: 10.minutes, only: :create, by: -> { Current.user&.id || request.remote_ip }, with: -> {
    respond_to do |format|
      format.html { redirect_to root_path, alert: t("flashes.rate_limited") }
      format.json { render json: { error: t("flashes.rate_limited") }, status: :too_many_requests }
    end
  }

  def show
    if user = User.find_by_token_for(:email_confirmation, params[:token])
      user.update!(email_confirmed_at: Time.current)
      redirect_to root_path, notice: t("flashes.email_confirmations.confirmed")
    else
      redirect_to root_path, alert: t("flashes.email_confirmations.invalid")
    end
  end

  def create
    if Current.user.email_confirmed?
      redirect_to root_path, notice: t("flashes.email_confirmations.already_confirmed")
    else
      begin
        UserMailer.email_confirmation(Current.user).deliver_later
      rescue => e
        Rails.logger.error "Failed to resend confirmation email: #{e.class}"
      end
      redirect_to root_path, notice: t("flashes.email_confirmations.sent")
    end
  end
end
