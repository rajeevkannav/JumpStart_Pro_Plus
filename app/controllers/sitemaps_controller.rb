# GET /sitemap.xml — the public pages only (see Sitemap). Holds no user or
# account data, so it is the same for everyone and cacheable by proxies.
class SitemapsController < ApplicationController
  allow_unauthenticated_access only: :show

  def show
    expires_in 1.hour, public: true
    @urls = Sitemap.urls(Sitemap.base_url(request))
  end
end
