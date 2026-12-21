--[[
     ~ qLocalization
     ~ automatic localization wrapper for Lua menu interfaces

     ~ author: qfun (qfun_g9s)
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
				for key in path:gmatch("[^.]+") do
					if type(root) ~= "table" then
						return
					end

					root = root[key]
				end

				return root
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

			if code and translations[code] then
				languages[i - 1] = code
			end
		end

		local localization = {
			translations = translations,
			languages = languages,
			objects = {},
		}

		local methods
		do
			methods = {
				get_language = a(function(language_index)
					if language_index == nil and state.lang then
						language_index = state.lang:Get()
					end

					return localization.languages[language_index] or "en"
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
					if type(path) ~= "string" then
						return false
					end

					return helpers.resolve(localization.translations.en, path) ~= nil
						or helpers.resolve(localization.translations[methods.get_language()], path) ~= nil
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
						object:ForceLocalization(methods.localize(path, language_index))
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
					if not methods.has(path) or not helpers.has_method(object, "ForceLocalization") then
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
									table.remove(args, 1)
									args.n = args.n - 1
								end

								if key == "Switch" and args.n < 2 then
									args[2] = false
									args.n = 2
								end

								local name_path, item_paths

								if setters[key] then
									if methods.has(args[1]) then
										methods.track(target, setters[key], args[1], false)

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
									elseif key == "Update" and helpers.is_indexed_list(target) then
										items_index = 1
									end

									if items_index ~= nil and helpers.is_list(args[items_index]) then
										local items, localized = methods.localize_items(args[items_index])

										if localized then
											item_paths = args[items_index]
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
	else
		Log.Write("[qLocalization] Language widget not found, using English fallback")
	end

	return lib
end)()

local localization = qLocalization.new({
	en = {
		wm_group_main = "Winter Mode",
		wm_group_decor = "Decorations",
		wm_enable = "Enable",
		wm_enable_tip = "Start the snowfall in the main menu and in game",
		wm_gear_view = "Display",
		wm_opacity = "Opacity",
		wm_opacity_tip = "Adjust the entire scene, including the lights",
		wm_snow_size = "Flake size",
		wm_snow_size_tip = "Scale snowflakes in the menu and in game",
		wm_debug = "Log errors",
		wm_debug_tip = "Log a drawing error once",
		wm_match = "During a match",
		wm_match_tip = "Edges: snow and lights on the sides\nFull screen: snow, lights, drifts and snow text",
		wm_edges = "Edges",
		wm_full = "Full screen",
		wm_hide = "Hide",
		wm_density = "Snowfall",
		wm_density_tip = "More flakes build up deeper snow faster",
		wm_wind = "Wind",
		wm_wind_tip = "Strength of the passing gusts",
		wm_lights = "Fairy lights",
		wm_lights_tip = "Click to pop bulbs. In the main menu,\npop five to see the northern lights",
		wm_gear_lights = "Bulbs",
		wm_palette = "Colors",
		wm_palette_tip = "Change the bulbs and the sparks",
		wm_classic = "Christmas",
		wm_amber = "Candlelight",
		wm_frost = "Polar night",
		wm_aurora_pal = "Aurora",
		wm_pop = "Pop on click",
		wm_pop_tip = "Bulbs grow back after a few seconds.\nDuring a match, clicks also go to the game",
		wm_panel = "Umbrella window",
		wm_panel_tip = "Brush snow off the frame and click the bulbs.\nVisible only while Umbrella is open",
		wm_gear_panel = "Window decorations",
		wm_cap = "Snow depth",
		wm_cap_tip = "Set to zero to keep only the lights",
		wm_trim = "Window lights",
		wm_trim_tip = "Uses the same colors and click settings\nas the main lights",
		wm_banks = "Snowdrifts",
		wm_banks_tip = "Sweep away snow with the mouse.\nWorks in the main menu and full-screen match mode",
		wm_gear_banks = "Snow on the ground",
		wm_height = "Maximum depth",
		wm_height_tip = "Limit how high the drifts can grow",
		wm_brush = "Brush size",
		wm_brush_tip = "Width of the path cleared by your cursor",
		wm_brush_power = "Brush strength",
		wm_brush_power_tip = "How much snow is swept away per pass\nLower values clear drifts gradually",
		wm_sign = "Snow text",
		wm_sign_tip = "Show the carved text on the bottom snowdrift",
		wm_sign_text = "Всё Будет Кока Кола",
		wm_group_weather = "Main menu weather",
		wm_group_scene = "Main menu decorations",
		wm_weather = "Changing weather",
		wm_weather_tip = "Snowstorms alternate with quiet spells",
		wm_aurora = "Northern lights",
		wm_aurora_tip = "Occasionally appear in the main menu\nAlso triggered by popping five bulbs",
		wm_gear_aurora = "Aurora",
		wm_aurora_now = "Show aurora now",
		wm_aurora_now_tip = "Trigger northern lights in the main menu",
		wm_cursor = "Frost cursor trail",
		wm_cursor_tip = "Leave delicate ice sparkles behind your mouse\nin the main menu",
		wm_frosted = "Frosted corners",
		wm_frosted_tip = "Wipe away frost with your cursor.\nIt grows back slowly",
		wm_volume = "Effect volume",
		wm_volume_tip = "Snow, glass and sleigh bells.\nSet to zero to mute",
		wm_tree = "Christmas tree",
		wm_tree_tip = "Move the mouse over the tree to sway it.\nClick a bauble to knock it off",
		wm_snowman = "Snowman",
		wm_snowman_tip = "Grows with the snowdrift.\nClick to scatter the snow",
		wm_gifts = "Presents",
		wm_gifts_tip = "Click a present in the snow to open it",
		wm_sleigh = "Flying sleigh",
		wm_sleigh_tip = "Watch the sky for an occasional visitor",
		wm_year = "New Year countdown",
		wm_year_tip = "Fireworks at midnight on January 1\nby your computer clock",
		wm_gear_year = "New Year fireworks",
		wm_preview = "Launch fireworks",
		wm_preview_tip = "Celebrate now in the main menu",
		wm_days = "New Year in %d d  %02d:%02d:%02d",
		wm_hours = "New Year in %02d:%02d:%02d",
		wm_greeting = "Happy New Year!",
	},
	ru = {
		wm_group_main = "Зима",
		wm_group_decor = "Украшения",
		wm_enable = "Включить",
		wm_enable_tip = "Запустить снегопад в главном меню и в игре",
		wm_gear_view = "Отображение",
		wm_opacity = "Непрозрачность",
		wm_opacity_tip = "Общая для снега, сугробов и гирлянды",
		wm_snow_size = "Размер снежинок",
		wm_snow_size_tip = "Масштаб снежинок в меню и в матче",
		wm_debug = "Запись ошибок",
		wm_debug_tip = "Записать ошибку отрисовки в лог один раз",
		wm_match = "В матче",
		wm_match_tip = "По краям: только снег и гирлянда по бокам\nНа весь экран: снег, гирлянда, сугробы и надпись",
		wm_edges = "По краям",
		wm_full = "На весь экран",
		wm_hide = "Скрыть",
		wm_density = "Густота снега",
		wm_density_tip = "Чем гуще снег, тем быстрее растут сугробы",
		wm_wind = "Ветер",
		wm_wind_tip = "Сила порывов ветра",
		wm_lights = "Гирлянда",
		wm_lights_tip = "Лопай лампочки левой кнопкой мыши.\nВ главном меню после пяти появится сияние",
		wm_gear_lights = "Лампочки",
		wm_palette = "Палитра",
		wm_palette_tip = "Цвета лампочек и искр",
		wm_classic = "Новогодняя",
		wm_amber = "При свечах",
		wm_frost = "Полярная ночь",
		wm_aurora_pal = "Аврора",
		wm_pop = "Лопать по клику",
		wm_pop_tip = "Лампочки вернутся через несколько секунд.\nВ матче клик также получает игра",
		wm_panel = "Окно Umbrella",
		wm_panel_tip = "Смахивай снег с рамки и лопай лампочки.\nУкрашения видны, пока меню открыто",
		wm_gear_panel = "Украшения окна",
		wm_cap = "Высота снега",
		wm_cap_tip = "Поставь ноль, чтобы оставить только огоньки",
		wm_trim = "Гирлянда на окне",
		wm_trim_tip = "Цвета и реакция на клик такие же,\nкак у основной гирлянды",
		wm_banks = "Сугробы",
		wm_banks_tip = "Смахивай снег мышкой.\nРаботает в меню и в режиме матча на весь экран",
		wm_gear_banks = "Снег внизу экрана",
		wm_height = "Высота сугробов",
		wm_height_tip = "До какой высоты может накопиться снег",
		wm_brush = "Размер кисти",
		wm_brush_tip = "Ширина следа от курсора на снегу",
		wm_brush_power = "Сила смахивания",
		wm_brush_power_tip = "Сколько снега уходит за одно движение курсора\nМеньше значение, мягче расчистка сугробов",
		wm_sign = "Надпись на снегу",
		wm_sign_tip = "Показывает надпись прямо на нижнем сугробе",
		wm_sign_text = "Всё Будет Кока Кола",
		wm_group_weather = "Погода в главном меню",
		wm_group_scene = "Сцена в главном меню",
		wm_weather = "Смена погоды",
		wm_weather_tip = "Метель сменяется тихим снегопадом",
		wm_aurora = "Северное сияние",
		wm_aurora_tip = "Периодически появляется в главном меню\nТакже включается после пяти лопнутых лампочек",
		wm_gear_aurora = "Сияние",
		wm_aurora_now = "Запустить сияние",
		wm_aurora_now_tip = "Показать северное сияние прямо сейчас",
		wm_cursor = "Искры за курсором",
		wm_cursor_tip = "Оставляет легкий морозный след за мышкой\nв главном меню",
		wm_frosted = "Иней в углах",
		wm_frosted_tip = "Сотри иней курсором.\nУзоры постепенно вырастут снова",
		wm_volume = "Громкость эффектов",
		wm_volume_tip = "Снег, звон игрушек и бубенцы.\nНа нуле звуки выключены",
		wm_tree = "Ёлка",
		wm_tree_tip = "Проведи мышкой по веткам, чтобы качнуть ёлку.\nКликни по игрушке, чтобы сбить её",
		wm_snowman = "Снеговик",
		wm_snowman_tip = "Растёт вместе с сугробом.\nРассыпается от клика",
		wm_gifts = "Подарки",
		wm_gifts_tip = "Кликни по подарку в снегу, чтобы открыть его",
		wm_sleigh = "Сани с оленями",
		wm_sleigh_tip = "Иногда над экраном пролетают сани",
		wm_year = "До Нового года",
		wm_year_tip = "Салют в полночь 1 января\nпо часам компьютера",
		wm_gear_year = "Новогодний салют",
		wm_preview = "Запустить салют",
		wm_preview_tip = "Показать салют прямо сейчас в главном меню",
		wm_days = "До Нового года  %d д  %02d:%02d:%02d",
		wm_hours = "До Нового года  %02d:%02d:%02d",
		wm_greeting = "С Новым годом!",
	},
})

local UI = localization.WrapLibrary(Menu)
local chronos = require("chronos")
local ui = {}
local preview = { fireworks = false, aurora = false }
local L = localization.Get

do
	local section = UI.Find("Changer", "Main") or UI.Create("Changer", "Main")
	local tab = section:Create("Winter Mode")
	tab:Icon("\u{f2dc}")
	local page = tab:Create("Settings")
	local main = page:Create("wm_group_main", Enum.GroupSide.Left)
	local decor = page:Create("wm_group_decor", Enum.GroupSide.Right)

	ui.enable = main:Switch("wm_enable", false, "\u{f011}")
	ui.enable:ToolTip("wm_enable_tip")
	local view = ui.enable:Gear("wm_gear_view")
	ui.opacity = view:Slider("wm_opacity", 20, 100, 100, "%d%%")
	ui.opacity:Icon("\u{f043}")
	ui.opacity:ToolTip("wm_opacity_tip")
	ui.snow_size = view:Slider("wm_snow_size", 70, 150, 100, "%d%%")
	ui.snow_size:Icon("\u{f2dc}")
	ui.snow_size:ToolTip("wm_snow_size_tip")
	ui.debug = view:Switch("wm_debug", false, "\u{f188}")
	ui.debug:ToolTip("wm_debug_tip")

	ui.match = main:Combo("wm_match", { "wm_edges", "wm_full", "wm_hide" }, 0)
	ui.match:Icon("\u{f11b}")
	ui.match:ToolTip("wm_match_tip")
	ui.density = main:Slider("wm_density", 20, 200, 100, "%d%%")
	ui.density:Icon("\u{f2dc}")
	ui.density:ToolTip("wm_density_tip")
	ui.wind = main:Slider("wm_wind", 0, 200, 85, "%d%%")
	ui.wind:Icon("\u{f72e}")
	ui.wind:ToolTip("wm_wind_tip")

	ui.lights = decor:Switch("wm_lights", true, "\u{f0eb}")
	ui.lights:ToolTip("wm_lights_tip")
	local lights = ui.lights:Gear("wm_gear_lights")
	ui.palette = lights:Combo("wm_palette", { "wm_classic", "wm_amber", "wm_frost", "wm_aurora_pal" }, 0)
	ui.palette:Icon("\u{f53f}")
	ui.palette:ToolTip("wm_palette_tip")
	ui.pop = lights:Switch("wm_pop", true, "\u{f245}")
	ui.pop:ToolTip("wm_pop_tip")

	ui.banks = decor:Switch("wm_banks", true, "\u{f7cf}")
	ui.banks:ToolTip("wm_banks_tip")
	local banks = ui.banks:Gear("wm_gear_banks")
	ui.height = banks:Slider("wm_height", 12, 120, 60, "%d px")
	ui.height:Icon("\u{f338}")
	ui.height:ToolTip("wm_height_tip")
	ui.brush = banks:Slider("wm_brush", 24, 180, 72, "%d px")
	ui.brush:Icon("\u{f1ce}")
	ui.brush:ToolTip("wm_brush_tip")
	ui.brush_power = banks:Slider("wm_brush_power", 10, 100, 35, "%d%%")
	ui.brush_power:Icon("\u{f55d}")
	ui.brush_power:ToolTip("wm_brush_power_tip")
	ui.sign = banks:Switch("wm_sign", true, "\u{f031}")
	ui.sign:ToolTip("wm_sign_tip")

	ui.panel = decor:Switch("wm_panel", true, "\u{f2d0}")
	ui.panel:ToolTip("wm_panel_tip")
	local window = ui.panel:Gear("wm_gear_panel")
	ui.cap = window:Slider("wm_cap", 0, 42, 24, "%d px")
	ui.cap:Icon("\u{f338}")
	ui.cap:ToolTip("wm_cap_tip")
	ui.trim = window:Switch("wm_trim", true, "\u{f0eb}")
	ui.trim:ToolTip("wm_trim_tip")

	local weather = page:Create("wm_group_weather", Enum.GroupSide.Left)
	local scene = page:Create("wm_group_scene", Enum.GroupSide.Right)
	ui.weather = weather:Switch("wm_weather", true, "\u{f740}")
	ui.weather:ToolTip("wm_weather_tip")
	ui.aurora = weather:Switch("wm_aurora", true, "\u{f75f}")
	ui.aurora:ToolTip("wm_aurora_tip")
	local aurora_gear = ui.aurora:Gear("wm_gear_aurora")
	ui.aurora_now = aurora_gear:Button("wm_aurora_now", function() preview.aurora = true end)
	ui.aurora_now:Icon("\u{f005}")
	ui.aurora_now:ToolTip("wm_aurora_now_tip")
	ui.cursor = weather:Switch("wm_cursor", true, "\u{f0d0}")
	ui.cursor:ToolTip("wm_cursor_tip")
	ui.frost = weather:Switch("wm_frosted", true, "\u{f2dc}")
	ui.frost:ToolTip("wm_frosted_tip")
	ui.volume = weather:Slider("wm_volume", 0, 100, 25, "%d%%")
	ui.volume:Icon("\u{f028}")
	ui.volume:ToolTip("wm_volume_tip")
	ui.tree = scene:Switch("wm_tree", true, "\u{f1bb}")
	ui.tree:ToolTip("wm_tree_tip")
	ui.snowman = scene:Switch("wm_snowman", true, "\u{f7d0}")
	ui.snowman:ToolTip("wm_snowman_tip")
	ui.gifts = scene:Switch("wm_gifts", true, "\u{f06b}")
	ui.gifts:ToolTip("wm_gifts_tip")
	ui.sleigh = scene:Switch("wm_sleigh", true, "\u{f7cc}")
	ui.sleigh:ToolTip("wm_sleigh_tip")
	ui.year = scene:Switch("wm_year", true, "\u{f017}")
	ui.year:ToolTip("wm_year_tip")
	local holiday = ui.year:Gear("wm_gear_year")
	ui.preview = holiday:Button("wm_preview", function() preview.fireworks = true end)
	ui.preview:Icon("\u{f005}")
	ui.preview:ToolTip("wm_preview_tip")
end

local function refresh_disabled()
	local on = ui.enable:Get()
	ui.match:Disabled(not on)
	ui.opacity:Disabled(not on)
	ui.snow_size:Disabled(not on)
	ui.debug:Disabled(not on)
	ui.density:Disabled(not on)
	ui.wind:Disabled(not on)
	ui.lights:Disabled(not on)
	ui.panel:Disabled(not on)
	ui.cap:Disabled(not on or not ui.panel:Get())
	ui.trim:Disabled(not on or not ui.panel:Get())
	local lit = ui.lights:Get() or (ui.panel:Get() and ui.trim:Get())
	ui.palette:Disabled(not on or not lit)
	ui.pop:Disabled(not on or not lit)
	ui.banks:Disabled(not on)
	ui.height:Disabled(not on or not ui.banks:Get())
	ui.brush:Disabled(not on or not ui.banks:Get())
	ui.brush_power:Disabled(not on or not ui.banks:Get())
	ui.sign:Disabled(not on or not ui.banks:Get())
	ui.weather:Disabled(not on)
	ui.aurora:Disabled(not on)
	ui.aurora_now:Disabled(not on or not ui.aurora:Get())
	ui.cursor:Disabled(not on)
	ui.frost:Disabled(not on)
	ui.volume:Disabled(not on)
	ui.tree:Disabled(not on)
	ui.snowman:Disabled(not on or not ui.banks:Get())
	ui.gifts:Disabled(not on or not ui.banks:Get())
	ui.sleigh:Disabled(not on)
	ui.year:Disabled(not on)
	ui.preview:Disabled(not on or not ui.year:Get())
end

ui.enable:SetCallback(refresh_disabled, true)
ui.lights:SetCallback(refresh_disabled)
ui.banks:SetCallback(refresh_disabled)
ui.aurora:SetCallback(refresh_disabled)
ui.year:SetCallback(refresh_disabled)
ui.panel:SetCallback(refresh_disabled)
ui.trim:SetCallback(refresh_disabled)

local K = {
	WHITE = Color(255, 255, 255),
	ICE = Color(212, 236, 255),
	CORD = Color(15, 42, 48),
	LEG = Color(116, 62, 40),
	NIGHT = Color(9, 23, 41),
	GOLD = Color(255, 222, 141),
	COLORS = {
		{ "ff4761", "9c1239" }, { "ffb139", "d75e1e" },
		{ "3de7b4", "06776f" }, { "68baff", "2853bd" },
		{ "c59bff", "6a48c6" }, { "ffdf91", "cd7828" },
		{ "79f8ff", "1686b8" },
	},
	PALETTES = {
		{ 1, 2, 3, 4, 1, 6, 3, 5 },
		{ 6, 2, 6, 6, 2 },
		{ 7, 4, 5, 7, 3, 4 },
		{ 3, 7, 5, 4, 3, 5 },
	},
	MAX_PARTICLES = 360,
	TOYS = {
		{ -13, -181 }, { 19, -174 }, { -33, -137 }, { 8, -127 },
		{ 36, -109 }, { -47, -93 }, { -6, -78 }, { 31, -82 },
		{ -66, -53 }, { -30, -37 }, { 12, -32 }, { 61, -47 },
	},
	BOXES = { 1, 3, 5 },
	RETURN_TIME = 4.5,
	AURORA_TIME = 8,
}

local state = {}
local art = {}
local min, max, sin, cos, abs, random = math.min, math.max, math.sin, math.cos, math.abs, math.random

local function unit(x)
	return min(1, max(0, x))
end

local function smooth(x)
	x = unit(x)
	return x * x * (3 - 2 * x)
end

local function tint(color, a)
	return color:AlphaModulate(unit(a * state.alpha))
end

local function sprite(id, w, h, content)
	local svg = string.format('<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 %d %d">%s</svg>', w, h, w, h, content)
	return Render.LoadSvgString(svg, Vec2(w * 2, h * 2), "winter_mode_v1_" .. id)
end

local function load_art()
	if art.ready then return end
	art.crystal = sprite("crystal", 40, 40, [[
		<g stroke="#fff" stroke-width="2.6" stroke-linecap="round" fill="none">
			<path d="M20 2V38 M4.4 11L35.6 29 M4.4 29L35.6 11"/>
			<path d="M15 5L20 10L25 5 M15 35L20 30L25 35
			M4.5 16.8L11.3 15L9.5 8.2 M30.5 31.8L28.7 25L35.5 23.2
			M9.5 31.8L11.3 25L4.5 23.2 M35.5 16.8L28.7 15L30.5 8.2"/>
			<path d="M20 14L25.2 17V23L20 26L14.8 23V17Z" stroke-width="1.8"/>
		</g>]])
	art.star = sprite("star", 32, 32, [[
		<path fill="#fff" d="M16 0C18 13 19 14 32 16C19 18 18 19 16 32C14 19 13 18 0 16C13 14 14 13 16 0Z"/>]])
	art.snow = sprite("snow", 192, 64, [[
		<defs>
			<linearGradient id="ice" x1="0%" y1="0%" x2="0%" y2="100%">
				<stop stop-color="#ffffff"/><stop offset="0.2" stop-color="#e6f5ff"/>
				<stop offset="0.52" stop-color="#c1def8"/><stop offset="1" stop-color="#7fa8dd" stop-opacity="0.88"/>
			</linearGradient>
		</defs>
		<rect width="192" height="64" fill="url(#ice)"/>
		<path d="M0 39C28 39 61 19 120 27S164 39 192 39V64H0Z" fill="#709bda" opacity="0.22"/>
		<path d="M0 52C40 52 62 59 113 46S152 52 192 52V64H0Z" fill="#d9faff" opacity="0.28"/>
		<path d="M13 18Q44 6 76 12Q46 10 13 18M123 39Q145 33 170 41Q142 37 123 39" fill="#fff" opacity="0.6"/>]])
	art.wire = sprite("wire", 480, 52, [[
		<g fill="none">
			<path d="M0 6Q240 86 480 6" stroke="#071a26" stroke-width="5"/>
			<path d="M0 5Q240 85 480 5" stroke="#24534d" stroke-width="3"/>
			<path d="M0 4Q240 84 480 4" stroke="#709f88" stroke-width="1.2"/>
			<path d="M0 9Q240 72 480 9" stroke="#132e34" stroke-width="1.6"/>
		</g>
		<path fill="#d8efff" d="M30 13Q41 13 53 18Q60 17 80 26Q57 21 30 13M149 38Q166 36 174 38Q187 35 196 39Q220 35 248 41Q189 43 149 38M318 37Q337 30 348 32Q356 28 371 29Q340 36 318 37Z"/>]])
	art.sprig = sprite("sprig", 84, 36, [[
		<g stroke="#082f2b" stroke-width="1.4" fill="#186249" stroke-linejoin="round">
			<path d="M42 8Q28 1 17 2L19 6L1 8L12 14L8 16Q26 20 42 8Z"/>
			<path d="M41 8Q25 12 16 26L23 24L21 32L33 24L34 29Q43 18 41 8Z"/>
			<path d="M42 9Q59 1 69 3L65 6L83 9L71 13L75 17Q49 18 42 9Z"/>
			<path d="M43 9Q60 13 64 23L58 23L60 32L50 24L48 29Q40 20 43 9Z"/>
		</g>
		<path d="M5 8L42 11L78 9M24 28L42 11L57 28" stroke="#7ab781" fill="none" stroke-width="1.5"/>
		<path fill="#b01d37" d="M43 12a6 6 0 1 1-12 0a6 6 0 1 1 12 0M54 12a6 6 0 1 1-12 0a6 6 0 1 1 12 0"/>
		<circle cx="42" cy="19" r="6" fill="#e4373f"/>
		<path d="M35 10L37 9M46 10L48 9M40 17L42 16" stroke="#ffc697" stroke-width="2.4" stroke-linecap="round"/>]])
	art.socket = sprite("socket", 22, 16, [[
		<rect x="1" y="1" width="20" height="15" rx="4" fill="#172f35"/>
		<path d="M3 5H19M3 10H19M4 14H18" stroke="#bb8548" stroke-width="2"/>
		<path d="M6 4V14" stroke="#ffe0a2" stroke-width="3"/>]])
	art.bulb = {}
	for i, pair in ipairs(K.COLORS) do
		pair.color = Color(pair[1])
		local glass = [[
			<defs>
				<radialGradient id="glass" cx="47%" cy="52%" r="57%">
					<stop stop-color="#fffdd5"/><stop offset="0.28" stop-color="#fff2bc"/>
					<stop offset="0.69" stop-color="#LIGHT"/><stop offset="1" stop-color="#DARK"/>
				</radialGradient>
			</defs>
			<path d="M11 1H29C29 8 39 11 39 25C39 37 31 47 20 47S1 37 1 25C1 11 11 8 11 1Z" fill="url(#glass)" stroke="#LIGHT" stroke-width="1.8"/>
			<path d="M16 2L12 25L20 29L28 25L24 2" stroke="#fff9ad" stroke-width="1.6" fill="none"/>
			<path d="M7 23Q8 15 13 13M29 37L26 39" stroke="#fff" stroke-width="3.8" stroke-linecap="round" fill="none"/>
			<path d="M6 33Q17 51 33 34Q20 46 6 33" fill="#fff" opacity="0.68"/>]]
		glass = glass:gsub("LIGHT", pair[1]):gsub("DARK", pair[2])
		art.bulb[i] = sprite("glass_" .. i, 40, 48, glass)
	end
	art.aurora = sprite("aurora", 960, 184, [[
		<defs>
			<linearGradient id="sky" x1="0%" y1="0%" x2="0%" y2="100%">
				<stop stop-color="#4564f9" stop-opacity="0.08"/>
				<stop offset="0.42" stop-color="#42bee9" stop-opacity="0.39"/>
				<stop offset="0.8" stop-color="#41ffbd" stop-opacity="0.74"/>
				<stop offset="1" stop-color="#3ffae8" stop-opacity="0"/>
			</linearGradient>
			<linearGradient id="veil" x1="0%" y1="0%" x2="0%" y2="100%">
				<stop stop-color="#784bff" stop-opacity="0.12"/>
				<stop offset="0.68" stop-color="#a983ff" stop-opacity="0.53"/>
				<stop offset="1" stop-color="#61d6ff" stop-opacity="0"/>
			</linearGradient>
		</defs>
		<path d="M0 0H960V120C700 309 613 7 430 89S121 169 0 94Z" fill="url(#sky)"/>
		<path d="M0 0H960V130Q813 11 620 106T290 101T0 137Z" fill="url(#veil)"/>
		<path d="M0 0H960V63C756 22 665 138 513 86S182 23 0 103Z" fill="url(#sky)"/>]])
	art.icicles = sprite("icicles", 65, 38, [[
		<path d="M1 1H64L53 5L49 22L45 6L34 4L29 37L24 7L17 5L13 25L9 5Z" fill="#80bfe1" opacity=".82"/>
		<path d="M1 1H64L50 5L49 20L47 4L30 4L29 34L25 5L14 4L13 22L10 4Z" fill="#d2f3ff"/>
		<path d="M27 6L29 19M12 5L13 14M48 5L49 11" fill="none" stroke="#fff" stroke-width="1.6"/>
		<path d="M3 2Q7 0 17 2Q27 0 40 2T62 2" fill="none" stroke="#fff" stroke-width="3"/>]])
	art.ready = true
end

local function load_scene_art()
	if art.scene_ready then return end
	art.fir = sprite("fir", 200, 264, [[
		<defs>
			<linearGradient id="pine" x1="0%" y1="0%" x2="90%" y2="100%">
				<stop stop-color="#33877a"/><stop offset=".46" stop-color="#146359"/><stop offset="1" stop-color="#062e39"/>
			</linearGradient>
			<linearGradient id="ice" x1="0%" y1="0%" x2="0%" y2="100%">
				<stop stop-color="#f8ffff"/><stop offset="1" stop-color="#a0d4e4"/>
			</linearGradient>
		</defs>
		<path d="M88 206H112L116 264H84Z" fill="#613936"/>
		<path d="M91 225H99L96 264H88Z" fill="#bf7351"/>
		<g fill="url(#pine)" stroke="#07373a" stroke-width="2.4" stroke-linejoin="round">
			<path d="M100 112Q46 189 3 214L28 215L19 227Q44 226 60 216L52 232L77 225L91 239L107 226L132 235L126 222L176 229L168 218L197 215Q149 173 100 112Z"/>
			<path d="M100 77Q64 143 19 174L41 173L34 188L64 179L58 192L88 180L104 194L119 181L149 191L144 178L177 181Q136 138 100 77Z"/>
			<path d="M99 48Q69 102 37 127L54 126L46 140L77 132L72 144L98 133L118 145L116 134L149 142L143 130L164 132Q123 95 99 48Z"/>
			<path d="M100 19Q86 59 58 86L75 84L70 96L94 86L103 101L111 87L130 97L127 85L145 88Q120 61 100 19Z"/>
		</g>
		<g fill="url(#ice)">
			<path d="M100 20Q85 57 63 79Q76 83 92 66Q101 87 108 68Q119 85 140 83Q117 62 100 20Z"/>
			<path d="M40 124Q54 114 66 98Q70 108 91 103Q110 121 132 102Q148 121 160 129Q132 129 123 119Q106 135 91 118Q56 130 40 124Z"/>
			<path d="M20 171Q34 161 47 146Q67 157 80 144Q94 161 108 155Q133 164 151 151L174 178Q154 179 143 168Q123 178 107 166Q91 180 72 163Q44 175 20 171Z"/>
			<path d="M4 213Q20 203 32 189Q50 199 63 189Q91 207 111 195Q132 206 161 191Q173 203 196 214Q176 217 153 208Q132 221 116 208Q93 228 75 207Q55 217 42 204Q21 216 4 213Z"/>
		</g>
		<g stroke="#ffca66" stroke-width="2.6" fill="none" stroke-linecap="round">
			<path d="M73 73Q102 93 127 78M57 114Q102 142 144 116M39 158Q103 197 160 160M25 201Q95 244 174 205"/>
		</g>
		<g fill="#fff5b4">
			<circle cx="100" cy="84" r="3"/><circle cx="63" cy="118" r="3"/><circle cx="126" cy="124" r="3.3"/>
			<circle cx="79" cy="174" r="3.5"/><circle cx="119" cy="176" r="3"/><circle cx="149" cy="165" r="3"/>
			<circle cx="44" cy="211" r="3"/><circle cx="91" cy="223" r="3"/><circle cx="139" cy="218" r="3"/>
		</g>
		<path d="M100 1L106 14L121 16L110 26L113 41L100 34L87 41L90 26L79 16L94 14Z" fill="#ffb434" stroke="#fff2a1" stroke-width="2.4"/>
		<path d="M100 4L100 23L82 17L95 16ZM100 23L117 17L108 26L111 38ZM100 23L100 32L89 38Z" fill="#fff6af"/>]])
	art.bauble, art.present = {}, {}
	for i, swatch in ipairs(K.COLORS) do
		local glass = [[
			<defs><radialGradient id="g" cx="34%" cy="35%" r="66%">
				<stop stop-color="#fff5de"/><stop offset=".36" stop-color="#LIGHT"/><stop offset="1" stop-color="#DARK"/>
			</radialGradient></defs>
			<path d="M9 1H15V8H9Z" fill="#ffe1a0"/>
			<circle cx="12" cy="16" r="11" fill="url(#g)" stroke="#ffdb9e"/>
			<path d="M2 14Q12 23 22 14" stroke="#ffefa6" stroke-width="1.7" fill="none"/>
			<circle cx="8" cy="11" r="2" fill="#fff"/>]]
		glass = glass:gsub("LIGHT", swatch[1]):gsub("DARK", swatch[2])
		art.bauble[i] = sprite("bauble_" .. i, 24, 28, glass)
		if i == 1 or i == 3 or i == 5 then
			local box = [[
				<path fill="#DARK" d="M6 22H58V61H6Z"/>
				<path fill="#LIGHT" d="M6 33H45V59H6Z"/>
				<rect x="2" y="18" width="60" height="12" rx="3" fill="#LIGHT" stroke="#ffefdb" stroke-width="1.4"/>
				<path d="M24 18H35V61H24Z" fill="#fcb638"/>
				<path d="M25 18H28V60H25Z" fill="#fff1a8"/>
				<path d="M30 18C-7 21 16 -15 30 18C46 -14 70 17 30 18Z" stroke="#ffd971" stroke-width="5" fill="none"/>
				<path d="M10 40H16M13 37V43M35 48H41M38 45V51M15 54H19M17 52V56" stroke="#ffefc0" stroke-width="2"/>
				<circle cx="30" cy="17" r="5" fill="#fff4b7"/>]]
			box = box:gsub("LIGHT", swatch[1]):gsub("DARK", swatch[2])
			art.present[i] = sprite("gift_" .. i, 64, 64, box)
		end
	end
	local snow = [[<defs><radialGradient id="snow" cx="35%" cy="24%" r="78%">
		<stop stop-color="#fff"/><stop offset=".55" stop-color="#effaff"/><stop offset="1" stop-color="#94bddd"/>
		</radialGradient></defs>]]
	art.base = sprite("base", 106, 80, snow .. [[
		<ellipse cx="53" cy="40" rx="51" ry="38" fill="url(#snow)" stroke="#d7efff" stroke-width="2"/>
		<path d="M17 52Q41 81 87 55Q59 88 17 52" fill="#73a5c9" opacity=".48"/>]])
	art.body = sprite("body", 164, 84, snow .. [[
		<path d="M58 50L14 27L6 10M14 27L4 25M14 27L24 11M107 48L149 21L154 4M149 21L162 17M149 21L140 9" fill="none" stroke="#693e36" stroke-linecap="round" stroke-width="5"/>
		<ellipse cx="82" cy="45" rx="40" ry="35" fill="url(#snow)" stroke="#d7efff" stroke-width="2"/>
		<circle cx="78" cy="46" r="4" fill="#18324a"/><circle cx="78" cy="62" r="4" fill="#18324a"/>
		<path d="M95 25Q111 42 101 66L117 69Q126 48 110 24Z" fill="#b52448"/>
		<path d="M106 47L120 49M105 54L120 57" fill="none" stroke="#ffcf70" stroke-width="4"/>
		<path d="M52 12Q81 28 111 11L114 28Q82 44 49 27Z" fill="#e33a4b"/>
		<path d="M57 17Q76 28 106 18" stroke="#ff8864" stroke-width="3" fill="none"/>]])
	art.head = sprite("head", 90, 92, snow .. [[
		<circle cx="45" cy="58" r="30" fill="url(#snow)" stroke="#d7efff" stroke-width="2"/>
		<path d="M18 37L24 6L65 11L68 42Z" fill="#18324a"/>
		<path d="M20 25L67 30L68 40L18 35Z" fill="#e63e4d"/>
		<path d="M8 32L81 40L79 48L7 40Z" fill="#102238"/>
		<path d="M23 7Q28 1 36 4L54 5Q67 4 67 13L23 10Z" fill="#ebfaff"/>
		<path d="M58 33Q59 14 78 19L68 32Z" fill="#269869"/><circle cx="61" cy="33" r="4.3" fill="#ff6353"/>
		<circle cx="32" cy="53" r="3.2" fill="#17344a"/><circle cx="52" cy="55" r="3.2" fill="#17344a"/>
		<ellipse cx="26" cy="63" rx="5.5" ry="3" fill="#ffad9d"/><ellipse cx="58" cy="65" rx="5.5" ry="3" fill="#ffad9d"/>
		<path d="M43 56Q48 62 41 66L21 60Z" fill="#f47b2d"/>
		<path d="M33 70Q40 78 51 71" fill="none" stroke="#18324a" stroke-linecap="round" stroke-width="2.7"/>]])
	art.scene_ready = true
end

local function load_sky_art()
	if art.sky_ready then return end
	art.sled = sprite("sled", 146, 98, [[
		<path d="M22 54Q3 32 22 17L14 3L35 11L43 2L45 16Q70 21 70 53Z" fill="#308868" stroke="#1c4d48" stroke-width="2"/>
		<path d="M18 18L42 15" stroke="#ffcf60" stroke-width="4"/>
		<path d="M45 51L39 26L71 18L77 46Z" fill="#eeae44"/>
		<path d="M54 21L59 48" stroke="#fff3bc" stroke-width="5"/>
		<path d="M64 49L72 29L98 34L93 59Z" fill="#5b8ab1"/>
		<path d="M85 32L81 53" stroke="#fff1ba" stroke-width="5"/>
		<path d="M15 88H123Q142 88 140 70Q139 62 131 68M42 67L36 88M101 69L107 88" fill="none" stroke="#ffdb7c" stroke-width="5" stroke-linecap="round"/>
		<path d="M5 33Q26 26 40 49L106 54Q122 55 130 40Q127 70 107 75H38Q19 70 16 48Z" fill="#b41d42" stroke="#ffd779" stroke-width="4"/>
		<path d="M23 45Q39 60 113 58Q102 70 42 68Q30 65 23 45Z" fill="#ed4751"/>
		<path d="M70 52L73 59L82 62L73 65L70 72L67 65L58 62L67 59Z" fill="#fff5c3"/>
		<path d="M40 95H114" stroke="#ffefb9" stroke-width="1.8"/>]])
	art.deer = sprite("deer", 112, 82, [[
		<path d="M15 57L3 43Q16 42 23 50Z" fill="#fff1ca"/>
		<path d="M12 60C9 42 38 47 53 45Q66 44 69 26L76 23L84 34L72 59Q63 76 41 66Q16 73 12 60Z" fill="#b66940" stroke="#633733" stroke-width="2"/>
		<path d="M57 48Q71 42 70 29L81 33L70 57L66 52L60 60Z" fill="#fff1cf"/>
		<path d="M78 26Q57 19 57 4M65 19L50 17M73 23L70 8M81 22L89 4M87 10L98 6" fill="none" stroke="#ffde9e" stroke-linecap="round" stroke-width="3.6"/>
		<path d="M71 30L58 22Q66 17 75 24Q86 16 91 26L106 29Q113 44 83 40Q70 41 71 30Z" fill="#c17d47" stroke="#6b3f2a" stroke-width="1.8"/>
		<circle cx="85" cy="28" r="2.6" fill="#231721"/><circle cx="106" cy="30" r="4.3" fill="#ff4840"/>
		<path d="M63 40L80 46" stroke="#dc2948" stroke-width="5"/><circle cx="71" cy="45" r="4.3" fill="#ffe479"/>
		<path d="M23 54L27 53M33 57L36 56M42 51L45 51" stroke="#ffd29c" stroke-width="3" stroke-linecap="round"/>]])
	art.frost = sprite("fern", 104, 170, [[
		<defs>
			<linearGradient id="branch" x1="0%" x2="0%" y1="0%" y2="100%">
				<stop stop-color="#f9feff"/><stop offset="1" stop-color="#9adfff" stop-opacity=".2"/>
			</linearGradient>
		</defs>
		<g stroke="url(#branch)" stroke-linecap="round" fill="none">
			<path d="M53 167Q46 87 54 4M52 39L32 14M52 43L70 19M50 72L17 30M50 68L83 31M50 100L8 52M50 96L93 39M50 125L6 76M50 121L101 61M51 148L8 105M51 149L94 90" stroke-width="3.6"/>
			<path d="M37 56L33 33M30 46L15 41M64 54L66 30M71 44L91 38M30 77L23 47M21 67L5 63M73 66L78 43M67 74L91 66M36 111L30 82M24 96L3 92M70 97L75 71M81 85L100 82M31 128L26 107M73 119L92 111" stroke-width="2"/>
		</g>
		<path fill="#dcf8ff" opacity="0.62" d="M54 0L60 15L54 27L48 15ZM17 28L27 34L32 48L19 39ZM96 36L90 57L80 63L82 50ZM6 75L26 88L34 107L13 92ZM53 117L70 77L53 97L34 88Z"/>]])
	art.sky_ready = true
end

local function dashboard()
	local screen = Engine.GetUIState()
	if screen == Enum.UIState.DOTA_GAME_UI_STATE_DASHBOARD then return true end
	if screen == Enum.UIState.DOTA_GAME_UI_DOTA_INGAME or screen == Enum.UIState.DOTA_GAME_UI_STATE_LOADING_SCREEN then return false end
	return not Engine.IsInGame()
end

local function play(kind)
	if not state.menu or ui.volume:Get() == 0 then return end
	local now = state.time
	if now < (state.sounds[kind] or 0) then return end
	local path, volume, delay
	if kind == "snow" then
		path, volume, delay = "sounds/misc/snowball_target.vsnd_c", 0.13, 0.42
	elseif kind == "bells" then
		path, volume, delay = "sounds/misc/soundboard/sleighbells.vsnd_c", 0.11, 3.5
	else
		path, volume, delay = "sounds/misc/enc/tbell_" .. random(1, 8) .. ".vsnd_c", 0.17, 0.09
	end
	state.sounds[kind] = now + delay
	pcall(Engine.PlayVol, path, volume * ui.volume:Get() / 100)
end

local function weather(t)
	local gust, calm = 0, 0
	if state.menu and ui.weather:Get() then
		local phase = t % 84
		gust = smooth((phase - 14) / 8) * smooth((40 - phase) / 9)
		calm = smooth((phase - 41) / 12) * smooth((78 - phase) / 10)
	end
	local wind = 31 * sin(t * 0.43) + 13 * cos(t * 1.21) + 21 * sin(t * 0.19)
	state.density = 1 + gust * 0.72 - calm * 0.59
	state.fall = 1 + gust * 0.48 - calm * 0.26
	return (wind * (1 - 0.82 * calm) + gust * (145 + 35 * sin(t * 2.4))) * ui.wind:Get() * 0.01
end

local function edge_weight(x)
	if not state.edges then return 1 end
	return smooth((0.32 - min(x, state.w - x) / state.w) / 0.13)
end

local function sparkle(x, y, size, color, strength)
	Render.ImageCentered(art.star, Vec2(x, y), Vec2(size, size), tint(color, strength))
end

local function rotated(handle, x, y, w, h, angle, opacity)
	local c, a = cos(angle) * 0.5, sin(angle) * 0.5
	local xx, xy, yx, yy = w * c, w * a, -h * a, h * c
	Render.TexturedPoly({
		Vertex(x - xx - yx, y - xy - yy, 0, 0),
		Vertex(x + xx - yx, y + xy - yy, 1, 0),
		Vertex(x + xx + yx, y + xy + yy, 1, 1),
		Vertex(x - xx + yx, y - xy + yy, 0, 1),
	}, handle, tint(K.WHITE, opacity))
end

local function emit(x, y, vx, vy, gravity, size, life, color, star)
	local i = state.count + 1
	if i > K.MAX_PARTICLES then return end
	local p = state.fx[i] or {}
	state.fx[i], state.count = p, i
	p.x, p.y, p.vx, p.vy, p.g = x, y, vx, vy, gravity
	p.size, p.life, p.age, p.color, p.star = size, life, 0, color, star
end

local function draw_particles(dt)
	local s = state.scale
	for i = state.count, 1, -1 do
		local p = state.fx[i]
		p.age = p.age + dt
		if p.age >= p.life or p.y > state.h + p.size * s then
			state.fx[i], state.fx[state.count] = state.fx[state.count], p
			state.count = state.count - 1
		else
			p.vy = p.vy + p.g * dt
			p.x = p.x + p.vx * dt * s
			p.y = p.y + p.vy * dt * s
			local f = 1 - p.age / p.life
			local size = p.size * s * (0.4 + f * 0.6)
			if p.star == "ribbon" then
				local turn = p.age * 14 + p.vx
				Render.Line(Vec2(p.x, p.y), Vec2(p.x + sin(turn) * size, p.y + cos(turn) * size),
					tint(p.color, min(1, f * 3)), 2.8 * s)
			elseif p.star == "trail" then
				Render.Line(Vec2(p.x, p.y), Vec2(p.x - p.vx * s * 0.045, p.y - p.vy * s * 0.045),
					tint(p.color, f), size)
				Render.FilledCircle(Vec2(p.x, p.y), size, tint(K.WHITE, f), 0, 1, 6)
			elseif p.star then
				sparkle(p.x, p.y, size, p.color, f)
			else
				Render.FilledCircle(Vec2(p.x, p.y), size, tint(p.color, f), 0, 1, 8)
			end
		end
	end
end

local function make_bank()
	local w, h, s = state.w, state.h, state.scale
	local n = min(320, math.ceil(w / (10 * s)))
	local bank = { step = w / n, crest = {}, elapsed = 0, powder = 0, quad = {} }
	bank.crest[1] = Vec2(-6 * s, h + 8 * s)
	bank.crest[2] = Vec2(-6 * s, h)
	for i = 0, n do
		local x = w * i / n
		local u = 1 - abs((i % 48) / 24 - 1)
		local pos = x / s
		local mound = 0.70 + 0.16 * sin(pos * 0.014 + 1.7) + 0.105 * cos(pos * 0.031) + 0.04 * sin(pos * 0.069)
		local weight = unit(mound) * edge_weight(x)
		bank[i + 1] = {
			x = x, u = u, weight = weight, depth = 9 * s * weight,
			base = Vertex(x, h + 4 * s, u, 1), phase = random() * 6.28,
		}
		bank.crest[i + 3] = Vec2(x, h)
	end
	bank.crest[n + 4] = Vec2(w + 6 * s, h)
	bank.crest[n + 5] = Vec2(w + 6 * s, h + 8 * s)
	state.bank = bank
end

local function deposit(bank, center, amount)
	for i = max(1, center - 3), min(#bank, center + 3) do
		local d = (i - center) * 0.25
		local b = bank[i]
		b.depth = b.depth + amount * (1 - d * d) ^ 3
	end
end

local function brush(bank, x, y, r, dx, power)
	local removed = 0
	local first = max(1, math.ceil((x - r) / bank.step) + 1)
	local last = min(#bank, math.floor((x + r) / bank.step) + 1)
	local s, left, floor = bank.scale or state.scale, bank.left or 0, bank.floor or state.h
	local force = power or 1
	for i = first, last do
		local b = bank[i]
		local d = (b.x - x) / r
		local arc = max(0, 1 - d * d)
		local limit = max(0, floor - y - r * math.sqrt(arc))
		if b.depth > limit then
			local top = floor - b.depth
			local take = (b.depth - limit) * unit(force * (0.45 + 0.55 * arc))
			removed = removed + take / s
			bank.powder = bank.powder + take / s
			b.depth = max(limit, b.depth - take)
			if bank.powder >= 12 then
				bank.powder = bank.powder % 12
				local vx = d * 87 + max(-85, min(85, dx / s * 3)) + random() * 50 - 25
				emit(left + b.x, top, vx, -55 - random() * 128, 440, 1 + random() * 2.4, 0.34 + random() * 0.38, K.WHITE)
			end
		end
	end
	if removed >= 6 then play("snow") end
end

local function sweep(bank, height)
	if not state.mx then return end
	local x, y = state.mx, state.my
	local ox, oy = state.prev_x or x, state.prev_y or y
	if x == ox and y == oy then return end
	local radius = bank.radius or ui.brush:Get() * 0.34
	local floor = bank.floor or state.h
	if max(y, oy) + radius * 0.65 < floor - height or min(y, oy) > floor + radius then return end
	local dx, dy = x - ox, y - oy
	local power = (ui.brush_power:Get() * 0.01) * 0.55
	local steps = min(128, math.ceil(math.sqrt(dx * dx + dy * dy) / (radius * 0.42)))
	for i = 1, steps do
		brush(bank, ox + dx * i / steps - (bank.left or 0), oy + dy * i / steps, radius, dx, power)
	end
end

local function settle(bank, height, dt)
	bank.elapsed = bank.elapsed + dt
	local diffusion = 0
	if bank.elapsed >= 1 / 30 then
		diffusion = min(0.18, bank.elapsed * 1.5)
		bank.elapsed = 0
	end
	local prev = bank[1].depth
	for i, b in ipairs(bank) do
		local next_depth = (bank[i + 1] or b).depth
		local depth = b.depth + diffusion * (prev + next_depth - b.depth * 2)
		prev = b.depth
		b.depth = min(height * b.weight, depth)
	end
end

local function draw_bank(dt)
	local bank, w, h, s = state.bank, state.w, state.h, state.scale
	local height = ui.height:Get()
	settle(bank, height, dt)
	sweep(bank, height)

	local surface = tint(K.WHITE, 0.93)
	local points, quad = bank.crest, bank.quad
	for i, b in ipairs(bank) do
		local y = h - b.depth + 3 * s * (1 - smooth(b.depth / (4 * s)))
		if not b.top or abs(b.draw_y - y) > 0.05 then
			points[i + 2]:Set(b.x, y)
			b.top = Vertex(b.x, y, b.u, 0)
			b.draw_y = y
		end
		if i > 1 then
			local left = bank[i - 1]
			if left.depth + b.depth > 0.5 then
				quad[1], quad[2], quad[3], quad[4] = left.top, b.top, b.base, left.base
				Render.TexturedPoly(quad, art.snow, surface)
			end
		end
	end
	points[2]:Set(-6 * s, points[3].y)
	points[#points - 1]:Set(w + 6 * s, points[#points - 2].y)
	Render.PolyLine(points, tint(K.ICE, 0.52), 4.5 * s)
	Render.PolyLine(points, tint(K.WHITE, 0.98), 2.4 * s)
	for i = 3, #bank, 3 do
		local b = bank[i]
		if b.depth > 10 * s then
			local twinkle = max(0, sin(state.time * 2.5 + b.phase)) ^ 18
			if twinkle > 0.06 then sparkle(b.x, b.draw_y + 4 * s, (6 + 8 * twinkle) * s, K.WHITE, twinkle) end
		end
	end
	if ui.sign:Get() then
		local center = bank[math.floor(#bank * 0.5)]
		local vis = center and smooth((center.depth - 14 * s) / (16 * s)) or 0
		if vis > 0.02 then
			if not art.font then art.font = Render.LoadFont("Inter", Enum.FontCreate.FONTFLAG_ANTIALIAS, Enum.FontWeight.BOLD) end
			local text = L("wm_sign_text")
			local size = max(12 * s, min(24 * s, center.depth * 0.48))
			local measure = Render.TextSize(art.font, size, text)
			local tx = w * 0.5 - measure.x * 0.5
			local ty = h - center.depth * 0.5 - measure.y * 0.5 + 1.5 * s
			Render.Text(art.font, size, text, Vec2(tx, ty + s), tint(K.WHITE, 0.72 * vis))
			Render.Text(art.font, size, text, Vec2(tx, ty - 0.8 * s), tint(Color(64, 102, 152), 0.52 * vis))
			Render.Text(art.font, size, text, Vec2(tx, ty), tint(Color(196, 46, 58), 0.88 * vis))
		end
	end
end

local function spawn_flake(f, scatter)
	local s = state.scale
	if state.edges then
		local band = random() * 0.34
		f.x = (random() < 0.5 and band or (1 - band)) * state.w
	else
		f.x = random() * state.w
	end
	f.y = scatter and random() * state.h or -s * (12 + random() * 48)
	f.vx, f.vy = 0, 0
	f.depth = random() ^ 1.4
	f.phase = random() * math.pi * 2
	f.spin = (random() < 0.5 and -1 or 1) * (0.28 + random() * 0.65)
	f.speed = (44 + 104 * f.depth + random() * 34) * s
	f.crystal = f.depth > 0.62 and random() < 0.28
	f.size = (f.crystal and (10 + 10 * random()) or (0.8 + f.depth * 1.85)) * s
end

local function catch_flake(cap, x, old_y, y, depth)
	if not cap or x < cap.left or x > cap.left + cap.width then return false end
	if y < cap.floor - cap.height or old_y > cap.floor then return false end
	local index = math.floor((x - cap.left) / cap.step + 1.5)
	local ridge = cap.floor - cap[index].depth
	if old_y > ridge or y < ridge then return false end
	deposit(cap, index, cap.scale * (1 + 1.9 * depth))
	return true
end

local function draw_snow(dt, wind, cap)
	local flakes, bank, s = state.flakes, state.bank, state.scale
	local w, h, t = state.w, state.h, state.time
	local flake_mul = ui.snow_size:Get() * 0.01
	local edge_mul = state.edges and 0.72 or 1
	local count = min(620, math.floor(218 * (w / h) / (16 / 9) * ui.density:Get() / 100 * state.density * edge_mul))
	for i = #flakes, count + 1, -1 do flakes[i] = nil end
	local mx, my = state.mx, state.my
	local drag = math.exp(-3.8 * dt)
	local radius = 86 * s
	local dx = mx and max(-radius, min(radius, mx - (state.prev_x or mx))) or 0
	local dy = my and max(-radius, min(radius, my - (state.prev_y or my))) or 0
	for i = 1, count do
		local f = flakes[i]
		if not f then
			f = {}
			spawn_flake(f, true)
			flakes[i] = f
		end
		local d = f.depth
		f.vx, f.vy = f.vx * drag, f.vy * drag
		if mx then
			local rx, ry = f.x - mx, f.y - my
			local falloff = 1 - (rx * rx + ry * ry) / (radius * radius)
			if falloff > 0 then
				local push = falloff * falloff
				f.vx = f.vx + push * (rx * dt * 13 + dx * 1.6)
				f.vy = f.vy + push * (ry * dt * 13 + dy * 1.6 - 120 * s * dt)
			end
		end
		local flutter = sin(t * (0.8 + d) + f.phase)
		local speed = wind * (0.55 + d) + flutter * (8 + 18 * d)
		f.x = (f.x + (speed * s + f.vx) * dt) % w
		local old_y = f.y
		f.y = f.y + (f.speed * state.fall * (1 + flutter * 0.09) + f.vy) * dt
		local col = bank and max(1, min(#bank, math.floor(f.x / bank.step + 1.5)))
		local ground = bank and h - bank[col].depth or h + 12 * s
		if cap and edge_weight(f.x) > 0.1 and catch_flake(cap, f.x, old_y, f.y, d) then
			spawn_flake(f, false)
		elseif f.y >= ground then
			if bank then deposit(bank, col, s * (1.75 + 3.2 * d)) end
			spawn_flake(f, false)
		elseif f.y > -12 * s then
			local a = (0.31 + 0.53 * d) * (0.9 + flutter * 0.1) * edge_weight(f.x)
			if a > 0.01 then
				local pos = Vec2(f.x, f.y)
				local rsize = f.size * flake_mul
				if f.crystal then
					local size = rsize * (0.89 + flutter * 0.11)
					rotated(art.crystal, f.x, f.y, size, size, t * (f.spin or 0.4) + f.phase, a)
				elseif d > 0.88 then
					Render.CircleGradient(pos, 2.4 * rsize, tint(K.ICE, 0), tint(K.WHITE, 0.62 * a))
					Render.FilledCircle(pos, rsize * 0.72, tint(K.WHITE, a), 0, 1, 10)
				else
					Render.FilledCircle(pos, rsize, tint(d > 0.4 and K.WHITE or K.ICE, a), 0, 1, 8)
				end
			end
		end
	end
end

local function make_lights(w, s, edges, trim)
	local lights = { arcs = {}, bulbs = {}, pops = 0, scale = s, edges = edges, trim = trim }
	local arcs = edges and 2 or min(8, max(2, math.floor(w / (480 * s) + 0.5)))
	local span = edges and w * 0.264 or w / arcs
	local count = min(12, max(4, math.floor(span / (60 * s) + 0.5)))
	for j = 1, arcs do
		local x = edges and (j - 1) * (w - span) or (j - 1) * span
		local sag = s * ((edges or trim) and 0.7 or (j % 2 == 0 and 1 or 0.84))
		lights.arcs[j] = { x = x, span = span, sag = sag }
		for i = 1, count do
			local u = (i - 0.5) / count
			local index = #lights.bulbs + 1
			lights.bulbs[index] = {
				x0 = x + span * u, y0 = (6 + 160 * u * (1 - u)) * sag,
				drop = (i % 2 == 0 and 8 or 15) * s,
				size = (index % 3 == 0 and 10.5 or 8.8) * s,
				hover = 0, back = -1, phase = index * 1.87,
			}
		end
	end
	return lights
end

local function pop_bulb(lights, bulb)
	local t = state.time
	bulb.back = t + K.RETURN_TIME
	bulb.hover = 0
	lights.pops = lights.pops + 1
	if state.menu and not lights.trim and lights.pops % 5 == 0 and ui.aurora:Get() then state.aurora_at = t end
	play("glass")
	for _, other in ipairs(lights.bulbs) do
		local distance = (other.x0 - bulb.x0) / lights.scale
		if abs(distance) < 210 then
			other.kick = (distance < 0 and -1 or 1) * (1 - abs(distance) / 210) * 11
			other.hit = t
		end
	end
	for i = 1, 23 do
		local angle = i * 2.4 + random() * 0.45
		local speed = 42 + random() * 158
		local color = i % 3 == 0 and K.GOLD or (i % 5 == 0 and K.WHITE or bulb.color)
		local star = i % 3 == 0
		emit(bulb.x, bulb.y, cos(angle) * speed, sin(angle) * speed - 36, 276,
			star and 11 + random() * 9 or 1.3 + random() * 1.8, 0.4 + random() * 0.53, color, star)
	end
end

local function draw_aurora()
	if not ui.aurora:Get() then
		state.aurora_at, state.aurora_next, preview.aurora = nil, nil, false
		return
	end
	local t = state.time
	if not state.aurora_next then state.aurora_next = t + random(68, 102) end
	if preview.aurora then
		preview.aurora = false
		state.aurora_at = t
		state.aurora_next = t + random(85, 118)
	elseif not state.aurora_at and t >= state.aurora_next then
		state.aurora_at = t
		state.aurora_next = t + random(85, 118)
	end
	if not state.aurora_at then return end
	local age = t - state.aurora_at
	if age >= K.AURORA_TIME then
		state.aurora_at = nil
		return
	end
	local w, h = state.w, state.h
	local a = smooth(age / 0.85) * smooth((K.AURORA_TIME - age) / 1.9)
	local sky = tint(K.WHITE, 0.86 * a)
	local prev_top, prev_bottom
	for i = 0, 40 do
		local f = i / 40
		local u = f * 0.72 + 0.14 + 0.126 * sin(age * 0.72 + f * 2)
		local height = h * (0.20 + 0.04 * sin(f * 14 + age * 1.7)) * edge_weight(w * f)
		local top, bottom = Vertex(w * f, -2, u, 0), Vertex(w * f, height, u, 1)
		if i > 0 and (height > 0 or edge_weight(w * (i - 1) / 40) > 0) then
			Render.TexturedPoly({ prev_top, top, bottom, prev_bottom }, art.aurora, sky)
		end
		prev_top, prev_bottom = top, bottom
		local k = sin(f * 178 + age * 2.7)
		if height > 0 and k > 0 then
			local y = height * (0.43 + 0.28 * sin(i * 9.3 + age * 0.3))
			sparkle(f * w, y, (4 + 12 * k) * state.scale, K.WHITE, a * k)
		end
	end
end

local function over_bulb(b, x, y)
	if not x or not b.x or state.alpha < 0.1 or state.time < b.back + 0.1 then return false end
	local dx, dy = x - b.x, y - b.y
	local r = b.size * 1.55
	return dx * dx + dy * dy <= r * r
end

local function pop_at(lights, x, y)
	if not lights or not ui.pop:Get() then return false end
	for _, b in ipairs(lights.bulbs) do
		if over_bulb(b, x, y) then
			b.burst_x, b.burst_y = b.x, b.y
			pop_bulb(lights, b)
			return true
		end
	end
	return false
end

local function draw_lights(lights, dt, wind, left, top, alpha)
	local s, t = lights.scale, state.time
	local palette = K.PALETTES[ui.palette:Get() + 1]
	local can_pop = ui.pop:Get()
	local white, cord = tint(K.WHITE, alpha), tint(K.CORD, 0.98 * alpha)
	for i, arc in ipairs(lights.arcs) do
		Render.Image(art.wire, Vec2(left + arc.x - 0.5, top), Vec2(arc.span + 1, arc.sag * 52), white)
		if i > 1 or lights.edges then
			local joint = lights.edges and i == 1 and arc.x + arc.span or arc.x
			Render.ImageCentered(art.sprig, Vec2(left + joint, top + 10 * s), Vec2(59 * s, 25 * s), white)
		end
	end
	if lights.trim then
		local end_arc = lights.arcs[#lights.arcs]
		local size = Vec2(54 * s, 23 * s)
		Render.ImageCentered(art.sprig, Vec2(left, top + 7 * s), size, white)
		Render.ImageCentered(art.sprig, Vec2(left + end_arc.x + end_arc.span, top + 7 * s), size, white)
	end
	local socket_size = Vec2(10 * s, 7.5 * s)
	local ease = 1 - math.exp(-16 * dt)
	for i, b in ipairs(lights.bulbs) do
		local id = palette[(i - 1) % #palette + 1]
		local color = K.COLORS[id].color
		local swing = sin(t * 1.8 + b.phase) * 1.35 + wind * 0.043
		if b.hit then
			local age = t - b.hit
			swing = swing + b.kick * sin(13 * age) * math.exp(-3.2 * age)
			if age > 2.4 then b.hit = nil end
		end
		local x = left + b.x0 + swing * s
		local socket_y = top + b.y0 + b.drop + 2 * s
		Render.Line(Vec2(left + b.x0, top + b.y0), Vec2(x, socket_y), cord, 2 * s)
		local age = t - b.back
		if age >= 0 then
			b.x, b.y, b.color = x, socket_y + 3 * s + 1.18 * b.size, color
			local target = can_pop and over_bulb(b, state.mx, state.my) and 1 or 0
			b.hover = b.hover + (target - b.hover) * ease
			local u = min(1, age / 0.42) - 1
			local grow = 1 + 2.7 * u ^ 3 + 1.7 * u ^ 2
			local r = b.size * grow * (1 + b.hover * 0.23)
			local center = Vec2(x, socket_y + 3 * s + 1.18 * r)
			local wave = 0.5 + 0.5 * sin(t * 2.35 - i * 0.77)
			local glint = max(0, sin(t * 1.7 + b.phase)) ^ 24
			if r > 0.25 then
				Render.CircleGradient(center, r * (3.4 + wave), tint(color, 0), tint(color, (0.32 + 0.23 * wave + 0.24 * b.hover) * alpha))
				Render.CircleGradient(center, r * 1.87, tint(color, 0), tint(color, 0.77 * alpha))
				Render.ImageCentered(art.bulb[id], center, Vec2(r * 2, r * 2.4), tint(K.WHITE, unit(0.82 + 0.18 * wave + b.hover) * alpha))
				if glint + b.hover > 0.05 then
					sparkle(x - 0.68 * r, center.y - 0.52 * r, r * 1.6, K.WHITE, unit(glint + b.hover) * alpha)
				end
			end
		elseif age + K.RETURN_TIME < 0.36 then
			local f = (age + K.RETURN_TIME) / 0.36
			local p = Vec2(b.burst_x, b.burst_y)
			Render.Circle(p, (10 + 31 * f) * s, tint(color, (1 - f) ^ 2), 2 * s)
			sparkle(p.x, p.y, (1 - f) * 42 * s, K.WHITE, (1 - f) ^ 2)
		end
		Render.ImageCentered(art.socket, Vec2(x, socket_y), socket_size, white)
	end
end

local function ground(x)
	local bank = state.bank
	if not bank then return state.h end
	local b = bank[max(1, min(#bank, math.floor(x / bank.step + 1.5)))]
	return state.h - b.depth, b
end

local function inside(x, y, cx, cy, radius)
	if not x or not cx then return false end
	return (x - cx) ^ 2 + (y - cy) ^ 2 <= radius * radius
end

local function scatter(x, y, color, count, spread)
	for i = 1, count do
		local speed = (0.25 + 0.75 * random()) * spread
		emit(x, y, cos(i * 2.4) * speed, sin(i * 2.4) * speed - 70, 350,
			1.2 + random() * 2.3, 0.42 + random() * 0.52, color)
	end
end

local function draw_tree(dt, wind)
	if not ui.tree:Get() then
		state.tree = nil
		return
	end
	local s, t = state.scale, state.time
	local tree = state.tree
	if not tree then
		tree = { angle = 0, velocity = 0, toys = {} }
		for i = 1, #K.TOYS do tree.toys[i] = { back = -1 } end
		state.tree = tree
	end
	local x = 112 * s
	local y = state.h - (state.h - ground(x)) * 0.76
	local target = wind * 0.00014 + 0.009 * sin(t * 1.42)
	if state.mx and abs(state.mx - x) < 121 * s and state.my > y - 282 * s then
		target = target + (x - state.mx) / (1250 * s)
		local impulse = (state.mx - (state.prev_x or state.mx)) / s
		tree.velocity = tree.velocity + max(-0.65, min(0.65, impulse * 0.006))
	end
	tree.velocity = (tree.velocity + (target - tree.angle) * 75 * dt) * math.exp(-5.4 * dt)
	tree.angle = max(-0.18, min(0.18, tree.angle + tree.velocity * dt))
	local a, c = sin(tree.angle), cos(tree.angle)
	rotated(art.fir, x + 132 * s * a, y - 132 * s * c, 200 * s, 264 * s, tree.angle, 1)
	local sx, sy = x + 242 * s * a, y - 242 * s * c
	tree.star_x, tree.star_y = sx, sy
	local star_hover = inside(state.mx, state.my, sx, sy, 22 * s)
	Render.CircleGradient(Vec2(sx, sy), (star_hover and 54 or 43) * s, tint(K.GOLD, 0), tint(K.GOLD, (star_hover and 0.68 or 0.5) + 0.13 * sin(t * 3)))
	sparkle(sx, sy, (16 + (star_hover and 6 or 0) + 5 * sin(t * 3)) * s, K.WHITE, 0.96)
	local palette = K.PALETTES[ui.palette:Get() + 1]
	for i, at in ipairs(K.TOYS) do
		local toy = tree.toys[i]
		if toy.falling then
			toy.vy = toy.vy + 570 * dt
			toy.x, toy.y = toy.x + toy.vx * dt * s, toy.y + toy.vy * dt * s
			rotated(art.bauble[toy.id], toy.x, toy.y, 17 * s, 20 * s, t * 9, 1)
			if toy.y + 7 * s >= ground(toy.x) then
				toy.falling = false
				scatter(toy.x, toy.y, K.ICE, 12, 88)
			end
		elseif t >= toy.back then
			toy.id = palette[(i - 1) % #palette + 1]
			local wobble = 0.17 * sin(t * 3.2 + i) - tree.velocity * 0.42
			toy.x = x + (at[1] * c - at[2] * a + 8 * sin(wobble)) * s
			toy.y = y + (at[1] * a + at[2] * c) * s
			local hover = inside(state.mx, state.my, toy.x, toy.y, 13 * s)
			local size = smooth((t - toy.back) / 0.42) * (hover and 1.24 or 1) * s
			if size > 0 then
				rotated(art.bauble[toy.id], toy.x, toy.y, 17 * size, 20 * size, wobble, 1)
				if hover then sparkle(toy.x - 6 * s, toy.y - 5 * s, 16 * s, K.WHITE, 1) end
			end
		end
	end
end

local function draw_man(dt)
	if not state.bank or not ui.snowman:Get() then
		state.man = nil
		return
	end
	local s = state.scale
	local x = (state.tree and 278 or 89) * s
	local floor, b = ground(x)
	local man = state.man or { growth = 0, supply = 0 }
	state.man = man
	man.x, man.y = x, floor + 9 * s
	man.supply = max(man.supply, unit(1.52 * b.depth / max(1, ui.height:Get() * b.weight)))
	man.growth = min(man.supply, man.growth + dt / 14)
	local step = man.growth * 3
	local base, body, head = smooth(step), smooth(step - 1), smooth(step - 2)
	local function layer(image, w, h, up, size)
		if size < 0.01 then return end
		Render.ImageCentered(image, Vec2(x, man.y - (up + h * size * 0.5) * s),
			Vec2(w * size * s, h * size * s), tint(K.WHITE, 1))
	end
	layer(art.base, 106, 80, 0, base)
	layer(art.body, 164, 84, 51, body)
	layer(art.head, 90, 92, 113, head)
	man.height = (80 * base + 55 * body + 70 * head) * s
	if head > 0.9 and inside(state.mx, state.my, x, man.y - 136 * s, 58 * s) then
		sparkle(x + 24 * s, man.y - 178 * s, 15 * s, K.GOLD, 0.95)
	end
end

local function draw_gifts(dt)
	if not state.bank or not ui.gifts:Get() then
		state.gifts = nil
		return
	end
	local t, s = state.time, state.scale
	local gifts = state.gifts or { due = t + 7 + random() * 4 }
	state.gifts = gifts
	if t >= gifts.due and #gifts < 2 then
		local f = 0.29 + random() * 0.43
		if gifts[1] and abs(gifts[1].u - f) < 0.13 then f = gifts[1].u > 0.5 and 0.34 or 0.67 end
		gifts[#gifts + 1] = {
			u = f, y = -44 * s, speed = 80, born = t, id = K.BOXES[random(1, #K.BOXES)],
		}
		gifts.due = t + 20 + random() * 14
	end
	for i = #gifts, 1, -1 do
		local box = gifts[i]
		local age = t - box.born
		local fade = unit((48 - age) / 2)
		if fade == 0 then
			table.remove(gifts, i)
		else
			if not box.landed then
				box.x = box.u * state.w + 23 * s * sin(age * 2.4)
				box.speed = min(296, box.speed + 97 * dt)
				box.y = box.y + box.speed * s * dt
				if box.y >= ground(box.x) - 19 * s then
					box.landed = t
					scatter(box.x, box.y + 17 * s, K.ICE, 16, 105)
					play("snow")
				end
			end
			if box.landed then
				local elapsed = t - box.landed
				box.y = ground(box.x) - (19 + 10 * abs(sin(elapsed * 12)) * math.exp(-5 * elapsed)) * s
			end
			local hover = inside(state.mx, state.my, box.x, box.y, 32 * s)
			local size = (hover and 61 or 53) * s
			local tilt = box.landed and 0 or 0.27 * sin(age * 2.4)
			rotated(art.present[box.id], box.x, box.y, size, size, tilt, fade)
			sparkle(box.x + size * 0.34, box.y - size * 0.35, (10 + 5 * sin(4 * age)) * s, K.GOLD, fade)
		end
	end
end

local function interact_at(x, y)
	if state.alpha < 0.1 then return false end
	if ui.lights:Get() and pop_at(state.lights, x, y) then return true end
	if not state.menu then return false end
	local s, t = state.scale, state.time
	if state.gifts and ui.gifts:Get() then
		for i, box in ipairs(state.gifts) do
			if inside(x, y, box.x, box.y, 31 * s) then
				table.remove(state.gifts, i)
				for k = 1, 58 do
					local color = K.COLORS[random(1, #K.COLORS)].color
					emit(box.x, box.y, random(-190, 190), random(-374, -135), 405,
						random(6, 14), 1.05 + random() * 0.75, color, "ribbon")
				end
				for k = 1, 10 do
					local angle = k * 0.628 + random() * 0.3
					local speed = 60 + random() * 140
					emit(box.x, box.y, cos(angle) * speed, sin(angle) * speed - 90, 180,
						12 + random() * 10, 0.55 + random() * 0.45, k % 2 == 0 and K.GOLD or K.WHITE, true)
				end
				emit(box.x, box.y, 0, 0, 0, 56, 0.34, K.GOLD, true)
				play("bells")
				return true
			end
		end
	end
	local man = state.man
	if man and man.height > 15 * s and ui.snowman:Get() and state.bank then
		local dx, up = abs(x - man.x) / s, (man.y - y) / s
		local radius = up < 66 and 50 * smooth(man.growth * 3) or (up < 135 and 41 or 32)
		if dx <= radius and up >= 0 and up * s <= man.height then
			for i = 1, 8 do
				scatter(man.x + random(-22, 22) * s, man.y - man.height * i / 9, i % 2 == 0 and K.WHITE or K.ICE, 12, 180)
			end
			brush(state.bank, man.x, state.h, max(63 * s, ui.height:Get()), 0)
			state.man = nil
			play("snow")
			return true
		end
	end
	if state.tree and ui.tree:Get() then
		if inside(x, y, state.tree.star_x, state.tree.star_y, 22 * s) then
			state.tree.velocity = state.tree.velocity + (random() < 0.5 and -0.45 or 0.45)
			for k = 1, 18 do
				local angle = k * 0.349 + random() * 0.15
				local speed = 55 + random() * 135
				emit(state.tree.star_x, state.tree.star_y, cos(angle) * speed, sin(angle) * speed - 20, 120,
					10 + random() * 12, 0.55 + random() * 0.45, k % 3 == 0 and K.WHITE or K.GOLD, true)
			end
			if state.lights then
				for i, other in ipairs(state.lights.bulbs) do
					other.kick = (i % 2 == 0 and 1 or -1) * 7
					other.hit = t
				end
			end
			play("glass")
			return true
		end
		for _, toy in ipairs(state.tree.toys) do
			if not toy.falling and t > toy.back + 0.1 and inside(x, y, toy.x, toy.y, 13 * s) then
				toy.back, toy.falling = t + 7, true
				toy.vx, toy.vy = toy.x < 112 * s and -37 or 56, -76
				state.tree.velocity = state.tree.velocity + (toy.x < 112 * s and -0.5 or 0.5)
				scatter(toy.x, toy.y, K.GOLD, 7, 75)
				play("glass")
				return true
			end
		end
	end
	return false
end

local function cursor_distance(x, y)
	if not state.mx then return math.huge end
	local ox, oy = state.prev_x or state.mx, state.prev_y or state.my
	local dx, dy = state.mx - ox, state.my - oy
	local u = unit(((x - ox) * dx + (y - oy) * dy) / max(1, dx * dx + dy * dy))
	return (x - ox - dx * u) ^ 2 + (y - oy - dy * u) ^ 2
end

local function draw_frost(dt)
	if not ui.frost:Get() then
		state.frost = nil
		return
	end
	local s = state.scale
	local frost = state.frost
	if not frost then
		frost = {}
		for corner = 0, 3 do
			local sx, sy = corner % 2 == 0 and 1 or -1, corner < 2 and 1 or -1
			local cx, cy = sx == 1 and 0 or state.w, sy == 1 and 0 or state.h
			for i = 0, 14 do
				local phi = 0.06 + (i % 5) * 0.36 + random() * 0.13
				local vx, vy = sx * cos(phi), sy * sin(phi)
				local length = (i < 5 and 93 or 55) * s * (0.74 + 0.4 * random())
				local r = (12 + math.floor(i / 5) * 53 + random() * 13) * s
				local angle = math.atan(vy, vx) + math.pi * 0.5 + (random() - 0.5) * 0.56
				frost[#frost + 1] = {
					x = cx + vx * r * 1.36, y = cy + vy * r, angle = angle, size = length,
					growth = i < 5 and 0.38 or 0, delay = i * 0.76, rate = 0.07 + random() * 0.06,
				}
			end
		end
		state.frost = frost
	end
	for _, twig in ipairs(frost) do
		if cursor_distance(twig.x, twig.y) < (61 * s) ^ 2 then
			twig.clearing = true
			twig.delay = state.time + 3.2
		end
		if twig.clearing then
			twig.growth = max(0, twig.growth - 14 * dt)
			twig.clearing = twig.growth > 0
		elseif state.time > twig.delay then
			twig.growth = min(1, twig.growth + dt * twig.rate)
		end
		local f = smooth(twig.growth)
		if f > 0.015 then
			local size = twig.size * (0.35 + 0.65 * f)
			Render.CircleGradient(Vec2(twig.x, twig.y), size * 0.86, tint(K.ICE, 0), tint(K.ICE, 0.14 * f))
			rotated(art.frost, twig.x, twig.y, size * 0.65, size, twig.angle, 0.67 * f)
		end
	end
end

local function draw_deer(x, y, s, stride)
	local hoof = tint(K.LEG, 1)
	for i = 1, 4 do
		local front = i > 2
		local phase = stride + (i % 2) * 1.4
		local hip = x + (front and 6 or -19) * s
		local knee = hip + (front and 1 or -1) * (5 + 6 * sin(phase)) * s
		local foot = knee + (front and 1 or -1) * (6 + 6 * sin(phase - 1.3)) * s
		local joint = Vec2(knee, y + (17 + 3 * cos(phase)) * s)
		Render.Line(Vec2(hip, y + 9 * s), joint, hoof, 3.2 * s)
		Render.Line(joint, Vec2(foot, y + (24 + 3 * cos(phase)) * s), hoof, 2.6 * s)
	end
	Render.ImageCentered(art.deer, Vec2(x, y), Vec2(74 * s, 54 * s), tint(K.WHITE, 1))
	Render.CircleGradient(Vec2(x + 33 * s, y - 7 * s), 10 * s, tint(K.COLORS[1].color, 0), tint(K.COLORS[1].color, 0.8))
end

local function draw_sleigh()
	if not ui.sleigh:Get() then
		state.sleigh = nil
		return
	end
	local t, s = state.time, state.scale
	local flight = state.sleigh or { start = t + random(34, 57) }
	state.sleigh = flight
	local age = t - flight.start
	if age < 0 then return end
	if age >= 12 then
		flight.start, flight.rang = t + random(100, 169), false
		return
	end
	if not flight.rang then
		play("bells")
		flight.rang = true
	end
	local x = -270 * s + (state.w + 400 * s) * age / 12
	local y = state.h * (0.25 - 0.068 * sin(age * math.pi / 12)) + 15 * s * sin(age * 1.58)
	for i = 1, 16 do
		local px = x - (45 + 8.5 * i) * s
		local py = y + (26 + 0.9 * i + sin(age * 3 + i * 4.3) * 8) * s
		sparkle(px, py, s * (6 + 4 * sin(age * 6 + i)), K.GOLD, (17 - i) / 17)
	end
	local last = Vec2(x + 31 * s, y + s)
	for i = 1, 2 do
		local stride = age * 8 + i * 1.35
		local dx, dy = x + (11 + i * 81) * s, y - (9 * i + 4 * cos(stride)) * s
		local collar = Vec2(dx + 10 * s, dy + 3 * s)
		local middle = Vec2((last.x + collar.x) / 2, (last.y + collar.y) / 2 + 9 * s)
		Render.Line(last, middle, tint(K.GOLD, 0.92), 1.6 * s)
		Render.Line(middle, collar, tint(K.GOLD, 0.92), 1.6 * s)
		draw_deer(dx, dy, s, stride)
		last = collar
	end
	rotated(art.sled, x, y, 99 * s, 66 * s, -0.07 + 0.045 * sin(age * 3), 1)
end

local celebrated

local function calendar()
	local date = os.date("*t")
	local year = date.year
	local seconds = date.hour * 3600 + date.min * 60 + date.sec
	if date.yday == 1 and seconds < 60 then return 0, year end
	if os.time then
		local midnight = os.time({ year = year + 1, month = 1, day = 1, hour = 0, min = 0, sec = 0 })
		if midnight then return max(0, midnight - os.time()) end
	end
	local leap = year % 4 == 0 and (year % 100 ~= 0 or year % 400 == 0)
	return ((leap and 366 or 365) - date.yday + 1) * 86400 - seconds
end

local function launch(duration)
	local t = state.time
	state.show = { due = t, finish = t + duration, rockets = {} }
	play("bells")
end

local function draw_fireworks()
	local show = state.show
	if not show then return end
	local t, s = state.time, state.scale
	if t >= show.due and t < show.finish then
		show.rockets[#show.rockets + 1] = {
			born = t, duration = 0.71 + random() * 0.38, x = state.w * (0.17 + random() * 0.66),
			y = state.h * (0.22 + random() * 0.32), drift = random(-105, 105) * s,
			color = K.COLORS[random(1, #K.COLORS)].color,
		}
		show.due = t + 0.39 + 0.49 * random()
	end
	for i = #show.rockets, 1, -1 do
		local rocket = show.rockets[i]
		local f = (t - rocket.born) / rocket.duration
		if f < 1 then
			local x = rocket.x - rocket.drift * (1 - f)
			local y = rocket.y + (state.h - rocket.y) * (1 - f) ^ 1.65
			local prev = max(0, f - 0.055)
			local tail = Vec2(rocket.x - rocket.drift * (1 - prev), rocket.y + (state.h - rocket.y) * (1 - prev) ^ 1.65)
			Render.Line(tail, Vec2(x, y), tint(K.GOLD, 0.78), 1.8 * s)
			sparkle(x, y, 14 * s, K.WHITE, 1)
		else
			local speed = random(145, 242)
			for k = 1, 62 do
				local angle = k * 2.4 + random() * 0.05
				local v = speed * (k % 3 == 0 and 0.56 or 1) * (0.87 + random() * 0.19)
				local color = k % 3 == 0 and K.GOLD or rocket.color
				emit(rocket.x, rocket.y, cos(angle) * v, sin(angle) * v - 38, 139,
					1.7 + random() * 1.3, 0.94 + random() * 0.82, color, "trail")
			end
			emit(rocket.x, rocket.y, 0, 0, 0, 62, 0.32, K.WHITE, true)
			table.remove(show.rockets, i)
		end
	end
	if t >= show.finish and #show.rockets == 0 then state.show = nil end
end

local function draw_cursor_trail()
	if not ui.cursor:Get() or not state.mx or not state.prev_x then return end
	local dx, dy = state.mx - state.prev_x, state.my - state.prev_y
	local step = math.sqrt(dx * dx + dy * dy)
	if step < 1 then return end
	local spacing = 24 * state.scale
	local dist = (state.trail_dist or 0) + step
	if dist >= spacing then
		local n = min(4, math.floor(dist / spacing))
		state.trail_dist = dist - n * spacing
		for i = 1, n do
			local f = i / n
			local px = state.prev_x + dx * f + (random() - 0.5) * 10 * state.scale
			local py = state.prev_y + dy * f + (random() - 0.5) * 10 * state.scale
			local color = random(1, 5) == 1 and K.GOLD or (random(1, 2) == 1 and K.WHITE or K.ICE)
			emit(px, py, (random() - 0.5) * 28, -14 + random() * 34, 42,
				7 + random() * 7, 0.38 + random() * 0.28, color, true)
		end
	else
		state.trail_dist = dist
	end
end

local function draw_holiday(now)
	if not ui.year:Get() then
		state.show, state.clock, preview.fireworks = nil, nil, false
		return
	end
	local clock = state.clock or { due = 0 }
	state.clock = clock
	if now >= clock.due then
		clock.due = now + 0.25
		local ok, remaining, january = pcall(calendar)
		if ok then
			clock.left = remaining
			if january and january ~= celebrated then
				celebrated = january
				launch(30)
			end
		end
	end
	if preview.fireworks then
		preview.fireworks = false
		launch(8)
	end
	draw_fireworks()
	if not clock.left and not state.show then return end
	local label
	if state.show or clock.left == 0 then
		label = L("wm_greeting")
	else
		local left = clock.left
		local days, hours, mins, secs = left // 86400, left // 3600 % 24, left // 60 % 60, left % 60
		if days > 0 then
			label = string.format(L("wm_days"), days, hours, mins, secs)
		else
			label = string.format(L("wm_hours"), hours, mins, secs)
		end
	end
	if not art.font then art.font = Render.LoadFont("Inter", Enum.FontCreate.FONTFLAG_ANTIALIAS, Enum.FontWeight.BOLD) end
	local s = max(0.82, state.scale)
	local size = (state.show and 17 or 13) * s
	local measure = Render.TextSize(art.font, size, label)
	local x, y = state.w * 0.5, (state.lights and 112 or 27) * s
	local w, h = measure.x * 0.5 + 24 * s, 14 * s
	Render.FilledRect(Vec2(x - w, y - h), Vec2(x + w, y + h), tint(K.NIGHT, 0.75), h)
	sparkle(x - w + 13 * s, y, 11 * s, K.GOLD, 0.95)
	sparkle(x + w - 13 * s, y, 11 * s, K.GOLD, 0.95)
	Render.Text(art.font, size, label, Vec2(x - measure.x / 2, y - measure.y / 2), tint(state.show and K.GOLD or K.WHITE, 1))
end

local function make_cap(width, scale, height)
	local n = min(180, max(12, math.ceil(width / (8 * scale))))
	local cap = { elapsed = 0, powder = 0, quad = {}, flakes = {} }
	for i = 0, n do
		local u = i / n
		local corners = (2 * u - 1) ^ 4
		local weight = 0.62 + 0.16 * sin(21 * u) + 0.11 * cos(39 * u) + 0.07 * sin(73 * u)
		weight = unit(weight + 0.3 * corners) * smooth(min(i, n - i) / 2.5)
		cap[i + 1] = {
			weight = weight, depth = weight * height * 0.54, phase = random() * 6.28,
			u = 1 - abs((i % 40) / 20 - 1),
		}
	end
	return cap
end

local function prepare_panel(open)
	if not ui.panel:Get() then
		state.panel = nil
		return
	end
	if not open then
		if state.panel then state.panel.shown = false end
		return
	end
	local pos, size = Menu.Pos(), Menu.Size()
	local alpha = unit(Menu.Alpha())
	if size.x < 80 or size.y < 40 or alpha < 0.01 then return end
	local p = state.panel or {}
	state.panel = p
	local s = max(0.65, min(2, Menu.Scale() / 100))
	local w = size.x - 12 * s
	local left, bottom = pos.x + 6 * s, pos.y + size.y
	p.moving = not p.shown or left ~= p.left or pos.y ~= p.top or w ~= p.w or bottom ~= p.bottom
	p.left, p.top, p.w, p.bottom, p.scale = left, pos.y, w, bottom, s
	p.shown, p.alpha = true, alpha

	local height = ui.cap:Get()
	if height > 0 then
		local cap = p.cap
		if not cap or abs(#cap - 1 - min(180, w / (8 * s))) > 8 then
			local previous = cap
			cap = make_cap(w, s, height)
			if previous then
				for i, b in ipairs(cap) do
					local j = 1 + math.floor((i - 1) * (#previous - 1) / (#cap - 1) + 0.5)
					b.depth = previous[j].depth
				end
			end
			p.cap = cap
		end
		cap.width, cap.left, cap.floor, cap.scale = w, left, pos.y + s, s
		cap.height, cap.step, cap.radius = height, w / (#cap - 1), 22 * s
		if p.moving or not cap[1].x then
			for i, b in ipairs(cap) do b.x = (i - 1) * cap.step end
		end
	else
		p.cap = nil
	end

	local strip_y = bottom - s
	local space = state.h - bottom
	if space < 54 * s and pos.y - height > 76 * s then
		strip_y = pos.y - height - 71 * s
		space = 71 * s
	end
	local lamp_scale = min(0.76 * s, space / 77)
	if ui.trim:Get() and lamp_scale >= 0.38 then
		if not p.lights or p.light_width ~= w or p.lights.scale ~= lamp_scale then
			local previous = p.lights
			p.lights = make_lights(w, lamp_scale, false, true)
			p.light_width = w
			if previous then
				for i, b in ipairs(p.lights.bulbs) do
					local old = previous.bulbs[i]
					if old then b.back, b.burst_x, b.burst_y = old.back, old.burst_x, old.burst_y end
				end
			end
		end
		p.strip_y = strip_y
	else
		p.lights = nil
	end
	return p
end

local function panel_snow(p, dt, wind)
	local cap, s, a = p.cap, p.scale, p.alpha
	local w, floor = cap.width, cap.floor
	local amount = min(38, math.ceil(w / (48 * s) * ui.density:Get() / 100))
	for i = 1, amount do
		local f = cap.flakes[i]
		if not f then
			f = { x = random() * w, y = -random() * 108 * s, speed = 26 + random() * 42, size = 0.8 + random() * 0.9 }
			cap.flakes[i] = f
		end
		f.x = (f.x + (wind * 0.23 + 9 * sin(i + state.time)) * dt * s) % w
		f.y = f.y + f.speed * dt * s
		local col = max(1, min(#cap, math.floor(f.x / cap.step + 1.5)))
		if f.y >= -cap[col].depth then
			deposit(cap, col, 1.5 * s)
			f.x, f.y = random() * w, -(93 + random() * 26) * s
		else
			local fade = smooth((f.y / s + 108) / 44)
			Render.FilledCircle(Vec2(cap.left + f.x, floor + f.y), f.size * s, tint(K.ICE, a * 0.86 * fade), 0, 1, 8)
		end
	end
	settle(cap, cap.height, dt)
	if not p.moving and not state.down and state.mx and state.my <= floor + 1 then
		sweep(cap, cap.height)
	end

	local fill, rim = tint(K.WHITE, 0.98 * a), tint(K.WHITE, 0.94 * a)
	local quad = cap.quad
	for i, b in ipairs(cap) do
		local x, y = cap.left + b.x, floor - b.depth
		if b.base_x ~= x or b.base_y ~= floor then
			b.base = Vertex(x, floor, b.u, 1)
			b.base_x, b.base_y, b.draw_y = x, floor, nil
		end
		if not b.draw_y or abs(b.draw_y - y) > 0.05 then
			b.draw_y = y
			b.top, b.ridge = Vertex(x, y, b.u, 0), Vec2(x, y)
		end
		if i > 1 then
			local prev = cap[i - 1]
			if prev.depth + b.depth > 0.8 then
				quad[1], quad[2], quad[3], quad[4] = prev.top, b.top, b.base, prev.base
				Render.TexturedPoly(quad, art.snow, fill)
				Render.Line(prev.ridge, b.ridge, rim, 1.7 * s)
			end
		end
	end
	for i = 3, #cap, 4 do
		local b = cap[i]
		local flash = max(0, sin(state.time * 2.1 + b.phase)) ^ 18
		if b.depth > 4 * s and flash > 0.06 then
			sparkle(cap.left + b.x, b.draw_y + 1.5 * s, (6 + 8 * flash) * s, K.WHITE, flash * a)
		end
	end
	if p.bottom < state.h - 6 * s then
		local size = Vec2(49 * s, 29 * s)
		local ice = tint(K.ICE, a * 0.9)
		Render.Image(art.icicles, Vec2(p.left + 5 * s, p.bottom - s), size, ice)
		Render.Image(art.icicles, Vec2(p.left + p.w - 54 * s, p.bottom - s), size, ice)
		local g1 = max(0, sin(state.time * 2.3 + 0.6)) ^ 20
		local g2 = max(0, sin(state.time * 2.3 + 3.1)) ^ 20
		if g1 > 0.08 then sparkle(p.left + 26 * s, p.bottom + 20 * s, (7 + 7 * g1) * s, K.WHITE, g1 * a) end
		if g2 > 0.08 then sparkle(p.left + p.w - 33 * s, p.bottom + 20 * s, (7 + 7 * g2) * s, K.WHITE, g2 * a) end
	end
end

local function draw_panel(p, dt, wind, pressed)
	if p.cap then panel_snow(p, dt, wind) end
	if p.lights then
		draw_lights(p.lights, dt, wind * 0.35, p.left, p.strip_y, p.alpha)
		if pressed and p.alpha > 0.4 and pop_at(p.lights, state.mx, state.my) then return true end
	end
	return false
end

local function read_pointer(open)
	local down = Input.IsKeyDown(Enum.ButtonCode.KEY_MOUSE1, true)
	local pressed = open and down and state.down == false
	state.down = down
	state.prev_x, state.prev_y = state.mx, state.my
	state.mx, state.my = nil, nil
	if Input.IsPopupOpen() or (not open and Input.IsInputCaptured()) then return end
	local x, y = Input.GetCursorPos()
	if x < 0 or y < 0 or x > state.w or y > state.h then return end
	if open then
		local pos, size = Menu.Pos(), Menu.Size()
		if x >= pos.x and x <= pos.x + size.x and y >= pos.y and y <= pos.y + size.y then return end
	end
	state.mx, state.my = x, y
	return pressed
end

local function reset()
	if state.w then state = {} end
end

local function render()
	local menu = dashboard()
	local mode = menu and 1 or ui.match:Get()
	if not menu then preview.fireworks, preview.aurora = false, false end
	local open = Menu.Opened()
	local hidden = mode == 2
	if hidden and not (open and ui.panel:Get()) then
		reset()
		return
	end
	local screen = Render.ScreenSize()
	if screen.x < 1 or screen.y < 1 then
		reset()
		return
	end
	load_art()
	if menu then
		load_scene_art()
		load_sky_art()
	end
	local now = chronos.nanotime()
	local edges = mode == 0
	if screen.x ~= state.w or screen.y ~= state.h or edges ~= state.edges or menu ~= state.menu or hidden ~= state.hidden then
		state = {
			w = screen.x, h = screen.y, scale = max(0.5, min(screen.x / 1440, screen.y / 1080)),
			edges = edges, menu = menu, hidden = hidden, last = now, time = 0,
			flakes = {}, fx = {}, count = 0, sounds = {},
		}
	end
	local dt = min(0.08, max(0, now - state.last))
	state.last = now
	state.time = state.time + dt
	local t = state.time
	state.alpha = ui.opacity:Get() * 0.01 * smooth(t / 0.52)
	local wind = weather(t)
	local panel = prepare_panel(open)
	local pressed = read_pointer(open)
	if hidden then
		if panel then draw_panel(panel, dt, wind, pressed) end
		draw_particles(dt)
		return
	end

	if (menu or mode == 1) and ui.banks:Get() then
		if not state.bank then make_bank() end
	else
		state.bank = nil
	end
	if ui.lights:Get() then
		if not state.lights then state.lights = make_lights(state.w, state.scale, edges, false) end
	else
		state.lights = nil
	end

	if menu then
		draw_aurora()
		draw_frost(dt)
		draw_sleigh()
		draw_cursor_trail()
	end
	draw_snow(dt, wind, panel and not panel.moving and panel.cap)
	if menu then
		draw_tree(dt, wind)
		draw_man(dt)
	end
	if state.bank then draw_bank(dt) end
	if menu then
		draw_gifts(dt)
		draw_holiday(now)
	end
	if state.lights then draw_lights(state.lights, dt, wind, 0, 0, 1) end
	local handled = panel and draw_panel(panel, dt, wind, pressed)
	if pressed and not handled then interact_at(state.mx, state.my) end
	draw_particles(dt)
end

local script = {}
local claimed = false

function script.OnKeyEvent(data)
	if data.key ~= Enum.ButtonCode.KEY_MOUSE1 then return true end
	if data.event == Enum.EKeyEvent.EKeyEvent_KEY_UP then
		local pass = not claimed
		claimed = false
		return pass
	end
	if data.event ~= Enum.EKeyEvent.EKeyEvent_KEY_DOWN then return true end
	claimed = false
	if not state.w or state.hidden or not ui.enable:Get() or Menu.Opened() or Input.IsInputCaptured() or Input.IsPopupOpen() then return true end
	if state.menu ~= dashboard() then return true end
	state.down = true
	local x, y = Input.GetCursorPos()
	if interact_at(x, y) and state.menu then
		claimed = true
		return false
	end
	return true
end

local draw_error
function script.OnFrame()
	if not ui.enable:Get() then
		reset()
		return
	end
	local ok, err = pcall(render)
	if not ok then
		reset()
		if ui.debug:Get() and err ~= draw_error then
			draw_error = err
			Log.Write("[Winter Mode] " .. tostring(err))
		end
	end
end

return script
