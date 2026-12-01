class VotePolicy < ApplicationPolicy
  class Scope < ApplicationPolicy::Scope
    def resolve
      scope.where(user: user)
    end
  end

  # Any participant of the event can vote, for themselves only
  def create?
    record.user == user && record.suggestion.event.participant?(user)
  end
end
