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
		sk_group_main = "Sakura Mode",
		sk_group_decor = "Decorations",
		sk_enable = "Enable",
		sk_enable_tip = "Start drifting sakura petals in the menu and in game",
		sk_gear_view = "Display",
		sk_opacity = "Opacity",
		sk_opacity_tip = "Adjust the overall transparency of the scene",
		sk_petal_size = "Petal size",
		sk_petal_size_tip = "Scale petals and blossoms in the menu and in game",
		sk_debug = "Log errors",
		sk_debug_tip = "Write a drawing error to debug.log once",
		sk_match = "During a match",
		sk_match_tip = "Keep only petals and lanterns while playing",
		sk_edges = "Edges",
		sk_full = "Full screen",
		sk_hide = "Hide",
		sk_density = "Petals",
		sk_density_tip = "More petals form deeper drifts faster",
		sk_wind = "Breeze",
		sk_wind_tip = "Strength of the spring wind gusts",
		sk_lanterns = "Paper lanterns",
		sk_lanterns_tip = "Click a lantern to ring it and send a wish lantern up",
		sk_gear_lanterns = "Lanterns",
		sk_palette = "Palette",
		sk_palette_tip = "Change petal and lantern colors",
		sk_hanami = "Hanami",
		sk_yozakura = "Yozakura",
		sk_momo = "Peach spring",
		sk_whitetea = "White tea",
		sk_click_fx = "Click to sway",
		sk_click_fx_tip = "In a match, clicks still pass through to the game",
		sk_banks = "Petal drifts",
		sk_banks_tip = "Main menu only. Gently brush fallen petals with the mouse",
		sk_gear_banks = "Fallen petals",
		sk_height = "Maximum depth",
		sk_height_tip = "Limit how high the petal drifts grow",
		sk_brush = "Brush size",
		sk_brush_tip = "Width of the cursor brush",
		sk_brush_power = "Brush strength",
		sk_brush_power_tip = "How gently petals move aside per pass",
		sk_panel = "Umbrella window",
		sk_panel_tip = "Decorates the open Umbrella menu frame",
		sk_gear_panel = "Window decorations",
		sk_cap = "Top petal depth",
		sk_cap_tip = "Set to zero to leave only the corner lanterns",
		sk_trim = "Window lanterns",
		sk_trim_tip = "Uses the same palette and click behavior",
		sk_group_weather = "Main menu atmosphere",
		sk_group_scene = "Main menu scene",
		sk_weather = "Hanafubuki gusts",
		sk_weather_tip = "Calm air alternates with lush petal flurries",
		sk_cursor = "Petal cursor trail",
		sk_cursor_tip = "Leave soft blush sparkles behind your mouse",
		sk_moon = "Spring moon",
		sk_moon_tip = "Soft glowing moon with mist in the upper corner",
		sk_volume = "Chime volume",
		sk_volume_tip = "Wind chimes and soft clicks.\nSet to zero to mute",
		sk_branch = "Sakura branch",
		sk_branch_tip = "Move the cursor across the branch to shake loose petals",
		sk_toro = "Stone lantern",
		sk_toro_tip = "Warm garden lantern on the petal drift.\nClick for a golden spark flare",
		sk_wish = "Floating lanterns",
		sk_wish_tip = "Glowing sky lanterns occasionally drift upward",
		sk_gear_wish = "Wish lanterns",
		sk_launch = "Release a lantern",
		sk_launch_tip = "Send a glowing wish lantern up right now",
		sk_fireflies = "Light motes",
		sk_fireflies_tip = "Warm glowing particles drifting near the ground",
	},
	ru = {
		sk_group_main = "Сакура",
		sk_group_decor = "Украшения",
		sk_enable = "Включить",
		sk_enable_tip = "Запустить падающие лепестки сакуры в меню и в игре",
		sk_gear_view = "Отображение",
		sk_opacity = "Непрозрачность",
		sk_opacity_tip = "Общая прозрачность всей сцены",
		sk_petal_size = "Размер лепестков",
		sk_petal_size_tip = "Масштаб лепестков и соцветий в меню и в матче",
		sk_debug = "Запись ошибок",
		sk_debug_tip = "Записать ошибку отрисовки в лог один раз",
		sk_match = "В матче",
		sk_match_tip = "В игре остаются только лепестки и фонарики",
		sk_edges = "По краям",
		sk_full = "На весь экран",
		sk_hide = "Скрыть",
		sk_density = "Густота",
		sk_density_tip = "Чем больше лепестков, тем быстрее растут насыпи",
		sk_wind = "Ветер",
		sk_wind_tip = "Сила весенних порывов ветра",
		sk_lanterns = "Фонарики",
		sk_lanterns_tip = "Кликни по фонарику, чтобы качнуть его и пустить огонек вверх",
		sk_gear_lanterns = "Фонарики",
		sk_palette = "Палитра",
		sk_palette_tip = "Цвета лепестков, ветки и свечения",
		sk_hanami = "Ханами",
		sk_yozakura = "Ночная сакура",
		sk_momo = "Персиковая весна",
		sk_whitetea = "Белый чай",
		sk_click_fx = "Реакция на клик",
		sk_click_fx_tip = "В матче клик продолжает уходить в игру",
		sk_banks = "Ковер из лепестков",
		sk_banks_tip = "В главном меню мягко раздвигай лепестки курсором",
		sk_gear_banks = "Лепестки внизу экрана",
		sk_height = "Макс. высота",
		sk_height_tip = "До какой высоты скапливаются лепестки",
		sk_brush = "Размер кисти",
		sk_brush_tip = "Ширина следа курсора",
		sk_brush_power = "Сила смахивания",
		sk_brush_power_tip = "Сколько лепестков уходит за одно движение",
		sk_panel = "Окно Umbrella",
		sk_panel_tip = "Украшает рамку открытого меню Umbrella",
		sk_gear_panel = "Украшения окна",
		sk_cap = "Слой сверху",
		sk_cap_tip = "Поставь ноль, чтобы оставить только фонарики",
		sk_trim = "Фонарики на окне",
		sk_trim_tip = "Используют ту же палитру и реакцию на клик",
		sk_group_weather = "Атмосфера в меню",
		sk_group_scene = "Сцена в меню",
		sk_weather = "Порывы ханафубуки",
		sk_weather_tip = "Спокойный ветер сменяется вихрем лепестков",
		sk_cursor = "След за курсором",
		sk_cursor_tip = "Нежные розовые искры при движении мыши",
		sk_moon = "Весенняя луна",
		sk_moon_tip = "Мягкая луна с дымкой в верхнем углу",
		sk_volume = "Громкость звона",
		sk_volume_tip = "Мягкий перезвон при кликах.\nНа нуле звуки выключены",
		sk_branch = "Ветка сакуры",
		sk_branch_tip = "Проведи курсором по ветке, чтобы стряхнуть лепестки",
		sk_toro = "Каменный фонарь",
		sk_toro_tip = "Садовый фонарь торо в лепестках.\nКлик дает теплую вспышку искр",
		sk_wish = "Небесные фонарики",
		sk_wish_tip = "Иногда вверх уплывают теплые бумажные фонарики",
		sk_gear_wish = "Фонарики желаний",
		sk_launch = "Запустить фонарик",
		sk_launch_tip = "Отправить светящийся фонарик прямо сейчас",
		sk_fireflies = "Огоньки света",
		sk_fireflies_tip = "Теплые плавающие огоньки у земли",
	},
})

local UI = localization.WrapLibrary(Menu)
local chronos = require("chronos")
local ui = {}
local launch_wish = false

