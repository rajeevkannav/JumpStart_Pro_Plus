# Public, static developer documentation. Holds no user or account data,
# so anyone (signed in or not) can read it.
class DocsController < ApplicationController
  allow_unauthenticated_access only: :api
  allow_search_indexing only: :api

  # GET /docs/api — reference for the JSON API v1 (see Api::V1::BaseController).
  def api
  end
end
