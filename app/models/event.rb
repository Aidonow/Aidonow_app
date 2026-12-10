class Event < ApplicationRecord
  CATEGORIES = %w[trip hangout].freeze
  # What the AI suggests: restaurants, activities, or both
  KINDS = { "eat" => "🍽️ Eat", "activity" => "🎯 Activity" }.freeze

  belongs_to :user
  has_many :invitations, dependent: :destroy
  has_many :preferences, dependent: :destroy
  # Withdrawn ones ("Cancel") are kept for the member but count nowhere: not for the group, not for the AI
  has_many :shared_preferences, -> { where(shared: true) }, class_name: "Preference"
  has_many :suggestions, dependent: :destroy
  has_many :votes, through: :suggestions
  has_one :result, dependent: :destroy
  has_many :notifications, dependent: :destroy
  has_secure_token :invitation_link
  serialize :kinds, coder: JSON, type: Array

  before_validation :default_title, :clean_kinds
  after_update_commit :refresh_pages

  validates :title, :destination, :category, :time_from, presence: true
  validates :category, inclusion: { in: CATEGORIES }
  validate :time_to_after_time_from
  validates :kinds, presence: { message: "pick at least one: Eat or Activity" }

  # Token for the shareable /join link (older events may not have one yet)
  def join_token
    regenerate_invitation_link if invitation_link.blank?
    invitation_link
  end

  def organizer?(user)
    user_id == user&.id
  end

  def participant?(user)
    organizer?(user) || invitations.where.not(status: "declined").exists?(user: user)
  end

  # Organizer first, then everyone invited who hasn't declined
  def members
    [user] + invitations.reject(&:declined?).map(&:user)
  end

  def wants?(kind) = kinds.include?(kind)

  # { "eat" => 5, "activity" => 3 } — how many suggestions of each kind
  def suggestion_counts
    suggestions.group(:kind).count
  end

  # The flash cards' order: the AI returns them in the order of the trip's schedule
  def ordered_suggestions
    suggestions.order(:created_at, :id)
  end

  # An AI call takes up to ~3 min (AI_CLIENT: 90 s timeout, 1 retry). A status still "generating" after
  # AI_STALE_AFTER means the job died (server restart, crash): it then counts as failed / can be restarted.
  AI_STALE_AFTER = 5.minutes
  AI_CLIENT = { timeout: 90, max_retries: 1 }.freeze

  def generating_suggestions?
    suggestions_status == "generating" && !stale?(suggestions_started_at)
  end

  # The AI answered with an error, its job died on the way, or it finished without any place
  # (older events: an empty answer used to count as done)
  def suggestions_failed?
    suggestions_status == "failed" || (suggestions_status == "generating" && stale?(suggestions_started_at)) ||
      (suggestions_status == "ready" && suggestions.none?)
  end

  # Asks the AI for suggestions (GenerateSuggestionsJob), unless it is already at work
  def generate_suggestions_later!
    return if generating_suggestions?

    update_columns(suggestions_status: "generating", suggestions_started_at: Time.current)
    refresh_pages # update_columns skips the callbacks
    GenerateSuggestionsJob.perform_later(self)
  end

  # Totals only: nobody can see what another member put in their profile
  def profile_stats
    prefs = shared_preferences.where(user_id: members.map(&:id)).to_a
    {
      profiles:    prefs.size,
      foods:       prefs.sum { |p| p.foods.size },
      interests:   prefs.sum { |p| p.interests.size },
      constraints: prefs.sum { |p| p.constraints.size },
      budgets:     prefs.count { |p| p.budgets.present? },
      notes:       prefs.count { |p| p.notes.present? }
    }
  end

  # --- Submitting votes (like sharing a profile: one explicit step per member) ---

  def voted_user_ids
    preferences.where.not(voted_at: nil).pluck(:user_id)
  end

  # Members who have shared their profile (tracker avatars, steps 0 and 1)
  def shared_user_ids
    shared_preferences.distinct.pluck(:user_id)
  end

  # Voted places with a photo, best average first; each answers #average_rating (tracker, step 4)
  def rated_photos
    suggestions.where.not(photo_url: [nil, ""]).joins(:votes).group(:id)
               .select("suggestions.*, AVG(votes.rating) AS average_rating")
               .order("average_rating DESC", :id)
  end

  def voted?(user)
    preferences.where(user: user).where.not(voted_at: nil).exists?
  end

  def voted_count
    (voted_user_ids & members.map(&:id)).size
  end

  def everyone_voted?
    voted_count == members.size
  end

  # [stars given, suggestions to rate] for this user
  def rating_progress(user)
    [votes.where(user: user).count, suggestions.count]
  end

  def rated_everything?(user)
    rated, total = rating_progress(user)
    total.positive? && rated == total
  end

  # Locks the user's votes; the last one to vote closes the vote right away
  def submit_votes!(user)
    preferences.find_by!(user: user).update!(voted_at: Time.current)
    close_vote_if_everyone_voted!(by: user)
  end

  # Also called when someone who hadn't voted is removed from the trip
  def close_vote_if_everyone_voted!(by: nil)
    return unless vote_open? && everyone_voted?

    update!(vote_deadline: Time.current)
    plan_later!(by: by)
  end

  # Once the vote is closed with ratings, asks the AI for the trip plan (GenerateTripPlanJob), only once:
  # the first caller sets plan_status, the others see it set and do nothing.
  # A job that died (still "generating" after AI_STALE_AFTER) is started again.
  # by: who closed the vote (the last one to vote), not told about it
  def plan_later!(by: nil)
    return if Result.exists?(event_id: id) || !vote_closed? || !votes.exists?

    first_start = Event.where(id: id, plan_status: nil).exists? # a restarted job doesn't tell again
    now = Time.current
    startable = Event.where(id: id, plan_status: nil)
                     .or(Event.where(id: id, plan_status: "generating", plan_started_at: [nil, ...(now - AI_STALE_AFTER)]))
    return unless startable.update_all(plan_status: "generating", plan_started_at: now) == 1

    self.plan_status = "generating"
    self.plan_started_at = now
    refresh_pages # update_all skips the callbacks
    Notification.notify(self, "vote_closed", to: members, except: by) if first_start
    GenerateTripPlanJob.perform_later(self)
  end

  # Vote closed with ratings but no plan saved yet: the AI is (about to be) working on it
  def generating_plan? = vote_closed? && votes.exists? && !plan_ready?

  def plan_ready? = Result.exists?(event_id: id)

  # The AI has finished and there is something to vote on
  def suggestions_ready?
    !generating_suggestions? && suggestions.exists?
  end

  VOTE_HOURS = (1..168).freeze # from 1 hour to a week

  # Every member (organizer + invitees who haven't declined) has shared a profile
  def all_profiles_shared?
    shared_preferences.where(user_id: members.map(&:id)).distinct.count(:user_id) == members.size
  end

  def vote_launched?
    vote_deadline.present?
  end

  def vote_open?
    vote_launched? && vote_deadline > Time.current
  end

  def vote_closed?
    vote_launched? && !vote_open?
  end

  # Opens the vote for `hours` hours and asks the AI for suggestions if there are none
  def launch_vote!(hours)
    update!(vote_deadline: hours.hours.from_now)
    VoteDeadlineJob.set(wait_until: vote_deadline).perform_later(self)
    Notification.notify(self, "vote_launched", to: members, except: user)
    return if suggestions.exists?

    generate_suggestions_later!
  end

  # Live updates: every open page of this event (event, suggestions, result) refreshes itself.
  # Pages subscribe with `turbo_stream_from event`; Turbo morphs only what changed.
  def refresh_pages
    broadcast_refresh_to(self)
  end

  # An event with no date yet counts as upcoming (still being planned)
  def upcoming?
    date = time_to || time_from
    date.nil? || date >= Time.current
  end

  # An end before 06:00 is the night of the day before ("19:00" → "01:00": an evening out)
  OVERNIGHT_UNTIL = 6

  # The date of the last day: the end date, or the day before for an end in the night.
  # 00:00 is not the night: it means "no time chosen" in the trip form (the whole day).
  def last_day
    return time_from&.to_date unless time_to

    day = time_to.to_date
    night = time_to.hour < OVERNIGHT_UNTIL && time_to.strftime("%H:%M") != "00:00"
    night && time_from && day > time_from.to_date ? day - 1 : day
  end

  # Happening right now: started, not over yet (no end time: until the end of the start day)
  def ongoing?
    return false unless time_from

    Time.current.between?(time_from, time_to || time_from.end_of_day)
  end

  # Events the user organizes or is invited to
  def self.accessible_by(user)
    left_joins(:invitations)
      .where(user: user)
      .or(left_joins(:invitations).where(invitations: { user_id: user.id }).where.not(invitations: { status: "declined" }))
      .distinct
  end

  private

  def stale?(started_at)
    started_at.nil? || started_at < AI_STALE_AFTER.ago
  end

  def default_title
    self.title = destination if title.blank?
  end

  # Drop blanks from the checkboxes and anything unknown, in the KINDS order
  def clean_kinds
    self.kinds = KINDS.keys & Array(kinds).map(&:to_s)
  end

  def time_to_after_time_from
    return if time_from.blank? || time_to.blank?

    errors.add(:time_to, "must be after departure") if time_to < time_from
  end
end
