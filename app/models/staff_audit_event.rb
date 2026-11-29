# An append-only record of something a staff user did (e.g. publishing an
# announcement). Rows are written once with StaffAuditEvent.record! and are
# read-only from then on: updating, destroying or deleting a saved event
# raises, so the log can't be rewritten through the model.
class StaffAuditEvent < ApplicationRecord
  PER_PAGE = 50
  ACTION_FORMAT = /\A[a-z_]+\.[a-z_]+\z/

  belongs_to :staff_user, class_name: "User"
  # The target may since have been deleted (target_type/target_id remain).
  belongs_to :target, polymorphic: true, optional: true

  validates :action, presence: true, length: { maximum: 100 }, format: { with: ACTION_FORMAT }
  validate :staff_user_is_staff, on: :create

  scope :newest_first, -> { order(created_at: :desc, id: :desc) }

  # Records +action+ (e.g. "announcement.create") by +staff+ on +target+.
  # +request+ supplies the client IP; it may be nil outside a request.
  def self.record!(staff:, action:, request:, target: nil, metadata: {})
    create!(
      staff_user: staff,
      action: action,
      target_type: target&.class&.polymorphic_name,
      target_id: target&.id,
      metadata: metadata.to_h,
      ip_address: request&.remote_ip
    )
  end

  # Actions that have been recorded so far, for the filter.
  def self.recorded_actions
    distinct.order(:action).pluck(:action)
  end

  def readonly?
    persisted? || super
  end

  # ActiveRecord's #delete skips the readonly check; close that path too.
  def delete
    raise ActiveRecord::ReadOnlyRecord, "#{self.class} is append-only"
  end

  def destroy
    raise ActiveRecord::ReadOnlyRecord, "#{self.class} is append-only"
  end

  def target_label
    return if target_type.blank?

    [ target_type.demodulize.titleize, target_id && "##{target_id}" ].compact.join(" ")
  end

  private
    def staff_user_is_staff
      errors.add(:staff_user, "must be staff") unless staff_user&.staff?
    end
end
