module ApplicationHelper
  APP_NAME = "JumpStart Pro Plus".freeze

  # The <title> for every page. Views set it with `content_for :title, "..."`.
  # Hotwire Native apps show the title as the screen title, so inside the apps
  # it is just the page name; browsers also get the product name appended.
  def page_title
    return APP_NAME unless content_for?(:title)
    return content_for(:title) if hotwire_native_app?

    safe_join([ content_for(:title), APP_NAME ], " · ")
  end

  DEFAULT_DESCRIPTION = "JumpStart Pro Plus is a multi-tenant SaaS starter with team accounts, " \
    "billing, two-factor sign-in and a JSON API.".freeze

  # Description, canonical URL, OpenGraph and Twitter card tags for <head>.
  # Views set `content_for :description`; public pages opt in to indexing
  # with SearchIndexing. Every other page is noindex and its tags use only
  # the product name and default description: page titles there can name a
  # user or account, and their URLs can carry tokens, so neither the page
  # title nor the URL goes into a meta tag.
  def page_meta_tags
    indexable = search_indexable?
    title = indexable && content_for?(:title) ? content_for(:title) : APP_NAME
    description = indexable && content_for?(:description) ? content_for(:description) : DEFAULT_DESCRIPTION
    base_url = Sitemap.base_url(request)

    tags = [ tag.meta(name: "description", content: description) ]
    if indexable
      url = base_url + request.path
      tags << tag.link(rel: "canonical", href: url)
      tags << tag.meta(property: "og:url", content: url)
    else
      tags << tag.meta(name: "robots", content: "noindex, nofollow")
    end
    tags << tag.meta(property: "og:title", content: title)
    tags << tag.meta(property: "og:description", content: description)
    tags << tag.meta(property: "og:type", content: "website")
    tags << tag.meta(property: "og:site_name", content: APP_NAME)
    tags << tag.meta(property: "og:image", content: "#{base_url}/icon.png")
    tags << tag.meta(name: "twitter:card", content: "summary")
    safe_join(tags, "\n")
  end

  def build_sha
    ENV.fetch("RAILWAY_GIT_COMMIT_SHA", "dev")[0..7]
  end

  def database_status
    ActiveRecord::Base.connection.execute("SELECT 1")
    "Connected"
  rescue StandardError
    "Disconnected"
  end

  def app_environment
    Rails.env
  end
end
