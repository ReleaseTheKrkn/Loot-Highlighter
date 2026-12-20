LootHighlighter = LootHighlighter or {}

local LH = LootHighlighter

LH.MARKER_ICON = "wp_bag"
LH.SCAN_INTERVAL = 0.25
LH.PROXIMITY_MIN = 2
LH.PROXIMITY_MAX = 50
LH.mod_path = LH.mod_path or ModPath
LH.save_path = LH.save_path or (SavePath .. "loot_highlighter.json")
LH.defaults = LH.defaults or {
    marker_color_mode = "hud",
    marker_color_red = 255,
    marker_color_green = 128,
    marker_color_blue = 0,
    show_all_loot = false,
    proximity_distance = 10
}

dofile(LH.mod_path .. "lua/crash_handler.lua")
ModCrashHandler_v1(LH, {
    name = "Loot Highlighter",
    loc_prefix = "loot_highlighter",
    menu_file = "menu/options.json"
})

LH.NON_LOOT_CARRY_IDS = LH.NON_LOOT_CARRY_IDS or {
    hydraulic_opener = true,
    unknown = true
}

LH.NON_LOOT_INTERACTIONS = LH.NON_LOOT_INTERACTIONS or {
    auc_get_rfid = true,
    cas_take_fireworks_bag = true,
    gen_pku_body = true,
    gen_pku_fusion_reactor = true,
    hold_take_paper_roll = true,
    hold_take_parachute = true,
    parachute_carry_drop = true,
    pex_door_hydraulic_opener = true,
    pickup_oilsample = true,
    pku_scubagear_tank = true,
    pku_scubagear_vest = true,
    ranc_turret_part_carry = true
}

function LH:LoadSettings()
    local loaded
    local settings_file = io.open(self.save_path, "r")

    if settings_file then
        local contents = settings_file:read("*all")
        settings_file:close()

        local success, decoded = pcall(json.decode, contents)

        if success and type(decoded) == "table" then
            loaded = decoded
        end
    end

    self.settings = self.settings or {}

    for key, default_value in pairs(self.defaults) do
        local loaded_value = loaded and loaded[key]

        if type(loaded_value) == type(default_value) then
            self.settings[key] = loaded_value
        else
            self.settings[key] = default_value
        end
    end

    if self.settings.marker_color_mode ~= "hud" and self.settings.marker_color_mode ~= "custom" then
        self.settings.marker_color_mode = self.defaults.marker_color_mode
    end

    for _, key in ipairs({
        "marker_color_red",
        "marker_color_green",
        "marker_color_blue"
    }) do
        self.settings[key] = math.clamp(math.floor(self.settings[key] + 0.5), 0, 255)
    end

    self.settings.proximity_distance = math.clamp(
        math.floor(self.settings.proximity_distance + 0.5),
        self.PROXIMITY_MIN,
        self.PROXIMITY_MAX
    )
end

function LH:SaveSettings()
    io.save_as_json(self.settings, self.save_path)
end

if not LH.settings then
    LH:LoadSettings()
end

function LH:IsLoot(unit)
    if not alive(unit) then
        return false
    end

    local carry_data = unit.carry_data and unit:carry_data()

    if carry_data then
        -- Thrown bags get their carry id late, so read it on every scan.
        local carry_id = carry_data:carry_id()

        if type(carry_id) ~= "string" or self.NON_LOOT_CARRY_IDS[carry_id] then
            return false
        end

        local carry_tweak = tweak_data.carry and tweak_data.carry[carry_id]

        return type(carry_tweak) == "table"
            and not carry_tweak.skip_exit_secure
            and not carry_tweak.is_unique_loot
            and not carry_tweak.is_vehicle
    end

    local interaction = unit.interaction and unit:interaction()
    local interaction_id = interaction and interaction.tweak_data
    local interaction_tweak = type(interaction_id) == "string" and tweak_data.interaction[interaction_id]

    return type(interaction_tweak) == "table"
        and interaction_tweak.blocked_hint == "carry_block"
        and not self.NON_LOOT_INTERACTIONS[interaction_id]
end

function LH:GetCustomColor()
    return Color(
        1,
        self.settings.marker_color_red / 255,
        self.settings.marker_color_green / 255,
        self.settings.marker_color_blue / 255
    )
end

local function set_rgb_keep_alpha(object, color)
    if object and object.set_color then
        local current = object:color()

        object:set_color(color:with_alpha(current and current.a or 1))
    end
end

function LH:WaypointId(key)
    return "loot_highlighter_" .. tostring(key)
end

local function copy_color(color)
    return color and Color(color.a, color.r, color.g, color.b) or nil
end

local function capture_hud_colors(data)
    return {
        bitmap = data.bitmap and copy_color(data.bitmap:color()),
        arrow = data.arrow and copy_color(data.arrow:color()),
        distance = data.distance and copy_color(data.distance:color())
    }
end

