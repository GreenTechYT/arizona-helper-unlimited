-- LIB_VERSION: 1.0
local M = {}

function M.init(ctx)
    ctx = ctx or {}
    local MODULE = ctx.MODULE
    local settings = ctx.settings
    local modules = ctx.modules
    local save_settings = ctx.save_settings
    local save_module = ctx.save_module
    local hotkey = ctx.hotkey
    local hotkey_ok = ctx.hotkey_ok
    local IS_MOBILE = ctx.IS_MOBILE == true
    local CHAT_PREFIX = ctx.CHAT_PREFIX or 'Arizona Helper'
    local message_color = ctx.message_color
    local decodeJson = ctx.decodeJson
    if type(decodeJson) ~= 'function' then
        local dk_ok, dk = pcall(require, 'dkjson')
        if dk_ok and type(dk) == 'table' and type(dk.decode) == 'function' then
            decodeJson = function(v) local ok, d = pcall(dk.decode, v) if ok then return d end return nil end
        end
    end
    if type(MODULE) ~= "table" or type(settings) ~= "table" or type(modules) ~= "table" then return false end
    MODULE.CamHack = MODULE.CamHack or {}
    local state = MODULE.CamHack
    state.hotkeys = state.hotkeys or {}
    state.keys = state.keys or {}
    state.bind_specs = state.bind_specs or {}
    state.speed = tonumber(state.speed) or 0.5
    state.active = state.active == true
    local function set_control_window(v)
        local w = state.ControlWindow
        if w then w[0] = v end
    end
    modules.camhack = modules.camhack or { data = { general = { hud = true, chat_bubble = false }, binds = {} } }
    modules.camhack.data.general = modules.camhack.data.general or { hud = true, chat_bubble = false }
    modules.camhack.data.binds = modules.camhack.data.binds or {}
    MODULE.FOV = MODULE.FOV or { enabled = false, active = false }
    local saved_fov = tonumber(settings.general.fov)
    if saved_fov and saved_fov >= 20 and saved_fov <= 135 then
        MODULE.FOV.enabled = true
    end

    M.command_cam = function()
        if not settings.general.camhack then return false, "camhack_off" end
        if MODULE.CamHack.active then camhack_off() else camhack_activate() end
        return true
    end

    M.command_fov = function(arg)
        if not settings.general.camhack then return false, "camhack_off" end
        local fov = tonumber(tostring(arg or ''):match('^(%d+)$'))
        if not fov or (fov ~= 0 and (fov < 20 or fov > 135)) then return false, "invalid" end
        settings.general.fov = fov
        MODULE.FOV = MODULE.FOV or { enabled = false, active = false }
        MODULE.FOV.enabled = fov ~= 0
        if save_settings then pcall(save_settings) end
        return true, fov
    end

    M.fov_tick = function()
        local fs = MODULE.FOV
        if not fs then return end
        if not settings.general.camhack then
            if fs.active then
                pcall(cameraSetLerpFov, 101.0, 101.0, 1000, IS_MOBILE and true or 1)
                fs.active = false
            end
            return
        end
        if fs.enabled then
            local target = tonumber(settings.general.fov) or 101
            if target < 20 or target > 135 then target = 101 end
            pcall(cameraSetLerpFov, target, target, 1000, IS_MOBILE and true or 1)
            fs.active = true
        elseif fs.active then
            pcall(cameraSetLerpFov, 101.0, 101.0, 1000, IS_MOBILE and true or 1)
            fs.active = false
        end
    end

function camhack_on()
	MODULE.CamHack.posX, MODULE.CamHack.posY, MODULE.CamHack.posZ = getCharCoordinates(PLAYER_PED)
	setFixedCameraPosition(MODULE.CamHack.posX, MODULE.CamHack.posY, MODULE.CamHack.posZ, 0.0, 0.0, 0.0)
	MODULE.CamHack.angZ = getCharHeading(PLAYER_PED)
	MODULE.CamHack.angZ = MODULE.CamHack.angZ * -1.0
	MODULE.CamHack.angY = 0.0
	if camhack_control_type() == 0 then set_control_window(true) end
	if camhack_control_type() == 0 or camhack_control_type() == 1 then lockPlayerControl(true) end
	MODULE.CamHack.active = true

