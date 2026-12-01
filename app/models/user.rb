class User < ApplicationRecord
  # Include default devise modules. Others available are:
  # :confirmable, :lockable, :timeoutable, :trackable and :omniauthable
  devise :database_authenticatable, :registerable,
         :recoverable, :rememberable, :validatable

  has_many :events, dependent: :destroy
  has_many :invitations, dependent: :destroy
  has_many :invited_events, through: :invitations, source: :event
  has_many :preferences, dependent: :destroy
  has_many :votes, dependent: :destroy

  def initial
    (try(:username).presence || email).to_s.first.to_s.upcase
  end
end
