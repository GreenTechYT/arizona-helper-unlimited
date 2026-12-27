-- LIB_VERSION: 1.0
local N = {}
N.ctx = nil

local S = nil
local UI = {}
local SEEDS = nil
local CORNERS = nil
local CONF = nil
local FW = nil
local FW_FIN = nil
local DAY_KEY = nil
local GREET_PENDING = nil
local ACTIVE_AT, ACTIVE_VAL = nil, false

local CELEB = { at = nil, year = nil, hol = nil, live = false, len = 0 }
local NY_MUSIC_STREAM = nil

local WIND = { t = nil, pos = 0, vel = 1 }
local WIND_PERIOD = 240.0
local WIND_K = 3.2
local FW_LIFE = 1.9

local DEFAULTS = {
	mode = 'auto', garland = true, snow = true, logo = true,
	snow_mode = 'medium', leds = 20, led_hz = 0.35, led_size = 2.5, led_pattern = 'wave',
}

local SNOW = {
	light = {
		div = 30000, cap = 44, speed = 0.50, wind = 0.35, drift = 0.010,
		alpha = 0.30, alpha_light = 0.24, size = 0.90, streak = 0, streak_len = 1.0, haze = 0,
	},
	medium = {
		div = 13000, cap = 96, speed = 1.00, wind = 1.00, drift = 0.035,
		alpha = 0.38, alpha_light = 0.30, size = 1.00, streak = 0, streak_len = 1.0, haze = 0,
	},
	blizzard = {
		div = 2400, cap = 210, speed = 2.20, wind = 0.85, drift = 0.260,
		alpha = 0.40, alpha_light = 0.30, size = 1.05, streak = 1, streak_len = 1.60, haze = 0.030,
	},
}

local PAL_DARK = {
	{1.00, 0.32, 0.32}, {1.00, 0.80, 0.26}, {0.36, 0.90, 0.46},
	{0.42, 0.80, 1.00}, {0.86, 0.52, 1.00},
}
local PAL_LIGHT = {
	{0.76, 0.10, 0.10}, {0.66, 0.44, 0.00}, {0.04, 0.46, 0.19},
	{0.07, 0.40, 0.74}, {0.46, 0.16, 0.66},
}
local FEST_NY = {
	{1.00, 0.30, 0.34}, {1.00, 0.82, 0.26}, {0.36, 0.90, 0.48},
	{0.42, 0.80, 1.00}, {0.88, 0.52, 1.00}, {1.00, 0.96, 0.86},
}
local FEST_XMAS = {
	{0.92, 0.22, 0.24}, {0.20, 0.72, 0.36}, {1.00, 0.84, 0.34},
	{0.96, 0.96, 0.98}, {0.72, 0.14, 0.18}, {0.80, 0.88, 0.94},
}

local HOLIDAYS = {
	{
		id = 'ny', month = 1, day = 1,
		count = 'До Нового %d года',
		title = 'С НОВЫМ %d ГОДОМ!',
		sub = 'Пусть он будет добрым. Спасибо, что вы с нами.',
		sub_live = 'Новый год наступил. Спасибо, что вы с нами.',
		stamp = '00:00 · 1 января',
		toast = 'С Новым %d годом! Спасибо, что вы с нами.',
		toast_title = 'С Новым годом',
		icons = { 'CHAMPAGNE_GLASSES', 'SNOWFLAKE', 'GIFTS' },
		pal = FEST_NY,
	},
	{
		id = 'xmas25', month = 12, day = 25,
		count = 'До Рождества',
		title = 'С РОЖДЕСТВОМ!',
		sub = 'Светлого праздника, тепла и добра.',
		sub_live = 'Рождество наступило. Тепла и добра вам.',
		stamp = '00:00 · 25 декабря',
		toast = 'С Рождеством! Светлого праздника и тепла в доме.',
		toast_title = 'С Рождеством',
		icons = { 'TREE', 'GIFT', 'STAR' },
		pal = FEST_XMAS,
	},
	{
		id = 'xmas7', month = 1, day = 7,
		count = 'До Рождества',
		title = 'С РОЖДЕСТВОМ!',
		sub = 'Светлого праздника, тепла и добра.',
		sub_live = 'Рождество наступило. Тепла и добра вам.',
		stamp = '00:00 · 7 января',
		toast = 'С Рождеством! Светлого праздника и тепла в доме.',
		toast_title = 'С Рождеством',
		icons = { 'TREE', 'GIFT', 'STAR' },
		pal = FEST_XMAS,
	},
}

local SEG_MAP = {
	[0] = 'abcdef', [1] = 'bc',     [2] = 'abged',  [3] = 'abgcd', [4] = 'fgbc',
	[5] = 'afgcd',  [6] = 'afgecd', [7] = 'abc',    [8] = 'abcdefg', [9] = 'abcdfg',
}

local function ctx() return N.ctx or {} end
local function im() return ctx().imgui end
local function fa() return ctx().fa or {} end
local function ST()
	local c = N.ctx or {}
	if type(c.get_settings) == 'function' then
		local ok, t = pcall(c.get_settings)
		if ok and type(t) == 'table' then return t end
	end
	if type(c.settings) == 'table' then return c.settings end
	return S
end
local function su8(v)
	local f = ctx().su8
	if type(f) == 'function' then
		local ok, r = pcall(f, v)
		if ok and type(r) == 'string' then return r end
	end
	return tostring(v or '')
end
local function save()
	local f = ctx().save_settings
	if type(f) == 'function' then pcall(f) end
end
local function logo_dirty()
	local f = ctx().logo_dirty
	if type(f) == 'function' then pcall(f) end
end
local function toast(text, opts)
	local f = ctx().toast
	if type(f) == 'function' then pcall(f, text, opts) end
end
local function dpi()
	local s = ST()
	return tonumber(s and s.ui and s.ui.dpi) or 1
end
local function light()
	local s = ST()
	return (s and s.ui and s.ui.theme) == 2
end
local function ny()
	local s = ST()
	return (s and s.ny) or {}
end
local function screen()
	local f = ctx().screen
	if type(f) == 'function' then
		local ok, w, h = pcall(f)
		if ok and tonumber(w) and tonumber(h) then return tonumber(w), tonumber(h) end
	end
	return tonumber(_G.sizeX) or 1280, tonumber(_G.sizeY) or 720
end

local function sound_enabled()
	local s = ST()
	return (s and s.sound and s.sound.enabled) ~= false
end

local function sound_volume()
	local s = ST()
	local v = tonumber(s and s.sound and s.sound.volume)
	return (v ~= nil and v >= 0 and v <= 100) and v or 100
end

local function ny_music_enabled()
	local c = ny()
	return c.ny_music ~= false
end

local function ny_music_path()
	local c = N.ctx or {}
	if type(c.ny_music_path) == 'function' then
		local ok, r = pcall(c.ny_music_path)
		if ok and type(r) == 'string' then return r end
	elseif type(c.ny_music_path) == 'string' then
		return c.ny_music_path
	end
	return ''
end

local function start_ny_music()
	if NY_MUSIC_STREAM then return end
	if not sound_enabled() then return end
	if not ny_music_enabled() then return end
	local path = ny_music_path()
	if path == '' then return end
	if type(doesFileExist) ~= 'function' or not doesFileExist(path) then return end
	if type(loadAudioStream) ~= 'function' then return end
	local stream = loadAudioStream(path)
	if not stream then return end
	NY_MUSIC_STREAM = stream
	local vol = sound_volume() / 100
	if type(setAudioStreamVolume) == 'function' then
		pcall(setAudioStreamVolume, stream, vol)
	end
	if type(setAudioStreamPosition) == 'function' then
		pcall(setAudioStreamPosition, stream, 0)
	end
	pcall(setAudioStreamState, stream, 1)
