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

local function open_storage()
	local key = "dynamic_island"
	if db[key] == nil then db[key] = {} end
	local branch = db[key]
	if type(branch) ~= "userdata" or type(branch.to_table) ~= "function" then
		error("Unexpected db value at " .. key)
	end
	return branch
end

local storage = open_storage()

local localization = qLocalization.new({
	en = {
		di_group_main = "Spotify",
		di_group_display = "Display",
		di_enable = "Enable",
		di_client_id = "Client ID",
		di_client_id_tip = "From developer.spotify.com/dashboard.\nUsed with Secret and Refresh Token for auto-renewal.",
		di_client_secret = "Client Secret",
		di_refresh_token = "Refresh Token",
		di_refresh_token_tip = "Long-lived token with scopes:\nuser-read-currently-playing user-modify-playback-state",
		di_access_token = "Access Token",
		di_access_token_tip = "Optional 1-hour token for quick testing\nif Refresh Token is empty.",
		di_refresh_btn = "Connect / Refresh",
		di_bind_toggle = "Play / Pause",
		di_bind_next = "Next track",
		di_bind_prev = "Previous track",
		di_bind_expand = "Expand / Collapse",
		di_status_prefix = "Status: %s",
		di_st_off = "Disabled",
		di_st_no_token = "No token",
		di_st_connecting = "Connecting...",
		di_st_refreshing = "Refreshing token...",
		di_st_ok = "Connected",
		di_st_idle = "No active playback",
		di_st_auth_err = "Auth error (401)",
		di_st_premium_err = "Premium required (403)",
		di_st_rate_limit = "Rate limited (429)",
		di_st_net_err = "Network error",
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
		di_cover_accent_tip = "Extracts vibrant color from JPEG cover.\nUses picked color as fallback.",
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
		di_lyrics_plain = "Unsynced lyrics",
		di_waiting_track = "Nothing playing",
		di_no_token_hint = "Set Spotify token in menu",
	},
	ru = {
		di_group_main = "Spotify",
		di_group_display = "Отображение",
		di_enable = "Включить",
		di_client_id = "Client ID",
		di_client_id_tip = "Из developer.spotify.com/dashboard.\nНужен вместе с Secret и Refresh Token для автообновления.",
		di_client_secret = "Client Secret",
		di_refresh_token = "Refresh Token",
		di_refresh_token_tip = "Долгоживущий токен со скоупами:\nuser-read-currently-playing user-modify-playback-state",
		di_access_token = "Access Token",
		di_access_token_tip = "Временный токен на 1 час для быстрого теста,\nесли Refresh Token пуст.",
		di_refresh_btn = "Подключить / Обновить",
		di_bind_toggle = "Пауза / Плей",
		di_bind_next = "Следующий трек",
		di_bind_prev = "Предыдущий трек",
		di_bind_expand = "Раскрыть / Свернуть",
		di_status_prefix = "Статус: %s",
		di_st_off = "Выключен",
		di_st_no_token = "Нет токена",
		di_st_connecting = "Подключение...",
		di_st_refreshing = "Обновление токена...",
		di_st_ok = "Подключено",
		di_st_idle = "Ничего не играет",
		di_st_auth_err = "Ошибка авторизации (401)",
		di_st_premium_err = "Нужен Premium (403)",
		di_st_rate_limit = "Лимит запросов (429)",
		di_st_net_err = "Ошибка сети",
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
		di_cover_accent_tip = "Извлекает яркий цвет из JPEG обложки.\nПри неудаче берётся выбранный цвет.",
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
		di_lyrics_plain = "Текст без таймкодов",
		di_waiting_track = "Ничего не играет",
		di_no_token_hint = "Укажите токен Spotify в меню",
	},
})

local UI = localization.WrapLibrary(Menu)
local L = localization.Get