end
function camhack_off()
	MODULE.CamHack.active = false
	MODULE.CamHack.angPlZ = MODULE.CamHack.angZ * -1.0
	restoreCameraJumpcut()
	setCameraBehindPlayer()
	if camhack_control_type() == 0 then set_control_window(false) end
	if camhack_control_type() == 0 or camhack_control_type() == 1 then lockPlayerControl(false) end
	camhack_enable_hud()
end
function camhack_update()
	MODULE.CamHack.radZ, MODULE.CamHack.radY = math.rad(MODULE.CamHack.angZ), math.rad(MODULE.CamHack.angY)
	MODULE.CamHack.sinZ, MODULE.CamHack.cosZ = math.sin(MODULE.CamHack.radZ), math.cos(MODULE.CamHack.radZ)
	MODULE.CamHack.sinY, MODULE.CamHack.cosY = math.sin(MODULE.CamHack.radY), math.cos(MODULE.CamHack.radY)
	MODULE.CamHack.sinZ, MODULE.CamHack.cosZ, MODULE.CamHack.sinY = MODULE.CamHack.sinZ * MODULE.CamHack.cosY, MODULE.CamHack.cosZ * MODULE.CamHack.cosY, MODULE.CamHack.sinY * 1.0
	MODULE.CamHack.poiX, MODULE.CamHack.poiY, MODULE.CamHack.poiZ = MODULE.CamHack.posX + MODULE.CamHack.sinZ, MODULE.CamHack.posY + MODULE.CamHack.cosZ, MODULE.CamHack.posZ + MODULE.CamHack.sinY
	pointCameraAtPoint(MODULE.CamHack.poiX, MODULE.CamHack.poiY, MODULE.CamHack.poiZ, 2)
end
function camhack_foward()
	MODULE.CamHack.radZ = math.rad(MODULE.CamHack.angZ)
	MODULE.CamHack.radY = math.rad(MODULE.CamHack.angY)
	MODULE.CamHack.sinZ = math.sin(MODULE.CamHack.radZ)
	MODULE.CamHack.cosZ = math.cos(MODULE.CamHack.radZ)
	MODULE.CamHack.sinY = math.sin(MODULE.CamHack.radY)
	MODULE.CamHack.cosY = math.cos(MODULE.CamHack.radY)
	MODULE.CamHack.sinZ = MODULE.CamHack.sinZ * MODULE.CamHack.cosY
	MODULE.CamHack.cosZ = MODULE.CamHack.cosZ * MODULE.CamHack.cosY
	MODULE.CamHack.sinZ = MODULE.CamHack.sinZ * MODULE.CamHack.speed
	MODULE.CamHack.cosZ = MODULE.CamHack.cosZ * MODULE.CamHack.speed
	MODULE.CamHack.sinY = MODULE.CamHack.sinY * MODULE.CamHack.speed
	MODULE.CamHack.posX = MODULE.CamHack.posX + MODULE.CamHack.sinZ
	MODULE.CamHack.posY = MODULE.CamHack.posY + MODULE.CamHack.cosZ
	MODULE.CamHack.posZ = MODULE.CamHack.posZ + MODULE.CamHack.sinY
	setFixedCameraPosition(MODULE.CamHack.posX, MODULE.CamHack.posY, MODULE.CamHack.posZ, 0.0, 0.0, 0.0)
end
function camhack_back()
	MODULE.CamHack.curZ = MODULE.CamHack.angZ + 180.0
	MODULE.CamHack.curY = MODULE.CamHack.angY * -1.0
	MODULE.CamHack.radZ = math.rad(MODULE.CamHack.curZ)
	MODULE.CamHack.radY = math.rad(MODULE.CamHack.curY)
	MODULE.CamHack.sinZ = math.sin(MODULE.CamHack.radZ)
	MODULE.CamHack.cosZ = math.cos(MODULE.CamHack.radZ)
	MODULE.CamHack.sinY = math.sin(MODULE.CamHack.radY)
	MODULE.CamHack.cosY = math.cos(MODULE.CamHack.radY)
	MODULE.CamHack.sinZ = MODULE.CamHack.sinZ * MODULE.CamHack.cosY
	MODULE.CamHack.cosZ = MODULE.CamHack.cosZ * MODULE.CamHack.cosY
	MODULE.CamHack.sinZ = MODULE.CamHack.sinZ * MODULE.CamHack.speed
	MODULE.CamHack.cosZ = MODULE.CamHack.cosZ * MODULE.CamHack.speed
	MODULE.CamHack.sinY = MODULE.CamHack.sinY * MODULE.CamHack.speed
	MODULE.CamHack.posX = MODULE.CamHack.posX + MODULE.CamHack.sinZ
	MODULE.CamHack.posY = MODULE.CamHack.posY + MODULE.CamHack.cosZ
	MODULE.CamHack.posZ = MODULE.CamHack.posZ + MODULE.CamHack.sinY
	setFixedCameraPosition(MODULE.CamHack.posX, MODULE.CamHack.posY, MODULE.CamHack.posZ, 0.0, 0.0, 0.0)