end

local function stop_ny_music()
	if not NY_MUSIC_STREAM then return end
	local stream = NY_MUSIC_STREAM
	NY_MUSIC_STREAM = nil
	pcall(setAudioStreamState, stream, 0)
	pcall(removeAudioStream, stream)
end

function N.stop_music()
	stop_ny_music()
end

local function hol_by_id(id)
	for _, h in ipairs(HOLIDAYS) do if h.id == id then return h end end
	return HOLIDAYS[1]
end

local function today_hol()
	local t = os.date('*t')
	for _, h in ipairs(HOLIDAYS) do
		if h.month == t.month and h.day == t.day then return h, t.year end
	end
	return nil, t.year
end

local function next_hol()
	local now = os.time()
	local t = os.date('*t')
	local best, best_ts, best_year
	for _, h in ipairs(HOLIDAYS) do
		local y = t.year
		local ts = os.time({ year = y, month = h.month, day = h.day, hour = 0, min = 0, sec = 0 })
		if ts <= now then
			y = y + 1
			ts = os.time({ year = y, month = h.month, day = h.day, hour = 0, min = 0, sec = 0 })
		end
		if not best_ts or ts < best_ts then best, best_ts, best_year = h, ts, y end
	end
	return best, math.max(0, best_ts - now), best_year
end

local function greeted_tbl()
	local s = ST()
	if type(s) ~= 'table' then return nil end
	s.ny = s.ny or {}
	if type(s.ny.greeted) ~= 'table' then s.ny.greeted = {} end
	return s.ny.greeted
end
local function is_greeted(id, year)
	local g = greeted_tbl()
	return g ~= nil and tonumber(g[id]) == year
end
local function mark_greeted(id, year)
	local g = greeted_tbl()
	if g then g[id] = year; save() end
end

local function smooth_sign(ph, k)
	local x = k * math.sin(ph)
	if x > 12 then return 1 end
	if x < -12 then return -1 end
	local e = math.exp(2 * x)
	return (e - 1) / (e + 1)
end

local function wind_step(t)
	if WIND.t == nil then
		WIND.t = t
		WIND.vel = smooth_sign(t * (6.283185 / WIND_PERIOD), WIND_K)
		return
	end
	local dt = t - WIND.t
	if dt <= 0 then return end
	if dt > 0.1 then dt = 0.1 end
	WIND.t = t
	local dir = smooth_sign(t * (6.283185 / WIND_PERIOD), WIND_K)
	local strength = 0.86 + 0.28 * math.sin(t * 0.0698 + 1.1)
	WIND.vel = dir * strength
	WIND.pos = WIND.pos + WIND.vel * dt
end

local function seeds()
	if SEEDS then return SEEDS end
	SEEDS = {}
	local rnd = 987654321
	local function nxt()
		rnd = (rnd * 1103515245 + 12345) % 2147483648
		return rnd / 2147483648
	end
	for i = 1, 160 do
		SEEDS[i] = {
			x = nxt(), y = nxt(),
			sp = 0.030 + nxt() * 0.070,
			r = 0.8 + nxt() * 1.5,
			ph = nxt() * 6.283,
			amp = 0.005 + nxt() * 0.016,
			depth = nxt(),
			lean = 0.65 + nxt() * 0.70,
		}
	end
	return SEEDS
end

local function snow_cfg()
	return SNOW[tostring(ny().snow_mode)] or SNOW.medium
end

function N.active()
	local m = ny().mode
	if m == 'off' then return false end
	if m == 'on' then return true end
	local now = os.time()
	if ACTIVE_AT and now - ACTIVE_AT < 30 then return ACTIVE_VAL end
	ACTIVE_AT = now
	local t = os.date('*t')
	ACTIVE_VAL = (t.month == 12 and t.day >= 20) or (t.month == 1 and t.day <= 8)
	return ACTIVE_VAL
end

function N.logo_wanted()
	return N.active() and ny().logo ~= false
end

function N.left()
	local t = os.date('*t')
	local y = t.year + 1
	local ts = os.time({ year = y, month = 1, day = 1, hour = 0, min = 0, sec = 0 })
	return math.max(0, ts - os.time()), y
end

function N.celebrate(year, hol_id, live)
	CELEB.hol = hol_by_id(hol_id)
	CELEB.year = tonumber(year) or os.date('*t').year
	CELEB.live = (live == true)
	CELEB.len = CELEB.live and 18.0 or 10.0
	CELEB.at = -1
end

local function corners(imgui)
	if CORNERS then return CORNERS end
	local f = imgui.ImDrawFlags
	if type(f) == 'table' and tonumber(f.RoundCornersAll) then
		CORNERS = tonumber(f.RoundCornersAll)
	else
		local c = imgui.ImDrawCornerFlags
		CORNERS = (type(c) == 'table' and tonumber(c.All)) or 15
	end
	return CORNERS
end

local function round_path(x, y, w, h, r)
	r = math.max(0, math.min(r, math.min(w, h) * 0.5))
	local sw, sh = w - 2 * r, h - 2 * r
	local arc = 1.5707963 * r
	local total = 2 * (sw + sh) + 4 * arc
	return function(t)
		local d = (t % 1) * total
		if d < sw then return x + r + d, y, 0, -1 end
		d = d - sw
		if d < arc then
			local a = -1.5707963 + (r > 0 and d / r or 0)
			local c, s = math.cos(a), math.sin(a)
			return x + w - r + c * r, y + r + s * r, c, s
		end
		d = d - arc
		if d < sh then return x + w, y + r + d, 1, 0 end
		d = d - sh
		if d < arc then
			local a = (r > 0 and d / r or 0)
			local c, s = math.cos(a), math.sin(a)
			return x + w - r + c * r, y + h - r + s * r, c, s
		end
		d = d - arc
		if d < sw then return x + w - r - d, y + h, 0, 1 end
		d = d - sw
		if d < arc then
			local a = 1.5707963 + (r > 0 and d / r or 0)
			local c, s = math.cos(a), math.sin(a)
			return x + r + c * r, y + h - r + s * r, c, s
		end
		d = d - arc
		if d < sh then return x, y + h - r - d, -1, 0 end
		d = d - sh
		local a = 3.1415926 + (r > 0 and d / r or 0)
		local c, s = math.cos(a), math.sin(a)
		return x + r + c * r, y + r + s * r, c, s
	end, total
end

local function bulb_b(mode, t, hz, i, n)
	if mode == 'off' then return 0.92 end
	if hz <= 0.01 then return 0.92 end
	if mode == 'chase' then
		local speed = math.max(0.5, hz) * n * 0.35
		local head = (t * speed) % n
		local tail = math.max(2.0, n * 0.25)
		local d = (head - i) % n
		if d > tail then return 0.14 end
		local k = 1 - d / tail
		return 0.14 + 0.86 * k * k
	elseif mode == 'blink' then
		return ((math.floor(t * hz * 2) + i) % 2 == 0) and 1.0 or 0.18
	end
	local ph = t * hz * 6.283185 - (i / math.max(1, n)) * 12.566371
	return 0.20 + 0.80 * (0.5 + 0.5 * math.sin(ph))
end

