# Emails the PDF receipt of a successful charge to the account's billing
# email (the owner's email). Sent by ChargeReceipt#email_once, once per charge.
class ReceiptMailer < ApplicationMailer
  def receipt
    @charge = params.fetch(:charge)
    @receipt = ChargeReceipt.new(@charge)
    @account = @receipt.account

    attachments[@receipt.filename] = { mime_type: "application/pdf", content: @receipt.render }
    mail to: @account.email, subject: "Your #{Pay.business_name} receipt for #{@receipt.amount}"
  end
end