end
function camhack_left()
	MODULE.CamHack.curZ = MODULE.CamHack.angZ - 90.0
	MODULE.CamHack.radZ = math.rad(MODULE.CamHack.curZ)
	MODULE.CamHack.radY = math.rad(MODULE.CamHack.angY)
	MODULE.CamHack.sinZ = math.sin(MODULE.CamHack.radZ)
	MODULE.CamHack.cosZ = math.cos(MODULE.CamHack.radZ)
	MODULE.CamHack.sinZ = MODULE.CamHack.sinZ * MODULE.CamHack.speed
	MODULE.CamHack.cosZ = MODULE.CamHack.cosZ * MODULE.CamHack.speed
	MODULE.CamHack.posX = MODULE.CamHack.posX + MODULE.CamHack.sinZ
	MODULE.CamHack.posY = MODULE.CamHack.posY + MODULE.CamHack.cosZ
	setFixedCameraPosition(MODULE.CamHack.posX, MODULE.CamHack.posY, MODULE.CamHack.posZ, 0.0, 0.0, 0.0)
end
function camhack_right()
	MODULE.CamHack.curZ = MODULE.CamHack.angZ + 90.0
	MODULE.CamHack.radZ = math.rad(MODULE.CamHack.curZ)
	MODULE.CamHack.radY = math.rad(MODULE.CamHack.angY)
	MODULE.CamHack.sinZ = math.sin(MODULE.CamHack.radZ)
	MODULE.CamHack.cosZ = math.cos(MODULE.CamHack.radZ)
	MODULE.CamHack.sinZ = MODULE.CamHack.sinZ * MODULE.CamHack.speed
	MODULE.CamHack.cosZ = MODULE.CamHack.cosZ * MODULE.CamHack.speed
	MODULE.CamHack.posX = MODULE.CamHack.posX + MODULE.CamHack.sinZ
	MODULE.CamHack.posY = MODULE.CamHack.posY + MODULE.CamHack.cosZ
	setFixedCameraPosition(MODULE.CamHack.posX, MODULE.CamHack.posY, MODULE.CamHack.posZ, 0.0, 0.0, 0.0)
end
function camhack_up()
	MODULE.CamHack.posZ = MODULE.CamHack.posZ + MODULE.CamHack.speed
	setFixedCameraPosition(MODULE.CamHack.posX, MODULE.CamHack.posY, MODULE.CamHack.posZ, 0.0, 0.0, 0.0)
end
function camhack_down()
	MODULE.CamHack.posZ = MODULE.CamHack.posZ - MODULE.CamHack.speed
	setFixedCameraPosition(MODULE.CamHack.posX, MODULE.CamHack.posY, MODULE.CamHack.posZ, 0.0, 0.0, 0.0)
end
function camhack_left_foward()
    MODULE.CamHack.curZ = MODULE.CamHack.angZ - 45.0
    MODULE.CamHack.radZ = math.rad(MODULE.CamHack.curZ)
    MODULE.CamHack.radY = math.rad(MODULE.CamHack.angY)
    MODULE.CamHack.sinZ = math.sin(MODULE.CamHack.radZ)
    MODULE.CamHack.cosZ = math.cos(MODULE.CamHack.radZ)
    MODULE.CamHack.sinY = math.sin(MODULE.CamHack.radY)
    MODULE.CamHack.cosY = math.cos(MODULE.CamHack.radY)
    MODULE.CamHack.sinZ = MODULE.CamHack.sinZ * MODULE.CamHack.speed
    MODULE.CamHack.cosZ = MODULE.CamHack.cosZ * MODULE.CamHack.speed
    MODULE.CamHack.sinY = MODULE.CamHack.sinY * MODULE.CamHack.speed
    MODULE.CamHack.posX = MODULE.CamHack.posX + MODULE.CamHack.sinZ
    MODULE.CamHack.posY = MODULE.CamHack.posY + MODULE.CamHack.cosZ
    MODULE.CamHack.posZ = MODULE.CamHack.posZ + MODULE.CamHack.sinY
    setFixedCameraPosition(MODULE.CamHack.posX, MODULE.CamHack.posY, MODULE.CamHack.posZ, 0.0, 0.0, 0.0)
