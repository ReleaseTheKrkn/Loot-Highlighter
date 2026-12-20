local LOG_FILE_NAME = "crash_log.txt"
local MAX_REPORTS_PER_SESSION = 5
local MAX_LOG_BYTES = 256 * 1024

local function try(fn, ...)
    local success, value = pcall(fn, ...)

    if success then
        return value
    end
end

-- The game has no xpcall; pcall is used instead.
local xpcall_function = rawget(_G, "xpcall")
local debug_library = rawget(_G, "debug")
local traceback_function = type(debug_library) == "table" and debug_library.traceback

local function error_handler(err)
    local message = tostring(err)
    local trace = traceback_function and traceback_function("", 2):gsub("^\n", "") or nil

    return {
        message = message,
        trace = trace
    }
end

local function game_version()
    return Application:version()
end

local function heist_id()
    return managers.job and managers.job:current_level_id()
end

local function session_role()
    if Global.game_settings and Global.game_settings.single_player then
        return "solo (offline)"
    elseif Network:is_client() then
        return "client"
    elseif managers.network and managers.network:session() then
        return "host"
    end

    return "menu"
end

local function mod_version(name)
    local blt_mod = BLT and BLT.Mods and BLT.Mods:GetModByName(name)

    return blt_mod and blt_mod:GetVersion()
end

local function enabled_mods()
    local names = {}

    for _, blt_mod in ipairs(BLT.Mods:Mods()) do
        if blt_mod:IsEnabled() then
            table.insert(names, tostring(blt_mod:GetName()) .. " " .. tostring(blt_mod:GetVersion() or ""))
        end
    end

    return table.concat(names, ", ")
end

-- Shared by these mods: crash protection, crash_log.txt and Reset to Defaults.
-- The game's dofile returns nothing, so this is a global.
if ModCrashHandler_v1 then
    return
end

function ModCrashHandler_v1(mod, info)
    if mod._support_installed then
        return
    end

    mod._support_installed = true
    mod.mod_path = mod.mod_path or ModPath
    mod._disabled_features = mod._disabled_features or {}
    mod._reported_problems = {}
    mod._report_count = 0

    local crash_log_path = mod.mod_path .. LOG_FILE_NAME

    local function write_report(feature, message, trace)
        local lines = {
            string.format(
                "==== %s | %s %s ====",
                os.date("%Y-%m-%d %H:%M:%S"),
                info.name,
                tostring(try(mod_version, info.name) or "")
            ),
            "Feature: " .. feature .. " (switched off until the game restarts)",
            string.format(
                "Game: %s | Heist: %s | Playing as: %s",
                tostring(try(game_version) or "unknown"),
                tostring(try(heist_id) or "none"),
                tostring(try(session_role) or "unknown")
            ),
            "Problem: " .. tostring(message)
        }

        if trace then
            table.insert(lines, trace)
        end

        if mod._report_count == 1 then
            table.insert(lines, "Enabled mods: " .. tostring(try(enabled_mods) or "unknown"))
        end

        local mode = "a"
        local existing = io.open(crash_log_path, "r")

        if existing then
            local size = existing:seek("end")

            existing:close()

            if size and size > MAX_LOG_BYTES then
                mode = "w"
            end
        end

        local file = io.open(crash_log_path, mode)

        if file then
            file:write(table.concat(lines, "\n"), "\n\n")
            file:close()
        end
    end

    local function notify_player()
        if mod._player_notified or not managers.chat or not ChatManager then
            return
        end

        managers.chat:feed_system_message(ChatManager.GAME, string.format(
            "%s ran into a problem and switched part of itself off. Details: %s",
            info.name,
            crash_log_path
        ))
        mod._player_notified = true
    end

    function mod:ReportProblem(feature, message, trace)
        local key = feature .. "\n" .. tostring(message)

        if self._reported_problems[key] or self._report_count >= MAX_REPORTS_PER_SESSION then
            return
        end

        self._reported_problems[key] = true
        self._report_count = self._report_count + 1

        if log then
            log(string.format("[%s] %s: %s (see %s)", info.name, feature, tostring(message), crash_log_path))
        end

        pcall(write_report, feature, message, trace)
        pcall(notify_player)
    end

    function mod:IsFeatureEnabled(feature)
        return not self._disabled_features[feature]
    end

    local function finish(feature, success, ...)
        if success then
            return true, ...
        end

        local problem = ...

        if type(problem) ~= "table" then
            problem = {
                message = tostring(problem)
            }
        end

        mod._disabled_features[feature] = true
        mod:ReportProblem(feature, problem.message, problem.trace)

        return false
    end

    function mod:Protect(feature, fn, ...)
        if self._disabled_features[feature] then
            return false
        end

        if xpcall_function then
            return finish(feature, xpcall_function(fn, error_handler, ...))
        end

        return finish(feature, pcall(fn, ...))
    end

    function mod:Wrap(feature, fn)
        return function(...)
            return select(2, mod:Protect(feature, fn, ...))
        end
    end

    function mod:HasMethods(target, target_name, methods, feature)
        local missing = {}

        for _, method in ipairs(methods) do
            if type(target) ~= "table" or type(target[method]) ~= "function" then
                table.insert(missing, target_name .. "." .. method)
            end
        end

        if #missing == 0 then
            return true
        end

        self._disabled_features[feature] = true
        self:ReportProblem(
            feature,
            "Game function not found: " .. table.concat(missing, ", ")
                .. ". A game update or another mod may have changed it."
        )

        return false
    end

    if not info.loc_prefix then
        return
    end

    function mod:ResetSettings(menu_item)
        for key, value in pairs(self.defaults) do
            self.settings[key] = value
        end

        self:SaveSettings()

        if not menu_item or not info.menu_file or not MenuHelper.ResetItemsToDefaultValue then
            return
        end

        local file = io.open(self.mod_path .. info.menu_file, "r")

        if not file then
            return
        end

        local contents = file:read("*all")

        file:close()

        local success, menu = pcall(json.decode, contents)
        local items = success and type(menu) == "table" and menu.items or {}

        for _, entry in ipairs(items) do
            local default_value = entry.id and entry.value and self.defaults[entry.value]

            if default_value ~= nil then
                MenuHelper:ResetItemsToDefaultValue(menu_item, {
                    [entry.id] = true
                }, default_value)
            end
        end
    end

    function mod:ConfirmResetSettings(menu_item)
        local function text(suffix)
            return managers.localization:text(info.loc_prefix .. suffix)
        end

        QuickMenu:new(text("_reset_confirm_title"), text("_reset_confirm_text"), {
            {
                text = text("_reset_confirm_yes"),
                callback = function()
                    mod:Protect("settings reset", mod.ResetSettings, mod, menu_item)
                end
            },
            {
                text = text("_reset_confirm_no"),
                is_cancel_button = true,
                is_focused_button = true
            }
        }, true)
    end
end
