class Suggestion < ApplicationRecord
  KINDS = %w[eat activity].freeze

  belongs_to :event
  has_many :votes, dependent: :destroy

  validates :name, presence: true
  validates :kind, inclusion: { in: KINDS }

  scope :eat,      -> { where(kind: "eat") }
  scope :activity, -> { where(kind: "activity") }

  # The AI's reasons, one per line ("📍 200 m from Tate Modern")
  def reasons
    content.to_s.lines.map(&:strip).reject(&:blank?)
  end

  # Works in memory so `includes(:votes)` avoids one query per card
  def vote_by(user)
    votes.find { |v| v.user_id == user.id }
  end

  def maps_url
    query = [name, area, event.destination].compact_blank.join(", ")
    "https://www.google.com/maps/search/?api=1&query=#{ERB::Util.url_encode(query)}"
  end
end
