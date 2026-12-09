# A step of a trip that a member should know about ("Suggestions are ready: vote now!").
# Shown as a pop-up the member taps to go to that step: live when the app is open (Turbo stream of
# the member, nobody else's), otherwise at their next visit (the unread ones, see layouts/application).
# Read once shown (NotificationsController#read). Never sent to the member who made the step happen.
class Notification < ApplicationRecord
  KINDS = %w[everyone_ready vote_launched suggestions_ready suggestions_failed vote_closed plan_ready].freeze
  SHOWN_AT_VISIT = 3 # unread ones shown when the app opens, newest first

  belongs_to :user
  belongs_to :event

  validates :kind, inclusion: { in: KINDS }

  scope :unread, -> { where(read_at: nil) }
  scope :newest_first, -> { order(created_at: :desc, id: :desc) }

  # Live: the pop-up appears on whatever page the member has open
  after_create_commit -> { broadcast_append_later_to [user, :notifications], target: "toasts", partial: "notifications/notification" }

  # Creates one notification per member, except `except` (who made the step happen)
  def self.notify(event, kind, to:, except: nil)
    Array(to).uniq.reject { |u| u == except }.each { |user| create!(user: user, event: event, kind: kind) }
  end

  def read!
    update!(read_at: Time.current) unless read_at
  end
end
