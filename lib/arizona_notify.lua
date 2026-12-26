-- LIB_VERSION: 1.0

local N = {}
N.ctx = nil
N.queue = {}
N.expanded = false
N.max_queue = 8
N.limit_collapsed = 5
N.limit_expanded = 8
N.card_w = 300
N.margin = 12
N._in_render = false
N._onframe_registered = false

local function ctx() return N.ctx or {} end

local function is_utf8_string(text)
	if not text:find('[\128-\255]') then return true end
	local i, length = 1, #text
	while i <= length do
		local c = text:byte(i)
		if c < 0x80 then i = i + 1
		elseif c >= 0xC2 and c <= 0xDF then
			if i + 1 > length or text:byte(i + 1) < 0x80 or text:byte(i + 1) > 0xBF then return false end
			i = i + 2
		elseif c >= 0xE0 and c <= 0xEF then
			if i + 2 > length or text:byte(i + 1) < 0x80 or text:byte(i + 1) > 0xBF
				or text:byte(i + 2) < 0x80 or text:byte(i + 2) > 0xBF then return false end
			local c1 = text:byte(i + 1)
			if c == 0xE0 and c1 < 0xA0 then return false end
			if c == 0xED and c1 > 0x9F then return false end
			i = i + 3
		elseif c >= 0xF0 and c <= 0xF4 then
			if i + 3 > length then return false end
			local c1, c2, c3 = text:byte(i + 1), text:byte(i + 2), text:byte(i + 3)
			if c1 < 0x80 or c1 > 0xBF or c2 < 0x80 or c2 > 0xBF or c3 < 0x80 or c3 > 0xBF then return false end
			if c == 0xF0 and c1 < 0x90 then return false end
			if c == 0xF4 and c1 > 0x8F then return false end
			i = i + 4
		else return false end
	end
	return true
end

local SU8_CACHE, SU8_CACHE_N = {}, 0
local function su8(v)
	if type(v) ~= 'string' then
		if v == nil then return '' end
		v = tostring(v)
	end
	if v == '' then return '' end
	if not v:find('[\128-\255]') then return v end
	local u8 = ctx().u8
	if not u8 then return v end
	if #v <= 128 then
		local c = SU8_CACHE[v]
		if c then return c end
		local ok, r = pcall(u8, v)
		local res = (ok and r) or v
		if SU8_CACHE_N >= 2048 then SU8_CACHE, SU8_CACHE_N = {}, 0 end
		SU8_CACHE[v] = res
		SU8_CACHE_N = SU8_CACHE_N + 1
		return res
	end
	local ok, r = pcall(u8, v)
	return (ok and r) or v
end

local function own_to_utf8(text)
	local value = tostring(text or '')
	if value == '' or is_utf8_string(value) then return value end
	return su8(value)
end

local _u8_decode_fn = nil
local function u8_decode()
	if _u8_decode_fn then return _u8_decode_fn end
	local u8 = ctx().u8
	if not u8 then return nil end
	local ok, f = pcall(function() return u8.decode end)
	if ok and type(f) == 'function' then _u8_decode_fn = f end
	return _u8_decode_fn
end

local function to_cp1251(t)
	local u8 = ctx().u8
	if not u8 or not u8.decode then return t end
	local f = u8_decode()
	local ok, r = false, nil
	if f then ok, r = pcall(f, u8, t) end
	return (ok and type(r) == 'string' and r ~= '') and r or t
end

local function to_clip(t)
	local clean = tostring(t)
		:gsub('[\238\239][\128-\191][\128-\191]', '')
		:gsub('[\240-\244][\128-\191][\128-\191][\128-\191]', '')
	return to_cp1251(clean)
end

local to_utf8 = own_to_utf8
local fn_format_remaining = nil
local fn_avatar = nil
local fn_is_admin_nick = nil
local fn_mute_left = nil
local fn_open_chat = nil
local fn_open_profile = nil
local fn_insert_mention = nil
local fn_report_message = nil
local fn_defer = nil
local fn_print_chat = nil
local fn_render_flag = nil
local fn_cursor_active = nil
local fn_play_sound = nil
local fn_cef = nil

local function net()
	local m = ctx().module
	return (type(m) == 'table' and type(m.Network) == 'table') and m.Network or nil
end

local function chat_prefix()
	local s = ctx().settings
	return tostring((s and s.ui and s.ui.chat_prefix) or ctx().chat_prefix or 'Arizona Helper')
end

local function msg_color()
	local s = ctx().settings
	return tonumber(s and s.ui and s.ui.message_color) or tonumber(ctx().message_color) or 40703
end

local function clean_text(msg, strip_prefix)
	local s = tostring(msg or '')
	if strip_prefix then s = s:gsub('^%[[^%]]*%]%s*', '') end
	s = s:gsub('{%x%x%x%x%x%x}', '')
	s = s:gsub('[ \t]+', ' '):gsub('^%s+', ''):gsub('%s+$', '')
	return s
end

local function notif_mode()
	local s = ctx().settings
	local n = s and s.notifications
	if type(n) ~= 'table' then return 'both' end
	local m = n.mode
	if m == 'chat' or m == 'cards' or m == 'both' or m == 'off' then return m end
	if n.overlay == false then return 'chat' end
	return 'both'
end

local function chat_allowed()
	local m = notif_mode()
	return m == 'chat' or m == 'both'
end

local function chat_line(text, color, prefixed)
	if not chat_allowed() then return end
	if type(sampAddChatMessage) ~= 'function' then return end
	local body = tostring(text or '')
	if not prefixed then body = '[' .. chat_prefix() .. '] {ffffff}' .. body end
	pcall(sampAddChatMessage, body, color or msg_color())
end

local function play_sound()
	if fn_play_sound then pcall(fn_play_sound) end
end

