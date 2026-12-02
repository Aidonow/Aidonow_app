class PreferencePolicy < ApplicationPolicy
  class Scope < ApplicationPolicy::Scope
    def resolve
      scope.where(user: user)
    end
  end

  # A participant edits only their own preference, and can withdraw it then share again —
  # until the vote is launched: the AI has already used the profiles
  def update?
    record.user == user && record.event.participant?(user) && !record.event.vote_launched?
  end

  def destroy?
    update?
  end
end
