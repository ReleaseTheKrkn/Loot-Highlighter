if not LootHighlighter then
    dofile(ModPath .. "lua/core.lua")
end

local LH = LootHighlighter

Hooks:Add("LocalizationManagerPostInit", "LootHighlighter_Localization", function(localization_manager)
    localization_manager:load_localization_file(LH.mod_path .. "loc/english.txt")
end)

Hooks:Add("MenuManagerInitialize", "LootHighlighter_Menu", function()
    local function clamp_color(item)
        return math.clamp(math.floor((tonumber(item:value()) or 0) + 0.5), 0, 255)
    end

    local function save_and_refresh()
        LH:SaveSettings()
        LH:RefreshColors()
    end

    MenuCallbackHandler.LootHighlighterSetColorMode = function(_, item)
        LH.settings.marker_color_mode = item:value() == "custom" and "custom" or "hud"
        save_and_refresh()
    end

    MenuCallbackHandler.LootHighlighterSetRed = function(_, item)
        LH.settings.marker_color_red = clamp_color(item)
        save_and_refresh()
    end

    MenuCallbackHandler.LootHighlighterSetGreen = function(_, item)
        LH.settings.marker_color_green = clamp_color(item)
        save_and_refresh()
    end

    MenuCallbackHandler.LootHighlighterSetBlue = function(_, item)
        LH.settings.marker_color_blue = clamp_color(item)
        save_and_refresh()
    end

    MenuCallbackHandler.LootHighlighterSetShowAllLoot = function(_, item)
        LH.settings.show_all_loot = item:value() == "on"
        LH:SaveSettings()
    end

    MenuCallbackHandler.LootHighlighterSetProximityDistance = function(_, item)
        LH.settings.proximity_distance = math.clamp(
            math.floor((tonumber(item:value()) or LH.defaults.proximity_distance) + 0.5),
            LH.PROXIMITY_MIN,
            LH.PROXIMITY_MAX
        )
        LH:SaveSettings()
    end

    MenuCallbackHandler.LootHighlighterResetSettings = function(_, item)
        LH:ConfirmResetSettings(item)
    end

    MenuHelper:LoadFromJsonFile(LH.mod_path .. "menu/options.json", LH, LH.settings)
end)
