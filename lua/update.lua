if not LootHighlighter then
    dofile(ModPath .. "lua/core.lua")
end

local LH = LootHighlighter

if not LH._update_hooks_installed then
    LH._update_hooks_installed = true

    Hooks:PreHook(GameSetup, "init_game", "LootHighlighter_ResetForGame", function()
        LH:Reset()
    end)

    Hooks:PreHook(GameSetup, "update", "LootHighlighter_UpdateMarkers", function(self, t)
        LH:Update(t)
    end)

    Hooks:PreHook(GameSetup, "destroy", "LootHighlighter_RemoveMarkersOnExit", function()
        LH:Reset()
    end)
end
