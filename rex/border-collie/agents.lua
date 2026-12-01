-- Read the status that agents report in every Rex session (shared by init.lua
-- and collie.lua).
local M = {}

local TERMINAL = "com.superlogical.terminal"

-- The file that a press of Command Y touches, so collie.lua plays the pat clip.
M.PAT_FILE = (os.getenv("TMPDIR") or "/tmp/") .. "rex-border-collie-pat"

-- Return one entry for each terminal that reports a status:
-- { session_id, window_id, block_id, state, updated_at }.
function M.scan()
  local found = {}
  local list = rex.call("session.list", {})
  for _, s in ipairs(list and list.sessions or {}) do
    local b = rex.session.list_blocks{ session_id = s.session_id }
    for _, blk in ipairs(b and b.blocks or {}) do
      if blk.creator_name == TERMINAL and blk.placement == "placed" then
        local st = rex.block.call(TERMINAL, "program_status",
          { session_id = s.session_id, block_id = blk.block_id })
        for _, rec in ipairs(st and st.records or {}) do
          found[#found + 1] = {
            session_id = s.session_id, window_id = blk.window_id,
            block_id = blk.block_id, state = rec.state,
            updated_at = rec.updated_at or "",
          }
        end
      end
    end
  end
  return found
end

local urgency = { blocked = 2, done = 1 }

-- The agent that needs the person most: blocked before done, then the latest change.
function M.neediest(found)
  local best
  for _, a in ipairs(found) do
    local u = urgency[a.state]
    if u then
      local bu = best and urgency[best.state] or 0
      if not best or u > bu or (u == bu and a.updated_at > best.updated_at) then best = a end
    end
  end
  return best
end

-- Sit when an agent finished unseen, crouch while agents work, else lie down.
function M.wanted_pose(found)
  local working = false
  for _, a in ipairs(found) do
    if a.state == "done" then return "sit" end
    if a.state == "working" then working = true end
  end
  return working and "crouch" or "lie"
end

return M
