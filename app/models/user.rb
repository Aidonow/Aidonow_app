class User < ApplicationRecord
  # Include default devise modules. Others available are:
  # :confirmable, :lockable, :timeoutable, :trackable and :omniauthable
  devise :database_authenticatable, :registerable,
         :recoverable, :rememberable, :validatable

  has_many :events, dependent: :destroy
  has_many :invitations, dependent: :destroy
  has_many :invited_events, through: :invitations, source: :event
  has_many :preferences, dependent: :destroy
  has_one :profile, -> { where(event_id: nil) }, class_name: "Preference"
  has_many :votes, dependent: :destroy

  # No name column yet: a user's name is the part of their email before the @
  scope :name_starts_with, ->(query) { where("users.email ILIKE ?", "#{sanitize_sql_like(query.to_s.strip.downcase)}%") }

  def self.find_by_name(name)
    where("users.email ILIKE ?", "#{sanitize_sql_like(name.to_s.strip.downcase)}@%").first
  end

  # People you've shared a trip with: anyone who organized or accepted a trip
  # you organized or accepted. Only they show up in the invite autocomplete.
  def travel_companions
    my_trips = Event.where(user_id: id)
                    .or(Event.where(id: invitations.where(status: "accepted").select(:event_id)))
                    .select(:id)
    User.where(id: Event.where(id: my_trips).select(:user_id))
        .or(User.where(id: Invitation.where(event_id: my_trips, status: "accepted").select(:user_id)))
        .where.not(id: id)
  end

  def initial
    (try(:username).presence || email).to_s.first.to_s.upcase
  end
end
