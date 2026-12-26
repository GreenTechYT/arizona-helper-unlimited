-- LIB_VERSION: 1.4

local M = {}
local IS_MOBILE = (MONET_VERSION ~= nil)
M.version = '1.4'
M.ctx = nil
M.base_url = ''
M.default_url = 'https://my-helper-api.greentechyt-helper.workers.dev'
M.enabled = false
M.server = 0
M.nick = ''
M.hwid = ''
M.users = {}
M.crown_users = {}
M.admin_users = {}
M.all_users = {}
M.show_users = false
M.chat_open = false 
M.network_thread_started = false
M.disabled = false
M.messages = {}
M.system_messages = {}
M.last_system_id = 0
M.session_started_at = os.time()
M.last_id = 0
M.max_messages = 200
M.online = false
M.polling = false
M.running = false
M.started = false
M.last_error = ''
M.auto_scroll = true
M.window = nil
M.input = nil
M.admin_panel = nil
M.admin_panel_want_open = false
M.admin_confirm = nil
M.admin_mute_buf = nil
M.admin_lobby = nil
M.server_pick_open = false
M.banned_users = {}
M.mute_until = {}
M.ban_until = {}
M.my_ban_until = 0
M.my_mute_until = 0
M.my_banned = false
M.session = ''
M.user_servers = {}
M.user_devices = {}
M.user_fractions = {}
M.user_lib_versions = {}
M.user_use_days = {}
M.user_first_use_days = {}
M.online_any = {}
M.last_fetch_users = 0
M.last_fetch_crowns = 0
M.last_poll = 0
M.last_group_mention_at = 0
M.MENTION_COOLDOWN = 120
M.last_send_at = 0
M.SEND_COOLDOWN = 10
M.SEND_CD_STEPS = { 5, 7, 10, 12, 15 }
M.SEND_CD_DECAY = 20
M._send_cd_level = 1
M.SYNC_INTERVAL = 30
M.BACKGROUND_SYNC_INTERVAL = 60
M.HEARTBEAT_INTERVAL = 90
M.USERS_INTERVAL = 60
M.CROWNS_INTERVAL = 60
M.backoff_until = 0
M.backoff_sec = 30
M.show_avatars = true
M.chat_crowns = true
M.input_gen = 0
M.notices = {}
M.MAX_INPUT_LINES = 2
M.network_tasks = {}
M.cleared_rooms = {}
M.room_last_ids = {}
M._pending_heartbeat = false

local admin_ok, admin_mod = pcall(require, 'arizona_admin')
M.admin = admin_ok and admin_mod or nil
local dkjson_ok, dkjson = pcall(require, 'dkjson')
local ffi_ok, ffi = pcall(require, 'ffi')
local ICON_CACHE = {}
local T_CACHE = {}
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
if ffi_ok then
    pcall(ffi.cdef, [[
        int __stdcall GetVolumeInformationA(const char* root, char* volume, unsigned long volume_size, unsigned long* serial, unsigned long* max_component, unsigned long* flags, char* fs, unsigned long fs_size);
    ]])
end

local function ctx() return M.ctx or {} end
local function config_path() return tostring(ctx().config_dir or '') .. '/HelperNetwork.json' end

local EMOJIS_ICONS = { 'FACE_SMILE', 'FACE_GRIN', 'FACE_LAUGH', 'FACE_MEH', 'FACE_FROWN',  'THUMBS_UP', 'THUMBS_DOWN', 'HEART', 'FIRE',
    'ROCKET', 'STAR', 'SKULL', 'GHOST', 'LIGHTBULB', 'BOMB', 'TROPHY', 'GIFT', 'CROWN'
}
local MENTION_MODES = { 'police', 'fbi', 'hospital', 'smi', 'army', 'prison', 'gov', 'mafia', 'ghetto', 'judge' }
local SERVER_ERRORS = {
    unauthorized = 'сессия устарела (обновляю автоматически)',
    rate_limit = 'слишком много запросов, подождите',
    storage_unavailable = 'хранилище временно недоступно',
    database_unavailable = 'база данных временно недоступна',
    message_too_long = 'сообщение слишком длинное',
    too_many_messages = 'слишком много сообщений, подождите',
    muted = 'вы заглушены',
    banned = 'вы заблокированы в чате',
    cooldown = 'кулдаун: подождите немного',
    flood = 'флуд-защита: подождите немного',
    too_fast = 'слишком быстро: подождите немного',
    spam = 'расценено как спам: подождите немного',
    slow_down = 'слишком часто: сбавьте темп',
    rate_limit_global = 'слишком часто: глобальный кулдаун сервера, подождите',
    admin_nick_protected = 'ник зарезервирован за администратором - используйте свой HWID',
}

local NET_ERRORS = {
	disabled            = 'мессенджер отключён',
	busy                = 'слишком много запросов, подождите',
	no_http             = 'HTTP-модуль недоступен',
	pcall_failed        = 'не удалось запустить запрос',
	compile_error       = 'ошибка подготовки запроса',
	thread_create_error = 'не удалось создать поток запроса',
	thread_start_error  = 'не удалось запустить поток запроса',
	thread_status_error = 'не удалось получить статус запроса',
	thread_get_error    = 'не удалось получить ответ сервера',
	timeout             = 'превышено время ожидания ответа',
	canceled            = 'запрос отменён',
	cancelled           = 'запрос отменён',
	failed              = 'запрос завершился ошибкой',
	bad_response        = 'некорректный ответ сервера',
	bad_action          = 'некорректное действие',
	queue_full          = 'очередь запросов переполнена',
	network             = 'ошибка сети',
}

local function ru_net_error(err)
	local key = tostring(err or '')
	if key == '' then return 'неизвестная ошибка' end
	return NET_ERRORS[key] or SERVER_ERRORS[key] or key
end

local function one_line(t)
    local s = tostring(t):gsub('[\r\n]+', '. '):gsub('%.%s*%.', '.'):gsub('%s+', ' ')
    return s:gsub('^%s+', ''):gsub('%s+$', '')
end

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
            if i + 2 > length or text:byte(i + 1) < 0x80 or text:byte(i + 1) > 0xBF or text:byte(i + 2) < 0x80 or text:byte(i + 2) > 0xBF then return false end
            local c1 = text:byte(i + 1)
            if c == 0xE0 and c1 < 0xA0 then return false end
            if c == 0xED and c1 > 0x9F then return false end
            i = i + 3
        elseif c >= 0xF0 and c <= 0xF4 then
            if i + 3 > length then return false end
            local c1 = text:byte(i + 1)
            local c2 = text:byte(i + 2)
            local c3 = text:byte(i + 3)
            if c1 < 0x80 or c1 > 0xBF then return false end
            if c2 < 0x80 or c2 > 0xBF then return false end
            if c3 < 0x80 or c3 > 0xBF then return false end
            if c == 0xF0 and c1 < 0x90 then return false end
            if c == 0xF4 and c1 > 0x8F then return false end
            i = i + 4
        else return false end
    end
    return true
end

local su8
local function trim(text) return (tostring(text or ''):gsub('^%s+', ''):gsub('%s+$', '')) end
local function utf8_cut(s, n)
    s = tostring(s)
    if #s <= n then return s end
    local cut = s:sub(1, n)
    local lead = cut:find('[\194-\244][\128-\191]*$')
    if lead then
        local seq = cut:sub(lead)
        local b = seq:byte(1)
        local need = (b < 0xE0 and 2) or (b < 0xF0 and 3) or 4
        if #seq < need then cut = cut:sub(1, lead - 1) end
    end
    return cut
end

function M.to_utf8(text)
    local value = tostring(text or '')
    if value == '' or is_utf8_string(value) then return value end
    return su8(value)
end

local function ru_system_text(t)
    local s = tostring(t)
    local low = s:lower()
    local best_key, best_val
    for k, v in pairs(SERVER_ERRORS) do
        if low == k or low:find('%f[%a_]' .. k .. '%f[^%a_]') then
            if not best_key or #k > #best_key then best_key, best_val = k, v end
        end
    end
    if best_val then
        local result = best_val
        if not is_utf8_string(result) then result = su8(result) end
        return result
    end
	local original = tostring(t)
	if not is_utf8_string(original) then
		return su8(original)
	end
	return original
end

local function ru_event_text(t)
	local s = tostring(t or '')
	if s:match('^[%w_]+$') then return ru_system_text(s) end
	return M.to_utf8(s)
end

local notify_ok, notify_mod = pcall(require, 'arizona_notify')
M.notify = notify_ok and notify_mod or nil

local function notify_push(card)
	local n = M.notify
	if n and type(n.push) == 'function' then n.push(card) end
end

local function notify_cd(key, until_ts, label)
	local n = M.notify
	if n and type(n.cd) == 'function' then n.cd(key, until_ts, label) end
end

function M.toast(text, opts)
	opts = type(opts) == 'table' and opts or {}
	local body = tostring(text or '')
	if body == '' then return false end
	local n = M.notify
	if n and type(n.helper) == 'function' then
		n.helper({
			text = body,
			title = opts.title,
			tone = opts.tone,
			ttl = opts.ttl,
			key = opts.key,
			icon = opts.icon,
			chat = opts.chat == true,
			sound = opts.sound == true,
		})
		return true
	end
	if opts.chat ~= false then M.print(body) end
	return false
end

local function notif_on(key)
    local n = (ctx().settings and ctx().settings.notifications) or {}
    return n[key] ~= false
end

local function notice(text, kind)
    if not notif_on('messenger') then return end
    local final_text = M.to_utf8(tostring(text))
    M.notices = M.notices or {}
    local now = os.time()
    if kind == 'err' then
        notify_push({ kind = 'system', tone = 'err', key = 'e|' .. final_text, nick = '', title = M.to_utf8('Ошибка'), text = final_text, until_ts = now + 6 })
    end
    for _, n in ipairs(M.notices) do
        if n.text == final_text then
            n.until_ts = now + 6
            return
        end
    end
    table.insert(M.notices, { text = final_text, kind = kind or 'warn', until_ts = now + 6 })
    while #M.notices > 3 do table.remove(M.notices, 1) end
end

local REACT_ICONS = { 'HEART', 'THUMBS_UP', 'THUMBS_DOWN', 'FACE_LAUGH', 'FIRE', 'STAR' }
local AVATAR_ICONS = { 'FACE_SMILE', 'FACE_GRIN', 'STAR', 'CROWN', 'HEART', 'FIRE', 'ROCKET', 'SKULL', 'GHOST', 'TROPHY', 'THUMBS_UP', 'LIGHTBULB', 'BOMB', 'GIFT' }
M.AVATAR_ICONS = AVATAR_ICONS
M.user_avatars = M.user_avatars or {}
local AVATAR_ICON_SET = {}
for _, k in ipairs(AVATAR_ICONS) do AVATAR_ICON_SET[k] = true end

local function clamp255(v)
    v = tonumber(v) or 0
    if v < 0 then v = 0 elseif v > 255 then v = 255 end
    return math.floor(v + 0.5)
end

local function norm_color3(v)
    if type(v) == 'table' then
        if v[1] == nil then return nil end
        return { clamp255(v[1]), clamp255(v[2]), clamp255(v[3]) }
    end
    local r, g, b = tostring(v or ''):match('^%s*(%d+)%s*,%s*(%d+)%s*,%s*(%d+)%s*$')
    if not r then return nil end
    return { clamp255(r), clamp255(g), clamp255(b) }
end

local function norm_avatar(mode, icon, bg, fg, outline)
    local m = (tostring(mode or '') == 'icon') and 'icon' or 'letters'
    local ic = tostring(icon or '')
    if not AVATAR_ICON_SET[ic] then ic = 'FACE_SMILE' end
    local o = tonumber(outline) or 0
    o = math.max(0, math.min(3, o))
    return m, ic, norm_color3(bg), norm_color3(fg), o
end

local function avatar_sig_of(mode, icon, bg, fg, outline)
    return table.concat({
        tostring(mode), tostring(icon),
        bg and table.concat(bg, ',') or '',
        fg and table.concat(fg, ',') or '',
        tostring(outline)
    }, '|')
end

local _my_av_val, _my_av_at = nil, 0
function M.my_avatar()
    local t = os.clock()
    if _my_av_val and t - _my_av_at < 0.5 then
        local v = _my_av_val
        return v[1], v[2], v[3], v[4], v[5]
    end
    local m, ic, bg, fg, o = norm_avatar(M.avatar_mode, M.avatar_icon, M.avatar_bg, M.avatar_fg, M.avatar_outline)
    _my_av_val, _my_av_at = { m, ic, bg, fg, o }, t
    return m, ic, bg, fg, o
end

local function store_user_avatar(nick, item)
    if type(nick) ~= 'string' or nick == '' or type(item) ~= 'table' then return end
    if item.avatar_mode == nil and item.avatar_icon == nil and item.avatar_bg == nil then return end
    local m, ic, bg, fg, o = norm_avatar(item.avatar_mode, item.avatar_icon, item.avatar_bg, item.avatar_fg, item.avatar_outline)
    M.user_avatars[nick] = { mode = m, icon = ic, bg = bg, fg = fg, outline = o }
end

local function resolve_other_avatar(sender, message)
    if type(message) == 'table' then
        local av = message._av
        if av then return av[1], av[2], av[3], av[4], av[5] end
        if message.avatar_mode ~= nil or message.avatar_icon ~= nil or (message.avatar_bg ~= nil and message.avatar_bg ~= '') then
            local m, ic, bg, fg, o = norm_avatar(message.avatar_mode, message.avatar_icon, message.avatar_bg, message.avatar_fg, message.avatar_outline)
            message._av = { m, ic, bg, fg, o }
            return m, ic, bg, fg, o
        end
    end
    local ua = M.user_avatars[sender]
    if ua then return ua.mode, ua.icon, ua.bg, ua.fg, ua.outline end
    return 'letters', 'FACE_SMILE', nil, nil, 0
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

local http
function M.apply_reactions(map)
    if type(map) ~= 'table' then return end
    M.msg_reactions = M.msg_reactions or {}
    for mid, icons in pairs(map) do
        if type(icons) ~= 'table' then
            M.msg_reactions[tonumber(mid) or mid] = nil
        else
            local out = {}
        for icon, data in pairs(icons) do
            if type(data) == 'table' then
                local nn = tonumber(data.n or data.count) or 0
                if nn > 0 then out[icon] = { n = nn, mine = data.mine == true or data.mine == 1 } end
            elseif type(data) == 'number' and data > 0 then
                out[icon] = { n = data, mine = false }
            end
        end
        M.msg_reactions[tonumber(mid) or mid] = out
        end
    end
end

function M.toggle_reaction(id, icon, server)
    local mid = tonumber(id) or 0
    if mid <= 0 or not M.enabled then return end
    local srv = tonumber(server) or tonumber(M.get_server()) or 1
    http('POST', '/messages/reactions', { message_id = mid, server = srv, icon = tostring(icon or '') }, function(data)
        if type(data) == 'table' and data.ok == true then
            M.apply_reactions({ [mid] = data.reactions })
        elseif type(data) == 'table' and data.error then
            local e = SERVER_ERRORS[tostring(data.error)]
            e = e and su8(e) or ru_system_text(data.error)
            notice(su8('Не удалось поставить реакцию: ') .. M.to_utf8(e), 'err')        end
    end, function(err) M.last_error = tostring(err or '') end, M.session_headers(), true)
end

function M.report_message(msg)
    if type(msg) ~= 'table' then return false end
    local mid = tonumber(msg.id) or 0
    if mid <= 0 then return false end
    if msg.deleted then
        M.toast('Это сообщение уже удалено.', { tone = 'warn', title = 'Жалоба', icon = 'TRASH_CAN', chat = true })
        return false
    end
    local my = M.get_nick()
    if my ~= '' and tostring(msg.sender or '') == my then
        M.toast('На своё сообщение жаловаться не нужно.', { tone = 'warn', title = 'Жалоба', icon = 'FLAG' })
        return false
    end
    local now = os.time()
    local left = 30 - (now - (M._last_report_at or 0))
    if left > 0 then
        M.toast('Жалобу можно отправить раз в 30 секунд. Подождите ' .. left .. ' с.', { tone = 'warn', title = 'Жалоба', icon = 'CLOCK' })
        return false
    end
    M._last_report_at = now
    local payload = {
        kind = 'message', message_id = mid,
        server = tonumber(msg.server) or tonumber(M.get_server()) or 1,
        sender = tostring(msg.sender or ''), text = tostring(msg.text or ''),
        problem = 'Жалоба на сообщение в мессенджере', actions = '',
        version = ctx().version or '2.0.0',
        channel = (ctx().settings and ctx().settings.general and ctx().settings.general.beta_tester) and 'beta' or 'stable',
    }
    M.send_report(payload, function(ok, data)
        if ok then
            M.toast('Жалоба отправлена модератору.', { tone = 'ok', title = 'Жалоба', icon = 'FLAG', chat = true })
        else
            local code = type(data) == 'table' and data.error or nil
            if code == 'rate_limit' then M._last_report_at = os.time() end
            M.toast('Жалоба не отправлена: ' .. ru_net_error(code or 'network'), { tone = 'err', title = 'Жалоба', icon = 'TRIANGLE_EXCLAMATION', ttl = 10 })
        end
    end)
    return true
end

function M.send_report(payload, callback, _retry)
    if type(payload) ~= 'table' then return false end
    payload.kind = payload.kind == 'message' and 'message' or 'support'
    payload.server = tonumber(payload.server) or tonumber(M.get_home_server()) or 1
    payload.version = payload.version or ctx().version or '2.0.0'
    payload.channel = payload.channel or ((ctx().settings and ctx().settings.general and ctx().settings.general.beta_tester) and 'beta' or 'stable')
    http('POST', '/reports', payload, function(data)
    if type(data) == 'table' and data.error == 'unauthorized' and not _retry then
    M.handle_unauthorized(function() M.send_report(payload, callback, true) end)
    return
    end
    local ok = type(data) == 'table' and data.ok == true
    if type(callback) == 'function' then pcall(callback, ok, data) end
    end, function(err)
    M.last_error = tostring(err or '')
    if type(callback) == 'function' then pcall(callback, false, { error = tostring(err or '') }) end
    end, M.session_headers(), true)
    return true
end

function M.fetch_reports(callback)
    if not M.enabled then return false end
    http('GET', '/reports?mine=1', nil, function(data)
    if type(callback) == 'function' then pcall(callback, type(data) == 'table' and data.reports or {}) end
    end, function(err) M.last_error = tostring(err or '') end, M.session_headers())
    return true
end

function M.fetch_admin_reports(callback)
    http('GET', '/admin/reports', nil, function(data)
    if type(callback) == 'function' then pcall(callback, type(data) == 'table' and data.reports or {}) end
    end, function(err) M.last_error = tostring(err or '') end, M.session_headers())
    return true
end

function M.set_report_status(id, status, callback)
    http('POST', '/admin/reports/status', { id = tonumber(id) or 0, status = tostring(status or 'new') }, function(data)
    if type(callback) == 'function' then pcall(callback, type(data) == 'table' and data.ok == true, data) end
    end, function(err) M.last_error = tostring(err or '') end, M.session_headers(), true)
end

function M.set_pin(id, pinned)
    local mid = tonumber(id) or 0
    if mid <= 0 then return false end
    local srv = tonumber(M.get_server()) or 1
    for _, m in ipairs(M.messages) do if m.id == mid then srv = tonumber(m.server) or srv; break end end
    http('POST', '/messages/pin', { message_id = mid, server = srv, pinned = pinned ~= false }, function(data)
    if type(data) == 'table' and data.ok == true then
    if data.pinned then
        M.pinned = { id = data.pinned.id, sender = data.pinned.sender, text = M.expand_mentions(M.to_utf8(tostring(data.pinned.text or ''))), timestamp = data.pinned.timestamp, server = srv }
        else M.pinned = nil end
    else
        notice('Не удалось изменить закрепление', 'err')
    end
    end, function(err) M.last_error = tostring(err or '') end, M.session_headers(), true)
    return true
end
M.pinned = nil
M.avatar_mode = M.avatar_mode or 'letters'
M.avatar_icon = M.avatar_icon or 'FACE_SMILE'
M.avatar_outline = M.avatar_outline or 1.0

