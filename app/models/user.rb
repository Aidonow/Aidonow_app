class User < ApplicationRecord
  has_many :organized_events, class_name: "Event", foreign_key: :user_id, dependent: :destroy
  has_many :invitations, dependent: :destroy
  has_many :events, through: :invitations
  has_many :preferences, dependent: :destroy
  has_many :votes, dependent: :destroy

  # Rails 7.1+ : nettoie les valeurs avant validation
  normalizes :email, with: ->(email) { email.strip.downcase }
  normalizes :first_name, :last_name, with: ->(name) { name.strip }

  validates :first_name, presence: true, length: { maximum: 50 }
  validates :last_name,  presence: true, length: { maximum: 50 }

  validates :email, presence: true,
                    length: { maximum: 255 },
                    format: { with: URI::MailTo::EMAIL_REGEXP, message: "n'est pas valide" },
                    uniqueness: { case_sensitive: false }

  # Préférences du profil : facultatives, mais limitées en taille
  validates :pref_foods, :pref_interests, length: { maximum: 500 }, allow_blank: true
  validates :pref_budget, length: { maximum: 100 }, allow_blank: true
  # Si pref_budget est un nombre :
  # validates :pref_budget, numericality: { greater_than_or_equal_to: 0 }, allow_nil: true

  # Si tu n'utilises pas Devise :
  # has_secure_password
  # validates :password, length: { minimum: 8 }, if: -> { password.present? }

  def full_name
    "#{first_name} #{last_name}"
  end
end