# Simple numbered pagination for the staff pages (no gem): fetches one row
# more than a page to know whether a next page exists.
module Staff
  module Pagination
    MAX_PAGE = 10_000

    module_function

    def page_from(param)
      param.to_i.clamp(1, MAX_PAGE)
    end

    # Returns [records, next_page or nil].
    def paginate(scope, page:, per_page:)
      records = scope.offset((page - 1) * per_page).limit(per_page + 1).to_a
      next_page = page + 1 if records.size > per_page && page < MAX_PAGE
      [ records.first(per_page), next_page ]
    end
  end
end