end
function camhack_left_back()
    MODULE.CamHack.curZ = MODULE.CamHack.angZ - 135.0
    MODULE.CamHack.radZ = math.rad(MODULE.CamHack.curZ)
    MODULE.CamHack.radY = math.rad(MODULE.CamHack.angY)
    MODULE.CamHack.sinZ = math.sin(MODULE.CamHack.radZ)
    MODULE.CamHack.cosZ = math.cos(MODULE.CamHack.radZ)
    MODULE.CamHack.sinY = math.sin(MODULE.CamHack.radY)
    MODULE.CamHack.cosY = math.cos(MODULE.CamHack.radY)
    MODULE.CamHack.sinZ = MODULE.CamHack.sinZ * MODULE.CamHack.speed
    MODULE.CamHack.cosZ = MODULE.CamHack.cosZ * MODULE.CamHack.speed
    MODULE.CamHack.sinY = MODULE.CamHack.sinY * MODULE.CamHack.speed
    MODULE.CamHack.posX = MODULE.CamHack.posX + MODULE.CamHack.sinZ
    MODULE.CamHack.posY = MODULE.CamHack.posY + MODULE.CamHack.cosZ
    MODULE.CamHack.posZ = MODULE.CamHack.posZ + MODULE.CamHack.sinY
    setFixedCameraPosition(MODULE.CamHack.posX, MODULE.CamHack.posY, MODULE.CamHack.posZ, 0.0, 0.0, 0.0)
end
function camhack_right_foward()
    MODULE.CamHack.curZ = MODULE.CamHack.angZ + 45.0
    MODULE.CamHack.radZ = math.rad(MODULE.CamHack.curZ)
    MODULE.CamHack.radY = math.rad(MODULE.CamHack.angY)
    MODULE.CamHack.sinZ = math.sin(MODULE.CamHack.radZ)
    MODULE.CamHack.cosZ = math.cos(MODULE.CamHack.radZ)
    MODULE.CamHack.sinY = math.sin(MODULE.CamHack.radY)
    MODULE.CamHack.cosY = math.cos(MODULE.CamHack.radY)
    MODULE.CamHack.sinZ = MODULE.CamHack.sinZ * MODULE.CamHack.speed
    MODULE.CamHack.cosZ = MODULE.CamHack.cosZ * MODULE.CamHack.speed
    MODULE.CamHack.sinY = MODULE.CamHack.sinY * MODULE.CamHack.speed
    MODULE.CamHack.posX = MODULE.CamHack.posX + MODULE.CamHack.sinZ
    MODULE.CamHack.posY = MODULE.CamHack.posY + MODULE.CamHack.cosZ
    MODULE.CamHack.posZ = MODULE.CamHack.posZ + MODULE.CamHack.sinY
    setFixedCameraPosition(MODULE.CamHack.posX, MODULE.CamHack.posY, MODULE.CamHack.posZ, 0.0, 0.0, 0.0)
end
function camhack_right_back()
    MODULE.CamHack.curZ = MODULE.CamHack.angZ + 135.0
    MODULE.CamHack.radZ = math.rad(MODULE.CamHack.curZ)
    MODULE.CamHack.radY = math.rad(MODULE.CamHack.angY)
    MODULE.CamHack.sinZ = math.sin(MODULE.CamHack.radZ)
    MODULE.CamHack.cosZ = math.cos(MODULE.CamHack.radZ)
    MODULE.CamHack.sinY = math.sin(MODULE.CamHack.radY)
    MODULE.CamHack.cosY = math.cos(MODULE.CamHack.radY)
    MODULE.CamHack.sinZ = MODULE.CamHack.sinZ * MODULE.CamHack.speed
    MODULE.CamHack.cosZ = MODULE.CamHack.cosZ * MODULE.CamHack.speed
    MODULE.CamHack.sinY = MODULE.CamHack.sinY * MODULE.CamHack.speed
    MODULE.CamHack.posX = MODULE.CamHack.posX + MODULE.CamHack.sinZ
    MODULE.CamHack.posY = MODULE.CamHack.posY + MODULE.CamHack.cosZ
    MODULE.CamHack.posZ = MODULE.CamHack.posZ + MODULE.CamHack.sinY
    setFixedCameraPosition(MODULE.CamHack.posX, MODULE.CamHack.posY, MODULE.CamHack.posZ, 0.0, 0.0, 0.0)
