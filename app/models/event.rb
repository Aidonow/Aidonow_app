class Event < ApplicationRecord
  CATEGORIES = %w[trip hangout].freeze

  belongs_to :user
  has_many :invitations, dependent: :destroy
  has_many :preferences, dependent: :destroy
  has_many :suggestions, dependent: :destroy
  has_one :result, dependent: :destroy
  has_secure_token :invitation_link

  before_validation :default_title

  validates :title, :destination, :category, :time_from, presence: true
  validates :category, inclusion: { in: CATEGORIES }
  validate :time_to_after_time_from

  # Token for the shareable /join link (older events may not have one yet)
  def join_token
    regenerate_invitation_link if invitation_link.blank?
    invitation_link
  end

  def organizer?(user)
    user_id == user&.id
  end

  def participant?(user)
    organizer?(user) || invitations.exists?(user: user)
  end

  # Organizer first, then everyone invited who hasn't declined
  def members
    [user] + invitations.reject(&:declined?).map(&:user)
  end

  def upcoming?
    (time_to || time_from) >= Time.current
  end

  # Events the user organizes or is invited to
  def self.accessible_by(user)
    left_joins(:invitations)
      .where(user: user)
      .or(left_joins(:invitations).where(invitations: { user_id: user.id }))
      .distinct
  end

  private

  def default_title
    self.title = destination if title.blank?
  end

  def time_to_after_time_from
    return if time_from.blank? || time_to.blank?

    errors.add(:time_to, "must be after departure") if time_to < time_from
  end
end
