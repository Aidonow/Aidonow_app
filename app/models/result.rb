class Result < ApplicationRecord
  include RefreshesEventPages

  belongs_to :event

  validates :content, presence: true
  validates :event_id, uniqueness: true

  # Nombre total de votes sur les suggestions de l'événement
  def total_votes
    event.suggestions.joins(:votes).count
  end

  # Suggestion ayant reçu le plus de votes
  def favorite_suggestion
    event.suggestions
         .joins(:votes)
         .group("suggestions.id")
         .order(Arel.sql("COUNT(votes.id) DESC, suggestions.id ASC"))
         .first
  end
end
