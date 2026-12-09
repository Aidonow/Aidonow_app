module NotificationsHelper
  # [emoji, text, where a tap goes] for each step of a trip
  def notification_content(notification)
    event = notification.event
    case notification.kind
    when "everyone_ready"     then ["🙌", "Everyone has shared their profile: launch the vote", event_path(event)]
    when "vote_launched"      then ["✨", "The AI is finding places in #{event.destination}", event_path(event)]
    when "suggestions_ready"  then ["🗳️", "Suggestions are ready: vote now!", event_suggestions_path(event)]
    when "suggestions_failed" then ["⚠️", "The AI couldn't finish: try again", event_path(event)]
    when "vote_closed"        then ["🔒", "Vote closed: the AI is preparing your plan", event_path(event)]
    when "plan_ready"         then ["🎉", "Your plan is ready!", event_result_path(event)]
    end
  end
end