local function garland(imgui, dl, wp, ws, d, t, is_light)
	local style = imgui.GetStyle()
	local off = 5 * d
	local gx, gy = wp.x - off, wp.y - off
	local gw, gh = ws.x + off * 2, ws.y + off * 2
	local rad = style.WindowRounding + off
	local path, per = round_path(gx, gy, gw, gh, rad)
	local cfg = ny()
	local n = math.max(4, math.min(60, math.floor(tonumber(cfg.leds) or 20)))
	local hz = math.max(0, math.min(4, tonumber(cfg.led_hz) or 0.35))
	local pat = tostring(cfg.led_pattern or 'wave')
	local step = per / n
	local r = math.max(1.1 * d, math.min((tonumber(cfg.led_size) or 2.5) * d, step * 0.40))
	local stem = math.max(1.5 * d, r * 0.85)
	local wire = is_light and 0.26 or 0.52
	dl:AddRect(imgui.ImVec2(gx, gy), imgui.ImVec2(gx + gw, gy + gh),
		imgui.GetColorU32Vec4(imgui.ImVec4(wire * 0.85, wire, wire * 0.72, 0.60)),
		rad, corners(imgui), math.max(1, d * 0.9))
	local pal = is_light and PAL_LIGHT or PAL_DARK
	local npal = #pal
	local sock = imgui.GetColorU32Vec4(imgui.ImVec4(0.09, 0.10, 0.11, 0.85))
	local spec = imgui.GetColorU32Vec4(imgui.ImVec4(1, 1, 1, 0.42))
	for i = 0, n - 1 do
		local px, py, nx, nyy = path((i + 0.5) / n)
		local c = pal[(i % npal) + 1]
		local b = bulb_b(pat, t, hz, i, n)
		local cx, cy = px + nx * (stem + r), py + nyy * (stem + r)
		dl:AddCircleFilled(imgui.ImVec2(cx, cy), r * 2.7,
			imgui.GetColorU32Vec4(imgui.ImVec4(c[1], c[2], c[3], 0.09 * b)), 10)
		dl:AddLine(imgui.ImVec2(px, py), imgui.ImVec2(px + nx * stem, py + nyy * stem), sock, math.max(1, r * 0.34))
		dl:AddCircleFilled(imgui.ImVec2(px + nx * stem * 0.75, py + nyy * stem * 0.75), r * 0.44, sock, 6)
		dl:AddCircleFilled(imgui.ImVec2(cx, cy), r,
			imgui.GetColorU32Vec4(imgui.ImVec4(c[1] * b, c[2] * b, c[3] * b, 1)), 10)
		dl:AddCircleFilled(imgui.ImVec2(cx, cy), r * 0.46,
			imgui.GetColorU32Vec4(imgui.ImVec4(
				math.min(1, c[1] * b + 0.40 * b),
				math.min(1, c[2] * b + 0.36 * b),
				math.min(1, c[3] * b + 0.30 * b), 0.80 * b)), 8)
		if r >= 2.0 * d then
			dl:AddCircleFilled(imgui.ImVec2(cx - nx * r * 0.30 - nyy * r * 0.26, cy - nyy * r * 0.30 + nx * r * 0.26),
				r * 0.21, spec, 6)
		end
	end
end

local function snow_pass(imgui, dl, wp, ws, d, t, is_light, hash)
	wind_step(t)
	local cfg = snow_cfg()
	local sd = seeds()
	local total = #sd
	local cnt = math.max(6, math.min(cfg.cap, math.floor((ws.x * ws.y) / (cfg.div * d * d))))
	local base_a = math.min(0.85, is_light and cfg.alpha_light or cfg.alpha)
	local gust = cfg.wind * (0.55 * math.sin(t * 0.31) + 0.45 * math.sin(t * 0.77 + 1.3))
	local gust_v = cfg.wind * (0.1705 * math.cos(t * 0.31) + 0.3465 * math.cos(t * 0.77 + 1.3))
	local base_drift = cfg.drift or 0
	local c_near = imgui.GetColorU32Vec4(imgui.ImVec4(1, 1, 1, base_a))
	local c_mid  = imgui.GetColorU32Vec4(imgui.ImVec4(1, 1, 1, base_a * 0.70))
	local c_far  = imgui.GetColorU32Vec4(imgui.ImVec4(1, 1, 1, base_a * 0.42))
	local clipped = type(dl.PushClipRect) == 'function'
	if clipped then
		dl:PushClipRect(imgui.ImVec2(wp.x, wp.y), imgui.ImVec2(wp.x + ws.x, wp.y + ws.y), true)
	end
	if cfg.haze > 0 then
		local hz_a = cfg.haze * (0.70 + 0.30 * math.sin(t * 0.12)) * (is_light and 0.45 or 1)
		dl:AddRectFilled(imgui.ImVec2(wp.x, wp.y), imgui.ImVec2(wp.x + ws.x, wp.y + ws.y),
			imgui.GetColorU32Vec4(imgui.ImVec4(0.88, 0.93, 1.0, hz_a)))
	end
	for i = 1, cnt do
		local s = sd[(i + hash) % total + 1]
		local depth = s.depth
		local sp = s.sp * cfg.speed * (0.62 + depth * 0.78)
		local wob_f = 0.55 + depth * 0.55
		local wob_a = s.amp * cfg.wind
		local sway = wob_a * math.sin(t * wob_f + s.ph)
		local sway_v = wob_a * wob_f * math.cos(t * wob_f + s.ph)
		local gk = 0.006 * (0.45 + depth)
		local dk = 0.60 + depth * 0.80
		local df = base_drift * WIND.vel * dk
		local dpos = base_drift * WIND.pos * dk
		local fy = (s.y + t * sp) % 1.0
		local fx = (s.x + sway + gust * gk + dpos) % 1.0
		local px = wp.x + fx * ws.x
		local py = wp.y + fy * ws.y
		local rr = s.r * d * cfg.size * (0.58 + depth * 0.82)
		local col = (depth > 0.66) and c_near or ((depth > 0.33) and c_mid or c_far)
		if cfg.streak > 0 then
			local vx = (df + sway_v + gust_v * gk) * ws.x
			if df > 0.001 then
				local fl = df * 0.50 * ws.x
				if vx < fl then vx = fl end
			elseif df < -0.001 then
				local fl = df * 0.50 * ws.x
				if vx > fl then vx = fl end
			end
			local vy = sp * ws.y
			local norm = math.sqrt(vx * vx + vy * vy)
			if norm < 1 then norm = 1 end
			local len = (6 + depth * 15) * d * (cfg.streak_len or 1) * s.lean
			dl:AddLine(imgui.ImVec2(px - vx / norm * len, py - vy / norm * len),
				imgui.ImVec2(px, py), col, math.max(1, rr * 0.80))
		else
			dl:AddCircleFilled(imgui.ImVec2(px, py), rr, col, 6)
		end
	end
	if clipped then dl:PopClipRect() end
end

local function decorate_window(imgui, name)
	local nm = tostring(name or '')
	if nm:find('##ahm_notify', 1, true) then return end
	local d = dpi()
	local wp, ws = imgui.GetWindowPos(), imgui.GetWindowSize()
	if ws.x < 180 * d or ws.y < 90 * d then return end
	local dl = imgui.GetForegroundDrawList()
	if not dl then return end
	local t = imgui.GetTime()
	local is_light = light()
	local hash = 0
	for i = 1, #nm do hash = (hash + nm:byte(i) * i) % 997 end
	if ny().snow ~= false then
		snow_pass(imgui, dl, wp, ws, d, t, is_light, hash)
	end
	if ny().garland ~= false then
		garland(imgui, dl, wp, ws, d, t, is_light)
	end
end

