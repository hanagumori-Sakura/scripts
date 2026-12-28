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
		di_lyrics_separate = "Separate lyrics card",
		di_lyrics_mode = "Lyrics layout",
		di_lyr_full = "Full card",
		di_lyr_sub = "Subtitles (1 line)",
		di_lyrics_align = "Text align",
		di_lyr_center = "Center",
		di_lyr_left = "Left",
		di_lyrics_font_size = "Font size",
		di_lyrics_auto_width = "Auto card width",
		di_lyrics_auto_width_tip = "Smoothly fits the card width to the current line.",
		di_lyrics_reload_btn = "Reload lyrics",
		di_lyrics_karaoke = "Karaoke fill",
		di_lyrics_place = "Card position",
		di_lyr_below = "Below island",
		di_lyr_above = "Above island",
		di_lyr_custom = "Custom position",
		di_lyrics_x = "Lyrics X",
		di_lyrics_y = "Lyrics Y",
		di_lyrics_lines = "Visible lines",
		di_lyrics_offset = "Sync offset",
		di_lyrics_offset_tip = "Positive shows lines earlier,\nnegative delays them.",
		di_lyrics_width = "Lyrics card width",
		di_lyrics_compact = "Show in compact pill",
		di_lyrics_compact_tip = "Shown inside pill when the separate card is hidden.",
		di_lyric_width = "Max pill width",
		di_cover_art = "Album cover",
		di_cover_accent = "Cover accent color",
		di_cover_accent_tip = "Uses dominant color sent by bridge.\nUses picked color as fallback.",
		di_accent_color = "Fallback accent",
		di_show_clock = "Show clock",
		di_audio_wave = "Bass lines",
		di_audio_wave_tip = "Floating accent lines around the island that pulse to real system audio bass.",
		di_wave_custom_color = "Custom wave color",
		di_gear_wave = "Visualizer settings",
		di_wave_style = "Style",
		di_wave_orbit = "Orbit lines",
		di_wave_bars = "Side bars",
		di_wave_both = "Orbit + bars",
		di_wave_perim = "Perimeter wave",
		di_wave_halo = "Sound halo",
		di_wave_full = "Full combo",
		di_wave_color_mode = "Color mode",
		di_wcol_accent = "Album accent",
		di_wcol_custom = "Custom color",
		di_wcol_dual = "Dual tone",
		di_wcol_rainbow = "Rainbow",
		di_wcol_heat = "Bass heat",
		di_wave_pulse = "Kick shockwave",
		di_wave_pulse_tip = "Spawns an expanding rounded outline on strong bass kicks.",
		di_wave_on_lyrics = "Mirror on lyrics",
		di_wave_intensity = "Bass punch",
		di_wave_opacity = "Line opacity",
		di_wave_speed = "Motion speed",
		di_wave_count = "Lines / bars",
		di_wave_thickness = "Thickness",
		di_wave_offset = "Edge gap",
		di_wave_length = "Ribbon length",
		di_hide_idle = "Hide when idle",
		di_blur = "Background blur",
		di_gear_look = "Appearance",
		di_scale = "Scale",
		di_pos_x = "Position X",
		di_pos_y = "Top offset",
		di_opacity = "Hover opacity",
		di_idle_opacity = "Idle opacity",
		di_idle_opacity_tip = "Transparency when not hovered.\nHold Alt + LMB to drag cards.",
		di_poll_interval = "Poll interval",
		di_reset_pos_btn = "Reset positions",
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
		di_lyrics_separate = "Отдельная карточка текста",
		di_lyrics_mode = "Вид текста",
		di_lyr_full = "Полная карточка",
		di_lyr_sub = "Субтитры (1 строка)",
		di_lyrics_align = "Выравнивание",
		di_lyr_center = "По центру",
		di_lyr_left = "Слева",
		di_lyrics_font_size = "Размер шрифта",
		di_lyrics_auto_width = "Автоширина карточки",
		di_lyrics_auto_width_tip = "Плавно подгоняет ширину под длину текущей строки.",
		di_lyrics_reload_btn = "Перезагрузить текст",
		di_lyrics_karaoke = "Караоке-подсветка",
		di_lyrics_place = "Позиция карточки",
		di_lyr_below = "Под островом",
		di_lyr_above = "Над островом",
		di_lyr_custom = "Своя позиция",
		di_lyrics_x = "Текст X",
		di_lyrics_y = "Текст Y",
		di_lyrics_lines = "Видимых строк",
		di_lyrics_offset = "Смещение текста",
		di_lyrics_offset_tip = "Плюс показывает строки раньше,\nминус задерживает.",
		di_lyrics_width = "Ширина карточки текста",
		di_lyrics_compact = "Показывать в плашке",
		di_lyrics_compact_tip = "Показывается в плашке, когда отдельная карточка скрыта.",
		di_lyric_width = "Макс. ширина плашки",
		di_cover_art = "Обложка альбома",
		di_cover_accent = "Цвет из обложки",
		di_cover_accent_tip = "Берёт доминантный цвет от моста.\nПри неудаче используется выбранный цвет.",
		di_accent_color = "Запасной цвет",
		di_show_clock = "Показывать время",
		di_audio_wave = "Линии под басс",
		di_audio_wave_tip = "Плавующие линии вокруг острова, которые пульсируют под реальный басс.",
		di_wave_custom_color = "Свой цвет линий",
		di_gear_wave = "Настройки визуалайзера",
		di_wave_style = "Стиль",
		di_wave_orbit = "Орбитальные линии",
		di_wave_bars = "Боковые полосы",
		di_wave_both = "Орбита + полосы",
		di_wave_perim = "Волна по контуру",
		di_wave_halo = "Звуковой контур",
		di_wave_full = "Полное комбо",
		di_wave_color_mode = "Цвет линий",
		di_wcol_accent = "Цвет обложки",
		di_wcol_custom = "Свой цвет",
		di_wcol_dual = "Двухцветный",
		di_wcol_rainbow = "Радуга",
		di_wcol_heat = "Жар от басса",
		di_wave_pulse = "Волна от кика",
		di_wave_pulse_tip = "Пускает расходящийся контур на сильных ударах басса.",
		di_wave_on_lyrics = "Дублировать на тексте",
		di_wave_intensity = "Сила басса",
		di_wave_opacity = "Яркость линий",
		di_wave_speed = "Скорость движения",
		di_wave_count = "Кол-во линий / полос",
		di_wave_thickness = "Толщина",
		di_wave_offset = "Отступ от края",
		di_wave_length = "Длина линий",
		di_hide_idle = "Скрывать в простое",
		di_blur = "Размытие фона",
		di_gear_look = "Оформление",
		di_scale = "Масштаб",
		di_pos_x = "Позиция X",
		di_pos_y = "Отступ сверху",
		di_opacity = "Непрозрачность",
		di_idle_opacity = "Прозрачность в покое",
		di_idle_opacity_tip = "Прозрачность без наведения.\nAlt + ЛКМ перетаскивает карточки.",
		di_poll_interval = "Интервал опроса",
		di_reset_pos_btn = "Сбросить позиции",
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
	SNAP_PX = 8,
	LYRICS_CACHE_MAX = 40,
	DEFAULT_PORT = 47321,
	WIDTH_TIME = 0.22,
	HEIGHT_TIME = 0.22,
	COVER_FADE_TIME = 0.38,
	LYRIC_SLIDE_TIME = 0.24,
	TOAST_DURATION = 2.2,
	VOLUME_HUD_DURATION = 2.0,
	VOLUME_STEP = 4,
	COLOR_SPEED = 8,
	ALPHA_SPEED = 14,
	FOCUS_SPEED = 10,
	EQ_SPEED = 14,
	MARQUEE_SPEED = 32,
	MARQUEE_PAUSE = 1.6,
	COMPACT_H = 44,
	COMPACT_COVER = 28,
	COMPACT_PAD_L = 8,
	COMPACT_PAD_R = 14,
	COMPACT_GAP = 10,
	COMPACT_MIN_W = 168,
	EXPANDED_MIN_W = 380,
	EXPANDED_MAX_W = 480,
	EXPANDED_PAD = 14,
	EXPANDED_COVER = 50,
	EXPANDED_COVER_R = 10,
	EXPANDED_RADIUS = 24,
	EXPANDED_GAP_BAR = 14,
	EXPANDED_BAR_ROW = 14,
	EXPANDED_GAP_CTRL = 12,
	EXPANDED_HDR_GAP = 10,
	EXPANDED_LYR_BTN = 24,
	LYRICS_PANEL_RADIUS = 18,
	LYRICS_PANEL_GAP = 10,
	LYRICS_PANEL_PAD_X = 12,
	LYRICS_PANEL_PAD_Y = 10,
	LYRICS_ACTIVE_GAP = 6,
	LYRICS_PILL_PAD_X = 10,
	PROGRESS_H = 4,
	CONTROL_BTN = 28,
	PLAY_BTN = 34,
	FONT_TITLE = 14,
	FONT_SUB = 12,
	FONT_TIME = 11,
	FONT_CLOCK = 12,
	FONT_LYRIC_COMPACT = 13,
	FONT_LYRIC_ACTIVE = 13,
	FONT_LYRIC_DIM = 11,
	BASE_BG_R = 12,
	BASE_BG_G = 12,
	BASE_BG_B = 16,
	IMAGES_DIR = Engine.GetCheatDirectory():gsub("[\\/]+$", "") .. "\\images",
}

local SVG = {
	play = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><path fill="#FFFFFF" d="M8 5.14v13.72c0 .9 1 1.44 1.76.96l10.6-6.86a1.14 1.14 0 0 0 0-1.92L9.76 4.18C9 3.7 8 4.24 8 5.14z"/></svg>',
	pause = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><rect x="6" y="4.5" width="4.5" height="15" rx="1.6" fill="#FFFFFF"/><rect x="13.5" y="4.5" width="4.5" height="15" rx="1.6" fill="#FFFFFF"/></svg>',
	prev = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><path fill="#FFFFFF" d="M18 6.4v11.2c0 .8-.9 1.3-1.6.85L8.6 13.6v4a1 1 0 0 1-2 0V6.4a1 1 0 0 1 2 0v4l7.8-4.85c.7-.45 1.6.05 1.6.85z"/></svg>',
	next = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><path fill="#FFFFFF" d="M6 6.4v11.2c0 .8.9 1.3 1.6.85l7.8-4.85v4a1 1 0 0 0 2 0V6.4a1 1 0 0 0-2 0v4L7.6 5.55C6.9 5.1 6 5.6 6 6.4z"/></svg>',
	note = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><path fill="#FFFFFF" d="M12 3v10.55A4 4 0 1 0 14 17V7h4V3h-6z"/></svg>',
	lyrics = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><path fill="#FFFFFF" d="M4 6.5A1.5 1.5 0 0 1 5.5 5h13a1.5 1.5 0 0 1 0 3h-13A1.5 1.5 0 0 1 4 6.5zm0 5.5a1.5 1.5 0 0 1 1.5-1.5h9a1.5 1.5 0 0 1 0 3h-9A1.5 1.5 0 0 1 4 12zm1.5 4a1.5 1.5 0 0 0 0 3h5a1.5 1.5 0 0 0 0-3h-5z"/></svg>',
	vol = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><path fill="#FFFFFF" d="M11 5L6 9H3a1 1 0 0 0-1 1v4a1 1 0 0 0 1 1h3l5 4a1 1 0 0 0 1.6-.8V5.8A1 1 0 0 0 11 5zm4.54 2.46a1 1 0 0 0-1.41 1.41 4 4 0 0 1 0 5.66 1 1 0 1 0 1.41 1.41 6 6 0 0 0 0-8.48zm2.83-2.83a1 1 0 0 0-1.41 1.41 8 8 0 0 1 0 11.32 1 1 0 0 0 1.41 1.41 10 10 0 0 0 0-14.14z"/></svg>',
	mute = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><path fill="#FFFFFF" d="M11 5L6 9H3a1 1 0 0 0-1 1v4a1 1 0 0 0 1 1h3l5 4a1 1 0 0 0 1.6-.8V5.8A1 1 0 0 0 11 5zm9.7 4.3a1 1 0 0 0-1.4 0L17.5 11.1l-1.8-1.8a1 1 0 1 0-1.4 1.4l1.8 1.8-1.8 1.8a1 1 0 1 0 1.4 1.4l1.8-1.8 1.8 1.8a1 1 0 1 0 1.4-1.4l-1.8-1.8 1.8-1.8a1 1 0 0 0 0-1.4z"/></svg>',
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
	next_config_at = 0,
	backoff_until = 0,
	sync_at = 0,
	first_track_seen = false,
	toast_until = 0,
	volume = -1,
	muted = false,
	volume_hud_until = 0,
	manual_expanded = false,
	lyrics_open = true,
	hover_island = false,
	hover_lyrics = false,
	hover_kind = nil,
	hover_lyric_idx = nil,
	hover_lyric_time = nil,
	lyric_hits = {},
	seek_rect = nil,
	swallow = false,
	seeking = false,
	drag_target = nil,
	drag_off_x = 0,
	drag_off_y = 0,
	drag_x = nil,
	drag_y = nil,
	island_rect = { x = 0, y = 0, w = 0, h = 0 },
	lyrics_rect = { x = 0, y = 0, w = 0, h = 0 },
	track = nil,
	cover_mem = {},
	cover_mode = nil,
	cover_handle = nil,
	prev_cover_handle = nil,
	cover_fade_t = 1,
	cover_tag = nil,
	cover_retry_at = 0,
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
	clock_sec = -1,
	clock_text = "00:00",
	eq_phase = 0,
	audio_ok = false,
	audio_busy = false,
	next_audio_at = 0,
	audio_bass = 0,
	audio_energy = 0,
	audio_bands = { 0, 0, 0, 0, 0, 0, 0, 0 },
	wave_phase = 0,
	prev_bass = 0,
	last_kick_at = 0,
	wave_rings = {},
	show_remaining = storage.show_remaining ~= false,
	marquee_title = { text = "", offset = 0, timer = 0, dir = 1 },
	marquee_artist = { text = "", offset = 0, timer = 0, dir = 1 },
	marquee_compact = { text = "", offset = 0, timer = 0, dir = 1 },
	marquee_toast_title = { text = "", offset = 0, timer = 0, dir = 1 },
	marquee_toast_artist = { text = "", offset = 0, timer = 0, dir = 1 },
}