local KEY_META = {
	hotkeys              = { title = 'Хоткеи', icon = 'KEYBOARD' },
	updates              = { title = 'Обновления', icon = 'DOWNLOAD' },
	libs                 = { title = 'Библиотеки', icon = 'CUBES' },
	vehicle_config       = { title = 'Конфиг т/с', tone = 'warn', icon = 'CAR' },
	saves                = { title = 'Настройки', tone = 'ok', icon = 'FLOPPY_DISK' },
	fraction             = { title = 'Фракция', icon = 'USERS' },
	wanted               = { title = 'Розыск', tone = 'warn', icon = 'STAR' },
	auto_wanted          = { title = 'AutoWANTED', tone = 'warn', icon = 'CROSSHAIRS' },
	auto_su              = { title = 'Авто /su', tone = 'warn', icon = 'GAVEL' },
	grp_hints            = { title = 'ГРП', icon = 'MOUNTAIN' },
	prison_smart_systems = { title = 'RPTP', icon = 'ROBOT' },
	mj_smart_systems     = { title = 'SMART', icon = 'ROBOT' },
	radio                = { title = 'Рация', icon = 'WALKIE_TALKIE' },
	hospital             = { title = 'Больница', icon = 'KIT_MEDICAL' },
	hospital_calls       = { title = 'Вызов', tone = 'warn', icon = 'TRUCK_MEDICAL' },
	smi_ads              = { title = 'Объявление', icon = 'NEWSPAPER' },
	smi_busy             = { title = 'Объявление занято', tone = 'warn', icon = 'PEN' },
	insurance            = { title = 'Страхование', icon = 'FILE_SIGNATURE' },
	driving_school       = { title = 'Автошкола', tone = 'ok', icon = 'CAR' },
	cruise               = { title = 'Круиз-контроль', icon = 'GAUGE_HIGH' },
	auto_features        = { title = 'Авто-фичи', icon = 'WAND_MAGIC_SPARKLES' },
	auto_mask            = { title = 'Авто-маска', icon = 'MASK' },
	docs                 = { title = 'Документы', icon = 'PASSPORT' },
	chat_mention         = { title = 'Упоминание в чате', icon = 'AT' },
	messenger_mention    = { title = 'Мессенджер', icon = 'AT' },
	messenger            = { title = 'Мессенджер', icon = 'AT' },
	edgo                 = { title = 'Пробив ЭБГО', icon = 'USER_SHIELD' },
	post                 = { title = 'Пост', icon = 'BUILDING' },
	patrool              = { title = 'Патруль', icon = 'CAR_SIDE' },
	weapon               = { title = 'Оружие', icon = 'GUN' },
	forensic             = { title = 'Экспертиза', icon = 'MICROSCOPE' },
	accounts             = { title = 'Аккаунты', icon = 'USER_GEAR' },
	weather              = { title = 'Погода', icon = 'CLOUD_SUN' },
	auto_repair          = { title = 'Авто-ремонт', icon = 'WRENCH' },
	auto_lic             = { title = 'Авто-лицензия', icon = 'ID_CARD' },
	binder               = { title = 'Отыгровка', icon = 'PLAY' },
	commands             = { title = 'Команды', icon = 'TERMINAL' },
	members              = { title = 'Сотрудники', icon = 'USERS' },
	orglists             = { title = 'Списки организаций', icon = 'CROWN' },
	zeks                 = { title = 'Заключенные', icon = 'HANDCUFFS' },
	afind                = { title = 'Авто-поиск', icon = 'MAGNIFYING_GLASS' },
	sob                  = { title = 'Собеседование', icon = 'USER_TIE' },
	camera               = { title = 'Свободная камера', icon = 'CAMERA' },
	premium              = { title = 'Премии', icon = 'SACK_DOLLAR' },
	lead                 = { title = 'Лидерские функции', icon = 'CROWN' },
	interface            = { title = 'Интерфейс', icon = 'MAXIMIZE' },
	debug                = { title = 'Отладка', icon = 'BUG' },
	fires                = { title = 'Пожары', icon = 'FIRE' },
}

local CEF_TONES = {
	info = 'info', success = 'ok', ok = 'ok',
	warning = 'warn', warn = 'warn',
	error = 'err', err = 'err', danger = 'err',
}

local TASKS = {}

local FMT_CACHE, FMT_N = {}, 0
local function own_format_remaining(seconds)
	local value = math.max(0, math.floor(tonumber(seconds) or 0))
	local cached = FMT_CACHE[value]
	if cached then return cached end
	local str
	if value >= 86400 then str = math.floor(value / 86400) .. ' д ' .. math.floor((value % 86400) / 3600) .. ' ч'
	elseif value >= 3600 then str = math.floor(value / 3600) .. ' ч ' .. math.floor((value % 3600) / 60) .. ' мин'
	elseif value >= 60 then str = math.floor(value / 60) .. ' мин ' .. (value % 60) .. ' сек'
	else str = value .. ' сек' end
	local out = su8(str)
	if FMT_N > 4096 then FMT_CACHE, FMT_N = {}, 0 end
	FMT_CACHE[value] = out
	FMT_N = FMT_N + 1
	return out
end

local function format_remaining(seconds)
	if fn_format_remaining then
		local ok, r = pcall(fn_format_remaining, seconds)
		if ok and type(r) == 'string' then return r end
	end
	return own_format_remaining(seconds)
end

local function print_chat(text)
	if fn_print_chat then pcall(fn_print_chat, text) return end
	chat_line(to_clip(tostring(text)))
end

