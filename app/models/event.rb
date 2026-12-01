class Event < ApplicationRecord
  CATEGORIES = %w[trip outing].freeze

  belongs_to :user
  has_many :invitations, dependent: :destroy
  has_many :preferences, dependent: :destroy
  has_many :suggestions, dependent: :destroy
  has_one :result, dependent: :destroy
  has_secure_token :invitation_link

  validates :title, :destination, :category, :time_from, presence: true
  validates :category, inclusion: { in: CATEGORIES }
  validate :time_to_after_time_from

  def organizer?(user)
    user_id == user&.id
  end

  def participant?(user)
    organizer?(user) || invitations.exists?(user: user)
  end

  # Events the user organizes or is invited to
  def self.accessible_by(user)
    left_joins(:invitations)
      .where(user: user)
      .or(left_joins(:invitations).where(invitations: { user_id: user.id }))
      .distinct
  end

  private

  def time_to_after_time_from
    return if time_from.blank? || time_to.blank?

    errors.add(:time_to, "must be after departure") if time_to < time_from
  end
end
