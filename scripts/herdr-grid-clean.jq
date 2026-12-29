# Git clean filter: keep the open agent grid (mods/agent-grid) out of commits.
(.children[] | select(.id == "work") | .children) |= map(
  select(.id == "agent-grid-commands" or (.id | startswith("agent-grid") | not))
  | if .id == "tabs" or .id == "work-body" then del(.hidden) else . end)
