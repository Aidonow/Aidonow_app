class VotePolicy < ApplicationPolicy
  class Scope < ApplicationPolicy::Scope
    def resolve
      scope.where(user: user)
    end
  end

  # Any participant of the event can vote, for themselves only,
  # until the deadline or until they have submitted their votes
  def create?
    event = record.suggestion.event
    record.user == user && event.participant?(user) && !event.vote_closed? && !event.voted?(user)
  end
end
