module Api
  module V1
    # Sign in and out for API clients such as the mobile apps.
    #
    # POST /api/v1/auth exchanges an email address, password and (with 2FA
    # on) a TOTP or unused recovery code for a new personal API token, shown
    # once. Every failure answers the same 401 invalid_credentials, so the
    # response never says which part was wrong or whether the email exists;
    # the one exception is otp_required, sent only after a correct password.
    #
    # DELETE /api/v1/auth revokes the token that authenticated the request.
    class AuthController < BaseController
      ATTEMPTS = 5
      WINDOW = 15.minutes
      DEFAULT_DEVICE_NAME = "API sign-in".freeze

      skip_before_action :authenticate_api_token, only: :create

      rate_limit to: ATTEMPTS, within: WINDOW, only: :create, scope: "api_v1_auth", name: "ip",
        with: :too_many_attempts
      rate_limit to: ATTEMPTS, within: WINDOW, only: :create, scope: "api_v1_auth", name: "email",
        by: -> { "email-#{OpenSSL::Digest::SHA256.hexdigest(normalized_email)}" }, with: :too_many_attempts

      def create
        user = User.active.authenticate_by(email_address: normalized_email, password: string_param(:password).to_s)
        return invalid_credentials unless user&.email_confirmed?

        if user.two_factor_enabled?
          code = string_param(:otp_code)
          return render_error("otp_required", :unauthorized) if code.blank?
          return invalid_credentials unless user.verify_two_factor(code)
        end

        @user = user
        token, @plain_token = ApiToken.generate(user: user, name: device_name)
        if @plain_token
          response.headers["Cache-Control"] = "no-store"
          render :create, status: :created
        else
          render json: { error: "token_limit_reached", message: token.errors.full_messages.to_sentence },
            status: :unprocessable_entity
        end
      end

      def destroy
        @api_token.revoke!
        head :no_content
      end

      private
        # Scalar params only, so arrays or hashes never reach the queries.
        def string_param(key)
          value = params[key]
          value.is_a?(String) ? value : nil
        end

        def normalized_email
          string_param(:email_address).to_s.strip.downcase
        end

        def device_name
          string_param(:device_name).to_s.squish.first(100).presence || DEFAULT_DEVICE_NAME
        end

        def invalid_credentials
          render_error("invalid_credentials", :unauthorized)
        end

        def too_many_attempts
          render_error("rate_limited", :too_many_requests)
        end
    end
  end
end