do
	local section = UI.Find("Changer", "Main") or UI.Create("Changer", "Main")
	local tab = section:Create("Sakura Mode")
	tab:Icon("\u{f1bb}")
	local page = tab:Create("Settings")
	local main = page:Create("sk_group_main", Enum.GroupSide.Left)
	local decor = page:Create("sk_group_decor", Enum.GroupSide.Right)

	ui.enable = main:Switch("sk_enable", false, "\u{f011}")
	ui.enable:ToolTip("sk_enable_tip")
	local view = ui.enable:Gear("sk_gear_view")
	ui.opacity = view:Slider("sk_opacity", 20, 100, 100, "%d%%")
	ui.opacity:Icon("\u{f043}")
	ui.opacity:ToolTip("sk_opacity_tip")
	ui.petal_size = view:Slider("sk_petal_size", 70, 150, 100, "%d%%")
	ui.petal_size:Icon("\u{f065}")
	ui.petal_size:ToolTip("sk_petal_size_tip")
	ui.debug = view:Switch("sk_debug", false, "\u{f188}")
	ui.debug:ToolTip("sk_debug_tip")

	ui.match = main:Combo("sk_match", { "sk_edges", "sk_full", "sk_hide" }, 0)
	ui.match:Icon("\u{f11b}")
	ui.match:ToolTip("sk_match_tip")
	ui.density = main:Slider("sk_density", 20, 200, 105, "%d%%")
	ui.density:Icon("\u{f4d8}")
	ui.density:ToolTip("sk_density_tip")
	ui.wind = main:Slider("sk_wind", 0, 200, 85, "%d%%")
	ui.wind:Icon("\u{f72e}")
	ui.wind:ToolTip("sk_wind_tip")

	ui.lanterns = decor:Switch("sk_lanterns", true, "\u{f0eb}")
	ui.lanterns:ToolTip("sk_lanterns_tip")
	local lgear = ui.lanterns:Gear("sk_gear_lanterns")
	ui.palette = lgear:Combo("sk_palette", { "sk_hanami", "sk_yozakura", "sk_momo", "sk_whitetea" }, 0)
	ui.palette:Icon("\u{f53f}")
	ui.palette:ToolTip("sk_palette_tip")
	ui.click_fx = lgear:Switch("sk_click_fx", true, "\u{f245}")
	ui.click_fx:ToolTip("sk_click_fx_tip")

	ui.banks = decor:Switch("sk_banks", true, "\u{f7cf}")
	ui.banks:ToolTip("sk_banks_tip")
	local bgear = ui.banks:Gear("sk_gear_banks")
	ui.height = bgear:Slider("sk_height", 12, 96, 36, "%d px")
	ui.height:Icon("\u{f338}")
	ui.height:ToolTip("sk_height_tip")
	ui.brush = bgear:Slider("sk_brush", 24, 180, 72, "%d px")
	ui.brush:Icon("\u{f1ce}")
	ui.brush:ToolTip("sk_brush_tip")
	ui.brush_power = bgear:Slider("sk_brush_power", 10, 100, 35, "%d%%")
	ui.brush_power:Icon("\u{f55d}")
	ui.brush_power:ToolTip("sk_brush_power_tip")

	ui.panel = decor:Switch("sk_panel", true, "\u{f2d0}")
	ui.panel:ToolTip("sk_panel_tip")
	local wgear = ui.panel:Gear("sk_gear_panel")
	ui.cap = wgear:Slider("sk_cap", 0, 32, 18, "%d px")
	ui.cap:Icon("\u{f338}")
	ui.cap:ToolTip("sk_cap_tip")
	ui.trim = wgear:Switch("sk_trim", true, "\u{f0eb}")
	ui.trim:ToolTip("sk_trim_tip")

	local weather = page:Create("sk_group_weather", Enum.GroupSide.Left)
	local scene = page:Create("sk_group_scene", Enum.GroupSide.Right)
	ui.weather = weather:Switch("sk_weather", true, "\u{f740}")
	ui.weather:ToolTip("sk_weather_tip")
	ui.cursor = weather:Switch("sk_cursor", true, "\u{f0d0}")
	ui.cursor:ToolTip("sk_cursor_tip")
	ui.moon = weather:Switch("sk_moon", true, "\u{f186}")
	ui.moon:ToolTip("sk_moon_tip")
	ui.volume = weather:Slider("sk_volume", 0, 100, 18, "%d%%")
	ui.volume:Icon("\u{f028}")
	ui.volume:ToolTip("sk_volume_tip")

	ui.branch = scene:Switch("sk_branch", true, "\u{f1bb}")
	ui.branch:ToolTip("sk_branch_tip")
	ui.toro = scene:Switch("sk_toro", true, "\u{f6be}")
	ui.toro:ToolTip("sk_toro_tip")
	ui.wish = scene:Switch("sk_wish", true, "\u{f005}")
	ui.wish:ToolTip("sk_wish_tip")
	local wishgear = ui.wish:Gear("sk_gear_wish")
	ui.launch = wishgear:Button("sk_launch", function() launch_wish = true end)
	ui.launch:Icon("\u{f0aa}")
	ui.launch:ToolTip("sk_launch_tip")
	ui.fireflies = scene:Switch("sk_fireflies", true, "\u{f0e7}")
	ui.fireflies:ToolTip("sk_fireflies_tip")
end

local function refresh_disabled()
	local on = ui.enable:Get()
	ui.opacity:Disabled(not on)
	ui.petal_size:Disabled(not on)
	ui.debug:Disabled(not on)
	ui.match:Disabled(not on)
	ui.density:Disabled(not on)
	ui.wind:Disabled(not on)
	ui.lanterns:Disabled(not on)
	ui.panel:Disabled(not on)
	ui.cap:Disabled(not on or not ui.panel:Get())
	ui.trim:Disabled(not on or not ui.panel:Get())
	local lit = ui.lanterns:Get() or (ui.panel:Get() and ui.trim:Get())
	ui.palette:Disabled(not on or not lit)
	ui.click_fx:Disabled(not on or not lit)
	ui.banks:Disabled(not on)
	ui.height:Disabled(not on or not ui.banks:Get())
	ui.brush:Disabled(not on or not ui.banks:Get())
	ui.brush_power:Disabled(not on or not ui.banks:Get())
	ui.weather:Disabled(not on)
	ui.cursor:Disabled(not on)
	ui.moon:Disabled(not on)
	ui.volume:Disabled(not on)
	ui.branch:Disabled(not on)
	ui.toro:Disabled(not on)
	ui.wish:Disabled(not on)
	ui.launch:Disabled(not on or not ui.wish:Get())
	ui.fireflies:Disabled(not on)
end

ui.enable:SetCallback(refresh_disabled, true)
ui.lanterns:SetCallback(refresh_disabled)
ui.banks:SetCallback(refresh_disabled)
ui.panel:SetCallback(refresh_disabled)
ui.trim:SetCallback(refresh_disabled)
ui.wish:SetCallback(refresh_disabled)