local SU8_CACHE, SU8_CACHE_N = {}, 0
su8 = function(v)
    if type(v) ~= 'string' then
        if v == nil then return '' end
        v = tostring(v)
    end
    if v == '' then return '' end
    if not v:find('[\128-\255]') then return v end
    if #v <= 128 then
        local c = SU8_CACHE[v]
        if c then return c end
        local u8 = ctx().u8
        if not u8 then return v end
        local ok, r = pcall(u8, v)
        local res = (ok and r) or v
        if SU8_CACHE_N >= 2048 then SU8_CACHE, SU8_CACHE_N = {}, 0 end
        SU8_CACHE[v] = res
        SU8_CACHE_N = SU8_CACHE_N + 1
        return res
    end
    local u8 = ctx().u8
    if not u8 then return v end
    local ok, r = pcall(u8, v)
    return (ok and r) or v
end

local u8_decode
local function to_cp1251(t)
    local u8 = ctx().u8
    if not u8 or not u8.decode then return t end
    local f = u8_decode(); 
    local ok, r = false, nil; if f then ok, r = pcall(f, u8, t) end
    return (ok and type(r) == 'string' and r ~= '') and r or t
end
local function to_clip(t)
    local clean = tostring(t)
        :gsub('[\238\239][\128-\191][\128-\191]', '')
        :gsub('[\240-\244][\128-\191][\128-\191][\128-\191]', '')
    return to_cp1251(clean)
end

local ignore = {[')']=true,['))']=true,['(']=true,['((']=true,['q']=true,['<3']=true}
local function apply_rp_format(msg)
    if type(msg) ~= 'string' or msg == '' or ignore[msg] then return msg end
    local s = ctx().settings
    if not (s and s.general and s.general.rp_chat == true) or type(string.rupper) ~= 'function' then return msg end
    local u8 = ctx().u8
    local cp = msg
    local decode_failed = false
    if u8 then
        local f = u8_decode(); 
        local ok, dec = false, nil; if f then ok, dec = pcall(f, u8, msg) end
        if ok and type(dec) == 'string' and dec ~= '' then cp = dec else decode_failed = true end
    end
    if not decode_failed then
        cp = cp:sub(1, 1):rupper() .. cp:sub(2)
    end
    if not cp:match('[.!?]$') then cp = cp .. '.' end
    return (u8 and not decode_failed and su8(cp)) or cp
end

local INPUT_BUF = 4096
local function ensure_input()
    if not ffi_ok then return false end
    if M.input and ffi.sizeof(M.input) >= INPUT_BUF then return true end
    local im = ctx().imgui
    if not im then return false end
        M.input = im.new.char[INPUT_BUF]('')
    return true
end

local function input_text()
	if not ffi_ok or not M.input then return '' end
	local n = ffi.sizeof(M.input)
	if n < 1 then return '' end
	return (ffi.string(M.input, n):match('^[^%z]*') or '')
end

local function insert_to_input(utf8_text)
    if not ensure_input() then return end
    if not M.input then
		local im = ctx().imgui
		if not im then return end
		M.input = im.new.char[4096]('')
	end
    local current = input_text()
    local addition = (current ~= '' and not current:match('%s$') and ' ' or '') .. utf8_text .. ' '
    local new_text = utf8_cut(current .. addition, 4000)
    ffi.fill(M.input, ffi.sizeof(M.input), 0)
    ffi.copy(M.input, new_text)
    M.input_gen = (M.input_gen or 0) + 1
end

local _u8_decode_fn = nil
u8_decode = function()
	if _u8_decode_fn then return _u8_decode_fn end
	local u8 = ctx().u8
	if not u8 then return nil end
	local ok, f = pcall(function() return u8.decode end)
	if ok and type(f) == 'function' then _u8_decode_fn = f end
	return _u8_decode_fn
end

local function decode_json(text)
	if type(text) ~= 'string' or text == '' then return nil end
	if dkjson_ok and dkjson and type(dkjson.decode) == 'function' then
		local data = dkjson.decode(text)
		if type(data) == 'table' then return data end
	end
	return nil
end

local function utf8_deep(value, seen)
    if type(value) == 'string' then return M.to_utf8(value) end
    if type(value) ~= 'table' then return value end
    seen = seen or {}
    if seen[value] then return seen[value] end
    local out = {}
    seen[value] = out
    for k, v in pairs(value) do
        local key = type(k) == 'string' and M.to_utf8(k) or k
        out[key] = utf8_deep(v, seen)
    end
    return out
end

local function encode_json(data, pretty)
	data = utf8_deep(data)
	if dkjson_ok and dkjson and type(dkjson.encode) == 'function' then
		local text = dkjson.encode(data, pretty and { indent = true } or nil)
		if type(text) == 'string' then return text end
	end
	return ''
end

local NET_CFG_VERSION = 2
local NET_DEFAULTS = {
	server = 0,
	hwid = '',
	chat_crowns = true,
	chat_nick_color = '{FFD700}',
	show_avatars = true,
	hide_system = false,
	room_last_ids = {},
	cleared_rooms = {},
	avatar_mode = 'letters',
	avatar_icon = 'FACE_SMILE',
	avatar_outline = 1.0,
}

local NET_REMOVED = {
	last_cleared_at = true,
	last_id = true,
	last_system_id = true,
}

local NET_KNOWN = { cfg_version = true, avatar_bg = true, avatar_fg = true }
for k in pairs(NET_DEFAULTS) do NET_KNOWN[k] = true end

local AUX_TMP      = '.tmp'
local AUX_ROLLBACK = '.rollback'
local AUX_GOOD     = '.good'
local AUX_CORRUPT  = '.corrupt'

local function cfg_file() return config_path() end

local function cfg_name()
	return cfg_file():match('([^/\\]+)$') or 'HelperNetwork.json'
end

local function backup_dir()
	local base = tostring(ctx().config_dir or '')
	if base == '' then return '' end
	return base .. '/Backup/Other'
end

local function file_size(p)
  local f = io.open(p, 'rb')
  if not f then return -1 end
  local n = f:seek('end')
  f:close()
  return tonumber(n) or -1
end

local function copy_file_raw(src, dst)
	return (pcall(function()
		local f = io.open(src, 'rb'); if not f then error('src') end
		local t = f:read('*a') or ''; f:close()
		local g = io.open(dst, 'wb'); if not g then error('dst') end
		g:write(t); g:close()
	end))
end

local function ensure_backup_dir()
	local dir = backup_dir()
	if dir == '' then return false end
	if doesDirectoryExist(dir) then return true end
	if type(ctx().ensure_backup_dir) == 'function' then
		pcall(ctx().ensure_backup_dir, cfg_file())
	end
	if not doesDirectoryExist(dir) then pcall(createDirectory, dir) end
	return doesDirectoryExist(dir)
end

local function backups_on()
	local be = ctx().backups_enabled
	if type(be) ~= 'function' then return false end
	local ok, res = pcall(be)
	return ok and res == true
end

local function aux_in(dir, suffix)
	if dir == '' then return cfg_file() .. suffix end
	return dir .. '/' .. cfg_name() .. suffix
end

local function aux_path(suffix)
	local dir = backups_on() and backup_dir() or tostring(ctx().config_dir or '')
	return aux_in(dir, suffix)
end

local function aux_all(suffix)
	local primary = aux_path(suffix)
	local legacy = aux_in(backup_dir(), suffix)
	if legacy == primary then return { primary } end
	return { primary, legacy }
end

local function remove_aux(...)
	for _, suffix in ipairs({ ... }) do
		for _, p in ipairs(aux_all(suffix)) do pcall(os.remove, p) end
	end
end

local function prune_backup_dirs()
	if backups_on() then return end
	local base = tostring(ctx().config_dir or '')
	if base == '' then return end
	pcall(removeDirectory, base .. '/Backup/Other')
	pcall(removeDirectory, base .. '/Backup')
end

local function relocate_legacy_aux()
	if not backups_on() then return false end
	local live, dir = cfg_file(), backup_dir()
	if dir == '' then return false end
	local map = {
		['.tmp']     = AUX_TMP,
		['.bak']     = AUX_ROLLBACK,
		['.good']    = AUX_GOOD,
		['.corrupt'] = AUX_CORRUPT,
	}
	local moved = false
	for old_suffix, new_suffix in pairs(map) do
		local old = live .. old_suffix
		if doesFileExist(old) then
			ensure_backup_dir()
			local new = aux_path(new_suffix)
			if doesFileExist(new) then
				pcall(os.remove, old)
			else
				local ok = pcall(os.rename, old, new)
				if not ok or not doesFileExist(new) then
					if copy_file_raw(old, new) then pcall(os.remove, old) end
				end
			end
			moved = true
		end
	end
	return moved
end

local function net_merge_defaults(default, loaded)
	local changed = false
	for k, v in pairs(default) do
		if type(v) == 'table' then
			if type(loaded[k]) ~= 'table' then loaded[k] = {}; changed = true end
			if net_merge_defaults(v, loaded[k]) then changed = true end
		elseif loaded[k] == nil then
			loaded[k] = v; changed = true
			print('В HelperNetwork.json добавлено: ' .. k .. ' = ' .. tostring(v))
		end
	end
	return changed
end

local function same_color(a, b)
	if a == nil or b == nil then return a == b end
	return a[1] == b[1] and a[2] == b[2] and a[3] == b[3]
end

local function migrate_net_config(c)
	local changed = false
	local m, ic, bg, fg, o = norm_avatar(c.avatar_mode, c.avatar_icon, c.avatar_bg, c.avatar_fg, c.avatar_outline)
	if c.avatar_mode ~= m then c.avatar_mode = m; changed = true end
	if c.avatar_icon ~= ic then c.avatar_icon = ic; changed = true end
	if c.avatar_outline ~= o then c.avatar_outline = o; changed = true end
	if not same_color(c.avatar_bg, bg) then c.avatar_bg = bg; changed = true end
	if not same_color(c.avatar_fg, fg) then c.avatar_fg = fg; changed = true end
	if type(c.cleared_rooms) ~= 'table' then c.cleared_rooms = {}; changed = true end
	local legacy = c.last_cleared_at
	if type(legacy) == 'string' and legacy ~= '' then
		local key = tostring(tonumber(c.server) or 1)
		if type(c.cleared_rooms[key]) ~= 'string' or c.cleared_rooms[key] == '' then
			c.cleared_rooms[key] = legacy
		end
		c.last_cleared_at = nil
		changed = true
	end
	for k in pairs(NET_REMOVED) do
		if c[k] ~= nil then c[k] = nil; changed = true end
	end
	if (tonumber(c.cfg_version) or 0) < NET_CFG_VERSION then
		c.cfg_version = NET_CFG_VERSION
		changed = true
	end
	return changed
end

local function read_config()
	local path = cfg_file()
	if path == '/HelperNetwork.json' then return {} end
	relocate_legacy_aux()
	local function rd(p)
		if type(p) ~= 'string' or p == '' or not doesFileExist(p) then return nil end
		local f = io.open(p, 'rb'); if not f then return nil end
		local t = f:read('*a') or ''; f:close()
		return decode_json(t)
	end
	local function rd_any(suffix)
		for _, p in ipairs(aux_all(suffix)) do
			local t = rd(p)
			if t then return t end
		end
		return nil
	end
	local c, from = rd(path), 'main'
	if not c then c, from = rd_any(AUX_TMP), 'tmp' end
	if not c then c, from = rd_any(AUX_GOOD), 'good' end
	if not c then c, from = rd_any(AUX_ROLLBACK), 'rollback' end
	if not c then
		if doesFileExist(path) then
			local dst = aux_path(AUX_CORRUPT)
			local ddir = dst:match('^(.+)[/\\][^/\\]+$')
			if ddir and not doesDirectoryExist(ddir) then pcall(createDirectory, ddir) end
			pcall(os.remove, dst)
			pcall(os.rename, path, dst)
		end
		c, from = {}, nil
	end
	local on = backups_on()
	if from == 'main' and on then
		ensure_backup_dir()
		copy_file_raw(path, aux_path(AUX_GOOD))
	end
	if not on then
		remove_aux(AUX_GOOD, AUX_ROLLBACK)
	end
	local file_ver = tonumber(c.cfg_version) or 0
	local ch = net_merge_defaults(NET_DEFAULTS, c)
	if migrate_net_config(c) then ch = true end
	M._cfg_extra = {}
	if file_ver > NET_CFG_VERSION then
		for k, v in pairs(c) do
			if not NET_KNOWN[k] and not NET_REMOVED[k] then M._cfg_extra[k] = v end
		end
	else
		for k in pairs(c) do
			if not NET_KNOWN[k] then c[k] = nil; ch = true end
		end
	end
	M._cfg_need_write = ch or (from ~= nil and from ~= 'main')
	prune_backup_dirs()
	return c
end

function M.config_file() return cfg_file() end

function M.save_config(force)
	if M.ctx == nil then return false end
	M.save_room_state()
	local m, i, b, f, o = M.my_avatar()
	local sig = avatar_sig_of(m, i, b, f, o)
	if M._avatar_sig ~= nil and M._avatar_sig ~= sig then M._avatar_dirty = true end
	M._avatar_sig = sig
	local now = os.time()
	if not force and M._cfg_last_write and now - M._cfg_last_write < 2 then return false end
	local path = cfg_file()
	if path == '/HelperNetwork.json' then return false end
	local data = {}
	if type(M._cfg_extra) == 'table' then
		for k, v in pairs(M._cfg_extra) do data[k] = v end
	end
	data.cfg_version        = NET_CFG_VERSION
	data.server             = tonumber(M.server) or 1
	data.hwid               = M.hwid or ''
	data.chat_crowns        = M.chat_crowns ~= false
	data.chat_nick_color    = M.chat_nick_color or '{FFD700}'
	data.show_avatars       = M.show_avatars ~= false
	data.hide_system        = M.hide_system == true
	data.room_last_ids      = type(M.room_last_ids) == 'table' and M.room_last_ids or {}
	data.cleared_rooms      = type(M.cleared_rooms) == 'table' and M.cleared_rooms or {}
	data.avatar_mode, data.avatar_icon, data.avatar_outline = m, i, o
	data.avatar_bg, data.avatar_fg = b, f
	local text = encode_json(data, true)
	if text == '' then return false end
	local on = backups_on()
	local tmp = aux_path(AUX_TMP)
	local tmp_dir = tmp:match('^(.+)[/\\][^/\\]+$')
	if tmp_dir and not doesDirectoryExist(tmp_dir) then pcall(createDirectory, tmp_dir) end
    local fh = io.open(tmp, 'wb')
    if not fh then return false end
    local wok = fh:write(text)
    local cok = fh:close()
    if not wok or cok == false or file_size(tmp) ~= #text then
        pcall(os.remove, tmp)
        prune_backup_dirs()
        return false
    end
    local had_old = doesFileExist(path)
    local rolled = false
    if had_old then
        pcall(os.remove, aux_path(AUX_ROLLBACK))
        rolled = os.rename(path, aux_path(AUX_ROLLBACK))
    end
    local moved = os.rename(tmp, path)
    if not moved then
        local ok_copy, copied = pcall(copy_file_raw, tmp, path)
        if ok_copy and copied and file_size(path) == #text then
        moved = true
        pcall(os.remove, tmp)
        end
    end
    if not moved then
        if rolled then pcall(os.rename, aux_path(AUX_ROLLBACK), path) end
        return false
    end
	if not on then
		if rolled then pcall(os.remove, aux_path(AUX_ROLLBACK)) end
		pcall(os.remove, aux_path(AUX_GOOD))
	end
	M._cfg_last_write = now
	M._cfg_need_write = false
	if on then
		local bf = ctx().backup_file_for
		if type(bf) == 'function' then
			pcall(function()
				local dst = bf(path)
				if type(dst) ~= 'string' or dst == '' then return end
				if type(ctx().copy_file) == 'function' then
					ctx().copy_file(path, dst)
				else
					ensure_backup_dir()
					copy_file_raw(path, dst)
				end
			end)
		end
	else
		prune_backup_dirs()
	end
	return true
end

local function make_hwid()
	if IS_MOBILE then
		local mobile_ok, android_id = pcall(function()
			local envu = require('android.jnienv-util')
			envu.LooperPrepare()
			local activity = require('android.jni-raw').activity
			local resolver = envu.CallObjectMethod(activity, 'getContentResolver', '()Landroid/content/ContentResolver;')
			local setting = envu.GetStaticObjectField('android/provider/Settings$Secure', 'ANDROID_ID', 'Ljava/lang/String;')
			local value = envu.CallStaticObjectMethod('android/provider/Settings$Secure', 'getString', '(Landroid/content/ContentResolver;Ljava/lang/String;)Ljava/lang/String;', resolver, setting)
			return envu.FromJString(value)
		end)
		if mobile_ok and android_id and tostring(android_id) ~= '' then
			return 'AH-MOBILE-' .. tostring(android_id)
		end
		return 'AH-MOBILE-UNKNOWN-' .. tostring(math.random(1e9))
	end
	local serial = ''
	if ffi_ok then
		pcall(function()
			local value = ffi.new('unsigned long[1]')
			if ffi.C.GetVolumeInformationA('C:\\', nil, 0, value, nil, nil, nil, 0) ~= 0 then
				serial = string.format('%08X', tonumber(value[0]) or 0)
			end
		end)
	end
	local name = ''
	pcall(function()
		if type(getComputerName) == 'function' then name = tostring(getComputerName() or '') end
	end)
	name = name:gsub('[^%w]', ''):sub(1, 24)
	if serial == '' then serial = 'UNKNOWN' end
	if name == '' then name = 'PC' end
	return 'AH-' .. serial .. '-' .. name
end

local function current_server_name()
    local f = ctx().get_server_name or _G.server_name_safe
    if type(f) == 'function' then
        local n = f()
        if type(n) == 'string' then return n end
    end
    if type(_G.sampGetCurrentServerName) == 'function' then
        local n = _G.sampGetCurrentServerName()
        if type(n) == 'string' then return n end
    end
    return ''
end

local function detect_server()
    local low = current_server_name():lower()
    if low:find('arizona', 1, true) == nil then
        return '0'
    end
    if isSampAvailable() then
        local value = (type(getServerNumber) == 'function') and getServerNumber() or nil
        if type(value) == 'string' and value ~= '' and value ~= '00' then return value end
    end
    local srv = tonumber(M.server) or 1
    return srv < 10 and string.format('0%d', srv) or tostring(srv)
end

local _detect_raw = detect_server
local _srv_val, _srv_at = nil, 0
detect_server = function()
	local t = os.clock()
	if _srv_val == nil or t - _srv_at > 1 then
		_srv_val, _srv_at = _detect_raw(), t
	end
	return _srv_val
end

function M.get_home_server()
	return detect_server()
end

function M.get_server()
	if M.admin_lobby then
		return tostring(M.admin_lobby) == '00' and '900' or M.admin_lobby
	end
	return detect_server()
end

function M.get_room_key()
    return tostring(M.get_server())
end

function M.load_room_state()
    local key = M.get_room_key()
    M.last_id = tonumber(M.room_last_ids[key .. '_id']) or 0
    M.last_system_id = tonumber(M.room_last_ids[key .. '_sys']) or 0
end

function M.save_room_state()
    local key = M.get_room_key()
    M.room_last_ids[key .. '_id'] = M.last_id
    M.room_last_ids[key .. '_sys'] = M.last_system_id
end

function M.status()
	if M.disabled then return 'disabled' end
	if not M.enabled then return 'unavailable' end
	if M.online and M.session ~= '' then return 'online' end
	if M.session ~= '' then return 'stale' end
	return 'offline'
end

function M.is_cross()
	return tostring(M.get_server()) == '900'
end

local function norm_server(value)
    local n = tonumber(value)
    if not n or n < 1 then return '' end
    return n < 10 and string.format('0%d', n) or tostring(n)
end

local function server_tag_for(nick, srv_override)
	local is_admin = M.admin_users[nick] == true or (nick ~= '' and nick == M.get_nick() and M.is_admin())
	if is_admin then return '' end
	local srv = srv_override or ((nick ~= '' and nick == M.get_nick()) and M.get_home_server() or (M.user_servers[nick] or ''))
	if srv == '' or srv == tostring(M.get_server()) then return '' end
	return ' [' .. srv .. ']'
end

function M.get_nick()
    local use_game = type(getGameTimer) == 'function'
    local now = use_game and (getGameTimer() / 1000) or os.time()
    if M._nick_cache ~= nil and M._nick_base == use_game and (now - (M._nick_cache_at or 0)) < 0.25 then
        return M._nick_cache
    end
    local result = M.nick
    if isSampAvailable() then
        local ok_spawn, spawned = pcall(sampIsLocalPlayerSpawned)
        if ok_spawn and spawned then
            local ok_call, res, id = pcall(sampGetPlayerIdByCharHandle, PLAYER_PED)
            if ok_call and res and type(id) == 'number' and id >= 0 then
                local ok_nick, nick = pcall(sampGetPlayerNickname, id)
                if ok_nick and type(nick) == 'string' and nick ~= '' then result = nick end
            end
        end
    end
    M._nick_cache, M._nick_cache_at, M._nick_base = result, now, use_game
    return result
