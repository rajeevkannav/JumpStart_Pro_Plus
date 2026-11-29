# When the PDF receipt of a charge was emailed to the billing email, so a
# re-delivered charge.succeeded webhook never sends it twice.
class AddReceiptEmailedAtToPayCharges < ActiveRecord::Migration[8.1]
  def change
    add_column :pay_charges, :receipt_emailed_at, :datetime, if_not_exists: true
  end
end
