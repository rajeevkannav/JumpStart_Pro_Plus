# JSON API v1. Requests authenticate with a personal API token sent as
# "Authorization: Bearer <token>" (see ApiToken.authenticate): no session,
# no cookies and no CSRF. Errors are JSON; anything a user can't see is a
# 404, never a 403, so other tenants' records can't be probed.
module Api
  module V1
    class BaseController < ActionController::API
      REALM = "JumpStart Pro Plus API".freeze
      BEARER_PATTERN = /\ABearer ([^\s,]+)\z/
      RATE_LIMIT = 60
      RATE_LIMIT_WINDOW = 1.minute

      before_action :force_json
      before_action :authenticate_api_token
      # Declared after authentication so it counts per token, not per IP,
      # and unauthenticated requests never use up a token's allowance. One
      # scope for the whole API, so the limit spans every endpoint. Skipped
      # for actions that don't authenticate (sign-in has its own limits).
      rate_limit to: RATE_LIMIT, within: RATE_LIMIT_WINDOW, scope: "api_v1", name: "token",
        by: -> { @api_token.id }, with: -> { render_error("rate_limited", :too_many_requests) },
        if: -> { @api_token }

      rescue_from ActiveRecord::RecordNotFound, with: :render_not_found

      # Catch-all for unknown /api/v1 paths (after authentication).
      def not_found
        render_not_found
      end

      private
        def force_json
          request.format = :json
        end

        def authenticate_api_token
          plain = request.authorization.to_s[BEARER_PATTERN, 1]
          @api_token = ApiToken.authenticate(plain) if plain

          if @api_token
            Current.user = @api_token.user
            @api_token.record_use!
          else
            headers["WWW-Authenticate"] = %(Bearer realm="#{REALM}")
            render_error("unauthorized", :unauthorized)
          end
        end

        def render_not_found
          render_error("not_found", :not_found)
        end

        def render_error(code, status)
          render json: { error: code }, status: status
        end
    end
  end
end
