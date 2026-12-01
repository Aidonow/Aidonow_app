class SuggestionPolicy < ApplicationPolicy
  class Scope < ApplicationPolicy::Scope
    def resolve
      scope.where(event: Event.accessible_by(user))
    end
  end

  def index?
    true
  end

  def show?
    record.event.participant?(user)
  end

  # Only the organizer asks the AI: regenerating replaces everyone's votes
  def create?
    record.event.organizer?(user)
  end
end