local function confetti()
	if CONF then return CONF end
	CONF = {}
	local rnd = 20270101
	local function nxt()
		rnd = (rnd * 1103515245 + 12345) % 2147483648
		return rnd / 2147483648
	end
	for i = 1, 220 do
		CONF[i] = {
			x = nxt(),
			delay = nxt() * 9.0,
			cycle = 5.5 + nxt() * 4.5,
			vx = (nxt() - 0.5) * 0.055,
			w = 3.0 + 4.5 * nxt(), h = 6.0 + 7.0 * nxt(),
			rot = nxt() * 6.283, rs = (nxt() - 0.5) * 8.0,
			fl = nxt() * 6.283, fs = 1.6 + 3.2 * nxt(),
			ci = 1 + math.floor(nxt() * 6),
		}
	end
	return CONF
end

local function make_bursts(seed, count, nsparks, spacing, t0)
	local out = {}
	local rnd = seed
	local function nxt()
		rnd = (rnd * 1103515245 + 12345) % 2147483648
		return rnd / 2147483648
	end
	for i = 1, count do
		local sparks = {}
		for j = 1, nsparks do
			sparks[j] = {
				a = (j / nsparks) * 6.283 + nxt() * 0.18,
				v = 0.50 + 0.50 * nxt(),
				w = 1.1 + 1.5 * nxt(),
			}
		end
		out[i] = {
			at = t0 + (i - 1) * spacing + nxt() * 0.30,
			x = 0.12 + 0.76 * nxt(),
			apex = 0.12 + 0.32 * nxt(),
			rise = 0.50 + 0.24 * nxt(),
			ci = 1 + math.floor(nxt() * 6),
			sparks = sparks,
			rmul = 1.0,
		}
	end
	return out
end

local function fireworks()
	if FW then return FW end
	FW = make_bursts(777001, 14, 30, 1.05, 0.25)
	return FW
end

local function finale()
	if FW_FIN then return FW_FIN end
	FW_FIN = make_bursts(555001, 3, 42, 0.30, 14.30)
	for i = 1, #FW_FIN do
		FW_FIN[i].x = 0.20 + 0.30 * (i - 1)
		FW_FIN[i].apex = 0.14 + 0.10 * (i % 2)
		FW_FIN[i].rise = 0.42
		FW_FIN[i].rmul = 1.38
	end
	return FW_FIN
end

local function spawn_ready()
	local f = _G.sampIsLocalPlayerSpawned
	if type(f) ~= 'function' then return true end
	local ok, r = pcall(f)
	if not ok then return true end
	return r == true
end

