module Settings
  # The signed-in user's personal API tokens. Everything goes through
  # Current.user.api_tokens, so another user's token id is a 404.
  #
  # `create` shows the plain token exactly once (rendered, never redirected
  # or stored, with Cache-Control: no-store); afterwards only its name and
  # usage are visible. `destroy` revokes the token instead of deleting it.
  class ApiTokensController < ApplicationController
    require_sudo except: :index
    rate_limit to: 10, within: 3.minutes, only: %i[ create destroy ], with: -> {
      redirect_to settings_api_tokens_path, alert: t("flashes.rate_limited")
    }

    def index
      @api_tokens = Current.user.api_tokens.newest_first.limit(100)
    end

    def new
      @api_token = Current.user.api_tokens.new
      @expiry = ApiToken::DEFAULT_EXPIRY
    end

    def create
      @expiry = ApiToken::EXPIRY_OPTIONS.key?(params[:expires_in]) ? params[:expires_in] : ApiToken::DEFAULT_EXPIRY
      @api_token, @plain_token = ApiToken.generate(user: Current.user, name: api_token_params[:name],
        expires_in: ApiToken::EXPIRY_OPTIONS[@expiry])

      if @plain_token
        response.headers["Cache-Control"] = "no-store"
        flash.now[:notice] = t("flashes.settings.api_tokens.created")
        render :created
      else
        render :new, status: :unprocessable_entity
      end
    end

    def destroy
      api_token = Current.user.api_tokens.find(params[:id])
      api_token.revoke!
      redirect_to settings_api_tokens_path, notice: t("flashes.settings.api_tokens.revoked", name: api_token.name)
    end

    private
      def api_token_params
        params.fetch(:api_token, {}).permit(:name)
      end

      # POST/DELETE can't be replayed after confirming the password.
      def sudo_return_to
        action_name == "destroy" ? settings_api_tokens_path : new_settings_api_token_path
      end
  end
end
