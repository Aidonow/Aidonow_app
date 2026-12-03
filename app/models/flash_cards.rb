# One user's voting deck: a single pile of cards, the restaurants then the places to visit,
# each in the order of the trip's schedule.
#
#   deck = FlashCards.new(event.ordered_suggestions.includes(:votes).to_a, current_user)
#   deck.unrated_cards # => the cards still to rate, in deck order
class FlashCards
  def initialize(suggestions, user)
    @suggestions = suggestions
    @user = user
  end

  # Restaurants first, then places to visit
  def cards
    Suggestion::KINDS.flat_map { |kind| pile(kind) }
  end

  def unrated_cards
    cards.reject { |s| rated?(s) }
  end

  def pile(kind)
    @suggestions.select { |s| s.kind == kind }
  end

  def rated?(suggestion)
    suggestion.vote_by(@user).present?
  end

  def rated_count(kind = nil)
    (kind ? pile(kind) : @suggestions).count { |s| rated?(s) }
  end

  def size
    @suggestions.size
  end

  def all_rated?
    @suggestions.any? && @suggestions.all? { |s| rated?(s) }
  end

  def find(id)
    @suggestions.find { |s| s.id == id.to_i }
  end
end