local function celebration(imgui)
	if not CELEB.at then stop_ny_music(); return end
	if not N.active() then CELEB.at = nil; stop_ny_music(); return end
	if not spawn_ready() then return end
	local now_t = imgui.GetTime()
	if CELEB.at < 0 then
		CELEB.at = now_t
		pcall(start_ny_music)
	end
	local el = now_t - CELEB.at
	if el < 0 then return end
	local LEN = CELEB.len
	if el > LEN then CELEB.at = nil; stop_ny_music(); return end
	local dl = imgui.GetForegroundDrawList()
	if not dl then return end
	local d = dpi()
	local sw, sh = screen()
	local hol = CELEB.hol or HOLIDAYS[1]
	local pal = hol.pal
	local live = CELEB.live
	local fade = math.min(1, el / 0.45) * math.min(1, (LEN - el) / 2.0)
	local function col(c, a)
		return imgui.GetColorU32Vec4(imgui.ImVec4(c[1], c[2], c[3], math.max(0, math.min(1, a))))
	end

	local flash = live and 0.28 or 0.20
	if el < 0.55 then
		dl:AddRectFilled(imgui.ImVec2(0, 0), imgui.ImVec2(sw, sh), col({1, 1, 1}, flash * (1 - el / 0.55)))
	end

	local function draw_burst(f, age, rmul)
		local c = pal[((f.ci - 1) % #pal) + 1]
		local bx, by = f.x * sw, f.apex * sh
		if age < f.rise then
			local k = age / f.rise
			local ry = sh + 12 - (sh + 12 - by) * (1 - (1 - k) * (1 - k))
			dl:AddLine(imgui.ImVec2(bx, ry + 24 * d), imgui.ImVec2(bx, ry), col(c, 0.45 * fade), math.max(1, 1.5 * d))
			dl:AddCircleFilled(imgui.ImVec2(bx, ry), 2.2 * d, col({1, 1, 0.92}, 0.95 * fade), 8)
			return
		end
		local ex = age - f.rise
		if ex >= FW_LIFE then return end
		local k = ex / FW_LIFE
		local a = (1 - k) * (1 - k) * fade
		local R = math.min(sw, sh) * 0.17 * (f.rmul or 1) * rmul
		if ex < 0.20 then
			dl:AddCircleFilled(imgui.ImVec2(bx, by), (10 + ex * 170) * d, col({1, 1, 0.95}, 0.32 * (1 - ex / 0.20) * fade), 16)
		end
		for j = 1, #f.sparks do
			local s = f.sparks[j]
			local dist = R * s.v * (1 - math.exp(-2.6 * ex))
			local sx = bx + math.cos(s.a) * dist
			local sy = by + math.sin(s.a) * dist + 52 * d * ex * ex
			dl:AddLine(imgui.ImVec2(sx - math.cos(s.a) * 8 * d, sy - math.sin(s.a) * 8 * d),
				imgui.ImVec2(sx, sy), col(c, a), math.max(1, s.w * d * (1 - k * 0.55)))
			dl:AddCircleFilled(imgui.ImVec2(sx, sy), math.max(0.8, s.w * 0.55 * d * (1 - k)), col({1, 1, 0.94}, a * 0.85), 6)
		end
	end

	local fw = fireworks()
	local tscale = live and 1.0 or 0.55
	local fcount = live and #fw or 8
	for i = 1, fcount do
		local f = fw[i]
		local age = el - f.at * tscale
		if age >= 0 then draw_burst(f, age, live and 1.0 or 0.85) end
	end
	if live then
		local fin = finale()
		for i = 1, #fin do
			local age = el - fin[i].at
			if age >= 0 then draw_burst(fin[i], age, 1.0) end
		end
	end

	local cf = confetti()
	local ccount = live and #cf or 130
	for i = 1, ccount do
		local p = cf[i]
		local ph = (el + p.delay) % p.cycle
		local k = ph / p.cycle
		local py = (-0.12 + k * 1.32) * sh
		if py > -30 and py < sh + 30 then
			local px = ((p.x + p.vx * ph + 0.022 * math.sin(ph * p.fs + p.fl)) % 1) * sw
			local ang = p.rot + p.rs * ph
			local ca, sa = math.cos(ang), math.sin(ang)
			local hw = p.w * d * 0.5 * math.abs(math.cos(ph * p.fs + p.fl))
			local hh = p.h * d * 0.5
			dl:AddQuadFilled(
				imgui.ImVec2(px + (-hw * ca - hh * sa), py + (-hw * sa + hh * ca)),
				imgui.ImVec2(px + ( hw * ca - hh * sa), py + ( hw * sa + hh * ca)),
				imgui.ImVec2(px + ( hw * ca + hh * sa), py + ( hw * sa - hh * ca)),
				imgui.ImVec2(px + (-hw * ca + hh * sa), py + (-hw * sa - hh * ca)),
				col(pal[((p.ci - 1) % #pal) + 1], 0.92 * fade))
		end
	end

	local F = fa()
	local function ico(k) return F[k] or F.STAR or '' end
	local icons = ico(hol.icons[1]) .. '   ' .. ico(hol.icons[2]) .. '   ' .. ico(hol.icons[3])
	local title = su8(string.format(hol.title, CELEB.year or ''))
	local sub = su8(live and hol.sub_live or hol.sub)
	local stamp = live and su8(hol.stamp) or nil
	local tw = imgui.CalcTextSize(title).x
	local stw = imgui.CalcTextSize(sub).x
	local iw = imgui.CalcTextSize(icons).x
	local ptw = stamp and imgui.CalcTextSize(stamp).x or 0
	local lh = imgui.GetTextLineHeight()
	local bw = math.min(sw - 40 * d, math.max(tw, math.max(stw, math.max(iw, ptw))) + 56 * d)
	local bh = (stamp and 5 or 4) * lh + 34 * d
	local bx, by = (sw - bw) * 0.5, sh * 0.30
	local gold = pal[2]

	if live then
		dl:AddRectFilled(imgui.ImVec2(bx - 13 * d, by - 13 * d), imgui.ImVec2(bx + bw + 13 * d, by + bh + 13 * d),
			col(gold, 0.08 * fade), 20 * d)
		dl:AddRect(imgui.ImVec2(bx - 9 * d, by - 9 * d), imgui.ImVec2(bx + bw + 9 * d, by + bh + 9 * d),
			col(gold, 0.35 * fade), 17 * d, corners(imgui), math.max(1, d))
	end
	dl:AddRectFilled(imgui.ImVec2(bx - 7 * d, by - 7 * d), imgui.ImVec2(bx + bw + 7 * d, by + bh + 7 * d), col(gold, 0.10 * fade), 16 * d)
	dl:AddRectFilled(imgui.ImVec2(bx, by), imgui.ImVec2(bx + bw, by + bh), col({0.05, 0.06, 0.09}, 0.90 * fade), 13 * d)
	dl:AddRect(imgui.ImVec2(bx, by), imgui.ImVec2(bx + bw, by + bh), col(gold, 0.85 * fade), 13 * d, corners(imgui), math.max(1, 1.5 * d))
	dl:AddText(imgui.ImVec2(bx + (bw - iw) * 0.5, by + 11 * d), col(gold, fade), icons)
	dl:AddText(imgui.ImVec2(bx + (bw - tw) * 0.5, by + 13 * d + lh + 5 * d), col({1, 1, 1}, fade), title)
	dl:AddText(imgui.ImVec2(bx + (bw - stw) * 0.5, by + 17 * d + 2 * lh + 9 * d), col({0.80, 0.86, 0.95}, 0.92 * fade), sub)
	if stamp then
		dl:AddText(imgui.ImVec2(bx + (bw - ptw) * 0.5, by + 21 * d + 3 * lh + 13 * d), col(gold, 0.85 * fade), stamp)
	end
	if el > (LEN - 2.0) and NY_MUSIC_STREAM then
		local fade_vol = math.max(0, (LEN - el) / 2.0) * (sound_volume() / 100)
		pcall(setAudioStreamVolume, NY_MUSIC_STREAM, fade_vol)
	end
end

local function seg_digit(imgui, dl, x, y, w, h, th, digit, c_on, c_off)
	local lit = SEG_MAP[digit] or ''
	local half = h * 0.5
	local vlen = half - 1.5 * th
	if vlen < th then vlen = th end
	local function bar(sx, sy, sw, sh, key)
		dl:AddRectFilled(imgui.ImVec2(sx, sy), imgui.ImVec2(sx + sw, sy + sh),
			(lit:find(key, 1, true) ~= nil) and c_on or c_off, th * 0.35)
	end
	bar(x + th, y, w - 2 * th, th, 'a')
	bar(x + th, y + half - th * 0.5, w - 2 * th, th, 'g')
	bar(x + th, y + h - th, w - 2 * th, th, 'd')
	bar(x, y + th, th, vlen, 'f')
	bar(x + w - th, y + th, th, vlen, 'b')
	bar(x, y + half + th * 0.5, th, vlen, 'e')
	bar(x + w - th, y + half + th * 0.5, th, vlen, 'c')
end

local function countdown_banner(w)
	local imgui = im()
	if not imgui then return end
	local dl = imgui.GetWindowDrawList()
	if not dl then return end
	local d = dpi()
	local style = imgui.GetStyle()
	local is_light = light()
	local th, ty = today_hol()
	local hol, left, year
	if th then hol, year = th, ty else hol, left, year = next_hol() end
	local lh = imgui.GetTextLineHeight()
	local chip_h = 54 * d
	local h
	if th then
		h = 2 * style.WindowPadding.y + lh + 12 * d + lh + 12 * d
	else
		h = 2 * style.WindowPadding.y + lh + 10 * d + chip_h + lh + 6 * d
	end
	local p = imgui.GetCursorScreenPos()
	local ice = is_light and {0.07, 0.40, 0.76} or {0.46, 0.82, 1.00}
	local gold = is_light and {0.60, 0.42, 0.00} or {1.00, 0.82, 0.28}
	local red = is_light and {0.70, 0.12, 0.12} or {1.00, 0.44, 0.44}
	local grn = is_light and {0.04, 0.44, 0.20} or {0.36, 0.88, 0.48}
	local function C(c, a) return imgui.GetColorU32Vec4(imgui.ImVec4(c[1], c[2], c[3], a)) end

	dl:AddRectFilledMultiColor(p, imgui.ImVec2(p.x + w, p.y + h),
		C(ice, is_light and 0.14 or 0.20), C(gold, is_light and 0.10 or 0.14),
		C(red, is_light and 0.10 or 0.14), C(grn, is_light and 0.12 or 0.16))
	dl:AddRect(p, imgui.ImVec2(p.x + w, p.y + h), C(ice, 0.32), 8 * d, corners(imgui), math.max(1, d))

	local t = imgui.GetTime()
	for i = 1, 16 do
		local fx = ((i * 0.137 + t * 0.018 * (0.5 + (i % 4) * 0.28)) % 1)
		local fy = ((i * 0.291 + t * 0.055 * (0.5 + (i % 3) * 0.35)) % 1)
		dl:AddCircleFilled(imgui.ImVec2(p.x + fx * w, p.y + fy * h), (0.8 + (i % 3) * 0.5) * d,
			C({1, 1, 1}, (0.15 + 0.12 * math.sin(t * 1.6 + i)) * (is_light and 0.55 or 1)), 6)
	end

	local F = fa()
	local function ico(k) return F[k] or F.STAR or '' end
	local head
	if th then
		head = (hol.id == 'ny') and ('С Новым ' .. year .. ' годом!') or 'С Рождеством!'
	else
		head = string.format(hol.count, year)
	end
	dl:AddText(imgui.ImVec2(p.x + 12 * d, p.y + style.WindowPadding.y),
		C(is_light and {0.10, 0.20, 0.32} or {0.90, 0.95, 1.00}, 1),
		ico(th and hol.icons[1] or 'SNOWFLAKE') .. ' ' .. su8(head))

	local top = p.y + style.WindowPadding.y + lh + 10 * d
	if th then
		dl:AddText(imgui.ImVec2(p.x + 12 * d, top + 2 * d), C(gold, 1),
			ico(hol.icons[2]) .. ' ' .. su8(hol.sub))
	else
		local vals = {
			math.floor(left / 86400),
			math.floor((left % 86400) / 3600),
			math.floor((left % 3600) / 60),
			left % 60,
		}
		local labs = { 'дней', 'часов', 'минут', 'секунд' }
		local urgent = left <= 60
		local gap = 13 * d
		local chipw = math.min(74 * d, (w - 24 * d - 3 * gap) / 4)
		local x0 = p.x + (w - (4 * chipw + 3 * gap)) * 0.5
		local dw, dh = 17 * d, 32 * d
		local th2 = 3.4 * d
		local dgap = 4 * d
		local pair_w = dw * 2 + dgap
		local colon_a = 0.30 + 0.40 * (0.5 + 0.5 * math.sin(t * 3.14159))
		for i = 1, 4 do
			local bx = x0 + (i - 1) * (chipw + gap)
			local pulse = (urgent and i == 4) and (0.55 + 0.45 * math.sin(t * 6)) or 1
			local bc = (urgent and i == 4) and red or ice
			dl:AddRectFilled(imgui.ImVec2(bx, top), imgui.ImVec2(bx + chipw, top + chip_h),
				C(bc, 0.14 * pulse + 0.06), 8 * d)
			dl:AddRect(imgui.ImVec2(bx, top), imgui.ImVec2(bx + chipw, top + chip_h),
				C(bc, 0.45 * pulse), 8 * d, corners(imgui), math.max(1, d))
			dl:AddLine(imgui.ImVec2(bx + 6 * d, top + 2 * d), imgui.ImVec2(bx + chipw - 6 * d, top + 2 * d),
				C({1, 1, 1}, is_light and 0.10 or 0.07), math.max(1, d))
			local dx = bx + (chipw - pair_w) * 0.5
			local dy = top + (chip_h - dh) * 0.5
			local c_on = C(bc, math.min(1, 0.85 * pulse + 0.15))
			local c_off = C(bc, 0.09)
			local v = math.max(0, math.min(99, vals[i]))
			seg_digit(imgui, dl, dx, dy, dw, dh, th2, math.floor(v / 10), c_on, c_off)
			seg_digit(imgui, dl, dx + dw + dgap, dy, dw, dh, th2, v % 10, c_on, c_off)
			local lt = su8(labs[i])
			dl:AddText(imgui.ImVec2(bx + (chipw - imgui.CalcTextSize(lt).x) * 0.5, top + chip_h + 3 * d),
				C(is_light and {0.32, 0.38, 0.46} or {0.66, 0.72, 0.80}, 1), lt)
			if i < 4 then
				local cxx = bx + chipw + gap * 0.5
				dl:AddCircleFilled(imgui.ImVec2(cxx, top + chip_h * 0.36), 1.9 * d, C(bc, colon_a), 8)
				dl:AddCircleFilled(imgui.ImVec2(cxx, top + chip_h * 0.64), 1.9 * d, C(bc, colon_a), 8)
			end
		end
	end
	imgui.Dummy(imgui.ImVec2(w, h))
end

function N.draw_settings()
	local imgui = im()
	local s = ST()
	if not imgui or type(s) ~= 'table' then return end
	s.ny = s.ny or {}
	local cfg = s.ny
	for k, v in pairs(DEFAULTS) do if cfg[k] == nil then cfg[k] = v end end
	if type(cfg.greeted) ~= 'table' then cfg.greeted = {} end

	local style = imgui.GetStyle()
	local sp = style.ItemSpacing.y
	local gapx = style.ItemSpacing.x
	local d = dpi()
	local avail = imgui.GetContentRegionAvail().x
	local is_light = light()
	local live = N.active()
	local F = fa()

	local ICE   = is_light and imgui.ImVec4(0.07, 0.40, 0.76, 1) or imgui.ImVec4(0.46, 0.82, 1.00, 1)
	local GOLD  = is_light and imgui.ImVec4(0.60, 0.42, 0.00, 1) or imgui.ImVec4(1.00, 0.82, 0.28, 1)
	local RED   = is_light and imgui.ImVec4(0.70, 0.12, 0.12, 1) or imgui.ImVec4(1.00, 0.42, 0.42, 1)
	local GREEN = is_light and imgui.ImVec4(0.04, 0.44, 0.20, 1) or imgui.ImVec4(0.36, 0.88, 0.48, 1)
	local GRAY  = is_light and imgui.ImVec4(0.42, 0.44, 0.48, 1.0) or imgui.ImVec4(0.50, 0.50, 0.52, 0.60)
	local SNOWC = is_light and imgui.ImVec4(0.20, 0.36, 0.56, 1) or imgui.ImVec4(0.88, 0.94, 1.00, 1)
	local PANEL = is_light and imgui.ImVec4(0.90, 0.93, 0.97, 1) or imgui.ImVec4(0.13, 0.15, 0.19, 1)
	local LINEC = is_light and imgui.ImVec4(0.07, 0.40, 0.76, 0.30) or imgui.ImVec4(0.46, 0.82, 1.00, 0.26)
	local SUBC  = is_light and imgui.ImVec4(0.36, 0.40, 0.46, 1) or imgui.ImVec4(0.62, 0.67, 0.74, 1)

	local function fit(text, maxw)
		if maxw <= 0 then return '' end
		if imgui.CalcTextSize(text).x <= maxw then return text end
		local str = text
		while #str > 1 do
			str = str:sub(1, #str - 1)
			while #str > 1 do
				local b = str:byte(#str)
				if b and b >= 0x80 and b < 0xC0 then str = str:sub(1, #str - 1) else break end
			end
			if #str > 0 then
				local b = str:byte(#str)
				if b and b >= 0xC0 then str = str:sub(1, #str - 1) end
			end
			if imgui.CalcTextSize(str .. '..').x <= maxw then break end
		end
		return str .. '..'
	end
	local function all_off()
		return cfg.garland == false and cfg.snow == false and cfg.logo == false
	end
	local function dim4()
		local dbg = is_light and imgui.ImVec4(0.88, 0.89, 0.91, 1) or imgui.ImVec4(0.13, 0.13, 0.15, 1)
		imgui.PushStyleColor(imgui.Col.Text, GRAY)
		imgui.PushStyleColor(imgui.Col.Button, dbg)
		imgui.PushStyleColor(imgui.Col.ButtonHovered, dbg)
		imgui.PushStyleColor(imgui.Col.ButtonActive, dbg)
	end
	local function accent4(c)
		imgui.PushStyleColor(imgui.Col.Button, c)
		imgui.PushStyleColor(imgui.Col.ButtonHovered, imgui.ImVec4(math.min(1, c.x * 1.2), math.min(1, c.y * 1.2), math.min(1, c.z * 1.2), 1))
		imgui.PushStyleColor(imgui.Col.ButtonActive, imgui.ImVec4(c.x * 0.8, c.y * 0.8, c.z * 0.8, 1))
		imgui.PushStyleColor(imgui.Col.Text, imgui.ImVec4(1, 1, 1, 1))
	end
	local function seg(items, cur, key, h, dimmed, on_pick)
		local n = #items
		local w = (imgui.GetContentRegionAvail().x - (n - 1) * gapx) / n
		local inner = w - 2 * style.FramePadding.x
		for i, it in ipairs(items) do
			if i > 1 then imgui.SameLine() end
			local act = (cur == it.id)
			if dimmed then dim4()
			elseif act then accent4(it.col or ICE)
			else
				if is_light then
					imgui.PushStyleColor(imgui.Col.Button, imgui.ImVec4(0.82, 0.83, 0.86, 1))
					imgui.PushStyleColor(imgui.Col.ButtonHovered, imgui.ImVec4(0.74, 0.76, 0.80, 1))
					imgui.PushStyleColor(imgui.Col.ButtonActive, imgui.ImVec4(0.66, 0.69, 0.74, 1))
				else
					imgui.PushStyleColor(imgui.Col.Button, imgui.ImVec4(0.14, 0.15, 0.18, 1))
					imgui.PushStyleColor(imgui.Col.ButtonHovered, imgui.ImVec4(0.20, 0.22, 0.27, 1))
					imgui.PushStyleColor(imgui.Col.ButtonActive, imgui.ImVec4(0.24, 0.27, 0.33, 1))
				end
			end
			local ico = it.icon or ''
			local pre = (ico ~= '') and (ico .. ' ') or ''
			local lbl = su8(it.label)
			local pw = imgui.CalcTextSize(pre).x
			local label = pre .. fit(lbl, math.max(8 * d, inner - pw))
			if imgui.Button(label .. '##' .. key .. '_' .. it.id, imgui.ImVec2(w, h)) and not act and not dimmed then
				on_pick(it.id)
			end
			imgui.PopStyleColor((dimmed or act) and 4 or 3)
			if imgui.IsItemHovered() and it.tip then imgui.SetTooltip(su8(it.tip)) end
		end
	end
	local function toggle_card(key, icon, title, col, tip)
		local on = cfg[key] ~= false
		local dimmed = not live
		local w = (avail - 2 * gapx) / 3
		local h = 38 * d
		local p = imgui.GetCursorScreenPos()
		local dl = imgui.GetWindowDrawList()
		local bg = on and imgui.ImVec4(col.x, col.y, col.z, is_light and 0.18 or 0.22)
			or (is_light and imgui.ImVec4(0, 0, 0, 0.05) or imgui.ImVec4(1, 1, 1, 0.045))
		dl:AddRectFilled(p, imgui.ImVec2(p.x + w, p.y + h), imgui.GetColorU32Vec4(bg), 7 * d)
		if on then
			dl:AddRect(p, imgui.ImVec2(p.x + w, p.y + h),
				imgui.GetColorU32Vec4(imgui.ImVec4(col.x, col.y, col.z, 0.80)), 7 * d, corners(imgui), math.max(1, d))
		end
		imgui.PushStyleColor(imgui.Col.Button, imgui.ImVec4(0, 0, 0, 0))
		imgui.PushStyleColor(imgui.Col.ButtonHovered, imgui.ImVec4(col.x, col.y, col.z, dimmed and 0.10 or 0.16))
		imgui.PushStyleColor(imgui.Col.ButtonActive, imgui.ImVec4(col.x, col.y, col.z, dimmed and 0.18 or 0.26))
		local clicked = imgui.Button('##nyt_' .. key, imgui.ImVec2(w, h))
		imgui.PopStyleColor(3)
		local lh = imgui.GetTextLineHeight()
		local pad = 9 * d
		local dot = on and (7 * d) or 0
		local tw = w - 2 * pad - dot
		local tc = dimmed and GRAY or (on and col or SNOWC)
		dl:AddText(imgui.ImVec2(p.x + pad, p.y + 6 * d), imgui.GetColorU32Vec4(tc),
			fit(icon .. ' ' .. su8(title), tw))
		dl:AddText(imgui.ImVec2(p.x + pad, p.y + 6 * d + lh + 2 * d),
			imgui.GetColorU32Vec4(dimmed and GRAY or SUBC),
			fit(su8(on and 'включено' or 'выключено'), tw))
		if on then
			dl:AddCircleFilled(imgui.ImVec2(p.x + w - pad, p.y + 10 * d), 3.0 * d, imgui.GetColorU32Vec4(col), 8)
		end
		if clicked and not dimmed then
			cfg[key] = not on
			if key == 'logo' then logo_dirty() end
			if all_off() then cfg.mode = 'off' end
			save()
		end
		if imgui.IsItemHovered() then
			imgui.SetTooltip(su8(dimmed and 'Оформление не показывается. Выберите «Авто» или «Включить».' or tip))
		end
	end

	countdown_banner(avail)
	imgui.Spacing()

	imgui.TextColored(ICE, '%s', (F.SLIDERS or F.GEAR or '') .. su8(' Режим показа:'))
	UI.modes = UI.modes or {
		{ id = 'auto', icon = F.WAND_MAGIC_SPARKLES or F.STAR or '', label = 'Авто',      tip = 'Оформление включается само с 20 декабря по 8 января.' },
		{ id = 'on',   icon = F.TOGGLE_ON or F.CHECK or '',          label = 'Включить',  tip = 'Показывать круглый год, независимо от даты.' },
		{ id = 'off',  icon = F.TOGGLE_OFF or F.BAN or '',           label = 'Выключить', tip = 'Полностью убрать гирлянду, снег, шапку и поздравления.' },
	}
	UI.modes[1].col, UI.modes[2].col, UI.modes[3].col = ICE, GREEN, RED
	seg(UI.modes, tostring(cfg.mode or 'auto'), 'ny_mode', 26 * d, false, function(id)
		cfg.mode = id
		if id ~= 'off' and all_off() then
			cfg.garland, cfg.snow, cfg.logo = true, true, true
		end
		save()
		logo_dirty()
	end)
	imgui.Spacing()

	imgui.TextColored(ICE, '%s', (F.GIFTS or F.GIFT or F.STAR or '') .. su8(' Украшения:'))
	toggle_card('garland', F.LIGHTBULB or F.STAR or '', 'Гирлянда', GOLD, 'Огоньки по внешней рамке всех окон хелпера.')
	imgui.SameLine()
	toggle_card('snow', F.SNOWFLAKE or F.CLOUD or '', 'Снегопад', ICE, 'Хлопья снега поверх содержимого окон.')
	imgui.SameLine()
	toggle_card('logo', F.HOLLY_BERRY or F.GIFT or F.STAR or '', 'Шапка', RED, 'Праздничный логотип вместо обычного.')
	imgui.Spacing()

	if cfg.snow ~= false then
		imgui.TextColored(ICE, '%s', (F.WIND or F.SNOWFLAKE or F.CLOUD or '') .. su8(' Снегопад:'))
		UI.snow_modes = UI.snow_modes or {
			{ id = 'light',    label = 'Легкий',  icon = F.CLOUD or '',                tip = 'Редкие медленные хлопья. Почти не отвлекает от чтения.' },
			{ id = 'medium',   label = 'Средний', icon = F.SNOWFLAKE or F.CLOUD or '', tip = 'Умеренный снег с лёгким покачиванием.' },
			{ id = 'blizzard', label = 'Буран',   icon = F.WIND or F.SNOWFLAKE or '',  tip = 'Плотный косой снег. Ветер держит направление минутами и разворачивается плавно, за полминуты.' },
		}
		UI.snow_modes[1].col, UI.snow_modes[2].col, UI.snow_modes[3].col = ICE, ICE, GREEN
		seg(UI.snow_modes, tostring(cfg.snow_mode or 'medium'), 'ny_snow', 24 * d, not live, function(id)
			cfg.snow_mode = id
			save()
		end)
		imgui.Spacing()
	end

	if cfg.garland ~= false then
		local dimmed = not live
		local lh = imgui.GetTextLineHeightWithSpacing()
		local fh = imgui.GetFrameHeightWithSpacing()
		local gh = 2 * style.WindowPadding.y + lh + 1 + sp + 3 * fh + 24 * d + sp
		imgui.PushStyleColor(imgui.Col.ChildBg, PANEL)
		imgui.PushStyleColor(imgui.Col.Border, LINEC)
		local ok = imgui.BeginChild('##ny_garland_box', imgui.ImVec2(-1, gh), true,
			imgui.WindowFlags.NoScrollbar + imgui.WindowFlags.NoScrollWithMouse)
		imgui.TextColored(GOLD, '%s', (F.LIGHTBULB or F.STAR or '') .. su8(' Гирлянда'))
		imgui.Separator()
		if ok then
			local labels = { 'Светодиодов', 'Размер лампочки', 'Частота, Гц' }
			local lw = 0
			for _, str in ipairs(labels) do
				lw = math.max(lw, imgui.CalcTextSize(su8(str)).x)
			end
			local col_x = style.WindowPadding.x + lw + gapx
			local function slider(id, label, key, def, lo, hi, fmt, is_int, tip)
				local buf = UI[id]
				if not buf then
					buf = is_int and imgui.new.int(def) or imgui.new.float(def)
					UI[id] = buf
				end
				local cur = tonumber(cfg[key]) or def
				if is_int then cur = math.floor(cur) end
				if cur < lo then cur = lo elseif cur > hi then cur = hi end
				cfg[key] = cur
				buf[0] = cur
				if dimmed then
					imgui.PushStyleColor(imgui.Col.Text, GRAY)
					imgui.PushStyleColor(imgui.Col.SliderGrab, GRAY)
					imgui.PushStyleColor(imgui.Col.SliderGrabActive, GRAY)
					imgui.PushStyleColor(imgui.Col.FrameBg, is_light and imgui.ImVec4(0.88, 0.89, 0.91, 0.9) or imgui.ImVec4(0.10, 0.10, 0.12, 0.6))
				end
				imgui.AlignTextToFramePadding()
				imgui.Text('%s', su8(label))
				imgui.SameLine(col_x)
				imgui.PushItemWidth(-1)
				local changed
				if is_int then changed = imgui.SliderInt('##' .. id, buf, lo, hi)
				else changed = imgui.SliderFloat('##' .. id, buf, lo, hi, fmt) end
				imgui.PopItemWidth()
				if dimmed then imgui.PopStyleColor(4) end
				if changed and not dimmed then
					local v = buf[0]
					if not is_int then v = tonumber(string.format('%.2f', v)) or v end
					if v ~= cfg[key] then cfg[key] = v; save() end
				end
				if imgui.IsItemHovered() and tip then imgui.SetTooltip(su8(tip)) end
			end
			slider('ny_leds_buf', labels[1], 'leds', 20, 6, 60, nil, true,
				'Число лампочек по всему контуру окна.')
			slider('ny_led_size_buf', labels[2], 'led_size', 2.5, 1.5, 5.0, '%.1f', false,
				'Радиус стекла в пикселях до масштабирования интерфейса.')
			slider('ny_led_hz_buf', labels[3], 'led_hz', 0.35, 0.0, 4.0, '%.2f', false,
				'Скорость анимации. Для «Бегущей» - темп бегунка, для «Волны» и «Мигания» - частота. В режиме «Ровно» не используется.')
			UI.pat = UI.pat or {
				{ id = 'wave',  label = 'Волна',   tip = 'Два гребня яркости бегут по контуру, лампы плавно пульсируют.' },
				{ id = 'chase', label = 'Бегущая', tip = 'Яркий бегунок бежит по контуру, за ним затухающий хвост.' },
				{ id = 'blink', label = 'Мигание', tip = 'Чёткое переключение через одну лампочку.' },
				{ id = 'off',   label = 'Ровно',   tip = 'Все лампочки горят постоянно, без анимации.' },
			}
			for _, it in ipairs(UI.pat) do it.col = GOLD end
			seg(UI.pat, tostring(cfg.led_pattern or 'wave'), 'ny_pat', 24 * d, dimmed, function(id)
				cfg.led_pattern = id
				save()
			end)
		end
		imgui.EndChild()
		imgui.PopStyleColor(2)
		imgui.Spacing()
	end

	if not live then
		imgui.PushTextWrapPos(imgui.GetCursorPosX() + avail)
		imgui.TextColored(GOLD, '%s', (F.CIRCLE_INFO or '') .. su8((cfg.mode or 'auto') == 'off'
			and ' Оформление и поздравления выключены. Выберите «Авто» или «Включить» выше.'
			or ' Сейчас не сезон. «Включить» покажет оформление сразу, «Авто» — с 20 декабря по 8 января.'))
		imgui.PopTextWrapPos()
		imgui.Spacing()
	end

	local btn_h = 26 * d
	local cr_max = imgui.GetWindowContentRegionMax()
	local pin_y = cr_max.y - btn_h - (1 + sp)
	if imgui.GetCursorPosY() < pin_y then imgui.SetCursorPosY(pin_y) end
	imgui.Separator()
	if imgui.Button((F.ARROWS_ROTATE or F.ROTATE_LEFT or '') .. su8(' Сбросить настройки оформления##ny_reset'),
		imgui.ImVec2(-1, btn_h)) then
		for k, v in pairs(DEFAULTS) do cfg[k] = v end
		save()
		logo_dirty()
	end
	if imgui.IsItemHovered() then
		imgui.SetTooltip(su8'Вернуть значения по умолчанию: авто, средний снег, 20 лампочек, волна. Историю поздравлений не трогает.')
	end
end

function N.init(opts)
	N.ctx = opts or {}
	S = ST()
	local s = ST()
	if type(s) == 'table' then
		s.ny = s.ny or {}
		for k, v in pairs(DEFAULTS) do if s.ny[k] == nil then s.ny[k] = v end end
		if type(s.ny.greeted) ~= 'table' then s.ny.greeted = {} end
		s.general = s.general or {}
		local old = tonumber(s.general.ny_greeted_year)
		if old and old > 0 and s.ny.greeted.ny == nil then
			s.ny.greeted.ny = old
		end
	end
	local imgui = N.ctx.imgui
	if type(imgui) ~= 'table' or type(imgui.Begin) ~= 'function' then return N end

	if not _G.__ah_ny_wrapped then
		_G.__ah_ny_wrapped = true
		local orig_begin = imgui.Begin
		imgui.Begin = function(name, ...)
			local visible = orig_begin(name, ...)
			if visible and N.active() then
				pcall(decorate_window, imgui, name)
			end
			return visible
		end
	end

	if not _G.__ah_ny_celeb_frame and type(imgui.OnFrame) == 'function' then
		_G.__ah_ny_celeb_frame = true
		imgui.OnFrame(
			function()
				local on = (CELEB.at ~= nil and N.active())
				if not on then _G.__ah_ny_hide_cursor = false end
				return on
			end,
			function(player)
				_G.__ah_ny_hide_cursor = true
				if player ~= nil then
					pcall(function() player.HideCursor = true end)
				end
				pcall(function()
					local io = imgui.GetIO()
					if io ~= nil then io.MouseDrawCursor = false end
				end)
				pcall(celebration, imgui)
			end
		)
	end

	if not _G.__ah_ny_tick and type(lua_thread) == 'table' and type(lua_thread.create) == 'function' then
		_G.__ah_ny_tick = true
		lua_thread.create(function()
			wait(3000)
			while true do
				pcall(function()
					local st = ST()
					if type(st) ~= 'table' then return end
					local t = os.date('*t')
					local key = t.year * 10000 + t.month * 100 + t.day
					local changed = (DAY_KEY ~= nil and key ~= DAY_KEY)
					DAY_KEY = key
					if not N.active() then return end
					local h, y = today_hol()
					if h and not GREET_PENDING and not is_greeted(h.id, y) then
						local live = changed and t.hour == 0 and t.min <= 1
						mark_greeted(h.id, y)
						GREET_PENDING = { h = h, year = y, live = live, due = os.time() + (live and 0 or 8) }
					end
					if GREET_PENDING then
						local p = GREET_PENDING
						local ready = true
						if not p.live then
							if not spawn_ready() then
								ready = false
							else
								p.spawn_at = p.spawn_at or os.time()
								if os.time() - p.spawn_at < 3 then ready = false end
							end
						end
						if ready and os.time() >= p.due then
							GREET_PENDING = nil
							N.celebrate(p.year, p.h.id, p.live)
							toast(string.format(p.h.toast, p.year), {
								tone = 'ok', title = p.h.toast_title,
								icon = p.h.icons[1], ttl = 14, chat = true, sound = true,
							})
						end
					end
				end)
				wait(1000)
			end
		end)
	end

	return N
end

return N