end
function camhack_left_up()
    MODULE.CamHack.curZ = MODULE.CamHack.angZ - 45.0
    MODULE.CamHack.radZ = math.rad(MODULE.CamHack.curZ)
    MODULE.CamHack.radY = math.rad(MODULE.CamHack.angY)
    MODULE.CamHack.sinZ = math.sin(MODULE.CamHack.radZ)
    MODULE.CamHack.cosZ = math.cos(MODULE.CamHack.radZ)
    MODULE.CamHack.sinY = math.sin(MODULE.CamHack.radY)
    MODULE.CamHack.cosY = math.cos(MODULE.CamHack.radY)
    MODULE.CamHack.sinZ = MODULE.CamHack.sinZ * MODULE.CamHack.speed
    MODULE.CamHack.cosZ = MODULE.CamHack.cosZ * MODULE.CamHack.speed
    MODULE.CamHack.sinY = MODULE.CamHack.sinY * MODULE.CamHack.speed
    MODULE.CamHack.posX = MODULE.CamHack.posX + MODULE.CamHack.sinZ
    MODULE.CamHack.posY = MODULE.CamHack.posY + MODULE.CamHack.cosZ
    MODULE.CamHack.posZ = MODULE.CamHack.posZ + MODULE.CamHack.sinY
	MODULE.CamHack.posZ = MODULE.CamHack.posZ + MODULE.CamHack.speed
    setFixedCameraPosition(MODULE.CamHack.posX, MODULE.CamHack.posY, MODULE.CamHack.posZ, 0.0, 0.0, 0.0)
end
function camhack_left_down()
    MODULE.CamHack.curZ = MODULE.CamHack.angZ - 135.0
    MODULE.CamHack.radZ = math.rad(MODULE.CamHack.curZ)
    MODULE.CamHack.radY = math.rad(MODULE.CamHack.angY)
    MODULE.CamHack.sinZ = math.sin(MODULE.CamHack.radZ)
    MODULE.CamHack.cosZ = math.cos(MODULE.CamHack.radZ)
    MODULE.CamHack.sinY = math.sin(MODULE.CamHack.radY)
    MODULE.CamHack.cosY = math.cos(MODULE.CamHack.radY)
    MODULE.CamHack.sinZ = MODULE.CamHack.sinZ * MODULE.CamHack.speed
    MODULE.CamHack.cosZ = MODULE.CamHack.cosZ * MODULE.CamHack.speed
    MODULE.CamHack.sinY = MODULE.CamHack.sinY * MODULE.CamHack.speed
    MODULE.CamHack.posX = MODULE.CamHack.posX + MODULE.CamHack.sinZ
    MODULE.CamHack.posY = MODULE.CamHack.posY + MODULE.CamHack.cosZ
    MODULE.CamHack.posZ = MODULE.CamHack.posZ + MODULE.CamHack.sinY
	MODULE.CamHack.posZ = MODULE.CamHack.posZ - MODULE.CamHack.speed
    setFixedCameraPosition(MODULE.CamHack.posX, MODULE.CamHack.posY, MODULE.CamHack.posZ, 0.0, 0.0, 0.0)
