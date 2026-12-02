class Invitation < ApplicationRecord
  include RefreshesEventPages

  STATUSES = %w[pending accepted declined].freeze

  belongs_to :event
  belongs_to :user

  attribute :status, :string, default: "pending"

  # Someone removed from the trip loses their profile and votes for it
  after_destroy :remove_participation

  validates :status, inclusion: { in: STATUSES }
  validates :user_id, uniqueness: { scope: :event_id, message: "is already invited" }
  validate :organizer_not_invited

  STATUSES.each do |s|
    define_method("#{s}?") { status == s }
  end

  private

  def remove_participation
    event.preferences.where(user: user).destroy_all
    Vote.where(user: user, suggestion_id: event.suggestion_ids).destroy_all
    event.reload.close_vote_if_everyone_voted! # they may have been the last one not to vote
  end

  def organizer_not_invited
    errors.add(:user, "is the organizer") if event && user && event.organizer?(user)
  end
end
