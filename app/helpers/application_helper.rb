module ApplicationHelper
  AVATAR_COLORS = 7 # matches $avatar-colors in components/_avatar.scss

  # Round avatar: the picture chosen in the profile, otherwise the user's
  # initial on one stable colour per user
  def avatar(user, size: nil, css: nil)
    classes = ["avatar-initial", "avatar-c#{user.id % AVATAR_COLORS}", ("avatar-#{size}" if size), css]
    if user.avatar_path
      image_tag(user.avatar_path, class: (classes << "avatar-img").compact.join(" "),
                                  alt: display_name(user), title: display_name(user))
    else
      content_tag(:span, user.initial, class: classes.compact.join(" "), title: display_name(user))
    end
  end

  def display_name(user, you: false)
    name = user.try(:username).presence || user.email.split("@").first.capitalize
    you && user == current_user ? "#{name} (you)" : name
  end

  # "Sat 14 Nov, 10 am → Sun 15 Nov, 6 pm"
  def trip_dates(event)
    [event.time_from, event.time_to].compact.map { |t| trip_time(t) }.join(" → ")
  end

  # "Sat 14 Nov → Sun 15 Nov", without the hours (event cards). An end in the night: the day before
  def trip_days(event)
    [event.time_from&.to_date, (event.last_day if event.time_to)].compact.map { |d| d.strftime("%a %-d %b") }.uniq.join(" → ")
  end

  def trip_time(time)
    hour = time.min.zero? ? time.strftime("%-l %P") : time.strftime("%-l:%M %P")
    "#{time.strftime('%a %-d %b')}, #{hour}"
  end

  # "2 days, 1 night"
  def trip_duration(event)
    return unless event.time_from && event.time_to

    days = (event.last_day - event.time_from.to_date).to_i + 1
    [pluralize(days, "day"), (pluralize(days - 1, "night") if days > 1)].compact.join(", ")
  end
end