local K = {
	WHITE = Color(255, 252, 250),
	GOLD = Color(255, 224, 166),
	AMBER = Color(255, 186, 118),
	CORD = Color(58, 28, 36),
	BLOSSOM_PALETTES = {
		{ Color(255, 186, 206), Color(255, 214, 226), Color(255, 240, 245), Color(242, 134, 168) },
		{ Color(224, 152, 208), Color(244, 192, 226), Color(188, 126, 212), Color(255, 228, 244) },
		{ Color(255, 192, 166), Color(255, 222, 198), Color(255, 244, 232), Color(248, 152, 138) },
		{ Color(255, 246, 248), Color(246, 228, 234), Color(235, 244, 240), Color(255, 255, 255) },
	},
	LANTERN_GLOW = {
		Color(255, 146, 134),
		Color(255, 178, 108),
		Color(255, 162, 122),
		Color(255, 212, 178),
	},
	MOON_COLORS = {
		Color(255, 234, 238),
		Color(226, 214, 255),
		Color(255, 234, 214),
		Color(246, 250, 250),
	},
	BANK_TINTS = {
		Color(255, 214, 228),
		Color(226, 186, 228),
		Color(255, 218, 202),
		Color(250, 244, 246),
	},
	MAX_PARTICLES = 320,
	MAX_WISH = 5,
	MAX_FIREFLIES = 22,
	WOOD_NODES = {
		{ 88, 36 }, { 148, 52 }, { 210, 62 }, { 268, 54 },
		{ 326, 62 }, { 382, 46 }, { 174, 88 }, { 246, 98 },
		{ 306, 92 }, { 64, 72 },
	},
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
	return Render.LoadSvgString(svg, Vec2(w * 2, h * 2), "sakura_mode_v1_" .. id)
end

local function sparkle(x, y, size, color, strength)
	Render.ImageCentered(art.spark, Vec2(x, y), Vec2(size, size), tint(color, strength))
end

local function rotated(handle, x, y, w, h, angle, opacity, color)
	local c, a = cos(angle) * 0.5, sin(angle) * 0.5
	local xx, xy, yx, yy = w * c, w * a, -h * a, h * c
	Render.TexturedPoly({
		Vertex(x - xx - yx, y - xy - yy, 0, 0),
		Vertex(x + xx - yx, y + xy - yy, 1, 0),
		Vertex(x + xx + yx, y + xy + yy, 1, 1),
		Vertex(x - xx + yx, y - xy + yy, 0, 1),
	}, handle, tint(color or K.WHITE, opacity))
end

local function load_art()
	if art.ready then return end
	art.spark = sprite("spark", 32, 32, [[
		<path fill="#fff" d="M16 0C18 13 19 14 32 16C19 18 18 19 16 32C14 19 13 18 0 16C13 14 14 13 16 0Z"/>]])
	art.petal_a = sprite("petal_a", 32, 32, [[
		<defs>
			<radialGradient id="pa" cx="48%" cy="68%" r="65%">
				<stop stop-color="#ffffff"/><stop offset="0.55" stop-color="#ffdbe6"/><stop offset="1" stop-color="#f29cb8"/>
			</radialGradient>
		</defs>
		<path d="M16 30C6 24 4 11 12 4L16 9L20 4C28 11 26 24 16 30Z" fill="url(#pa)"/>
		<path d="M16 28Q15 19 16 12" stroke="#fff" stroke-width="1.3" opacity="0.7" fill="none"/>]])
	art.petal_b = sprite("petal_b", 32, 32, [[
		<defs>
			<linearGradient id="pb" x1="0%" y1="0%" x2="100%" y2="100%">
				<stop stop-color="#fff8fa"/><stop offset="0.6" stop-color="#ffd2e0"/><stop offset="1" stop-color="#e98aa8"/>
			</linearGradient>
		</defs>
		<path d="M15 29C7 21 6 9 13 3Q16 8 18 5C26 9 27 20 15 29Z" fill="url(#pb)"/>]])
	art.blossom = sprite("blossom", 48, 48, [[
		<defs>
			<radialGradient id="fl" cx="50%" cy="50%" r="55%">
				<stop stop-color="#ffeff4"/><stop offset="0.7" stop-color="#ffc3d6"/><stop offset="1" stop-color="#ee8dac"/>
			</radialGradient>
		</defs>
		<g fill="url(#fl)">
			<path d="M24 23C17 15 17 5 22 2L24 5L26 2C31 5 31 15 24 23Z"/>
			<path d="M24 23C17 15 17 5 22 2L24 5L26 2C31 5 31 15 24 23Z" transform="rotate(72 24 24)"/>
			<path d="M24 23C17 15 17 5 22 2L24 5L26 2C31 5 31 15 24 23Z" transform="rotate(144 24 24)"/>
			<path d="M24 23C17 15 17 5 22 2L24 5L26 2C31 5 31 15 24 23Z" transform="rotate(216 24 24)"/>
			<path d="M24 23C17 15 17 5 22 2L24 5L26 2C31 5 31 15 24 23Z" transform="rotate(288 24 24)"/>
		</g>
		<circle cx="24" cy="24" r="4.2" fill="#d95c84"/>
		<g fill="#ffe296">
			<circle cx="24" cy="18.2" r="1.4"/><circle cx="29.4" cy="22.1" r="1.4"/>
			<circle cx="27.3" cy="28.6" r="1.4"/><circle cx="20.7" cy="28.6" r="1.4"/>
			<circle cx="18.6" cy="22.1" r="1.4"/>
		</g>]])
	art.bank = sprite("bank", 192, 64, [[
		<defs>
			<linearGradient id="pk" x1="0%" y1="0%" x2="0%" y2="100%">
				<stop stop-color="#ffffff"/><stop offset="0.22" stop-color="#ffeef3"/>
				<stop offset="0.58" stop-color="#ffd0df"/><stop offset="1" stop-color="#e39bb4" stop-opacity="0.9"/>
			</linearGradient>
		</defs>
		<rect width="192" height="64" fill="url(#pk)"/>
		<ellipse cx="32" cy="19" rx="10" ry="5" fill="#fff" opacity="0.55" transform="rotate(-14 32 19)"/>
		<ellipse cx="86" cy="31" rx="11" ry="5.5" fill="#f3a6c0" opacity="0.4" transform="rotate(11 86 31)"/>
		<ellipse cx="148" cy="24" rx="12" ry="5" fill="#fff" opacity="0.5" transform="rotate(-9 148 24)"/>
		<ellipse cx="52" cy="48" rx="12" ry="5" fill="#f4b1c8" opacity="0.45" transform="rotate(16 52 48)"/>
		<ellipse cx="122" cy="50" rx="14" ry="5.5" fill="#fff" opacity="0.42" transform="rotate(-12 122 50)"/>
		<path d="M0 40C38 35 72 22 126 30S172 41 192 38V64H0Z" fill="#d97f9e" opacity="0.2"/>]])
	art.wire = sprite("wire", 480, 44, [[
		<g fill="none">
			<path d="M0 5Q240 66 480 5" stroke="#2c131c" stroke-width="4.2"/>
			<path d="M0 4Q240 65 480 4" stroke="#6d3a49" stroke-width="2.2"/>
		</g>]])
	art.lantern = sprite("lantern", 48, 68, [[
		<defs>
			<radialGradient id="glow" cx="50%" cy="46%" r="54%">
				<stop stop-color="#fff8d6"/><stop offset="0.45" stop-color="#ffd0a8"/>
				<stop offset="0.82" stop-color="#e3565f"/><stop offset="1" stop-color="#a82c42"/>
			</radialGradient>
		</defs>
		<path d="M24 0V8" stroke="#47232c" stroke-width="2.6"/>
		<rect x="15" y="7" width="18" height="5" rx="2" fill="#3a1c24"/>
		<ellipse cx="24" cy="29" rx="16" ry="19" fill="url(#glow)" stroke="#8c263b" stroke-width="1.4"/>
		<g fill="none" stroke="#9e2f44" stroke-width="1" opacity="0.45">
			<path d="M9 22Q24 27 39 22M8 29Q24 35 40 29M10 36Q24 41 38 36"/>
		</g>
		<ellipse cx="18" cy="21" rx="3.4" ry="7" fill="#fffbe8" opacity="0.55" transform="rotate(14 18 21)"/>
		<rect x="16" y="45" width="16" height="5" rx="2" fill="#3a1c24"/>
		<path d="M24 50L20 66M24 50L24 67M24 50L28 66" stroke="#d94c5f" stroke-width="1.8" stroke-linecap="round"/>]])
	art.wish = sprite("wish", 44, 56, [[
		<defs>
			<radialGradient id="wg" cx="50%" cy="62%" r="58%">
				<stop stop-color="#fffce0"/><stop offset="0.48" stop-color="#ffd28a"/><stop offset="1" stop-color="#ec7e68"/>
			</radialGradient>
		</defs>
		<path d="M12 10Q22 2 32 10L35 40Q22 46 9 40Z" fill="url(#wg)" stroke="#fff0c6" stroke-width="1.2"/>
		<ellipse cx="22" cy="40" rx="11" ry="3.2" fill="#82342f" opacity="0.65"/>
		<circle cx="22" cy="39" r="3.4" fill="#fffce0"/>
		<path d="M16 43L18 52M28 43L26 52" stroke="#ffd89c" stroke-width="1" opacity="0.5"/>]])
	art.ready = true
end

local function flower_svg(x, y, r, rot, fill, center)
	local p = {}
	for i = 0, 4 do
		local ang = rot + i * 72
		p[#p + 1] = string.format(
			'<path d="M0 -1C%.2f -%.2f %.2f -%.2f %.2f -%.2fL0 -%.2fL-%.2f -%.2fC-%.2f -%.2f -%.2f -%.2f 0 -1Z" transform="rotate(%.1f)"/>',
			r * 0.42, r * 0.35, r * 0.44, r * 0.88, r * 0.14, r, r * 0.80,
			r * 0.14, r, r * 0.44, r * 0.88, r * 0.42, r * 0.35, ang
		)
	end
	local dots = {}
	for i = 0, 4 do
		local a = (rot + i * 72 + 18) * 0.0174533
		dots[#dots + 1] = string.format('<circle cx="%.1f" cy="%.1f" r="%.2f"/>', cos(a) * r * 0.24, sin(a) * r * 0.24, r * 0.075)
	end
	return string.format(
		'<g transform="translate(%.1f %.1f)"><g fill="%s" stroke="#a64a6c" stroke-opacity="0.28" stroke-width="0.6">%s</g><circle r="%.2f" fill="%s"/><g fill="#ffe9a6">%s</g></g>',
		x, y, fill, table.concat(p), r * 0.2, center, table.concat(dots)
	)
end

local function bud_svg(x, y, r, rot)
	return string.format(
		'<g transform="translate(%.1f %.1f) rotate(%.1f)"><path d="M0 0C-%.1f -%.1f -%.1f -%.1f 0 -%.1fC%.1f -%.1f %.1f -%.1f 0 0Z" fill="#e97ea2"/><path d="M-%.1f -%.1fQ0 -%.1f %.1f -%.1f" stroke="#5b2839" stroke-width="%.1f" fill="none"/></g>',
		x, y, rot, r * 0.52, r * 0.4, r * 0.48, r * 1.1, r * 1.45,
		r * 0.48, r * 1.1, r * 0.52, r * 0.4,
		r * 0.35, r * 0.15, r * 0.48, r * 0.35, r * 0.15, max(1.1, r * 0.28)
	)
end

local function leaf_svg(x, y, len, rot)
	return string.format(
		'<path transform="translate(%.1f %.1f) rotate(%.1f)" d="M0 0C%.1f -%.1f %.1f -%.1f %.1f 0C%.1f %.1f %.1f %.1f 0 0Z" fill="#7d9674" opacity="0.78"/>',
		x, y, rot, len * 0.35, len * 0.36, len * 0.78, len * 0.24, len,
		len * 0.78, len * 0.24, len * 0.35, len * 0.36
	)
end

local function build_branch_svg()
	local parts = {
		'<path d="M-10 4C78 14 152 36 238 48C308 58 378 44 452 24C488 15 516 20 538 30C512 24 484 22 452 32C378 54 310 68 236 60C148 50 74 34 -10 28Z" fill="#321822"/>',
		'<path d="M-10 6C78 16 152 38 238 50C308 60 378 46 452 26C378 50 308 62 238 54C152 42 78 22 -10 14Z" fill="#5b3140" opacity="0.8"/>',
		'<path d="M126 36C148 64 166 94 198 118C210 127 224 132 238 134C220 134 202 130 188 120C156 96 138 66 112 40Z" fill="#361a25"/>',
		'<path d="M262 56C282 78 298 96 322 108C302 102 280 86 252 60Z" fill="#3a1c28"/>',
		'<path d="M350 48C374 62 396 68 424 68C398 72 372 68 342 54Z" fill="#3d1f2b"/>',
		'<path d="M52 22C64 46 72 72 66 102C62 114 54 126 42 136C52 122 58 110 60 98C62 72 54 48 40 26Z" fill="#3a1d28"/>',
		'<path d="M198 46C228 34 256 18 286 6C258 22 232 38 206 50Z" fill="#462230"/>',
		'<path d="M398 38C426 26 450 14 476 8C452 18 428 30 404 42Z" fill="#462230"/>',
		leaf_svg(102, 22, 22, -32),
		leaf_svg(192, 48, 20, -24),
		leaf_svg(264, 58, 19, 28),
		leaf_svg(334, 52, 21, -18),
		leaf_svg(418, 34, 18, -36),
		leaf_svg(66, 78, 16, 48),
		leaf_svg(202, 114, 17, 22),
	}
	local buds = {
		{ 54, 124, 9, -155 }, { 138, 16, 8, -28 }, { 244, 24, 8, 22 },
		{ 294, 8, 9, 46 }, { 324, 108, 8, 122 }, { 422, 68, 9, 98 },
		{ 474, 10, 8, 62 }, { 526, 26, 8, 112 }, { 162, 104, 8, -142 },
		{ 238, 134, 8, 108 }, { 366, 74, 7, 132 }, { 496, 42, 7, 148 },
	}
	for _, b in ipairs(buds) do parts[#parts + 1] = bud_svg(b[1], b[2], b[3], b[4]) end
	local back = {
		{ 40, 22, 16, 12 }, { 116, 30, 15, 34 }, { 168, 44, 14, 20 },
		{ 222, 46, 16, 42 }, { 286, 56, 15, 16 }, { 346, 48, 15, 52 },
		{ 406, 36, 14, 28 }, { 456, 28, 13, 8 }, { 154, 78, 13, 46 },
		{ 196, 104, 14, 14 }, { 290, 86, 13, 38 }, { 64, 62, 12, 22 },
	}
	for _, f in ipairs(back) do parts[#parts + 1] = flower_svg(f[1], f[2], f[3], f[4], "#f3a8c3", "#b8446e") end
	local mid = {
		{ 20, 16, 14, 40 }, { 76, 26, 18, 22 }, { 138, 36, 17, 5 },
		{ 196, 54, 15, 30 }, { 254, 52, 18, 18 }, { 314, 54, 17, 44 },
		{ 378, 44, 16, 14 }, { 434, 26, 15, 36 }, { 488, 24, 13, 20 },
		{ 62, 86, 13, 48 }, { 174, 96, 16, 8 }, { 216, 118, 14, 34 },
		{ 274, 76, 14, 52 }, { 306, 98, 13, 18 }, { 392, 60, 13, 42 },
		{ 268, 22, 13, 10 }, { 448, 18, 12, 55 },
	}
	for _, f in ipairs(mid) do parts[#parts + 1] = flower_svg(f[1], f[2], f[3], f[4], "#ffd2e1", "#c9537d") end
	local hero = {
		{ 98, 28, 13, 15 }, { 156, 38, 12, 48 }, { 236, 50, 13, 24 },
		{ 298, 56, 12, 6 }, { 362, 46, 12, 34 }, { 418, 30, 11, 18 },
		{ 186, 94, 12, 40 }, { 206, 112, 10, 12 }, { 64, 54, 11, 30 },
	}
	for _, f in ipairs(hero) do parts[#parts + 1] = flower_svg(f[1], f[2], f[3], f[4], "#fff3f7", "#d9618a") end
	return table.concat(parts)
end

local function load_scene_art()
	if art.scene_ready then return end
	art.moon = sprite("moon_v3", 180, 180, [[
		<defs>
			<radialGradient id="mn" cx="44%" cy="40%" r="54%">
				<stop stop-color="#ffffff"/><stop offset="0.7" stop-color="#fff0f4"/><stop offset="1" stop-color="#ffd4e2" stop-opacity="0.72"/>
			</radialGradient>
		</defs>
		<circle cx="90" cy="90" r="64" fill="url(#mn)"/>
		<ellipse cx="72" cy="70" rx="18" ry="11" fill="#f3cfd9" opacity="0.16" transform="rotate(-18 72 70)"/>
		<ellipse cx="116" cy="108" rx="16" ry="9" fill="#f0c4d0" opacity="0.14" transform="rotate(14 116 108)"/>
		<path d="M18 112Q46 102 74 110T132 106T166 112Q148 122 118 120T58 122Q32 122 18 112Z" fill="#ffdbe7" opacity="0.48"/>
		<path d="M28 126Q64 118 98 124T154 122Q132 132 94 132T28 126Z" fill="#ffffff" opacity="0.42"/>]])
	art.branch = sprite("branch_v2", 540, 170, build_branch_svg())
	art.toro = sprite("toro", 96, 152, [[
		<defs>
			<linearGradient id="st" x1="0%" y1="0%" x2="100%" y2="0%">
				<stop stop-color="#8b8894"/><stop offset="0.45" stop-color="#b4b1bd"/><stop offset="1" stop-color="#6d6a76"/>
			</linearGradient>
			<radialGradient id="fire" cx="50%" cy="55%" r="50%">
				<stop stop-color="#fffce0"/><stop offset="0.55" stop-color="#ffca72"/><stop offset="1" stop-color="#ea7d4f"/>
			</radialGradient>
		</defs>
		<ellipse cx="48" cy="142" rx="34" ry="8" fill="#2c2430" opacity="0.35"/>
		<path d="M20 132H76L70 144H26Z" fill="url(#st)"/>
		<path d="M36 92H60L63 132H33Z" fill="url(#st)"/>
		<path d="M22 82H74L68 92H28Z" fill="#a29fac"/>
		<rect x="30" y="54" width="36" height="28" fill="#6d6a76"/>
		<rect x="36" y="58" width="24" height="20" rx="2" fill="url(#fire)"/>
		<path d="M48 56V78M36 68H60" stroke="#47424e" stroke-width="2.6"/>
		<path d="M8 54Q24 44 48 30Q72 44 88 54Q68 58 48 56Q28 58 8 54Z" fill="url(#st)" stroke="#55525e" stroke-width="1.4"/>
		<path d="M24 47Q48 36 72 47" stroke="#ffd8e4" stroke-width="2.4" opacity="0.5" fill="none"/>
		<path d="M40 31Q48 16 56 31Z" fill="url(#st)"/>
		<ellipse cx="19" cy="51" rx="6" ry="2.6" fill="#ffc8da" opacity="0.78"/>
		<ellipse cx="75" cy="52" rx="7" ry="2.6" fill="#ffc8da" opacity="0.72"/>]])
	art.scene_ready = true
end

local function dashboard()
	local screen = Engine.GetUIState()
	if screen == Enum.UIState.DOTA_GAME_UI_STATE_DASHBOARD then return true end
	if screen == Enum.UIState.DOTA_GAME_UI_DOTA_INGAME or screen == Enum.UIState.DOTA_GAME_UI_STATE_LOADING_SCREEN then return false end
	return not Engine.IsInGame()
end

local function play_chime()
	if not state.menu or ui.volume:Get() == 0 then return end
	local now = state.time
	if now < (state.sound_at or 0) then return end
	state.sound_at = now + 0.12
	local path = "sounds/misc/enc/tbell_" .. random(1, 8) .. ".vsnd_c"
	pcall(Engine.PlayVol, path, 0.14 * ui.volume:Get() / 100)
end

local function weather(t)
	local gust, calm = 0, 0
	if state.menu and ui.weather:Get() then
		local phase = t % 76
		gust = smooth((phase - 16) / 7) * smooth((36 - phase) / 8)
		calm = smooth((phase - 38) / 10) * smooth((70 - phase) / 9)
	end
	local breeze = 28 * sin(t * 0.41) + 12 * cos(t * 1.13) + 18 * sin(t * 0.17)
	state.density = 1 + gust * 0.78 - calm * 0.45
	state.fall = 1 + gust * 0.42 - calm * 0.22
	return (breeze * (1 - 0.7 * calm) + gust * (128 + 28 * sin(t * 2.1))) * ui.wind:Get() * 0.01
end

local function edge_weight(x)
	if not state.edges then return 1 end
	return smooth((0.32 - min(x, state.w - x) / state.w) / 0.13)
end

local function emit(x, y, vx, vy, gravity, size, life, color, kind)
	local i = state.count + 1
	if i > K.MAX_PARTICLES then return end
	local p = state.fx[i] or {}
	state.fx[i], state.count = p, i
	p.x, p.y, p.vx, p.vy, p.g = x, y, vx, vy, gravity
	p.size, p.life, p.age, p.color, p.kind = size, life, 0, color, kind
	p.spin = (random() < 0.5 and -1 or 1) * (2.5 + random() * 4.5)
	p.angle = random() * 6.28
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
			local size = p.size * s * (0.45 + f * 0.55)
			if p.kind == "petal" then
				rotated(art.petal_a, p.x, p.y, size, size, p.angle + p.age * p.spin, min(1, f * 2.2), p.color)
			elseif p.kind == "spark" then
				sparkle(p.x, p.y, size, p.color, f)
			else
				Render.FilledCircle(Vec2(p.x, p.y), size, tint(p.color, f), 0, 1, 8)
			end
		end
	end
end

local function burst_petals(x, y, count, spread)
	local pal = K.BLOSSOM_PALETTES[ui.palette:Get() + 1]
	for i = 1, count do
		local a = random() * 6.28
		local sp = (0.28 + 0.72 * random()) * spread
		local is_petal = i % 3 ~= 0
		emit(x, y, cos(a) * sp, sin(a) * sp - 48, is_petal and 125 or 180,
			is_petal and (9 + random() * 8) or (8 + random() * 7),
			0.6 + random() * 0.75, is_petal and pal[random(1, #pal)] or K.GOLD, is_petal and "petal" or "spark")
	end
end

local function make_bank()
	local w, h, s = state.w, state.h, state.scale
	local n = min(300, math.ceil(w / (10 * s)))
	local bank = { step = w / n, crest = {}, elapsed = 0, powder = 0, quad = {} }
	bank.crest[1] = Vec2(-6 * s, h + 8 * s)
	bank.crest[2] = Vec2(-6 * s, h)
	for i = 0, n do
		local x = w * i / n
		local u = 1 - abs((i % 48) / 24 - 1)
		local pos = x / s
		local mound = 0.68 + 0.17 * sin(pos * 0.013 + 0.9) + 0.10 * cos(pos * 0.029) + 0.04 * sin(pos * 0.062)
		local weight = unit(mound) * edge_weight(x)
		bank[i + 1] = {
			x = x, u = u, weight = weight, depth = 8 * s * weight,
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
	local first = max(1, math.ceil((x - r) / bank.step) + 1)
	local last = min(#bank, math.floor((x + r) / bank.step) + 1)
	local s, left, floor = bank.scale or state.scale, bank.left or 0, bank.floor or state.h
	local force = power or 1
	local pal = K.BLOSSOM_PALETTES[ui.palette:Get() + 1]
	for i = first, last do
		local b = bank[i]
		local d = (b.x - x) / r
		local arc = max(0, 1 - d * d)
		local limit = max(0, floor - y - r * math.sqrt(arc))
		if b.depth > limit then
			local top = floor - b.depth
			local take = (b.depth - limit) * unit(force * (0.45 + 0.55 * arc))
			bank.powder = bank.powder + take / s
			b.depth = max(limit, b.depth - take)
			if bank.powder >= 11 then
				bank.powder = bank.powder % 11
				local vx = d * 78 + max(-80, min(80, dx / s * 2.8)) + random() * 44 - 22
				emit(left + b.x, top, vx, -52 - random() * 105, 190, 7 + random() * 6, 0.55 + random() * 0.5, pal[random(1, #pal)], "petal")
			end
		end
	end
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
	local btint = tint(K.BANK_TINTS[ui.palette:Get() + 1], 0.92)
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
				Render.TexturedPoly(quad, art.bank, btint)
			end
		end
	end
	points[2]:Set(-6 * s, points[3].y)
	points[#points - 1]:Set(w + 6 * s, points[#points - 2].y)
	Render.PolyLine(points, tint(K.BLOSSOM_PALETTES[ui.palette:Get() + 1][1], 0.48), 4.2 * s)
	Render.PolyLine(points, tint(K.WHITE, 0.9), 2 * s)
end

local function ground(x)
	local bank = state.bank
	if not bank then return state.h end
	local b = bank[max(1, min(#bank, math.floor(x / bank.step + 1.5)))]
	return state.h - b.depth, b
end

local function spawn_petal(f, scatter)
	local s = state.scale
	if state.edges then
		local band = random() * 0.34
		f.x = (random() < 0.5 and band or (1 - band)) * state.w
	else
		f.x = random() * state.w
	end
	f.y = scatter and random() * state.h or -s * (16 + random() * 44)
	f.vx, f.vy = 0, 0
	f.depth = random() ^ 1.25
	f.phase = random() * 6.28
	f.spin = (random() < 0.5 and -1 or 1) * (0.65 + random() * 1.45)
	f.speed = (36 + 76 * f.depth + random() * 28) * s
	local roll = random()
	f.kind = (f.depth > 0.68 and roll < 0.16) and "blossom" or (roll < 0.58 and "a" or "b")
	f.shade = random(1, 4)
	f.size = (f.kind == "blossom" and (16 + 11 * random()) or (7 + 12 * f.depth)) * s
end

local function catch_petal(cap, x, old_y, y, depth)
	if not cap or x < cap.left or x > cap.left + cap.width then return false end
	if y < cap.floor - cap.height or old_y > cap.floor then return false end
	local index = max(1, min(#cap, math.floor((x - cap.left) / cap.step + 1.5)))
	local ridge = cap.floor - cap[index].depth
	if old_y > ridge or y < ridge then return false end
	deposit(cap, index, cap.scale * (0.9 + 1.5 * depth))
	return true
end

local function draw_petals(dt, wind, cap)
	local petals, bank, s = state.petals, state.bank, state.scale
	local w, h, t = state.w, state.h, state.time
	local pal = K.BLOSSOM_PALETTES[ui.palette:Get() + 1]
	local size_mul = ui.petal_size:Get() * 0.01
	local edge_mul = state.edges and 0.72 or 1
	local count = min(380, math.floor(138 * (w / h) / (16 / 9) * ui.density:Get() / 100 * state.density * edge_mul))
	for i = #petals, count + 1, -1 do petals[i] = nil end
	local mx, my = state.mx, state.my
	local drag = math.exp(-3.4 * dt)
	local radius = 92 * s
	local dx = mx and max(-radius, min(radius, mx - (state.prev_x or mx))) or 0
	local dy = my and max(-radius, min(radius, my - (state.prev_y or my))) or 0
	for i = 1, count do
		local f = petals[i]
		if not f then
			f = {}
			spawn_petal(f, true)
			petals[i] = f
		end
		local d = f.depth
		f.vx, f.vy = f.vx * drag, f.vy * drag
		if mx then
			local rx, ry = f.x - mx, f.y - my
			local falloff = 1 - (rx * rx + ry * ry) / (radius * radius)
			if falloff > 0 then
				local push = falloff * falloff
				f.vx = f.vx + push * (rx * dt * 15 + dx * 1.9)
				f.vy = f.vy + push * (ry * dt * 15 + dy * 1.9 - 140 * s * dt)
			end
		end
		local sway = sin(t * (0.95 + d) + f.phase)
		local speed = wind * (0.58 + d) + sway * (18 + 26 * d)
		f.x = (f.x + (speed * s + f.vx) * dt) % w
		local old_y = f.y
		f.y = f.y + (f.speed * state.fall * (0.9 + sway * 0.14) + f.vy) * dt
		local col = bank and max(1, min(#bank, math.floor(f.x / bank.step + 1.5)))
		local floor = bank and h - bank[col].depth or h + 18 * s
		if cap and edge_weight(f.x) > 0.1 and catch_petal(cap, f.x, old_y, f.y, d) then
			spawn_petal(f, false)
		elseif f.y >= floor then
			if bank then deposit(bank, col, s * (1.2 + 2.4 * d)) end
			spawn_petal(f, false)
		elseif f.y > -18 * s then
			local a = (0.34 + 0.56 * d) * (0.92 + sway * 0.08) * edge_weight(f.x)
			if a > 0.01 then
				local psize = f.size * size_mul
				local angle = t * f.spin + f.phase
				if f.kind == "blossom" then
					rotated(art.blossom, f.x, f.y, psize, psize, angle, a, pal[f.shade])
				else
					local flip = 0.52 + 0.48 * abs(sin(t * (1.4 + d * 0.8) + f.phase))
					local handle = f.kind == "a" and art.petal_a or art.petal_b
					rotated(handle, f.x, f.y, psize, psize * flip, angle, a, pal[f.shade])
				end
			end
		end
	end
end

local function make_lanterns(w, s, edges, trim)
	local set = { arcs = {}, items = {}, scale = s, edges = edges, trim = trim }
	local arcs = edges and 2 or min(6, max(2, math.floor(w / (520 * s) + 0.5)))
	local span = edges and w * 0.255 or w / arcs
	local count = trim and 2 or min(6, max(2, math.floor(span / (125 * s) + 0.5)))
	for j = 1, arcs do
		local x = edges and (j - 1) * (w - span) or (j - 1) * span
		local sag = s * ((edges or trim) and 0.56 or (j % 2 == 0 and 0.48 or 0.40))
		set.arcs[j] = { x = x, span = span, sag = sag }
		for i = 1, count do
			local u = count == 1 and 0.5 or (i - 0.5) / count
			local idx = #set.items + 1
			set.items[idx] = {
				x0 = x + span * u, y0 = (4 + 122 * u * (1 - u)) * sag,
				drop = (i % 2 == 0 and 5 or 9) * s,
				size = (trim and 22 or 24) * s,
				hover = 0, phase = idx * 1.9, hit = -10, kick = 0,
			}
		end
	end
	return set
end

local function spawn_wish(x, y)
	if not ui.wish:Get() then return end
	if not state.wishes then state.wishes = { due = state.time + random(18, 30) } end
	if #state.wishes >= K.MAX_WISH then return end
	local s = state.scale
	state.wishes[#state.wishes + 1] = {
		x = x or (state.w * (0.15 + random() * 0.7)),
		y = y or (state.h + 36 * s),
		speed = (24 + random() * 18) * s,
		scale = 0.72 + random() * 0.48,
		phase = random() * 6.28,
		born = state.time,
	}
end

local function over_lantern(item, x, y)
	if not x or not item.x or state.alpha < 0.1 then return false end
	local dx, dy = x - item.x, y - item.y
	local r = item.size * 0.85
	return dx * dx + dy * dy <= r * r
end

local function ring_lantern(set, item)
	local t = state.time
	play_chime()
	for _, other in ipairs(set.items) do
		local dist = (other.x0 - item.x0) / set.scale
		if abs(dist) < 260 then
			other.kick = (dist < 0 and -1 or 1) * (1 - abs(dist) / 260) * 0.34
			other.hit = t
		end
	end
	item.kick = (random() < 0.5 and -1 or 1) * 0.38
	item.hit = t
	burst_petals(item.x, item.y, 18, 125)
	if state.menu and not set.trim and ui.wish:Get() then
		spawn_wish(item.x, item.y)
	end
end

local function click_lanterns(set, x, y)
	if not set or not ui.click_fx:Get() then return false end
	for _, item in ipairs(set.items) do
		if over_lantern(item, x, y) then
			ring_lantern(set, item)
			return true
		end
	end
	return false
end

local function draw_lanterns(set, dt, wind, left, top, alpha)
	local s, t = set.scale, state.time
	local glow = K.LANTERN_GLOW[ui.palette:Get() + 1]
	local cord, white = tint(K.CORD, 0.72 * alpha), tint(K.WHITE, 0.74 * alpha)
	for _, arc in ipairs(set.arcs) do
		Render.Image(art.wire, Vec2(left + arc.x - 0.5, top), Vec2(arc.span + 1, arc.sag * 44), white)
	end
	local ease = 1 - math.exp(-14 * dt)
	local can_click = ui.click_fx:Get()
	for _, item in ipairs(set.items) do
		local swing = sin(t * 1.45 + item.phase) * 0.045 + wind * 0.00055
		local age = t - item.hit
		if age < 2.6 then
			swing = swing + item.kick * sin(8.5 * age) * math.exp(-2.4 * age)
		end
		local px = left + item.x0
		local py = top + item.y0 + item.drop
		Render.Line(Vec2(px, top + item.y0), Vec2(px, py), cord, 1.8 * s)
		local target = can_click and over_lantern(item, state.mx, state.my) and 1 or 0
		item.hover = item.hover + (target - item.hover) * ease
		local pulse = 0.72 + 0.18 * sin(t * 2.2 + item.phase) + item.hover * 0.25
		local lsize = item.size * (1 + item.hover * 0.12)
		local lh = lsize * 1.42
		local cx = px + sin(swing) * lh * 0.45
		local cy = py + cos(swing) * lh * 0.45
		item.x, item.y = cx, cy
		Render.CircleGradient(Vec2(cx, cy), lsize * 1.75, tint(glow, 0), tint(glow, 0.34 * pulse * alpha))
		rotated(art.lantern, cx, cy, lsize, lh, -swing, alpha)
		sparkle(cx, cy - lsize * 0.1, lsize * 0.38, K.GOLD, 0.25 * pulse * alpha)
	end
end

local function draw_moon()
	if not ui.moon:Get() then return end
	local s, t = state.scale, state.time
	local mcol = K.MOON_COLORS[ui.palette:Get() + 1]
	local x = state.w * 0.761
	local y = 148 * s + 4 * s * sin(t * 0.35)
	Render.CircleGradient(Vec2(x, y), 148 * s, tint(mcol, 0), tint(mcol, 0.16))
	Render.CircleGradient(Vec2(x, y), 90 * s, tint(mcol, 0), tint(mcol, 0.25))
	Render.ImageCentered(art.moon, Vec2(x, y), Vec2(114 * s, 114 * s), tint(mcol, 0.88))
end

local function draw_branch(dt, wind)
	if not ui.branch:Get() then
		state.branch = nil
		return
	end
	local s, t = state.scale, state.time
	local b = state.branch or { angle = 0, vel = 0, drop_at = 0 }
	state.branch = b
	local target = wind * 0.00015 + 0.009 * sin(t * 1.25)
	if state.mx and state.mx < 450 * s and state.my < 150 * s then
		local impulse = ((state.mx - (state.prev_x or state.mx)) + (state.my - (state.prev_y or state.my))) / s
		b.vel = b.vel + max(-0.45, min(0.45, impulse * 0.004))
		if abs(impulse) > 6 and t >= b.drop_at then
			b.drop_at = t + 0.11
			local node = K.WOOD_NODES[random(1, #K.WOOD_NODES)]
			burst_petals(node[1] * s, node[2] * s, 2, 65)
		end
	end
	b.vel = (b.vel + (target - b.angle) * 58 * dt) * math.exp(-4.6 * dt)
	b.angle = max(-0.08, min(0.08, b.angle + b.vel * dt))
	local a, c = sin(b.angle), cos(b.angle)
	local w, h = 445 * s, 140 * s
	local cx = w * 0.5 * c - h * 0.5 * a - 10 * s
	local cy = w * 0.5 * a + h * 0.5 * c - 8 * s
	rotated(art.branch, cx, cy, w, h, b.angle, 0.94)
end

local function inside(x, y, cx, cy, r)
	if not x or not cx then return false end
	return (x - cx) ^ 2 + (y - cy) ^ 2 <= r * r
end

local function draw_toro()
	if not ui.toro:Get() then
		state.toro = nil
		return
	end
	local s, t = state.scale, state.time
	local x = state.w - 438 * s
	local y = state.h - (state.h - ground(x)) * 0.42 - 46 * s
	local flare = state.toro and max(0, 1 - (t - state.toro.flare) / 0.85) or 0
	if not state.toro then state.toro = { flare = -10 } end
	state.toro.x, state.toro.y = x, y
	local pulse = 0.72 + 0.18 * sin(t * 3.8) + flare * 0.75
	Render.CircleGradient(Vec2(x, y - 4 * s), (48 + 32 * flare) * s, tint(K.AMBER, 0), tint(K.AMBER, 0.34 * pulse))
	Render.ImageCentered(art.toro, Vec2(x, y), Vec2(80 * s, 126 * s), tint(K.WHITE, 0.96))
	if inside(state.mx, state.my, x, y, 36 * s) then
		sparkle(x, y - 6 * s, 16 * s, K.GOLD, 0.7)
	end
end

local function draw_wishes(dt)
	if not ui.wish:Get() then
		state.wishes, launch_wish = nil, false
		return
	end
	local t, s = state.time, state.scale
	local list = state.wishes or { due = t + random(14, 24) }
	state.wishes = list
	if launch_wish then
		launch_wish = false
		spawn_wish(state.w * (0.28 + random() * 0.44), state.h - 24 * s)
		play_chime()
	elseif t >= list.due and #list < K.MAX_WISH then
		spawn_wish()
		list.due = t + random(24, 42)
	end
	for i = #list, 1, -1 do
		local w = list[i]
		w.y = w.y - w.speed * dt
		w.x = w.x + sin(t * 0.9 + w.phase) * 14 * s * dt
		local fade = unit((t - w.born) / 1.2) * unit((w.y + 40 * s) / (110 * s))
		if w.y < -60 * s then
			table.remove(list, i)
		else
			local sz = 40 * s * w.scale
			Render.CircleGradient(Vec2(w.x, w.y), sz * 1.4, tint(K.AMBER, 0), tint(K.AMBER, 0.25 * fade))
			rotated(art.wish, w.x, w.y, sz * 0.85, sz * 1.1, sin(t * 0.8 + w.phase) * 0.06, 0.92 * fade)
		end
	end
end

local function draw_fireflies(dt)
	if not ui.fireflies:Get() then
		state.flies = nil
		return
	end
	local s, t = state.scale, state.time
	local flies = state.flies
	if not flies then
		flies = {}
		for i = 1, K.MAX_FIREFLIES do
			flies[i] = {
				x = random() * state.w,
				y = state.h * (0.62 + random() * 0.34),
				phase = random() * 6.28,
				speed = 10 + random() * 14,
				size = 2 + random() * 2.4,
			}
		end
		state.flies = flies
	end
	for _, f in ipairs(flies) do
		f.x = (f.x + sin(t * 0.5 + f.phase) * f.speed * s * dt) % state.w
		f.y = f.y + cos(t * 0.7 + f.phase * 1.3) * f.speed * 0.45 * s * dt
		local blink = max(0, sin(t * 1.6 + f.phase)) ^ 2.4
		if blink > 0.05 then
			local pos = Vec2(f.x, f.y)
			Render.CircleGradient(pos, f.size * 5 * s, tint(K.GOLD, 0), tint(K.GOLD, 0.34 * blink))
			Render.FilledCircle(pos, f.size * s * 0.65, tint(K.WHITE, 0.8 * blink), 0, 1, 8)
		end
	end
end

local function draw_cursor_trail()
	if not ui.cursor:Get() or not state.mx or not state.prev_x then return end
	local dx, dy = state.mx - state.prev_x, state.my - state.prev_y
	local step = math.sqrt(dx * dx + dy * dy)
	if step < 1 then return end
	local spacing = 22 * state.scale
	local dist = (state.trail_dist or 0) + step
	if dist >= spacing then
		local n = min(4, math.floor(dist / spacing))
		state.trail_dist = dist - n * spacing
		local pal = K.BLOSSOM_PALETTES[ui.palette:Get() + 1]
		for i = 1, n do
			local f = i / n
			local px = state.prev_x + dx * f + (random() - 0.5) * 10 * state.scale
			local py = state.prev_y + dy * f + (random() - 0.5) * 10 * state.scale
			if random(1, 3) == 1 then
				emit(px, py, (random() - 0.5) * 32, -8 + random() * 28, 60,
					7 + random() * 6, 0.52 + random() * 0.38, pal[random(1, #pal)], "petal")
			else
				emit(px, py, (random() - 0.5) * 24, -12 + random() * 24, 34,
					7 + random() * 7, 0.38 + random() * 0.28, random(1, 4) == 1 and K.GOLD or pal[2], "spark")
			end
		end
	else
		state.trail_dist = dist
	end
end

local function interact_at(x, y)
	if state.alpha < 0.1 then return false end
	if ui.lanterns:Get() and click_lanterns(state.lanterns, x, y) then return true end
	if not state.menu then return false end
	local s = state.scale
	if state.toro and ui.toro:Get() and inside(x, y, state.toro.x, state.toro.y, 38 * s) then
		state.toro.flare = state.time
		burst_petals(state.toro.x, state.toro.y - 6 * s, 20, 115)
		play_chime()
		return true
	end
	if ui.branch:Get() and x < 445 * s and y < 145 * s and state.branch then
		state.branch.vel = state.branch.vel + (random() < 0.5 and -0.28 or 0.28)
		burst_petals(x, y, 10, 95)
		return true
	end
	return false
end

local function make_cap(width, scale, height)
	local n = min(160, max(12, math.ceil(width / (8 * scale))))
	local cap = { elapsed = 0, powder = 0, quad = {}, petals = {} }
	for i = 0, n do
		local u = i / n
		local corners = (2 * u - 1) ^ 4
		local weight = 0.58 + 0.16 * sin(21 * u) + 0.1 * cos(37 * u) + 0.06 * sin(69 * u)
		weight = unit(weight + 0.28 * corners) * smooth(min(i, n - i) / 2.5)
		cap[i + 1] = {
			weight = weight, depth = weight * height * 0.52, phase = random() * 6.28,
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
		if not cap or abs(#cap - 1 - min(160, w / (8 * s))) > 8 then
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
	if space < 56 * s and pos.y - height > 76 * s then
		strip_y = pos.y - height - 68 * s
		space = 68 * s
	end
	local lamp_scale = min(0.74 * s, space / 74)
	if ui.trim:Get() and lamp_scale >= 0.38 then
		if not p.lanterns or p.light_width ~= w or p.lanterns.scale ~= lamp_scale then
			p.lanterns = make_lanterns(w, lamp_scale, false, true)
			p.light_width = w
		end
		p.strip_y = strip_y
	else
		p.lanterns = nil
	end
	return p
end

local function panel_petals(p, dt, wind)
	local cap, s, a = p.cap, p.scale, p.alpha
	local w, floor = cap.width, cap.floor
	local pal = K.BLOSSOM_PALETTES[ui.palette:Get() + 1]
	local amount = min(28, math.ceil(w / (62 * s) * ui.density:Get() / 100))
	for i = 1, amount do
		local f = cap.petals[i]
		if not f then
			f = { x = random() * w, y = -random() * 96 * s, speed = 22 + random() * 34, size = 6 + random() * 5, phase = random() * 6.28 }
			cap.petals[i] = f
		end
		f.x = (f.x + (wind * 0.25 + 12 * sin(i + state.time)) * dt * s) % w
		f.y = f.y + f.speed * dt * s
		local col = max(1, min(#cap, math.floor(f.x / cap.step + 1.5)))
		if f.y >= -cap[col].depth then
			deposit(cap, col, 1.2 * s)
			f.x, f.y = random() * w, -(86 + random() * 24) * s
		else
			local fade = smooth((f.y / s + 96) / 38)
			rotated(art.petal_a, cap.left + f.x, floor + f.y, f.size * s, f.size * s, state.time * 1.4 + f.phase, a * 0.85 * fade, pal[1])
		end
	end
	settle(cap, cap.height, dt)
	if not p.moving and not state.down and state.mx and state.my <= floor + 1 then
		sweep(cap, cap.height)
	end
	local btint = tint(K.BANK_TINTS[ui.palette:Get() + 1], 0.96 * a)
	local rim = tint(K.WHITE, 0.88 * a)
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
				Render.TexturedPoly(quad, art.bank, btint)
				Render.Line(prev.ridge, b.ridge, rim, 1.5 * s)
			end
		end
	end
	for i = 4, #cap, 6 do
		local b = cap[i]
		local flash = max(0, sin(state.time * 1.9 + b.phase)) ^ 22
		if b.depth > 4 * s and flash > 0.08 then
			sparkle(cap.left + b.x, b.draw_y + 1.5 * s, (6 + 7 * flash) * s, K.WHITE, flash * a * 0.9)
		end
	end
	local lx, rx, ty = p.left + 8 * s, p.left + p.w - 8 * s, p.top + 2 * s
	rotated(art.blossom, lx, ty, 20 * s, 20 * s, -0.35 + sin(state.time * 0.9) * 0.05, 0.95 * a, pal[1])
	rotated(art.blossom, lx + 14 * s, ty + 4 * s, 13 * s, 13 * s, 0.4, 0.9 * a, pal[3])
	rotated(art.blossom, rx, ty, 20 * s, 20 * s, 0.35 - sin(state.time * 0.9 + 1) * 0.05, 0.95 * a, pal[1])
	rotated(art.blossom, rx - 14 * s, ty + 4 * s, 13 * s, 13 * s, -0.45, 0.9 * a, pal[3])
end

local function draw_panel(p, dt, wind, pressed)
	if p.cap then panel_petals(p, dt, wind) end
	if p.lanterns then
		draw_lanterns(p.lanterns, dt, wind * 0.35, p.left, p.strip_y, p.alpha)
		if pressed and p.alpha > 0.4 and click_lanterns(p.lanterns, state.mx, state.my) then return true end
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
	if not menu then launch_wish = false end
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
	if menu then load_scene_art() end
	local now = chronos.nanotime()
	local edges = mode == 0
	if screen.x ~= state.w or screen.y ~= state.h or edges ~= state.edges or menu ~= state.menu or hidden ~= state.hidden then
		state = {
			w = screen.x, h = screen.y, scale = max(0.5, min(screen.x / 1440, screen.y / 1080)),
			edges = edges, menu = menu, hidden = hidden, last = now, time = 0,
			petals = {}, fx = {}, count = 0,
		}
	end
	local dt = min(0.08, max(0, now - state.last))
	state.last = now
	state.time = state.time + dt
	state.alpha = ui.opacity:Get() * 0.01 * smooth(state.time / 0.52)
	local wind = weather(state.time)
	local panel = prepare_panel(open)
	local pressed = read_pointer(open)
	if hidden then
		if panel then draw_panel(panel, dt, wind, pressed) end
		draw_particles(dt)
		return
	end

	if menu and ui.banks:Get() then
		if not state.bank then make_bank() end
	else
		state.bank = nil
	end
	if ui.lanterns:Get() then
		if not state.lanterns then state.lanterns = make_lanterns(state.w, state.scale, edges, false) end
	else
		state.lanterns = nil
	end

	if menu then
		draw_moon()
		draw_wishes(dt)
		draw_fireflies(dt)
		draw_cursor_trail()
	end
	draw_petals(dt, wind, panel and not panel.moving and panel.cap)
	if menu then
		draw_branch(dt, wind)
		draw_toro()
		if state.bank then draw_bank(dt) end
	end
	if state.lanterns then draw_lanterns(state.lanterns, dt, wind, 0, 0, 1) end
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
			Log.Write("[Sakura Mode] " .. tostring(err))
		end
	end
end

return script
