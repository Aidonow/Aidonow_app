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

  # { "love" => 2, "fine" => 1, "no" => 0 } — anonymous totals
  # Works in memory so `includes(:votes)` avoids one query per card.
  def vote_counts
    Vote::RATINGS.to_h { |key, value| [key, votes.count { |v| v.rating == value }] }
  end

  def vote_by(user)
    votes.find { |v| v.user_id == user.id }
  end

  def maps_url
    query = [name, area, event.destination].compact_blank.join(", ")
    "https://www.google.com/maps/search/?api=1&query=#{ERB::Util.url_encode(query)}"
  end
end