local function defer(delay, fn)
	if type(fn) ~= 'function' then return false end
	if #TASKS >= 32 then return false end
	TASKS[#TASKS + 1] = { due = os.clock() + (tonumber(delay) or 0), fn = fn }
	return true
end

local function start_tasks()
	if N._tasks_started then return end
	if type(lua_thread) ~= 'table' or type(lua_thread.create) ~= 'function' then return end
	N._tasks_started = true
	lua_thread.create(function()
		while true do
			wait(50)
			local now = os.clock()
			for i = #TASKS, 1, -1 do
				local t = TASKS[i]
				if t.due <= now then
					table.remove(TASKS, i)
					pcall(t.fn)
				end
			end
		end
	end)
end

local function render_flag(state)
	N._in_render = state
	if fn_render_flag then pcall(fn_render_flag, state) end
end

local function resolve_avatar(nick, msg)
	if fn_avatar then
		local ok, m, ic, bg, fg, o = pcall(fn_avatar, nick, msg)
		if ok then return m, ic, bg, fg, o end
	end
	local m = net()
	local ua = m and m.user_avatars and m.user_avatars[nick]
	if ua then return ua.mode, ua.icon, ua.bg, ua.fg, ua.outline end
	return 'letters', nil, nil, nil, 0
end

local function is_admin_nick(nick)
	if fn_is_admin_nick then
		local ok, r = pcall(fn_is_admin_nick, nick)
		if ok then return r == true end
	end
	local m = net()
	return (m and m.admin_users and m.admin_users[nick] == true) or false
end

local function mute_left(nick)
	if fn_mute_left then
		local ok, r = pcall(fn_mute_left, nick)
		if ok then return tonumber(r) or 0 end
	end
	local m = net()
	if m and type(m.restriction_left) == 'function' then
		local ok, r = pcall(m.restriction_left, nick, 'mute')
		if ok then return tonumber(r) or 0 end
	end
	return 0
end

local function open_chat()
	if fn_open_chat then pcall(fn_open_chat) return end
	local m = net()
	if m and m.window and not m.window[0] and type(m.toggle) == 'function' then pcall(m.toggle) end
end

local function open_profile(nick, msg)
	if fn_open_profile then pcall(fn_open_profile, nick, msg) return end
	local m = net()
	if m then m.profile_nick = nick; m.profile_msg = msg; m.profile_want_open = true end
end

local function insert_mention(nick)
	if fn_insert_mention then pcall(fn_insert_mention, nick) return end
	local m = net()
	if m and type(m.insert_mention) == 'function' then pcall(m.insert_mention, nick) end
end

local function report_message(msg)
	if fn_report_message then pcall(fn_report_message, msg) return end
	local m = net()
	if m and type(m.report_message) == 'function' then pcall(m.report_message, msg) end
end

local function cursor_active()
	if type(sampIsCursorActive) == 'function' then
		local ok, v = pcall(sampIsCursorActive)
		if ok and v == true then return true end
	end
	if type(isCursorActive) == 'function' then
		local ok, v = pcall(isCursorActive)
		if ok and v == true then return true end
	end
	if fn_cursor_active then
		local ok, v = pcall(fn_cursor_active)
		if ok and v == true then return true end
	end
	return false
end

local ICON_CACHE = {}
local _fa_src, _fa_px = nil, nil
local function fa_read(src, k) return src[k] end
local function fa_proxy(src)
	if _fa_px and _fa_src == src then return _fa_px end
	_fa_src = src
	_fa_px = setmetatable({}, { __index = function(_, k)
		if type(k) ~= 'string' then return nil end
		local v = ICON_CACHE[k]
		if v == nil then
			local ok, r = pcall(fa_read, src, k)
			v = (ok and type(r) == 'string' and r ~= '') and r or false
			ICON_CACHE[k] = v
		end
		return v or nil
	end })
	return _fa_px
end

local _outline_col = nil
local function draw_glyph_outlined(imgui, dl, x, y, txt, col_u32, outline)
	if outline and outline > 0 then
		if not _outline_col then
			_outline_col = imgui.GetColorU32Vec4(imgui.ImVec4(0, 0, 0, 0.85))
		end
		dl:AddText(imgui.ImVec2(x - outline, y), _outline_col, txt)
		dl:AddText(imgui.ImVec2(x + outline, y), _outline_col, txt)
		dl:AddText(imgui.ImVec2(x, y - outline), _outline_col, txt)
		dl:AddText(imgui.ImVec2(x, y + outline), _outline_col, txt)
	end
	dl:AddText(imgui.ImVec2(x, y), col_u32, txt)
end

local NOTIFY_CORNERS = nil
local function notify_corners(imgui)
	if NOTIFY_CORNERS ~= nil then return NOTIFY_CORNERS end
	local f = imgui.ImDrawFlags
	if type(f) == 'table' and tonumber(f.RoundCornersAll) then
		NOTIFY_CORNERS = tonumber(f.RoundCornersAll)
	else
		local c = imgui.ImDrawCornerFlags
		NOTIFY_CORNERS = (type(c) == 'table' and tonumber(c.All)) or 15
	end
	return NOTIFY_CORNERS
end

local function overlay_enabled()
	local m = notif_mode()
	return m == 'cards' or m == 'both'
end

function N.push(card)
	if type(card) ~= 'table' or not card.key then return false end
	if not overlay_enabled() then return false end
	local q = N.queue
	for _, c in ipairs(q) do
		if c.key == card.key then
			c.until_ts = card.until_ts or c.until_ts
			if card.text then c.text = card.text end
			if card.title then c.title = card.title end
			if card.label then c.label = card.label end
			if card.done ~= nil then c.done = card.done end
			if card.total ~= nil then c.total = card.total end
			return true
		end
	end
	table.insert(q, 1, card)
	while #q > N.max_queue do table.remove(q) end
	return true
end

function N.remove(key)
	local q = N.queue
	for i, c in ipairs(q) do
		if c.key == key then table.remove(q, i) return true end
	end
	return false
end

function N.clear()
	local q = N.queue
	for i = #q, 1, -1 do q[i] = nil end
	N.expanded = false
end

function N.reset()
	N.expanded = false
end

function N.count() return #N.queue end

function N.cd(key, until_ts, label)
	local end_at = tonumber(until_ts) or 0
	if end_at - os.time() <= 0 then return end
	N.push({
		kind = 'cooldown', tone = 'cd', key = key, nick = '',
		title = label, text = format_remaining(end_at - os.time()), until_ts = end_at,
	})
end

function N.progress(opts)
	if type(opts) ~= 'table' or not opts.key then return false end
	local total = math.max(1, math.floor(tonumber(opts.total) or 1))
	local now = os.time()
	local end_at = tonumber(opts.until_ts) or (now + total)
	if end_at <= now then return false end
	return N.push({
		kind = 'progress',
		tone = tostring(opts.tone or 'info'),
		key = opts.key,
		nick = '',
		icon = type(opts.icon) == 'string' and opts.icon or nil,
		title = to_utf8(tostring(opts.title or 'Выполнение')),
		label = to_utf8(tostring(opts.label or '')),
		done = math.max(0, math.min(total, math.floor(tonumber(opts.done) or 0))),
		total = total,
		indeterminate = opts.indeterminate == true,
		started_at = tonumber(opts.started_at) or now,
		until_ts = end_at,
		text = '',
	}) == true
end

function N.progress_update(key, done, label)
	for _, c in ipairs(N.queue) do
		if c.key == key and c.kind == 'progress' then
			c.done = math.max(0, math.min(c.total or 1, math.floor(tonumber(done) or 0)))
			if label then c.label = to_utf8(tostring(label)) end
			return true
		end
	end
	return false
end

function N.err(text, ttl)
	local body = to_utf8(tostring(text or ''))
	if body == '' then return end
	N.push({
		kind = 'system', tone = 'err', key = 'e|' .. body, nick = '',
		title = to_utf8('Ошибка'), text = body, until_ts = os.time() + (tonumber(ttl) or 6),
	})
end

function N.system(opts)
	if type(opts) ~= 'table' then return end
	local body = to_utf8(tostring(opts.text or ''))
	if body == '' then return end
	local important = opts.important == true
	local tone = opts.tone or (important and 'admin' or 'info')
	local admin = tostring(opts.admin or '')
	N.push({
		kind = 'system',
		tone = tone,
		admin_nick = (tone == 'admin' or important) and admin or nil,
		key = opts.key or ('s|' .. tostring(tonumber(opts.id) or 0)),
		nick = admin,
		title = to_utf8('Системное событие'),
		text = body,
		until_ts = os.time() + (tonumber(opts.ttl) or (important and 12 or 6)),
	})
end

function N.mention(msg, ttl)
	if type(msg) ~= 'table' then return end
	local id = tonumber(msg.id) or 0
	if id <= 0 then return end
	N.push({
		kind = 'mention', key = 'm|' .. tostring(id), nick = tostring(msg.sender or ''),
		text = msg.text, msg = msg, until_ts = os.time() + (tonumber(ttl) or 6),
	})
end

function N.helper(opts)
	if type(opts) ~= 'table' then return end
	local body = to_utf8(tostring(opts.text or ''))
	if body == '' then return end
	local title = to_utf8(tostring(opts.title or 'Arizona Helper'))
	N.push({
		kind = 'helper',
		tone = tostring(opts.tone or 'info'),
		icon = type(opts.icon) == 'string' and opts.icon or nil,
		key = opts.key or ('h|' .. title .. '|' .. body),
		nick = '',
		title = title,
		text = body,
		until_ts = os.time() + (tonumber(opts.ttl) or 6),
	})
	if opts.chat == true then print_chat(body) end
	if opts.sound == true and fn_play_sound then pcall(fn_play_sound) end
end

function N.ok(text, ttl)
	local body = to_utf8(tostring(text or ''))
	if body == '' then return end
	N.push({
		kind = 'helper', tone = 'ok', key = 'k|' .. body, nick = '',
		title = to_utf8('Готово'), text = body, until_ts = os.time() + (tonumber(ttl) or 6),
	})
end

function N.warn(text, ttl)
	local body = to_utf8(tostring(text or ''))
	if body == '' then return end
	N.push({
		kind = 'helper', tone = 'warn', key = 'w|' .. body, nick = '',
		title = to_utf8('Внимание'), text = body, until_ts = os.time() + (tonumber(ttl) or 8),
	})
end

function N.available()
	return ctx().imgui ~= nil
end

function N.toast(text, opts)
	opts = type(opts) == 'table' and opts or {}
	local raw = tostring(text or '')
	if raw == '' then return false end
	if not ctx().imgui then return false end
	local body = to_utf8(clean_text(raw, opts.strip_prefix))
	local title = to_utf8(tostring(opts.title or 'Arizona Helper'))
	N.push({
		kind = 'helper',
		tone = tostring(opts.tone or 'info'),
		icon = type(opts.icon) == 'string' and opts.icon or nil,
		key = opts.key or ('h|' .. title .. '|' .. body),
		nick = '', title = title, text = body,
		until_ts = os.time() + math.max(2, math.floor(tonumber(opts.ttl) or 6)),
	})
	if opts.sound == true then play_sound() end
	if opts.chat ~= false then chat_line(raw) end
	return true
end

function N.notify(key, msg, color)
	local s = ctx().settings
	local n = s and s.notifications
	if type(n) == 'table' and n[key] == false then return false end
	local raw = tostring(msg or '')
	if raw == '' then return false end
	chat_line(raw, color, true)
	if not ctx().imgui then return true end
	local meta = KEY_META[key] or {}
	local body = to_utf8(clean_text(raw, true))
	if body == '' then return true end
	local title = to_utf8(meta.title or 'Arizona Helper')
	N.push({
		kind = 'helper',
		tone = meta.tone or 'info',
		icon = meta.icon,
		key = 'n|' .. tostring(key) .. '|' .. body,
		nick = '', title = title, text = body,
		until_ts = os.time() + math.max(2, math.floor(tonumber(meta.ttl) or 6)),
	})
	return true
end

local function cef_raw(ntype, title, text, time)
	if fn_cef then
		local ok = pcall(fn_cef, ntype, title, text, time)
		return ok
	end
	if type(raknetNewBitStream) ~= 'function' then return false end
	local function esc(s)
		s = tostring(s or '')
		return s:gsub('\\', '\\\\'):gsub('"', '\\"'):gsub('\n', '\\n'):gsub('\r', '\\r'):gsub('\t', '\\t')
	end
	local str = ('window.executeEvent("event.notify.initialize", "[\\"%s\\", \\"%s\\", \\"%s\\", \\"%s\\"]");'):format(
		esc(ntype), esc(title), esc(text), tostring(time))
	return (pcall(function()
		local bs = raknetNewBitStream()
		raknetBitStreamWriteInt8(bs, 17)
		raknetBitStreamWriteInt32(bs, 0)
		raknetBitStreamWriteInt16(bs, #str)
		raknetBitStreamWriteInt8(bs, 1)
		raknetBitStreamEncodeString(bs, str)
		raknetEmulPacketReceiveBitStream(220, bs)
		raknetDeleteBitStream(bs)
	end))
end

function N.cef(ntype, title, text, time)
	local body = clean_text(tostring(text or ''))
	if body == '' then return false end
	if not ctx().imgui then return cef_raw(ntype, title, text, time) end
	local ms = tonumber(time) or 0
	local head = to_utf8(tostring(title or 'Arizona Helper'))
	N.push({
		kind = 'helper',
		tone = CEF_TONES[tostring(ntype)] or 'info',
		key = 'c|' .. head .. '|' .. body,
		nick = '', title = head, text = to_utf8(body),
		until_ts = os.time() + math.max(2, math.floor(ms > 0 and (ms / 1000) or 6)),
	})
	return true
end

local function notify_wrap(imgui, text, max_w)
	local lines = {}
	for raw in tostring(text or ''):gmatch('[^\n]+') do
		local cur = ''
		for word in raw:gmatch('%S+') do
			local test = (cur == '') and word or (cur .. ' ' .. word)
			if imgui.CalcTextSize(test).x <= max_w then
				cur = test
			else
				if cur ~= '' then lines[#lines + 1] = cur; cur = '' end
				while #word > 1 and imgui.CalcTextSize(word).x > max_w do
					local lo, hi = 1, #word
					while lo < hi do
						local mid = math.floor((lo + hi + 1) / 2)
						if imgui.CalcTextSize(word:sub(1, mid)).x <= max_w then lo = mid else hi = mid - 1 end
					end
					local cut = lo
					while cut > 1 do
						local b = word:byte(cut + 1)
						if not b or b < 0x80 or b >= 0xC0 then break end
						cut = cut - 1
					end
					lines[#lines + 1] = word:sub(1, cut)
					word = word:sub(cut + 1)
				end
				cur = word
			end
		end
		if cur ~= '' then lines[#lines + 1] = cur end
	end
	if #lines == 0 then lines[1] = '' end
	if #lines > 3 then
		local last = lines[3]
		while #last > 1 and imgui.CalcTextSize(last .. '...').x > max_w do last = last:sub(1, #last - 1) end
		lines = { lines[1], lines[2], last .. '...' }
	end
	return lines
end

function N.layout(imgui, dpi, cards, limit, show_more)
	local st = imgui.GetStyle()
	local pad, av_d, card_w = 8 * dpi, 30 * dpi, N.card_w * dpi
	local spacing_y = st.ItemSpacing.y
	local gap = 6 * dpi + spacing_y
	local line_h = imgui.GetTextLineHeight()
	local inner_w = card_w - pad * 2 - av_d - 6 * dpi
	local items, total = {}, 0
	local n = math.min(#cards, limit)
	for i = 1, n do
		local card = cards[i]
		local lines = notify_wrap(imgui, card.text, inner_w)
		local has_bottom = (card.kind == 'mention') or (card.msg ~= nil)
		local bar_h = (card.kind == 'progress') and (14 * dpi) or 0
		local h = pad * 2 + line_h + 2 * dpi + #lines * line_h + 4 * dpi + (has_bottom and 22 * dpi or 0) + bar_h
		items[#items + 1] = { card = card, lines = lines, has_bottom = has_bottom, h = h }
		total = total + h + gap
	end
	local more_h = 0
	if show_more then
		more_h = pad * 2 + line_h
		total = total + more_h + gap
	end
	return {
		items = items, total = total, card_w = card_w, pad = pad, gap = gap,
		spacing_y = spacing_y, line_h = line_h, av_d = av_d, more_h = more_h,
		rest = #cards - n,
	}
end

local TONE_RGB = {
	info    = { dark = { 0.42, 0.70, 1.00 }, light = { 0.09, 0.42, 0.78 } },
	ok      = { dark = { 0.36, 0.86, 0.52 }, light = { 0.04, 0.47, 0.22 } },
	warn    = { dark = { 1.00, 0.80, 0.26 }, light = { 0.62, 0.42, 0.00 } },
	err     = { dark = { 1.00, 0.44, 0.44 }, light = { 0.76, 0.10, 0.10 } },
	admin   = { dark = { 0.80, 0.58, 1.00 }, light = { 0.44, 0.18, 0.70 } },
	cd      = { dark = { 1.00, 0.64, 0.22 }, light = { 0.66, 0.34, 0.00 } },
	mention = { dark = { 0.46, 0.82, 1.00 }, light = { 0.06, 0.44, 0.80 } },
}

local TONE_GLYPH = {
	info = 'BELL', ok = 'CIRCLE_CHECK', warn = 'TRIANGLE_EXCLAMATION',
	err = 'CIRCLE_XMARK', admin = 'USER_SHIELD', cd = 'CLOCK', mention = 'AT',
}

function N.render_card(item, imgui, fa, dpi, actions, geo)
	if type(item) ~= 'table' or type(item.card) ~= 'table' then return end
	local dl = imgui.GetWindowDrawList()
	if not dl then return end
	local card = item.card
	local function queue(fn)
		if type(actions) == 'table' then actions[#actions + 1] = fn else pcall(fn) end
	end
	local light = ((ctx().settings or {}).ui or {}).theme == 2
	local tone = card.tone
	if tone == nil then
		if card.kind == 'cooldown' then tone = 'cd'
		elseif card.kind == 'mention' then tone = 'mention'
		else tone = 'info' end
	end
	local pal = TONE_RGB[tone] or TONE_RGB.info
	local rgb = light and pal.light or pal.dark
	local accent = imgui.ImVec4(rgb[1], rgb[2], rgb[3], 1)
	local bg, text_main, btn_text, btn_hover, btn_active, border
	if light then
		text_main  = imgui.ImVec4(0.13, 0.13, 0.16, 1)
		btn_text   = imgui.ImVec4(0.30, 0.30, 0.34, 1)
		btn_hover  = imgui.ImVec4(0.10, 0.10, 0.12, 0.10)
		btn_active = imgui.ImVec4(0.10, 0.10, 0.12, 0.18)
		border     = imgui.ImVec4(rgb[1], rgb[2], rgb[3], 0.35)
		if tone == 'cd' or tone == 'warn' then bg = imgui.ImVec4(1.00, 0.97, 0.88, 0.98)
		elseif tone == 'ok' then bg = imgui.ImVec4(0.91, 0.98, 0.93, 0.98)
		elseif tone == 'err' then bg = imgui.ImVec4(1.00, 0.93, 0.93, 0.98)
		elseif tone == 'admin' then bg = imgui.ImVec4(0.97, 0.94, 1.00, 0.98)
		elseif tone == 'mention' then bg = imgui.ImVec4(0.95, 0.98, 1.00, 0.98)
		else bg = imgui.ImVec4(0.96, 0.97, 0.99, 0.98) end
	else
		text_main  = imgui.ImVec4(0.92, 0.93, 0.95, 1)
		btn_text   = imgui.ImVec4(0.75, 0.77, 0.80, 1)
		btn_hover  = imgui.ImVec4(1, 1, 1, 0.10)
		btn_active = imgui.ImVec4(1, 1, 1, 0.18)
		border     = imgui.ImVec4(rgb[1], rgb[2], rgb[3], 0.32)
		if tone == 'cd' or tone == 'warn' then bg = imgui.ImVec4(0.26, 0.21, 0.09, 0.97)
		elseif tone == 'ok' then bg = imgui.ImVec4(0.10, 0.25, 0.15, 0.97)
		elseif tone == 'err' then bg = imgui.ImVec4(0.30, 0.11, 0.11, 0.97)
		elseif tone == 'admin' then bg = imgui.ImVec4(0.20, 0.14, 0.30, 0.97)
		elseif tone == 'mention' then bg = imgui.ImVec4(0.10, 0.15, 0.22, 0.97)
		else bg = imgui.ImVec4(0.13, 0.14, 0.17, 0.97) end
	end
	local pad, card_w, line_h, av_d = geo.pad, geo.card_w, geo.line_h, geo.av_d
	local btn_s = 18 * dpi
	local rounding = 10 * dpi
	local corners = notify_corners(imgui)
	local thick = math.max(1, dpi)
	local p0 = imgui.GetCursorScreenPos()
	local h = item.h
	local lines = item.lines
	local has_bottom = item.has_bottom
	local sender = tostring(card.nick or '')

	dl:AddRectFilled(imgui.ImVec2(p0.x, p0.y), imgui.ImVec2(p0.x + card_w, p0.y + h), imgui.GetColorU32Vec4(bg), rounding, corners)
	dl:AddRect(imgui.ImVec2(p0.x + thick, p0.y + thick), imgui.ImVec2(p0.x + card_w - thick, p0.y + h - thick), imgui.GetColorU32Vec4(border), rounding, corners, thick)

	dl:AddRectFilled(
		imgui.ImVec2(p0.x + thick, p0.y + rounding),
		imgui.ImVec2(p0.x + thick + 3 * dpi, p0.y + h - rounding),
		imgui.GetColorU32Vec4(accent), 2 * dpi)

	local head_src = (tone == 'admin') and tostring(card.admin_nick or sender) or sender
	local is_person = (tone == 'mention' or tone == 'admin') and head_src ~= ''
	local am, ai, ab, af, ao = resolve_avatar(head_src, card.msg)
	local av_bg, av_fg, av_ring, av_outline
	if is_person then
		av_bg = ab and imgui.ImVec4(ab[1] / 255, ab[2] / 255, ab[3] / 255, 1) or accent
		av_fg = af and imgui.ImVec4(af[1] / 255, af[2] / 255, af[3] / 255, 1) or imgui.ImVec4(1, 1, 1, 1)
		av_ring = imgui.ImVec4(accent.x, accent.y, accent.z, 0.65)
		av_outline = ao
	else
		local t = light and 0.16 or 0.22
		av_bg = imgui.ImVec4(
			bg.x + (accent.x - bg.x) * t,
			bg.y + (accent.y - bg.y) * t,
			bg.z + (accent.z - bg.z) * t, 1)
		av_fg = accent
		av_ring = imgui.ImVec4(accent.x, accent.y, accent.z, light and 0.45 or 0.55)
		av_outline = 0
	end
	local glyph
	if is_person then
		local ini = head_src:sub(1, 2)
		if type(string.rupper) == 'function' then ini = ini:rupper() else ini = ini:upper() end
		glyph = (am == 'icon' and ai and ICON_CACHE[ai] ~= false and (fa[ai] or nil)) or to_utf8(ini)
	end
	if (not glyph or glyph == '') and type(card.icon) == 'string' then
		glyph = fa[card.icon] or nil
	end
	if not glyph or glyph == '' then
		glyph = fa[TONE_GLYPH[tone] or 'BELL'] or fa.BELL or '*'
	end
	local av_cx = p0.x + pad + av_d * 0.5
	local av_cy = p0.y + pad + av_d * 0.5
	dl:AddCircleFilled(imgui.ImVec2(av_cx, av_cy), av_d * 0.5, imgui.GetColorU32Vec4(av_bg), 24)
	dl:AddCircle(imgui.ImVec2(av_cx, av_cy), av_d * 0.5, imgui.GetColorU32Vec4(av_ring), 24, math.max(1, dpi))
	local gw = imgui.CalcTextSize(glyph).x
	draw_glyph_outlined(imgui, dl, av_cx - gw * 0.5, av_cy - line_h * 0.5, glyph, imgui.GetColorU32Vec4(av_fg), av_outline)

	local tx = p0.x + pad + av_d + 6 * dpi
	local ty = p0.y + pad
	local btn_row_w = ((tone == 'mention' and sender ~= '') and (btn_s + 2 * dpi) or 0) + btn_s
	local head_w = card_w - (tx - p0.x) - pad - btn_row_w - 2 * dpi
	local header
	if tone == 'admin' then
		header = to_utf8('Администратор ') .. to_utf8(head_src)
	elseif tone == 'mention' then
		header = (is_admin_nick(sender) and ((fa.STAR or '') .. ' ') or '') .. to_utf8(sender)
	else
		header = to_utf8(tostring(card.title or card.kind or ''))
	end
	imgui.SetCursorScreenPos(imgui.ImVec2(tx, ty))
	if tone == 'mention' and sender ~= '' then
		local clear = imgui.ImVec4(0, 0, 0, 0)
		imgui.PushStyleColor(imgui.Col.Text, accent)
		imgui.PushStyleColor(imgui.Col.Header, clear)
		imgui.PushStyleColor(imgui.Col.HeaderHovered, btn_hover)
		imgui.PushStyleColor(imgui.Col.HeaderActive, btn_active)
		if imgui.Selectable(header .. '##nh_' .. tostring(card.key), false, 0, imgui.ImVec2(head_w, line_h)) then
			local who, msg = sender, card.msg
			queue(function()
				open_chat()
				open_profile(who, msg)
			end)
		end
		imgui.PopStyleColor(4)
	else
		imgui.TextColored(accent, '%s', header)
	end

	local bx = p0.x + card_w - pad - btn_s
	local by = p0.y + pad - 1 * dpi
	local function edge_btn(label, id, fn)
		local clear = imgui.ImVec4(0, 0, 0, 0)
		imgui.SetCursorScreenPos(imgui.ImVec2(bx, by))
		imgui.PushStyleColor(imgui.Col.Button, clear)
		imgui.PushStyleColor(imgui.Col.ButtonHovered, btn_hover)
		imgui.PushStyleColor(imgui.Col.ButtonActive, btn_active)
		imgui.PushStyleColor(imgui.Col.Text, btn_text)
		local clicked = imgui.Button(label .. '##' .. id .. '_' .. tostring(card.key), imgui.ImVec2(btn_s, btn_s))
		imgui.PopStyleColor(4)
		if clicked then queue(fn) end
		bx = bx - btn_s - 2 * dpi
	end
	edge_btn((fa.XMARK or 'x'), 'close', function() N.remove(card.key) end)
	if tone == 'mention' and sender ~= '' then
		edge_btn('@', 'mention', function() insert_mention(sender) end)
	end

	ty = ty + line_h + 2 * dpi
	for _, ln in ipairs(lines) do
		imgui.SetCursorScreenPos(imgui.ImVec2(tx, ty))
		imgui.TextColored(text_main, '%s', ln)
		ty = ty + line_h
	end

	if card.kind == 'progress' then
		local bar_y = ty + 2 * dpi
		local bar_w = card_w - (tx - p0.x) - pad
		local bar_h = 8 * dpi
		dl:AddRectFilled(imgui.ImVec2(tx, bar_y), imgui.ImVec2(tx + bar_w, bar_y + bar_h),
			imgui.GetColorU32Vec4(imgui.ImVec4(text_main.x, text_main.y, text_main.z, 0.14)), bar_h * 0.5)
		if card.indeterminate then
			local seg_w = math.max(bar_h, bar_w * 0.30)
			local phase = (os.clock() % 1.4) / 1.4
			local k = (phase < 0.5) and (phase * 2) or (2 - phase * 2)
			local sx = tx + (bar_w - seg_w) * k
			dl:AddRectFilled(imgui.ImVec2(sx, bar_y), imgui.ImVec2(sx + seg_w, bar_y + bar_h),
				imgui.GetColorU32Vec4(accent), bar_h * 0.5)
		else
			local total = math.max(1, tonumber(card.total) or 1)
			local done = math.max(0, math.min(total, tonumber(card.done) or 0))
			local frac = done / total
			if frac > 0 then
				dl:AddRectFilled(imgui.ImVec2(tx, bar_y), imgui.ImVec2(tx + math.max(bar_h, bar_w * frac), bar_y + bar_h),
					imgui.GetColorU32Vec4(accent), bar_h * 0.5)
			end
		end
		ty = bar_y + bar_h + 4 * dpi
	end

	if has_bottom then
		ty = ty + 4 * dpi
		imgui.SetCursorScreenPos(imgui.ImVec2(tx, ty))
		local function small_btn(label, id, fn)
			local clear = imgui.ImVec4(0, 0, 0, 0)
			imgui.PushStyleColor(imgui.Col.Button, clear)
			imgui.PushStyleColor(imgui.Col.ButtonHovered, btn_hover)
			imgui.PushStyleColor(imgui.Col.ButtonActive, btn_active)
			imgui.PushStyleColor(imgui.Col.Text, btn_text)
			local clicked = imgui.SmallButton(label .. '##' .. id .. '_' .. tostring(card.key))
			imgui.PopStyleColor(4)
			if clicked then queue(fn) end
			imgui.SameLine(0, 4 * dpi)
		end
		if card.kind == 'mention' then
			small_btn((fa.ARROW_RIGHT or '>') .. ' ' .. to_utf8('Открыть мессенджер'), 'open', function()
				N.remove(card.key)
				defer(0, open_chat)
			end)
		end
		if card.msg then
			local msg = card.msg
			small_btn((fa.FLAG or '!'), 'report', function() report_message(msg) end)
		end
		if tone == 'mention' and sender ~= '' then
			local left = mute_left(sender)
			if left > 0 then
				local left_txt = format_remaining(left)
				imgui.SetCursorScreenPos(imgui.ImVec2(p0.x + card_w - pad - imgui.CalcTextSize(left_txt).x, ty))
				imgui.TextColored(accent, '%s', left_txt)
			end
		end
	end

	imgui.SetCursorScreenPos(imgui.ImVec2(p0.x, p0.y))
	imgui.Dummy(imgui.ImVec2(card_w, h + geo.gap - geo.spacing_y))
end

function N.render_more(rest, imgui, fa, dpi, actions, geo)
	local dl = imgui.GetWindowDrawList()
	if not dl or type(geo) ~= 'table' then return end
	local function queue(fn)
		if type(actions) == 'table' then actions[#actions + 1] = fn else pcall(fn) end
	end
	local light = ((ctx().settings or {}).ui or {}).theme == 2
	local pad, card_w, h = geo.pad, geo.card_w, geo.more_h
	local corners = notify_corners(imgui)
	local thick = math.max(1, dpi)
	local p0 = imgui.GetCursorScreenPos()
	local bg = light and imgui.ImVec4(0.94, 0.95, 0.97, 0.96) or imgui.ImVec4(0.13, 0.14, 0.17, 0.95)
	local fg = light and imgui.ImVec4(0.25, 0.27, 0.30, 1) or imgui.ImVec4(0.78, 0.80, 0.84, 1)
	local border = light and imgui.ImVec4(0, 0, 0, 0.22) or imgui.ImVec4(1, 1, 1, 0.20)
	dl:AddRectFilled(imgui.ImVec2(p0.x, p0.y), imgui.ImVec2(p0.x + card_w, p0.y + h), imgui.GetColorU32Vec4(bg), 10 * dpi, corners)
	dl:AddRect(imgui.ImVec2(p0.x + thick, p0.y + thick), imgui.ImVec2(p0.x + card_w - thick, p0.y + h - thick), imgui.GetColorU32Vec4(border), 10 * dpi, corners, thick)
	imgui.SetCursorScreenPos(imgui.ImVec2(p0.x + pad, p0.y + pad))
	imgui.TextColored(fg, '%s', rest > 0 and (to_utf8('Ещё: ') .. tostring(rest)) or to_utf8('Показаны все'))
	local function btn(text, id, fn, x)
		local bw = imgui.CalcTextSize(text).x + 12 * dpi
		imgui.SetCursorScreenPos(imgui.ImVec2(x - bw, p0.y + pad - 2 * dpi))
		imgui.PushStyleColor(imgui.Col.Button, imgui.ImVec4(0, 0, 0, 0))
		imgui.PushStyleColor(imgui.Col.ButtonHovered, light and imgui.ImVec4(0, 0, 0, 0.08) or imgui.ImVec4(1, 1, 1, 0.10))
		imgui.PushStyleColor(imgui.Col.ButtonActive, light and imgui.ImVec4(0, 0, 0, 0.14) or imgui.ImVec4(1, 1, 1, 0.16))
		imgui.PushStyleColor(imgui.Col.Text, fg)
		if imgui.SmallButton(text .. '##' .. id) then queue(fn) end
		imgui.PopStyleColor(4)
		return x - bw - 6 * dpi
	end
	local x = p0.x + card_w - pad
	x = btn(N.expanded and to_utf8('Свернуть') or to_utf8('Развернуть'), 'ahm_notify_expand', function()
		N.expanded = not N.expanded
	end, x)
	if N.expanded then
		btn(to_utf8('Закрыть все'), 'ahm_notify_clear', function() N.clear() end, x)
	end
	imgui.SetCursorScreenPos(imgui.ImVec2(p0.x, p0.y))
	imgui.Dummy(imgui.ImVec2(card_w, h + geo.gap - geo.spacing_y))
end

local function ui_busy(imgui)
	local c = ctx()
	if type(c.is_busy) == 'function' then
		local ok, r = pcall(c.is_busy)
		if ok and r == true then return true end
	end
	local PF = imgui and imgui.PopupFlags
	if type(PF) == 'table' then
		local mask = tonumber(PF.AnyPopup) or ((tonumber(PF.AnyPopupId) or 0) + tonumber(PF.AnyPopupLevel or 0))
		if mask > 0 then
			local ok, r = pcall(imgui.IsPopupOpen, '', mask)
			if ok then return r == true end
		end
	end
	return false
end

local function overlay_condition()
	if not overlay_enabled() then return false end
	if type(isSampAvailable) == 'function' and not isSampAvailable() then return false end
	if #N.queue == 0 then return false end
	if ui_busy(ctx().imgui) then return false end
	return true
end

local function overlay_render(player)
	render_flag(true)
	local imgui = ctx().imgui
	if not imgui then render_flag(false) return end
	local fa = fa_proxy(ctx().fa)
	local dpi = (ctx().settings and ctx().settings.ui and tonumber(ctx().settings.ui.dpi)) or 1.0
	local now = os.time()
	local q = N.queue
	local i = 1
	while i <= #q do
		local c = q[i]
		if c.kind == 'progress' then
			local left = (c.until_ts or 0) - now
			if left <= 0 then
				table.remove(q, i)
			else
				local parts = {}
				if c.label and c.label ~= '' then parts[#parts + 1] = c.label end
				if not c.indeterminate then
					local total = math.max(1, tonumber(c.total) or 1)
					local done = math.max(0, math.min(total, tonumber(c.done) or 0))
					parts[#parts + 1] = done .. ' / ' .. total
				end
				parts[#parts + 1] = left .. ' с'
				c.text = table.concat(parts, '  ·  ')
				i = i + 1
			end
		elseif c.kind == 'cooldown' then
			local left = (c.until_ts or 0) - now
			if left <= 0 then
				table.remove(q, i)
			else
				c.text = format_remaining(left)
				i = i + 1
			end
		elseif c.until_ts and c.until_ts <= now then
			table.remove(q, i)
		else
			i = i + 1
		end
	end
	if #q == 0 then render_flag(false) return end

	if ui_busy(imgui) then render_flag(false) return end

	local cursor_on = cursor_active()

	local ok_io, io = pcall(imgui.GetIO)
	if not ok_io or not io then render_flag(false) return end
	local ds = io.DisplaySize
	local st = imgui.GetStyle()
	local margin = N.margin * dpi
	if #q <= N.limit_collapsed then N.expanded = false end
	local limit = N.expanded and N.limit_expanded or N.limit_collapsed
	local show_more = (#q > limit) or N.expanded
	local ok_geo, geo = pcall(N.layout, imgui, dpi, q, limit, show_more)
	if not ok_geo or type(geo) ~= 'table' then render_flag(false) return end
	local wpad = st.WindowPadding
	local win_w = geo.card_w + wpad.x * 2
	local win_h = geo.total + wpad.y * 2
	imgui.SetNextWindowPos(imgui.ImVec2(ds.x - win_w - margin, margin), imgui.Cond.Always)
	imgui.SetNextWindowSize(imgui.ImVec2(win_w, win_h), imgui.Cond.Always)
	imgui.PushStyleColor(imgui.Col.WindowBg, imgui.ImVec4(0, 0, 0, 0))
	imgui.PushStyleColor(imgui.Col.Border, imgui.ImVec4(0, 0, 0, 0))
	local F = imgui.WindowFlags
	local ov_flags = F.NoTitleBar + F.NoResize + F.NoScrollbar + F.NoScrollWithMouse + F.NoSavedSettings + F.NoFocusOnAppearing + F.NoBringToFrontOnFocus + F.NoNavInputs + F.NoCollapse
	if not cursor_on then
		if F.NoInputs then ov_flags = ov_flags + F.NoInputs
		elseif F.NoMouseInputs then ov_flags = ov_flags + F.NoMouseInputs end
	end
	imgui.Begin('##ahm_notify_overlay', nil, ov_flags)
	local actions, broken = {}, {}
	for _, item in ipairs(geo.items) do
		local ok_card, err_card = pcall(N.render_card, item, imgui, fa, dpi, actions, geo)
		if not ok_card then
			broken[#broken + 1] = item.card.key
			print('Ошибка карточки уведомления: ' .. tostring(err_card))
		end
	end
	if show_more then
		local ok_more, err_more = pcall(N.render_more, geo.rest, imgui, fa, dpi, actions, geo)
		if not ok_more then print('Ошибка блока уведомлений: ' .. tostring(err_more)) end
	end
	imgui.End()
	imgui.PopStyleColor(2)
	for _, key in ipairs(broken) do N.remove(key) end
	for _, fn in ipairs(actions) do pcall(fn) end
	render_flag(false)
end

function N.should_render()
	local ok, r = pcall(overlay_condition)
	return ok and r == true
end

function N.render_overlay(player)
	local ok, err = pcall(overlay_render, player)
	render_flag(false)
	if not ok then
		N._err_n = (N._err_n or 0) + 1
		if N._err_n <= 3 then print('[notify] overlay: ' .. tostring(err)) end
	end
end

function N.init(opts)
	N.ctx = opts or {}
	local c = N.ctx

	to_utf8 = (type(c.to_utf8) == 'function') and c.to_utf8 or own_to_utf8
	fn_format_remaining = (type(c.format_remaining) == 'function') and c.format_remaining or nil
	fn_avatar = (type(c.avatar) == 'function') and c.avatar or nil
	fn_is_admin_nick = (type(c.is_admin_nick) == 'function') and c.is_admin_nick or nil
	fn_mute_left = (type(c.mute_left) == 'function') and c.mute_left or nil
	fn_open_chat = (type(c.open_chat) == 'function') and c.open_chat or nil
	fn_open_profile = (type(c.open_profile) == 'function') and c.open_profile or nil
	fn_insert_mention = (type(c.insert_mention) == 'function') and c.insert_mention or nil
	fn_report_message = (type(c.report_message) == 'function') and c.report_message or nil
	fn_print_chat = (type(c.print_chat) == 'function') and c.print_chat or nil
	fn_cef = (type(c.cef) == 'function') and c.cef or nil
	fn_render_flag = (type(c.render_flag) == 'function') and c.render_flag or nil
	fn_cursor_active = (type(c.cursor_active) == 'function') and c.cursor_active or nil
	fn_play_sound = (type(c.play_sound) == 'function') and c.play_sound or nil

	if type(c.max_queue) == 'number' then N.max_queue = math.max(1, math.floor(c.max_queue)) end
	if type(c.card_w) == 'number' then N.card_w = c.card_w end
	if type(c.margin) == 'number' then N.margin = c.margin end

	_u8_decode_fn = nil
	_outline_col = nil
	NOTIFY_CORNERS = nil
	_fa_src, _fa_px = nil, nil
	ICON_CACHE = {}
	SU8_CACHE, SU8_CACHE_N = {}, 0
	FMT_CACHE, FMT_N = {}, 0
	N._err_n = 0

	start_tasks()
	return N
end

return N