end

local MENTION_MAX_CHARS = 256
local function utf16_len(s)
    local n = 0
    for i = 1, #s do
        local b = s:byte(i)
        if b >= 0xF0 then n = n + 2
        elseif b < 0x80 or b >= 0xC0 then n = n + 1 end
    end
    return n
end

local function mention_my_id()
    if type(ctx().get_my_id) == 'function' then
        local ok, id = pcall(ctx().get_my_id)
        id = ok and tonumber(id) or nil
        if id and id >= 0 then return id end
    end
    local ok, id = pcall(function() return select(2, sampGetPlayerIdByCharHandle(PLAYER_PED)) end)
    id = ok and tonumber(id) or nil
    if id and id >= 0 then return id end
    local mod = ctx().module
    return tonumber(mod and mod.MOBILE_PLAYER_ID) or -1
end

local function mention_my_nick()
    local n = tostring(M.get_nick() or ''):gsub('{%x%x%x%x%x%x}', ''):gsub('^%s+', ''):gsub('%s+$', '')
    if n == '' then n = tostring(M.player_data().nick or '') end
    return n
end

local function mention_nick_by_id(id)
    id = tonumber(id)
    if not id or id < 0 or id > 999 then return nil end
    if id == mention_my_id() then
        local n = mention_my_nick()
        if n ~= '' then return n end
    end
    local ok, connected = pcall(sampIsPlayerConnected, id)
    if not ok or not connected then return nil end
    local ok2, nick = pcall(sampGetPlayerNickname, id)
    if ok2 and type(nick) == 'string' then
        nick = nick:gsub('{%x%x%x%x%x%x}', '')
        if nick ~= '' then return nick end
    end
    return nil
end

function M.expand_mentions(text, limit)
	if type(text) ~= 'string' then return text, 0 end
    if not text:find('@', 1, true) then return text, 0 end
    if tostring(M.get_server()) == '900' then return text, 0 end
    local base, added, count = utf16_len(text), 0, 0
    local out = (' ' .. text):gsub('([^%w_])@(%d+)%f[^%w_]', function(pre, digits)
        local nick = mention_nick_by_id(digits)
        if not nick then return pre .. '@' .. digits end
        local delta = utf16_len(nick) - #digits
        if limit and (base + added + delta) > limit then return pre .. '@' .. digits end
        added = added + delta
        count = count + 1
        return pre .. '@' .. nick
    end)
    return out:sub(2), count
end

local function mention_kind(text)
    local low = ' ' .. tostring(text):gsub('{%x%x%x%x%x%x}', ''):lower()
	if low:find('[^%w_]@all%f[^%w_]') then return 'all' end
    local nick = mention_my_nick():lower()
    if nick ~= '' then
        local esc = nick:gsub('%p', '%%%p')
        if low:find('[^%w_]@' .. esc .. '%f[^%w_]') then return 'nick' end
    end
    local id = mention_my_id()
    if id >= 0 and low:find('[^%w_]@' .. id .. '%f[^%w_]') then return 'id' end
    if tostring(M.get_server()) ~= '900' then
        local mode = M.fraction_mode()
        if type(mode) == 'string' and mode ~= 'none' then
            for _, m in ipairs(MENTION_MODES) do
                if m == mode and low:find('[^%w_]@' .. m .. '%f[^%w_]') then return 'mode' end
            end
        end
    end
    return nil
end
M.mention_kind = mention_kind

local http_busy, http_busy_at = false, 0
local http_pending = {}
local function http_drain()
	if http_busy then
		if http_busy_at > 0 and os.time() - http_busy_at > 35 then http_busy = false
		else return end
	end
	local job = table.remove(http_pending, 1)
	if not job then return end
	http(job[1], job[2], job[3], job[4], job[5], job[6], job[7])
end

http = function(method, path, body, on_ok, on_error, extra_headers, priority)
	if not M._on_net_thread then
		return M.queue_task(0, function()
			http(method, path, body, on_ok, on_error, extra_headers, priority)
		end)
	end
	if not M.enabled or M.base_url == '' then
		if type(on_error) == 'function' then pcall(on_error, 'disabled') end
		return false
	end
	if http_busy then
		if #http_pending >= 16 then
			if type(on_error) == 'function' then on_error('busy') end
			return false
		end
		table.insert(http_pending, { method, path, body, on_ok, on_error, extra_headers, priority })
		return true
	end
	http_busy, http_busy_at = true, os.time()
	local headers = { ['Content-Type'] = 'application/json' }
	if type(extra_headers) == 'table' then
		for k, v in pairs(extra_headers) do headers[k] = v end
	end
	if M.session ~= '' then
		local p = tostring(path)
		if not (p:find('/heartbeat', 1, true) or p:find('/news/', 1, true)) then
			headers['X-Session'] = M.session
		end
	end
	local args = { timeout = 8, headers = headers }
	if body ~= nil then args.data = encode_json(body) end
    local req = ctx().asyncHttpRequest
    if type(req) ~= 'function' then
        http_busy = false
        if type(on_error) == 'function' then pcall(on_error, 'no_http') end
        return false
    end
    local ok_call = pcall(req, method, M.base_url .. path, args, function(response)
        http_busy = false
        local data = decode_json(response and response.text or '')
		local is_rate = type(data) == 'table' and (data.error == 'rate_limit' or data.error == 'rate_limit_global')
		if not is_rate then
			M.backoff_sec = 30
			M.backoff_until = 0
		end
        if type(on_ok) == 'function' then pcall(on_ok, data, response) end
    end, function(err)
        http_busy = false
        if type(on_error) == 'function' then pcall(on_error, err) end
    end)
    if not ok_call then
        http_busy = false
        if type(on_error) == 'function' then pcall(on_error, 'pcall_failed') end
        return false
    end
    return true
end

local _tz_offset, _tz_at = nil, 0
local function tz_offset()
	local now = os.time()
	if _tz_offset == nil or (now - _tz_at) > 60 then
		_tz_offset = now - os.time(os.date('!*t', now))
		_tz_at = now
	end
	return _tz_offset
end

local function parse_iso_time(value)
    local year, month, day, hour, minute, second = tostring(value or ''):match('(%d%d%d%d)%-(%d%d)%-(%d%d)T(%d%d):(%d%d):(%d%d)')
    if not year then year, month, day, hour, minute, second = tostring(value or ''):match('(%d%d%d%d)%-(%d%d)%-(%d%d) (%d%d):(%d%d):(%d%d)') end
    if not year then return 0 end
    local stamp = os.time({ year = tonumber(year), month = tonumber(month), day = tonumber(day), hour = tonumber(hour), min = tonumber(minute), sec = tonumber(second) })
    local result = math.floor((tonumber(stamp) or 0) + tz_offset())
    if result <= 0 or result > 4102444800 then return 0 end
    return result
end

function M.format_remaining(seconds)
	local value = math.max(0, math.floor(tonumber(seconds) or 0))
	M._fmt_cache = M._fmt_cache or {}
	local cached = M._fmt_cache[value]
	if cached then return cached end
	local str
    if value >= 86400 then str = math.floor(value / 86400) .. ' д ' .. math.floor((value % 86400) / 3600) .. ' ч'
    elseif value >= 3600 then str = math.floor(value / 3600) .. ' ч ' .. math.floor((value % 3600) / 60) .. ' мин'
	else str = math.floor(value / 60) .. ' мин ' .. (value % 60) .. ' сек' end
	local out = tostring(ctx().u8 and ctx().u8(str) or str)
	if M._fmt_cache_n and M._fmt_cache_n > 4096 then M._fmt_cache = {}; M._fmt_cache_n = 0 end
	M._fmt_cache[value] = out
	M._fmt_cache_n = (M._fmt_cache_n or 0) + 1
	return out
end

function M.fetch_users(priority)
    if not M.enabled then return end
    if not priority and os.time() - M.last_fetch_users < 5 then return end
    M.last_fetch_users = os.time()
    local requested_server = tostring(M.get_server())
    http('GET', '/users?server=' .. requested_server, nil, function(data)
        if type(data) ~= 'table' then return end
        if data.error == 'unauthorized' then
            M.handle_unauthorized(function() M.fetch_users(true) end)
            return
        end
        if data.error then return end
        if requested_server ~= tostring(M.get_server()) then return end
        M.users, M.all_users, M.online_any = {}, {}, {}
        for _, item in ipairs(data.users or {}) do
            if type(item) == 'table' and type(item.nick) == 'string' then
                local nick = item.nick
                local online = (item.online == 1 or item.online == true)
                local is_admin_user = (item.admin == 1 or item.admin == true)
                local user_srv = norm_server(item.home or item.server)
                local user_dev = tostring(item.device or '')
                local user_frac = M.to_utf8(tostring(item.fraction_tag or item.mode or ''))
                local user_lib_ver = tostring(item.lib_version or '')
                local user_use_days = tonumber(item.use_days) or 0
                local user_first_use = tostring(item.first_use_day or '')
                if user_srv ~= '' then M.user_servers[nick] = user_srv end
                if user_dev ~= '' then M.user_devices[nick] = user_dev end
                if user_frac ~= '' then M.user_fractions[nick] = user_frac end
                if user_lib_ver ~= '' then M.user_lib_versions[nick] = user_lib_ver end
                if user_use_days > 0 then M.user_use_days[nick] = user_use_days end
                if user_first_use ~= '' then M.user_first_use_days[nick] = user_first_use end
                store_user_avatar(nick, item)             
                local banned_flag = (item.banned == 1 or item.banned == true)
                if banned_flag then M.banned_users[nick] = true else M.banned_users[nick] = nil end
                M.mute_until[nick] = item.mute_until and parse_iso_time(item.mute_until) or 0
                M.ban_until[nick] = item.ban_until and parse_iso_time(item.ban_until) or 0               
                if online then
                    M.users[nick] = true
                    M.online_any[nick] = true
                end             
                table.insert(M.all_users, {
                    nick = nick, first_seen = tostring(item.first_seen or ''), last_seen = tostring(item.last_seen or ''),
                    online = online, admin = is_admin_user, server = user_srv, device = user_dev, fraction = user_frac,
                    lib_version = user_lib_ver, use_days = user_use_days, first_use_day = user_first_use,
                })
            end
        end
        M._users_rev = (M._users_rev or 0) + 1
    end, function(err) M.last_error = tostring(err or '') end, M.session_headers(), priority == true)
end

function M.generate_ad(text, callback)
    local value = M.to_utf8(tostring(text or ''))
    if value == '' then return false end
    if not M.enabled or M.base_url == '' then
        if type(callback) == 'function' then pcall(callback, nil, 'disabled') end
        return false
    end
    http('POST', '/ai/ad', { text = value, mode = 'button', hwid = M.hwid }, function(data)
        if type(callback) ~= 'function' then return end
        if type(data) == 'table' and data.ok and type(data.text) == 'string' and data.text ~= '' then
            pcall(callback, data.text, nil)
        else
            pcall(callback, nil, ru_net_error(type(data) == 'table' and data.error or 'bad_response'))
        end
    end, function(err)
        if type(callback) == 'function' then pcall(callback, nil, ru_net_error(err or 'network')) end
    end, nil, true)
    return true
end


function M.fetch_crowns(priority)
    if not M.enabled then return end
    if not priority and os.time() - M.last_fetch_crowns < 5 then return end
    M.last_fetch_crowns = os.time()
    local requested_server = tostring(M.get_server())
    http('GET', '/crowns?server=' .. requested_server, nil, function(data)
        if type(data) ~= 'table' then return end
        if data.error == 'unauthorized' then
            M.handle_unauthorized(function() M.fetch_crowns(true) end)
            return
        end
        if data.error then return end
        if requested_server ~= tostring(M.get_server()) then return end
        local crowns, admins = {}, {}
        local has_entries = false
        for _, item in ipairs(data.users or {}) do
            local nick = type(item) == 'table' and item.nick or nil
            if type(nick) == 'string' then
                has_entries = true
                crowns[nick] = true
                store_user_avatar(nick, item)
                if item.admin == 1 or item.admin == true then admins[nick] = true end
                if item.banned == 1 or item.banned == true then M.banned_users[nick] = true else M.banned_users[nick] = nil end
                M.mute_until[nick] = item.mute_until and parse_iso_time(item.mute_until) or 0
                M.ban_until[nick]  = item.ban_until  and parse_iso_time(item.ban_until)  or 0
                local cs = norm_server(item.home or item.server)
                if cs ~= '' then M.user_servers[nick] = cs end
                if item.device and tostring(item.device) ~= '' then M.user_devices[nick] = tostring(item.device) end
                local frac_tag = M.to_utf8(tostring(item.fraction_tag or item.mode or ''))
                if frac_tag ~= '' then M.user_fractions[nick] = frac_tag end
                local lib_ver = tostring(item.lib_version or '')
                if lib_ver ~= '' then M.user_lib_versions[nick] = lib_ver end
                local use_d = tonumber(item.use_days) or 0
                if use_d > 0 then M.user_use_days[nick] = use_d end
                local first_use = tostring(item.first_use_day or '')
                if first_use ~= '' then M.user_first_use_days[nick] = first_use end
            end
        end
        if has_entries then
            M.crown_users, M.admin_users = crowns, admins
        end
        M._users_rev = (M._users_rev or 0) + 1
    end, function(err) M.last_error = tostring(err or '') end, M.session_headers(), priority == true)
end


function M.add_system(data)
    if type(data) ~= 'table' then return end
    local nick = M.get_nick()
    local target = tostring(data.target or '')
    local admin = tostring(data.admin or '')
    if nick == '' or not (target == nick or admin == nick) then return end
    local id = tonumber(data.id) or 0
    if id > 0 and id <= M.last_system_id then return end
    local ts = tostring(data.created_at or data.timestamp or '')
    local event_epoch = parse_iso_time(ts)
    if event_epoch > 0 and event_epoch < (M.session_started_at or 0) - 5 then
        if id > M.last_system_id then M.last_system_id = id end
        return
    end
    if ts == '' then ts = os.date('!%Y-%m-%d %H:%M:%SZ') end
    local recent_status = parse_iso_time(ts) > os.time() - 10
    if target == nick and recent_status then
        local status_text = M.to_utf8(tostring(data.text or ''))
        if data.banned ~= nil then
            M.my_banned = (data.banned == true) or (tonumber(data.banned) == 1)
            local ban_epoch = data.ban_until and parse_iso_time(data.ban_until) or 0
            M.my_ban_until = (ban_epoch > 0) and ban_epoch or (M.my_banned and 9999999999 or 0)
            if M.my_banned then M.messages = {}; M.system_messages = {} end
        end
        if data.mute_until ~= nil then M.my_mute_until = parse_iso_time(data.mute_until) end
        if status_text:find(M.to_utf8('Блокировка снята'), 1, true) then
            M.my_banned = false; M.my_ban_until = 0; M.messages = {}; M.system_messages = {}; M.last_id = 0; M.last_system_id = 0
            M.poll(true)
        end
        if status_text:find(M.to_utf8('Мут снят'), 1, true) then M.my_mute_until = 0; M.print('Мут снят.') end
    end
    local raw_text = tostring(data.text or '')
    local text_utf8 = M.to_utf8(raw_text)
    table.insert(M.system_messages, { id = id, text = one_line(ru_event_text(text_utf8)), admin = admin, target = target, timestamp = ts })
    local important = (data.banned == true or tonumber(data.banned) == 1) or (data.mute_until ~= nil)
    if notif_on('messenger') then
        notify_push({
            kind = 'system',
            tone = data.tone or (important and 'admin' or 'info'),
            admin_nick = (data.tone == 'admin' or important) and admin or nil,
            key = 's|' .. tostring(id), nick = admin,
            title = M.to_utf8('Системное событие'),
            text = ru_event_text(text_utf8),
            until_ts = os.time() + (important and 12 or 6) })
    end
    if id > M.last_system_id then M.last_system_id = id end
    while #M.system_messages > 100 do table.remove(M.system_messages, 1) end
end

local function normalize_news_response(data)
    if type(data) ~= 'table' then return { error = 'invalid_response' } end
    if data.error then return data end
    local result = {
        likes = tonumber(data.likes) or 0,
        dislikes = tonumber(data.dislikes) or 0,
        vote = 'none'
    }
    if type(data.my_vote) == 'string' then
        result.vote = data.my_vote
    elseif type(data.vote) == 'number' then
        if data.vote == 1 then result.vote = 'like'
        elseif data.vote == -1 then result.vote = 'dislike'
        else result.vote = 'none' end
    elseif type(data.vote) == 'string' then
        result.vote = data.vote
    end
    return result
end

function M.news_likes(key, callback, _retry)
    if not M.enabled or M.hwid == '' then
        if type(callback) == 'function' then pcall(callback, { error = 'disabled' }) end
        return
    end
    http('POST', '/news/likes', { key = key, hwid = M.hwid }, function(data)
        if type(data) == 'table' and (data.error == 'unauthorized' or data.error == 'rate_limit' or data.error == 'rate_limit_global') and not _retry then
            if data.error == 'unauthorized' and not M._pending_heartbeat then
                M._pending_heartbeat = true
                M.heartbeat(function() M._pending_heartbeat = false end)
            end
            if not M.queue_task(3, function() M.news_likes(key, callback, true) end) then
                M.last_error = 'Очередь повторов новостей заполнена'
            end
            return
        end
        if type(callback) == 'function' then pcall(callback, normalize_news_response(data)) end
    end, function(err)
        M.last_error = tostring(err or '')
        if type(callback) == 'function' then pcall(callback, { error = 'network_error' }) end
    end, M.session_headers(), true)
end

function M.vote_news(key, vote, callback, _retry)
    if not M.enabled or M.hwid == '' then
        if type(callback) == 'function' then pcall(callback, { error = 'disabled' }) end
        return
    end
    http('POST', '/news/like', { key = key, hwid = M.hwid, vote = vote or 'none' }, function(data)
        if type(data) == 'table' and (data.error == 'unauthorized' or data.error == 'rate_limit' or data.error == 'rate_limit_global') and not _retry then
            if data.error == 'unauthorized' and not M._pending_heartbeat then
                M._pending_heartbeat = true
                M.heartbeat(function() M._pending_heartbeat = false end)
            end
            if not M.queue_task(3, function() M.vote_news(key, vote, callback, true) end) then
                M.last_error = 'Очередь повторов голосов заполнена'
            end
            return
        end
        if type(callback) == 'function' then pcall(callback, normalize_news_response(data)) end
    end, function(err)
        M.last_error = tostring(err or '')
        if type(callback) == 'function' then pcall(callback, { error = 'network_error' }) end
    end, M.session_headers(), true)
end

function M.current_account()
    local path = tostring(ctx().config_dir or '') .. '/Accounts.json'
    if path == '/Accounts.json' or not doesFileExist(path) then return nil end
    local f = io.open(path, 'r')
    if not f then return nil end
    local data = decode_json(f:read('*a') or '')
    f:close()
    if type(data) ~= 'table' or type(data.list) ~= 'table' then return nil end
    local cur = tostring(data.current or '')
    for _, a in ipairs(data.list) do
        if type(a) == 'table' and tostring(a.name or '') == cur then return a end
    end
    return nil
end

function M.fraction_mode()
    if type(ctx().get_fraction_mode) == 'function' then
        local ok, m = pcall(ctx().get_fraction_mode)
        if ok and type(m) == 'string' and m ~= '' then return m end
    end
    if type(_G.get_fraction_mode) == 'function' then
        local ok, m = pcall(_G.get_fraction_mode)
        if ok and type(m) == 'string' and m ~= '' then return m end
    end
    local sm = ctx().settings and ctx().settings.general and ctx().settings.general.fraction_mode
    if type(sm) == 'string' and sm ~= '' and sm ~= 'none' then return sm end
    local acc = M.current_account()
    if acc and type(acc.fraction_mode) == 'string' and acc.fraction_mode ~= '' and acc.fraction_mode ~= 'none' then 
        return acc.fraction_mode 
    end
    return 'none'
end

