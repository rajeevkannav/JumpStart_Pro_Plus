# GET /configurations/:platform.json — public Hotwire Native path configuration
# (see HotwireNativeConfiguration). Holds no user or account data, so it skips
# sessions and the browser check (native apps fetch it on launch) and can be
# cached publicly for five minutes. Unknown platforms are a 404.
class ConfigurationsController < ActionController::API
  CACHE_FOR = 5.minutes

  def show
    configuration = HotwireNativeConfiguration.find(params[:platform])
    return head :not_found unless configuration

    expires_in CACHE_FOR, public: true
    render json: configuration
  end
end
