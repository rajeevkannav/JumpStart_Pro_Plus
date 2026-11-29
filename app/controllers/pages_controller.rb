class PagesController < ApplicationController
  allow_unauthenticated_access only: :home
  allow_search_indexing only: :home

  def home
  end
end
