# A GitHub or Google identity a user can sign in with. Belongs to a user,
# not to an account (tenant): it is always reached through
# Current.user.connected_accounts, never with an unscoped find.
class ConnectedAccount < ApplicationRecord
  belongs_to :user

  validates :provider, inclusion: { in: OauthProviders::ALL }
  validates :uid, presence: true, uniqueness: { scope: :provider }
  validates :provider, uniqueness: { scope: :user_id, message: "is already connected" }

  normalizes :email, with: ->(e) { e.strip.downcase }

  def provider_name
    OauthProviders.name_for(provider)
  end
end
