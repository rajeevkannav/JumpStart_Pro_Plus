module Api
  module V1
    # The token's own user.
    class MeController < BaseController
      def show
        @user = Current.user
      end
    end
  end
end
