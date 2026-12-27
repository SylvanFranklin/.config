--[[raymarch
symbol = "waveform"
output = "silent"

[commands.toggle]
name = "Bloodrop · Toggle Visualizer"
description = "Start the music visualizer or stop it and release system audio."

[commands.panel]
name = "Bloodrop · Toggle FFT Panel"
description = "Show or hide the live spectrum dial, windowed waveform and butterfly."

[commands.position]
name = "Bloodrop · Move FFT Panel"
description = "Move clockwise to the next corner."

[commands.style]
name = "Bloodrop · Cycle Edge Style"
description = "Switch between filament, ribbon and steps."

[commands.settings]
name = "Bloodrop · Edit Settings"
symbol = "slider.horizontal.3"
description = "Open local.toml. Save to apply changes."

[commands.demo]
name = "Bloodrop · Silent Demo"
description = "Preview both surfaces with a synthetic signal. Run again to stop."

[commands.status]
name = "Bloodrop · Status"
output = "show"
]]
-- Bloodrop Raymarch registration
local root = os.getenv("HOME") .. "/bloodrop"

local function invoke(_, api)
    local result, reason = api.exec({root .. "/bloodrop", api.command})
    assert(result, "Bloodrop failed (" .. tostring(reason) .. "). Run make in " .. root)
    return result
end

return {
    toggle = invoke, panel = invoke, position = invoke, style = invoke,
    settings = invoke, demo = invoke, status = invoke,
}
