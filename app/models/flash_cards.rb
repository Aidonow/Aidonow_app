# One user's voting deck: the suggestions split into an Eat pile and a Visit pile,
# each in the order of the trip's schedule. Positions are 1-based within a pile.
#
#   deck = FlashCards.new(event.ordered_suggestions.includes(:votes).to_a, current_user)
#   deck.start # => { kind: "eat", card: 1 }, or nil when everything is rated (recap)
class FlashCards
  def initialize(suggestions, user)
    @suggestions = suggestions
    @user = user
  end

  def pile(kind)
    @suggestions.select { |s| s.kind == kind }
  end

  def rated?(suggestion)
    suggestion.vote_by(@user).present?
  end

  def rated_count(kind)
    pile(kind).count { |s| rated?(s) }
  end

  def all_rated?
    @suggestions.all? { |s| rated?(s) }
  end

  def position_of(suggestion)
    pile(suggestion.kind).index(suggestion) + 1
  end

  # Position of the first card of this kind the user hasn't rated, or nil
  def first_unrated(kind)
    index = pile(kind).index { |s| !rated?(s) }
    index && index + 1
  end

  # Where the page opens: the first unrated restaurant, then visit; nil → recap
  def start
    Suggestion::KINDS.each do |kind|
      card = first_unrated(kind)
      return { kind: kind, card: card } if card
    end
    nil
  end

  # Where to go after rating this card: the next card of its pile; at the end of the pile,
  # the first unrated card of the other pile (or one skipped earlier); the recap once all is rated.
  def after(suggestion)
    return { card: "recap" } if all_rated?

    kind = suggestion.kind
    position = position_of(suggestion)
    return { kind: kind, card: position + 1 } if position < pile(kind).size

    other = other_kind(kind)
    card = first_unrated(other)
    card ? { kind: other, card: card } : { kind: kind, card: first_unrated(kind) }
  end

  def other_kind(kind)
    (Suggestion::KINDS - [kind]).first
  end
end
