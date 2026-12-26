--[[
     ~ Dynamic Island
     ~ iOS-style music island with Spotify controls, covers, accent color and synced lyrics
     ~ author: Hanagumori
]]

local qLocalization = (function()
	local lib = {}

	local a = function(...)
		return ...
	end

	local state = {
		lang = Menu.Find("SettingsHidden", "", "", "", "Main", "Language"),
		instances = {},
	}

	local setters = {
		ToolTip = "tooltip",
	}

	local helpers
	do
		helpers = {
			resolve = a(function(root, path)
				if type(path) ~= "string" or path == "" or path:sub(1, 1) == "." or path:sub(-1) == "." or path:find("..", 1, true) then
					return nil
				end

				for key in path:gmatch("[^.]+") do
					if type(root) ~= "table" then
						return nil
					end

					root = root[key]
				end

				if type(root) == "string" then return root end
				return nil
			end),

			is_object = a(function(value)
				return type(value) == "table" or type(value) == "userdata"
			end),

			has_method = a(function(object, name)
				return helpers.is_object(object) and type(object[name]) == "function"
			end),

			is_menu_object = a(function(value)
				return helpers.has_method(value, "Name") and helpers.has_method(value, "Type")
			end),

			is_list = a(function(value)
				if type(value) ~= "table" or #value == 0 then
					return false
				end

				for i = 1, #value do
					if type(value[i]) ~= "string" then
						return false
					end
				end

				return true
			end),

			is_indexed_list = a(function(object)
				return helpers.has_method(object, "List") and not helpers.has_method(object, "ListEnabled")
			end),
		}
	end

	function lib.new(translations)
		local languages = {}

		for i, name in ipairs(state.lang and state.lang:List() or {}) do
			local code = name:match("%a+")
			if code then languages[i - 1] = code end
		end

		local localization = {
			translations = translations,
			languages = languages,
			objects = {},
			targets = setmetatable({}, { __mode = "k" }),
		}

		local methods
		do
			methods = {
				get_language = a(function(language_index)
					if language_index == nil and state.lang then
						language_index = state.lang:Get()
					end

					local code = localization.languages[language_index]
					if not code then return "en" end
					if localization.translations[code] then return code end
					code = code:lower()
					if localization.translations[code] then return code end
					code = code:sub(1, 2)
					return localization.translations[code] and code or "en"
				end),

				localize = a(function(path, language_index)
					if type(path) ~= "string" then
						return path
					end

					local language = methods.get_language(language_index)

					return helpers.resolve(localization.translations[language], path)
						or helpers.resolve(localization.translations.en, path)
						or path
				end),

				has = a(function(path)
					if type(path) ~= "string" or path == "" then return false end
					for _, dictionary in pairs(localization.translations) do
						if helpers.resolve(dictionary, path) ~= nil then return true end
					end
					return false
				end),

				localize_items = a(function(items, language_index)
					local result, localized = {}, false

					for i = 1, #items do
						local value = items[i]

						if methods.has(value) then
							result[i] = methods.localize(value, language_index)
							localized = true
						else
							result[i] = value
						end
					end

					return result, localized
				end),

				apply = a(function(object, kind, path, language_index)
					if kind == "label" then
						if methods.has(path) then
							object:ForceLocalization(methods.localize(path, language_index))
						end
					elseif kind == "tooltip" then
						object:ToolTip(methods.localize(path, language_index))
					elseif kind == "items" then
						local value = object:Get()

						object:Update((methods.localize_items(path, language_index)))
						object:Set(value)
					end
				end),

				track = a(function(object, kind, path, apply_now)
					local record = localization.objects[object]

					if path == nil then
						if record then
							record[kind] = nil
							if next(record) == nil then localization.objects[object] = nil end
						end
						return
					end

					if record == nil then
						record = {}
						localization.objects[object] = record
					end

					record[kind] = path

					if apply_now then
						methods.apply(object, kind, path)
					end
				end),

				register = a(function(object, path)
					object = localization.targets[object] or object
					if type(path) ~= "string" or path == "" or not helpers.has_method(object, "ForceLocalization") then
						return
					end

					methods.track(object, "label", path, true)
				end),

				update = a(function(language_index)
					for object, record in pairs(localization.objects) do
						for kind, path in pairs(record) do
							methods.apply(object, kind, path, language_index)
						end
					end
				end),

				wrap = a(function(target, bind_self)
					if not helpers.is_object(target) then
						return target
					end
					target = localization.targets[target] or target

					local proxy

					proxy = setmetatable({}, {
						__index = function(_, key)
							local member = target[key]

							if type(member) ~= "function" then
								return member
							end

							return function(...)
								local args = table.pack(...)

								if bind_self and args[1] == proxy then
									table.move(args, 2, args.n, 1)
									args[args.n] = nil
									args.n = args.n - 1
								end

								if key == "Switch" and args.n < 2 then
									args[2] = false
									args.n = 2
								end

								local name_path, item_paths, setter_path
								local update_items = key == "Update" and helpers.is_indexed_list(target)

								if setters[key] then
									if methods.has(args[1]) then
										setter_path = args[1]
										args[1] = methods.localize(args[1])
									end
								else
									local name_index = bind_self and 1 or args.n

									if methods.has(args[name_index]) then
										name_path = args[name_index]
									end

									local items_index

									if key == "Combo" then
										items_index = 2
									elseif update_items then
										items_index = 1
									end

									if items_index ~= nil and helpers.is_list(args[items_index]) then
										local items, localized = methods.localize_items(args[items_index])

										if localized then
											item_paths = table.move(args[items_index], 1, #items, 1, {})
											args[items_index] = items
										end
									end
								end

								local results

								if bind_self then
									results = table.pack(member(target, table.unpack(args, 1, args.n)))
								else
									results = table.pack(member(table.unpack(args, 1, args.n)))
								end

								if setters[key] and args.n > 0 then
									methods.track(target, setters[key], setter_path, false)
								elseif update_items and args.n > 0 then
									methods.track(target, "items", item_paths, false)
									item_paths = nil
								end

								for i = 1, results.n do
									local result = results[i]

									if helpers.is_menu_object(result) then
										if name_path then
											methods.register(result, name_path)
										end

										if item_paths then
											methods.track(result, "items", item_paths, false)
											item_paths = nil
										end

										results[i] = methods.wrap(result, true)
									end
								end

								if item_paths then
									methods.track(target, "items", item_paths, false)
								end

								return table.unpack(results, 1, results.n)
							end
						end,

						__newindex = function(_, key, value)
							target[key] = value
						end,
					})

					localization.targets[proxy] = target
					return proxy
				end),
			}
		end

		state.instances[methods] = true

		return {
			GetLanguage = methods.get_language,

			Get = methods.localize,
			Localize = methods.localize,

			Update = methods.update,
			Register = methods.register,

			Wrap = methods.wrap,

			WrapLibrary = function(library)
				return methods.wrap(library, false)
			end,
		}
	end

	if state.lang then
		state.lang:SetCallback(function(this)
			local language_index = this:Get()

			for methods in pairs(state.instances) do
				methods.update(language_index)
			end
		end, true)
	end

	return lib
end)()

local chronos = require("chronos")

local localization = qLocalization.new({
	en = {
		di_group_main = "Bridge",
		di_group_display = "Display",
		di_enable = "Enable",
		di_port = "Local port",
		di_port_tip = "Must match DynamicIslandBridge.exe (default 47321).",
		di_reconnect_btn = "Reconnect",
		di_bind_toggle = "Play / Pause",
		di_bind_next = "Next track",
		di_bind_prev = "Previous track",
		di_bind_expand = "Expand / Collapse",
		di_status_prefix = "Status: %s",
		di_st_off = "Disabled",
		di_st_connecting = "Connecting...",
		di_st_ok = "Connected",
		di_st_ok_src = "Connected (%s)",
		di_st_idle = "No active playback",
		di_st_offline = "Bridge offline",
		di_display_mode = "Island mode",
		di_mode_auto = "Auto (hover)",
		di_mode_compact = "Always compact",
		di_mode_expanded = "Always expanded",
		di_lyrics = "Synced lyrics",
		di_gear_lyrics = "Lyrics settings",
		di_lyrics_compact = "Show in compact pill",
		di_lyrics_lines = "Expanded lines",
		di_lyrics_offset = "Sync offset",
		di_lyrics_offset_tip = "Positive shows lines earlier,\nnegative delays them.",
		di_lyric_width = "Max pill width",
		di_cover_art = "Album cover",
		di_cover_accent = "Cover accent color",
		di_cover_accent_tip = "Uses dominant color sent by bridge.\nUses picked color as fallback.",
		di_accent_color = "Fallback accent",
		di_hide_idle = "Hide when idle",
		di_blur = "Background blur",
		di_gear_look = "Appearance",
		di_scale = "Scale",
		di_pos_x = "Position X",
		di_pos_y = "Top offset",
		di_opacity = "Opacity",
		di_poll_interval = "Poll interval",
		di_debug = "Debug log",
		di_lyrics_loading = "Searching lyrics...",
		di_lyrics_none = "No synced lyrics",
		di_waiting_track = "Nothing playing",
		di_offline_hint = "Run DynamicIslandBridge.exe",
	},
	ru = {
		di_group_main = "Мост",
		di_group_display = "Отображение",
		di_enable = "Включить",
		di_port = "Локальный порт",
		di_port_tip = "Должен совпадать с DynamicIslandBridge.exe (по умолчанию 47321).",
		di_reconnect_btn = "Переподключить",
		di_bind_toggle = "Пауза / Плей",
		di_bind_next = "Следующий трек",
		di_bind_prev = "Предыдущий трек",
		di_bind_expand = "Раскрыть / Свернуть",
		di_status_prefix = "Статус: %s",
		di_st_off = "Выключен",
		di_st_connecting = "Подключение...",
		di_st_ok = "Подключено",
		di_st_ok_src = "Подключено (%s)",
		di_st_idle = "Ничего не играет",
		di_st_offline = "Мост не запущен",
		di_display_mode = "Режим острова",
		di_mode_auto = "Авто (наведение)",
		di_mode_compact = "Всегда компактный",
		di_mode_expanded = "Всегда раскрытый",
		di_lyrics = "Синхронизированный текст",
		di_gear_lyrics = "Настройки текста",
		di_lyrics_compact = "Показывать в плашке",
		di_lyrics_lines = "Строк в раскрытом",
		di_lyrics_offset = "Смещение текста",
		di_lyrics_offset_tip = "Плюс показывает строки раньше,\nминус задерживает.",
		di_lyric_width = "Макс. ширина плашки",
		di_cover_art = "Обложка альбома",
		di_cover_accent = "Цвет из обложки",
		di_cover_accent_tip = "Берёт доминантный цвет от моста.\nПри неудаче используется выбранный цвет.",
		di_accent_color = "Запасной цвет",
		di_hide_idle = "Скрывать в простое",
		di_blur = "Размытие фона",
		di_gear_look = "Оформление",
		di_scale = "Масштаб",
		di_pos_x = "Позиция X",
		di_pos_y = "Отступ сверху",
		di_opacity = "Непрозрачность",
		di_poll_interval = "Интервал опроса",
		di_debug = "Отладка",
		di_lyrics_loading = "Поиск текста...",
		di_lyrics_none = "Текст не найден",
		di_waiting_track = "Ничего не играет",
		di_offline_hint = "Запусти DynamicIslandBridge.exe",
	},
})

local UI = localization.WrapLibrary(Menu)
local L = localization.Get

local K = {
	ROUND_ALL = Enum.DrawFlags.RoundCornersAll,
	LYRICS_CACHE_MAX = 40,
	DEFAULT_PORT = 47321,
	WIDTH_TIME = 0.22,
	HEIGHT_TIME = 0.22,
	LYRIC_SLIDE_TIME = 0.22,
	COLOR_SPEED = 8,
	ALPHA_SPEED = 14,
	EQ_SPEED = 14,
	MARQUEE_SPEED = 32,
	MARQUEE_PAUSE = 1.6,
	COMPACT_H = 34,
	COMPACT_COVER = 22,
	COMPACT_MIN_W = 108,
	EXPANDED_W = 320,
	EXPANDED_PAD_X = 14,
	EXPANDED_PAD_Y = 12,
	EXPANDED_COVER = 48,
	EXPANDED_RADIUS = 26,
	PROGRESS_H = 4,
	CONTROL_BTN = 28,
	PLAY_BTN = 34,
	FONT_TITLE = 13,
	FONT_SUB = 11,
	FONT_TIME = 10,
	FONT_LYRIC_COMPACT = 12,
	FONT_LYRIC_MAIN = 12,
	FONT_LYRIC_DIM = 11,
	BASE_BG_R = 10,
	BASE_BG_G = 10,
	BASE_BG_B = 13,
}

local SVG = {
	play = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><path fill="#FFFFFF" d="M8 5.14v13.72c0 .9 1 1.44 1.76.96l10.6-6.86a1.14 1.14 0 0 0 0-1.92L9.76 4.18C9 3.7 8 4.24 8 5.14z"/></svg>',
	pause = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><rect x="6" y="4.5" width="4.5" height="15" rx="1.6" fill="#FFFFFF"/><rect x="13.5" y="4.5" width="4.5" height="15" rx="1.6" fill="#FFFFFF"/></svg>',
	prev = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><path fill="#FFFFFF" d="M18 6.4v11.2c0 .8-.9 1.3-1.6.85L8.6 13.6v4a1 1 0 0 1-2 0V6.4a1 1 0 0 1 2 0v4l7.8-4.85c.7-.45 1.6.05 1.6.85z"/></svg>',
	next = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><path fill="#FFFFFF" d="M6 6.4v11.2c0 .8.9 1.3 1.6.85l7.8-4.85v4a1 1 0 0 0 2 0V6.4a1 1 0 0 0-2 0v4L7.6 5.55C6.9 5.1 6 5.6 6 6.4z"/></svg>',
	note = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><path fill="#FFFFFF" d="M12 3v10.55A4 4 0 1 0 14 17V7h4V3h-6z"/></svg>',
	lyrics = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><path fill="#FFFFFF" d="M4 6.5A1.5 1.5 0 0 1 5.5 5h13a1.5 1.5 0 0 1 0 3h-13A1.5 1.5 0 0 1 4 6.5zm0 5.5a1.5 1.5 0 0 1 1.5-1.5h9a1.5 1.5 0 0 1 0 3h-9A1.5 1.5 0 0 1 4 12zm1.5 4a1.5 1.5 0 0 0 0 3h5a1.5 1.5 0 0 0 0-3h-5z"/></svg>',
}

local ui = {}
local state = {
	conn_state = "connecting",
	source_name = "",
	poll_busy = false,
	lyrics_busy = false,
	control_busy = false,
	next_poll_at = 0,
	next_lyrics_try = 0,
	backoff_until = 0,
	sync_at = 0,
	manual_expanded = false,
	lyrics_open = true,
	hover_island = false,
	hover_kind = nil,
	seek_rect = nil,
	swallow = false,
	seeking = false,
	track = nil,
	cover_mem = {},
	cover_handle = nil,
	cover_tag = nil,
	accent_rgb = nil,
	lyrics_cache = {},
	lyrics_order = {},
	lyrics_key = nil,
	lyrics_data = nil,
	active_lyric_idx = 0,
	prev_lyric_idx = 0,
	lyric_anim_t = 1,
	last_status_text = "",
	last_err_logged = nil,
	eq_phase = 0,
	marquee_title = { text = "", offset = 0, timer = 0, dir = 1 },
	marquee_artist = { text = "", offset = 0, timer = 0, dir = 1 },
	marquee_compact = { text = "", offset = 0, timer = 0, dir = 1 },
}

local anim = {
	w = nil,
	w_from = 0,
	w_to = 0,
	w_t = 1,
	h = nil,
	h_from = 0,
	h_to = 0,
	h_t = 1,
	alpha = 0,
	expand = 0,
	accent_r = 29,
	accent_g = 185,
	accent_b = 84,
	target_r = 29,
	target_g = 185,
	target_b = 84,
	eq = { 0.25, 0.25, 0.25, 0.25 },
	dt = 0.016,
}

local assets = {
	loaded = false,
	font_bold = 0,
	font_norm = 0,
	svg = {},
}

local util = {}

function util.clamp(v, lo, hi)
	if v < lo then return lo end
	if v > hi then return hi end
	return v
end

function util.smooth(cur, target, speed, dt)
	return cur + (target - cur) * (1 - math.exp(-dt * speed))
end

function util.ease_out_cubic(t)
	local k = 1 - t
	return 1 - k * k * k
end

function util.url_encode(str)
	if type(str) ~= "string" then return "" end
	return (str:gsub("([^%w%-_%.~])", function(c)
		return string.format("%%%02X", string.byte(c))
	end))
end

function util.format_time(ms)
	local sec = math.max(0, math.floor((ms or 0) / 1000))
	return string.format("%d:%02d", math.floor(sec / 60), sec % 60)
end

function util.color_to_rgb(c)
	if not c then return 29, 185, 84 end
	return c.r or 29, c.g or 185, c.b or 84
end

local safe_json = {}

function safe_json.decode(str)
	if type(str) ~= "string" then return nil end
	local len = #str
	local pos = 1

	local function skip_ws()
		while pos <= len do
			local b = string.byte(str, pos)
			if b == 32 or b == 9 or b == 10 or b == 13 then
				pos = pos + 1
			else
				return
			end
		end
	end

	local parse_value

	local function parse_hex4()
		if pos + 3 > len then return nil end
		local seg = str:sub(pos, pos + 3)
		if not seg:match("^[%x][%x][%x][%x]$") then return nil end
		pos = pos + 4
		return tonumber(seg, 16)
	end

	local function parse_string()
		if string.byte(str, pos) ~= 34 then return nil end
		pos = pos + 1
		local out = {}
		local chunk_start = pos
		while pos <= len do
			local b = string.byte(str, pos)
			if b == 34 then
				if pos > chunk_start then
					out[#out + 1] = str:sub(chunk_start, pos - 1)
				end
				pos = pos + 1
				return table.concat(out)
			elseif b == 92 then
				if pos > chunk_start then
					out[#out + 1] = str:sub(chunk_start, pos - 1)
				end
				pos = pos + 1
				if pos > len then return nil end
				local esc = string.byte(str, pos)
				pos = pos + 1
				if esc == 34 then out[#out + 1] = '"'
				elseif esc == 92 then out[#out + 1] = "\\"
				elseif esc == 47 then out[#out + 1] = "/"
				elseif esc == 98 then out[#out + 1] = "\b"
				elseif esc == 102 then out[#out + 1] = "\f"
				elseif esc == 110 then out[#out + 1] = "\n"
				elseif esc == 114 then out[#out + 1] = "\r"
				elseif esc == 116 then out[#out + 1] = "\t"
				elseif esc == 117 then
					local cp = parse_hex4()
					if not cp then return nil end
					if cp >= 0xD800 and cp <= 0xDBFF then
						if pos + 1 <= len and string.byte(str, pos) == 92 and string.byte(str, pos + 1) == 117 then
							pos = pos + 2
							local low = parse_hex4()
							if low and low >= 0xDC00 and low <= 0xDFFF then
								cp = 0x10000 + ((cp - 0xD800) << 10) + (low - 0xDC00)
							else
								return nil
							end
						else
							cp = 0xFFFD
						end
					elseif cp >= 0xDC00 and cp <= 0xDFFF then
						cp = 0xFFFD
					end
					out[#out + 1] = utf8.char(cp)
				else
					return nil
				end
				chunk_start = pos
			else
				pos = pos + 1
			end
		end
		return nil
	end

	local function parse_number()
		local s, e = str:find("^%-?%d+%.?%d*[eE]?[%+%-]?%d*", pos)
		if not s then return nil end
		local num = tonumber(str:sub(s, e))
		if not num then return nil end
		pos = e + 1
		return num
	end

	local function parse_array()
		pos = pos + 1
		local arr = {}
		skip_ws()
		if pos <= len and string.byte(str, pos) == 93 then
			pos = pos + 1
			return arr
		end
		local idx = 1
		while pos <= len do
			local val, ok = parse_value()
			if not ok then return nil end
			arr[idx] = val
			idx = idx + 1
			skip_ws()
			if pos > len then return nil end
			local b = string.byte(str, pos)
			if b == 44 then
				pos = pos + 1
				skip_ws()
			elseif b == 93 then
				pos = pos + 1
				return arr
			else
				return nil
			end
		end
		return nil
	end

	local function parse_object()
		pos = pos + 1
		local obj = {}
		skip_ws()
		if pos <= len and string.byte(str, pos) == 125 then
			pos = pos + 1
			return obj
		end
		while pos <= len do
			skip_ws()
			local k = parse_string()
			if k == nil then return nil end
			skip_ws()
			if pos > len or string.byte(str, pos) ~= 58 then return nil end
			pos = pos + 1
			skip_ws()
			local val, ok = parse_value()
			if not ok then return nil end
			obj[k] = val
			skip_ws()
			if pos > len then return nil end
			local b = string.byte(str, pos)
			if b == 44 then
				pos = pos + 1
			elseif b == 125 then
				pos = pos + 1
				return obj
			else
				return nil
			end
		end
		return nil
	end

	parse_value = function()
		skip_ws()
		if pos > len then return nil, false end
		local b = string.byte(str, pos)
		if b == 34 then
			local s = parse_string()
			return s, s ~= nil
		elseif b == 123 then
			local o = parse_object()
			return o, o ~= nil
		elseif b == 91 then
			local a = parse_array()
			return a, a ~= nil
		elseif b == 116 and str:sub(pos, pos + 3) == "true" then
			pos = pos + 4
			return true, true
		elseif b == 102 and str:sub(pos, pos + 4) == "false" then
			pos = pos + 5
			return false, true
		elseif b == 110 and str:sub(pos, pos + 3) == "null" then
			pos = pos + 4
			return nil, true
		elseif b == 45 or (b >= 48 and b <= 57) then
			local n = parse_number()
			return n, n ~= nil
		end
		return nil, false
	end

	local val, ok = parse_value()
	if not ok then return nil end
	return val
end

local function log(text)
	if ui.debug and ui.debug:Get() then
		Log.Write("[Dynamic Island] " .. text)
	end
end

local bridge = {}

function bridge.base_url()
	local raw = ui.port and ui.port:Get() or tostring(K.DEFAULT_PORT)
	local p = tonumber(raw)
	if not p or p < 1024 or p > 65535 then p = K.DEFAULT_PORT end
	return "http://127.0.0.1:" .. tostring(math.floor(p))
end

function bridge.update_status_label()
	if not ui.status_label then return end
	local val
	if state.conn_state == "ok" and state.source_name ~= "" then
		val = string.format(L("di_st_ok_src"), state.source_name)
	else
		val = L("di_st_" .. state.conn_state)
	end
	local text = string.format(L("di_status_prefix"), val)
	if text ~= state.last_status_text then
		state.last_status_text = text
		ui.status_label:Name(text)
	end
end

function bridge.apply_accent(rgb)
	if ui.cover_accent:Get() and type(rgb) == "table" and rgb[1] and rgb[2] and rgb[3] then
		anim.target_r = util.clamp(math.floor(rgb[1] + 0.5), 0, 255)
		anim.target_g = util.clamp(math.floor(rgb[2] + 0.5), 0, 255)
		anim.target_b = util.clamp(math.floor(rgb[3] + 0.5), 0, 255)
	else
		local r, g, b = util.color_to_rgb(ui.accent_color:Get())
		anim.target_r, anim.target_g, anim.target_b = r, g, b
	end
end

function bridge.update_cover(cover_path, cover_ver)
	if not ui.cover_art:Get() or type(cover_path) ~= "string" or cover_path == "" then
		state.cover_handle = nil
		state.cover_tag = nil
		return
	end
	local tag = cover_path .. "#" .. tostring(cover_ver or 0)
	if tag == state.cover_tag then return end
	state.cover_tag = tag
	local cached = state.cover_mem[tag]
	if cached ~= nil then
		state.cover_handle = cached or nil
		return
	end
	local handle = Render.LoadImage(cover_path)
	if type(handle) == "number" and handle > 0 then
		state.cover_mem[tag] = handle
		state.cover_handle = handle
		log("cover loaded: " .. tag)
	else
		state.cover_mem[tag] = false
		state.cover_handle = nil
		log("cover load failed: " .. cover_path)
	end
end

function bridge.store_lyrics(key, status, raw_lines)
	local lines = {}
	if type(raw_lines) == "table" then
		for i = 1, #raw_lines do
			local it = raw_lines[i]
			if type(it) == "table" and it.t ~= nil and type(it.s) == "string" then
				lines[#lines + 1] = { time = tonumber(it.t) or 0, text = it.s }
			end
		end
	end
	local rec = { status = status or "none", lines = lines }
	if status ~= "loading" then
		if not state.lyrics_cache[key] then
			state.lyrics_order[#state.lyrics_order + 1] = key
			if #state.lyrics_order > K.LYRICS_CACHE_MAX then
				local oldest = table.remove(state.lyrics_order, 1)
				state.lyrics_cache[oldest] = nil
			end
		end
		state.lyrics_cache[key] = rec
	end
	if state.lyrics_key == key then
		state.lyrics_data = rec
		state.active_lyric_idx = 0
		state.prev_lyric_idx = 0
		state.lyric_anim_t = 1
	end
end

function bridge.request_lyrics(key)
	if not ui.lyrics:Get() or type(key) ~= "string" or key == "" then return end
	state.lyrics_key = key
	local cached = state.lyrics_cache[key]
	if cached then
		state.lyrics_data = cached
		return
	end
	if state.lyrics_busy then return end
	state.lyrics_busy = true
	local url = bridge.base_url() .. "/lyrics?key=" .. util.url_encode(key)
	HTTP.Request("GET", url, { timeout = 4 }, function(res)
		state.lyrics_busy = false
		local code = tonumber(res and res.code)
		if code ~= 200 then return end
		local data = safe_json.decode(res.response)
		if not data or data.ok ~= true then return end
		local st = type(data.status) == "string" and data.status or "none"
		if st == "loading" then
			state.next_lyrics_try = chronos.nanotime() + 0.6
			if state.lyrics_key == key then
				state.lyrics_data = { status = "loading", lines = {} }
			end
			return
		end
		bridge.store_lyrics(key, st, data.lines)
		log("lyrics loaded: " .. st .. " (" .. tostring(type(data.lines) == "table" and #data.lines or 0) .. ")")
	end)
end

function bridge.find_lyric_index(lines, pos_ms)
	local n = #lines
	if n == 0 or pos_ms < lines[1].time then return 0 end
	local lo, hi, best = 1, n, 1
	while lo <= hi do
		local mid = (lo + hi) >> 1
		if lines[mid].time <= pos_ms then
			best = mid
			lo = mid + 1
		else
			hi = mid - 1
		end
	end
	return best
end

function bridge.current_progress_ms()
	local tr = state.track
	if not tr then return 0 end
	local dur = math.max(1, tr.duration_ms or 1)
	if not tr.is_playing then return util.clamp(tr.progress_ms or 0, 0, dur) end
	local elapsed = (chronos.nanotime() - state.sync_at) * 1000
	return util.clamp((tr.progress_ms or 0) + elapsed, 0, dur)
end

function bridge.poll(force)
	local now = chronos.nanotime()
	if state.poll_busy then return end
	if not force and now < state.backoff_until then return end

	state.poll_busy = true
	HTTP.Request("GET", bridge.base_url() .. "/status", { timeout = 2 }, function(res)
		state.poll_busy = false
		local code = tonumber(res and res.code)
		local resp_now = chronos.nanotime()

		if code ~= 200 then
			state.conn_state = "offline"
			state.source_name = ""
			if state.track then state.track.is_playing = false end
			state.backoff_until = resp_now + 3.0
			if state.last_err_logged ~= code then
				state.last_err_logged = code
				log("bridge offline: " .. tostring(code))
			end
			return
		end

		local data = safe_json.decode(res.response)
		if not data or data.ok ~= true then
			state.conn_state = "offline"
			state.backoff_until = resp_now + 2.0
			return
		end

		state.last_err_logged = nil
		state.backoff_until = 0

		if data.has_track ~= true then
			state.conn_state = "idle"
			state.source_name = ""
			state.track = nil
			state.cover_handle = nil
			state.cover_tag = nil
			state.lyrics_key = nil
			state.lyrics_data = nil
			state.accent_rgb = nil
			bridge.apply_accent(nil)
			return
		end

		state.conn_state = "ok"
		state.source_name = type(data.source) == "string" and data.source or ""

		local track_key = type(data.track_key) == "string" and data.track_key or ""
		local prev_key = state.track and state.track.key
		local dur = math.max(1000, tonumber(data.duration_ms) or 1000)
		local prog = util.clamp(tonumber(data.progress_ms) or 0, 0, dur)

		state.track = {
			key = track_key,
			title = type(data.title) == "string" and data.title or "",
			artist = type(data.artist) == "string" and data.artist or "",
			album = type(data.album) == "string" and data.album or "",
			duration_ms = dur,
			progress_ms = prog,
			is_playing = data.is_playing == true,
			cover_path = type(data.cover_path) == "string" and data.cover_path or "",
			cover_version = tonumber(data.cover_version) or 0,
			lyrics_status = type(data.lyrics_status) == "string" and data.lyrics_status or "none",
		}
		state.sync_at = resp_now

		if type(data.accent) == "table" and #data.accent == 3 then
			state.accent_rgb = data.accent
		end
		bridge.apply_accent(state.accent_rgb)
		bridge.update_cover(state.track.cover_path, state.track.cover_version)

		if track_key ~= prev_key then
			log("track: " .. state.track.artist .. " - " .. state.track.title .. " [" .. state.source_name .. "]")
			state.marquee_title.offset, state.marquee_title.timer, state.marquee_title.dir = 0, 0, 1
			state.marquee_artist.offset, state.marquee_artist.timer, state.marquee_artist.dir = 0, 0, 1
			state.marquee_compact.offset, state.marquee_compact.timer, state.marquee_compact.dir = 0, 0, 1
			state.active_lyric_idx = 0
			state.prev_lyric_idx = 0
			state.lyric_anim_t = 1
			state.lyrics_data = nil
			state.next_lyrics_try = 0
			if ui.lyrics:Get() then
				bridge.request_lyrics(track_key)
			end
		elseif ui.lyrics:Get() and track_key ~= "" then
			local cached = state.lyrics_cache[track_key]
			if not cached and not state.lyrics_busy and resp_now >= state.next_lyrics_try then
				if state.track.lyrics_status ~= "loading" or resp_now >= state.next_lyrics_try then
					bridge.request_lyrics(track_key)
				end
			end
		end
	end)
end

function bridge.send_control(action, position_ms)
	if state.control_busy then return end
	local url = bridge.base_url() .. "/control?action=" .. util.url_encode(action)
	if action == "seek" and position_ms then
		url = url .. "&position_ms=" .. tostring(math.max(0, math.floor(position_ms)))
		if state.track then
			state.track.progress_ms = util.clamp(position_ms, 0, state.track.duration_ms)
			state.sync_at = chronos.nanotime()
		end
	elseif action == "toggle" and state.track then
		state.track.progress_ms = bridge.current_progress_ms()
		state.track.is_playing = not state.track.is_playing
		state.sync_at = chronos.nanotime()
	end

	state.control_busy = true
	HTTP.Request("POST", url, {
		headers = { ["Content-Length"] = "0" },
		data = "",
		timeout = 3,
	}, function(res)
		state.control_busy = false
		log("control " .. action .. " -> " .. tostring(res and res.code))
		state.next_poll_at = chronos.nanotime() + 0.12
	end)
end

local function reconnect_now()
	state.backoff_until = 0
	state.next_poll_at = 0
	state.last_err_logged = nil
	bridge.poll(true)
end

do
	local tab = UI.Create("Scripts", "Scripts", "Dynamic Island")
	tab:Icon("\u{f001}")

	local page = tab:Create("Settings")
	local g_main = page:Create("di_group_main", Enum.GroupSide.Left)
	local g_disp = page:Create("di_group_display", Enum.GroupSide.Right)

	ui.enable = g_main:Switch("di_enable", true, "\u{f011}")
	ui.port = g_main:Input("di_port", tostring(K.DEFAULT_PORT), "\u{f1e6}")
	ui.port:ToolTip("di_port_tip")
	ui.status_label = g_main:Label("di_status_prefix", "\u{f05a}")
	ui.reconnect_btn = g_main:Button("di_reconnect_btn", reconnect_now)

	ui.bind_toggle = g_main:Bind("di_bind_toggle", Enum.ButtonCode.KEY_NONE, "\u{f144}")
	ui.bind_next = g_main:Bind("di_bind_next", Enum.ButtonCode.KEY_NONE, "\u{f051}")
	ui.bind_prev = g_main:Bind("di_bind_prev", Enum.ButtonCode.KEY_NONE, "\u{f048}")
	ui.bind_expand = g_main:Bind("di_bind_expand", Enum.ButtonCode.KEY_NONE, "\u{f065}")

	ui.display_mode = g_disp:Combo("di_display_mode", { "di_mode_auto", "di_mode_compact", "di_mode_expanded" }, 0)
	ui.display_mode:Icon("\u{f1de}")

	ui.lyrics = g_disp:Switch("di_lyrics", true, "\u{f036}")
	local g_lyrics = ui.lyrics:Gear("di_gear_lyrics")
	ui.lyrics_compact = g_lyrics:Switch("di_lyrics_compact", true, "\u{f06e}")
	ui.lyrics_lines = g_lyrics:Slider("di_lyrics_lines", 1, 5, 3, "%d")
	ui.lyrics_lines:Icon("\u{f0cb}")
	ui.lyrics_offset = g_lyrics:Slider("di_lyrics_offset", -2000, 2000, 0, "%d ms")
	ui.lyrics_offset:Icon("\u{f017}")
	ui.lyrics_offset:ToolTip("di_lyrics_offset_tip")
	ui.lyric_width = g_lyrics:Slider("di_lyric_width", 160, 420, 260, "%d px")
	ui.lyric_width:Icon("\u{f337}")

	ui.cover_art = g_disp:Switch("di_cover_art", true, "\u{f03e}")
	ui.cover_accent = g_disp:Switch("di_cover_accent", true, "\u{f53f}")
	ui.cover_accent:ToolTip("di_cover_accent_tip")
	ui.accent_color = ui.cover_accent:ColorPicker("di_accent_color", Color(29, 185, 84, 255))
	ui.hide_idle = g_disp:Switch("di_hide_idle", true, "\u{f070}")

	ui.blur = g_disp:Switch("di_blur", true, "\u{f042}")
	local g_look = ui.blur:Gear("di_gear_look")
	ui.scale = g_look:Slider("di_scale", 70, 160, 100, "%d%%")
	ui.scale:Icon("\u{f065}")
	ui.pos_x = g_look:Slider("di_pos_x", 0, 100, 50, "%d%%")
	ui.pos_x:Icon("\u{f337}")
	ui.pos_y = g_look:Slider("di_pos_y", 0, 600, 12, "%d px")
	ui.pos_y:Icon("\u{f338}")
	ui.opacity = g_look:Slider("di_opacity", 40, 100, 92, "%d%%")
	ui.opacity:Icon("\u{f043}")
	ui.poll_interval = g_look:Slider("di_poll_interval", 0.2, 2.0, 0.4, "%.1f s")
	ui.poll_interval:Icon("\u{f021}")
	ui.debug = g_look:Switch("di_debug", false, "\u{f188}")
end

local function refresh_bind_names()
	ui.bind_toggle:Properties(L("di_bind_toggle"))
	ui.bind_next:Properties(L("di_bind_next"))
	ui.bind_prev:Properties(L("di_bind_prev"))
	ui.bind_expand:Properties(L("di_bind_expand"))
	state.last_status_text = ""
	bridge.update_status_label()
end

local function refresh_disabled()
	local on = ui.enable:Get()
	local lyr = on and ui.lyrics:Get()
	ui.port:Disabled(not on)
	ui.reconnect_btn:Disabled(not on)
	ui.bind_toggle:Disabled(not on)
	ui.bind_next:Disabled(not on)
	ui.bind_prev:Disabled(not on)
	ui.bind_expand:Disabled(not on)
	ui.display_mode:Disabled(not on)
	ui.lyrics:Disabled(not on)
	ui.lyrics_compact:Disabled(not lyr)
	ui.lyrics_lines:Disabled(not lyr)
	ui.lyrics_offset:Disabled(not lyr)
	ui.lyric_width:Disabled(not lyr)
	ui.cover_art:Disabled(not on)
	ui.cover_accent:Disabled(not on)
	ui.accent_color:Disabled(not on)
	ui.hide_idle:Disabled(not on)
	ui.blur:Disabled(not on)
	ui.scale:Disabled(not on)
	ui.pos_x:Disabled(not on)
	ui.pos_y:Disabled(not on)
	ui.opacity:Disabled(not on)
	ui.poll_interval:Disabled(not on)
	ui.debug:Disabled(not on)
	if not on then
		state.conn_state = "off"
		bridge.update_status_label()
	end
end

ui.enable:SetCallback(refresh_disabled, true)
ui.cover_accent:SetCallback(function()
	bridge.apply_accent(state.accent_rgb)
end)
ui.accent_color:SetCallback(function()
	if not ui.cover_accent:Get() then
		bridge.apply_accent(nil)
	end
end)
ui.cover_art:SetCallback(function()
	if ui.cover_art:Get() and state.track then
		state.cover_tag = nil
		bridge.update_cover(state.track.cover_path, state.track.cover_version)
	else
		state.cover_handle = nil
		state.cover_tag = nil
	end
end)
ui.lyrics:SetCallback(function()
	refresh_disabled()
	if ui.lyrics:Get() and state.track and state.track.key ~= "" then
		bridge.request_lyrics(state.track.key)
	end
end)

refresh_bind_names()
do
	local lang_widget = Menu.Find("SettingsHidden", "", "", "", "Main", "Language")
	if lang_widget then lang_widget:SetCallback(refresh_bind_names) end
end

local renderer = {}

function renderer.ensure_assets()
	if assets.loaded then return end
	assets.loaded = true
	assets.font_bold = Render.LoadFont("Inter", Enum.FontCreate.FONTFLAG_ANTIALIAS, Enum.FontWeight.BOLD)
	assets.font_norm = Render.LoadFont("Inter", Enum.FontCreate.FONTFLAG_ANTIALIAS, Enum.FontWeight.NORMAL)
	if not assets.font_bold or assets.font_bold == 0 then
		assets.font_bold = Render.LoadFont("Segoe UI", Enum.FontCreate.FONTFLAG_ANTIALIAS, Enum.FontWeight.BOLD)
	end
	if not assets.font_norm or assets.font_norm == 0 then
		assets.font_norm = Render.LoadFont("Segoe UI", Enum.FontCreate.FONTFLAG_ANTIALIAS, Enum.FontWeight.NORMAL)
	end
	for name, svg in pairs(SVG) do
		assets.svg[name] = Render.LoadSvgString(svg, Vec2(48, 48), "di_svg_v2_" .. name)
	end
end

function renderer.tween_dim(cur, from_k, to_k, t_k, target, dur)
	if anim[cur] == nil then
		anim[cur], anim[from_k], anim[to_k], anim[t_k] = target, target, target, 1
	elseif anim[to_k] ~= target then
		anim[from_k], anim[to_k], anim[t_k] = anim[cur], target, 0
	end
	if anim[t_k] < 1 then
		anim[t_k] = math.min(1, anim[t_k] + anim.dt / dur)
		anim[cur] = anim[from_k] + (anim[to_k] - anim[from_k]) * util.ease_out_cubic(anim[t_k])
	else
		anim[cur] = anim[to_k]
	end
	return anim[cur]
end

function renderer.a(base, mul)
	return util.clamp(math.floor(base * mul + 0.5), 0, 255)
end

function renderer.draw_marquee_text(m, font, size, text, x, y, max_w, color, dt)
	if m.text ~= text then
		m.text, m.offset, m.timer, m.dir = text, 0, 0, 1
	end
	local tw = Render.TextSize(font, size, text).x
	local overflow = tw - max_w
	if overflow <= 2 then
		m.offset = 0
		Render.Text(font, size, text, Vec2(x, y), color)
		return
	end
	m.timer = m.timer + dt
	if m.timer >= K.MARQUEE_PAUSE then
		m.offset = m.offset + m.dir * K.MARQUEE_SPEED * dt
		if m.offset >= overflow then
			m.offset, m.dir, m.timer = overflow, -1, 0
		elseif m.offset <= 0 then
			m.offset, m.dir, m.timer = 0, 1, 0
		end
	end
	Render.Text(font, size, text, Vec2(x - m.offset, y), color)
end

function renderer.draw_cover(x, y, side, rounding, alpha_mul, ar, ag, ab)
	local pa = Vec2(x, y)
	local sz = Vec2(side, side)
	local handle = ui.cover_art:Get() and state.cover_handle or nil
	if handle then
		Render.Image(handle, pa, sz, Color(255, 255, 255, renderer.a(255, alpha_mul)), rounding, K.ROUND_ALL)
	else
		Render.FilledRect(pa, pa + sz, Color(util.clamp(ar // 3, 20, 90), util.clamp(ag // 3, 20, 90), util.clamp(ab // 3, 20, 90), renderer.a(255, alpha_mul)), rounding, K.ROUND_ALL)
		local note = assets.svg.note
		if note and note > 0 then
			local icon_s = side * 0.56
			local off = (side - icon_s) / 2
			Render.Image(note, Vec2(x + off, y + off), Vec2(icon_s, icon_s), Color(ar, ag, ab, renderer.a(230, alpha_mul)))
		end
	end
	Render.Rect(pa, pa + sz, Color(255, 255, 255, renderer.a(34, alpha_mul)), rounding, K.ROUND_ALL, 1)
end

function renderer.get_eq_width(scale)
	local bar_w = math.max(2, math.floor(2.4 * scale + 0.5))
	local gap = math.max(2, math.floor(2.2 * scale + 0.5))
	return 4 * bar_w + 3 * gap
end

function renderer.draw_eq(x, cy, total_h, scale, playing, alpha_mul, ar, ag, ab)
	local bar_w = math.max(2, math.floor(2.4 * scale + 0.5))
	local gap = math.max(2, math.floor(2.2 * scale + 0.5))
	local speeds = { 5.2, 7.1, 6.0, 8.3 }
	local offsets = { 0.0, 1.8, 3.3, 0.9 }
	for i = 1, 4 do
		local target = playing and (0.28 + 0.72 * (0.5 + 0.5 * math.sin(state.eq_phase * speeds[i] + offsets[i]))) or 0.16
		anim.eq[i] = util.smooth(anim.eq[i], target, K.EQ_SPEED, anim.dt)
		local bh = math.max(bar_w, total_h * anim.eq[i])
		local bx = x + (i - 1) * (bar_w + gap)
		local by = cy - bh / 2
		Render.FilledRect(Vec2(bx, by), Vec2(bx + bar_w, by + bh), Color(ar, ag, ab, renderer.a(245, alpha_mul)), bar_w / 2, K.ROUND_ALL)
	end
end

function renderer.register_hit(kind, x, y, w, h, mx, my)
	if mx >= x and mx <= x + w and my >= y and my <= y + h then
		state.hover_kind = kind
		return true
	end
	return false
end

function renderer.should_expand()
	local mode = ui.display_mode:Get()
	if mode == 1 then return false end
	if mode == 2 then return true end
	return state.manual_expanded or state.hover_island or state.seeking
end

function renderer.draw_compact(px, py, pw, ph, scale, alpha_mul, ar, ag, ab, lyric_text)
	local pad_x = 6 * scale
	local cover_s = K.COMPACT_COVER * scale
	local cy = py + ph / 2
	renderer.draw_cover(px + pad_x, cy - cover_s / 2, cover_s, cover_s * 0.34, alpha_mul, ar, ag, ab)

	local eq_w = renderer.get_eq_width(scale)
	local eq_x = px + pw - pad_x - 4 * scale - eq_w
	renderer.draw_eq(eq_x, cy, 13 * scale, scale, state.track and state.track.is_playing or false, alpha_mul, ar, ag, ab)

	local text_x = px + pad_x + cover_s + 8 * scale
	local max_tw = eq_x - 8 * scale - text_x
	if max_tw > 14 then
		local display_text = lyric_text
		local is_hint = false
		if not display_text or display_text == "" then
			if state.track and state.track.title ~= "" then
				display_text = state.track.title
			elseif state.conn_state == "offline" then
				display_text = L("di_offline_hint")
				is_hint = true
			else
				display_text = L("di_waiting_track")
				is_hint = true
			end
		end
		local fs = K.FONT_LYRIC_COMPACT * scale
		local th = Render.TextSize(assets.font_bold, fs, display_text).y
		local col = is_hint and Color(165, 170, 178, renderer.a(235, alpha_mul)) or Color(244, 244, 248, renderer.a(250, alpha_mul))
		Render.PushClip(Vec2(text_x, py), Vec2(text_x + max_tw, py + ph), true)
		renderer.draw_marquee_text(state.marquee_compact, assets.font_bold, fs, display_text, text_x, cy - th / 2, max_tw, col, anim.dt)
		Render.PopClip()
	end
end

function renderer.draw_expanded(px, py, pw, ph, scale, alpha_mul, ar, ag, ab, mx, my, lines, active_idx, show_lyrics)
	local pad_x = K.EXPANDED_PAD_X * scale
	local pad_y = K.EXPANDED_PAD_Y * scale
	local cover_s = K.EXPANDED_COVER * scale
	local tr = state.track

	renderer.draw_cover(px + pad_x, py + pad_y, cover_s, 11 * scale, alpha_mul, ar, ag, ab)

	local eq_w = renderer.get_eq_width(scale)
	local eq_x = px + pw - pad_x - eq_w
	local lyric_btn_s = 22 * scale
	local lyric_btn_x = eq_x - 8 * scale - lyric_btn_s
	local lyric_btn_y = py + pad_y + (cover_s - lyric_btn_s) / 2
	local has_lyric_toggle = ui.lyrics:Get()

	renderer.draw_eq(eq_x, py + pad_y + cover_s / 2, 16 * scale, scale, tr and tr.is_playing or false, alpha_mul, ar, ag, ab)

	if has_lyric_toggle then
		local hov_lyr = renderer.register_hit("lyrics", lyric_btn_x, lyric_btn_y, lyric_btn_s, lyric_btn_s, mx, my)
		if hov_lyr or state.lyrics_open then
			Render.FilledRect(
				Vec2(lyric_btn_x, lyric_btn_y),
				Vec2(lyric_btn_x + lyric_btn_s, lyric_btn_y + lyric_btn_s),
				Color(ar, ag, ab, renderer.a(hov_lyr and 52 or 26, alpha_mul)),
				6 * scale,
				K.ROUND_ALL
			)
		end
		local lyr_svg = assets.svg.lyrics
		if lyr_svg and lyr_svg > 0 then
			local icon_s = 13 * scale
			local off = (lyric_btn_s - icon_s) / 2
			local tint = state.lyrics_open and Color(ar, ag, ab, renderer.a(255, alpha_mul)) or Color(190, 195, 202, renderer.a(210, alpha_mul))
			Render.Image(lyr_svg, Vec2(lyric_btn_x + off, lyric_btn_y + off), Vec2(icon_s, icon_s), tint)
		end
	end

	local info_x = px + pad_x + cover_s + 11 * scale
	local info_right = (has_lyric_toggle and lyric_btn_x or eq_x) - 8 * scale
	local info_w = math.max(30, info_right - info_x)

	local title = tr and tr.title or (state.conn_state == "offline" and L("di_offline_hint") or L("di_waiting_track"))
	local artist = tr and tr.artist or L("di_st_" .. (state.conn_state == "ok" and "idle" or state.conn_state))

	local fs_title = K.FONT_TITLE * scale
	local fs_sub = K.FONT_SUB * scale
	local h_title = Render.TextSize(assets.font_bold, fs_title, title).y
	local h_sub = Render.TextSize(assets.font_norm, fs_sub, artist).y
	local info_y = py + pad_y + (cover_s - (h_title + 3 * scale + h_sub)) / 2

	Render.PushClip(Vec2(info_x, py + pad_y), Vec2(info_x + info_w, py + pad_y + cover_s), true)
	renderer.draw_marquee_text(state.marquee_title, assets.font_bold, fs_title, title, info_x, info_y, info_w, Color(248, 248, 252, renderer.a(255, alpha_mul)), anim.dt)
	renderer.draw_marquee_text(state.marquee_artist, assets.font_norm, fs_sub, artist, info_x, info_y + h_title + 3 * scale, info_w, Color(156, 160, 168, renderer.a(235, alpha_mul)), anim.dt)
	Render.PopClip()

	local cur_y = py + pad_y + cover_s + 10 * scale

	if show_lyrics then
		local vis = util.clamp(ui.lyrics_lines:Get(), 1, 5)
		local row_h = 16 * scale
		local box_h = vis * row_h + 6 * scale
		local box_x = px + pad_x
		local box_w = pw - pad_x * 2

		Render.FilledRect(Vec2(box_x, cur_y), Vec2(box_x + box_w, cur_y + box_h), Color(255, 255, 255, renderer.a(14, alpha_mul)), 9 * scale, K.ROUND_ALL)
		Render.PushClip(Vec2(box_x + 6 * scale, cur_y), Vec2(box_x + box_w - 6 * scale, cur_y + box_h), true)

		local ldata = state.lyrics_data
		if tr and (not ldata or ldata.status == "loading") then
			local msg = L("di_lyrics_loading")
			local sz = Render.TextSize(assets.font_norm, K.FONT_LYRIC_DIM * scale, msg)
			Render.Text(assets.font_norm, K.FONT_LYRIC_DIM * scale, msg, Vec2(box_x + (box_w - sz.x) / 2, cur_y + (box_h - sz.y) / 2), Color(150, 155, 164, renderer.a(210, alpha_mul)))
		elseif #lines == 0 then
			local msg = L("di_lyrics_none")
			local sz = Render.TextSize(assets.font_norm, K.FONT_LYRIC_DIM * scale, msg)
			Render.Text(assets.font_norm, K.FONT_LYRIC_DIM * scale, msg, Vec2(box_x + (box_w - sz.x) / 2, cur_y + (box_h - sz.y) / 2), Color(150, 155, 164, renderer.a(210, alpha_mul)))
		else
			local center_slot = math.floor((vis - 1) / 2)
			local slide_e = util.ease_out_cubic(state.lyric_anim_t)
			local delta_idx = state.active_lyric_idx - state.prev_lyric_idx
			local slide_px = math.abs(delta_idx) <= 2 and ((1 - slide_e) * delta_idx * row_h) or 0
			for slot = 0, vis - 1 do
				local rel = slot - center_slot
				local li = active_idx + rel
				local entry = li >= 1 and li <= #lines and lines[li] or nil
				if entry and entry.text ~= "" then
					local is_cur = active_idx >= 1 and rel == 0
					local font = is_cur and assets.font_bold or assets.font_norm
					local fs = (is_cur and K.FONT_LYRIC_MAIN or K.FONT_LYRIC_DIM) * scale
					local dist = math.abs(rel)
					local line_a = is_cur and 255 or math.max(68, 155 - dist * 42)
					local col = is_cur and Color(255, 255, 255, renderer.a(line_a, alpha_mul)) or Color(172, 176, 184, renderer.a(line_a, alpha_mul))
					local tw_h = Render.TextSize(font, fs, entry.text)
					local lx = box_x + (box_w - math.min(tw_h.x, box_w - 14 * scale)) / 2
					local ly = cur_y + 3 * scale + slot * row_h + (row_h - tw_h.y) / 2 + slide_px
					Render.Text(font, fs, entry.text, Vec2(lx, ly), col)
				end
			end
		end
		Render.PopClip()
		cur_y = cur_y + box_h + 10 * scale
	end

	local progress_ms = bridge.current_progress_ms()
	local duration_ms = tr and tr.duration_ms or 1
	local frac = tr and util.clamp(progress_ms / duration_ms, 0, 1) or 0

	local fs_time = K.FONT_TIME * scale
	local t_left = util.format_time(progress_ms)
	local t_right = tr and ("-" .. util.format_time(math.max(0, duration_ms - progress_ms))) or "0:00"
	local sz_l = Render.TextSize(assets.font_norm, fs_time, "0:00")
	local sz_r = Render.TextSize(assets.font_norm, fs_time, "-0:00")
	local bar_x = px + pad_x + sz_l.x + 8 * scale
	local bar_w = math.max(40, pw - pad_x * 2 - sz_l.x - sz_r.x - 16 * scale)
	local bar_h = K.PROGRESS_H * scale
	local bar_cy = cur_y + 7 * scale

	Render.Text(assets.font_norm, fs_time, t_left, Vec2(px + pad_x, bar_cy - sz_l.y / 2), Color(160, 165, 174, renderer.a(225, alpha_mul)))
	Render.Text(assets.font_norm, fs_time, t_right, Vec2(px + pw - pad_x - sz_r.x, bar_cy - sz_r.y / 2), Color(160, 165, 174, renderer.a(225, alpha_mul)))

	state.seek_rect = tr and { x = bar_x, w = bar_w } or nil
	local hov_seek = tr and renderer.register_hit("seek", bar_x - 4 * scale, bar_cy - 8 * scale, bar_w + 8 * scale, 16 * scale, mx, my) or false
	local draw_bar_h = (hov_seek or state.seeking) and (bar_h + 2 * scale) or bar_h
	Render.FilledRect(Vec2(bar_x, bar_cy - draw_bar_h / 2), Vec2(bar_x + bar_w, bar_cy + draw_bar_h / 2), Color(255, 255, 255, renderer.a(44, alpha_mul)), draw_bar_h / 2, K.ROUND_ALL)
	if frac > 0.005 then
		local fill_w = math.max(draw_bar_h, bar_w * frac)
		Render.FilledRect(Vec2(bar_x, bar_cy - draw_bar_h / 2), Vec2(bar_x + fill_w, bar_cy + draw_bar_h / 2), Color(ar, ag, ab, renderer.a(245, alpha_mul)), draw_bar_h / 2, K.ROUND_ALL)
		if hov_seek or state.seeking then
			Render.FilledCircle(Vec2(bar_x + bar_w * frac, bar_cy), 5 * scale, Color(255, 255, 255, renderer.a(255, alpha_mul)))
		end
	end

	local btn_cy = bar_cy + 14 * scale + (K.PLAY_BTN * scale) / 2
	local center_x = px + pw / 2
	local gap_btn = 18 * scale
	local side_s = K.CONTROL_BTN * scale
	local play_s = K.PLAY_BTN * scale

	local btns = {
		{ kind = "prev", svg = "prev", cx = center_x - play_s / 2 - gap_btn - side_s / 2, s = side_s, icon = 18 * scale },
		{ kind = "toggle", svg = (tr and tr.is_playing) and "pause" or "play", cx = center_x, s = play_s, icon = 20 * scale },
		{ kind = "next", svg = "next", cx = center_x + play_s / 2 + gap_btn + side_s / 2, s = side_s, icon = 18 * scale },
	}
	for i = 1, 3 do
		local b = btns[i]
		local hov = renderer.register_hit(b.kind, b.cx - b.s / 2, btn_cy - b.s / 2, b.s, b.s, mx, my)
		if hov then
			Render.FilledCircle(Vec2(b.cx, btn_cy), b.s / 2, Color(255, 255, 255, renderer.a(34, alpha_mul)))
		elseif b.kind == "toggle" then
			Render.FilledCircle(Vec2(b.cx, btn_cy), b.s / 2, Color(255, 255, 255, renderer.a(18, alpha_mul)))
		end
		local h = assets.svg[b.svg]
		if h and h > 0 then
			Render.Image(h, Vec2(b.cx - b.icon / 2, btn_cy - b.icon / 2), Vec2(b.icon, b.icon), Color(255, 255, 255, renderer.a(hov and 255 or 232, alpha_mul)))
		end
	end
end

local script = {}

function script.OnUpdateEx()
	bridge.update_status_label()
	if not ui.enable:Get() then return end

	if not Input.IsInputCaptured() then
		if ui.bind_toggle:IsPressed() then bridge.send_control("toggle") end
		if ui.bind_next:IsPressed() then bridge.send_control("next") end
		if ui.bind_prev:IsPressed() then bridge.send_control("prev") end
		if ui.bind_expand:IsPressed() then state.manual_expanded = not state.manual_expanded end
	end

	local now = chronos.nanotime()
	if now >= state.next_poll_at then
		state.next_poll_at = now + math.max(0.2, ui.poll_interval:Get())
		bridge.poll(false)
	end
end

function script.OnFrame()
	if not ui.enable:Get() then return end
	renderer.ensure_assets()

	local dt = math.min(0.1, GlobalVars.GetAbsFrameTime())
	anim.dt = dt

	if state.track and state.track.is_playing then
		state.eq_phase = state.eq_phase + dt
	end

	local has_active = state.track ~= nil and state.track.is_playing
	local should_show = (not ui.hide_idle:Get()) or has_active or Menu.Opened() or state.manual_expanded or state.hover_island
	anim.alpha = util.smooth(anim.alpha, should_show and 1 or 0, K.ALPHA_SPEED, dt)
	if anim.alpha < 0.02 then
		state.hover_island = false
		state.hover_kind = nil
		return
	end

	anim.accent_r = util.smooth(anim.accent_r, anim.target_r, K.COLOR_SPEED, dt)
	anim.accent_g = util.smooth(anim.accent_g, anim.target_g, K.COLOR_SPEED, dt)
	anim.accent_b = util.smooth(anim.accent_b, anim.target_b, K.COLOR_SPEED, dt)
	local ar = math.floor(anim.accent_r + 0.5)
	local ag = math.floor(anim.accent_g + 0.5)
	local ab = math.floor(anim.accent_b + 0.5)

	local lines = (state.lyrics_data and state.lyrics_data.lines) or {}
	local active_idx = 0
	local cur_lyric_text = nil
	if ui.lyrics:Get() and state.track and #lines > 0 then
		local pos_ms = bridge.current_progress_ms() + ui.lyrics_offset:Get()
		active_idx = bridge.find_lyric_index(lines, pos_ms)
		if active_idx ~= state.active_lyric_idx then
			state.prev_lyric_idx = state.active_lyric_idx
			state.active_lyric_idx = active_idx
			state.lyric_anim_t = 0
		end
		if active_idx >= 1 and lines[active_idx] then
			cur_lyric_text = lines[active_idx].text
		end
	end
	if state.lyric_anim_t < 1 then
		state.lyric_anim_t = math.min(1, state.lyric_anim_t + dt / K.LYRIC_SLIDE_TIME)
	end

	local scale = ui.scale:Get() / 100
	local show_lyrics_exp = ui.lyrics:Get() and state.lyrics_open
	local want_expand = renderer.should_expand()
	anim.expand = util.smooth(anim.expand, want_expand and 1 or 0, 12, dt)

	local target_w, target_h
	if want_expand then
		local lyr_block = 0
		if show_lyrics_exp then
			local vis = util.clamp(ui.lyrics_lines:Get(), 1, 5)
			lyr_block = (vis * 16 + 6 + 10) * scale
		end
		target_w = K.EXPANDED_W * scale
		target_h = (K.EXPANDED_PAD_Y * 2 + K.EXPANDED_COVER + 10 + 14 + 14 + K.PLAY_BTN + 2) * scale + lyr_block
	else
		local eq_w = renderer.get_eq_width(scale)
		local text_src = (ui.lyrics:Get() and ui.lyrics_compact:Get() and cur_lyric_text and cur_lyric_text ~= "") and cur_lyric_text
			or (state.track and state.track.title)
			or ""
		local text_w = 0
		if text_src ~= "" then
			text_w = math.min(Render.TextSize(assets.font_bold, K.FONT_LYRIC_COMPACT * scale, text_src).x + 12 * scale, ui.lyric_width:Get() * scale)
		end
		target_h = 2 * math.floor(K.COMPACT_H * scale / 2 + 0.5)
		target_w = math.max(K.COMPACT_MIN_W * scale, 6 * scale + K.COMPACT_COVER * scale + 8 * scale + text_w + eq_w + 10 * scale)
	end
	target_w = 2 * math.floor(target_w / 2 + 0.5)
	target_h = 2 * math.floor(target_h / 2 + 0.5)

	local pw = renderer.tween_dim("w", "w_from", "w_to", "w_t", target_w, K.WIDTH_TIME)
	local ph = renderer.tween_dim("h", "h_from", "h_to", "h_t", target_h, K.HEIGHT_TIME)

	local screen = Render.ScreenSize()
	local cx = math.floor(screen.x * (ui.pos_x:Get() / 100) + 0.5)
	local px = math.floor(util.clamp(cx - pw / 2, 6, math.max(6, screen.x - pw - 6)) + 0.5)
	local py = math.floor(ui.pos_y:Get() + 0.5)

	local mx, my = Input.GetCursorPos()
	local pad_hov = state.hover_island and (6 * scale) or 0
	state.hover_island = not Input.IsInputCaptured()
		and mx >= px - pad_hov and mx <= px + pw + pad_hov
		and my >= py - pad_hov and my <= py + ph + pad_hov
	state.hover_kind = nil

	local radius = math.min(ph / 2, K.EXPANDED_RADIUS * scale)
	local bg_alpha = (ui.opacity:Get() / 100) * 244 * anim.alpha
	local pa = Vec2(px, py)
	local pb = Vec2(px + pw, py + ph)

	if ui.blur:Get() then
		Render.Blur(pa, pb, anim.alpha * 0.9, anim.alpha, radius, K.ROUND_ALL)
	end

	Render.FilledRect(pa, pb, Color(K.BASE_BG_R, K.BASE_BG_G, K.BASE_BG_B, util.clamp(math.floor(bg_alpha + 0.5), 0, 255)), radius, K.ROUND_ALL)

	if ui.cover_accent:Get() or state.track then
		Render.Gradient(
			pa,
			pb,
			Color(ar, ag, ab, renderer.a(22, anim.alpha)),
			Color(ar, ag, ab, renderer.a(6, anim.alpha)),
			Color(0, 0, 0, 0),
			Color(ar, ag, ab, renderer.a(14, anim.alpha)),
			radius,
			K.ROUND_ALL
		)
	end

	Render.Rect(pa, pb, Color(255, 255, 255, renderer.a(28, anim.alpha)), radius, K.ROUND_ALL, 1)

	Render.PushClip(pa, pb, true)
	if anim.expand > 0.5 then
		local content_a = anim.alpha * util.clamp((anim.expand - 0.5) * 2, 0, 1)
		renderer.draw_expanded(px, py, pw, ph, scale, content_a, ar, ag, ab, mx, my, lines, active_idx, show_lyrics_exp)
	else
		local content_a = anim.alpha * util.clamp((0.5 - anim.expand) * 2, 0, 1)
		local compact_lyr = (ui.lyrics:Get() and ui.lyrics_compact:Get()) and cur_lyric_text or nil
		renderer.draw_compact(px, py, pw, ph, scale, content_a, ar, ag, ab, compact_lyr)
	end
	Render.PopClip()

	if state.seeking and state.seek_rect and state.track then
		local r = state.seek_rect
		local f = util.clamp((mx - r.x) / math.max(1, r.w), 0, 1)
		state.track.progress_ms = f * state.track.duration_ms
		state.sync_at = chronos.nanotime()
	end
end

function script.OnKeyEvent(data)
	if data.key ~= Enum.ButtonCode.KEY_MOUSE1 then return true end
	if data.event == Enum.EKeyEvent.EKeyEvent_KEY_DOWN then
		if ui.enable:Get() and state.hover_island and not Input.IsInputCaptured() then
			local kind = state.hover_kind
			if kind == "prev" or kind == "next" or kind == "toggle" then
				bridge.send_control(kind)
			elseif kind == "lyrics" then
				state.lyrics_open = not state.lyrics_open
			elseif kind == "seek" and state.track and state.seek_rect then
				local mx = Input.GetCursorPos()
				local r = state.seek_rect
				local f = util.clamp((mx - r.x) / math.max(1, r.w), 0, 1)
				state.seeking = true
				state.track.progress_ms = f * state.track.duration_ms
				state.sync_at = chronos.nanotime()
			elseif ui.display_mode:Get() == 0 then
				state.manual_expanded = not state.manual_expanded
			end
			state.swallow = true
			return false
		end
	elseif data.event == Enum.EKeyEvent.EKeyEvent_KEY_UP then
		if state.seeking then
			state.seeking = false
			if state.track then
				bridge.send_control("seek", state.track.progress_ms)
			end
		end
		if state.swallow then
			state.swallow = false
			return false
		end
	end
	return true
end

function script.OnGameEnd()
	state.hover_island = false
	state.hover_kind = nil
	state.seek_rect = nil
	state.swallow = false
	state.seeking = false
end

return script
