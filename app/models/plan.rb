# A plan from config/plans.yml.
#
#   Plan.all            every plan in the file, in order
#   Plan.available      the plans on offer: free, plus each paid plan whose
#                       Stripe price env var is set (missing ones are hidden)
#   Plan.find("free")   one plan by id (nil if unknown)
#   Plan.for(account)   the account's current plan: free without an active
#                       subscription, otherwise the plan with that price id
#
# Price ids are read from ENV on every call, never cached.
class Plan
  FREE_ID = "free".freeze
  CONFIG_PATH = Rails.root.join("config/plans.yml")

  attr_reader :id, :name, :description, :amount, :currency, :interval, :price_env, :features

  def initialize(id:, name:, description: nil, amount: 0, currency: "usd", interval: nil, price_env: nil, features: [])
    @id = id.to_s
    @name = name
    @description = description
    @amount = amount.to_i
    @currency = currency.to_s
    @interval = interval&.to_s
    @price_env = price_env&.to_s
    @features = Array(features).freeze
    freeze
  end

  class << self
    def all
      definitions.map { |id, attributes| new(id: id, **attributes) }
    end

    def available
      all.select(&:available?)
    end

    def find(id)
      all.find { |plan| plan.id == id.to_s }
    end

    def free
      find(FREE_ID)
    end

    # The paid plan billed with this Stripe price id, or nil.
    def find_by_price_id(price_id)
      return if price_id.blank?

      all.find { |plan| plan.paid? && plan.price_id == price_id }
    end

    # Stands in for a subscription whose price isn't in plans.yml (or whose
    # env var has since been removed), so the page still says "paid".
    def unlisted
      new(id: "unlisted", name: I18n.t("plans.unlisted.name"), description: I18n.t("plans.unlisted.description"))
    end

    def for(account)
      subscription = account.active_subscription
      return free unless subscription

      find_by_price_id(subscription.processor_plan) || unlisted
    end

    private
      def definitions
        YAML.safe_load_file(CONFIG_PATH, symbolize_names: true).transform_keys(&:to_s)
      end
  end

  def free?
    id == FREE_ID
  end

  def paid?
    price_env.present?
  end

  # The Stripe price id from ENV, or nil (free plans have none).
  def price_id
    ENV[price_env].presence if paid?
  end

  # Free is always on offer; a paid plan only when its price id is set.
  def available?
    free? || price_id.present?
  end

  def ==(other)
    other.is_a?(Plan) && other.id == id
  end
  alias eql? ==

  def hash
    id.hash
  end
end