local anim = {
	w = nil,
	bass = 0,
	energy = 0,
	bands = { 0, 0, 0, 0, 0, 0, 0, 0 },
	w_from = 0,
	w_to = 0,
	w_t = 1,
	h = nil,
	h_from = 0,
	h_to = 0,
	h_t = 1,
	lyr_h = nil,
	lyr_h_from = 0,
	lyr_h_to = 0,
	lyr_h_t = 1,
	lyr_w = nil,
	lyr_w_from = 0,
	lyr_w_to = 0,
	lyr_w_t = 1,
	alpha = 0,
	lyr_alpha = 0,
	focus = 1,
	vol_alpha = 0,
	vol_fill = 0,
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

function util.hsv_to_rgb(h, s, v)
	local hue = (h % 1) * 6
	local i = math.floor(hue)
	local f = hue - i
	local p = v * (1 - s)
	local q = v * (1 - s * f)
	local t = v * (1 - s * (1 - f))
	local r, g, b
	if i == 0 then r, g, b = v, t, p
	elseif i == 1 then r, g, b = q, v, p
	elseif i == 2 then r, g, b = p, v, t
	elseif i == 3 then r, g, b = p, q, v
	elseif i == 4 then r, g, b = t, p, v
	else r, g, b = v, p, q end
	return math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5)
end

function util.clock_string()
	local now = os.time()
	if now ~= state.clock_sec then
		state.clock_sec = now
		state.clock_text = os.date("%H:%M", now)
	end
	return state.clock_text
end

function util.alt_down()
	return Input.IsKeyDown(Enum.ButtonCode.KEY_LALT) or Input.IsKeyDown(Enum.ButtonCode.KEY_RALT)
end

function util.utf8_truncate(font, size, text, max_w)
	if type(text) ~= "string" or text == "" then return "" end
	if Render.TextSize(font, size, text).x <= max_w then return text end
	local ell = "…"
	local limit = math.max(0, max_w - Render.TextSize(font, size, ell).x)
	local last_ok, cur = "", ""
	for _, cp in utf8.codes(text) do
		local next_s = cur .. utf8.char(cp)
		if Render.TextSize(font, size, next_s).x > limit then break end
		cur, last_ok = next_s, next_s
	end
	return (last_ok:gsub("%s+$", "")) .. ell
end

function util.split_lyric_pair(text)
	if type(text) ~= "string" then return "", nil end
	local nl = text:find("\n", 1, true)
	if not nl then return text, nil end
	local main_t = text:sub(1, nl - 1)
	local sub_t = text:sub(nl + 1)
	if sub_t == "" then sub_t = nil end
	return main_t, sub_t
end