local K = {
	ROUND_ALL = Enum.DrawFlags.RoundCornersAll,
	COVER_SLOTS = 6,
	LYRICS_CACHE_MAX = 40,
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
	SPOTIFY_TOKEN_URL = "https://accounts.spotify.com/api/token",
	SPOTIFY_CURRENT_URL = "https://api.spotify.com/v1/me/player/currently-playing",
	SPOTIFY_PLAY_URL = "https://api.spotify.com/v1/me/player/play",
	SPOTIFY_PAUSE_URL = "https://api.spotify.com/v1/me/player/pause",
	SPOTIFY_NEXT_URL = "https://api.spotify.com/v1/me/player/next",
	SPOTIFY_PREV_URL = "https://api.spotify.com/v1/me/player/previous",
	SPOTIFY_SEEK_URL = "https://api.spotify.com/v1/me/player/seek?position_ms=",
	LRCLIB_GET_URL = "https://lrclib.net/api/get",
	LRCLIB_SEARCH_URL = "https://lrclib.net/api/search",
	MAX_JPEG_MCUS = 16000,
	CACHE_DIR = Engine.GetCheatDirectory():gsub("[\\/]$", "") .. "\\assets\\data\\",
	B64_CHARS = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/",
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
	auth_state = "no_token",
	auth_busy = false,
	poll_busy = false,
	control_busy = false,
	next_poll_at = 0,
	backoff_until = 0,
	sync_at = 0,
	last_refresh_try = 0,
	token_failed = false,
	manual_expanded = false,
	lyrics_open = true,
	hover_island = false,
	hover_kind = nil,
	hover_rect = nil,
	seek_rect = nil,
	swallow = false,
	seeking = false,
	track = nil,
	cover_mem = {},
	cover_busy = {},
	cover_handle = nil,
	cover_album_key = nil,
	lyrics_cache = {},
	lyrics_order = {},
	lyrics_busy = {},
	lyrics_key = nil,
	lyrics_data = nil,
	active_lyric_idx = 0,
	prev_lyric_idx = 0,
	lyric_anim_t = 1,
	last_status_text = "",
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

function util.trim(s)
	if type(s) ~= "string" then return "" end
	return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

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

function util.base64_encode(data)
	local out = {}
	local len = #data
	local chars = K.B64_CHARS
	local i = 1
	while i <= len do
		local b1 = string.byte(data, i) or 0
		local b2 = string.byte(data, i + 1)
		local b3 = string.byte(data, i + 2)
		local n = (b1 << 16) | ((b2 or 0) << 8) | (b3 or 0)
		local c1 = ((n >> 18) & 63) + 1
		local c2 = ((n >> 12) & 63) + 1
		local c3 = ((n >> 6) & 63) + 1
		local c4 = (n & 63) + 1
		out[#out + 1] = chars:sub(c1, c1)
			.. chars:sub(c2, c2)
			.. (b2 and chars:sub(c3, c3) or "=")
			.. (b3 and chars:sub(c4, c4) or "=")
		i = i + 3
	end
	return table.concat(out)
end

function util.format_time(ms)
	local sec = math.max(0, math.floor((ms or 0) / 1000))
	local m = math.floor(sec / 60)
	local s = sec % 60
	return string.format("%d:%02d", m, s)
end

function util.sanitize_filename(str)
	local s = tostring(str or ""):gsub("[^%w_%-]", "")
	if #s > 32 then s = s:sub(1, 32) end
	if s == "" then return "cover" end
	return s
end

function util.clean_track_text(str)
	if type(str) ~= "string" then return "" end
	local s = str
	s = s:gsub("%s*%(feat%.?[^%)]*%)", "")
	s = s:gsub("%s*%[feat%.?[^%]]*%]", "")
	s = s:gsub("%s*%(ft%.?[^%)]*%)", "")
	s = s:gsub("%s*%(with[^%)]*%)", "")
	s = s:gsub("%s*%-[^%-]*[Rr]emaster[^%-]*$", "")
	s = s:gsub("%s*%([^%)]*[Rr]emaster[^%)]*%)", "")
	s = s:gsub("%s*%([^%)]*[Oo]fficial[^%)]*%)", "")
	s = s:gsub("%s*%[[^%]]*[Oo]fficial[^%]]*%]", "")
	s = s:gsub("%s*%([^%)]*[Ll]yric[^%)]*%)", "")
	s = s:gsub("%s*%([^%)]*[Ll]ive[^%)]*%)", "")
	s = s:gsub("%s*%[[^%]]*[Ll]ive[^%]]*%]", "")
	s = s:gsub("%s+", " ")
	return util.trim(s)
end

function util.color_to_rgb(c)
	if not c then return 29, 185, 84 end
	return c.r or 29, c.g or 185, c.b or 84
end

function util.ensure_readable_accent(r, g, b)
	local max_c = math.max(r, g, b)
	if max_c < 1 then return 120, 140, 180 end
	local min_c = math.min(r, g, b)
	local lum = 0.2126 * r + 0.7152 * g + 0.0722 * b
	if lum < 95 then
		local boost = 115 / math.max(lum, 25)
		r = util.clamp(math.floor(r * boost + 0.5), 0, 255)
		g = util.clamp(math.floor(g * boost + 0.5), 0, 255)
		b = util.clamp(math.floor(b * boost + 0.5), 0, 255)
	end
	if max_c - min_c < 24 then
		r = util.clamp(math.max(r, 150), 0, 255)
		g = util.clamp(math.max(g, 150), 0, 255)
		b = util.clamp(math.max(b, 165), 0, 255)
	end
	return r, g, b
end

function util.parse_retry_after(header)
	if type(header) ~= "string" then return 5 end
	local val = header:match("[Rr]etry%-[Aa]fter:%s*(%d+)")
	local n = tonumber(val)
	if not n then return 5 end
	return util.clamp(n, 2, 60)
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
		local num_str = str:sub(s, e)
		local num = tonumber(num_str)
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

local jpeg_color = {}

function jpeg_color.extract(bytes)
	if type(bytes) ~= "string" then return nil end
	local len = #bytes
	if len < 32 or string.byte(bytes, 1) ~= 0xFF or string.byte(bytes, 2) ~= 0xD8 then
		return nil
	end

	local function u16(idx)
		if idx + 1 > len then return nil end
		local hi, lo = string.byte(bytes, idx, idx + 1)
		return (hi << 8) | lo
	end

	local q_dc = {}
	local huff_dc = {}
	local huff_ac = {}
	local restart_interval = 0
	local width, height = 0, 0
	local comps = {}
	local comp_order = {}
	local scan_pos = nil

	local pos = 3
	while pos + 1 <= len do
		while pos <= len and string.byte(bytes, pos) ~= 0xFF do
			pos = pos + 1
		end
		while pos <= len and string.byte(bytes, pos) == 0xFF do
			pos = pos + 1
		end
		if pos > len then return nil end
		local marker = string.byte(bytes, pos)
		pos = pos + 1

		if marker == 0xD9 then return nil end
		if marker == 0x01 or (marker >= 0xD0 and marker <= 0xD7) then
		else
			local seg_len = u16(pos)
			if not seg_len or seg_len < 2 or pos + seg_len > len + 1 then return nil end
			local seg_start = pos + 2
			local seg_end = pos + seg_len - 1

			if marker == 0xDB then
				local p = seg_start
				while p <= seg_end do
					local pq_tq = string.byte(bytes, p)
					local prec = (pq_tq >> 4) & 0x0F
					local tid = pq_tq & 0x0F
					p = p + 1
					if prec == 0 then
						if p + 63 > seg_end then return nil end
						q_dc[tid] = string.byte(bytes, p)
						p = p + 64
					elseif prec == 1 then
						if p + 127 > seg_end then return nil end
						local hi, lo = string.byte(bytes, p, p + 1)
						q_dc[tid] = (hi << 8) | lo
						p = p + 128
					else
						return nil
					end
				end
			elseif marker == 0xC4 then
				local p = seg_start
				while p <= seg_end do
					if p + 16 > seg_end then return nil end
					local tc_th = string.byte(bytes, p)
					local tc = (tc_th >> 4) & 1
					local th = tc_th & 0x0F
					p = p + 1
					local counts = {}
					local total = 0
					for bits = 1, 16 do
						local c = string.byte(bytes, p)
						counts[bits] = c
						total = total + c
						p = p + 1
					end
					if p + total - 1 > seg_end then return nil end
					local tbl = {}
					local code = 0
					for bits = 1, 16 do
						local row = {}
						tbl[bits] = row
						for _ = 1, counts[bits] do
							row[code] = string.byte(bytes, p)
							code = code + 1
							p = p + 1
						end
						code = code << 1
					end
					if tc == 0 then
						huff_dc[th] = tbl
					else
						huff_ac[th] = tbl
					end
				end
			elseif marker == 0xDD then
				if seg_len >= 4 then
					restart_interval = u16(seg_start) or 0
				end
			elseif marker == 0xC0 then
				if seg_end < seg_start + 5 then return nil end
				local prec = string.byte(bytes, seg_start)
				if prec ~= 8 then return nil end
				height = u16(seg_start + 1) or 0
				width = u16(seg_start + 3) or 0
				local nc = string.byte(bytes, seg_start + 5)
				if nc ~= 3 and nc ~= 1 then return nil end
				if seg_start + 5 + nc * 3 > seg_end then return nil end
				local p = seg_start + 6
				for i = 1, nc do
					local cid = string.byte(bytes, p)
					local hv = string.byte(bytes, p + 1)
					local tq = string.byte(bytes, p + 2)
					local cobj = {
						id = cid,
						h = (hv >> 4) & 0x0F,
						v = hv & 0x0F,
						tq = tq,
						td = 0,
						ta = 0,
						dc = 0,
					}
					if cobj.h < 1 or cobj.v < 1 or cobj.h > 4 or cobj.v > 4 then return nil end
					comps[cid] = cobj
					comp_order[i] = cobj
					p = p + 3
				end
			elseif marker == 0xC2 then
				return nil
			elseif marker == 0xDA then
				if #comp_order == 0 then return nil end
				local ns = string.byte(bytes, seg_start)
				if ns ~= #comp_order then return nil end
				if seg_start + ns * 2 > seg_end then return nil end
				local p = seg_start + 1
				local scan_list = {}
				for i = 1, ns do
					local cid = string.byte(bytes, p)
					local td_ta = string.byte(bytes, p + 1)
					local cobj = comps[cid]
					if not cobj then return nil end
					cobj.td = (td_ta >> 4) & 0x0F
					cobj.ta = td_ta & 0x0F
					scan_list[i] = cobj
					p = p + 2
				end
				comp_order = scan_list
				scan_pos = seg_end + 1
				break
			end
			pos = seg_end + 1
		end
	end

	if not scan_pos or width < 1 or height < 1 or #comp_order ~= 3 then
		return nil
	end

	local max_h, max_v = 1, 1
	for i = 1, #comp_order do
		local c = comp_order[i]
		if c.h > max_h then max_h = c.h end
		if c.v > max_v then max_v = c.v end
		if not q_dc[c.tq] or not huff_dc[c.td] or not huff_ac[c.ta] then
			return nil
		end
	end

	local mcu_w = max_h * 8
	local mcu_h = max_v * 8
	local mcus_x = math.ceil(width / mcu_w)
	local mcus_y = math.ceil(height / mcu_h)
	local total_mcus = mcus_x * mcus_y
	if total_mcus < 1 or total_mcus > K.MAX_JPEG_MCUS then return nil end

	local bit_buf = 0
	local bit_len = 0
	local bp = scan_pos
	local eof = false

	local function fill_bits(need)
		while bit_len < need do
			if eof or bp > len then
				bit_buf = bit_buf << (need - bit_len)
				bit_len = need
				eof = true
				return
			end
			local b = string.byte(bytes, bp)
			bp = bp + 1
			if b == 0xFF then
				if bp > len then
					eof = true
				else
					local nb = string.byte(bytes, bp)
					bp = bp + 1
					if nb == 0x00 then
						bit_buf = (bit_buf << 8) | 0xFF
						bit_len = bit_len + 8
					else
						eof = true
					end
				end
			else
				bit_buf = (bit_buf << 8) | b
				bit_len = bit_len + 8
			end
		end
	end

	local function read_bits(n)
		if n == 0 then return 0 end
		fill_bits(n)
		bit_len = bit_len - n
		return (bit_buf >> bit_len) & ((1 << n) - 1)
	end

	local function read_huff(tbl)
		local code = 0
		for bits = 1, 16 do
			fill_bits(1)
			bit_len = bit_len - 1
			code = (code << 1) | ((bit_buf >> bit_len) & 1)
			local sym = tbl[bits][code]
			if sym ~= nil then return sym end
		end
		return nil
	end

	local function extend(v, n)
		if n == 0 then return 0 end
		local half = 1 << (n - 1)
		if v < half then
			return v - (1 << n) + 1
		end
		return v
	end

	local function reset_restart()
		bit_buf = 0
		bit_len = 0
		eof = false
		while bp <= len do
			if string.byte(bytes, bp) == 0xFF then
				if bp + 1 <= len then
					local nb = string.byte(bytes, bp + 1)
					if nb >= 0xD0 and nb <= 0xD7 then
						bp = bp + 2
						break
					elseif nb == 0x00 then
						bp = bp + 2
					else
						break
					end
				else
					break
				end
			else
				bp = bp + 1
			end
		end
		for i = 1, 3 do
			comp_order[i].dc = 0
		end
	end

	local bins = {}
	for i = 1, 24 do
		bins[i] = { weight = 0, r = 0, g = 0, b = 0 }
	end
	local all_w, all_r, all_g, all_b = 0, 0, 0, 0

	local c0, c1, c2 = comp_order[1], comp_order[2], comp_order[3]
	local q0, q1, q2 = q_dc[c0.tq], q_dc[c1.tq], q_dc[c2.tq]
	local mcu_count = 0

	for _ = 1, total_mcus do
		if restart_interval > 0 and mcu_count > 0 and (mcu_count % restart_interval) == 0 then
			reset_restart()
		end
		mcu_count = mcu_count + 1
		local avg = { 0, 0, 0 }
		for ci = 1, 3 do
			local c = comp_order[ci]
			local blocks = c.h * c.v
			local hdc = huff_dc[c.td]
			local hac = huff_ac[c.ta]
			local sum_dc = 0
			for _ = 1, blocks do
				local cat = read_huff(hdc)
				if not cat or cat > 11 then return nil end
				local diff = extend(read_bits(cat), cat)
				c.dc = c.dc + diff
				sum_dc = sum_dc + c.dc
				local k = 1
				while k < 64 do
					local sym = read_huff(hac)
					if not sym then return nil end
					if sym == 0 then break end
					local run = (sym >> 4) & 0x0F
					local sz = sym & 0x0F
					k = k + run
					if sz > 0 then
						if sz > 10 then return nil end
						read_bits(sz)
					end
					k = k + 1
				end
			end
			avg[ci] = sum_dc / blocks
		end

		if eof and bp >= len then break end

		local y = avg[1] * q0 / 8 + 128
		local cb = avg[2] * q1 / 8 + 128
		local cr = avg[3] * q2 / 8 + 128
		local r = util.clamp(y + 1.402 * (cr - 128), 0, 255)
		local g = util.clamp(y - 0.344136 * (cb - 128) - 0.714136 * (cr - 128), 0, 255)
		local b = util.clamp(y + 1.772 * (cb - 128), 0, 255)

		all_w = all_w + 1
		all_r = all_r + r
		all_g = all_g + g
		all_b = all_b + b

		local max_c = math.max(r, g, b)
		local min_c = math.min(r, g, b)
		local delta = max_c - min_c
		local val = max_c / 255
		local sat = max_c > 0 and (delta / max_c) or 0

		if sat >= 0.22 and val >= 0.18 and val <= 0.96 then
			local hue
			if max_c == r then
				hue = ((g - b) / delta) % 6
			elseif max_c == g then
				hue = (b - r) / delta + 2
			else
				hue = (r - g) / delta + 4
			end
			local idx = util.clamp(math.floor(hue * 4) + 1, 1, 24)
			local w = sat * sat * (0.4 + 0.6 * (1 - math.abs(val - 0.62)))
			local bin = bins[idx]
			bin.weight = bin.weight + w
			bin.r = bin.r + r * w
			bin.g = bin.g + g * w
			bin.b = bin.b + b * w
		end
	end

	local best = nil
	for i = 1, 24 do
		local bin = bins[i]
		if bin.weight > 0 and (not best or bin.weight > best.weight) then
			best = bin
		end
	end

	local out_r, out_g, out_b
	if best and best.weight >= 0.6 then
		out_r = math.floor(best.r / best.weight + 0.5)
		out_g = math.floor(best.g / best.weight + 0.5)
		out_b = math.floor(best.b / best.weight + 0.5)
	elseif all_w > 0 then
		out_r = math.floor(all_r / all_w + 0.5)
		out_g = math.floor(all_g / all_w + 0.5)
		out_b = math.floor(all_b / all_w + 0.5)
	else
		return nil
	end

	out_r, out_g, out_b = util.ensure_readable_accent(out_r, out_g, out_b)
	return out_r, out_g, out_b
end

local function log(text)
	if ui.debug and ui.debug:Get() then
		Log.Write("[Dynamic Island] " .. text)
	end
end

local cover_engine = {}

function cover_engine.init_cache()
	if storage.cover_map == nil then storage.cover_map = {} end
	if type(storage.cover_slot) ~= "number" then storage.cover_slot = 0 end
end

function cover_engine.next_slot_path()
	local slot = (math.floor(storage.cover_slot or 0) % K.COVER_SLOTS) + 1
	storage.cover_slot = slot
	return K.CACHE_DIR .. "di_cover_" .. tostring(slot) .. ".jpg"
end

function cover_engine.apply_accent(r, g, b)
	if not ui.cover_accent:Get() then
		r, g, b = util.color_to_rgb(ui.accent_color:Get())
	end
	anim.target_r, anim.target_g, anim.target_b = r, g, b
end

function cover_engine.request(album_key, url)
	if not album_key or album_key == "" or not url or url == "" then
		state.cover_handle = nil
		state.cover_album_key = nil
		local r, g, b = util.color_to_rgb(ui.accent_color:Get())
		cover_engine.apply_accent(r, g, b)
		return
	end

	local mem = state.cover_mem[album_key]
	if mem then
		state.cover_handle = mem.handle
		state.cover_album_key = album_key
		if mem.r and mem.g and mem.b then
			cover_engine.apply_accent(mem.r, mem.g, mem.b)
		end
		return
	end

	if state.cover_busy[album_key] then return end
	state.cover_busy[album_key] = true
	state.cover_album_key = album_key
	state.cover_handle = nil

	HTTP.Request("GET", url, { timeout = 8 }, function(res)
		state.cover_busy[album_key] = nil
		local code = tonumber(res and res.code)
		local body = res and res.response
		if code ~= 200 or type(body) ~= "string" or #body < 100 then
			log("cover download failed: " .. tostring(code))
			return
		end

		local path = cover_engine.next_slot_path()
		local f = io.open(path, "wb")
		if not f then
			log("cover write failed: " .. path)
			return
		end
		f:write(body)
		f:close()

		local r, g, b = jpeg_color.extract(body)
		local handle = Render.LoadImage(path)
		if type(handle) ~= "number" or handle <= 0 then
			handle = nil
			log("cover Render.LoadImage returned invalid handle")
		end

		state.cover_mem[album_key] = {
			handle = handle,
			path = path,
			r = r,
			g = g,
			b = b,
		}

		local current = state.track
		if current and current.album_key == album_key then
			state.cover_handle = handle
			if r and g and b then
				cover_engine.apply_accent(r, g, b)
				log(string.format("cover accent: %d,%d,%d", r, g, b))
			else
				local fr, fg, fb = util.color_to_rgb(ui.accent_color:Get())
				cover_engine.apply_accent(fr, fg, fb)
			end
		end
	end)
end

local lyrics_engine = {}

function lyrics_engine.parse_lrc(lrc)
	if type(lrc) ~= "string" or lrc == "" then return nil end
	local lines = {}
	for raw in lrc:gmatch("[^\r\n]+") do
		local stamps = {}
		local rest = raw
		while true do
			local mm, ss, frac, after = rest:match("^%s*%[(%d+):(%d+)%.?(%d*)%](.*)$")
			if not mm then break end
			local ms = tonumber(mm) * 60000 + tonumber(ss) * 1000
			if frac and frac ~= "" then
				if #frac == 1 then
					ms = ms + tonumber(frac) * 100
				elseif #frac == 2 then
					ms = ms + tonumber(frac) * 10
				else
					ms = ms + tonumber(frac:sub(1, 3))
				end
			end
			stamps[#stamps + 1] = ms
			rest = after
		end
		local text = util.trim(rest)
		if #stamps > 0 then
			for i = 1, #stamps do
				lines[#lines + 1] = { time = stamps[i], text = text }
			end
		end
	end
	if #lines == 0 then return nil end
	table.sort(lines, function(a, b)
		return a.time < b.time
	end)
	return lines
end

function lyrics_engine.parse_plain(plain, duration_ms)
	if type(plain) ~= "string" or plain == "" then return nil end
	local raw_lines = {}
	for raw in plain:gmatch("[^\r\n]+") do
		local t = util.trim(raw)
		if t ~= "" then
			raw_lines[#raw_lines + 1] = t
		end
	end
	if #raw_lines == 0 then return nil end
	local dur = math.max(10000, duration_ms or 180000)
	local step = dur / (#raw_lines + 1)
	local lines = {}
	for i = 1, #raw_lines do
		lines[i] = { time = math.floor(i * step), text = raw_lines[i] }
	end
	return lines
end

function lyrics_engine.store_cache(key, data)
	if not state.lyrics_cache[key] then
		state.lyrics_order[#state.lyrics_order + 1] = key
		if #state.lyrics_order > K.LYRICS_CACHE_MAX then
			local oldest = table.remove(state.lyrics_order, 1)
			state.lyrics_cache[oldest] = nil
		end
	end
	state.lyrics_cache[key] = data
	if state.lyrics_key == key then
		state.lyrics_data = data
		state.active_lyric_idx = 0
		state.prev_lyric_idx = 0
		state.lyric_anim_t = 1
	end
end

function lyrics_engine.pick_best_search(items, target_dur_s)
	if type(items) ~= "table" or #items == 0 then return nil end
	local best_synced, best_synced_diff = nil, 1e9
	local best_plain, best_plain_diff = nil, 1e9
	for i = 1, #items do
		local it = items[i]
		if type(it) == "table" then
			local diff = math.abs((tonumber(it.duration) or target_dur_s) - target_dur_s)
			if type(it.syncedLyrics) == "string" and it.syncedLyrics ~= "" then
				if diff < best_synced_diff then
					best_synced = it
					best_synced_diff = diff
				end
			elseif type(it.plainLyrics) == "string" and it.plainLyrics ~= "" then
				if diff < best_plain_diff then
					best_plain = it
					best_plain_diff = diff
				end
			end
		end
	end
	return best_synced or best_plain
end

function lyrics_engine.apply_record(key, record, duration_ms)
	if type(record) ~= "table" then return false end
	local synced = lyrics_engine.parse_lrc(record.syncedLyrics)
	if synced then
		lyrics_engine.store_cache(key, { status = "synced", lines = synced })
		log("lyrics loaded (synced, " .. tostring(#synced) .. " lines)")
		return true
	end
	local plain = lyrics_engine.parse_plain(record.plainLyrics, duration_ms)
	if plain then
		lyrics_engine.store_cache(key, { status = "plain", lines = plain })
		log("lyrics loaded (plain, " .. tostring(#plain) .. " lines)")
		return true
	end
	return false
end

function lyrics_engine.search(key, query, duration_ms, fallback_query)
	local url = K.LRCLIB_SEARCH_URL .. "?q=" .. util.url_encode(query)
	local dur_s = math.floor((duration_ms or 0) / 1000 + 0.5)
	HTTP.Request("GET", url, { timeout = 8 }, function(res)
		local code = tonumber(res and res.code)
		if code == 200 then
			local list = safe_json.decode(res.response)
			local best = lyrics_engine.pick_best_search(list, dur_s)
			if best and lyrics_engine.apply_record(key, best, duration_ms) then
				state.lyrics_busy[key] = nil
				return
			end
		end
		if fallback_query and fallback_query ~= "" and fallback_query ~= query then
			lyrics_engine.search(key, fallback_query, duration_ms, nil)
			return
		end
		state.lyrics_busy[key] = nil
		lyrics_engine.store_cache(key, { status = "none", lines = {} })
		log("lyrics not found for " .. query)
	end)
end

function lyrics_engine.request(track)
	if not track or not ui.lyrics:Get() then return end
	local key = track.id or (track.artist .. "|" .. track.title)
	if key == "" then return end
	state.lyrics_key = key

	local cached = state.lyrics_cache[key]
	if cached then
		state.lyrics_data = cached
		return
	end

	if state.lyrics_busy[key] then
		state.lyrics_data = { status = "loading", lines = {} }
		return
	end

	state.lyrics_busy[key] = true
	state.lyrics_data = { status = "loading", lines = {} }

	local dur_s = math.floor((track.duration_ms or 0) / 1000 + 0.5)
	local url = string.format(
		"%s?artist_name=%s&track_name=%s&album_name=%s&duration=%d",
		K.LRCLIB_GET_URL,
		util.url_encode(track.artist or ""),
		util.url_encode(track.title or ""),
		util.url_encode(track.album or ""),
		dur_s
	)
	local raw_q = util.trim((track.artist or "") .. " " .. (track.title or ""))
	local clean_q = util.trim(util.clean_track_text(track.artist or "") .. " " .. util.clean_track_text(track.title or ""))

	HTTP.Request("GET", url, { timeout = 8 }, function(res)
		local code = tonumber(res and res.code)
		if code == 200 then
			local data = safe_json.decode(res.response)
			if data and lyrics_engine.apply_record(key, data, track.duration_ms) then
				state.lyrics_busy[key] = nil
				return
			end
		end
		lyrics_engine.search(key, raw_q, track.duration_ms, clean_q)
	end)
end

function lyrics_engine.find_index(lines, pos_ms)
	local n = #lines
	if n == 0 then return 0 end
	if pos_ms < lines[1].time then return 0 end
	local lo, hi = 1, n
	local best = 1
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

local spotify = {}

function spotify.update_status_label()
	if not ui.auth_status then return end
	local key = "di_st_" .. state.auth_state
	local text = string.format(L("di_status_prefix"), L(key))
	if text ~= state.last_status_text then
		state.last_status_text = text
		ui.auth_status:Name(text)
	end
end

function spotify.has_refresh_creds()
	return util.trim(ui.client_id:Get()) ~= ""
		and util.trim(ui.client_secret:Get()) ~= ""
		and util.trim(ui.refresh_token:Get()) ~= ""
end

function spotify.get_access_token()
	local direct = util.trim(ui.access_token:Get())
	if direct ~= "" and not spotify.has_refresh_creds() then
		return direct
	end
	local cached = storage.access_token
	local expires_at = storage.expires_at
	if type(cached) == "string" and cached ~= "" and type(expires_at) == "number" and os.time() < expires_at - 30 then
		return cached
	end
	if direct ~= "" then return direct end
	return nil
end

function spotify.refresh_access_token(callback)
	if state.auth_busy then return end
	if not spotify.has_refresh_creds() then
		if callback then callback(false) end
		return
	end
	state.auth_busy = true
	state.auth_state = "refreshing"
	state.last_refresh_try = chronos.nanotime()
	local cid = util.trim(ui.client_id:Get())
	local csec = util.trim(ui.client_secret:Get())
	local rtok = util.trim(ui.refresh_token:Get())
	local basic = util.base64_encode(cid .. ":" .. csec)
	local body = "grant_type=refresh_token&refresh_token=" .. util.url_encode(rtok)

	HTTP.Request("POST", K.SPOTIFY_TOKEN_URL, {
		headers = {
			["Authorization"] = "Basic " .. basic,
			["Content-Type"] = "application/x-www-form-urlencoded",
		},
		data = body,
		timeout = 8,
	}, function(res)
		state.auth_busy = false
		local code = tonumber(res and res.code)
		if code == 200 then
			local data = safe_json.decode(res.response)
			if data and type(data.access_token) == "string" and data.access_token ~= "" then
				storage.access_token = data.access_token
				storage.expires_at = os.time() + (tonumber(data.expires_in) or 3600)
				if type(data.refresh_token) == "string" and data.refresh_token ~= "" then
					ui.refresh_token:Set(data.refresh_token)
				end
				state.token_failed = false
				state.auth_state = "connecting"
				log("Spotify token refreshed")
				if callback then callback(true) end
				return
			end
		end
		state.token_failed = true
		state.auth_state = "auth_err"
		state.backoff_until = chronos.nanotime() + 10
		log("Spotify token refresh failed: " .. tostring(code))
		if callback then callback(false) end
	end)
end

function spotify.pick_cover_url(images)
	if type(images) ~= "table" or #images == 0 then return nil end
	local chosen = images[1].url
	local best_diff = 1e9
	for i = 1, #images do
		local img = images[i]
		local w = tonumber(img.width) or 0
		if type(img.url) == "string" and img.url ~= "" then
			local diff = math.abs(w - 300)
			if w > 0 and diff < best_diff then
				best_diff = diff
				chosen = img.url
			end
		end
	end
	return chosen
end

function spotify.parse_artists(artists)
	if type(artists) ~= "table" or #artists == 0 then return "" end
	local names = {}
	for i = 1, #artists do
		local n = artists[i] and artists[i].name
		if type(n) == "string" and n ~= "" then
			names[#names + 1] = n
		end
	end
	return table.concat(names, ", ")
end

function spotify.poll_currently_playing(force)
	local now = chronos.nanotime()
	if state.poll_busy or state.auth_busy then return end
	if not force and now < state.backoff_until then return end

	local token = spotify.get_access_token()
	if not token then
		if spotify.has_refresh_creds() then
			if force or now - state.last_refresh_try >= 8 then
				spotify.refresh_access_token(function(ok)
					if ok then spotify.poll_currently_playing(true) end
				end)
			end
		else
			state.auth_state = "no_token"
		end
		return
	end

	state.poll_busy = true
	HTTP.Request("GET", K.SPOTIFY_CURRENT_URL, {
		headers = {
			["Authorization"] = "Bearer " .. token,
		},
		timeout = 6,
	}, function(res)
		state.poll_busy = false
		local code = tonumber(res and res.code)
		local resp_now = chronos.nanotime()

		if code == 200 then
			local data = safe_json.decode(res.response)
			local item = data and data.item
			if not item or type(item) ~= "table" then
				state.auth_state = "idle"
				if state.track then state.track.is_playing = false end
				return
			end
			state.auth_state = "ok"
			state.token_failed = false

			local album = item.album or {}
			local title = type(item.name) == "string" and item.name or ""
			local artist = spotify.parse_artists(item.artists)
			local album_name = type(album.name) == "string" and album.name or ""
			local album_key = util.sanitize_filename(album.id or (album_name .. "_" .. artist))
			local cover_url = spotify.pick_cover_url(album.images)
			local track_id = type(item.id) == "string" and item.id or (artist .. "|" .. title)
			local duration_ms = math.max(1000, tonumber(item.duration_ms) or 1000)
			local progress_ms = util.clamp(tonumber(data.progress_ms) or 0, 0, duration_ms)
			local is_playing = data.is_playing == true

			local prev_id = state.track and state.track.id
			local prev_album = state.track and state.track.album_key

			state.track = {
				id = track_id,
				title = title,
				artist = artist,
				album = album_name,
				album_key = album_key,
				cover_url = cover_url,
				duration_ms = duration_ms,
				progress_ms = progress_ms,
				is_playing = is_playing,
			}
			state.sync_at = resp_now

			if track_id ~= prev_id then
				log("track: " .. artist .. " - " .. title)
				state.marquee_title.offset, state.marquee_title.timer, state.marquee_title.dir = 0, 0, 1
				state.marquee_artist.offset, state.marquee_artist.timer, state.marquee_artist.dir = 0, 0, 1
				state.marquee_compact.offset, state.marquee_compact.timer, state.marquee_compact.dir = 0, 0, 1
				state.active_lyric_idx = 0
				state.prev_lyric_idx = 0
				state.lyric_anim_t = 1
				if ui.lyrics:Get() then
					lyrics_engine.request(state.track)
				end
			end

			if ui.cover_art:Get() and album_key ~= prev_album then
				cover_engine.request(album_key, cover_url)
			elseif not ui.cover_art:Get() then
				state.cover_handle = nil
			end
		elseif code == 204 then
			state.auth_state = "idle"
			if state.track then
				state.track.is_playing = false
			end
		elseif code == 401 then
			if spotify.has_refresh_creds() and not state.token_failed then
				storage.access_token = nil
				storage.expires_at = 0
				spotify.refresh_access_token(function(ok)
					if ok then spotify.poll_currently_playing(true) end
				end)
			else
				state.auth_state = "auth_err"
				state.backoff_until = resp_now + 6
			end
		elseif code == 403 then
			state.auth_state = "premium_err"
			state.backoff_until = resp_now + 10
		elseif code == 429 then
			local wait_s = util.parse_retry_after(res and res.header)
			state.auth_state = "rate_limit"
			state.backoff_until = resp_now + wait_s
			log("Spotify 429, retry after " .. tostring(wait_s) .. "s")
		else
			state.auth_state = "net_err"
			state.backoff_until = resp_now + 4
			log("Spotify poll error: " .. tostring(code))
		end
	end)
end

function spotify.send_control(kind, seek_ms)
	if state.control_busy then return end
	local token = spotify.get_access_token()
	if not token then return end

	local method, url
	if kind == "toggle" then
		local playing = state.track and state.track.is_playing
		method = "PUT"
		url = playing and K.SPOTIFY_PAUSE_URL or K.SPOTIFY_PLAY_URL
		if state.track then
			state.track.progress_ms = spotify.current_progress_ms()
			state.track.is_playing = not playing
			state.sync_at = chronos.nanotime()
		end
	elseif kind == "next" then
		method = "POST"
		url = K.SPOTIFY_NEXT_URL
	elseif kind == "prev" then
		method = "POST"
		url = K.SPOTIFY_PREV_URL
	elseif kind == "seek" and seek_ms then
		local clamped = math.max(0, math.floor(seek_ms))
		method = "PUT"
		url = K.SPOTIFY_SEEK_URL .. tostring(clamped)
		if state.track then
			state.track.progress_ms = util.clamp(clamped, 0, state.track.duration_ms)
			state.sync_at = chronos.nanotime()
		end
	else
		return
	end

	state.control_busy = true
	HTTP.Request(method, url, {
		headers = {
			["Authorization"] = "Bearer " .. token,
			["Content-Length"] = "0",
		},
		data = "",
		timeout = 6,
	}, function(res)
		state.control_busy = false
		local code = tonumber(res and res.code)
		if code == 403 then
			state.auth_state = "premium_err"
		elseif code == 401 and spotify.has_refresh_creds() then
			storage.access_token = nil
			storage.expires_at = 0
			spotify.refresh_access_token(function(ok)
				if ok then spotify.poll_currently_playing(true) end
			end)
			return
		end
		log("control " .. kind .. " -> " .. tostring(code))
		state.next_poll_at = chronos.nanotime() + 0.25
	end)
end

function spotify.current_progress_ms()
	local tr = state.track
	if not tr then return 0 end
	if not tr.is_playing then return tr.progress_ms end
	local elapsed = (chronos.nanotime() - state.sync_at) * 1000
	return util.clamp(tr.progress_ms + elapsed, 0, tr.duration_ms)
end

local function force_reconnect()
	storage.access_token = nil
	storage.expires_at = 0
	state.token_failed = false
	state.backoff_until = 0
	state.next_poll_at = 0
	if spotify.has_refresh_creds() then
		spotify.refresh_access_token(function(ok)
			if ok then spotify.poll_currently_playing(true) end
		end)
	else
		spotify.poll_currently_playing(true)
	end
end

do
	local tab = UI.Create("Scripts", "Scripts", "Dynamic Island")
	tab:Icon("\u{f001}")

	local page = tab:Create("Settings")
	local g_main = page:Create("di_group_main", Enum.GroupSide.Left)
	local g_disp = page:Create("di_group_display", Enum.GroupSide.Right)

	ui.enable = g_main:Switch("di_enable", true, "\u{f011}")
	ui.client_id = g_main:Input("di_client_id", "", "\u{f2c2}")
	ui.client_id:ToolTip("di_client_id_tip")
	ui.client_secret = g_main:Input("di_client_secret", "", "\u{f023}")
	ui.refresh_token = g_main:Input("di_refresh_token", "", "\u{f021}")
	ui.refresh_token:ToolTip("di_refresh_token_tip")
	ui.access_token = g_main:Input("di_access_token", "", "\u{f084}")
	ui.access_token:ToolTip("di_access_token_tip")
	ui.auth_status = g_main:Label("di_status_prefix", "\u{f05a}")
	ui.refresh_btn = g_main:Button("di_refresh_btn", force_reconnect)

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
	ui.poll_interval = g_look:Slider("di_poll_interval", 0.8, 3.0, 1.0, "%.1f s")
	ui.poll_interval:Icon("\u{f021}")
	ui.debug = g_look:Switch("di_debug", false, "\u{f188}")
end

local function refresh_bind_names()
	ui.bind_toggle:Properties(L("di_bind_toggle"))
	ui.bind_next:Properties(L("di_bind_next"))
	ui.bind_prev:Properties(L("di_bind_prev"))
	ui.bind_expand:Properties(L("di_bind_expand"))
	state.last_status_text = ""
	spotify.update_status_label()
end

local function refresh_disabled()
	local on = ui.enable:Get()
	local lyr = on and ui.lyrics:Get()
	ui.client_id:Disabled(not on)
	ui.client_secret:Disabled(not on)
	ui.refresh_token:Disabled(not on)
	ui.access_token:Disabled(not on)
	ui.refresh_btn:Disabled(not on)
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
		state.auth_state = "off"
		spotify.update_status_label()
	end
end

ui.enable:SetCallback(refresh_disabled, true)
ui.cover_accent:SetCallback(function()
	local mem = state.cover_album_key and state.cover_mem[state.cover_album_key]
	if ui.cover_accent:Get() and mem and mem.r and mem.g and mem.b then
		cover_engine.apply_accent(mem.r, mem.g, mem.b)
	else
		local r, g, b = util.color_to_rgb(ui.accent_color:Get())
		cover_engine.apply_accent(r, g, b)
	end
end)
ui.accent_color:SetCallback(function()
	if not ui.cover_accent:Get() then
		local r, g, b = util.color_to_rgb(ui.accent_color:Get())
		cover_engine.apply_accent(r, g, b)
	end
end)
ui.cover_art:SetCallback(function()
	if ui.cover_art:Get() and state.track and state.track.cover_url then
		cover_engine.request(state.track.album_key, state.track.cover_url)
	elseif not ui.cover_art:Get() then
		state.cover_handle = nil
	end
end)
ui.lyrics:SetCallback(function()
	refresh_disabled()
	if ui.lyrics:Get() and state.track then
		lyrics_engine.request(state.track)
	end
end)

refresh_bind_names()
do
	local lang_widget = Menu.Find("SettingsHidden", "", "", "", "Main", "Language")
	if lang_widget then lang_widget:SetCallback(refresh_bind_names) end
end

cover_engine.init_cache()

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
		assets.svg[name] = Render.LoadSvgString(svg, Vec2(48, 48), "di_svg_v1_" .. name)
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
		local e = util.ease_out_cubic(anim[t_k])
		anim[cur] = anim[from_k] + (anim[to_k] - anim[from_k]) * e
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

function renderer.draw_cover(x, y, side, rounding, alpha_mul, accent_r, accent_g, accent_b)
	local pa = Vec2(x, y)
	local sz = Vec2(side, side)
	local handle = ui.cover_art:Get() and state.cover_handle or nil
	if handle then
		Render.Image(handle, pa, sz, Color(255, 255, 255, renderer.a(255, alpha_mul)), rounding, K.ROUND_ALL)
	else
		Render.FilledRect(pa, pa + sz, Color(util.clamp(accent_r // 3, 20, 90), util.clamp(accent_g // 3, 20, 90), util.clamp(accent_b // 3, 20, 90), renderer.a(255, alpha_mul)), rounding, K.ROUND_ALL)
		local note = assets.svg.note
		if note and note > 0 then
			local icon_s = side * 0.56
			local off = (side - icon_s) / 2
			Render.Image(note, Vec2(x + off, y + off), Vec2(icon_s, icon_s), Color(accent_r, accent_g, accent_b, renderer.a(230, alpha_mul)))
		end
	end
	Render.Rect(pa, pa + sz, Color(255, 255, 255, renderer.a(34, alpha_mul)), rounding, K.ROUND_ALL, 1)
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
	return 4 * bar_w + 3 * gap
end

function renderer.get_eq_width(scale)
	local bar_w = math.max(2, math.floor(2.4 * scale + 0.5))
	local gap = math.max(2, math.floor(2.2 * scale + 0.5))
	return 4 * bar_w + 3 * gap
end

function renderer.register_hit(kind, x, y, w, h, mx, my)
	if mx >= x and mx <= x + w and my >= y and my <= y + h then
		state.hover_kind = kind
		state.hover_rect = { x = x, y = y, w = w, h = h }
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
	local playing = state.track and state.track.is_playing or false
	renderer.draw_eq(eq_x, cy, 13 * scale, scale, playing, alpha_mul, ar, ag, ab)

	local text_x = px + pad_x + cover_s + 8 * scale
	local max_tw = eq_x - 8 * scale - text_x
	if max_tw > 14 then
		local display_text = lyric_text
		local is_hint = false
		if not display_text or display_text == "" then
			if state.track and state.track.title ~= "" then
				display_text = state.track.title
			elseif not spotify.get_access_token() and not spotify.has_refresh_creds() then
				display_text = L("di_no_token_hint")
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
			local bg_a = hov_lyr and 52 or 26
			Render.FilledRect(
				Vec2(lyric_btn_x, lyric_btn_y),
				Vec2(lyric_btn_x + lyric_btn_s, lyric_btn_y + lyric_btn_s),
				Color(ar, ag, ab, renderer.a(bg_a, alpha_mul)),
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

	local title = tr and tr.title or (not spotify.get_access_token() and not spotify.has_refresh_creds() and L("di_no_token_hint") or L("di_waiting_track"))
	local artist = tr and tr.artist or L("di_st_" .. state.auth_state)

	local fs_title = K.FONT_TITLE * scale
	local fs_sub = K.FONT_SUB * scale
	local h_title = Render.TextSize(assets.font_bold, fs_title, title).y
	local h_sub = Render.TextSize(assets.font_norm, fs_sub, artist).y
	local stack_h = h_title + 3 * scale + h_sub
	local info_y = py + pad_y + (cover_s - stack_h) / 2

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
		if not ldata or ldata.status == "loading" then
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
			local slide_px = 0
			if math.abs(delta_idx) <= 2 then
				slide_px = (1 - slide_e) * delta_idx * row_h
			end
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

	local progress_ms = spotify.current_progress_ms()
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

	cur_y = bar_cy + 14 * scale
	local btn_cy = cur_y + (K.PLAY_BTN * scale) / 2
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
		local bx, by = b.cx - b.s / 2, btn_cy - b.s / 2
		local hov = renderer.register_hit(b.kind, bx, by, b.s, b.s, mx, my)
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
	spotify.update_status_label()
	if not ui.enable:Get() then return end

	if not Input.IsInputCaptured() then
		if ui.bind_toggle:IsPressed() then spotify.send_control("toggle") end
		if ui.bind_next:IsPressed() then spotify.send_control("next") end
		if ui.bind_prev:IsPressed() then spotify.send_control("prev") end
		if ui.bind_expand:IsPressed() then state.manual_expanded = not state.manual_expanded end
	end

	local now = chronos.nanotime()
	if state.track and state.track.is_playing and spotify.current_progress_ms() >= state.track.duration_ms then
		if now >= state.next_poll_at then
			state.next_poll_at = now + 0.8
			spotify.poll_currently_playing(false)
		end
		return
	end

	if now >= state.next_poll_at then
		local interval = math.max(0.8, ui.poll_interval:Get())
		state.next_poll_at = now + interval
		spotify.poll_currently_playing(false)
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
		state.hover_rect = nil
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
		local pos_ms = spotify.current_progress_ms() + ui.lyrics_offset:Get()
		active_idx = lyrics_engine.find_index(lines, pos_ms)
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
			text_w = Render.TextSize(assets.font_bold, K.FONT_LYRIC_COMPACT * scale, text_src).x + 12 * scale
			text_w = math.min(text_w, ui.lyric_width:Get() * scale)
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
	state.hover_rect = nil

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
				spotify.send_control(kind)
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
				spotify.send_control("seek", state.track.progress_ms)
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
	state.hover_rect = nil
	state.seek_rect = nil
	state.swallow = false
	state.seeking = false
end

return script