end
function camhack_right_up()
    MODULE.CamHack.curZ = MODULE.CamHack.angZ + 45.0
    MODULE.CamHack.radZ = math.rad(MODULE.CamHack.curZ)
    MODULE.CamHack.radY = math.rad(MODULE.CamHack.angY)
    MODULE.CamHack.sinZ = math.sin(MODULE.CamHack.radZ)
    MODULE.CamHack.cosZ = math.cos(MODULE.CamHack.radZ)
    MODULE.CamHack.sinY = math.sin(MODULE.CamHack.radY)
    MODULE.CamHack.cosY = math.cos(MODULE.CamHack.radY)
    MODULE.CamHack.sinZ = MODULE.CamHack.sinZ * MODULE.CamHack.speed
    MODULE.CamHack.cosZ = MODULE.CamHack.cosZ * MODULE.CamHack.speed
    MODULE.CamHack.sinY = MODULE.CamHack.sinY * MODULE.CamHack.speed
    MODULE.CamHack.posX = MODULE.CamHack.posX + MODULE.CamHack.sinZ
    MODULE.CamHack.posY = MODULE.CamHack.posY +MODULE.CamHack.cosZ
    MODULE.CamHack.posZ = MODULE.CamHack.posZ + MODULE.CamHack.sinY
	MODULE.CamHack.posZ = MODULE.CamHack.posZ + MODULE.CamHack.speed
    setFixedCameraPosition(MODULE.CamHack.posX, MODULE.CamHack.posY, MODULE.CamHack.posZ, 0.0, 0.0, 0.0)
end
function camhack_right_down()
    MODULE.CamHack.curZ = MODULE.CamHack.angZ + 135.0
    MODULE.CamHack.radZ = math.rad(MODULE.CamHack.curZ)
    MODULE.CamHack.radY = math.rad(MODULE.CamHack.angY)
    MODULE.CamHack.sinZ = math.sin(MODULE.CamHack.radZ)
    MODULE.CamHack.cosZ = math.cos(MODULE.CamHack.radZ)
    MODULE.CamHack.sinY = math.sin(MODULE.CamHack.radY)
    MODULE.CamHack.cosY = math.cos(MODULE.CamHack.radY)
    MODULE.CamHack.sinZ = MODULE.CamHack.sinZ * MODULE.CamHack.speed
    MODULE.CamHack.cosZ = MODULE.CamHack.cosZ * MODULE.CamHack.speed
    MODULE.CamHack.sinY = MODULE.CamHack.sinY * MODULE.CamHack.speed
    MODULE.CamHack.posX = MODULE.CamHack.posX + MODULE.CamHack.sinZ
    MODULE.CamHack.posY = MODULE.CamHack.posY + MODULE.CamHack.cosZ
    MODULE.CamHack.posZ = MODULE.CamHack.posZ + MODULE.CamHack.sinY
	MODULE.CamHack.posZ = MODULE.CamHack.posZ - MODULE.CamHack.speed
    setFixedCameraPosition(MODULE.CamHack.posX, MODULE.CamHack.posY, MODULE.CamHack.posZ, 0.0, 0.0, 0.0)
end
function camhack_speed_plus()
	MODULE.CamHack.speed = math.min(2.0, MODULE.CamHack.speed + 0.01)
	local now = os.clock()
	if now - (M._speed_print_at or 0) >= 0.1 then
		M._speed_print_at = now
		printStringNow("Camera Speed: ".. MODULE.CamHack.speed, 1000)
	end
end
function camhack_speed_minus()
	MODULE.CamHack.speed = math.max(0.01, MODULE.CamHack.speed - 0.01)
	local now = os.clock()
	if now - (M._speed_print_at or 0) >= 0.1 then
		M._speed_print_at = now
		printStringNow(string.format("Camera Speed: %.2f", MODULE.CamHack.speed), 1000)
	end
end
function camhack_enable_hud()
	displayRadar(true)
	displayHud(true)
end
function camhack_disable_hud()
	displayRadar(false)
	displayHud(false)
end
function camhack_angle_left()
    local angle = 1 + MODULE.CamHack.speed / 10
    MODULE.CamHack.angZ = (MODULE.CamHack.angZ - angle) % 360.0
    setFixedCameraPosition(MODULE.CamHack.posX, MODULE.CamHack.posY, MODULE.CamHack.posZ, 0.0, MODULE.CamHack.angY, MODULE.CamHack.angZ)
end
function camhack_angle_right()
    local angle = 1 + MODULE.CamHack.speed / 10
    MODULE.CamHack.angZ = (MODULE.CamHack.angZ + angle) % 360.0
    setFixedCameraPosition(MODULE.CamHack.posX, MODULE.CamHack.posY, MODULE.CamHack.posZ, 0.0, MODULE.CamHack.angY, MODULE.CamHack.angZ)
