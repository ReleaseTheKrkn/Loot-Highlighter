if not LootHighlighter then
    dofile(ModPath .. "lua/core.lua")
end

local LH = LootHighlighter

if not LH._hud_hook_installed then
    LH._hud_hook_installed = true

    Hooks:PostHook(HUDManager, "_setup_player_info_hud_pd2", "LootHighlighter_ResetMarkers", function()
        LH:Reset()
    end)
end
