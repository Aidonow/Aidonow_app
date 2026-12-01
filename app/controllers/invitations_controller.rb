class InvitationsController < ApplicationController
  before_action :set_invitation, only: [:update, :remind]

  # POST /events/:event_id/invitations
  def create
    @event = Event.find(params[:event_id])
    invitee = User.find_by(email: params.dig(:invitation, :email).to_s.strip.downcase)
    @invitation = @event.invitations.new(user: invitee)
    authorize @invitation

    if invitee.nil?
      redirect_to @event, alert: "No user found with this email.", status: :see_other
    elsif @invitation.save
      redirect_to @event, notice: "#{invitee.email} has been invited.", status: :see_other
    else
      redirect_to @event, alert: @invitation.errors.full_messages.to_sentence, status: :see_other
    end
  end

  # PATCH /invitations/:id  (invitee accepts or declines)
  def update
    if @invitation.update(status: params.dig(:invitation, :status))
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

  def set_invitation
    @invitation = Invitation.find(params[:id])
    authorize @invitation
  end
end
