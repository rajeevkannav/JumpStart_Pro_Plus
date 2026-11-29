class SudosController < ApplicationController
  # Sudo is never granted in an impersonated session.
  before_action :refuse_while_impersonating, if: -> { Current.session.impersonated? }
  rate_limit to: 10, within: 3.minutes, only: :create, with: -> {
    redirect_to new_sudo_path(return_to: safe_return_to(params[:return_to])), alert: t("flashes.rate_limited")
  }

  def new
    @return_to = safe_return_to(params[:return_to])
  end

  def create
    @return_to = safe_return_to(params[:return_to])

    if Current.user.authenticate(params[:password].to_s)
      Current.session.sudo!
      redirect_to @return_to || root_path, notice: t("flashes.sudos.confirmed")
    else
      flash.now[:alert] = t("flashes.sudos.incorrect")
      render :new, status: :unprocessable_entity
    end
  end
end