end
function camhack_control_type() return (not IS_MOBILE and hotkey_ok) and 1 or 0 end
function camhack_input_allowed()
	return not MODULE.Main.Window[0] and not sampIsChatInputActive() and not sampIsDialogActive() and not isSampfuncsConsoleActive() and not sampIsCursorActive()
end
function camhack_activate()
	if not settings.general.camhack then
		if type(net_toast) == 'function' then
			net_toast('Включите свободную камеру в /helper - Ассистент.', { tone = 'warn', title = 'Свободная камера', icon = 'CAMERA' })
		else
			sampAddChatMessage('[' .. CHAT_PREFIX .. '] {ffffff}Включите свободную камеру в /helper - Ассистент.', message_color)
		end
		return
	end
	if not sampIsLocalPlayerSpawned() then return end
	camhack_on()
end
function clear_camhack_hotkeys()
	local state = MODULE.CamHack
	if hotkey_ok and not IS_MOBILE then
		for key in pairs(state.hotkeys) do hotkey.RemoveHotKey('ArizonaHelperCamHack_' .. key) end
	end
	state.hotkeys = {}
	state.keys = {}
end
function sync_camhack_settings()
	local state = MODULE.CamHack
	if not settings.general.camhack then
		if state.active then camhack_off() end
		set_control_window(false)
	end
	clear_camhack_hotkeys()
	if not settings.general.camhack or camhack_control_type() ~= 1 then return end
	for _, spec in ipairs(state.bind_specs) do
		local key = spec.key
		local ok, codes = false, nil
		if type(decodeJson) == 'function' then ok, codes = pcall(decodeJson, modules.camhack.data.binds[key] or '[]') end
		if not ok or type(codes) ~= 'table' then codes = {} end
		state.keys[key] = codes
		state.hotkeys[key] = hotkey.RegisterHotKey('ArizonaHelperCamHack_' .. key, false, codes, function()
			if key == 'hud' and settings.general.camhack and state.active and camhack_control_type() == 1 and camhack_input_allowed() then
				modules.camhack.data.general.hud = not modules.camhack.data.general.hud
				if save_module then pcall(save_module, 'camhack') end
			end
		end)
	end
end
function camhack_hotkey_down(key)
	local codes = MODULE.CamHack.keys[key]
	if not codes or #codes == 0 then return false end
	for _, code in ipairs(codes) do if type(code) ~= 'number' or not isKeyDown(code) then return false end end
	return true
end
function camhack_tick()
	local state = MODULE.CamHack
	if not settings.general.camhack then
		if state.active then camhack_off() end
		return
	end
	if state.active then
		if not sampIsLocalPlayerSpawned() then camhack_off() return end
		camhack_update()
		if modules.camhack.data.general.hud then camhack_enable_hud() else camhack_disable_hud() end
		if camhack_control_type() == 1 and camhack_input_allowed() then
			MODULE.CamHack.offMouX, MODULE.CamHack.offMouY = getPcMouseMovement()
			MODULE.CamHack.angZ = (MODULE.CamHack.angZ + MODULE.CamHack.offMouX/4.0) % 360.0
			MODULE.CamHack.angY = math.min(89.0, math.max(-89.0, MODULE.CamHack.angY + MODULE.CamHack.offMouY/4.0))
			camhack_update()
			if camhack_hotkey_down('foward') then camhack_foward() end
			camhack_update()
			if camhack_hotkey_down('back') then camhack_back() end
			camhack_update()
			if camhack_hotkey_down('left') then camhack_left() end
			camhack_update()
			if camhack_hotkey_down('right')then camhack_right() end
			camhack_update()
			if camhack_hotkey_down('right_foward') then camhack_right_foward() end
			camhack_update()
			if camhack_hotkey_down('left_foward') then camhack_left_foward() end
			camhack_update()
			if camhack_hotkey_down('up') then camhack_up() end
			camhack_update()
			if camhack_hotkey_down('down') then camhack_down() end
			camhack_update()
			if modules.camhack.data.general.hud then camhack_enable_hud() else camhack_disable_hud() end
			if camhack_hotkey_down('speed_plus') then camhack_speed_plus() end
			if camhack_hotkey_down('speed_minus') then camhack_speed_minus() end

			if camhack_hotkey_down('disable') then camhack_off() end
		end
	elseif camhack_control_type() == 1 and camhack_input_allowed() and camhack_hotkey_down('activate') then
		camhack_activate()
	end
end

    return true
end

return M
