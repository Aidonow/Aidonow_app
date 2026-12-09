// Where the group is in a day of the plan, from the phone's clock.
// Shared by the route view (plan_progress_controller) and the map view (plan_map_controller),
// so both always agree.
//
// stops: [{ start: "2026-12-12T10:00", end: "2026-12-12T11:30" | "" }, ...] in the order of the day.
// Times are local wall times: once there, the phone is on the destination's time.
//   stopStates(stops, now) → { reached: 1, states: ["done", "current", "upcoming"] }
// reached: the last stop the group got to (-1 before the first one).

export function stopStates(stops, now) {
  const times = stops.map((stop, i) => {
    const start = parseWall(stop.start)
    const next = stops[i + 1] && parseWall(stops[i + 1].start)
    // No end time: the place lasts until the next one starts, or the end of the day
    const end = stop.end ? parseWall(stop.end) : (next || endOfDay(start))
    return { start, end }
  })

  const reached = times.findLastIndex(({ start }) => now >= start)
  const states = times.map(({ start, end }, i) => {
    if (start <= now && now < end) return "current"
    return i <= reached ? "done" : "upcoming"
  })
  return { reached, states }
}

// The time to use: the simulated one (?now=, development only) or the phone's
export function nowFrom(simulated) {
  return simulated ? parseWall(simulated) : new Date()
}

// "2026-12-12T09:00" → that wall time on the phone's clock
export function parseWall(text) {
  const [date, time = "00:00"] = text.split("T")
  const [y, m, d] = date.split("-").map(Number)
  const [h, min] = time.split(":").map(Number)
  return new Date(y, m - 1, d, h, min)
}

function endOfDay(date) {
  return new Date(date.getFullYear(), date.getMonth(), date.getDate(), 23, 59, 59)
}
