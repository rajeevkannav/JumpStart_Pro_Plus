# An app-wide "What's New" entry written by staff. It isn't tenant data: every
# signed-in user sees the published ones. A draft has no published_at; one
# with a future published_at stays hidden until then.
#
# The body is plain text. Views render it with simple_format, which escapes it,
# so stored HTML is always shown as text.
class Announcement < ApplicationRecord
  KINDS = %w[ new improvement fix ].freeze

  validates :title, presence: true, length: { maximum: 200 }
  validates :body, presence: true, length: { maximum: 10_000 }
  validates :kind, inclusion: { in: KINDS }

  scope :published, -> { where(published_at: ..Time.current) }
  scope :newest_first, -> { order(published_at: :desc, id: :desc) }

  # Published announcements the user hasn't seen yet (newer than their last
  # visit to /whats_new).
  def self.unread_by?(user)
    return false unless user

    scope = published
    scope = scope.where(arel_table[:published_at].gt(user.announcements_read_at)) if user.announcements_read_at
    scope.exists?
  end

  def published?
    published_at.present? && published_at <= Time.current
  end

  # "New", "Improvement" or "Fix" (announcements.kinds in the locale file).
  def self.kind_label(kind)
    KINDS.include?(kind.to_s) ? I18n.t("announcements.kinds.#{kind}") : kind.to_s.humanize
  end

  def kind_label
    self.class.kind_label(kind)
  end
end
