class Suggestion < ApplicationRecord
  KINDS = %w[eat visit].freeze

  belongs_to :event
  has_many :votes, dependent: :destroy

  validates :name, presence: true
  validates :kind, inclusion: { in: KINDS }

  scope :eat,   -> { where(kind: "eat") }
  scope :visit, -> { where(kind: "visit") }

  # The AI's reasons, one per line ("📍 200 m from Tate Modern")
  def reasons
    content.to_s.lines.map(&:strip).reject(&:blank?)
  end

  # Group average, e.g. 4.3 — nil until someone has rated.
  # Works in memory so `includes(:votes)` avoids one query per card.
  def average_rating
    return if votes.empty?

    (votes.sum(&:rating).to_f / votes.size).round(1)
  end

  def vote_by(user)
    votes.find { |v| v.user_id == user.id }
  end

  def maps_url
    query = [name, area, event.destination].compact_blank.join(", ")
    "https://www.google.com/maps/search/?api=1&query=#{ERB::Util.url_encode(query)}"
  end
end