function M.player_data()
    if type(ctx().get_player_data) == 'function' then
        local ok, d = pcall(ctx().get_player_data)
        if ok and type(d) == 'table' then return d end
    end
    local m1 = ctx().modules and ctx().modules.player and ctx().modules.player.data
    if type(m1) == 'table' then return m1 end
    local m2 = ctx().module and ctx().module.player and ctx().module.player.data
    if type(m2) == 'table' then return m2 end
    return {}
end

function M.heartbeat(callback)
    local function done(ok)
        if type(callback) == 'function' then pcall(callback, ok) end
    end
    if not M.enabled then done(false) return end
    local nick = M.get_nick()
    if nick == '' then done(false) return end
    M.nick = nick
    local pdata = M.player_data()
    local heartbeat_priority = M.pending_initial_sync == true
    local av_m, av_i, av_b, av_f, av_o = M.my_avatar()
    local acc = M.current_account()
    local today = os.date('%d.%m.%Y')
    local use_days = (acc and tonumber(acc.use_days)) or 1
    local first_use_day = (acc and tostring(acc.first_use_day or ''))
    if first_use_day == '' then first_use_day = today end
    http('POST', '/heartbeat', {
        nick = nick,
        hwid = M.hwid,
        avatar_mode = av_m,
        avatar_icon = av_i,
        avatar_bg = av_b and table.concat(av_b, ',') or '',
        avatar_fg = av_f and table.concat(av_f, ',') or '',
        avatar_outline = av_o,
        server = M.get_home_server(),
        home = M.get_home_server(),
        version = ctx().version or '2.0.0',
        lib_version = M.version,
        use_days = use_days,
        first_use_day = first_use_day,
        mode = M.fraction_mode(),
        fraction = M.to_utf8(tostring(pdata.fraction or '')),
        fraction_tag = M.to_utf8(tostring(pdata.fraction_tag or '')),
        device = IS_MOBILE and 'MOBILE' or 'PC',
    }, function(data)
        if type(data) == 'table' and data.error then
            if data.error == 'rate_limit' or data.error == 'rate_limit_global' then
                M.rate_backoff()
                done(false)
                return
            end
            if data.error == 'unauthorized' then
                M.session = ''
            end
            M.online = false
            M.last_error = tostring(data.error)
            local e = SERVER_ERRORS[tostring(data.error)]
            if e and M._last_hb_err ~= data.error then
                M._last_hb_err = data.error
                notice(su8('Сервер: ' .. e), 'err')
            end
            done(false)
            return
        end
        M.online = data and data.ok == true or false
        if M.online then
            M._last_hb_err = nil; M.session = tostring(data.session or M.session)
            if M.pending_initial_sync and M.chat_open then
                M.pending_initial_sync = false
                M.poll(true)
            end
            local was_banned = M.my_banned
            local was_mute_until = M.my_mute_until
            M.my_banned = (data.banned == true) or (tonumber(data.banned) == 1)
            local ban_epoch = data.ban_until and parse_iso_time(data.ban_until) or 0
            M.my_ban_until = (ban_epoch > 0) and ban_epoch or (M.my_banned and 9999999999 or 0)
            M.my_mute_until = data.mute_until and parse_iso_time(data.mute_until) or 0
            if was_banned and not M.my_banned then M.print('Блокировка чата снята.') end
            if was_mute_until > os.time() and M.my_mute_until <= os.time() then M.print('Мут снят.') end
            if was_banned and not M.my_banned then M.messages = {}; M.system_messages = {}; M.poll(true) end
            if M.my_banned then M.messages = {}; M.system_messages = {} end
        end
        done(M.online)
    end, function(err) 
        M.online = false; M.last_error = tostring(err or '') 
        done(false)
    end, nil, heartbeat_priority)
end

function M.queue_task(delay_sec, action)
    if type(action) ~= 'function' then return false, 'bad_action' end
    if #M.network_tasks >= 32 then return false, 'queue_full' end
    table.insert(M.network_tasks, {
        due_at = os.time() + (tonumber(delay_sec) or 0),
        action = action,
    })
    return true
end

function M.handle_unauthorized(retry_fn)
	M.session = ''
	if not M._pending_heartbeat then
		M._pending_heartbeat = true
		M.heartbeat(function(ok)
			M._pending_heartbeat = false
			if ok and type(retry_fn) == 'function' then pcall(retry_fn) end
		end)
	else
		local ok_q, q_err = M.queue_task(2, function()
			if M.session ~= '' and type(retry_fn) == 'function' then pcall(retry_fn) end
		end)
		if not ok_q then
			M.last_error = 'Очередь повторов: ' .. tostring(q_err or '?')
		end
	end
end

function M.session_headers()
    if M.session == '' then return nil end
    return { ['X-Session'] = M.session }
end

function M.admin_request(method, path, body, extra_headers, on_ok, on_error)
	if not M.enabled then
		if type(on_error) == 'function' then pcall(on_error, 'disabled') end
		return false
	end
	return http(method, path, body, on_ok, on_error, extra_headers, true)
end

function M.fetch_user_directory(silent)
	M._fetch_users_silent = (silent ~= false)
	M.fetch_users()
	return true
end

local function add_message(message)
    if M.my_banned or type(message) ~= 'table' then return end
    local id = tonumber(message.id) or 0
    if id > 0 then
        if not message._force and id <= M.last_id then return end
        for _, m in ipairs(M.messages) do
            if m.id == id then return end
        end
    end
    local item = { id = id, server = tonumber(message.server) or 1, sender = tostring(message.sender or ''), text = M.to_utf8(tostring(message.text or '')), timestamp = tostring(message.timestamp or ''), home = norm_server(message.home), avatar_mode = message.avatar_mode ~= nil and tostring(message.avatar_mode) or nil, avatar_icon = message.avatar_icon ~= nil and tostring(message.avatar_icon) or nil, avatar_bg = message.avatar_bg ~= nil and tostring(message.avatar_bg) or nil, avatar_fg = message.avatar_fg ~= nil and tostring(message.avatar_fg) or nil, avatar_outline = message.avatar_outline ~= nil and tonumber(message.avatar_outline) or nil }
    if item.text == '' then return end
    table.insert(M.messages, item)
    local my_nick = M.get_nick()
    local notifications = (ctx().settings and ctx().settings.notifications) or {}
    local my_mode = M.fraction_mode()
    local kind = mention_kind(item.text)
    item.text = M.expand_mentions(item.text)
    local mention_type = kind or 'user'
    local is_mentioned = (kind ~= nil) and (item.sender ~= my_nick)
    item.mention_type = mention_type
    item.is_mentioned = is_mentioned
    local ts_epoch = parse_iso_time(item.timestamp)
    local age = os.time() - ts_epoch
    local max_age = M.chat_open and 60 or math.max(
        150,
        (tonumber(M.BACKGROUND_SYNC_INTERVAL) or 60) * 2 + 30,
        (tonumber(M.backoff_sec) or 30) + 60)
    local in_session = (ts_epoch == 0) or (ts_epoch >= (M.session_started_at or 0) - 5)
    local fresh = in_session and ((ts_epoch == 0) or (age >= -120 and age <= max_age))
    local general = (ctx().settings or {}).general or {}
    if notifications.messenger_mention ~= false and is_mentioned and fresh and id > 0 then
        local MOD = ctx().module or {}
        MOD.PingNotify = MOD.PingNotify or {}
        local short_utf8 = utf8_cut(item.text:gsub('{%x%x%x%x%x%x}', ''), 90)
        local key = 'ping|msgr|' .. item.sender .. '|' .. short_utf8
        if not MOD.PingNotify[key] then
            MOD.PingNotify[key] = os.time()
            if not M.chat_open then
                notify_push({ kind = 'mention', key = 'm|' .. tostring(id), nick = item.sender, text = item.text, msg = item, until_ts = os.time() + 8 })
            end
            local prefix_text = (mention_type == 'mode') and ('[' .. my_mode .. '] ') or ''
            M.print(M.to_utf8(prefix_text .. 'Вас упомянул ') .. M.to_utf8(item.sender) .. ': ' .. short_utf8)
            if general.ping ~= false and type(ctx().play_sound) == 'function' then pcall(ctx().play_sound) end
        end
        local now = os.time()
        for k, v in pairs(MOD.PingNotify) do
            if now - v > 300 then MOD.PingNotify[k] = nil end
        end
        M.auto_scroll = true
    end
    
    if id > M.last_id then M.last_id = id end
    while #M.messages > M.max_messages do table.remove(M.messages, 1) end
    if M.chat_open and M._at_bottom ~= false then M.auto_scroll = true end
end

function M.clear_history()
    if M.admin and type(M.admin.clear_history) == 'function' then M.admin.clear_history(M) end
end

function M.remove_message(id)
    local target = tonumber(id) or 0
    if target <= 0 then return end
    for i = 1, #M.messages do
        if M.messages[i].id == target then
			M.messages[i].text = M.to_utf8('Сообщение удалено')
            M.messages[i].deleted = true
            M.messages[i].sender = ""
            break
        end
    end
    if M.msg_reactions then M.msg_reactions[target] = nil end
end

function M.ingest(list)
    if type(list) ~= 'table' then return end
    for _, message in ipairs(list) do add_message(message) end
end

local function add_system_local(text, ts)
    table.insert(M.system_messages, {
        id = 0, local_only = true, admin = '', target = '',
        text = one_line(M.to_utf8(tostring(text or ''))),
        timestamp = tostring(ts or os.date('!%Y-%m-%d %H:%M:%SZ')),
    })
    while #M.system_messages > 100 do table.remove(M.system_messages, 1) end
    M.auto_scroll = true
end

