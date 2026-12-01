module ApplicationHelper
  AVATAR_COLORS = 7 # matches $avatar-colors in components/_avatar.scss

  # Round avatar with the user's initial, one stable colour per user
  def avatar(user, size: nil, css: nil)
    classes = ["avatar-initial", "avatar-c#{user.id % AVATAR_COLORS}", ("avatar-#{size}" if size), css]
    content_tag(:span, user.initial, class: classes.compact.join(" "), title: display_name(user))
  end

  def display_name(user, you: false)
    name = user.try(:username).presence || user.email.split("@").first.capitalize
    you && user == current_user ? "#{name} (you)" : name
  end

  # "Sat 14 Nov, 10 am → Sun 15 Nov, 6 pm"
  def trip_dates(event)
    [event.time_from, event.time_to].compact.map { |t| trip_time(t) }.join(" → ")
  end

  def trip_time(time)
    hour = time.min.zero? ? time.strftime("%-l %P") : time.strftime("%-l:%M %P")
    "#{time.strftime('%a %-d %b')}, #{hour}"
  end

  # "2 days, 1 night"
  def trip_duration(event)
    return unless event.time_from && event.time_to

    days = (event.time_to.to_date - event.time_from.to_date).to_i + 1
    [pluralize(days, "day"), (pluralize(days - 1, "night") if days > 1)].compact.join(", ")
  end
end
