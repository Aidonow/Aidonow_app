class InvitationsController < ApplicationController
  before_action :set_invitation, only: [:update, :remind, :destroy]

  # POST /events/:event_id/invitations
  # Accepts a picked suggestion (user_id), an email, or a name
  def create
    @event = Event.find(params[:event_id])
    query = params.dig(:invitation, :query).to_s.strip
    invitee = find_invitee(params.dig(:invitation, :user_id), query)
    @invitation = @event.invitations.new(user: invitee)
    authorize @invitation

    if invitee.nil?
      why = query.include?("@") ? "Nobody called “#{query}” on AIdonow." : "“#{query}” isn't someone you've traveled with."
      redirect_to @event, alert: "#{why} Send them the invite link instead.", status: :see_other
    elsif @invitation.save
      redirect_to @event, notice: "#{helpers.display_name(invitee)} has been invited.", status: :see_other
    else
      redirect_to @event, alert: @invitation.errors.full_messages.to_sentence, status: :see_other
    end
  end

  # GET /events/:event_id/invitations/suggestions?q=ka  (JSON, organizer only)
  # Only suggests people you've already traveled with; others get the invite link
  def suggestions
    @event = Event.find(params[:event_id])
    authorize Invitation.new(event: @event), :create?

    taken = @event.invitations.select(:user_id)
    users = params[:q].to_s.strip.length < 1 ? User.none :
      current_user.travel_companions.name_starts_with(params[:q]).where.not(id: taken).where.not(id: @event.user_id).order(:email).limit(6)

    render json: users.map { |u|
      { id: u.id, name: helpers.display_name(u), initial: u.initial,
        color: "avatar-c#{u.id % ApplicationHelper::AVATAR_COLORS}" }
    }
  end

  # DELETE /invitations/:id  (organizer removes someone)
  def destroy
    name = helpers.display_name(@invitation.user)
    @invitation.destroy
    redirect_to @invitation.event, notice: "#{name} was removed from the trip.", status: :see_other
  end

  # GET /join/:token  (shareable link; Devise brings you back here after login)
  def join
    @event = Event.find_by!(invitation_link: params[:token])
    @invitation = @event.invitations.find_or_initialize_by(user: current_user)
    authorize @invitation, :join?
    return redirect_to @event if @event.vote_launched? # already on the trip, profiles are locked

    @invitation.update!(status: "pending") if @invitation.new_record? || @invitation.declined?
    redirect_to edit_event_preference_path(@event)
  rescue Pundit::NotAuthorizedError
    if @event.organizer?(current_user)
      redirect_to @event # the organizer opened their own link
    else
      redirect_to root_path, alert: "The vote has already started for this trip: it no longer accepts new members."
    end
  end

  # PATCH /invitations/:id  (invitee accepts or declines)
  def update
    if @invitation.update(status: params.dig(:invitation, :status))
      # Declining takes you off the trip: back home, the trip is no longer yours to see
      return redirect_to root_path, notice: "Invitation declined.", status: :see_other if @invitation.declined?

      redirect_to @invitation.event, notice: "Invitation #{@invitation.status}.", status: :see_other
    else
      redirect_to @invitation.event, alert: "Invalid answer.", status: :see_other
    end
  end

  # PATCH /invitations/:id/remind  (organizer)
  def remind
    # TODO: send the reminder email once a mailer exists
    redirect_to @invitation.event, notice: "Reminder sent to #{@invitation.user.email}.", status: :see_other
  end

  private

  # A full email reaches anyone; a name or a picked suggestion only your travel companions
  def find_invitee(user_id, query)
    return User.find_by(email: query.downcase) if user_id.blank? && query.include?("@")

    companions = current_user.travel_companions
    user_id.present? ? companions.find_by(id: user_id) : companions.find_by_name(query)
  end

  def set_invitation
    @invitation = Invitation.find(params[:id])
    authorize @invitation
  end
end