function M.poll(force)
    if not M.enabled or M.my_banned then return end
    if M.polling and not force then return end
    if M._pending_heartbeat then return end
    if not force and os.time() < (M.backoff_until or 0) then return end
    if not force and os.time() - M.last_poll < M.SYNC_INTERVAL then return end
    M.last_poll = os.time()
    M.polling = true
    local view_server = tonumber(M.get_server()) or 1
    M._poll_queued = http('GET', '/sync?server=' .. tostring(view_server)
    .. '&after_id=' .. tostring(M.last_id)
    .. '&system_after=' .. tostring(M.last_system_id), nil, function(data)
        M.polling = false
        if type(data) == 'table' and data.error == 'rate_limit' then M.rate_backoff() return end
        if type(data) == 'table' and data.error == 'unauthorized' then
            M.session = ''
            M.pending_initial_sync = M.chat_open
            if not M._pending_heartbeat then
                M._pending_heartbeat = true
                M.heartbeat(function(ok)
                    M._pending_heartbeat = false
                end)
            end
            return
        end
        if type(data) ~= 'table' then
            M.last_error = 'bad_response'
            notice(su8('Синхронизация: некорректный ответ сервера'), 'err')
            return
        end
        if data.error then
            M.last_error = tostring(data.error)
            notice(su8('Синхронизация: ') .. M.to_utf8(ru_system_text(data.error)), 'err')
            return
        end
        M.online = true

		local room_key = tostring(view_server)
		if type(M.cleared_rooms) ~= 'table' then M.cleared_rooms = {} end
		local server_cleared = data.cleared_at or ''
		local cleared_epoch = parse_iso_time(server_cleared)
		local last_cleared_epoch = parse_iso_time(M.cleared_rooms[room_key] or '')
		if server_cleared ~= '' and cleared_epoch > 0 and cleared_epoch > last_cleared_epoch then
            M.messages = {}
            M.system_messages = {}
            M.last_id = 0
            M.last_system_id = 0
            M.auto_scroll = true
			M.cleared_rooms[room_key] = server_cleared
			add_system_local('История чата очищена администратором', server_cleared)
			if M.system_messages[#M.system_messages] then M.system_messages[#M.system_messages].cleared = true end
			M.save_config(true)
        end

        if M._hist_paging then
            for _, m in ipairs(data.messages or {}) do m._force = true end
                M.ingest(data.messages)
            elseif (tonumber(M.last_id) or 0) <= 0 then
                M.last_id = tonumber(data.max_id) or 0
            else
                M.ingest(data.messages)
        end
        local del = data.deleted
        if type(del) == 'table' and #del > 0 then
            local dset = {}
            for _, id in ipairs(del) do dset[tonumber(id) or 0] = true end
            local dtext = M.to_utf8('Сообщение удалено')
            for _, m in ipairs(M.messages) do
                if dset[m.id] and not m.deleted then
                    m.text = dtext
                    m.deleted = true
                    m.sender = ''
                    if M.msg_reactions then M.msg_reactions[m.id] = nil end
                end
            end
        end
        M.apply_reactions(data.reactions)
        for _, event in ipairs(data.events or {}) do M.add_system(event) end

        if data.pinned ~= nil then
            if type(data.pinned) == 'table' then
                M.pinned = {
                    id = data.pinned.id,
                    sender = data.pinned.sender,
                    text = M.expand_mentions(M.to_utf8(tostring(data.pinned.text or ''))),
                    timestamp = data.pinned.timestamp,
                    server = view_server
                }
            else
                M.pinned = nil
            end
        end
        M.save_room_state()
        M.save_config()
    end, function(err)
        M.polling = false
        M.last_error = tostring(err or '')
    end, M.session_headers(), force)
    if not M._poll_queued then M.polling = false end
end

function M.rate_backoff()
    local now = os.time()
    M.backoff_sec = math.min(300, math.max(30, (M.backoff_sec or 30) * 2))
    M.backoff_until = now + M.backoff_sec
    M.last_poll = now + M.backoff_sec
end

local function restore_input(text)
    if not M.input or not ffi_ok then return end
    text = tostring(text or '')
    if text == '' then return end
    local cur = input_text()
    if cur == text then return end
    local merged = (cur == '') and text or (text .. '\n' .. cur)
    merged = utf8_cut(merged, 4000)
    ffi.fill(M.input, ffi.sizeof(M.input), 0)
    ffi.copy(M.input, merged)
    M.input_gen = (M.input_gen or 0) + 1
end

function M.send(text)
    if M._send_inflight then
        notice('Предыдущее сообщение ещё отправляется', 'warn')
        return false
    end
    local raw_in = trim(text)
	local expanded = M.expand_mentions(raw_in, MENTION_MAX_CHARS)
	local message = apply_rp_format(expanded)
	if message == '' then return false end
	local chars = utf16_len(message)
	if chars > MENTION_MAX_CHARS then
		notice(string.format('Сообщение слишком длинное: %d/%d символов. Сократите текст.', chars, MENTION_MAX_CHARS), 'err')
		return false
	end
	local nick = M.get_nick()
	if nick == '' then return false end
    if M.my_ban_until > os.time() then
        if M.my_ban_until >= 9999999999 then
            notice('У вас постоянная блокировка чата.', 'err')
        else
            notice('У вас блокировка чата: осталось ' .. math.ceil((M.my_ban_until - os.time()) / 60) .. ' мин', 'err')
        end
        return false
	end
	if M.my_banned then
		notice('Вы заблокированы в чате.', 'err')
		return false
	end
    if M.my_mute_until > os.time() then
    notice('У вас мут: осталось ' .. math.ceil((M.my_mute_until - os.time()) / 60) .. ' мин', 'err')
    return false
    end
	if not M.enabled then M.print('Мессенджер отключен (сбор данных выключен в настройках).'); return false end
    local backoff_left = (M.backoff_until or 0) - os.time()
    if backoff_left > 0 then
        notify_cd('cd_rate', M.backoff_until, M.to_utf8('КД сервера'))
        return false
    end
    local cd_steps = M.SEND_CD_STEPS or { M.SEND_COOLDOWN }
    local cd_lvl = math.max(1, math.min(#cd_steps, M._send_cd_level or 1))
    local cd_idle = os.time() - (M.last_send_at or 0)
    if cd_idle > cd_steps[cd_lvl] then
        local drops = math.floor((cd_idle - cd_steps[cd_lvl]) / (M.SEND_CD_DECAY or 20))
        if drops > 0 then cd_lvl = math.max(1, cd_lvl - drops) end
    end
    local cd_need = cd_steps[cd_lvl]
    if cd_idle < cd_need then
        notify_cd('cd_send', (M.last_send_at or 0) + cd_need, M.to_utf8('КД отправки'))
        return false
    end
    local prev_send_at, prev_group_at = M.last_send_at or 0, M.last_group_mention_at or 0
    local group_stamp = false
	local has_group_mention = false
	local my_admin = M.is_admin()
	local is_cross_server = M.is_cross()
	if not my_admin and not is_cross_server then
		for _, mode in ipairs(MENTION_MODES) do
			if (' ' .. message):find('[^%w_]@' .. mode .. '%f[^%w_]') then
				has_group_mention = true
				break
			end
		end
		if has_group_mention then
			local elapsed = os.time() - (M.last_group_mention_at or 0)
            if elapsed < M.MENTION_COOLDOWN then
                notify_cd('cd_mention', (M.last_group_mention_at or 0) + M.MENTION_COOLDOWN, M.to_utf8('КД упоминаний'))
                return false
            end
            M.last_group_mention_at = os.time()
            group_stamp = true
		end
	elseif not my_admin and is_cross_server then
		for _, mode in ipairs(MENTION_MODES) do
			if (' ' .. message):find('[^%w_]@' .. mode .. '%f[^%w_]') then
				notice('Групповые упоминания запрещены в межпроектном чате', 'err')
				return false
			end
		end
	end
    M.last_send_at = os.time()
    M._send_cd_level = math.min(#cd_steps, cd_lvl + 1)
    M._send_inflight = true
    local function send_done()
        M._send_inflight = false
    end
    local function send_failed()
        M._send_inflight = false
        M._send_cd_level = cd_lvl
        M.last_send_at = os.time() - cd_need + 2
        if group_stamp then M.last_group_mention_at = prev_group_at end
    end
	local function queue_retry(delay, fn)
        local ok_q, q_err = M.queue_task(delay, fn)
        if not ok_q then
            send_failed()
            restore_input(raw_in)
            if q_err == 'queue_full' then
            notice('Слишком много отложенных запросов, попробуйте позже', 'warn')
            else
            notice('Не удалось запланировать повторную отправку', 'err')
            end
            return false
        end
        return true
    end

    local function attempt(n)
        http('POST', '/messages', { nick = nick, hwid = M.hwid, server = M.get_server(), home = M.get_home_server(), device = IS_MOBILE and 'MOBILE' or 'PC', text = message }, function(data)
            if type(data) == 'table' and type(data.message) == 'table' then
            M.online = true
            send_done()
            data.message._force = true
            add_message(data.message)
            elseif type(data) == 'table' and data.error == 'unauthorized' and n < 2 then
            notice('Сессия устарела, обновляю...', 'warn')
            M.session = ''
            if not M._pending_heartbeat then
                M._pending_heartbeat = true
                M.heartbeat(function(ok)
                M._pending_heartbeat = false
                if ok then
                    attempt(n + 1)
                else
                    send_failed()
                    restore_input(raw_in)
                end
                end)
            else
                queue_retry(2, function()
                if M.session ~= '' then
                    attempt(n + 1)
                else
                    send_failed()
                    restore_input(raw_in)
                end
                end)
            end
            elseif type(data) == 'table' and (data.error == 'storage_unavailable' or data.error == 'database_unavailable') and n < 3 then
            queue_retry(3, function() attempt(n + 1) end)
            elseif type(data) == 'table' and (data.error == 'rate_limit' or data.error == 'rate_limit_global' or data.error == 'too_many_messages' or data.error == 'flood' or data.error == 'too_fast') and n < 3 then
            M.rate_backoff()
            notify_cd('cd_rate', M.backoff_until, M.to_utf8('КД сервера'))
            local is_global = (data.error == 'rate_limit' or data.error == 'rate_limit_global')
            local delay = is_global and math.max(5, M.backoff_sec or 30) or 3
            queue_retry(delay, function() attempt(n + 1) end)
            elseif type(data) == 'table' and data.error then
            local err_msg = SERVER_ERRORS[tostring(data.error)]
            if err_msg then err_msg = su8(err_msg) else err_msg = ru_system_text(data.error) end
            notice(su8('Сервер отклонил сообщение: ') .. M.to_utf8(err_msg), 'err')
            send_failed()
            restore_input(raw_in)
            else
            send_failed()
            notice('Сервер вернул некорректный ответ', 'err')
            restore_input(raw_in)
            end
        end, function(err)
            M.last_error = tostring(err or '')
            send_failed()
            notice('Не удалось отправить сообщение: ' .. ru_net_error(err or 'network'), 'err')
            restore_input(raw_in)
        end, M.session_headers(), true)
        end
        attempt(1)
        return true
    end

function M.start_network_thread()
	if M.network_thread_started then return end
	M.network_thread_started = true
	M._net_gen = (M._net_gen or 0) + 1
	local gen = M._net_gen
	lua_thread.create(function()
        while M.running and M._net_gen == gen do
            M._on_net_thread = true
            http_drain()
            M._on_net_thread = false
            local now = os.time()
			local idx = nil
			for i, t in ipairs(M.network_tasks) do
				if t.action and (t.due_at or 0) <= now then
					if not idx then idx = i end
				end
			end
            if idx then
                local task = table.remove(M.network_tasks, idx)
                if task and type(task.action) == 'function' then 
                    M._on_net_thread = true
                    task.action()
                    M._on_net_thread = false 
                end
            else
                wait(50)
            end
		end
		if M._net_gen == gen then M.network_thread_started = false end
	end)
end

function M.start_loop()
	if M.loop_started then return end
	M.loop_started = true
	M._loop_gen = (M._loop_gen or 0) + 1
	local gen = M._loop_gen
	M.start_network_thread()
	lua_thread.create(function()
		local last_heartbeat = os.time()
		local last_sync = os.time()
		local last_save = 0
		local last_users = 0
		local last_crowns = 0
		while M.running and M._loop_gen == gen do
			wait(1000)
			local now = os.time()
			if M._avatar_dirty and not M._pending_heartbeat and now - (M.last_avatar_heartbeat or 0) >= 2 then
				M._avatar_dirty = false
				M.last_avatar_heartbeat = now
				M.heartbeat()
			end
			if M.chat_open then
				if now - last_save >= 30 then
					M.save_config()
					last_save = now
				end
				if now - last_users >= M.USERS_INTERVAL then
					M._fetch_users_silent = true
					M.fetch_users(true)
					last_users = now
				end
			end
			local sync_iv = M.chat_open and M.SYNC_INTERVAL or (M.BACKGROUND_SYNC_INTERVAL or 60)
			if now - last_sync >= sync_iv then
				M.poll()
				last_sync = now
			end
			if now - last_crowns >= M.CROWNS_INTERVAL then
				M.fetch_crowns(true)
				last_crowns = now
			end
			if not M._pending_heartbeat and now - last_heartbeat >= M.HEARTBEAT_INTERVAL then
				M.heartbeat()
				last_heartbeat = now
			end
		end
		if M._loop_gen == gen then M.loop_started = false end
	end)
end

function M.send_analytics()
    if M._analytics_sent or not M.enabled or M.base_url == '' then return false end
    local s = ctx().settings or {}
    if s.general and s.general.analytics == false then return false end
    local platform = 'unknown'
    if type(jit) == 'table' and jit.arch then platform = tostring(jit.arch) end
    local queued = http('POST', '/analytics/launch', {
        hwid = M.hwid,
        version = tostring(ctx().version or '2.0.0'),
        server = tonumber(M.get_server()) or 0,
        mode = tostring(M.fraction_mode() or ''),
        device = tostring(ctx().device or (IS_MOBILE and 'MOBILE' or 'PC')),
        platform = platform,
    }, nil, function(err)
        M._analytics_sent = false
        if ctx().settings and MODULE and MODULE.DEBUG then
            print('[Analytics] ' .. tostring(err or ''))
        end
    end, nil, true)
    M._analytics_sent = queued ~= false
    return M._analytics_sent
end


function M.start()
    if M.started then return end
    if M.base_url == '' then M.base_url = M.default_url end
    local ctx_enabled = ctx().enabled
    M.enabled = (not M.disabled) and (M.base_url ~= '')
    if ctx_enabled ~= nil then M.enabled = (ctx_enabled == true) and (M.base_url ~= '') end
    if not M.enabled then return end
    if M.hwid == '' then
        M.hwid = make_hwid()
        M.save_config(true)
    end
    M.started = true; M.running = true; M.session_started_at = os.time(); M.system_messages = {}; M.start_loop()
    M.send_analytics()
end

function M.set_disabled(value)
    M.disabled = value == true
    if M.disabled then M.stop()
    else
        M.enabled = M.base_url ~= ''
		if M.hwid == '' then
			M.hwid = make_hwid()
			M.save_config(true)
		end
        M.start()
    end
end

function M.stop()
    M.running, M.started, M.loop_started, M.chat_open, M.network_thread_started = false, false, false, false, false
    M._net_gen = (M._net_gen or 0) + 1
	M._loop_gen = (M._loop_gen or 0) + 1
    M.users, M.all_users, M.messages, M.system_messages, M.online_any = {}, {}, {}, {}, {}
    M.crown_users, M.admin_users, M.banned_users = {}, {}, {}
    M.user_servers, M.user_devices, M.user_fractions = {}, {}, {}
    M.user_lib_versions, M.user_use_days, M.user_first_use_days = {}, {}, {}
    M.mute_until, M.ban_until = {}, {}
    M._users_rev = (M._users_rev or 0) + 1
    M.network_tasks = {}
    http_busy, http_busy_at = false, 0
    http_pending = {}
    M.polling, M.pending_initial_sync = false, false
    M.online = false
    M.session = ''
    M.msg_reactions, M.pinned = {}, nil
    M.backoff_until = 0
    M.backoff_sec = 30
    M.last_poll = 0
    M.last_fetch_users = 0
    M.last_fetch_crowns = 0
    M.last_send_at = 0
    M._send_cd_level = 1
    M.last_group_mention_at = 0
    M._pending_heartbeat = false
    M._send_inflight = false
    M.save_config(true)
end

function M.is_admin()
	if M.disabled then return false end
	local now = os.time()
	local rev = M._users_rev or 0
	if M._is_admin_cache ~= nil and M._is_admin_rev == rev and (now - (M._is_admin_at or 0)) < 2 then
		return M._is_admin_cache
	end
	local my = M.get_nick()
	local res = (my ~= '' and M.admin_users[my] == true) or (M.admin and type(M.admin.is_admin) == 'function' and M.admin.is_admin(M.hwid)) or false
	M._is_admin_cache, M._is_admin_at, M._is_admin_rev = res, now, rev
	return res
end
function M.delete_message(id) if M.admin and type(M.admin.delete) == 'function' then return M.admin.delete(M, id) end end
function M.mute_user(nick, minutes) if M.admin and type(M.admin.mute) == 'function' then return M.admin.mute(M, nick, minutes) end end
function M.ban_user(nick, seconds) if M.admin and type(M.admin.ban) == 'function' then return M.admin.ban(M, nick, seconds) end end
function M.grant_admin(nick) if M.admin and type(M.admin.grant) == 'function' then return M.admin.grant(M, nick) end end
function M.unmute_user(nick) if M.admin and type(M.admin.unmute) == 'function' then return M.admin.unmute(M, nick) end end
function M.unban_user(nick) if M.admin and type(M.admin.unban) == 'function' then return M.admin.unban(M, nick) end end
function M.revoke_admin(nick) if M.admin and type(M.admin.revoke) == 'function' then return M.admin.revoke(M, nick) end end

function M.is_user(nick)
    if type(nick) ~= 'string' then return false end
    local clean = nick:gsub('^%s+', ''):gsub('%s+$', '')
    return M.crown_users[clean] == true or M.admin_users[clean] == true
end

function M.is_banned_user(nick)
	if type(nick) ~= 'string' then return false end
	local clean = nick:gsub('{%x%x%x%x%x%x}', ''):gsub('^%s+', ''):gsub('%s+$', '')
	return M.banned_users[clean] == true
end

function M.start_for_ui()
	if M.disabled or not M.enabled then return end
	if not M.started then M.start() end
	if os.time() - (M.last_fetch_crowns or 0) >= 5 then M.fetch_crowns() end
end

function M.restriction_left(nick, kind)
	local map = (kind == 'ban') and M.ban_until or M.mute_until
	local until_ts = tonumber(map[tostring(nick or '')]) or 0
	local left = until_ts - os.time()
	return left > 0 and left or 0
end

local crown_set_cache, crown_set_rev, crown_set_color = nil, -1, nil
local function get_crown_set()
    local rev = M._users_rev or 0
    local gold = M.chat_nick_color or '{FFD700}'
    if crown_set_cache and crown_set_rev == rev and crown_set_color == gold then return crown_set_cache end
    local set = {}
    for nick in pairs(M.crown_users) do
        if type(nick) == 'string' and nick ~= '' then
            set[nick] = (M.admin_users[nick] == true) and '{FF4444}' or gold
        end
    end
    for nick in pairs(M.users) do
        if type(nick) == 'string' and nick ~= '' and set[nick] == nil then
            set[nick] = (M.admin_users[nick] == true) and '{FF4444}' or gold
        end
    end
    crown_set_cache, crown_set_rev, crown_set_color = set, rev, gold
    return set
end

local function chat_color_to_hex(color)
    local n = tonumber(color)
    if not n then return '{FFFFFF}' end
    n = math.floor(n)
    if n < 0 then n = n + 4294967296 end
    return string.format('{%06X}', math.floor(n / 256) % 16777216)
end

function M.decorate_chat(text, color)
    if not M.chat_crowns or type(text) ~= 'string' or text == '' then return text end
    local set = get_crown_set()
    if next(set) == nil then return text end

    local base = chat_color_to_hex(color)
    local out, pos, cur = {}, 1, base
    while true do
        local s, e, code = text:find('({%x+})', pos)
        local stop = s and (s - 1) or #text
        local seg = text:sub(pos, stop)
        if seg ~= '' then
            local restore = cur
            seg = seg:gsub('[%w_]+', function(tok)
                local c = set[tok]
                if c then return c .. tok .. restore end
                return nil
            end)
            out[#out + 1] = seg
        end
        if not s then break end
        out[#out + 1] = code
        cur = code
        pos = e + 1
    end
    return table.concat(out)
end

function M.toggle()
    if M.disabled then return end
    if not M.window then return end
    M.window[0] = not M.window[0]
    M.chat_open = M.window[0] == true
    if M.chat_open then
        M.load_room_state()
        M.start_loop()
        if M.session == '' then
            if not M._pending_heartbeat then
                M.pending_initial_sync = true
                M._pending_heartbeat = true
                M.last_fetch_users = 0
                M.last_fetch_crowns = 0
                M.heartbeat(function(ok)
                    M._pending_heartbeat = false
                    if ok then
                        M.poll(true)
                        M._fetch_users_silent = false
                        M.last_fetch_users = 0
                        M.last_fetch_crowns = 0
                        M.fetch_users(true)
                        M.fetch_crowns(true)
                    end
                end)
            end
        else
            M.poll(true)
            M._fetch_users_silent = false
            M.last_fetch_users = 0
            M.last_fetch_crowns = 0
            M.fetch_users(true)
            M.fetch_crowns(true)
        end
    else
        M.pending_initial_sync = false
    end
end

local function message_time(timestamp)
    local key = tostring(timestamp or '')
    M._time_cache = M._time_cache or {}
    local cached = M._time_cache[key]
    if cached then return cached end

    local result = ''
    local epoch = parse_iso_time(timestamp)
    if epoch > 0 then
        if os.date('%d.%m.%Y', epoch) == os.date('%d.%m.%Y') then
            result = os.date('%H:%M', epoch)
        else
            result = os.date('%d.%m %H:%M', epoch)
        end
    else
        local hours, minutes = key:match('[T ](%d%d):(%d%d)')
        if hours and minutes then result = hours .. ':' .. minutes end
    end

    M._time_cache[key] = result
    M._time_cache_n = (M._time_cache_n or 0) + 1
    if M._time_cache_n > 1000 then
        M._time_cache = {}
        M._time_cache_n = 0
    end
    return result
end


local function since_text(value)
    local epoch = parse_iso_time(value)
    if epoch > 0 then return os.date('%d.%m.%Y', epoch) end
    local year, month, day = tostring(value or ''):match('(%d%d%d%d)%-(%d%d)%-(%d%d)')
    if day then return day .. '.' .. month .. '.' .. year end
    return ''
end

function M.load_users()
    M.show_users = true
    M._fetch_users_silent = false
    M.last_fetch_users = 0
    M.last_fetch_crowns = 0
    M.fetch_users(true)
    M.fetch_crowns(true)
end

function M.insert_mention(nick)
    if not ffi_ok then return end
    if not M.input then
		local im = ctx().imgui
		if not im then return end
		M.input = im.new.char[4096]('')
	end
    local current = input_text()
    local addition = (current ~= '' and not current:match('%s$') and ' ' or '') .. '@' .. M.to_utf8(nick) .. ' '
    local text = utf8_cut(current .. addition, 4000)
    ffi.fill(M.input, ffi.sizeof(M.input), 0)
    ffi.copy(M.input, text)
    M.input_gen = (M.input_gen or 0) + 1
end

local function draw_text_strikethrough(imgui, text, color)
    local pos = imgui.GetCursorScreenPos()
    imgui.TextColored(color, "%s", text)
    local size = imgui.CalcTextSize(text)
    imgui.GetWindowDrawList():AddLine(imgui.ImVec2(pos.x, pos.y + size.y * 0.5), imgui.ImVec2(pos.x + size.x, pos.y + size.y * 0.5), imgui.GetColorU32Vec4(color))
end

local _srv_list_cache, _srv_list_at = nil, 0
local function servers_list_cached()
	local t = os.clock()
	if _srv_list_cache and t - _srv_list_at < 30 then return _srv_list_cache end
	local f = M.ctx and M.ctx.get_servers
	local list = (type(f) == 'function') and f() or nil
	_srv_list_cache = (type(list) == 'table') and list or {}
	_srv_list_at = t
	return _srv_list_cache
end

function M.draw(player)
    local c = ctx()
    if M.disabled then if M.window then M.window[0] = false end; return end
    if not M.input or not M.window or not c.imgui then return end
    local imgui = c.imgui
    local fa = fa_proxy(c.fa)
    local u8 = c.u8
    local function T(s)
        local v = T_CACHE[s]
        if v then return v end
        v = (u8 and u8(s)) or s
        T_CACHE[s] = v
        return v
    end
    local dpi = (c.settings and c.settings.ui and c.settings.ui.dpi) or 1.0
    local st = imgui.GetStyle()
    local light = ((c.settings or {}).ui or {}).theme == 2

    local server_name = ''
    local active_server = tostring(M.get_server())
    local active_label = (M.admin_lobby == '00') and 'Межпроектный' or (active_server == '0' and 'Общая' or active_server)
    if M.admin_lobby == '00' then
        server_name = 'Межпроектный'
    elseif isSampAvailable() then
        if type(getServerName) == 'function' then
            local n = getServerName(active_server)
            if type(n) == 'string' then server_name = n end
        end
        if server_name == '' and not M.admin_lobby and type(server_name_safe) == 'function' then
            local n = server_name_safe()
            if type(n) == 'string' then server_name = n end
        end
    end
    local helper_online = 0
    for _, user in ipairs(M.all_users or {}) do if user.online then helper_online = helper_online + 1 end end
    local header_server = (M.admin_lobby == '00') and active_label or (server_name ~= '' and (server_name .. ' [' .. active_label .. ']') or active_label)

    local green  = light and imgui.ImVec4(0.02, 0.45, 0.18, 1) or imgui.ImVec4(0.35, 0.85, 0.45, 1)
    local red    = light and imgui.ImVec4(0.72, 0.08, 0.08, 1) or imgui.ImVec4(0.90, 0.35, 0.35, 1)
    local yellow = light and imgui.ImVec4(0.62, 0.42, 0.00, 1) or imgui.ImVec4(1.00, 0.85, 0.30, 1)
    local gold   = light and imgui.ImVec4(0.62, 0.42, 0.00, 1) or imgui.ImVec4(1.00, 0.78, 0.20, 1)
    local muted  = light and imgui.ImVec4(0.45, 0.45, 0.48, 1) or imgui.ImVec4(0.60, 0.62, 0.66, 1)
    local accent = green
    local hdr_bg   = light and imgui.ImVec4(0.02, 0.45, 0.18, 0.07) or imgui.ImVec4(0.35, 0.85, 0.45, 0.08)
    local line_col = light and imgui.ImVec4(0, 0, 0, 0.18) or imgui.ImVec4(1, 1, 1, 0.14)
    local panel    = light and imgui.ImVec4(0.94, 0.95, 0.96, 1) or imgui.ImVec4(0.12, 0.13, 0.15, 1)
    local input_bg = light and imgui.ImVec4(0.99, 0.99, 0.99, 1) or imgui.ImVec4(0.09, 0.10, 0.12, 1)
    local btn_bg     = light and imgui.ImVec4(0, 0, 0, 0.06) or imgui.ImVec4(1, 1, 1, 0.08)
    local btn_hover  = light and imgui.ImVec4(0, 0, 0, 0.12) or imgui.ImVec4(1, 1, 1, 0.16)
    local btn_active = light and imgui.ImVec4(0, 0, 0, 0.18) or imgui.ImVec4(1, 1, 1, 0.22)

    local win_w, win_h = 780 * dpi, 520 * dpi
    local users_w, send_w = 220 * dpi, 110 * dpi
    local frame_h = imgui.GetTextLineHeight() + st.FramePadding.y * 2
    local header_h = frame_h + 8 * dpi

    imgui.SetNextWindowSize(imgui.ImVec2(win_w, win_h), imgui.Cond.Always)
    imgui.Begin((fa.COMMENTS or '') .. T(' Arizona Helper Messenger'), M.window, imgui.WindowFlags.NoCollapse + imgui.WindowFlags.NoResize + imgui.WindowFlags.NoScrollbar)
    if isKeyJustPressed(27) and not IS_MOBILE and not sampIsChatInputActive() and not sampIsDialogActive() then
        local any_popup_open = imgui.IsPopupOpen('##ahm_server_pick') or imgui.IsPopupOpen('##msg_ctx') or imgui.IsPopupOpen('##emoji_popup') or imgui.IsPopupOpen('##mention_popup') or (M.admin_panel ~= nil)
        if not any_popup_open then M.window[0] = false M.chat_open = false imgui.End() return end
    end
    local dl = imgui.GetWindowDrawList()
    local wp, ws = imgui.GetWindowPos(), imgui.GetWindowSize()
    local region_w = imgui.GetWindowContentRegionMax().x - imgui.GetWindowContentRegionMin().x

    local hp = imgui.GetCursorScreenPos()
    pcall(function()
        dl:AddRectFilled(imgui.ImVec2(wp.x, hp.y - 2 * dpi), imgui.ImVec2(wp.x + ws.x, hp.y + header_h), imgui.GetColorU32Vec4(hdr_bg))
    end)
    imgui.AlignTextToFramePadding()
    if M.online then
        imgui.TextColored(green, (fa.CIRCLE_CHECK or '') .. T(' В сети'))
    else
        imgui.TextColored(red, (fa.CIRCLE_XMARK or fa.CIRCLE or '') .. T(' Не в сети'))
    end
    imgui.SameLine(0, 8 * dpi); imgui.TextColored(muted, '|')
    imgui.SameLine(0, 8 * dpi); imgui.Text("%s", (fa.SERVER or '') .. ' ' .. T(header_server))
    imgui.SameLine(0, 8 * dpi); imgui.TextColored(muted, '|')
    imgui.SameLine(0, 8 * dpi); imgui.Text("%s", (fa.USERS or '') .. ' ' .. tostring(helper_online))
    if imgui.IsItemHovered() then imgui.SetTooltip(T('Пользователей онлайн')) end
    if M.my_banned then
        imgui.SameLine(0, 8 * dpi)
        local ban_text = (fa.BAN or '') .. ' ' .. T('Блокировка')
        if M.my_ban_until >= 9999999999 then ban_text = ban_text .. T(' (навсегда)')
        elseif M.my_ban_until > 0 then ban_text = ban_text .. ' (' .. M.format_remaining(M.my_ban_until - os.time()) .. ')' end
        imgui.TextColored(red, "%s", ban_text)
    elseif M.my_mute_until > os.time() then
        imgui.SameLine(0, 8 * dpi)
        imgui.TextColored(yellow, (fa.CLOCK or '') .. ' ' .. T('Мут: ') .. M.format_remaining(M.my_mute_until - os.time()))
    end

    local gear_w = 26 * dpi
    local list_btn_w = math.min(170 * dpi, region_w * 0.3)
    imgui.SameLine(0, 0)
    imgui.SetCursorPosX(imgui.GetWindowContentRegionMax().x - list_btn_w - gear_w - 6 * dpi)
    imgui.PushStyleColor(imgui.Col.Button, btn_bg)
    imgui.PushStyleColor(imgui.Col.ButtonHovered, btn_hover)
    imgui.PushStyleColor(imgui.Col.ButtonActive, btn_active)
    if imgui.Button((fa.USERS or '') .. T(' Список пользователей') .. '##ahm_users', imgui.ImVec2(list_btn_w, frame_h)) then
        if M.show_users then M.show_users = false else M.load_users() end
    end
    if imgui.IsItemHovered() then imgui.SetTooltip(T('Пользователи Arizona Helper онлайн')) end
    imgui.SameLine(0, 6 * dpi)
    if imgui.Button((fa.GEAR or 'S') .. '##ahm_server_pick', imgui.ImVec2(gear_w, frame_h)) then
        M.server_pick_open = true
        if M.is_admin() then
            local cur_num = (M.admin_lobby == '00') and '00' or tostring(M.get_server())
            local servers_list = servers_list_cached()
            M.server_pick_idx = 1
            for i, s in ipairs(servers_list) do
                if tostring(s.number) == cur_num then M.server_pick_idx = i break end
            end
        end
    end
    if imgui.IsItemHovered() then imgui.SetTooltip(T('Выбор сервера')) end
    imgui.PopStyleColor(3)
    pcall(function()
        dl:AddLine(imgui.ImVec2(wp.x, hp.y + header_h), imgui.ImVec2(wp.x + ws.x, hp.y + header_h), imgui.GetColorU32Vec4(line_col), 1)
    end)
    imgui.SetCursorPosY(hp.y - wp.y + header_h + 6 * dpi)
    if M.server_pick_open then M.server_pick_open = false; imgui.OpenPopup('##ahm_server_pick') end
    imgui.SetNextWindowPos(imgui.ImVec2(wp.x + ws.x * 0.5, wp.y + ws.y * 0.40), imgui.Cond.Always, imgui.ImVec2(0.5, 0.5))
    imgui.SetNextWindowSize(imgui.ImVec2(320 * dpi, 0), imgui.Cond.Always)

    local function srv_solid(idx, fallback)
        local col = st.Colors[idx]
        if col and (col.x + col.y + col.z) > 0 then return imgui.ImVec4(col.x, col.y, col.z, 1) end
        return fallback
    end
    local srv_pal = {
        { imgui.Col.PopupBg,        srv_solid(imgui.Col.PopupBg,        light and imgui.ImVec4(0.96, 0.96, 0.97, 1) or imgui.ImVec4(0.10, 0.10, 0.12, 1)) },
        { imgui.Col.Border,         srv_solid(imgui.Col.Border,         light and imgui.ImVec4(0.72, 0.72, 0.75, 1) or imgui.ImVec4(0.28, 0.28, 0.31, 1)) },
        { imgui.Col.Text,           srv_solid(imgui.Col.Text,           light and imgui.ImVec4(0.10, 0.10, 0.12, 1) or imgui.ImVec4(0.94, 0.94, 0.96, 1)) },
        { imgui.Col.TextDisabled,   srv_solid(imgui.Col.TextDisabled,   muted) },
        { imgui.Col.FrameBg,        srv_solid(imgui.Col.FrameBg,        light and imgui.ImVec4(0.88, 0.88, 0.90, 1) or imgui.ImVec4(0.16, 0.16, 0.19, 1)) },
        { imgui.Col.FrameBgHovered, srv_solid(imgui.Col.FrameBgHovered, light and imgui.ImVec4(0.82, 0.82, 0.85, 1) or imgui.ImVec4(0.22, 0.22, 0.26, 1)) },
        { imgui.Col.FrameBgActive,  srv_solid(imgui.Col.FrameBgActive,  light and imgui.ImVec4(0.78, 0.78, 0.82, 1) or imgui.ImVec4(0.26, 0.26, 0.30, 1)) },
        { imgui.Col.Button,         srv_solid(imgui.Col.Button,         light and imgui.ImVec4(0.85, 0.85, 0.88, 1) or imgui.ImVec4(0.18, 0.18, 0.21, 1)) },
        { imgui.Col.ButtonHovered,  srv_solid(imgui.Col.ButtonHovered,  light and imgui.ImVec4(0.78, 0.78, 0.82, 1) or imgui.ImVec4(0.25, 0.25, 0.29, 1)) },
        { imgui.Col.ButtonActive,   srv_solid(imgui.Col.ButtonActive,   light and imgui.ImVec4(0.70, 0.70, 0.75, 1) or imgui.ImVec4(0.32, 0.32, 0.37, 1)) },
        { imgui.Col.Header,         srv_solid(imgui.Col.Header,         light and imgui.ImVec4(0.85, 0.85, 0.88, 1) or imgui.ImVec4(0.18, 0.18, 0.21, 1)) },
        { imgui.Col.HeaderHovered,  srv_solid(imgui.Col.HeaderHovered,  light and imgui.ImVec4(0.78, 0.78, 0.82, 1) or imgui.ImVec4(0.25, 0.25, 0.29, 1)) },
        { imgui.Col.HeaderActive,   srv_solid(imgui.Col.HeaderActive,   light and imgui.ImVec4(0.70, 0.70, 0.75, 1) or imgui.ImVec4(0.32, 0.32, 0.37, 1)) },
    }
    for i = 1, #srv_pal do imgui.PushStyleColor(srv_pal[i][1], srv_pal[i][2]) end
    if imgui.BeginPopup('##ahm_server_pick') then
        local pdl = imgui.GetWindowDrawList()
        local pwp = imgui.GetWindowPos()
        local pww = imgui.GetWindowWidth()
        local inner_w = pww - 2 * st.WindowPadding.x
        local row_h = frame_h + 2 * dpi
        if isKeyJustPressed(27) and not IS_MOBILE then imgui.CloseCurrentPopup() end

        local head_h = frame_h + 8 * dpi
        pcall(function()
            pdl:AddRectFilled(imgui.ImVec2(pwp.x + 1, pwp.y + 1), imgui.ImVec2(pwp.x + pww - 1, pwp.y + head_h),
                imgui.GetColorU32Vec4(light and imgui.ImVec4(0, 0, 0, 0.05) or imgui.ImVec4(1, 1, 1, 0.06)), st.PopupRounding, 3)
            pdl:AddLine(imgui.ImVec2(pwp.x + 1, pwp.y + head_h), imgui.ImVec2(pwp.x + pww - 1, pwp.y + head_h),
                imgui.GetColorU32Vec4(line_col), 1)
        end)
        imgui.AlignTextToFramePadding()
        imgui.TextColored(yellow, (fa.GLOBE or fa.SERVER or '') .. T(' Выбор сервера'))
        local xs = frame_h - 2 * dpi
        imgui.SameLine(0, 0)
        imgui.SetCursorPosX(pww - xs - st.WindowPadding.x)
        imgui.PushStyleColor(imgui.Col.Button, imgui.ImVec4(0, 0, 0, 0))
        imgui.PushStyleColor(imgui.Col.ButtonHovered, imgui.ImVec4(red.x, red.y, red.z, 0.35))
        imgui.PushStyleColor(imgui.Col.ButtonActive, imgui.ImVec4(red.x, red.y, red.z, 0.55))
        if imgui.Button((fa.XMARK or fa.CIRCLE_XMARK or 'X') .. '##ahm_srv_close', imgui.ImVec2(xs, xs)) then
            imgui.CloseCurrentPopup()
        end
        imgui.PopStyleColor(3)
        imgui.SetCursorPosY(head_h + 6 * dpi)
        imgui.PushStyleColor(imgui.Col.ChildBg, light and imgui.ImVec4(0, 0, 0, 0.04) or imgui.ImVec4(1, 1, 1, 0.05))
        if imgui.BeginChild('##srv_current', imgui.ImVec2(-1, 44 * dpi), true) then
            imgui.TextColored(muted, (fa.SERVER or '') .. T(' Текущий сервер'))
            imgui.TextColored(green, "%s", T(active_server))
            imgui.SameLine()
            if header_server ~= '' and header_server ~= active_server then
                imgui.TextColored(muted, '%s', T('· ' .. header_server))
            else
                imgui.TextColored(muted, T('· домашний'))
            end
        end
        imgui.EndChild()
        imgui.PopStyleColor()
        imgui.Spacing()

		if M.is_admin() then
			local servers_list = servers_list_cached()
			if #servers_list > 0 then
				imgui.TextColored(muted, '%s', T('Комната чата:'))
				local list_h = math.min(5, #servers_list) * (imgui.GetTextLineHeight() + 6 * dpi)
				imgui.PushStyleColor(imgui.Col.ChildBg, light and imgui.ImVec4(0, 0, 0, 0.04) or imgui.ImVec4(1, 1, 1, 0.05))
				if imgui.BeginChild('##ahm_srv_list', imgui.ImVec2(-1, list_h), true) then
					local idx = tonumber(M.server_pick_idx) or 1
					if idx < 1 or idx > #servers_list then idx = 1 end
					for i, s in ipairs(servers_list) do
						local label = T(tostring(s.name or '?') .. ' [' .. tostring(s.number or '?') .. ']')
						if imgui.Selectable(label .. '##ahm_srv_' .. i, i == idx) then
							M.server_pick_idx = i
						end
					end
				end
				imgui.EndChild()
				imgui.PopStyleColor()
				local idx = tonumber(M.server_pick_idx) or 1
				if idx < 1 or idx > #servers_list then idx = 1 end
				local selected = servers_list[idx]
				imgui.Spacing()
				local bw2 = (inner_w - st.ItemSpacing.x) / 2
				imgui.PushStyleColor(imgui.Col.Button, accent)
				imgui.PushStyleColor(imgui.Col.ButtonHovered, imgui.ImVec4(math.min(1, accent.x * 1.15), math.min(1, accent.y * 1.15), math.min(1, accent.z * 1.15), 1))
				imgui.PushStyleColor(imgui.Col.ButtonActive, imgui.ImVec4(accent.x * 0.85, accent.y * 0.85, accent.z * 0.85, 1))
				imgui.PushStyleColor(imgui.Col.Text, imgui.ImVec4(1, 1, 1, 1))
				if imgui.Button((fa.PLUG or fa.FOLDER_OPEN or '') .. ' ' .. T('Подключить'), imgui.ImVec2(bw2, row_h)) then
					local num = selected and selected.number
					imgui.CloseCurrentPopup()
					if num then M.set_server(num) end
				end
				imgui.SameLine()
				if imgui.Button((fa.ARROW_LEFT or fa.ROTATE_LEFT or '') .. ' ' .. T('Назад'), imgui.ImVec2(bw2, row_h)) then
					local had_lobby = M.admin_lobby ~= nil
					imgui.CloseCurrentPopup()
					if had_lobby then M.return_home() end
				end
				imgui.PopStyleColor(4)
			end
		else
            imgui.PushStyleColor(imgui.Col.Button, accent)
            imgui.PushStyleColor(imgui.Col.ButtonHovered, imgui.ImVec4(math.min(1, accent.x * 1.15), math.min(1, accent.y * 1.15), math.min(1, accent.z * 1.15), 1))
            imgui.PushStyleColor(imgui.Col.ButtonActive, imgui.ImVec4(accent.x * 0.85, accent.y * 0.85, accent.z * 0.85, 1))
            imgui.PushStyleColor(imgui.Col.Text, imgui.ImVec4(1, 1, 1, 1))
            if M.admin_lobby ~= '00' then
                if imgui.Button((fa.GLOBE or '') .. ' ' .. T('В межпроектный чат'), imgui.ImVec2(-1, row_h)) then
                    imgui.CloseCurrentPopup()
                    M.queue_task(0, function() M.set_server('00') end)
                end
            else
                if imgui.Button((fa.ROTATE_LEFT or '') .. ' ' .. T('На свой сервер'), imgui.ImVec2(-1, row_h)) then
                    imgui.CloseCurrentPopup()
                    M.queue_task(0, function() M.return_home() end)
                end
            end
            imgui.PopStyleColor(4)
        end

        imgui.Spacing()
        imgui.Separator()
        imgui.PushTextWrapPos(imgui.GetCursorPosX() + inner_w)
        if M.admin_lobby then
            imgui.TextColored(muted, T('Вы во временной комнате: после перезапуска мессенджера вернётся домашний сервер.'))
        else
            imgui.TextColored(muted, T('Переключение влияет только на чат мессенджера, игровой сервер не меняется.'))
        end
        imgui.PopTextWrapPos()
        imgui.EndPopup()
    end
    imgui.PopStyleColor(#srv_pal)
    local input_line_h = imgui.GetTextLineHeight() + st.FramePadding.y * 2
    local current_text = input_text()
    local nl = 1
    for _ in current_text:gmatch("\n") do nl = nl + 1 end
    local vis_lines = math.min(nl, M.MAX_INPUT_LINES or 2)
    local dynamic_input_h = math.min(input_line_h + (vis_lines - 1) * imgui.GetTextLineHeight(), ws.y * 0.35)
    local btn_size = dynamic_input_h
    local notice_line_h = imgui.GetTextLineHeight()
    local input_w = region_w - send_w - btn_size * 2 - st.ItemSpacing.x * 3
    local new_btn_h = ((M._new_count or 0) > 0 and M._at_bottom == false) and (frame_h + 2 * dpi) or 0
    local body_h = math.max(120 * dpi, imgui.GetContentRegionAvail().y - dynamic_input_h - st.ItemSpacing.y * 2 - new_btn_h)
    local hist_w = M.show_users and (region_w - users_w - st.ItemSpacing.x) or region_w
    if M.pinned then
        local pin_hidden = M.pinned_hidden == true
        local pin_h = (pin_hidden and (frame_h * 0.7) or frame_h) + 2 * dpi
        body_h = math.max(60 * dpi, body_h - pin_h - st.ItemSpacing.y)
        imgui.PushStyleColor(imgui.Col.ChildBg, light and imgui.ImVec4(0.98, 0.96, 0.86, 1) or imgui.ImVec4(0.16, 0.15, 0.10, 1))
        if imgui.BeginChild('##pinned_bar', imgui.ImVec2(region_w, pin_h), true, imgui.WindowFlags.NoScrollbar + imgui.WindowFlags.NoScrollWithMouse) then
            imgui.AlignTextToFramePadding()
            imgui.TextColored(yellow, (fa.THUMBTACK or fa.STAR or '') .. T(' Закреплено:'))
            if not pin_hidden then
                imgui.SameLine(0, 4 * dpi)
                local ptxt = M.to_utf8(M.pinned.sender) .. ': ' .. M.pinned.text
                if #ptxt > 90 then ptxt = ptxt:sub(1, 90):gsub('[\128-\191]+$', '') .. '...' end
                imgui.Text("%s", ptxt)
            end
            local btn_s = frame_h - 2 * dpi
            local right_x = imgui.GetWindowContentRegionMax().x
            local show_unpin = M.is_admin() and not pin_hidden
            imgui.SameLine(0, 0)
            imgui.SetCursorPosX(right_x - btn_s - (show_unpin and (btn_s + 2 * dpi) or 0))
            if imgui.Button((pin_hidden and (fa.CHEVRON_DOWN or '+') or (fa.CHEVRON_UP or '-')) .. '##pin_toggle', imgui.ImVec2(btn_s, btn_s)) then
                M.pinned_hidden = not pin_hidden
            end
            if show_unpin then
                imgui.SameLine(0, 2 * dpi)
                if imgui.Button((fa.CIRCLE_XMARK or 'X') .. '##unpin', imgui.ImVec2(btn_s, btn_s)) then
                    M.set_pin(M.pinned.id, false)
                    M.pinned = nil
                end
            end
        end
        imgui.EndChild()
        imgui.PopStyleColor()
    end

    imgui.PushStyleColor(imgui.Col.ChildBg, panel)
    if imgui.BeginChild('##messenger_history', imgui.ImVec2(hist_w, body_h), true) then
        local dl_child = imgui.GetWindowDrawList()
        M.hover_msg_id = nil
        local cmin, cmax = imgui.GetWindowContentRegionMin().x, imgui.GetWindowContentRegionMax().x
        local cw = cmax - cmin
        if M.my_banned then
            local avail = imgui.GetContentRegionAvail()
            imgui.SetCursorPosY(imgui.GetCursorPosY() + avail.y * 0.35)
            local text1 = (fa.BAN or '') .. ' ' .. T('Вы не можете читать сообщения')
            local text2 = T('Доступ к истории мессенджера закрыт администратором.')
            if M.my_ban_until >= 9999999999 then text2 = text2 .. '\n' .. T('Блокировка: навсегда')
            elseif M.my_ban_until > 0 then text2 = text2 .. '\n' .. T('Осталось: ') .. M.format_remaining(M.my_ban_until - os.time()) end
            imgui.SetCursorPosX(cmin + (cw - imgui.CalcTextSize(text1).x) * 0.5); imgui.TextColored(red, "%s", text1)
            imgui.SetCursorPosX(cmin + (cw - imgui.CalcTextSize(text2).x) * 0.5); imgui.TextColored(muted, "%s", text2)
        else
			local my_nick = M.get_nick()
			local mouse = nil
			pcall(function()
				local io = imgui.GetIO()
				if io then mouse = io.MousePos end
			end)
			local tl_key = table.concat({
				tostring(M.messages), tostring(M.system_messages),
				#M.messages, #M.system_messages,
				tostring(M.messages[1]), tostring(M.messages[#M.messages]),
				tostring(M.system_messages[1]), tostring(M.system_messages[#M.system_messages]),
				tostring(M.hide_system), M.last_id, M.last_system_id
			}, '|')
			if M._tl_key ~= tl_key then
				local t = {}
				for _, m in ipairs(M.messages) do m.is_system = false; t[#t + 1] = m end
				if not M.hide_system then for _, s in ipairs(M.system_messages) do s.is_system = true; t[#t + 1] = s end end
				table.sort(t, function(a, b)
					if a.timestamp and b.timestamp and a.timestamp ~= '' and b.timestamp ~= '' then
						if a.timestamp == b.timestamp then return (a.id or 0) < (b.id or 0) end
						return a.timestamp < b.timestamp
					end
					return (a.id or 0) < (b.id or 0)
				end)
				M._tl, M._tl_key = t, tl_key
			end
            local timeline = M._tl
            local trash_prefix = (fa.TRASH_CAN or '') .. ' '
            local deleted_label = T('Сообщение удалено')
            if #timeline == 0 then
                local hint = T('Сообщений пока нет - напишите первым!')
                imgui.SetCursorPosY(imgui.GetCursorPosY() + body_h * 0.35)
                imgui.SetCursorPosX(cmin + (cw - imgui.CalcTextSize(hint).x) * 0.5)
                imgui.TextColored(muted, "%s", hint)
            end

            local line_h = imgui.GetTextLineHeight()
            local pad = 8 * dpi
            local av_d = 26 * dpi
            local av_gap = 6 * dpi
            local max_bubble_w = cw * 0.72
            local max_inner_w = max_bubble_w - pad * 2
            local rounding = 12 * dpi
            local bubble_in_col   = light and imgui.ImVec4(0.87, 0.89, 0.92, 1) or imgui.ImVec4(0.17, 0.18, 0.22, 1)
            local bubble_out_col  = light and imgui.ImVec4(0.72, 0.90, 0.78, 1) or imgui.ImVec4(0.13, 0.38, 0.22, 1)
            local bubble_ment_col = light and imgui.ImVec4(0.98, 0.93, 0.75, 1) or imgui.ImVec4(0.40, 0.33, 0.10, 1)
            local text_on_in  = light and imgui.ImVec4(0.10, 0.10, 0.12, 1) or imgui.ImVec4(0.92, 0.93, 0.95, 1)
            local text_on_out = light and imgui.ImVec4(0.05, 0.20, 0.10, 1) or imgui.ImVec4(0.93, 0.98, 0.93, 1)
            local warn_icon = fa.TRIANGLE_EXCLAMATION or fa.CIRCLE_EXCLAMATION or '!'

            local function wrap_pixels(text, max_w)
                local w = math.floor(max_w)
                local cache = M._wrap_cache or {}
                local by_w = cache[w]
                if not by_w then by_w = {}; cache[w] = by_w end
                text = tostring(text)
                local cached = by_w[text]
                if cached then return cached end
                local out = {}
                for raw_line in tostring(text):gmatch('[^\n]+') do
                    local cur = ''
                    for word in raw_line:gmatch('%S+') do
                        local test = (cur == '') and word or (cur .. ' ' .. word)
                        if imgui.CalcTextSize(test).x <= max_w then
                            cur = test
                        else
                            if cur ~= '' then out[#out + 1] = cur end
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
                                out[#out + 1] = word:sub(1, cut)
                                word = word:sub(cut + 1)
                            end
                            cur = word
                        end
                    end
                    out[#out + 1] = cur
                end
                if #out == 0 then out[1] = '' end
                by_w[text] = out
                M._wrap_cache_n = (M._wrap_cache_n or 0) + 1
                if M._wrap_cache_n > 800 then
                    cache = {}
                    M._wrap_cache_n = 0
                end
                M._wrap_cache = cache
                return out
            end

            local function initials_of(nick)
                M._initials_cache = M._initials_cache or {}
                local initials_key = tostring(nick or '')
                local cached = M._initials_cache[initials_key]
                if cached then return cached end
                local clean = tostring(nick or ''):gsub('{%x%x%x%x%x%x}', '')
                local first = clean:match('^[%a%d_]+') or clean
                first = first:sub(1, 2)
                if type(string.rupper) == 'function' then first = first:rupper() else first = first:upper() end
                local result = M.to_utf8(first)
                if M._initials_cache then M._initials_cache[initials_key] = result end
                return result
            end

            local grp_sender, grp_ts, grp_day = nil, 0, nil
            for _, message in ipairs(timeline) do
                local m_epoch = message._epoch
                if m_epoch == nil then m_epoch = parse_iso_time(message.timestamp); message._epoch = m_epoch end
                if message._day_str == nil then message._day_str = (m_epoch > 0) and os.date('%d.%m.%Y', m_epoch) or false end
                local m_day = message._day_str or nil
                if m_day and m_day ~= grp_day then
                    grp_day = m_day
                    grp_sender, grp_ts = nil, 0
                    imgui.SetCursorPosX(cmin + (cw - imgui.CalcTextSize(m_day).x) * 0.5)
                    imgui.TextColored(muted, "%s", m_day)
                    imgui.Spacing()
                end
                if message.deleted or message.is_system then
                    grp_sender, grp_ts = nil, 0
                    local txt = message.deleted and (trash_prefix .. deleted_label)
                        or (warn_icon .. ' ' .. message.text)
                    if message.cleared then
                        local tw = imgui.CalcTextSize(txt).x
                        local cy = imgui.GetCursorScreenPos().y + imgui.GetTextLineHeight() * 0.5
                        local cx0 = cmin + (cw - tw) * 0.5
                        local dl = imgui.GetWindowDrawList()
                        if dl then
                            pcall(function()
                                dl:AddLine(imgui.ImVec2(cmin, cy), imgui.ImVec2(cx0 - 6 * dpi, cy), imgui.GetColorU32Vec4(muted), 1)
                                dl:AddLine(imgui.ImVec2(cx0 + tw + 6 * dpi, cy), imgui.ImVec2(cmax, cy), imgui.GetColorU32Vec4(muted), 1)
                            end)
                        end
                    end
                    imgui.SetCursorPosX(cmin + (cw - imgui.CalcTextSize(txt).x) * 0.5)
                    imgui.TextColored(muted, "%s", txt)
                    imgui.Spacing()
                else
                    local sender = tostring(message.sender or '')
                    local is_mine = (sender == my_nick and my_nick ~= '')
                    local any_mention = message.is_mentioned == true
                    local time = message_time(message.timestamp)
                    local same_group = (sender == grp_sender) and (m_epoch > 0) and (grp_ts > 0) and (m_epoch - grp_ts < 300)
                    grp_sender, grp_ts = sender, m_epoch
                    local is_sender_admin = M.admin_users[sender] == true or (is_mine and M.is_admin())
                    local is_banned = M.banned_users[sender] == true
                    local sender_col = is_sender_admin and gold or (is_banned and red or (((M.users[sender] or M.online_any[sender]) and green) or muted))
                    local server_tag = server_tag_for(sender, (message.home ~= '' and message.home) or nil)
                    local name_line = (is_sender_admin and ((fa.STAR or '') .. ' ') or '') .. M.to_utf8(sender) .. server_tag
                    local time_w = (time ~= '') and imgui.CalcTextSize(time).x or 0
                    local reacts = (M.msg_reactions or {})[message.id]
                    local react_keys = {}
                    if reacts then
                        for k, v in pairs(reacts) do if v.n > 0 then react_keys[#react_keys + 1] = k end end
                        table.sort(react_keys)
                    end
                    local has_reacts = #react_keys > 0

                    if M.show_avatars ~= false then
                        local body_lines = wrap_pixels(message.text, max_inner_w)
                        local show_name = (not is_mine) and not same_group
                        local inner_w = time_w
                        if show_name then inner_w = math.max(inner_w, imgui.CalcTextSize(name_line).x) end
                        for _, ln in ipairs(body_lines) do inner_w = math.max(inner_w, imgui.CalcTextSize(ln).x) end
                        local bubble_w = math.min(max_bubble_w, inner_w + pad * 2)
                        local total_lines = #body_lines + (show_name and 1 or 0) + ((time ~= '') and 1 or 0)
                        local bubble_h = total_lines * line_h + pad * 2
                        local cwp = imgui.GetWindowPos()
                        local y0 = imgui.GetCursorScreenPos().y
                        local bx, ax
                        if is_mine then
                            bx = cmax - av_d - av_gap - bubble_w
                            ax = cmax - av_d * 0.5
                        else
                            bx = cmin + av_d + av_gap
                            ax = cmin + av_d * 0.5
                        end
                        local av_bg, av_fg, av_glyph, av_out
                        if is_mine then
                            local mm, mi, mb, mf, mo = M.my_avatar()
                            av_bg = mb and imgui.ImVec4(mb[1] / 255, mb[2] / 255, mb[3] / 255, 1) or accent
                            av_fg = mf and imgui.ImVec4(mf[1] / 255, mf[2] / 255, mf[3] / 255, 1) or imgui.ImVec4(1, 1, 1, 1)
                            av_glyph = (mm == 'icon' and (fa[mi] or nil)) or initials_of(sender)
                            av_out = mo
                        else
                            local am, ai, ab, af, ao = resolve_other_avatar(sender, message)
                            av_bg = ab and imgui.ImVec4(ab[1] / 255, ab[2] / 255, ab[3] / 255, 1) or sender_col
                            av_fg = af and imgui.ImVec4(af[1] / 255, af[2] / 255, af[3] / 255, 1) or imgui.ImVec4(1, 1, 1, 1)
                            av_glyph = (am == 'icon' and (fa[ai] or nil)) or initials_of(sender)
                            av_out = ao
                        end
                        local av_cx = cwp.x + ax
                        local av_cy = y0 + bubble_h * 0.5
                        if not same_group then
                        pcall(function()
                            dl_child:AddCircleFilled(imgui.ImVec2(av_cx, av_cy), av_d * 0.5, imgui.GetColorU32Vec4(av_bg), 20)
                        end)
                        local gw = imgui.CalcTextSize(av_glyph).x
                        draw_glyph_outlined(imgui, dl_child, av_cx - gw * 0.5, av_cy - line_h * 0.5, av_glyph, imgui.GetColorU32Vec4(av_fg), av_out)
                        end
                        if is_mine and not same_group then
                            imgui.SetCursorScreenPos(imgui.ImVec2(cwp.x + ax - av_d * 0.5, y0 + bubble_h * 0.5 - av_d * 0.5))
                            imgui.PushStyleColor(imgui.Col.Button, imgui.ImVec4(0, 0, 0, 0))
                            imgui.PushStyleColor(imgui.Col.ButtonHovered, imgui.ImVec4(1, 1, 1, 0.10))
                            imgui.PushStyleColor(imgui.Col.ButtonActive, imgui.ImVec4(1, 1, 1, 0.18))
                            if imgui.Button('##self_av_' .. tostring(message.id), imgui.ImVec2(av_d, av_d)) then
                                M.profile_nick = sender; M.profile_msg = message; M.profile_want_open = true
                            end
                            imgui.PopStyleColor(3)
                        end
                        pcall(function()
                            dl_child:AddRectFilled(imgui.ImVec2(cwp.x + bx, y0), imgui.ImVec2(cwp.x + bx + bubble_w, y0 + bubble_h),
                                imgui.GetColorU32Vec4(any_mention and bubble_ment_col or (is_mine and bubble_out_col or bubble_in_col)), rounding)
                        end)
                        local ty = y0 + pad
                        if show_name then
                            imgui.SetCursorScreenPos(imgui.ImVec2(cwp.x + bx + pad, ty))
                            if is_banned then
                                draw_text_strikethrough(imgui, name_line, sender_col)
                            else
                                imgui.TextColored(sender_col, "%s", name_line)
                            end
                            if imgui.IsItemClicked() then
                                M.profile_nick = sender; M.profile_msg = message; M.profile_want_open = true
                            end
                            ty = ty + line_h
                        end
                        local tcol = is_mine and text_on_out or text_on_in
                        for _, ln in ipairs(body_lines) do
                            imgui.SetCursorScreenPos(imgui.ImVec2(cwp.x + bx + pad, ty))
                            imgui.TextColored(tcol, "%s", ln)
                            ty = ty + line_h
                        end
                        if time ~= '' then
                            local time_x = cwp.x + bx + bubble_w - pad - time_w
                            imgui.SetCursorScreenPos(imgui.ImVec2(time_x, ty))
                            imgui.TextColored(is_mine and text_on_out or muted, "%s", time)
                        end
						if mouse and mouse.x >= cwp.x + bx and mouse.x <= cwp.x + bx + bubble_w
							and mouse.y >= y0 and mouse.y <= y0 + bubble_h then
							M.hover_msg_id = message.id
						end
                        if has_reacts then
                            local pills = {}
                            local total_w = 0
                            for _, rk in ipairs(react_keys) do
                                local rv = reacts[rk]
                                local label = (fa[rk] or '?') .. ' ' .. tostring(rv.n)
                                local pill_w = imgui.CalcTextSize(label).x + 12 * dpi
                                pills[#pills + 1] = { rk = rk, rv = rv, label = label, w = pill_w }
                                total_w = total_w + pill_w + 4 * dpi
                            end
                            total_w = total_w - 4 * dpi
                            local pill_h = line_h + 2 * dpi
                            local ry = y0 + bubble_h + 1 * dpi
                            local rx = is_mine and (cwp.x + bx + bubble_w - total_w) or (cwp.x + bx)
                            local rx_min = cwp.x + cmin
                            local rx_max = cwp.x + cmax - total_w
                            if rx < rx_min then rx = rx_min end
                            if rx_max > rx_min and rx > rx_max then rx = rx_max end
                            for _, p in ipairs(pills) do
                                imgui.SetCursorScreenPos(imgui.ImVec2(rx, ry))
                                imgui.PushStyleColor(imgui.Col.Button, imgui.ImVec4(0, 0, 0, 0))
                                imgui.PushStyleColor(imgui.Col.ButtonHovered, imgui.ImVec4(1, 1, 1, 0.10))
                                imgui.PushStyleColor(imgui.Col.ButtonActive, imgui.ImVec4(1, 1, 1, 0.16))
                                if imgui.Button('##react_' .. tostring(message.id) .. '_' .. p.rk, imgui.ImVec2(p.w, pill_h)) then
                                    M.toggle_reaction(message.id, p.rk, message.server)
                                end
                                imgui.PopStyleColor(3)
                                pcall(function()
                                    dl_child:AddRectFilled(imgui.ImVec2(rx, ry), imgui.ImVec2(rx + p.w, ry + pill_h),
                                        p.rv.mine and imgui.GetColorU32Vec4(accent) or imgui.GetColorU32Vec4(light and imgui.ImVec4(0, 0, 0, 0.10) or imgui.ImVec4(1, 1, 1, 0.10)), pill_h * 0.5)
                                    dl_child:AddText(imgui.ImVec2(rx + 6 * dpi, ry + (pill_h - line_h) * 0.5),
                                        imgui.GetColorU32Vec4(p.rv.mine and imgui.ImVec4(1, 1, 1, 1) or (is_mine and text_on_out or text_on_in)), p.label)
                                end)
                                rx = rx + p.w + 4 * dpi
                            end
                        end
                        local row_extra = has_reacts and (line_h + 4 * dpi) or 0
                        imgui.SetCursorScreenPos(imgui.ImVec2(cwp.x + cmin, y0 + bubble_h + row_extra + (same_group and 2 * dpi or 6 * dpi)))
                    else
                        if is_banned then
                            draw_text_strikethrough(imgui, name_line, sender_col)
                        else
                            imgui.TextColored(sender_col, "%s", name_line)
                        end
                        if imgui.IsItemClicked() then
                            M.profile_nick = sender; M.profile_msg = message; M.profile_want_open = true
                        end
                        imgui.PushTextWrapPos(cmax - time_w - 2 * st.ItemSpacing.x)
                        if any_mention then imgui.PushStyleColor(imgui.Col.Text, yellow) end
                        imgui.TextWrapped("%s", message.text)
                        if imgui.IsItemHovered() then M.hover_msg_id = message.id end
                        if any_mention then imgui.PopStyleColor() end
                        imgui.PopTextWrapPos()
                        if time ~= '' then
                            local tx = cmax - time_w
                            if tx > imgui.GetCursorPosX() then imgui.SameLine() end
                            imgui.SetCursorPosX(tx)
                            imgui.TextColored(muted, "%s", time)
                        end
                        if has_reacts then
                            for i, rk in ipairs(react_keys) do
                                local rv = reacts[rk]
                                if i > 1 then imgui.SameLine(0, 4 * dpi) end
                                if rv.mine then
                                    imgui.PushStyleColor(imgui.Col.Button, accent)
                                    imgui.PushStyleColor(imgui.Col.Text, imgui.ImVec4(1, 1, 1, 1))
                                end
                                if imgui.SmallButton((fa[rk] or '?') .. ' ' .. rv.n .. '##cr_' .. tostring(message.id) .. '_' .. rk) then
                                    M.toggle_reaction(message.id, rk, message.server)
                                end
                                if rv.mine then imgui.PopStyleColor(2) end
                            end
                        end
                        imgui.Spacing()
                    end
                end
            end
            M._at_bottom = (imgui.GetScrollY() >= imgui.GetScrollMaxY() - 8)
            if M.auto_scroll then imgui.SetScrollHereY(1.0); M.auto_scroll = false; M._at_bottom = true end
            local total_msgs = #M.messages
            if M._at_bottom then
                M._new_count = 0
            elseif M._last_msg_count and total_msgs > M._last_msg_count then
                M._new_count = (M._new_count or 0) + (total_msgs - M._last_msg_count)
            end
            M._last_msg_count = total_msgs
        end
    end
    imgui.EndChild()
    imgui.PopStyleColor()

    if new_btn_h > 0 then
        if imgui.Button((fa.ARROW_DOWN or 'v') .. ' ' .. T('Новых сообщений: ') .. tostring(M._new_count) .. '##jump_bottom', imgui.ImVec2(-1, frame_h)) then
            M.auto_scroll = true
            M._new_count = 0
        end
    end

    local now_ts = os.time()
    local ni = 1
    while ni <= #M.notices do
        if M.notices[ni].until_ts <= now_ts then table.remove(M.notices, ni) else ni = ni + 1 end
    end
    if #M.notices > 0 then
        local wdl = imgui.GetWindowDrawList()
        if wdl then
            local base = imgui.GetCursorScreenPos()
            local ny = base.y - 2 * dpi
            for i = #M.notices, 1, -1 do
                local n = M.notices[i]
                local col = n.kind == 'err' and red or yellow
                local ntxt = (fa.TRIANGLE_EXCLAMATION or '!') .. ' ' .. n.text
                local nw = imgui.CalcTextSize(ntxt).x
                local x = wp.x + ws.x - nw - 12 * dpi
                ny = ny - notice_line_h - 4 * dpi
                local bg = light and imgui.ImVec4(0.15, 0.15, 0.15, 0.88) or imgui.ImVec4(0.04, 0.04, 0.04, 0.88)
                pcall(function()
                    wdl:AddRectFilled(imgui.ImVec2(x - 8 * dpi, ny - 2 * dpi), imgui.ImVec2(x + nw + 8 * dpi, ny + notice_line_h + 2 * dpi), imgui.GetColorU32Vec4(bg), 4 * dpi)
                    wdl:AddText(imgui.ImVec2(x, ny), imgui.GetColorU32Vec4(col), ntxt)
                end)
            end
        end
    end

    local rmb = false
    pcall(function() rmb = imgui.IsMouseReleased(1) end)
    local win_hov = true
    pcall(function()
        local hf = imgui.HoveredFlags
        win_hov = imgui.IsWindowHovered(hf and hf.ChildWindows or 0)
    end)
    if rmb and M.hover_msg_id and win_hov then
        M.msg_ctx_id = M.hover_msg_id
        local ok, io = pcall(imgui.GetIO)
        if ok and io and io.MousePos then
            M.msg_ctx_pos = { x = io.MousePos.x, y = io.MousePos.y }
        else
            M.msg_ctx_pos = { x = wp.x + ws.x * 0.5, y = wp.y + ws.y * 0.5 }
        end
        imgui.OpenPopup('##msg_ctx')
    end
    local ctx_open = imgui.BeginPopup('##msg_ctx')
    if ctx_open then
        if M.msg_ctx_pos and type(imgui.SetWindowPos) == 'function' then
            pcall(imgui.SetWindowPos, imgui.ImVec2(M.msg_ctx_pos.x, M.msg_ctx_pos.y), imgui.Cond.Always)
        end
        local mid = M.msg_ctx_id
        local mmsg = nil
        for _, mm in ipairs(M.messages) do
            if mm.id == mid then mmsg = mm break end
        end
        if mmsg then
            imgui.TextDisabled("%s", T('Сообщение от ') .. M.to_utf8(mmsg.sender) .. ' · ' .. message_time(mmsg.timestamp))
            imgui.Separator()
            imgui.TextDisabled(T('Реакция:'))
            for i, key in ipairs(REACT_ICONS) do
                if i > 1 then imgui.SameLine(0, 2 * dpi) end
                if imgui.SmallButton((fa[key] or '?') .. '##rct_' .. key) then
                    M.toggle_reaction(mid, key, mmsg.server)
                    imgui.CloseCurrentPopup()
                end
            end
            imgui.Separator()
            if imgui.SmallButton((fa.COPY or '') .. ' ' .. T('Скопировать текст')) then
                pcall(setClipboardText, to_clip(mmsg.text))
                imgui.CloseCurrentPopup()
            end
            if not mmsg.deleted and tostring(mmsg.sender or '') ~= M.get_nick() then
                if imgui.SmallButton((fa.FLAG or fa.TRIANGLE_EXCLAMATION or '') .. ' ' .. T('Пожаловаться')) then
                    M.report_message(mmsg)
                    imgui.CloseCurrentPopup()
                end
            end
            if imgui.SmallButton((fa.AT or '@') .. ' ' .. T('Упомянуть')) then
                insert_to_input('@' .. M.to_utf8(mmsg.sender) .. ' ')
                imgui.CloseCurrentPopup()
            end
            if imgui.SmallButton((fa.USER or fa.CIRCLE_INFO or '') .. ' ' .. T('Профиль')) then
                M.profile_nick = mmsg.sender; M.profile_msg = mmsg; M.profile_want_open = true
                imgui.CloseCurrentPopup()
            end
            if M.is_admin() then
                if imgui.SmallButton((fa.THUMBTACK or fa.STAR or '') .. ' ' .. T((M.pinned and M.pinned.id == mid) and 'Открепить' or 'Закрепить')) then
                    if M.pinned and M.pinned.id == mid then M.set_pin(mid, false)
                    else M.set_pin(mid, true) end
                    imgui.CloseCurrentPopup()
                end
                if imgui.SmallButton((fa.USER_SHIELD or fa.GEAR or '') .. ' ' .. T('Админ-панель')) then
                    M.admin_panel = { id = mmsg.id, sender = mmsg.sender, text = mmsg.text, time = message_time(mmsg.timestamp) }
                    M.admin_confirm = nil
                    M.admin_panel_want_open = true
                    imgui.CloseCurrentPopup()
                end
            end
        else
            imgui.CloseCurrentPopup()
        end
        imgui.EndPopup()
    else
        M.msg_ctx_pos = nil
    end

    if M.show_users then
        imgui.SameLine()
        imgui.PushStyleColor(imgui.Col.ChildBg, panel)
        if imgui.BeginChild('##messenger_user_list', imgui.ImVec2(users_w, body_h), true) then
            local ucmin, ucmax = imgui.GetWindowContentRegionMin().x, imgui.GetWindowContentRegionMax().x
            imgui.AlignTextToFramePadding()
            imgui.TextColored(green, fa.USERS or '')
            imgui.SameLine(0, 4 * dpi)
            imgui.Text(T('Онлайн: '))
            imgui.SameLine(0, 2 * dpi)
            imgui.TextColored(green, "%s", tostring(helper_online))
            imgui.SameLine(0, 2 * dpi)
            imgui.TextColored(muted, "%s", '/ ' .. tostring(#(M.all_users or {})))
            local hide_label = T('Скрыть')
            local hide_w = imgui.CalcTextSize(hide_label).x + 2 * st.FramePadding.x
            imgui.SameLine(0, 0)
            imgui.SetCursorPosX(ucmax - hide_w)
            if imgui.SmallButton(hide_label .. '##hide_users') then M.show_users = false end
            imgui.Separator()
            if #(M.all_users or {}) == 0 then
                imgui.TextColored(muted, T('Загрузка списка...'))
                if M.last_error ~= '' then
                    imgui.TextColored(red, T('Ошибка: '))
                    imgui.SameLine()
                    imgui.TextDisabled("%s", M.to_utf8(ru_net_error(M.last_error)))
                end
            end
            local at_w = imgui.CalcTextSize('@').x + 2 * st.FramePadding.x
            for _, user in ipairs(M.all_users or {}) do
                local nick = tostring(user.nick or '')
                local since = since_text(user.first_seen)
                local is_admin_user = user.admin == true or M.admin_users[nick] == true
                local is_online = user.online == true
                local is_banned = M.banned_users[nick] == true
                local col = is_admin_user and gold or (is_banned and red or (is_online and green or red))
                imgui.TextColored(is_online and green or red, fa.CIRCLE or fa.CIRCLE_CHECK or '*')
                imgui.SameLine(0, 4 * dpi)
                local icon = is_admin_user and ((fa.STAR or '') .. ' ') or ''
                local text = icon .. M.to_utf8(nick) .. server_tag_for(nick)
                if is_banned then
                    draw_text_strikethrough(imgui, text, col)
                else
                    imgui.TextColored(col, "%s", text)
                end
                if imgui.IsItemClicked() and M.is_admin() then
                    M.admin_panel = { id = nil, sender = nick, text = '', time = '', since = since }
                    M.admin_confirm = nil
                    M.admin_panel_want_open = true
                end
                if imgui.IsItemHovered() then
                    local lines = {}
                    if since ~= '' then lines[#lines + 1] = T('С хелпером с ') .. since end
                    local dev = M.user_devices[nick] or user.device or ''
                    if dev ~= '' then
                        local dev_label = (dev == 'MOBILE') and T('мобильное устройство') or ((dev == 'PC') and T('ПК') or dev)
                        lines[#lines + 1] = T('Устройство: ') .. dev_label
                    end
                    local frac = M.user_fractions[nick] or user.fraction or ''
                    if frac ~= '' then lines[#lines + 1] = T('Фракция: ') .. frac end
                    local ban_left = M.restriction_left(nick, 'ban')
                    local mute_left = M.restriction_left(nick, 'mute')
                    if is_banned and ban_left > 0 then
                        lines[#lines + 1] = T('Блокировка: ') .. M.format_remaining(ban_left)
                    elseif mute_left > 0 then
                        lines[#lines + 1] = T('Мут: ') .. M.format_remaining(mute_left)
                    end
                    if #lines > 0 then imgui.SetTooltip("%s", table.concat(lines, '\n')) end
                end
                imgui.SameLine(0, 0)
                imgui.SetCursorPosX(ucmax - at_w)
                if imgui.SmallButton('@##mention_' .. nick) then M.insert_mention(nick) end
                if imgui.IsItemHovered() then imgui.SetTooltip(T('Упомянуть')) end
            end
        end
        imgui.EndChild()
        imgui.PopStyleColor()
    end

    if M.admin and type(M.admin.draw_panel) == 'function' then
        M.admin.draw_panel({ M = M, imgui = imgui, fa = fa, u8 = u8, dpi = dpi, st = st, yellow = yellow, gold = gold, red = red })
    end

    if M.profile_want_open then
        M.profile_want_open = false
        imgui.OpenPopup('##ahm_profile')
    end
    if M.profile_nick and imgui.BeginPopupModal('##ahm_profile', nil, imgui.WindowFlags.AlwaysAutoResize + imgui.WindowFlags.NoResize) then
        local pn = M.profile_nick
        local pm = M.profile_msg
        local am, ai, ab, af, ao = resolve_other_avatar(pn, pm)
        local av_d2 = 40 * dpi
        local ap = imgui.GetCursorScreenPos()
        local dl_p = imgui.GetWindowDrawList()
        local av_bg = ab and imgui.ImVec4(ab[1] / 255, ab[2] / 255, ab[3] / 255, 1) or imgui.ImVec4(0.30, 0.50, 0.80, 1)
        local av_fg = af and imgui.ImVec4(af[1] / 255, af[2] / 255, af[3] / 255, 1) or imgui.ImVec4(1, 1, 1, 1)
        local ini = tostring(pn):sub(1, 2)
        if type(string.rupper) == 'function' then ini = ini:rupper() else ini = ini:upper() end
        local glyph = (am == 'icon' and (fa[ai] or nil)) or M.to_utf8(ini)
        if dl_p then
            pcall(function()
                dl_p:AddCircleFilled(imgui.ImVec2(ap.x + av_d2 * 0.5, ap.y + av_d2 * 0.5), av_d2 * 0.5, imgui.GetColorU32Vec4(av_bg), 24)
            end)
        end
        local gw = imgui.CalcTextSize(glyph).x
        draw_glyph_outlined(imgui, dl_p, ap.x + av_d2 * 0.5 - gw * 0.5, ap.y + av_d2 * 0.5 - imgui.GetTextLineHeight() * 0.5, glyph, imgui.GetColorU32Vec4(av_fg), ao)
        imgui.Dummy(imgui.ImVec2(av_d2, av_d2))
        imgui.SameLine(0, 8 * dpi)
        imgui.BeginGroup()
        local is_adm = M.admin_users[pn] == true
        local is_ban = M.banned_users[pn] == true
        local nick_col = is_adm and gold or (is_ban and red or green)
        imgui.TextColored(nick_col, "%s", (is_adm and ((fa.STAR or '') .. ' ') or '') .. M.to_utf8(pn) .. server_tag_for(pn))
        local frac = M.user_fractions[pn] or ''
        if frac ~= '' then imgui.TextColored(muted, '%s', T('Фракция: ') .. frac) end
        local home = M.user_servers[pn] or ''
        local dev = M.user_devices[pn] or ''
        if home ~= '' or dev ~= '' then
            imgui.TextColored(muted, '%s', T('Сервер: ') .. (home ~= '' and home or '-') .. '  ' .. T('Устройство: ') .. (dev ~= '' and dev or '-'))
        end
        if is_adm then imgui.TextColored(gold, (fa.USER_SHIELD or '') .. ' ' .. T('Администратор')) end
        if is_ban then imgui.TextColored(red, (fa.BAN or '') .. ' ' .. T('Заблокирован')) end
        local mu = M.mute_until[pn] or 0
        if mu > os.time() then imgui.TextColored(yellow, (fa.CLOCK or '') .. ' ' .. T('Мут: ') .. M.format_remaining(mu - os.time())) end
        imgui.EndGroup()
        imgui.Separator()
        if imgui.Button((fa.AT or '@') .. ' ' .. T('Упомянуть'), imgui.ImVec2(-1, 25 * dpi)) then
            insert_to_input('@' .. M.to_utf8(pn) .. ' ')
            M.profile_nick = nil
            imgui.CloseCurrentPopup()
        end
        if pm and not pm.deleted and tostring(pm.sender or '') ~= M.get_nick() then
            if imgui.Button((fa.FLAG or fa.TRIANGLE_EXCLAMATION or '') .. ' ' .. T('Пожаловаться'), imgui.ImVec2(-1, 25 * dpi)) then
                M.report_message(pm)
                M.profile_nick = nil
                imgui.CloseCurrentPopup()
            end
        end
        if M.is_admin() then
            if imgui.Button((fa.USER_SHIELD or fa.GEAR or '') .. ' ' .. T('Админ-панель'), imgui.ImVec2(-1, 25 * dpi)) then
                M.admin_panel = { id = pm and pm.id or nil, sender = pn, text = pm and pm.text or '', time = pm and message_time(pm.timestamp) or '' }
                M.admin_confirm = nil
                M.admin_panel_want_open = true
                M.profile_nick = nil
                imgui.CloseCurrentPopup()
            end
        end
        if imgui.Button(T('Закрыть'), imgui.ImVec2(-1, 25 * dpi)) then
            M.profile_nick = nil
            imgui.CloseCurrentPopup()
        end
        imgui.EndPopup()
    else
        M.profile_nick = nil
    end

    local old_scroll_size = st.ScrollbarSize
    st.ScrollbarSize = 0
    imgui.PushStyleColor(imgui.Col.FrameBg, input_bg)
    imgui.PushStyleColor(imgui.Col.FrameBgHovered, input_bg)
    imgui.PushStyleColor(imgui.Col.FrameBgActive, input_bg)
    imgui.PushItemWidth(input_w)
    imgui.InputTextMultiline('##messenger_input_' .. tostring(M.input_gen or 0), M.input, 4096, imgui.ImVec2(input_w, dynamic_input_h))
    imgui.PopItemWidth()
    imgui.PopStyleColor(3)
    st.ScrollbarSize = old_scroll_size
    if imgui.IsItemHovered() then imgui.SetTooltip(T('Enter - новая строка. Отправка - кнопкой справа.')) end
    local rmin, rmax = imgui.GetItemRectMin(), imgui.GetItemRectMax()
    local cc = utf16_len(current_text)
    local ctxt = tostring(cc) .. '/' .. tostring(MENTION_MAX_CHARS)
    local ccol = cc > MENTION_MAX_CHARS and red or (cc > MENTION_MAX_CHARS - 56 and yellow or muted)
    local cw2 = imgui.CalcTextSize(ctxt).x
    local wdl = imgui.GetWindowDrawList()
    if wdl then
        wdl:AddText(imgui.ImVec2(rmax.x - cw2 - 6 * dpi, rmax.y - imgui.GetTextLineHeight() - 2 * dpi), imgui.GetColorU32Vec4(ccol), ctxt)
        if current_text == '' then
            wdl:AddText(imgui.ImVec2(rmin.x + 6 * dpi, rmin.y + 4 * dpi), imgui.GetColorU32Vec4(muted), T('Написать сообщение...'))
        end
    end
    imgui.SameLine()
    imgui.PushStyleColor(imgui.Col.Button, btn_bg)
    imgui.PushStyleColor(imgui.Col.ButtonHovered, btn_hover)
    imgui.PushStyleColor(imgui.Col.ButtonActive, btn_active)
    if imgui.Button((fa.FACE_SMILE or ':)') .. '##emoji_btn', imgui.ImVec2(btn_size, btn_size)) then imgui.OpenPopup('##emoji_popup') end
    imgui.PopStyleColor(3)
    if imgui.BeginPopup('##emoji_popup') then
        imgui.Text(T('Эмодзи:'))
        imgui.Separator()
        for i, key in ipairs(EMOJIS_ICONS) do
            if (i - 1) % 6 ~= 0 then imgui.SameLine() end
            if fa[key] then
                if imgui.Button(fa[key] .. '##emj_' .. i, imgui.ImVec2(30 * dpi, 30 * dpi)) then
                    insert_to_input(fa[key])
                    imgui.CloseCurrentPopup()
                end
            end
        end
        imgui.EndPopup()
    end

    imgui.SameLine()
    imgui.PushStyleColor(imgui.Col.Button, btn_bg)
    imgui.PushStyleColor(imgui.Col.ButtonHovered, btn_hover)
    imgui.PushStyleColor(imgui.Col.ButtonActive, btn_active)
    if imgui.Button('@##mention_btn', imgui.ImVec2(btn_size, btn_size)) then imgui.OpenPopup('##mention_popup') end
    imgui.PopStyleColor(3)
    if imgui.BeginPopup('##mention_popup') then
        imgui.TextColored(muted, T('Личные упоминания: @ID или @Nickname'))
        local is_cross_server = M.is_cross()
        if is_cross_server then
            imgui.TextColored(red, (fa.BAN or '') .. T(' Упоминания групп запрещены в межпроектном чате'))
            imgui.TextColored(muted, T('Используйте только эмодзи и личные упоминания (@ник)'))
        else
            imgui.Separator()
            if not M.is_admin() then
                local elapsed = os.time() - (M.last_group_mention_at or 0)
                if elapsed < M.MENTION_COOLDOWN then
                    imgui.TextColored(red, (fa.CLOCK or '') .. T(string.format(' КД: %d сек', M.MENTION_COOLDOWN - elapsed)))
                else
                    imgui.TextColored(green, (fa.CIRCLE_CHECK or '') .. T(' Готово к использованию'))
                end
                imgui.Separator()
            end
            imgui.TextColored(muted, T('Фракции:'))
            for _, mode in ipairs(MENTION_MODES) do
                if imgui.SmallButton('@' .. mode .. '##mode_' .. mode) then
                    insert_to_input('@' .. mode)
                    imgui.CloseCurrentPopup()
                end
                imgui.SameLine()
            end
            imgui.NewLine()
        end
        imgui.EndPopup()
    end

    imgui.SameLine()
    imgui.PushStyleColor(imgui.Col.Button, accent)
    imgui.PushStyleColor(imgui.Col.ButtonHovered, imgui.ImVec4(math.min(1, accent.x * 1.15), math.min(1, accent.y * 1.15), math.min(1, accent.z * 1.15), 1))
    imgui.PushStyleColor(imgui.Col.ButtonActive, imgui.ImVec4(accent.x * 0.85, accent.y * 0.85, accent.z * 0.85, 1))
    imgui.PushStyleColor(imgui.Col.Text, imgui.ImVec4(1, 1, 1, 1))
    if imgui.Button((fa.PAPER_PLANE or '>') .. T(' Отправить'), imgui.ImVec2(send_w, dynamic_input_h)) then
        local text = input_text()
        if trim(text) == '' then
            notice(su8('Введите сообщение'), 'warn')
        elseif utf16_len(text) > MENTION_MAX_CHARS then
            notice(su8('Слишком длинное сообщение: максимум 256 символов'), 'err')
        elseif M.send(text) then
            if M.input then ffi.fill(M.input, ffi.sizeof(M.input), 0) end
            M.input_gen = (M.input_gen or 0) + 1
        end
    end
    imgui.PopStyleColor(4)

    if M.window[0] ~= true then M.chat_open = false end
    imgui.End()
end

local function enter_room(lobby)
    M._room_gen = (M._room_gen or 0) + 1
    local room_gen = M._room_gen
    M.admin_lobby = lobby
    M.messages, M.system_messages = {}, {}
    M.load_room_state()
    M.session = ''
    M.pending_initial_sync = true
    M._hist_paging = false
    if M.admin and M.admin._hist_base_max then
        M.max_messages = M.admin._hist_base_max
        M.admin._hist_base_max = nil
    end
    M.msg_reactions, M.pinned = {}, nil
    M.all_users, M.online_any, M.users = {}, {}, {}
    M._users_rev = (M._users_rev or 0) + 1
    M.last_fetch_users, M.last_fetch_crowns = 0, 0
    if not M._pending_heartbeat then
        M._pending_heartbeat = true
        M.heartbeat(function(ok)
            M._pending_heartbeat = false
            if M._room_gen ~= room_gen then return end
            if ok then
                M.poll(true)
                if M.chat_open then
                    M._fetch_users_silent = true
                    M.queue_task(1, function()
                        if M._room_gen ~= room_gen then return end
                        M.last_fetch_users = 0
                        M.fetch_users(true)
                    end)
                    M.queue_task(2, function()
                        if M._room_gen ~= room_gen then return end
                        M.last_fetch_crowns = 0
                        M.fetch_crowns(true)
                    end)
                end
            end
        end)
    end
end

function M.return_home()
	enter_room(nil)
end

function M.set_server(value)
	local str_val = tostring(value)
	if str_val == '0' or str_val == '' then
		enter_room(nil)
		return
	end
	local cross = (str_val == '00' or str_val == 'Межпроектный')
	if not cross and not M.is_admin() then
		M.print('Другие серверы доступны только администраторам.')
		return
	end
	local num = tonumber(str_val) or 0
	if not cross and (num < 1 or num > 1000) then return end
	enter_room(cross and '00' or (num < 10 and string.format('0%d', num) or tostring(num)))
end

function M.print(text)
	local n = ctx().settings and ctx().settings.notifications
	local m = (type(n) == 'table' and n.mode) or nil
	if m ~= 'chat' and m ~= 'cards' and m ~= 'both' and m ~= 'off' then
		m = (type(n) == 'table' and n.overlay == false) and 'chat' or 'both'
	end
	if m == 'cards' or m == 'off' then return end
	if type(sampAddChatMessage) == 'function' then
		local prefix = tostring(ctx().chat_prefix or 'Arizona Helper')
		local safe_text = to_clip(tostring(text))
		sampAddChatMessage('[' .. prefix .. '] {ffffff}' .. safe_text, ctx().message_color or 40703)
	end
end

function M.init(opts)
    M.ctx = opts or {}
    local ctx_opts = M.ctx
    if M.admin and type(M.admin.init) == 'function' then
        local admin_inited = pcall(M.admin.init, { 
            config_dir = ctx_opts.config_dir or '', 
            chat_prefix = ctx_opts.chat_prefix, 
            message_color = ctx_opts.message_color, 
            decodeJson = ctx_opts.decodeJson, 
            encodeJson = ctx_opts.encodeJson, 
            asyncHttpRequest = ctx_opts.asyncHttpRequest, 
            backup_file_for = ctx_opts.backup_file_for, 
            ensure_backup_dir = ctx_opts.ensure_backup_dir, 
            copy_file = ctx_opts.copy_file, 
            backups_enabled = ctx_opts.backups_enabled, 
        })
        if not admin_inited then M.admin = nil end
    end
    M.disabled = ctx_opts.disabled == true
    local config = read_config()
    M.base_url = M.default_url
    M.server = tonumber(ctx_opts.server or config.server or 1) or 1
    M.hwid = tostring(config.hwid or '')
	M.room_last_ids = type(config.room_last_ids) == 'table' and config.room_last_ids or {}
	M.load_room_state()
    M.hide_system = config.hide_system == true
    M.show_avatars = config.show_avatars ~= false
    M.chat_crowns = config.chat_crowns ~= false
	M.chat_nick_color = tostring(config.chat_nick_color or '{FFD700}')
	M.cleared_rooms = type(config.cleared_rooms) == 'table' and config.cleared_rooms or {}
    M.avatar_mode = config.avatar_mode or 'letters'
    M.avatar_icon = config.avatar_icon or 'FACE_SMILE'
    M.avatar_outline = tonumber(config.avatar_outline) or 1
    M.avatar_bg = type(config.avatar_bg) == 'table' and config.avatar_bg or nil
    M.avatar_fg = type(config.avatar_fg) == 'table' and config.avatar_fg or nil
	if M.hwid == '' and not M.disabled then
		M.hwid = make_hwid()
	end
    M.enabled = (not M.disabled) and M.base_url ~= ''
    if ctx_opts.enabled ~= nil then M.enabled = ctx_opts.enabled == true and M.base_url ~= '' end
	M.save_config(M._cfg_need_write == true)
    if ctx().imgui then
        M.window = ctx().imgui.new.bool(false)
        M.input = ctx().imgui.new.char[4096]('')
        if ffi_ok then
            M.admin_mute_buf = ffi.new("int[1]", 15)
        end
        if not M._onframe_registered then
        M._onframe_registered = true
        ctx().imgui.OnFrame(function() return M.window and M.window[0] end, function(player) M.draw(player) end)
    end
    end
    if type(ctx().module) == 'table' then
        ctx().module.Messenger = M
        ctx().module.HelperUsers = setmetatable({}, {
            __index = function(_, key)
                if key == 'list' then return M.users end
                return nil
            end
        })
    end
    M.start()
    M.load_room_state()
    if M.enabled and M.session == '' and not M._pending_heartbeat then
        M._pending_heartbeat = true
        M.pending_initial_sync = true
        M.heartbeat(function(ok)
            M._pending_heartbeat = false
            if ok and M.pending_initial_sync then
                M.pending_initial_sync = false
                M.poll(true)
            end
        end)
    end
    return M
end

return M