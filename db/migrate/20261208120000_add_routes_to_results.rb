# The real way between the places of the plan (RouteFinder), computed once when the plan is decided:
# { "<from suggestion id>-<to suggestion id>" => { "mode", "seconds", "meters", "polyline", "lines" } }
class AddRoutesToResults < ActiveRecord::Migration[8.1]
  def change
    add_column :results, :routes, :jsonb
  end
end
