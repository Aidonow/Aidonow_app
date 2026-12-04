class EventPolicy < ApplicationPolicy
  class Scope < ApplicationPolicy::Scope
    def resolve
      scope.accessible_by(user)
    end
  end

  def show?
    record.participant?(user)
  end

  def create?
    true
  end

  # The trip is locked once the vote is launched: the AI has planned around it
  def update?
    record.organizer?(user) && !record.vote_launched?
  end

  def destroy?
    record.organizer?(user)
  end

  # A member submits their votes once they have rated every suggestion
  def submit_votes?
    record.vote_open? && record.shared_preferences.exists?(user: user) &&
      !record.voted?(user) && record.rated_everything?(user)
  end

  # The organizer launches the vote once everyone has shared a profile
  def launch_vote?
    record.organizer?(user) && !record.vote_launched? && record.all_profiles_shared?
  end
end