function util.wrap_text(font, size, text, max_w, max_lines)
	if type(text) ~= "string" or text == "" then return {} end
	if Render.TextSize(font, size, text).x <= max_w then
		return { text }
	end
	local lines = {}
	local cur = ""
	for word in text:gmatch("%S+") do
		local cand = cur == "" and word or (cur .. " " .. word)
		if Render.TextSize(font, size, cand).x <= max_w then
			cur = cand
		else
			if cur ~= "" then
				lines[#lines + 1] = cur
				if #lines >= max_lines - 1 then
					local rest_start = text:find(word, 1, true)
					local tail = rest_start and text:sub(rest_start) or word
					lines[#lines + 1] = util.utf8_truncate(font, size, tail, max_w)
					return lines
				end
				cur = word
			else
				lines[#lines + 1] = util.utf8_truncate(font, size, word, max_w)
				if #lines >= max_lines then return lines end
				cur = ""
			end
		end
	end
	if cur ~= "" and #lines < max_lines then
		lines[#lines + 1] = cur
	end
	return lines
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
				if pos > chunk_start then out[#out + 1] = str:sub(chunk_start, pos - 1) end
				pos = pos + 1
				return table.concat(out)
			elseif b == 92 then
				if pos > chunk_start then out[#out + 1] = str:sub(chunk_start, pos - 1) end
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

function bridge.build_cover_candidates(tr)
	local list = {}
	local file = tr.cover_file or ""
	local tilde = tr.cover_tilde or ""
	local rel = tr.cover_rel or ""
	local full = tr.cover_path or ""
	if file ~= "" then list[#list + 1] = { mode = "tilde_file", path = "~/" .. file } end
	if tilde ~= "" then list[#list + 1] = { mode = "tilde_images", path = tilde } end
	if rel ~= "" then list[#list + 1] = { mode = "rel_images", path = rel } end
	if full ~= "" then list[#list + 1] = { mode = "fwd_abs", path = full:gsub("\\", "/") } end
	local seen = {}
	local uniq = {}
	for i = 1, #list do
		local p = list[i].path
		if not seen[p] then
			seen[p] = true
			uniq[#uniq + 1] = list[i]
		end
	end
	return uniq
end

function bridge.set_cover_handle(handle)
	if handle == state.cover_handle then return end
	state.prev_cover_handle = state.cover_handle
	state.cover_handle = handle
	state.cover_fade_t = 0
end

function bridge.update_cover(tr)
	if not ui.cover_art:Get() or not tr or (tr.cover_path == "" and tr.cover_file == "") then
		bridge.set_cover_handle(nil)
		state.cover_tag = nil
		return
	end
	local tag = (tr.cover_file ~= "" and tr.cover_file or tr.cover_path) .. "#" .. tostring(tr.cover_version or 0)
	local now = chronos.nanotime()
	if tag == state.cover_tag then
		if state.cover_handle == nil and state.cover_retry_at > 0 and now >= state.cover_retry_at then
			state.cover_retry_at = 0
		else
			return
		end
	end
	state.cover_tag = tag
	local cached = state.cover_mem[tag]
	if type(cached) == "number" and cached > 0 then
		bridge.set_cover_handle(cached)
		return
	end

	local candidates = bridge.build_cover_candidates(tr)
	if state.cover_mode then
		for i = 1, #candidates do
			if candidates[i].mode == state.cover_mode then
				local h = Render.LoadImage(candidates[i].path)
				if type(h) == "number" and h > 0 then
					state.cover_mem[tag] = h
					bridge.set_cover_handle(h)
					state.cover_retry_at = 0
					return
				end
				break
			end
		end
	end

	for i = 1, #candidates do
		local c = candidates[i]
		local h = Render.LoadImage(c.path)
		if type(h) == "number" and h > 0 then
			state.cover_mode = c.mode
			state.cover_mem[tag] = h
			bridge.set_cover_handle(h)
			state.cover_retry_at = 0
			log("cover loaded [" .. c.mode .. "]: " .. c.path)
			return
		end
	end

	if cached == nil then
		state.cover_mem[tag] = "retry"
		state.cover_retry_at = now + 0.6
	else
		state.cover_mem[tag] = false
		state.cover_retry_at = 0
		log("cover load failed: " .. tostring(tr.cover_file ~= "" and tr.cover_file or tr.cover_path))
	end
	bridge.set_cover_handle(nil)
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

function bridge.request_lyrics(key, force_refresh)
	if not ui.lyrics:Get() or type(key) ~= "string" or key == "" then return end
	state.lyrics_key = key
	if force_refresh then
		state.lyrics_cache[key] = nil
		state.lyrics_data = { status = "loading", lines = {} }
	else
		local cached = state.lyrics_cache[key]
		if cached then
			state.lyrics_data = cached
			return
		end
	end
	if state.lyrics_busy then return end
	state.lyrics_busy = true
	local url = bridge.base_url() .. "/lyrics?key=" .. util.url_encode(key)
	if force_refresh then url = url .. "&refresh=1" end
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

function bridge.sync_assets_dir(remote_dir, now)
	local target = K.IMAGES_DIR
	if type(target) ~= "string" or target == "" then return end
	local norm_r = tostring(remote_dir or ""):gsub("[\\/]+$", ""):gsub("/", "\\"):lower()
	local norm_t = target:gsub("[\\/]+$", ""):gsub("/", "\\"):lower()
	if norm_r == norm_t then return end
	if now < state.next_config_at then return end
	state.next_config_at = now + 2.0
	local url = bridge.base_url() .. "/config?assets=" .. util.url_encode(target)
	HTTP.Request("POST", url, {
		headers = { ["Content-Length"] = "0" },
		data = "",
		timeout = 2,
	}, function(res)
		if tonumber(res and res.code) == 200 then
			state.cover_tag = nil
			state.next_poll_at = chronos.nanotime() + 0.15
			log("assets dir synced: " .. target)
		end
	end)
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
		bridge.sync_assets_dir(data.assets_dir, resp_now)

		if resp_now >= state.volume_hud_until then
			local vol = tonumber(data.volume)
			if vol and vol >= 0 then
				state.volume = util.clamp(vol, 0, 100)
				state.muted = data.muted == true
			end
		end

		if data.has_track ~= true then
			state.conn_state = "idle"
			state.source_name = ""
			state.track = nil
			bridge.set_cover_handle(nil)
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
			cover_file = type(data.cover_file) == "string" and data.cover_file or "",
			cover_rel = type(data.cover_rel) == "string" and data.cover_rel or "",
			cover_tilde = type(data.cover_tilde) == "string" and data.cover_tilde or "",
			cover_version = tonumber(data.cover_version) or 0,
			lyrics_status = type(data.lyrics_status) == "string" and data.lyrics_status or "none",
		}
		state.sync_at = resp_now

		if type(data.accent) == "table" and #data.accent == 3 then
			state.accent_rgb = data.accent
		end
		bridge.apply_accent(state.accent_rgb)
		bridge.update_cover(state.track)

		if track_key ~= prev_key then
			log("track: " .. state.track.artist .. " - " .. state.track.title .. " [" .. state.source_name .. "]")
			state.marquee_title.offset, state.marquee_title.timer, state.marquee_title.dir = 0, 0, 1
			state.marquee_artist.offset, state.marquee_artist.timer, state.marquee_artist.dir = 0, 0, 1
			state.marquee_compact.offset, state.marquee_compact.timer, state.marquee_compact.dir = 0, 0, 1
			state.marquee_toast_title.offset, state.marquee_toast_title.timer, state.marquee_toast_title.dir = 0, 0, 1
			state.marquee_toast_artist.offset, state.marquee_toast_artist.timer, state.marquee_toast_artist.dir = 0, 0, 1
			state.active_lyric_idx = 0
			state.prev_lyric_idx = 0
			state.lyric_anim_t = 1
			state.lyrics_data = nil
			state.next_lyrics_try = 0
			if state.first_track_seen then
				state.toast_until = resp_now + K.TOAST_DURATION
			end
			state.first_track_seen = true
			if ui.lyrics:Get() then
				bridge.request_lyrics(track_key)
			end
		elseif ui.lyrics:Get() and track_key ~= "" then
			local cached = state.lyrics_cache[track_key]
			if not cached and not state.lyrics_busy and resp_now >= state.next_lyrics_try then
				bridge.request_lyrics(track_key)
			end
		end
	end)
end

function bridge.poll_audio()
	if state.audio_busy or state.conn_state ~= "ok" then return end
	if not (state.track and state.track.is_playing) then
		state.audio_bass = 0
		state.audio_energy = 0
		for i = 1, 8 do state.audio_bands[i] = 0 end
		return
	end
	state.audio_busy = true
	HTTP.Request("GET", bridge.base_url() .. "/audio", { timeout = 1 }, function(res)
		state.audio_busy = false
		if tonumber(res and res.code) ~= 200 then
			state.audio_ok = false
			return
		end
		local data = safe_json.decode(res.response)
		if not data or data.ok ~= true then
			state.audio_ok = false
			return
		end
		state.audio_ok = true
		state.audio_bass = util.clamp(tonumber(data.b) or 0, 0, 1)
		state.audio_energy = util.clamp(tonumber(data.e) or 0, 0, 1)
		if type(data.v) == "table" then
			for i = 1, 8 do
				state.audio_bands[i] = util.clamp(tonumber(data.v[i]) or 0, 0, 1)
			end
		end
	end)
end

function bridge.adjust_volume(delta)
	local cur = state.volume >= 0 and state.volume or 50
	local next_v = util.clamp(cur + delta, 0, 100)
	state.volume = next_v
	if delta > 0 then state.muted = false end
	state.volume_hud_until = chronos.nanotime() + K.VOLUME_HUD_DURATION
	local url = bridge.base_url() .. "/control?action=volume&delta=" .. tostring(delta)
	HTTP.Request("POST", url, {
		headers = { ["Content-Length"] = "0" },
		data = "",
		timeout = 2,
	}, function(res)
		local code = tonumber(res and res.code)
		if code == 200 then
			local data = safe_json.decode(res.response)
			if data and tonumber(data.volume) then
				state.volume = util.clamp(tonumber(data.volume), 0, 100)
				state.muted = data.muted == true
			end
		end
		log("volume " .. tostring(delta) .. " -> " .. tostring(code) .. " (" .. tostring(state.volume) .. "%)")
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
	state.cover_tag = nil
	bridge.poll(true)
end

local function reset_positions()
	storage.island_x_pct = nil
	storage.island_y_px = nil
	storage.lyrics_x_pct = nil
	storage.lyrics_y_px = nil
	storage.lyrics_custom = nil
	ui.pos_x:Set(50)
	ui.pos_y:Set(12)
	ui.lyrics_place:Set(0)
	ui.lyrics_x:Set(50)
	ui.lyrics_y:Set(150)
end

local function get_island_origin(pw, screen)
	local x_pct = type(storage.island_x_pct) == "number" and storage.island_x_pct or ui.pos_x:Get()
	local y_px = type(storage.island_y_px) == "number" and storage.island_y_px or ui.pos_y:Get()
	local cx = math.floor(screen.x * (x_pct / 100) + 0.5)
	local px = math.floor(util.clamp(cx - pw / 2, 6, math.max(6, screen.x - pw - 6)) + 0.5)
	local py = math.floor(util.clamp(y_px, 6, math.max(6, screen.y - 30)) + 0.5)
	return px, py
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
	ui.lyrics_separate = g_lyrics:Switch("di_lyrics_separate", true, "\u{f24d}")
	ui.lyrics_mode = g_lyrics:Combo("di_lyrics_mode", { "di_lyr_full", "di_lyr_sub" }, 0)
	ui.lyrics_mode:Icon("\u{f031}")
	ui.lyrics_align = g_lyrics:Combo("di_lyrics_align", { "di_lyr_center", "di_lyr_left" }, 0)
	ui.lyrics_align:Icon("\u{f037}")
	ui.lyrics_font_size = g_lyrics:Slider("di_lyrics_font_size", 10, 20, 13, "%d px")
	ui.lyrics_font_size:Icon("\u{f034}")
	ui.lyrics_auto_width = g_lyrics:Switch("di_lyrics_auto_width", true, "\u{f337}")
	ui.lyrics_auto_width:ToolTip("di_lyrics_auto_width_tip")
	ui.lyrics_karaoke = g_lyrics:Switch("di_lyrics_karaoke", true, "\u{f130}")
	ui.lyrics_place = g_lyrics:Combo("di_lyrics_place", { "di_lyr_below", "di_lyr_above", "di_lyr_custom" }, storage.lyrics_custom and 2 or 0)
	ui.lyrics_place:Icon("\u{f3c5}")
	ui.lyrics_x = g_lyrics:Slider("di_lyrics_x", 0, 100, type(storage.lyrics_x_pct) == "number" and math.floor(storage.lyrics_x_pct + 0.5) or 50, "%d%%")
	ui.lyrics_x:Icon("\u{f337}")
	ui.lyrics_y = g_lyrics:Slider("di_lyrics_y", 0, 1000, type(storage.lyrics_y_px) == "number" and math.floor(storage.lyrics_y_px + 0.5) or 150, "%d px")
	ui.lyrics_y:Icon("\u{f338}")
	ui.lyrics_lines = g_lyrics:Slider("di_lyrics_lines", 1, 5, 3, "%d")
	ui.lyrics_lines:Icon("\u{f0cb}")
	ui.lyrics_width = g_lyrics:Slider("di_lyrics_width", 260, 640, 440, "%d px")
	ui.lyrics_width:Icon("\u{f337}")
	ui.lyrics_compact = g_lyrics:Switch("di_lyrics_compact", true, "\u{f06e}")
	ui.lyrics_compact:ToolTip("di_lyrics_compact_tip")
	ui.lyrics_offset = g_lyrics:Slider("di_lyrics_offset", -2000, 2000, 0, "%d ms")
	ui.lyrics_offset:Icon("\u{f017}")
	ui.lyrics_offset:ToolTip("di_lyrics_offset_tip")
	ui.lyric_width = g_lyrics:Slider("di_lyric_width", 180, 540, 380, "%d px")
	ui.lyric_width:Icon("\u{f065}")
	ui.lyrics_reload_btn = g_lyrics:Button("di_lyrics_reload_btn", function()
		if state.track and state.track.key ~= "" then
			bridge.request_lyrics(state.track.key, true)
		end
	end)

	ui.cover_art = g_disp:Switch("di_cover_art", true, "\u{f03e}")
	ui.cover_accent = g_disp:Switch("di_cover_accent", true, "\u{f53f}")
	ui.cover_accent:ToolTip("di_cover_accent_tip")
	ui.accent_color = ui.cover_accent:ColorPicker("di_accent_color", Color(29, 185, 84, 255))
	ui.show_clock = g_disp:Switch("di_show_clock", true, "\u{f017}")
	ui.audio_wave = g_disp:Switch("di_audio_wave", true, "\u{f83e}")
	ui.audio_wave:ToolTip("di_audio_wave_tip")
	ui.wave_custom_color = ui.audio_wave:ColorPicker("di_wave_custom_color", Color(120, 195, 255, 255))
	local g_wave = ui.audio_wave:Gear("di_gear_wave")
	ui.wave_style = g_wave:Combo("di_wave_style", { "di_wave_orbit", "di_wave_bars", "di_wave_both", "di_wave_perim", "di_wave_halo", "di_wave_full" }, 0)
	ui.wave_style:Icon("\u{f1de}")
	ui.wave_color_mode = g_wave:Combo("di_wave_color_mode", { "di_wcol_accent", "di_wcol_custom", "di_wcol_dual", "di_wcol_rainbow", "di_wcol_heat" }, 0)
	ui.wave_color_mode:Icon("\u{f53f}")
	ui.wave_pulse = g_wave:Switch("di_wave_pulse", true, "\u{f1ce}")
	ui.wave_pulse:ToolTip("di_wave_pulse_tip")
	ui.wave_on_lyrics = g_wave:Switch("di_wave_on_lyrics", false, "\u{f24d}")
	ui.wave_intensity = g_wave:Slider("di_wave_intensity", 30, 200, 100, "%d%%")
	ui.wave_intensity:Icon("\u{f0e7}")
	ui.wave_opacity = g_wave:Slider("di_wave_opacity", 20, 100, 80, "%d%%")
	ui.wave_opacity:Icon("\u{f043}")
	ui.wave_speed = g_wave:Slider("di_wave_speed", 0, 300, 100, "%d%%")
	ui.wave_speed:Icon("\u{f017}")
	ui.wave_count = g_wave:Slider("di_wave_count", 2, 8, 4, "%d")
	ui.wave_count:Icon("\u{f0cb}")
	ui.wave_thickness = g_wave:Slider("di_wave_thickness", 1.0, 4.0, 1.8, "%.1f px")
	ui.wave_thickness:Icon("\u{f338}")
	ui.wave_offset = g_wave:Slider("di_wave_offset", 2, 20, 5, "%d px")
	ui.wave_offset:Icon("\u{f337}")
	ui.wave_length = g_wave:Slider("di_wave_length", 40, 180, 100, "%d%%")
	ui.wave_length:Icon("\u{f065}")
	ui.hide_idle = g_disp:Switch("di_hide_idle", true, "\u{f070}")

	ui.blur = g_disp:Switch("di_blur", true, "\u{f042}")
	local g_look = ui.blur:Gear("di_gear_look")
	ui.scale = g_look:Slider("di_scale", 70, 180, 100, "%d%%")
	ui.scale:Icon("\u{f065}")
	ui.pos_x = g_look:Slider("di_pos_x", 0, 100, type(storage.island_x_pct) == "number" and math.floor(storage.island_x_pct + 0.5) or 50, "%d%%")
	ui.pos_x:Icon("\u{f337}")
	ui.pos_y = g_look:Slider("di_pos_y", 0, 600, type(storage.island_y_px) == "number" and math.floor(storage.island_y_px + 0.5) or 12, "%d px")
	ui.pos_y:Icon("\u{f338}")
	ui.opacity = g_look:Slider("di_opacity", 40, 100, 94, "%d%%")
	ui.opacity:Icon("\u{f043}")
	ui.idle_opacity = g_look:Slider("di_idle_opacity", 25, 100, 72, "%d%%")
	ui.idle_opacity:Icon("\u{f06e}")
	ui.idle_opacity:ToolTip("di_idle_opacity_tip")
	ui.poll_interval = g_look:Slider("di_poll_interval", 0.2, 2.0, 0.4, "%.1f s")
	ui.poll_interval:Icon("\u{f021}")
	ui.reset_pos_btn = g_look:Button("di_reset_pos_btn", reset_positions)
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
	local sep = lyr and ui.lyrics_separate:Get()
	local custom_pos = sep and ui.lyrics_place:Get() == 2
	ui.port:Disabled(not on)
	ui.reconnect_btn:Disabled(not on)
	ui.bind_toggle:Disabled(not on)
	ui.bind_next:Disabled(not on)
	ui.bind_prev:Disabled(not on)
	ui.bind_expand:Disabled(not on)
	ui.display_mode:Disabled(not on)
	ui.lyrics:Disabled(not on)
	ui.lyrics_separate:Disabled(not lyr)
	ui.lyrics_mode:Disabled(not sep)
	ui.lyrics_align:Disabled(not sep)
	ui.lyrics_font_size:Disabled(not sep)
	ui.lyrics_auto_width:Disabled(not sep)
	ui.lyrics_karaoke:Disabled(not sep)
	ui.lyrics_reload_btn:Disabled(not lyr)
	ui.lyrics_place:Disabled(not sep)
	ui.lyrics_x:Visible(custom_pos)
	ui.lyrics_y:Visible(custom_pos)
	ui.lyrics_x:Disabled(not custom_pos)
	ui.lyrics_y:Disabled(not custom_pos)
	local sub_mode = ui.lyrics_mode:Get() == 1
	ui.lyrics_lines:Visible(not sub_mode)
	ui.lyrics_lines:Disabled(not sep)
	ui.lyrics_width:Disabled(not sep)
	ui.lyrics_compact:Disabled(not lyr)
	ui.lyrics_offset:Disabled(not lyr)
	ui.lyric_width:Visible(lyr and ui.lyrics_compact:Get())
	ui.lyric_width:Disabled(not on)
	ui.cover_art:Disabled(not on)
	ui.cover_accent:Disabled(not on)
	ui.accent_color:Disabled(not on)
	ui.show_clock:Disabled(not on)
	local wave_on = on and ui.audio_wave:Get()
	local wave_col_mode = ui.wave_color_mode:Get()
	local wave_style = ui.wave_style:Get()
	ui.audio_wave:Disabled(not on)
	ui.wave_custom_color:Visible(wave_col_mode == 1 or wave_col_mode == 2)
	ui.wave_custom_color:Disabled(not wave_on)
	ui.wave_style:Disabled(not wave_on)
	ui.wave_color_mode:Disabled(not wave_on)
	ui.wave_pulse:Disabled(not wave_on)
	ui.wave_on_lyrics:Disabled(not wave_on)
	ui.wave_intensity:Disabled(not wave_on)
	ui.wave_opacity:Disabled(not wave_on)
	ui.wave_speed:Disabled(not wave_on)
	ui.wave_count:Disabled(not wave_on)
	ui.wave_thickness:Disabled(not wave_on)
	ui.wave_offset:Disabled(not wave_on)
	ui.wave_length:Visible(wave_style == 0 or wave_style == 2 or wave_style == 5)
	ui.wave_length:Disabled(not wave_on)
	ui.hide_idle:Disabled(not on)
	ui.blur:Disabled(not on)
	ui.scale:Disabled(not on)
	ui.pos_x:Disabled(not on)
	ui.pos_y:Disabled(not on)
	ui.opacity:Disabled(not on)
	ui.idle_opacity:Disabled(not on)
	ui.poll_interval:Disabled(not on)
	ui.reset_pos_btn:Disabled(not on)
	ui.debug:Disabled(not on)
	if not on then
		state.conn_state = "off"
		bridge.update_status_label()
	end
end

ui.enable:SetCallback(refresh_disabled, true)
ui.audio_wave:SetCallback(refresh_disabled)
ui.wave_style:SetCallback(refresh_disabled)
ui.wave_color_mode:SetCallback(refresh_disabled)
ui.lyrics_separate:SetCallback(refresh_disabled)
ui.lyrics_mode:SetCallback(refresh_disabled)
ui.lyrics_compact:SetCallback(refresh_disabled)
ui.lyrics_place:SetCallback(function()
	storage.lyrics_custom = ui.lyrics_place:Get() == 2
	refresh_disabled()
end)
ui.pos_x:SetCallback(function()
	storage.island_x_pct = ui.pos_x:Get()
end)
ui.pos_y:SetCallback(function()
	storage.island_y_px = ui.pos_y:Get()
end)
ui.lyrics_x:SetCallback(function()
	storage.lyrics_x_pct = ui.lyrics_x:Get()
end)
ui.lyrics_y:SetCallback(function()
	storage.lyrics_y_px = ui.lyrics_y:Get()
end)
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
		state.cover_retry_at = 0
		bridge.update_cover(state.track)
	else
		bridge.set_cover_handle(nil)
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
		assets.svg[name] = Render.LoadSvgString(svg, Vec2(48, 48), "di_svg_v4_" .. name)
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

	local fade_e = util.ease_out_cubic(state.cover_fade_t)
	local cur_h = ui.cover_art:Get() and state.cover_handle or nil
	local prev_h = ui.cover_art:Get() and state.prev_cover_handle or nil

	if prev_h and fade_e < 1 then
		Render.Image(prev_h, pa, sz, Color(255, 255, 255, renderer.a(255 * (1 - fade_e), alpha_mul)), rounding, K.ROUND_ALL)
	end

	if cur_h then
		local cover_a = (prev_h and fade_e < 1) and (255 * fade_e) or 255
		Render.Image(cur_h, pa, sz, Color(255, 255, 255, renderer.a(cover_a, alpha_mul)), rounding, K.ROUND_ALL)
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
	local band_map = { 1, 3, 5, 7 }
	local use_audio = playing and state.audio_ok and ui.audio_wave:Get()
	for i = 1, 4 do
		local target
		if use_audio then
			target = 0.16 + 0.84 * anim.bands[band_map[i]]
		elseif playing then
			target = 0.28 + 0.72 * (0.5 + 0.5 * math.sin(state.eq_phase * speeds[i] + offsets[i]))
		else
			target = 0.16
		end
		anim.eq[i] = util.smooth(anim.eq[i], target, use_audio and 22 or K.EQ_SPEED, anim.dt)
		local bh = math.max(bar_w, total_h * anim.eq[i])
		local bx = x + (i - 1) * (bar_w + gap)
		local by = cy - bh / 2
		Render.FilledRect(Vec2(bx, by), Vec2(bx + bar_w, by + bh), Color(ar, ag, ab, renderer.a(245, alpha_mul)), bar_w / 2, K.ROUND_ALL)
	end
end

function renderer.rounded_rect_point(x, y, w, h, r, s)
	local rc = util.clamp(r, 0, math.min(w, h) / 2)
	local straight_h = math.max(0, w - 2 * rc)
	local straight_v = math.max(0, h - 2 * rc)
	local arc = math.pi * rc * 0.5
	local perim = 2 * straight_h + 2 * straight_v + 4 * arc
	if perim <= 0 then return x, y, 0, -1 end
	local d = s % perim
	if d < 0 then d = d + perim end

	if d < straight_h then
		return x + rc + d, y, 0, -1
	end
	d = d - straight_h

	if d < arc then
		local ang = -math.pi * 0.5 + (d / arc) * (math.pi * 0.5)
		local ca, sa = math.cos(ang), math.sin(ang)
		return x + w - rc + ca * rc, y + rc + sa * rc, ca, sa
	end
	d = d - arc

	if d < straight_v then
		return x + w, y + rc + d, 1, 0
	end
	d = d - straight_v

	if d < arc then
		local ang = (d / arc) * (math.pi * 0.5)
		local ca, sa = math.cos(ang), math.sin(ang)
		return x + w - rc + ca * rc, y + h - rc + sa * rc, ca, sa
	end
	d = d - arc

	if d < straight_h then
		return x + w - rc - d, y + h, 0, 1
	end
	d = d - straight_h

	if d < arc then
		local ang = math.pi * 0.5 + (d / arc) * (math.pi * 0.5)
		local ca, sa = math.cos(ang), math.sin(ang)
		return x + rc + ca * rc, y + h - rc + sa * rc, ca, sa
	end
	d = d - arc

	if d < straight_v then
		return x, y + h - rc - d, -1, 0
	end
	d = d - straight_v

	local ang = math.pi + (arc > 0 and (d / arc) * (math.pi * 0.5) or 0)
	local ca, sa = math.cos(ang), math.sin(ang)
	return x + rc + ca * rc, y + rc + sa * rc, ca, sa
end

function renderer.wave_color(mode, ar, ag, ab, idx, total, phase, bass)
	if mode == 1 then
		return util.color_to_rgb(ui.wave_custom_color:Get())
	elseif mode == 2 then
		if idx % 2 == 0 then
			return util.color_to_rgb(ui.wave_custom_color:Get())
		end
		return ar, ag, ab
	elseif mode == 3 then
		return util.hsv_to_rgb(phase * 0.14 + (idx - 1) / math.max(1, total), 0.78, 1.0)
	elseif mode == 4 then
		local t = util.clamp((bass - 0.15) * 1.15, 0, 1)
		local r = math.floor(ar + (255 - ar) * t + 0.5)
		local g = math.floor(ag + (255 - ag) * t + 0.5)
		local b = math.floor(ab + (255 - ab) * t + 0.5)
		return r, g, b
	end
	return ar, ag, ab
end

renderer.perim_cache = {}
renderer.perim_cache_order = {}

function renderer.get_perim_shape(w, h, r)
	local key = string.format("%d:%d:%d", math.floor(w + 0.5), math.floor(h + 0.5), math.floor(r + 0.5))
	local cached = renderer.perim_cache[key]
	if cached then return cached end

	local rc = util.clamp(r, 0, math.min(w, h) / 2)
	local straight_h = math.max(0, w - 2 * rc)
	local straight_v = math.max(0, h - 2 * rc)
	local h_steps = util.clamp(math.floor(straight_h / 18 + 0.5), 2, 20)
	local v_steps = util.clamp(math.floor(straight_v / 18 + 0.5), 1, 8)
	local arc_steps = rc > 1 and 14 or 1

	local pts = {}
	local function push(bx, by, nx, ny)
		pts[#pts + 1] = { bx = bx, by = by, nx = nx, ny = ny, t = 0 }
	end

	for i = 0, h_steps - 1 do
		push(rc + (straight_h * i) / h_steps, 0, 0, -1)
	end
	for i = 0, arc_steps - 1 do
		local ang = -math.pi * 0.5 + (i / arc_steps) * (math.pi * 0.5)
		local ca, sa = math.cos(ang), math.sin(ang)
		push(w - rc + ca * rc, rc + sa * rc, ca, sa)
	end
	for i = 0, v_steps - 1 do
		push(w, rc + (straight_v * i) / v_steps, 1, 0)
	end
	for i = 0, arc_steps - 1 do
		local ang = (i / arc_steps) * (math.pi * 0.5)
		local ca, sa = math.cos(ang), math.sin(ang)
		push(w - rc + ca * rc, h - rc + sa * rc, ca, sa)
	end
	for i = 0, h_steps - 1 do
		push(w - rc - (straight_h * i) / h_steps, h, 0, 1)
	end
	for i = 0, arc_steps - 1 do
		local ang = math.pi * 0.5 + (i / arc_steps) * (math.pi * 0.5)
		local ca, sa = math.cos(ang), math.sin(ang)
		push(rc + ca * rc, h - rc + sa * rc, ca, sa)
	end
	for i = 0, v_steps - 1 do
		push(0, h - rc - (straight_v * i) / v_steps, -1, 0)
	end
	for i = 0, arc_steps - 1 do
		local ang = math.pi + (i / arc_steps) * (math.pi * 0.5)
		local ca, sa = math.cos(ang), math.sin(ang)
		push(rc + ca * rc, rc + sa * rc, ca, sa)
	end

	local count = #pts
	for i = 1, count do
		pts[i].t = (i - 1) / math.max(1, count)
	end

	if #renderer.perim_cache_order >= 24 then
		local oldest = table.remove(renderer.perim_cache_order, 1)
		renderer.perim_cache[oldest] = nil
	end
	renderer.perim_cache[key] = pts
	renderer.perim_cache_order[#renderer.perim_cache_order + 1] = key
	return pts
end

function renderer.smooth_band_value(t, shift)
	local b_pos = (t * 8 + shift) % 8
	if b_pos < 0 then b_pos = b_pos + 8 end
	local i1 = math.floor(b_pos) + 1
	local i2 = (i1 % 8) + 1
	local f = b_pos - math.floor(b_pos)
	local sf = (1 - math.cos(f * math.pi)) * 0.5
	local v1 = anim.bands[i1] or 0
	local v2 = anim.bands[i2] or 0
	return v1 * (1 - sf) + v2 * sf
end

function renderer.draw_quad(p1, p2, p3, p4, col)
	Render.FilledTriangle({ p1, p2, p3 }, col)
	Render.FilledTriangle({ p1, p3, p4 }, col)
end

function renderer.draw_colored_ribbon(xs, ys, nxs, nys, half_ws, colors, closed)
	local count = #xs
	local segs = closed and count or (count - 1)
	if segs < 1 then return end
	for i = 1, segs do
		local j = (i % count) + 1
		local col = colors[i]
		if col and col.a > 2 then
			local hi = half_ws[i]
			local hj = half_ws[j]
			local nxi, nyi = nxs[i], nys[i]
			local nxj, nyj = nxs[j], nys[j]
			renderer.draw_quad(
				Vec2(xs[i] - nxi * hi, ys[i] - nyi * hi),
				Vec2(xs[i] + nxi * hi, ys[i] + nyi * hi),
				Vec2(xs[j] + nxj * hj, ys[j] + nyj * hj),
				Vec2(xs[j] - nxj * hj, ys[j] - nyj * hj),
				col
			)
		end
	end
end

function renderer.draw_kick_rings(px, py, pw, ph, radius, scale, alpha_mul, ar, ag, ab, col_mode)
	if #state.wave_rings == 0 then return end
	local op = ui.wave_opacity:Get() / 100
	local base_gap = ui.wave_offset:Get() * scale
	local thick = ui.wave_thickness:Get() * scale
	for i = 1, #state.wave_rings do
		local ring = state.wave_rings[i]
		local p = util.ease_out_cubic(ring.t)
		local exp = base_gap + p * (24 * scale * ring.pow)
		local fade = (1 - ring.t) * (1 - ring.t)
		local a = renderer.a(195 * fade * ring.pow, alpha_mul * op)
		if a > 3 then
			local rr, rg, rb = renderer.wave_color(col_mode, ar, ag, ab, i, 3, state.wave_phase, ring.pow)
			local r_exp = radius + exp
			local pa = Vec2(px - exp, py - exp)
			local pb = Vec2(px + pw + exp, py + ph + exp)
			local a_glow = math.floor(a * 0.22 + 0.5)
			if a_glow > 2 then
				Render.Rect(pa, pb, Color(rr, rg, rb, a_glow), r_exp, K.ROUND_ALL, math.max(1.5, thick * 2.4 * (1 - 0.3 * p)))
			end
			Render.Rect(pa, pb, Color(rr, rg, rb, a), r_exp, K.ROUND_ALL, math.max(1, thick * (0.95 - 0.4 * p)))
		end
	end
end

function renderer.draw_audio_waves(px, py, pw, ph, radius, scale, alpha_mul, ar, ag, ab, is_lyrics)
	if not ui.audio_wave:Get() or not (state.track and state.track.is_playing) then return end
	if is_lyrics and not ui.wave_on_lyrics:Get() then return end
	local intensity = ui.wave_intensity:Get() / 100
	local op = ui.wave_opacity:Get() / 100
	if is_lyrics then op = op * 0.72 end
	local bass = util.clamp(anim.bass * intensity, 0, 1.6)
	local energy = util.clamp(anim.energy * intensity, 0, 1.4)
	local style = ui.wave_style:Get()
	local col_mode = ui.wave_color_mode:Get()
	local base_thick = ui.wave_thickness:Get() * scale
	local gap_out = ui.wave_offset:Get() * scale
	local len_mul = ui.wave_length:Get() / 100
	local count = util.clamp(ui.wave_count:Get(), 2, 8)

	local base_vis = alpha_mul * op * (0.28 + 0.72 * util.clamp(energy + bass * 0.6, 0, 1))
	if base_vis < 0.03 then return end

	if ui.wave_pulse:Get() or style == 4 or style == 5 then
		renderer.draw_kick_rings(px, py, pw, ph, radius, scale, alpha_mul * (is_lyrics and 0.65 or 1), ar, ag, ab, col_mode)
	end

	local draw_orbit = (style == 0 or style == 2 or style == 5)
	local draw_bars = (style == 1 or style == 2 or style == 5) and not is_lyrics
	local draw_perim = (style == 3)
	local draw_halo = (style == 4)

	if draw_halo then
		local pulse = math.min(1, bass)
		local r1, g1, b1 = renderer.wave_color(col_mode, ar, ag, ab, 1, 3, state.wave_phase, bass)
		local exp1 = gap_out + pulse * 3.5 * scale
		local a1 = renderer.a(175 + pulse * 70, base_vis)
		if a1 > 2 then
			Render.Rect(Vec2(px - exp1, py - exp1), Vec2(px + pw + exp1, py + ph + exp1), Color(r1, g1, b1, a1), radius + exp1, K.ROUND_ALL, math.max(1.2, base_thick * (0.95 + pulse * 0.45)))
		end
		local exp2 = gap_out + (4.5 + pulse * 5.5) * scale
		local a2 = renderer.a(58 + pulse * 55, base_vis)
		if a2 > 2 then
			Render.Rect(Vec2(px - exp2, py - exp2), Vec2(px + pw + exp2, py + ph + exp2), Color(r1, g1, b1, a2), radius + exp2, K.ROUND_ALL, math.max(1.8, base_thick * 1.9))
		end
		local exp3 = gap_out + (9.5 + pulse * 9.0) * scale
		local a3 = renderer.a(26 + pulse * 30, base_vis)
		if a3 > 2 then
			Render.Rect(Vec2(px - exp3, py - exp3), Vec2(px + pw + exp3, py + ph + exp3), Color(r1, g1, b1, a3), radius + exp3, K.ROUND_ALL, math.max(2.4, base_thick * 3.2))
		end
	end

	if draw_perim then
		local shape = renderer.get_perim_shape(pw, ph, radius)
		local n = #shape
		if n >= 8 then
			local layers = is_lyrics and math.min(count, 2) or util.clamp(count, 2, 4)
			for l = 1, layers do
				local dir = (l % 2 == 0) and -1 or 1
				local freq = 4 + (l - 1) * 2
				local phase = state.wave_phase * (2.6 + l * 0.45) * dir + l * 1.2
				local band_shift = (l - 1) * 1.75
				local layer_gap = gap_out + (l - 1) * (5.2 + bass * 2.2) * scale
				local layer_a = math.max(0.28, 1.0 - (l - 1) * 0.22)
				local layer_t = math.max(0.58, 1.0 - (l - 1) * 0.12)
				local layer_amp = (4.2 - (l - 1) * 0.55) * intensity * scale
				local layer_vis = base_vis * layer_a
				local r_use, g_use, b_use = renderer.wave_color(col_mode, ar, ag, ab, l, layers, state.wave_phase, bass)

				local raw_disp = {}
				for i = 1, n do
					local pt = shape[i]
					local bv = renderer.smooth_band_value(pt.t, band_shift)
					local ripple = math.sin(pt.t * math.pi * 2 * freq + phase) * 0.5 + 0.5
					raw_disp[i] = layer_gap + (bv * layer_amp * (0.45 + 0.55 * ripple) + bass * (1.8 - (l - 1) * 0.2) * intensity * scale)
				end

				local xs, ys, nxs, nys, half_core, half_glow, core_cols, glow_cols = {}, {}, {}, {}, {}, {}, {}, {}
				local hc = math.max(0.55, base_thick * layer_t * 0.48 * (0.85 + math.min(1, bass) * 0.28))
				local hg = hc * 2.5
				for i = 1, n do
					local prev_i = i == 1 and n or (i - 1)
					local next_i = i == n and 1 or (i + 1)
					local d = raw_disp[prev_i] * 0.25 + raw_disp[i] * 0.5 + raw_disp[next_i] * 0.25
					local pt = shape[i]
					xs[i] = px + pt.bx + pt.nx * d
					ys[i] = py + pt.by + pt.ny * d
					nxs[i] = pt.nx
					nys[i] = pt.ny
					half_core[i] = hc
					half_glow[i] = hg

					local bv = renderer.smooth_band_value(pt.t, band_shift)
					local rr, rg, rb = r_use, g_use, b_use
					if col_mode == 3 or col_mode == 4 then
						rr, rg, rb = renderer.wave_color(col_mode, ar, ag, ab, i + l * 16, n, state.wave_phase * dir, bv)
					end
					local a_core = renderer.a(140 + math.min(1, bv) * 100, layer_vis)
					local a_glow = math.floor(a_core * 0.16 + 0.5)
					core_cols[i] = Color(rr, rg, rb, a_core)
					glow_cols[i] = Color(rr, rg, rb, a_glow)
				end

				renderer.draw_colored_ribbon(xs, ys, nxs, nys, half_glow, glow_cols, true)
				renderer.draw_colored_ribbon(xs, ys, nxs, nys, half_core, core_cols, true)
			end
		end
	end

	if draw_orbit then
		local straight_h = math.max(0, pw - 2 * radius)
		local straight_v = math.max(0, ph - 2 * radius)
		local perim = 2 * straight_h + 2 * straight_v + 2 * math.pi * radius
		if perim > 20 then
			local seg_count = is_lyrics and math.min(count, 4) or count
			local ribbon_len = math.min(perim / math.max(1.35, seg_count * 0.85), (52 + bass * 42) * len_mul * scale)
			local steps = 16
			local step_ds = ribbon_len / steps
			local half_core_base = base_thick * 0.52 * (0.85 + math.min(1.0, bass) * 0.55)

			for ri = 1, seg_count do
				local band_v = anim.bands[((ri - 1) * 2) % 8 + 1] or bass
				local start_s = state.wave_phase * (42 + (ri % 2) * 14) + ((ri - 1) / seg_count) * perim
				local out_d = gap_out + (bass * 5.0 + band_v * 2.5 * intensity) * scale
				local rr, rg, rb = renderer.wave_color(col_mode, ar, ag, ab, ri, seg_count, state.wave_phase, band_v)

				local xs, ys, nxs, nys, half_core, half_glow, core_cols, glow_cols = {}, {}, {}, {}, {}, {}, {}, {}
				for st = 0, steps do
					local idx = st + 1
					local t = st / steps
					local env = math.sin(t * math.pi)
					local swell = out_d * (0.72 + 0.28 * env)
					local bx, by, nx, ny = renderer.rounded_rect_point(px, py, pw, ph, radius, start_s + st * step_ds)
					xs[idx] = bx + nx * swell
					ys[idx] = by + ny * swell
					nxs[idx] = nx
					nys[idx] = ny
					local hw = half_core_base * (0.2 + 0.8 * env)
					half_core[idx] = hw
					half_glow[idx] = hw * 2.6
					local a_core = renderer.a(225 * env * (0.55 + 0.45 * math.min(1, bass)), base_vis)
					local a_glow = math.floor(a_core * 0.18 + 0.5)
					core_cols[idx] = Color(rr, rg, rb, a_core)
					glow_cols[idx] = Color(rr, rg, rb, a_glow)
				end
				renderer.draw_colored_ribbon(xs, ys, nxs, nys, half_glow, glow_cols, false)
				renderer.draw_colored_ribbon(xs, ys, nxs, nys, half_core, core_cols, false)
			end
		end
	end

	if draw_bars then
		local bar_count = util.clamp(count, 3, 8)
		local bar_w = math.max(2, math.floor(base_thick * 1.25 + 0.5))
		local gap = math.max(2, math.floor(3.0 * scale + 0.5))
		local total_w = bar_count * bar_w + (bar_count - 1) * gap
		local cy = py + ph / 2
		local max_h = math.max(12 * scale, ph * 0.62)
		local out_x = gap_out + (2 + bass * 3.5) * scale
		local glow_pad = math.max(1.5, bar_w * 0.7)

		for side = -1, 1, 2 do
			for i = 1, bar_count do
				local b_idx = side == -1 and (bar_count - i + 1) or i
				local bv = util.clamp(renderer.smooth_band_value((b_idx - 1) / math.max(1, bar_count), 0) * intensity, 0, 1.2)
				local bh = math.max(bar_w, (4 * scale) + bv * (max_h - 4 * scale))
				local bx
				if side == -1 then
					bx = px - out_x - total_w + (i - 1) * (bar_w + gap)
				else
					bx = px + pw + out_x + (i - 1) * (bar_w + gap)
				end
				local by = cy - bh / 2
				local rr, rg, rb = renderer.wave_color(col_mode, ar, ag, ab, b_idx, bar_count, state.wave_phase, bv)
				local a_bar = renderer.a(225 * (0.35 + 0.65 * math.min(1, bv)), base_vis)
				if a_bar > 4 then
					local a_glow = math.floor(a_bar * 0.18 + 0.5)
					if a_glow > 2 then
						Render.FilledRect(Vec2(bx - glow_pad, by - glow_pad), Vec2(bx + bar_w + glow_pad, by + bh + glow_pad), Color(rr, rg, rb, a_glow), (bar_w + glow_pad * 2) / 2, K.ROUND_ALL)
					end
					Render.FilledRect(Vec2(bx, by), Vec2(bx + bar_w, by + bh), Color(rr, rg, rb, a_bar), bar_w / 2, K.ROUND_ALL)
				end
			end
		end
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
	return state.manual_expanded or state.hover_island or state.seeking or state.drag_target == "island"
end

function renderer.draw_glass_card(pa, pb, radius, alpha_mul, ar, ag, ab, highlight_rim)
	local focus_op = ui.idle_opacity:Get() + (ui.opacity:Get() - ui.idle_opacity:Get()) * anim.focus
	local bg_alpha = (focus_op / 100) * 244 * alpha_mul
	local blur_on = ui.blur:Get()
	if blur_on then
		Render.Blur(pa, pb, alpha_mul * 0.9, alpha_mul, radius, K.ROUND_ALL)
	end
	local tint = blur_on and 0.08 or 0.05
	local bg_r = math.floor(K.BASE_BG_R + (ar - K.BASE_BG_R) * tint + 0.5)
	local bg_g = math.floor(K.BASE_BG_G + (ag - K.BASE_BG_G) * tint + 0.5)
	local bg_b = math.floor(K.BASE_BG_B + (ab - K.BASE_BG_B) * tint + 0.5)
	Render.FilledRect(pa, pb, Color(bg_r, bg_g, bg_b, util.clamp(math.floor(bg_alpha + 0.5), 0, 255)), radius, K.ROUND_ALL)
	local rim_a = blur_on and 42 or 28
	local rim_col = highlight_rim and Color(ar, ag, ab, renderer.a(160, alpha_mul)) or Color(255, 255, 255, renderer.a(rim_a, alpha_mul))
	Render.Rect(pa, pb, rim_col, radius, K.ROUND_ALL, 1)
end

function renderer.draw_volume_strip(x, cy, w, scale, alpha_mul, ar, ag, ab)
	local icon_s = 14 * scale
	local icon_h = (state.muted or state.volume == 0) and assets.svg.mute or assets.svg.vol
	if icon_h and icon_h > 0 then
		Render.Image(icon_h, Vec2(x, cy - icon_s / 2), Vec2(icon_s, icon_s), Color(ar, ag, ab, renderer.a(245, alpha_mul)))
	end
	local pct_text = string.format("%d%%", math.floor(util.clamp(state.muted and 0 or state.volume, 0, 100) + 0.5))
	local fs = K.FONT_CLOCK * scale
	local sz_max = Render.TextSize(assets.font_bold, fs, "100%")
	local sz_cur = Render.TextSize(assets.font_bold, fs, pct_text)
	Render.Text(assets.font_bold, fs, pct_text, Vec2(x + w - sz_cur.x, cy - sz_max.y / 2), Color(244, 244, 248, renderer.a(245, alpha_mul)))

	local gap = 9 * scale
	local bar_x = x + icon_s + gap
	local bar_w = math.max(36, w - icon_s - sz_max.x - gap * 2)
	local bar_h = 4 * scale
	Render.FilledRect(Vec2(bar_x, cy - bar_h / 2), Vec2(bar_x + bar_w, cy + bar_h / 2), Color(255, 255, 255, renderer.a(44, alpha_mul)), bar_h / 2, K.ROUND_ALL)
	local fill = util.clamp(anim.vol_fill / 100, 0, 1)
	if fill > 0.01 then
		local fw = math.max(bar_h, bar_w * fill)
		Render.FilledRect(Vec2(bar_x, cy - bar_h / 2), Vec2(bar_x + fw, cy + bar_h / 2), Color(ar, ag, ab, renderer.a(250, alpha_mul)), bar_h / 2, K.ROUND_ALL)
	end
end

function renderer.draw_compact(px, py, pw, ph, scale, alpha_mul, ar, ag, ab, top_text, sub_text, is_hint, mx, my)
	local cy = py + ph / 2
	if anim.vol_alpha > 0.02 then
		local pad_v = 12 * scale
		renderer.draw_volume_strip(px + pad_v, cy, pw - pad_v * 2, scale, alpha_mul * anim.vol_alpha, ar, ag, ab)
	end
	local content_a = alpha_mul * (1 - anim.vol_alpha)
	if content_a < 0.02 then return end

	local pad_l = K.COMPACT_PAD_L * scale
	local pad_r = K.COMPACT_PAD_R * scale
	local gap = K.COMPACT_GAP * scale
	local cover_s = K.COMPACT_COVER * scale
	renderer.draw_cover(px + pad_l, cy - cover_s / 2, cover_s, 7 * scale, content_a, ar, ag, ab)

	local eq_w = renderer.get_eq_width(scale)
	local eq_x = px + pw - pad_r - eq_w
	renderer.draw_eq(eq_x, cy, 16 * scale, scale, state.track and state.track.is_playing or false, content_a, ar, ag, ab)

	local right_edge = eq_x - gap
	if ui.show_clock:Get() then
		local clk = util.clock_string()
		local fs_c = K.FONT_CLOCK * scale
		local sz_c = Render.TextSize(assets.font_norm, fs_c, clk)
		local sz_h = Render.TextSize(assets.font_norm, fs_c, "00:00").y
		local clk_x = right_edge - sz_c.x
		Render.Text(assets.font_norm, fs_c, clk, Vec2(clk_x, cy - sz_h / 2), Color(168, 174, 184, renderer.a(230, content_a)))
		local div_x = clk_x - gap
		Render.FilledRect(Vec2(div_x, cy - 7 * scale), Vec2(div_x + 1, cy + 7 * scale), Color(255, 255, 255, renderer.a(46, content_a)))
		right_edge = div_x - gap
	end

	if ui.display_mode:Get() == 1 and state.track ~= nil then
		local side_s = 20 * scale
		local play_s = 22 * scale
		local btn_gap = 2 * scale
		local ctrl_w = side_s * 2 + play_s + btn_gap * 2
		local ctrl_x = right_edge - ctrl_w
		local can_hit = anim.vol_alpha < 0.5 and not Input.IsInputCaptured()
		local btns = {
			{ kind = "prev", svg = "prev", cx = ctrl_x + side_s / 2, s = side_s, icon = 12 * scale },
			{ kind = "toggle", svg = state.track.is_playing and "pause" or "play", cx = ctrl_x + side_s + btn_gap + play_s / 2, s = play_s, icon = 13 * scale },
			{ kind = "next", svg = "next", cx = ctrl_x + side_s + btn_gap + play_s + btn_gap + side_s / 2, s = side_s, icon = 12 * scale },
		}
		for i = 1, 3 do
			local b = btns[i]
			local hov = can_hit and renderer.register_hit(b.kind, b.cx - b.s / 2, cy - b.s / 2, b.s, b.s, mx, my) or false
			if hov then
				Render.FilledCircle(Vec2(b.cx, cy), b.s / 2, Color(255, 255, 255, renderer.a(34, content_a)))
			elseif b.kind == "toggle" then
				Render.FilledCircle(Vec2(b.cx, cy), b.s / 2, Color(255, 255, 255, renderer.a(18, content_a)))
			end
			local h = assets.svg[b.svg]
			if h and h > 0 then
				Render.Image(h, Vec2(b.cx - b.icon / 2, cy - b.icon / 2), Vec2(b.icon, b.icon), Color(255, 255, 255, renderer.a(hov and 255 or 225, content_a)))
			end
		end
		right_edge = ctrl_x - gap
	end

	local text_x = px + pad_l + cover_s + gap
	local max_tw = right_edge - text_x
	if max_tw > 14 then
		Render.PushClip(Vec2(text_x, py), Vec2(text_x + max_tw, py + ph), true)
		if sub_text and sub_text ~= "" and not is_hint then
			local fs_t = K.FONT_LYRIC_COMPACT * scale
			local fs_a = K.FONT_TIME * scale
			local h_t = Render.TextSize(assets.font_bold, fs_t, "Ag").y
			local h_a = Render.TextSize(assets.font_norm, fs_a, "Ag").y
			local top_y = cy - (h_t + 2 * scale + h_a) / 2
			renderer.draw_marquee_text(state.marquee_toast_title, assets.font_bold, fs_t, top_text, text_x, top_y, max_tw, Color(250, 250, 255, renderer.a(255, content_a)), anim.dt)
			renderer.draw_marquee_text(state.marquee_toast_artist, assets.font_norm, fs_a, sub_text, text_x, top_y + h_t + 2 * scale, max_tw, Color(168, 174, 184, renderer.a(235, content_a)), anim.dt)
		else
			local fs = K.FONT_LYRIC_COMPACT * scale
			local th = Render.TextSize(assets.font_bold, fs, "Ag").y
			local col = is_hint and Color(165, 170, 178, renderer.a(235, content_a)) or Color(244, 244, 248, renderer.a(250, content_a))
			renderer.draw_marquee_text(state.marquee_compact, assets.font_bold, fs, top_text, text_x, cy - th / 2, max_tw, col, anim.dt)
		end
		Render.PopClip()
	end
end

function renderer.draw_expanded(px, py, pw, ph, scale, alpha_mul, ar, ag, ab, mx, my)
	local pad = K.EXPANDED_PAD * scale
	local cover_s = K.EXPANDED_COVER * scale
	local hdr_cy = py + pad + cover_s / 2
	local tr = state.track

	renderer.draw_cover(px + pad, py + pad, cover_s, K.EXPANDED_COVER_R * scale, alpha_mul, ar, ag, ab)

	local eq_w = renderer.get_eq_width(scale)
	local eq_x = px + pw - pad - eq_w
	local lyr_btn_s = K.EXPANDED_LYR_BTN * scale
	local lyr_btn_x = eq_x - K.EXPANDED_HDR_GAP * scale - lyr_btn_s
	local lyr_btn_y = hdr_cy - lyr_btn_s / 2
	local has_lyric_toggle = ui.lyrics:Get() and ui.lyrics_separate:Get()

	renderer.draw_eq(eq_x, hdr_cy, 16 * scale, scale, tr and tr.is_playing or false, alpha_mul, ar, ag, ab)

	if has_lyric_toggle then
		local hov_lyr = renderer.register_hit("lyrics", lyr_btn_x, lyr_btn_y, lyr_btn_s, lyr_btn_s, mx, my)
		if hov_lyr or state.lyrics_open then
			Render.FilledRect(
				Vec2(lyr_btn_x, lyr_btn_y),
				Vec2(lyr_btn_x + lyr_btn_s, lyr_btn_y + lyr_btn_s),
				Color(ar, ag, ab, renderer.a(hov_lyr and 54 or 28, alpha_mul)),
				7 * scale,
				K.ROUND_ALL
			)
		end
		local lyr_svg = assets.svg.lyrics
		if lyr_svg and lyr_svg > 0 then
			local icon_s = 13 * scale
			local off = (lyr_btn_s - icon_s) / 2
			local tint = state.lyrics_open and Color(ar, ag, ab, renderer.a(255, alpha_mul)) or Color(190, 195, 202, renderer.a(210, alpha_mul))
			Render.Image(lyr_svg, Vec2(lyr_btn_x + off, lyr_btn_y + off), Vec2(icon_s, icon_s), tint)
		end
	end

	local info_x = px + pad + cover_s + 12 * scale
	local info_right = (has_lyric_toggle and lyr_btn_x or eq_x) - K.EXPANDED_HDR_GAP * scale
	local info_w = math.max(30, info_right - info_x)

	local title = tr and tr.title or (state.conn_state == "offline" and L("di_offline_hint") or L("di_waiting_track"))
	local artist = tr and tr.artist or L("di_st_" .. (state.conn_state == "ok" and "idle" or state.conn_state))
	local sub_text = artist
	if ui.show_clock:Get() then
		sub_text = (artist ~= "" and (artist .. "  ·  ") or "") .. util.clock_string()
	end

	local fs_title = K.FONT_TITLE * scale
	local fs_sub = K.FONT_SUB * scale
	local h_title = Render.TextSize(assets.font_bold, fs_title, "Ag").y
	local h_sub = Render.TextSize(assets.font_norm, fs_sub, "Ag").y
	local stack_gap = 3 * scale
	local info_y = hdr_cy - (h_title + stack_gap + h_sub) / 2

	Render.PushClip(Vec2(info_x, py + pad), Vec2(info_x + info_w, py + pad + cover_s), true)
	renderer.draw_marquee_text(state.marquee_title, assets.font_bold, fs_title, title, info_x, info_y, info_w, Color(248, 248, 252, renderer.a(255, alpha_mul)), anim.dt)
	renderer.draw_marquee_text(state.marquee_artist, assets.font_norm, fs_sub, sub_text, info_x, info_y + h_title + stack_gap, info_w, Color(160, 165, 174, renderer.a(235, alpha_mul)), anim.dt)
	Render.PopClip()

	local bar_row_y = py + pad + cover_s + K.EXPANDED_GAP_BAR * scale
	local bar_cy = bar_row_y + (K.EXPANDED_BAR_ROW * scale) / 2
	local progress_ms = bridge.current_progress_ms()
	local duration_ms = tr and tr.duration_ms or 1
	local frac = tr and util.clamp(progress_ms / duration_ms, 0, 1) or 0

	local fs_time = K.FONT_TIME * scale
	local t_left = util.format_time(progress_ms)
	local t_right
	if not tr then
		t_right = "0:00"
	elseif state.show_remaining then
		t_right = "-" .. util.format_time(math.max(0, duration_ms - progress_ms))
	else
		t_right = util.format_time(duration_ms)
	end
	local sz_l = Render.TextSize(assets.font_norm, fs_time, "0:00")
	local sz_r = Render.TextSize(assets.font_norm, fs_time, state.show_remaining and "-0:00" or "0:00")
	local bar_gap = 9 * scale
	local bar_x = px + pad + sz_l.x + bar_gap
	local bar_w = math.max(40, pw - pad * 2 - sz_l.x - sz_r.x - bar_gap * 2)
	local bar_h = K.PROGRESS_H * scale

	Render.Text(assets.font_norm, fs_time, t_left, Vec2(px + pad, bar_cy - sz_l.y / 2), Color(160, 165, 174, renderer.a(225, alpha_mul)))
	local r_tx = px + pw - pad - sz_r.x
	local hov_time = tr and renderer.register_hit("time_mode", r_tx - 3 * scale, bar_cy - 8 * scale, sz_r.x + 6 * scale, 16 * scale, mx, my) or false
	Render.Text(assets.font_norm, fs_time, t_right, Vec2(r_tx, bar_cy - sz_r.y / 2), hov_time and Color(240, 242, 248, renderer.a(255, alpha_mul)) or Color(160, 165, 174, renderer.a(225, alpha_mul)))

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

	local btn_cy = bar_row_y + K.EXPANDED_BAR_ROW * scale + K.EXPANDED_GAP_CTRL * scale + (K.PLAY_BTN * scale) / 2
	local center_x = px + pw / 2
	local gap_btn = 18 * scale
	local side_s = K.CONTROL_BTN * scale
	local play_s = K.PLAY_BTN * scale

	local btn_a = alpha_mul * (1 - anim.vol_alpha)
	if btn_a > 0.02 then
		local can_hit = anim.vol_alpha < 0.5
		local btns = {
			{ kind = "prev", svg = "prev", cx = center_x - play_s / 2 - gap_btn - side_s / 2, s = side_s, icon = 18 * scale },
			{ kind = "toggle", svg = (tr and tr.is_playing) and "pause" or "play", cx = center_x, s = play_s, icon = 20 * scale },
			{ kind = "next", svg = "next", cx = center_x + play_s / 2 + gap_btn + side_s / 2, s = side_s, icon = 18 * scale },
		}
		for i = 1, 3 do
			local b = btns[i]
			local hov = can_hit and renderer.register_hit(b.kind, b.cx - b.s / 2, btn_cy - b.s / 2, b.s, b.s, mx, my) or false
			if hov then
				Render.FilledCircle(Vec2(b.cx, btn_cy), b.s / 2, Color(255, 255, 255, renderer.a(34, btn_a)))
			elseif b.kind == "toggle" then
				Render.FilledCircle(Vec2(b.cx, btn_cy), b.s / 2, Color(255, 255, 255, renderer.a(18, btn_a)))
			end
			local h = assets.svg[b.svg]
			if h and h > 0 then
				Render.Image(h, Vec2(b.cx - b.icon / 2, btn_cy - b.icon / 2), Vec2(b.icon, b.icon), Color(255, 255, 255, renderer.a(hov and 255 or 232, btn_a)))
			end
		end
	end

	if anim.vol_alpha > 0.02 then
		renderer.draw_volume_strip(px + pad, btn_cy, pw - pad * 2, scale, alpha_mul * anim.vol_alpha, ar, ag, ab)
	end
end

function renderer.draw_karaoke_lines(wrapped, panel_x, panel_w, text_top, line_h, fs, alpha_mul, progress, slide_px, align_left, left_x)
	local total_w = 0
	local widths = {}
	for i = 1, #wrapped do
		local w = Render.TextSize(assets.font_bold, fs, wrapped[i]).x
		widths[i] = w
		total_w = total_w + w
	end
	local filled_w = total_w * util.clamp(progress, 0, 1)
	local sz_h = Render.TextSize(assets.font_bold, fs, "Ag").y
	local acc = 0
	for i = 1, #wrapped do
		local wl = wrapped[i]
		local w = widths[i]
		local lx = align_left and left_x or (panel_x + (panel_w - w) / 2)
		local ly = text_top + (i - 1) * line_h + (line_h - sz_h) / 2 + slide_px
		Render.Text(assets.font_bold, fs, wl, Vec2(lx, ly), Color(235, 238, 246, renderer.a(116, alpha_mul)))
		local local_fill = util.clamp(filled_w - acc, 0, w)
		if local_fill > 1 then
			Render.PushClip(Vec2(lx, ly - 2), Vec2(lx + local_fill, ly + sz_h + 4), true)
			Render.Text(assets.font_bold, fs, wl, Vec2(lx, ly), Color(255, 255, 255, renderer.a(255, alpha_mul)))
			Render.PopClip()
		end
		acc = acc + w
	end
end

function renderer.draw_break_dots(cx, cy, scale, alpha_mul, ar, ag, ab)
	local t = state.eq_phase * 2.4
	local r_base = 3.2 * scale
	local gap = 11 * scale
	for i = -1, 1 do
		local phase = (t - (i + 1) * 0.45) % 3.0
		local pulse = 0.35 + 0.65 * math.max(0, math.sin(util.clamp(phase / 1.4, 0, 1) * math.pi))
		local dx = cx + i * gap
		local r = r_base * (0.78 + 0.34 * pulse)
		local a = renderer.a(95 + 160 * pulse, alpha_mul)
		Render.FilledCircle(Vec2(dx, cy), r, Color(ar, ag, ab, a))
	end
end

function renderer.snap_drag(raw_x, raw_y, w, h, screen, target)
	local x = raw_x
	local y = raw_y
	local snap_x = nil
	local snap_y = nil

	local cx = raw_x + w / 2
	local screen_cx = math.floor(screen.x / 2 + 0.5)
	local best_dx = K.SNAP_PX + 1
	if math.abs(cx - screen_cx) < best_dx then
		best_dx = math.abs(cx - screen_cx)
		x = screen_cx - w / 2
		snap_x = screen_cx
	end

	if target == "lyrics" and state.island_rect.w > 0 then
		local sib_cx = math.floor(state.island_rect.x + state.island_rect.w / 2 + 0.5)
		if math.abs(cx - sib_cx) < best_dx then
			best_dx = math.abs(cx - sib_cx)
			x = sib_cx - w / 2
			snap_x = sib_cx
		end
	elseif target == "island" and ui.lyrics:Get() and ui.lyrics_separate:Get() and state.lyrics_open and anim.lyr_alpha > 0.1 and state.lyrics_rect.w > 0 then
		local sib_cx = math.floor(state.lyrics_rect.x + state.lyrics_rect.w / 2 + 0.5)
		if math.abs(cx - sib_cx) < best_dx then
			best_dx = math.abs(cx - sib_cx)
			x = sib_cx - w / 2
			snap_x = sib_cx
		end
	end

	local cy = raw_y + h / 2
	local screen_cy = math.floor(screen.y / 2 + 0.5)
	if math.abs(cy - screen_cy) <= K.SNAP_PX then
		y = screen_cy - h / 2
		snap_y = screen_cy
	end

	x = math.floor(util.clamp(x, 6, math.max(6, screen.x - w - 6)) + 0.5)
	y = math.floor(util.clamp(y, 6, math.max(6, screen.y - h - 6)) + 0.5)
	return x, y, snap_x, snap_y
end

function renderer.draw_drag_guides(screen, ar, ag, ab, snap_x, snap_y)
	local mid_x = math.floor(screen.x / 2 + 0.5)
	local mid_y = math.floor(screen.y / 2 + 0.5)
	local v_col = (snap_x == mid_x) and Color(ar, ag, ab, 195) or Color(255, 255, 255, 44)
	local h_col = (snap_y == mid_y) and Color(ar, ag, ab, 195) or Color(255, 255, 255, 44)
	Render.Line(Vec2(mid_x, 0), Vec2(mid_x, screen.y), v_col, 1)
	Render.Line(Vec2(0, mid_y), Vec2(screen.x, mid_y), h_col, 1)
	if snap_x and snap_x ~= mid_x then
		Render.Line(Vec2(snap_x, 0), Vec2(snap_x, screen.y), Color(ar, ag, ab, 185), 1)
	end
end

function renderer.draw_lyrics_panel(island_px, island_py, island_pw, island_ph, screen, scale, ar, ag, ab, lines, active_idx, mx, my, pos_ms)
	state.lyric_hits = {}
	state.hover_lyrics = false
	state.hover_lyric_idx = nil
	state.hover_lyric_time = nil

	local ldata = state.lyrics_data
	local has_track = state.track ~= nil and state.track.is_playing
	local loading = state.track ~= nil and (not ldata or ldata.status == "loading")
	local has_lines = #lines > 0
	local master_show = ui.enable:Get() and ui.lyrics:Get() and ui.lyrics_separate:Get() and state.lyrics_open
	local want_show = master_show and (has_lines or loading) and (not ui.hide_idle:Get() or has_track or Menu.Opened() or state.drag_target == "lyrics")

	anim.lyr_alpha = util.smooth(anim.lyr_alpha, want_show and 1 or 0, K.ALPHA_SPEED, anim.dt)
	if anim.lyr_alpha < 0.02 then return end

	local alpha_mul = anim.lyr_alpha
	local sub_mode = ui.lyrics_mode:Get() == 1
	local align_left = ui.lyrics_align:Get() == 1
	local pad_x = (sub_mode and 16 or K.LYRICS_PANEL_PAD_X) * scale
	local pad_y = (sub_mode and 9 or K.LYRICS_PANEL_PAD_Y) * scale
	local active_gap = K.LYRICS_ACTIVE_GAP * scale
	local pill_pad_x = K.LYRICS_PILL_PAD_X * scale
	local max_panel_w = math.floor(util.clamp(math.max(ui.lyrics_width:Get() * scale, sub_mode and 200 * scale or island_pw), 220 * scale, screen.x - 16) + 0.5)

	local base_fs = ui.lyrics_font_size:Get() + 1
	local fs_active = base_fs * scale
	local fs_pair = math.max(9, base_fs - 2.5) * scale
	local fs_dim = math.max(9, base_fs - 2) * scale
	local fs_far = math.max(8.5, base_fs - 3) * scale
	local active_line_h = Render.TextSize(assets.font_bold, fs_active, "Ag").y + 4 * scale
	local pair_line_h = Render.TextSize(assets.font_norm, fs_pair, "Ag").y + 2 * scale
	local dim_sz_h = Render.TextSize(assets.font_norm, fs_dim, "Ag").y
	local dim_row_h = dim_sz_h + 6 * scale

	local is_break = false
	if has_lines and ldata and ldata.status == "synced" then
		if active_idx == 0 and lines[1].time > 2500 then
			is_break = true
		elseif active_idx >= 1 then
			local cur_entry = lines[active_idx]
			local main_c = util.split_lyric_pair(cur_entry.text)
			if main_c == "" then
				is_break = true
			elseif active_idx < #lines then
				local gap = lines[active_idx + 1].time - cur_entry.time
				if gap > 6000 and (pos_ms - cur_entry.time) > math.min(5000, gap * 0.55) and (lines[active_idx + 1].time - pos_ms) > 1500 then
					is_break = true
				end
			end
		end
	end

	local target_w = max_panel_w
	if ui.lyrics_auto_width:Get() and has_lines then
		local widest = 0
		if is_break then
			widest = 80 * scale
		elseif active_idx >= 1 and lines[active_idx] then
			local m_txt, s_txt = util.split_lyric_pair(lines[active_idx].text)
			if m_txt ~= "" then
				widest = math.max(widest, Render.TextSize(assets.font_bold, fs_active, m_txt).x)
			end
			if s_txt then
				widest = math.max(widest, Render.TextSize(assets.font_norm, fs_pair, s_txt).x)
			end
		end
		if not sub_mode and active_idx >= 1 then
			for off = -1, 1, 2 do
				local ne = lines[active_idx + off]
				if ne and ne.text ~= "" then
					local nm = util.split_lyric_pair(ne.text)
					widest = math.max(widest, Render.TextSize(assets.font_norm, fs_dim, nm).x)
				end
			end
		end
		local fit_w = widest + pad_x * 2 + pill_pad_x * 2 + 6 * scale
		local min_w = sub_mode and (120 * scale) or math.min(max_panel_w, math.max(240 * scale, island_pw * 0.9))
		target_w = math.floor(util.clamp(fit_w, min_w, max_panel_w) + 0.5)
	end
	target_w = 2 * math.floor(target_w / 2 + 0.5)
	local panel_w = math.floor(renderer.tween_dim("lyr_w", "lyr_w_from", "lyr_w_to", "lyr_w_t", target_w, K.WIDTH_TIME) + 0.5)
	local inner_w = math.max(60, panel_w - pad_x * 2 - pill_pad_x * 2)

	local vis = sub_mode and 1 or util.clamp(ui.lyrics_lines:Get(), 1, 5)
	local center_slot = math.floor((vis - 1) / 2)

	local rows = {}
	if has_lines then
		for slot = 0, vis - 1 do
			local rel = slot - center_slot
			local li = active_idx + rel
			local entry = li >= 1 and li <= #lines and lines[li] or nil
			local is_cur = (rel == 0) and (active_idx >= 1 or is_break)
			if is_cur and is_break then
				local bh = active_line_h + (sub_mode and 6 or 12) * scale
				rows[#rows + 1] = { is_cur = true, is_break = true, rel = 0, li = li, time = entry and entry.time or nil, h = bh }
			elseif entry then
				local m_txt, s_txt = util.split_lyric_pair(entry.text)
				if is_cur and m_txt ~= "" then
					local wrapped = util.wrap_text(assets.font_bold, fs_active, m_txt, inner_w, 2)
					local sub_clamped = s_txt and util.utf8_truncate(assets.font_norm, fs_pair, s_txt, inner_w) or nil
					local block_h = #wrapped * active_line_h + (sub_clamped and (pair_line_h + 2 * scale) or 0) + (sub_mode and 4 or 12) * scale
					rows[#rows + 1] = { is_cur = true, rel = rel, li = li, time = entry.time, wrapped = wrapped, sub_text = sub_clamped, h = block_h }
				elseif not sub_mode and m_txt ~= "" then
					local row_fs = math.abs(rel) >= 2 and fs_far or fs_dim
					local clamped_txt = util.utf8_truncate(assets.font_norm, row_fs, m_txt, inner_w + pill_pad_x)
					rows[#rows + 1] = { is_cur = false, rel = rel, li = li, time = entry.time, text = clamped_txt, fs = row_fs, h = dim_row_h }
				end
			end
		end
	end

	local total_h = pad_y * 2
	if not has_lines or #rows == 0 then
		total_h = total_h + active_line_h + (sub_mode and 4 or 8) * scale
	else
		for i = 1, #rows do
			local r = rows[i]
			if r.is_cur and i > 1 then total_h = total_h + active_gap end
			total_h = total_h + r.h
			if r.is_cur and i < #rows then total_h = total_h + active_gap end
		end
	end

	total_h = 2 * math.floor(total_h / 2 + 0.5)
	local ph = renderer.tween_dim("lyr_h", "lyr_h_from", "lyr_h_to", "lyr_h_t", total_h, K.HEIGHT_TIME)

	local place = ui.lyrics_place:Get()
	local px, py
	if state.drag_target == "lyrics" and state.drag_x and state.drag_y then
		local sx, sy
		px, py, sx, sy = renderer.snap_drag(state.drag_x, state.drag_y, panel_w, ph, screen, "lyrics")
		renderer.draw_drag_guides(screen, ar, ag, ab, sx, sy)
	elseif place == 2 then
		local x_pct = type(storage.lyrics_x_pct) == "number" and storage.lyrics_x_pct or ui.lyrics_x:Get()
		local y_px = type(storage.lyrics_y_px) == "number" and storage.lyrics_y_px or ui.lyrics_y:Get()
		local cx = math.floor(screen.x * (x_pct / 100) + 0.5)
		px = math.floor(util.clamp(cx - panel_w / 2, 6, math.max(6, screen.x - panel_w - 6)) + 0.5)
		py = math.floor(util.clamp(y_px, 6, math.max(6, screen.y - ph - 6)) + 0.5)
	elseif place == 1 then
		local cx = island_px + island_pw / 2
		px = math.floor(util.clamp(cx - panel_w / 2, 6, math.max(6, screen.x - panel_w - 6)) + 0.5)
		py = math.floor(util.clamp(island_py - K.LYRICS_PANEL_GAP * scale - ph, 6, math.max(6, screen.y - ph - 6)) + 0.5)
	else
		local cx = island_px + island_pw / 2
		px = math.floor(util.clamp(cx - panel_w / 2, 6, math.max(6, screen.x - panel_w - 6)) + 0.5)
		py = math.floor(util.clamp(island_py + island_ph + K.LYRICS_PANEL_GAP * scale, 6, math.max(6, screen.y - ph - 6)) + 0.5)
	end

	state.lyrics_rect = { x = px, y = py, w = panel_w, h = ph }
	state.hover_lyrics = not Input.IsInputCaptured() and mx >= px and mx <= px + panel_w and my >= py and my <= py + ph

	local radius = math.min(ph / 2, K.LYRICS_PANEL_RADIUS * scale)
	renderer.draw_audio_waves(px, py, panel_w, ph, radius, scale, alpha_mul, ar, ag, ab, true)
	renderer.draw_glass_card(Vec2(px, py), Vec2(px + panel_w, py + ph), radius, alpha_mul, ar, ag, ab, state.drag_target == "lyrics")

	Render.PushClip(Vec2(px + 4 * scale, py + 4 * scale), Vec2(px + panel_w - 4 * scale, py + ph - 4 * scale), true)

	if not has_lines or #rows == 0 then
		local msg = loading and L("di_lyrics_loading") or L("di_lyrics_none")
		local sz = Render.TextSize(assets.font_norm, fs_dim, msg)
		Render.Text(assets.font_norm, fs_dim, msg, Vec2(px + (panel_w - sz.x) / 2, py + (ph - dim_sz_h) / 2), Color(165, 170, 180, renderer.a(220, alpha_mul)))
		Render.PopClip()
		return
	end

	local slide_e = util.ease_out_cubic(state.lyric_anim_t)
	local delta_idx = state.active_lyric_idx - state.prev_lyric_idx
	local slide_px = math.abs(delta_idx) <= 2 and ((1 - slide_e) * delta_idx * dim_row_h * 0.55) or 0

	local karaoke_prog = 1
	if ui.lyrics_karaoke:Get() and active_idx >= 1 and lines[active_idx] then
		local cur_t = lines[active_idx].time
		local next_t = (active_idx < #lines and lines[active_idx + 1].time) or (state.track and state.track.duration_ms) or (cur_t + 4000)
		local span = math.max(500, next_t - cur_t)
		karaoke_prog = util.clamp((pos_ms - cur_t) / span, 0, 1)
	end

	local cy = py + pad_y
	for i = 1, #rows do
		local r = rows[i]
		if r.is_cur and i > 1 then cy = cy + active_gap end

		local row_x = px + pad_x
		local row_w = panel_w - pad_x * 2
		local is_hov = false
		if r.time ~= nil and not util.alt_down() and not Input.IsInputCaptured() then
			is_hov = mx >= row_x and mx <= row_x + row_w and my >= cy and my <= cy + r.h
			if is_hov then
				state.hover_lyric_idx = r.li
				state.hover_lyric_time = r.time
			end
			state.lyric_hits[#state.lyric_hits + 1] = { x = row_x, y = cy, w = row_w, h = r.h, time = r.time, idx = r.li }
		end

		if r.is_cur then
			local hl_y = cy + slide_px * 0.4
			local bar_alpha = 235 * (0.45 + 0.55 * slide_e)
			if not sub_mode then
				Render.FilledRect(Vec2(row_x, hl_y), Vec2(row_x + row_w, hl_y + r.h), Color(ar, ag, ab, renderer.a(is_hov and 42 or 26, alpha_mul)), 9 * scale, K.ROUND_ALL)
				Render.Rect(Vec2(row_x, hl_y), Vec2(row_x + row_w, hl_y + r.h), Color(ar, ag, ab, renderer.a(is_hov and 64 or 38, alpha_mul)), 9 * scale, K.ROUND_ALL, 1)
				local bar_w = math.max(2, math.floor(3 * scale + 0.5))
				Render.FilledRect(Vec2(row_x + 5 * scale, hl_y + 7 * scale), Vec2(row_x + 5 * scale + bar_w, hl_y + r.h - 7 * scale), Color(ar, ag, ab, renderer.a(bar_alpha, alpha_mul)), bar_w / 2, K.ROUND_ALL)
			end

			local text_left_x = row_x + pill_pad_x
			if r.is_break then
				local dot_cx = align_left and (text_left_x + 18 * scale) or (px + panel_w / 2)
				renderer.draw_break_dots(dot_cx, hl_y + r.h / 2, scale, alpha_mul, ar, ag, ab)
			else
				local text_top = hl_y + (sub_mode and 2 or 6) * scale
				if ui.lyrics_karaoke:Get() and ldata and ldata.status == "synced" then
					renderer.draw_karaoke_lines(r.wrapped, px, panel_w, text_top, active_line_h, fs_active, alpha_mul, karaoke_prog, 0, align_left, text_left_x)
				else
					local sz_h = Render.TextSize(assets.font_bold, fs_active, "Ag").y
					for wi = 1, #r.wrapped do
						local wl = r.wrapped[wi]
						local w = Render.TextSize(assets.font_bold, fs_active, wl).x
						local lx = align_left and text_left_x or (px + (panel_w - w) / 2)
						local ly = text_top + (wi - 1) * active_line_h + (active_line_h - sz_h) / 2
						Render.Text(assets.font_bold, fs_active, wl, Vec2(lx, ly), Color(252, 252, 255, renderer.a(255, alpha_mul)))
					end
				end
				if r.sub_text then
					local sw = Render.TextSize(assets.font_norm, fs_pair, r.sub_text).x
					local sh = Render.TextSize(assets.font_norm, fs_pair, "Ag").y
					local sx = align_left and text_left_x or (px + (panel_w - sw) / 2)
					local sy = text_top + #r.wrapped * active_line_h + 1 * scale + (pair_line_h - sh) / 2
					Render.Text(assets.font_norm, fs_pair, r.sub_text, Vec2(sx, sy), Color(190, 195, 206, renderer.a(205, alpha_mul)))
				end
			end
			cy = cy + r.h
			if i < #rows then cy = cy + active_gap end
		else
			local ry = cy + slide_px * 0.4
			if is_hov then
				Render.FilledRect(Vec2(row_x, ry), Vec2(row_x + row_w, ry + r.h), Color(255, 255, 255, renderer.a(18, alpha_mul)), 7 * scale, K.ROUND_ALL)
			end
			local dist = math.abs(r.rel)
			local line_a = is_hov and 245 or math.max(72, 178 - dist * 48)
			local col = is_hov and Color(244, 246, 252, renderer.a(line_a, alpha_mul)) or Color(178, 182, 192, renderer.a(line_a, alpha_mul))
			local rfs = r.fs or fs_dim
			local rh_text = Render.TextSize(assets.font_norm, rfs, "Ag").y
			local w = Render.TextSize(assets.font_norm, rfs, r.text).x
			local rx = align_left and (row_x + pill_pad_x) or (px + (panel_w - w) / 2)
			Render.Text(assets.font_norm, rfs, r.text, Vec2(rx, ry + (r.h - rh_text) / 2), col)
			cy = cy + r.h
		end
	end

	Render.PopClip()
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
	if ui.audio_wave:Get() and now >= state.next_audio_at then
		state.next_audio_at = now + 0.032
		bridge.poll_audio()
	end
end

function script.OnFrame()
	if not ui.enable:Get() then return end
	renderer.ensure_assets()

	local dt = math.min(0.1, GlobalVars.GetAbsFrameTime())
	anim.dt = dt

	local now = chronos.nanotime()
	if state.track and state.track.is_playing then
		state.eq_phase = state.eq_phase + dt
		local speed_mul = ui.wave_speed:Get() / 100
		state.wave_phase = state.wave_phase + dt * speed_mul * (0.85 + anim.bass * 1.45)
	end
	local b_tgt = (state.track and state.track.is_playing and state.audio_ok) and state.audio_bass or 0
	local e_tgt = (state.track and state.track.is_playing and state.audio_ok) and state.audio_energy or 0
	anim.bass = util.smooth(anim.bass, b_tgt, b_tgt > anim.bass and 26 or 10, dt)
	anim.energy = util.smooth(anim.energy, e_tgt, e_tgt > anim.energy and 22 or 9, dt)
	for i = 1, 8 do
		local bt = (state.track and state.track.is_playing and state.audio_ok) and state.audio_bands[i] or 0
		anim.bands[i] = util.smooth(anim.bands[i], bt, bt > anim.bands[i] and 24 or 10, dt)
	end

	if ui.audio_wave:Get() and state.track and state.track.is_playing and state.audio_ok then
		local style = ui.wave_style:Get()
		if ui.wave_pulse:Get() or style == 4 or style == 5 then
			local delta = anim.bass - state.prev_bass
			if delta > 0.14 and anim.bass > 0.42 and now - state.last_kick_at >= 0.18 then
				state.last_kick_at = now
				if #state.wave_rings >= 3 then
					table.remove(state.wave_rings, 1)
				end
				state.wave_rings[#state.wave_rings + 1] = { t = 0, pow = util.clamp(anim.bass, 0.5, 1.0) }
			end
		end
	end
	state.prev_bass = anim.bass
	for i = #state.wave_rings, 1, -1 do
		local ring = state.wave_rings[i]
		ring.t = ring.t + dt / 0.46
		if ring.t >= 1 then
			table.remove(state.wave_rings, i)
		end
	end
	if state.cover_fade_t < 1 then
		state.cover_fade_t = math.min(1, state.cover_fade_t + dt / K.COVER_FADE_TIME)
	end

	local vol_active = now < state.volume_hud_until
	anim.vol_alpha = util.smooth(anim.vol_alpha, vol_active and 1 or 0, 14, dt)
	anim.vol_fill = util.smooth(anim.vol_fill, state.muted and 0 or math.max(0, state.volume), 18, dt)

	local has_active = state.track ~= nil and state.track.is_playing
	local toast_active = now < state.toast_until and state.track ~= nil
	local should_show = (not ui.hide_idle:Get()) or has_active or Menu.Opened() or state.manual_expanded or state.hover_island or state.drag_target ~= nil or toast_active
	anim.alpha = util.smooth(anim.alpha, should_show and 1 or 0, K.ALPHA_SPEED, dt)
	if anim.alpha < 0.02 then
		state.hover_island = false
		state.hover_lyrics = false
		state.hover_kind = nil
		anim.lyr_alpha = util.smooth(anim.lyr_alpha, 0, K.ALPHA_SPEED, dt)
		return
	end

	local focused = state.hover_island or state.hover_lyrics or state.manual_expanded or state.seeking or state.drag_target ~= nil or toast_active or vol_active or Menu.Opened()
	anim.focus = util.smooth(anim.focus, focused and 1 or 0, K.FOCUS_SPEED, dt)

	anim.accent_r = util.smooth(anim.accent_r, anim.target_r, K.COLOR_SPEED, dt)
	anim.accent_g = util.smooth(anim.accent_g, anim.target_g, K.COLOR_SPEED, dt)
	anim.accent_b = util.smooth(anim.accent_b, anim.target_b, K.COLOR_SPEED, dt)
	local ar = math.floor(anim.accent_r + 0.5)
	local ag = math.floor(anim.accent_g + 0.5)
	local ab = math.floor(anim.accent_b + 0.5)

	local lines = (state.lyrics_data and state.lyrics_data.lines) or {}
	local active_idx = 0
	local cur_lyric_text = nil
	local pos_ms = bridge.current_progress_ms() + ui.lyrics_offset:Get()
	if ui.lyrics:Get() and state.track and #lines > 0 then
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
	local separate_visible = ui.lyrics:Get() and ui.lyrics_separate:Get() and state.lyrics_open and #lines > 0
	local want_expand = renderer.should_expand()
	anim.expand = util.smooth(anim.expand, want_expand and 1 or 0, 12, dt)

	local clock_extra = 0
	if ui.show_clock:Get() then
		clock_extra = Render.TextSize(assets.font_norm, K.FONT_CLOCK * scale, "00:00").x + K.COMPACT_GAP * 2 * scale + 1
	end

	local eq_w = renderer.get_eq_width(scale)
	local compact_top = ""
	local compact_sub = ""
	local compact_is_hint = false
	if state.track and state.track.title ~= "" then
		compact_top = state.track.title
		if ui.lyrics:Get() and ui.lyrics_compact:Get() and (not separate_visible) and cur_lyric_text and cur_lyric_text ~= "" then
			compact_sub = util.split_lyric_pair(cur_lyric_text)
		else
			compact_sub = state.track.artist or ""
		end
	elseif state.conn_state == "offline" then
		compact_top = L("di_offline_hint")
		compact_is_hint = true
	else
		compact_top = L("di_waiting_track")
		compact_is_hint = true
	end

	local target_w, target_h
	if want_expand then
		local title = state.track and state.track.title or L("di_waiting_track")
		local artist = state.track and state.track.artist or ""
		local sub_text = ui.show_clock:Get() and ((artist ~= "" and (artist .. "  ·  ") or "") .. "00:00") or artist
		local need_title_w = Render.TextSize(assets.font_bold, K.FONT_TITLE * scale, title).x
		local need_sub_w = Render.TextSize(assets.font_norm, K.FONT_SUB * scale, sub_text).x
		local has_lyr_btn = ui.lyrics:Get() and ui.lyrics_separate:Get()
		local hdr_gap = K.EXPANDED_HDR_GAP * scale
		local right_chrome = eq_w + (has_lyr_btn and (K.EXPANDED_LYR_BTN * scale + hdr_gap) or 0) + hdr_gap
		local auto_w = K.EXPANDED_PAD * 2 * scale + K.EXPANDED_COVER * scale + 12 * scale + math.max(need_title_w, need_sub_w) + right_chrome + 2 * scale
		target_w = util.clamp(auto_w, K.EXPANDED_MIN_W * scale, K.EXPANDED_MAX_W * scale)
		target_h = (K.EXPANDED_PAD * 2 + K.EXPANDED_COVER + K.EXPANDED_GAP_BAR + K.EXPANDED_BAR_ROW + K.EXPANDED_GAP_CTRL + K.PLAY_BTN) * scale
	elseif anim.vol_alpha > 0.65 then
		target_h = 2 * math.floor(K.COMPACT_H * scale / 2 + 0.5)
		target_w = 224 * scale
	else
		local tw_top = compact_top ~= "" and Render.TextSize(assets.font_bold, K.FONT_LYRIC_COMPACT * scale, compact_top).x or 0
		local tw_sub = (compact_sub ~= "" and not compact_is_hint) and Render.TextSize(assets.font_norm, K.FONT_TIME * scale, compact_sub).x or 0
		local text_w = math.min(math.max(tw_top, tw_sub) + 2 * scale, ui.lyric_width:Get() * scale)
		local ctrl_extra = (ui.display_mode:Get() == 1 and state.track ~= nil) and (66 * scale + K.COMPACT_GAP * scale) or 0
		target_h = 2 * math.floor(K.COMPACT_H * scale / 2 + 0.5)
		target_w = math.max(K.COMPACT_MIN_W * scale, (K.COMPACT_PAD_L + K.COMPACT_COVER + K.COMPACT_GAP * 2 + K.COMPACT_PAD_R) * scale + text_w + clock_extra + eq_w + ctrl_extra)
	end
	target_w = 2 * math.floor(target_w / 2 + 0.5)
	target_h = 2 * math.floor(target_h / 2 + 0.5)

	local pw = renderer.tween_dim("w", "w_from", "w_to", "w_t", target_w, K.WIDTH_TIME)
	local ph = renderer.tween_dim("h", "h_from", "h_to", "h_t", target_h, K.HEIGHT_TIME)

	local screen = Render.ScreenSize()
	local mx, my = Input.GetCursorPos()

	if state.drag_target ~= nil then
		state.drag_x = mx - state.drag_off_x
		state.drag_y = my - state.drag_off_y
	end

	local px, py
	if state.drag_target == "island" and state.drag_x and state.drag_y then
		local sx, sy
		px, py, sx, sy = renderer.snap_drag(state.drag_x, state.drag_y, pw, ph, screen, "island")
		renderer.draw_drag_guides(screen, ar, ag, ab, sx, sy)
	else
		px, py = get_island_origin(pw, screen)
	end
	state.island_rect = { x = px, y = py, w = pw, h = ph }

	local pad_hov = state.hover_island and (6 * scale) or 0
	state.hover_island = not Input.IsInputCaptured()
		and mx >= px - pad_hov and mx <= px + pw + pad_hov
		and my >= py - pad_hov and my <= py + ph + pad_hov
	state.hover_kind = nil

	local radius = math.min(ph / 2, K.EXPANDED_RADIUS * scale)
	local pa = Vec2(px, py)
	local pb = Vec2(px + pw, py + ph)
	renderer.draw_audio_waves(px, py, pw, ph, radius, scale, anim.alpha, ar, ag, ab, false)
	renderer.draw_glass_card(pa, pb, radius, anim.alpha, ar, ag, ab, state.drag_target == "island" or toast_active)

	Render.PushClip(pa, pb, true)
	if anim.expand > 0.5 then
		local content_a = anim.alpha * util.clamp((anim.expand - 0.5) * 2, 0, 1)
		renderer.draw_expanded(px, py, pw, ph, scale, content_a, ar, ag, ab, mx, my)
	else
		local content_a = anim.alpha * util.clamp((0.5 - anim.expand) * 2, 0, 1)
		renderer.draw_compact(px, py, pw, ph, scale, content_a, ar, ag, ab, compact_top, compact_sub, compact_is_hint, mx, my)
	end
	Render.PopClip()

	renderer.draw_lyrics_panel(px, py, pw, ph, screen, scale, ar, ag, ab, lines, active_idx, mx, my, pos_ms)

	if state.seeking and state.seek_rect and state.track then
		local r = state.seek_rect
		local f = util.clamp((mx - r.x) / math.max(1, r.w), 0, 1)
		state.track.progress_ms = f * state.track.duration_ms
		state.sync_at = chronos.nanotime()
	end
end

function script.OnKeyEvent(data)
	if not ui.enable:Get() then return true end

	local scroll_dir = 0
	if data.event == Enum.EKeyEvent.EKeyEvent_SCROLL_UP then
		scroll_dir = 1
	elseif data.event == Enum.EKeyEvent.EKeyEvent_SCROLL_DOWN then
		scroll_dir = -1
	elseif data.key == Enum.ButtonCode.KEY_MWHEELUP and data.event ~= Enum.EKeyEvent.EKeyEvent_KEY_UP then
		scroll_dir = 1
	elseif data.key == Enum.ButtonCode.KEY_MWHEELDOWN and data.event ~= Enum.EKeyEvent.EKeyEvent_KEY_UP then
		scroll_dir = -1
	end
	if scroll_dir ~= 0 then
		if (state.hover_island or state.hover_lyrics) and not Input.IsInputCaptured() then
			bridge.adjust_volume(scroll_dir * K.VOLUME_STEP)
			return false
		end
		return true
	end

	if data.key ~= Enum.ButtonCode.KEY_MOUSE1 then return true end
	if data.event == Enum.EKeyEvent.EKeyEvent_KEY_DOWN then
		if Input.IsInputCaptured() then return true end
		local mx, my = Input.GetCursorPos()
		if util.alt_down() then
			if state.hover_island then
				state.drag_target = "island"
				state.drag_off_x = mx - state.island_rect.x
				state.drag_off_y = my - state.island_rect.y
				state.drag_x = state.island_rect.x
				state.drag_y = state.island_rect.y
				state.swallow = true
				return false
			elseif state.hover_lyrics then
				state.drag_target = "lyrics"
				state.drag_off_x = mx - state.lyrics_rect.x
				state.drag_off_y = my - state.lyrics_rect.y
				state.drag_x = state.lyrics_rect.x
				state.drag_y = state.lyrics_rect.y
				state.swallow = true
				return false
			end
		end

		if state.hover_lyric_time ~= nil and state.track then
			bridge.send_control("seek", state.hover_lyric_time)
			state.swallow = true
			return false
		end

		if state.hover_island then
			local kind = state.hover_kind
			if kind == "prev" or kind == "next" or kind == "toggle" then
				bridge.send_control(kind)
			elseif kind == "lyrics" then
				state.lyrics_open = not state.lyrics_open
			elseif kind == "time_mode" then
				state.show_remaining = not state.show_remaining
				storage.show_remaining = state.show_remaining
			elseif kind == "seek" and state.track and state.seek_rect then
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
		if state.drag_target ~= nil then
			local screen = Render.ScreenSize()
			if state.drag_target == "island" then
				local x_pct = util.clamp(math.floor(((state.island_rect.x + state.island_rect.w / 2) / math.max(1, screen.x)) * 100 + 0.5), 0, 100)
				local y_px = util.clamp(math.floor(state.island_rect.y + 0.5), 0, 600)
				storage.island_x_pct = x_pct
				storage.island_y_px = y_px
				ui.pos_x:Set(x_pct)
				ui.pos_y:Set(y_px)
			elseif state.drag_target == "lyrics" then
				local x_pct = util.clamp(math.floor(((state.lyrics_rect.x + state.lyrics_rect.w / 2) / math.max(1, screen.x)) * 100 + 0.5), 0, 100)
				local y_px = util.clamp(math.floor(state.lyrics_rect.y + 0.5), 0, 1000)
				storage.lyrics_custom = true
				storage.lyrics_x_pct = x_pct
				storage.lyrics_y_px = y_px
				ui.lyrics_place:Set(2)
				ui.lyrics_x:Set(x_pct)
				ui.lyrics_y:Set(y_px)
				refresh_disabled()
			end
			state.drag_target = nil
			state.drag_x = nil
			state.drag_y = nil
		end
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
	state.hover_lyrics = false
	state.hover_kind = nil
	state.hover_lyric_idx = nil
	state.hover_lyric_time = nil
	state.seek_rect = nil
	state.drag_target = nil
	state.swallow = false
	state.seeking = false
end

return script
