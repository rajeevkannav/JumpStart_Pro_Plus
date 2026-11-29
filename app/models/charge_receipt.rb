# The PDF receipt of one successful Pay::Charge, built with the receipts gem
# (the PDF library Pay's receipts use) and Pay's business name.
#
#   receipt = ChargeReceipt.new(charge)
#   receipt.render      # PDF bytes
#   receipt.filename    # "receipt-2026-11-02-42.pdf"
#   receipt.email_once  # emails it to the billing email, once per charge
#
# A receipt shows the account name and billing email, what was paid for,
# the amount, the date and the card's last 4 digits only. Everything comes
# from the stored charge: rendering never calls Stripe.
class ChargeReceipt
  # Rows of a receipt and of the PDF table are Prawn inline-formatted text,
  # so text from the database is escaped before it is placed in them.
  PRAWN_ESCAPES = { "&" => "&amp;", "<" => "&lt;", ">" => "&gt;" }.freeze

  # Paid (and not failed or pending) charges with an amount have a receipt.
  # Charges from Pay's fake processor have no Stripe status and count as paid.
  def self.available?(charge)
    status = charge.object.is_a?(Hash) ? charge.object["status"].to_s : ""
    charge.amount.to_i.positive? && (status.empty? || status == "succeeded")
  end

  attr_reader :charge

  def initialize(charge)
    @charge = charge
  end

  def account
    charge.customer.owner
  end

  def number
    "#{charge.created_at.strftime("%Y%m%d")}-#{charge.id}"
  end

  def filename
    "receipt-#{charge.created_at.to_date.iso8601}-#{charge.id}.pdf"
  end

  def date
    I18n.l(charge.created_at.to_date, format: :long)
  end

  def amount
    format_amount(charge.amount)
  end

  def amount_refunded
    format_amount(charge.amount_refunded) if charge.refunded?
  end

  # "Support pack", "Pro monthly subscription", or a generic payment line.
  def description
    if SupportPack.charge?(charge)
      I18n.t("support_pack.name")
    elsif (subscription = charge.subscription)
      I18n.t("receipts.subscription", plan: (Plan.find_by_price_id(subscription.processor_plan) || Plan.unlisted).name)
    else
      I18n.t("receipts.payment_to", business: Pay.business_name)
    end
  end

  # "Visa ending in 4242". Only the last 4 digits are ever shown.
  def payment_method
    last4 = charge.last4.to_s.gsub(/\D/, "").last(4)
    brand = charge.brand.to_s.strip.titleize.presence || I18n.t("receipts.card")
    last4.present? ? I18n.t("receipts.card_ending", brand: brand, last4: last4) : brand
  end

  # Account name, then the billing email (the owner's email).
  def recipient
    [ account&.name, account&.email ].compact_blank
  end

  def details
    [
      [ I18n.t("receipts.receipt_number"), number ],
      [ I18n.t("receipts.date_paid"), date ],
      [ I18n.t("receipts.payment_method"), payment_method ]
    ]
  end

  def line_items
    items = [
      [ I18n.t("receipts.description"), I18n.t("receipts.amount") ],
      [ description, amount ],
      [ I18n.t("receipts.amount_paid"), amount ]
    ]
    items << [ I18n.t("receipts.refunded"), amount_refunded ] if amount_refunded
    items
  end

  def render
    pdf.render
  end

  # Emails the receipt to the billing email, unless it was emailed before.
  # receipt_emailed_at is claimed in one UPDATE, so concurrent or repeated
  # webhooks for the same charge send it once. Returns true when it was sent.
  def email_once
    return false unless self.class.available?(charge) && account&.email.present?
    return false unless Pay::Charge.where(id: charge.id, receipt_emailed_at: nil).update_all(receipt_emailed_at: Time.current) == 1

    begin
      ReceiptMailer.with(charge: charge).receipt.deliver_now
    rescue StandardError
      # Not sent (e.g. Resend is down): release the claim so a retry sends it.
      Pay::Charge.where(id: charge.id).update_all(receipt_emailed_at: nil)
      raise
    end
    true
  end

  private
    def pdf
      Receipts::Receipt.new(
        title: I18n.t("receipts.title"),
        company: { name: escape(Pay.business_name), address: escape(I18n.t("receipts.test_mode")), email: nil, display: [ :address ] },
        details: details.map { |label, value| [ "<b>#{escape(label)}</b>", escape(value) ] },
        recipient: recipient.each_with_index.map { |line, index| index.zero? ? "<b>#{escape(line)}</b>" : escape(line) },
        line_items: line_items.each_with_index.map { |row, index| index.zero? || index >= 2 ? row.map { |cell| "<b>#{escape(cell)}</b>" } : row.map { |cell| escape(cell) } },
        footer: escape(I18n.t("receipts.footer"))
      )
    end

    def escape(text)
      text.to_s.gsub(/[&<>]/, PRAWN_ESCAPES)
    end

    def format_amount(cents)
      Pay::Currency.format(cents.to_i, currency: charge.currency.presence || "usd")
    end
end
