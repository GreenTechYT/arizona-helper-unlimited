-- LIB_VERSION: 1.4
local M = {}

local HANDLER = [==[
-- DONT SEND ME THIS FILE, THIS IS NOT AN ERROR, BUT A SCRIPT TO DISPLAY THE ERROR IN DIALOG
-- НЕ ОТПРАВЛЯЙТЕ МНЕ ЭТОТ ФАЙЛ, ЭТО НЕ ОШИБКА, ЭТО СКРИПТ ДЛЯ ВЫВОДА ОШИБКИ ВАМ В ДИАЛОГЕ
if script_properties then script_properties('work-in-pause', 'forced-reloading-only') end

local lastErrorShown = 0
local pending_crash = nil
local last_error_line = nil
local last_error_at = 0
local NOTIFY = nil
local notify_tried = false
local notify_u8 = nil
local UI = nil

local function fileExists(path)
	local f = io.open(path, 'r')
	if f then
		f:close()
		return true
	end
	return false
end
local function validScript(path)
	local f = io.open(path, 'r')
	if not f then return false end
	local c = f:read('*a') or ''
	f:close()
	if c == '' then return false end
	local chunk = (loadstring or load)(c)
	return chunk ~= nil
end
local function scriptVersion(path)
	local f = io.open(path, 'r')
	if not f then return nil end
	local head = f:read(8192) or ''
	f:close()
	local v = head:match("script_version%s*%(%s*[\"']([%d%.]+)[\"']%s*%)")
	if not v then return nil end
	local t = {}
	for c in v:gmatch('%d+') do t[#t + 1] = tonumber(c) end
	return t
end
local function verCmp(a, b)
	for i = 1, math.max(#a, #b) do
		local x, y = a[i] or 0, b[i] or 0
		if x < y then return -1 end
		if x > y then return 1 end
	end
	return 0
end
local function restoreHelper()
	local base = getWorkingDirectory()
	local helper = base .. '/Arizona Helper.lua'
	local backup = base .. '/Arizona Helper/Backup/Other/Arizona Helper.lua.bak'
	local legacy_backup = base .. '/Arizona Helper/Backup/Arizona Helper.lua.bak'
	local fresh = base .. '/Arizona Helper.lua.new'
	local legacy = base .. '/Arizona Helper.lua.bak'
	if fileExists(helper) and validScript(helper) then return end
	local candidates = { backup, legacy_backup, fresh, legacy }
	local best, bestVer = nil, nil
	for _, backupPath in ipairs(candidates) do
		if fileExists(backupPath) and validScript(backupPath) then
			local v = scriptVersion(backupPath)
			if v and (bestVer == nil or verCmp(v, bestVer) > 0) then
				best, bestVer = backupPath, v
			elseif not v and best == nil then
				best = backupPath
			end
		end
	end
	if not best then return end
	local f = io.open(best, 'rb')
	if not f then return end
	local data = f:read('*a')
	f:close()
	if not data or data == '' then return end
	if fileExists(helper) then
		local cf = io.open(helper, 'rb')
		if cf then
			local cd = cf:read('*a')
			cf:close()
			if cd and cd ~= '' then
				local corruptDir = base .. '/Arizona Helper/Backup/Other'
				if not doesDirectoryExist(corruptDir) then createDirectory(corruptDir) end
				local co = io.open(corruptDir .. '/Arizona Helper.lua.corrupt', 'wb')
				if co then co:write(cd); co:close() end
			end
		end
	end
	local tmp_helper = helper .. '.tmp'
	local old_helper = helper .. '.old'
	local o = io.open(tmp_helper, 'wb')
	if not o then return end
	o:write(data)
	o:close()
	pcall(os.remove, old_helper)
	local had_helper = fileExists(helper)
	if had_helper and not os.rename(helper, old_helper) then
		pcall(os.remove, tmp_helper)
		return
	end
	if not os.rename(tmp_helper, helper) then
		if had_helper and not fileExists(helper) and doesFileExist(old_helper) then
			os.rename(old_helper, helper)
		end
		pcall(os.remove, tmp_helper)
		return
	end
	pcall(os.remove, old_helper)
	print('Хелпер восстановлен из резервной копии: ' .. best)
	pcall(function()
		lua_thread.create(function()
			wait(5000)
			sampShowDialog(123124,
				'{009EFF}Arizona Helper',
				'{ffffff}Файл хелпера был повреждён или отсутствовал.\n' ..
				'Он автоматически восстановлен из резервной копии.\n\n' ..
				'Нажмите {00FF00}CTRL + R{ffffff} для перезагрузки скриптов.',
				'Понятно', '', 0)
			while true do wait(1000) end
		end)
	end)
end
function getLog()
	local worked_dir = getWorkingDirectory():gsub('\\','/')
	local IS_MOBILE = MONET_VERSION ~= nil
	local log_path = worked_dir .. (IS_MOBILE and '/logs/monetloader.log' or '/moonloader.log')
	if not fileExists(log_path) then return 'Файл логов не найден:\n- ' .. log_path end
	local file = io.open(log_path, 'r')
	if not file then
		return 'Не удалось открыть файл логов:\n- ' .. log_path
	end
	local lines = {}
	local max_lines = 10000
	for line in file:lines() do
		table.insert(lines, line)
		if #lines > max_lines * 2 then
			local keep = {}
			for i = max_lines + 1, #lines do keep[#keep + 1] = lines[i] end
			lines = keep
		end
	end
	file:close()
	local start_index = 1
	for i = #lines, 1, -1 do
		if lines[i]:find('Инициализация скрипта', 1, true) then
			start_index = i
			break
		end
	end
	local result = {}
	for i = start_index, #lines do
		local line = lines[i]
		if line:find('Arizona Helper Unlimited', 1, true) or line:find('Arizona Helper.lua', 1, true) then
			if not (line:find('Script died') or line:find('Loaded successfully')) then
				local clean = line:match('Arizona Helper Unlimited%: (.+)') or line:match('Arizona Helper%.lua%: (.+)')
				if clean then
					table.insert(result, clean)
				end
			end
		end
	end
	if #result == 0 then return 'Строки с Arizona Helper Unlimited не найдены.' end
	local logText = table.concat(result, '\n')
	if #logText > 2000 then logText = logText:sub(1, 2000) .. '\n... (лог обрезан)' end
	return logText
end

local function read_ui_settings()
	local out = {
		ui = { dpi = 1.0, theme = 0, chat_prefix = 'Arizona Helper', message_color = 40703, moonmonet_color = 40703, outline_thickness = 1.0 },
		notifications = { overlay = true },
		sound = { enabled = true, volume = 100 },
	}
	local ok_json, dkjson = pcall(require, 'dkjson')
	if not ok_json or type(dkjson) ~= 'table' or type(dkjson.decode) ~= 'function' then return out end
	local base = getWorkingDirectory():gsub('\\', '/')
	local names = { 'Settings.json', 'HelperSettings.json', 'settings.json', 'Helper.json' }
	for _, name in ipairs(names) do
		local path = base .. '/Arizona Helper/' .. name
		if fileExists(path) then
			local f = io.open(path, 'rb')
			if f then
				local txt = f:read('*a') or ''
				f:close()
				local ok_dec, data = pcall(dkjson.decode, txt)
				if ok_dec and type(data) == 'table' and type(data.ui) == 'table' then
					out.ui.dpi = tonumber(data.ui.dpi) or out.ui.dpi
					out.ui.theme = tonumber(data.ui.theme) or out.ui.theme
					out.ui.chat_prefix = tostring(data.ui.chat_prefix or out.ui.chat_prefix)
					out.ui.message_color = tonumber(data.ui.message_color) or out.ui.message_color
					out.ui.moonmonet_color = tonumber(data.ui.moonmonet_color) or out.ui.moonmonet_color
					out.ui.outline_thickness = tonumber(data.ui.outline_thickness) or out.ui.outline_thickness
					if type(data.notifications) == 'table' then
						local nm = data.notifications.mode
						if nm == 'chat' or nm == 'cards' or nm == 'both' or nm == 'off' then
							out.notifications.mode = nm
							out.notifications.overlay = (nm == 'cards' or nm == 'both')
						else
							out.notifications.overlay = data.notifications.overlay ~= false
						end
					end
					if type(data.sound) == 'table' then
						out.sound.enabled = data.sound.enabled ~= false
						out.sound.volume = math.max(0, math.min(100, tonumber(data.sound.volume) or 100))
					end
					return out
				end
			end
		end
	end
	return out
end

local function setup_style(imgui)
	local dpi = tonumber(UI.ui.dpi) or 1.0
	local st = imgui.GetStyle()
	st.WindowRounding = 6 * dpi
	st.ChildRounding = 6 * dpi
	st.FrameRounding = 4 * dpi
	st.PopupRounding = 4 * dpi
	st.GrabRounding = 4 * dpi
	st.ScrollbarRounding = 4 * dpi
	st.ScrollbarSize = 12 * dpi
	st.WindowPadding = imgui.ImVec2(8 * dpi, 8 * dpi)
	st.FramePadding = imgui.ImVec2(6 * dpi, 4 * dpi)
	st.ItemSpacing = imgui.ImVec2(6 * dpi, 4 * dpi)
	if UI.ui.theme == 0 then
		local ok_m, monet = pcall(require, 'moonmonet')
		if ok_m and type(monet) == 'table' and type(monet.BuildColors) == 'function' then
			pcall(function()
				local colors = monet.BuildColors(UI.ui.moonmonet_color)
				if colors then
					for i = 0, imgui.Col.COUNT - 1 do
						if colors[i] then st.Colors[i] = colors[i] end
					end
				end
			end)
		end
	end
end

local function handler_play_sound()
	if not UI then return end
	if UI.sound.enabled == false then return end
	local vol = math.max(0, math.min(1, (tonumber(UI.sound.volume) or 100) / 100))
	if vol <= 0 then return end
	if type(loadAudioStream) ~= 'function' then return end
	local base = getWorkingDirectory():gsub('\\', '/')
	local path = base .. '/Arizona Helper/Resourse/notify.mp3'
	if not fileExists(path) then return end
	if not _G.__ah_handler_sound then
		local ok, h = pcall(loadAudioStream, path)
		if not ok or not h then return end
		_G.__ah_handler_sound = h
	end
	local h = _G.__ah_handler_sound
	if type(setAudioStreamVolume) == 'function' then pcall(setAudioStreamVolume, h, vol) end
	if type(setAudioStreamPosition) == 'function' then pcall(setAudioStreamPosition, h, 0) end
	pcall(setAudioStreamState, h, 1)
end

function init_notify()
	if notify_tried then return NOTIFY end
	notify_tried = true

	local ok_imgui, imgui = pcall(require, 'mimgui')
	if not ok_imgui or type(imgui) ~= 'table' or type(imgui.OnFrame) ~= 'function' then return nil end

	local ok_n, n = pcall(require, 'arizona_notify')
	if not ok_n or type(n) ~= 'table' or type(n.init) ~= 'function' then return nil end

	UI = read_ui_settings()
	local fa = {}

	local u8 = nil
	local ok_enc, encoding = pcall(require, 'encoding')
	if ok_enc and type(encoding) == 'table' then
		pcall(function() encoding.default = 'CP1251' end)
		if type(encoding.UTF8) ~= 'nil' then u8 = encoding.UTF8 end
	end
	notify_u8 = u8

	n.init({
		imgui = imgui,
		fa = fa,
		u8 = u8,
		settings = UI,
		chat_prefix = UI.ui.chat_prefix,
		message_color = UI.ui.message_color,
		print_chat = function(text)
			if type(sampAddChatMessage) ~= 'function' then return end
			local body = tostring(text or '')
			if u8 then
				local ok_dec, dec = pcall(function() return u8:decode(body) end)
				if ok_dec and type(dec) == 'string' and dec ~= '' then body = dec end
			end
			body = body:gsub('[\238\239][\128-\191][\128-\191]', '')
				:gsub('[\240-\244][\128-\191][\128-\191][\128-\191]', '')
			pcall(sampAddChatMessage, '[' .. UI.ui.chat_prefix .. '] {ffffff}' .. body, UI.ui.message_color)
		end,
		play_sound = handler_play_sound,
		render_flag = function() end,
		is_busy = function() return false end,
	})

	if type(n.should_render) == 'function' and type(n.render_overlay) == 'function' then
		local styled = false
		imgui.OnFrame(function() return n.should_render() end, function(player)
			if not styled then
				styled = true
				pcall(setup_style, imgui)
			end
			n.render_overlay(player)
		end)
	end

	NOTIFY = n
	return NOTIFY
end

function push_crash_card(ev)
	local n = NOTIFY
	if not n then return end
	local text = 'Произошла неизвестная ошибка, хелпер приостановил свою работу.'
	if MONET_VERSION == nil then
		text = text .. '\nCTRL+R - перезапуск хелпера.'
	end
	if type(n.helper) == 'function' then
		n.helper({
			key = 'ahm_crash|' .. tostring(ev.stamp or os.time()),
			title = 'Хелпер остановлен',
			text = text,
			tone = 'err',
			icon = 'TRIANGLE_EXCLAMATION',
			ttl = 25,
			chat = false,
			sound = true,
		})
	elseif type(n.push) == 'function' then
		local body = text
		if notify_u8 then
			local ok_c, conv = pcall(notify_u8, text)
			if ok_c and type(conv) == 'string' then body = conv end
		end
		n.push({
			kind = 'helper', tone = 'err', icon = 'TRIANGLE_EXCLAMATION',
			key = 'ahm_crash|' .. tostring(ev.stamp or os.time()),
			nick = '', title = 'Хелпер остановлен', text = body,
			until_ts = os.time() + 25,
		})
		pcall(handler_play_sound)
	end
end

function show_crash(ev)
	pcall(push_crash_card, ev)
	local short_msg = tostring(ev.msg or ''):sub(1, 1200)
	local short_log = tostring(getLog() or ''):sub(-2500)
	local errorMessage = ('{ffffff}Произошла непредусмотренная ошибка в работе скрипта, из-за чего он был отключён!\n\n' ..
		'{00FF00}Версия скрипта:{ffffff} ' .. tostring(ev.ver) .. '\n' ..
		'{00FF00}Время ошибки:{ffffff} ' .. tostring(ev.at) .. '\n\n' ..
		'Отправьте скриншот этого диалога в {ff9900}тех.поддержку (DS: max_rics){ffffff}.\n\n' ..
		'Детали возникшей ошибки:\n{ff6666}' .. short_msg .. '{ffffff}\n\n' ..
		'Последние строки лога: \n{66BB6A}' .. short_log)
	pcall(sampShowDialog, 123123, '{009EFF}Arizona Helper Unlimited [' .. tostring(ev.ver) .. ']', errorMessage, 'Закрыть диалог', '', 0)
end

function main()
	while true do
		wait(40)
		if pending_crash then
			local ev = pending_crash
			pending_crash = nil
			pcall(show_crash, ev)
		end
		if isKeyDown(17) and isKeyDown(82) then
			while isKeyDown(17) and isKeyDown(82) do wait(80) end
			pcall(reloadScripts)
		end
	end
end

restoreHelper()

lua_thread.create(function()
	while not isSampAvailable() do wait(100) end
	wait(3000)
	pcall(init_notify)
	while true do wait(1000) end
end)

local function is_helper_script(script)
	local sname, spath = '', ''
	pcall(function()
		if script then
			sname = tostring(script.name or '')
			spath = tostring(script.path or script.filename or '')
		end
	end)
	if sname == 'Arizona Helper Unlimited' then return true end
	local base = spath:gsub('\\', '/'):match('([^/]+)$') or sname
	base = base:lower()
	if base == 'arizona helper.lua' or base == 'arizona helper' then return true end
	local nl = sname:lower()
	if nl == 'arizona helper.lua' or nl == 'arizona helper' then return true end
	return false
end

function onSystemMessage(msg, type, script)
	local m = tostring(msg or '')
	local is_trace = m:find('stack traceback', 1, true)
	local is_death = m:find('Script died due to an error', 1, true)
	if not (is_trace or is_death) then return end
	if not is_helper_script(script) then
		if not (m:find('Arizona Helper Unlimited:', 1, true) or m:find('Arizona Helper.lua:', 1, true)) then
			return
		end
	end
	local now = os.time()
	if m:find('%.lua:%d+:') then
		last_error_line = m
		last_error_at = now
	end
	if now - lastErrorShown < 5 then return end
	lastErrorShown = now
	local reason = m
	if last_error_line and (now - last_error_at) <= 5 then
		reason = last_error_line
	end
	local ver = '?'
	pcall(function() if script and script.version then ver = tostring(script.version) end end)
	pending_crash = {
		msg = (reason ~= m) and (reason .. '\n' .. m) or m,
		reason = reason,
		ver = ver,
		at = os.date('%H:%M:%S %d.%m.%Y'),
		stamp = now,
	}
end
]==]

function M.install(worked_dir)
	if type(worked_dir) ~= 'string' or worked_dir == '' then return false end
	local chunk, syn = (loadstring or load)(HANDLER)
	if not chunk then return false end
	local path = worked_dir .. '/.Arizona Helper Handler.lua'
	local cur = io.open(path, 'rb')
	if cur then
		local body = cur:read('*a') or ''
		cur:close()
		if body == HANDLER then return true, 'same' end
	end
	local tmp = path .. '.tmp'
	local f = io.open(tmp, 'wb')
	if not f then return false end
	f:write(HANDLER)
	f:close()
	local old_path = path .. '.old'
	pcall(os.remove, old_path)
	if doesFileExist(path) then
		if not os.rename(path, old_path) then
			os.remove(tmp)
			return false
		end
	end
	if not os.rename(tmp, path) then
		os.remove(tmp)
		if doesFileExist(old_path) then os.rename(old_path, path) end
		return false
	end
	local check = io.open(path, 'rb')
	local src = check and check:read('*a') or ''
	if check then check:close() end
	if src == '' or (loadstring or load)(src) == nil then
		os.remove(path)
		if doesFileExist(old_path) then os.rename(old_path, path) end
		return false
	end
	pcall(os.remove, old_path)
	local old = {
		'Crash Info.lua',
		'Error Handler.lua',
		'Errors Handler.lua',
		'Crash Informer.lua',
		'CrashInfo.lua',
		'ErrorHandler.lua'
	}
	for _, name in ipairs(old) do
		os.remove(worked_dir .. '/' .. name)
		os.remove(worked_dir .. '/.Arizona Helper ' .. name)
	end
	return true, 'updated'
end

return M