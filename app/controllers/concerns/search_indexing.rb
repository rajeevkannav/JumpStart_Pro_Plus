# Search engines may index a page only when its controller opts in:
#
#   class PagesController < ApplicationController
#     allow_search_indexing only: :home
#   end
#
# Every other page (anything behind sign-in, /settings, /staff, invitation
# and password-reset links) renders <meta name="robots" content="noindex,
# nofollow"> through ApplicationHelper#page_meta_tags. Opting in is per
# action, so a failed form post that re-renders a public view stays noindex.
module SearchIndexing
  extend ActiveSupport::Concern

  included do
    helper_method :search_indexable?
  end

  class_methods do
    def allow_search_indexing(**options)
      before_action(:allow_search_indexing!, **options)
    end
  end

  private
    def allow_search_indexing!
      @search_indexable = true
    end

    def search_indexable?
      @search_indexable == true && request.get?
    end
end
