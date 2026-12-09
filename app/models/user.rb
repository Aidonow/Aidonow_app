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
  has_many :notifications, dependent: :destroy

  # Pictures the user can pick in their profile: app/assets/images/avatars/<name>.webp (Aido first)
  AVATARS = (["aido"] + (Dir[Rails.root.join("app/assets/images/avatars/*.webp")]
                           .map { |f| File.basename(f, ".webp") }.sort - ["aido"])).freeze

  validates :username, presence: true, length: { maximum: 30 }
  validates :avatar, inclusion: { in: AVATARS }, allow_blank: true
  before_validation { self.avatar = avatar.presence }
  before_validation { self.username = username.to_s.strip }

  # Invite autocomplete: matches the start of the name or of the email
  scope :name_starts_with, ->(query) {
    q = "#{sanitize_sql_like(query.to_s.strip.downcase)}%"
    where("users.username ILIKE :q OR users.email ILIKE :q", q: q)
  }

  # "Hugo" finds the user named Hugo (or, failing that, hugo@...)
  def self.find_by_name(name)
    name = name.to_s.strip
    where("users.username ILIKE ?", sanitize_sql_like(name)).first ||
      where("users.email ILIKE ?", "#{sanitize_sql_like(name.downcase)}@%").first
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

  def avatar_path
    "avatars/#{avatar}.webp" if AVATARS.include?(avatar)
  end

  def initial
    (try(:username).presence || email).to_s.first.to_s.upcase
  end
end