function LH:ApplyWaypointColor(marker)
    local data = managers.hud and managers.hud.get_waypoint_data and managers.hud:get_waypoint_data(marker.id)

    if not data then
        return false
    end

    local mode = self.settings.marker_color_mode

    if mode == "custom" then
        if marker.color_mode ~= "custom" then
            marker.hud_colors = capture_hud_colors(data)
        end

        local color = self:GetCustomColor()

        set_rgb_keep_alpha(data.bitmap, color)
        set_rgb_keep_alpha(data.arrow, color)
        set_rgb_keep_alpha(data.distance, color)
    elseif marker.color_mode == "custom" then
        local colors = marker.hud_colors or {}

        if colors.bitmap then
            set_rgb_keep_alpha(data.bitmap, colors.bitmap)
        end

        if colors.arrow then
            set_rgb_keep_alpha(data.arrow, colors.arrow)
        end

        if colors.distance then
            set_rgb_keep_alpha(data.distance, colors.distance)
        end
    else
        marker.hud_colors = capture_hud_colors(data)
    end

    marker.color_mode = mode

    return true
end

function LH:ShowWaypoint(marker)
    managers.hud:add_waypoint(marker.id, {
        icon = self.MARKER_ICON,
        position = marker.position,
        distance = true,
        no_sync = true,
        present_timer = 0
    })

    marker.shown = true
    marker.color_mode = nil
    marker.hud_colors = nil
    marker.colored = self:ApplyWaypointColor(marker)
end

function LH:HideWaypoint(marker)
    if marker.shown and managers.hud then
        managers.hud:remove_waypoint(marker.id)
    end

    marker.shown = false
    marker.colored = false
    marker.color_mode = nil
    marker.hud_colors = nil
end

function LH:CreateMarker(unit)
    local key = unit:key()

    self._markers[key] = {
        unit = unit,
        id = self:WaypointId(key),
        position = Vector3(),
        shown = false
    }
end

function LH:RemoveMarker(key)
    local marker = self._markers and self._markers[key]

    if not marker then
        return
    end

    self:HideWaypoint(marker)
    self._markers[key] = nil
end

local function refresh_colors(self)
    for _, marker in pairs(self._markers or {}) do
        if marker.shown then
            marker.colored = self:ApplyWaypointColor(marker)
        end
    end
end

function LH:RefreshColors()
    self:Protect("marker colors", refresh_colors, self)
end

function LH:Scan()
    local interactive_units = managers.interaction and managers.interaction._interactive_units

    if type(interactive_units) ~= "table" then
        return
    end

    local seen = {}

    for _, unit in ipairs(interactive_units) do
        if self:IsLoot(unit) then
            local key = unit:key()

            seen[key] = true

            if not self._markers[key] then
                self:CreateMarker(unit)
            end
        end
    end

    for key in pairs(self._markers) do
        if not seen[key] then
            self:RemoveMarker(key)
        end
    end
end

local camera_forward = Vector3()
local target_direction = Vector3()

function LH:UpdateMarkers()
    local viewport = managers.viewport
    local camera = viewport and viewport:get_current_camera()
    local hud = managers.hud
    local workspace = hud and hud._saferect
    local hud_script = hud and PlayerBase and hud:script(PlayerBase.PLAYER_INFO_HUD_PD2)
    local hud_panel = hud_script and hud_script.panel

    if not camera or not workspace or not hud_panel then
        return
    end

    local camera_position = viewport:get_current_camera_position()

    mrotation.y(viewport:get_current_camera_rotation(), camera_forward)

    local max_distance = not self.settings.show_all_loot and self.settings.proximity_distance * 100 or nil

    for key, marker in pairs(self._markers) do
        local unit = marker.unit

        if not alive(unit) then
            self:RemoveMarker(key)
        else
            local oobb = unit:oobb()

            mvector3.set(marker.position, oobb and oobb:center() or unit:position())
            mvector3.set(target_direction, marker.position)
            mvector3.subtract(target_direction, camera_position)

            local distance = mvector3.normalize(target_direction)
            local show = mvector3.dot(camera_forward, target_direction) > 0
                and (not max_distance or distance <= max_distance)

            if show then
                local screen_position = workspace:world_to_screen(camera, marker.position)

                show = not hud_panel:outside(screen_position.x, screen_position.y)
            end

            if show and not marker.shown then
                self:ShowWaypoint(marker)
            elseif not show and marker.shown then
                self:HideWaypoint(marker)
            elseif show and not marker.colored then
                marker.colored = self:ApplyWaypointColor(marker)
            end
        end
    end
end

local function update_markers(self, t)
    if not managers.hud then
        return
    end

    self._markers = self._markers or {}

    if not self._next_scan_t or t >= self._next_scan_t then
        self._next_scan_t = t + self.SCAN_INTERVAL
        self:Scan()
    end

    self:UpdateMarkers()
end

function LH:Update(t)
    self:Protect("loot markers", update_markers, self, t)
end

local function remove_all_markers(self)
    if self._markers and managers.hud and managers.hud._hud then
        for key in pairs(self._markers) do
            self:RemoveMarker(key)
        end
    end
end

function LH:Reset()
    self:Protect("marker cleanup", remove_all_markers, self)
    self._markers = nil
    self._next_scan_t = nil
end
