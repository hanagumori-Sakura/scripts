--[[
     ~ Color Hud
     ~ live Panorama color changer for Dota 2 HUD, shop, scoreboard, icons and mouse
     ~ author: Hanagumori
]]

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
		hc_group_main = "Main",
		hc_group_zones = "HUD Zones",
		hc_enable = "Enable",
		hc_enable_tip = "Recolors in-game HUD, shop, scoreboard and chat live",
		hc_gear_extra = "Extra",
		hc_debug = "Debug log",
		hc_debug_tip = "Logs how many panels were matched and styled",
		hc_reapply = "Reapply now",
		hc_reapply_tip = "Force re-applying colors to all HUD panels",
		hc_reset = "Reset HUD",
		hc_reset_tip = "Restore original Dota 2 or installed mod colors",
		hc_dump = "Log panel bounds",
		hc_dump_tip = "Write exact IDs and sizes of styled panels to debug.log",
		hc_copy = "Copy preset to Custom",
		hc_copy_tip = "Load the active preset or theme colors into all pickers\nand switch to Custom",
		hc_preset = "Preset",
		hc_preset_tip = "Ready palette, cheat theme sync or custom colors",
		hc_p_custom = "Custom",
		hc_p_noir_rose = "Noir Rose",
		hc_p_sakura = "Sakura Yozakura",
		hc_p_crimson = "Crimson Velvet",
		hc_p_cyan = "Midnight Cyan",
		hc_p_matcha = "Matcha Sage",
		hc_p_amethyst = "Amethyst",
		hc_p_gold = "Obsidian Gold",
		hc_p_theme = "Cheat Theme",
		hc_theme_spread = "Color spread",
		hc_theme_spread_tip = "How far secondary colors diverge from the cheat theme\nWorks in the Cheat Theme preset",
		hc_accent = "Accent color",
		hc_accent_tip = "Tints HUD skins, buttons, frames and XP ring",
		hc_bg = "Panel background",
		hc_bg_tip = "Recolors shop, scoreboard, stash and chat surfaces",
		hc_text = "Text color",
		hc_text_tip = "Recolors gold, clock, level and HP/MP labels",
		hc_border = "Border color",
		hc_border_tip = "Default color for HUD, shop and TAB borders",
		hc_wash = "Skin tint strength",
		hc_wash_tip = "How strongly the accent tints textured HUD art",
		hc_bg_alpha = "Background opacity",
		hc_bg_alpha_tip = "Opacity of recolored shop, scoreboard and panel backgrounds",
		hc_z_hud = "Lower HUD",
		hc_z_hud_tip = "Portrait frame, ability/inventory skins and flares",
		hc_gear_hud = "Lower HUD colors",
		hc_hud_border = "HUD borders",
		hc_ability_border = "Ability borders",
		hc_ability_border_tip = "Colors active ability frames, charge borders and bevel glow",
		hc_innate = "Innate ability",
		hc_innate_tip = "Tints the innate ability icon",
		hc_staff = "Scepter",
		hc_gear_staff = "Scepter colors",
		hc_scepter = "Scepter before purchase",
		hc_scepter_tip = "Color of the Scepter icon before purchase",
		hc_scepter_on = "Scepter after purchase",
		hc_scepter_on_tip = "Color of the Scepter icon after purchase",
		hc_fragment = "Shard",
		hc_gear_shard = "Shard colors",
		hc_shard = "Shard before purchase",
		hc_shard_tip = "Color of the Shard icon before purchase",
		hc_shard_on = "Shard after purchase",
		hc_shard_on_tip = "Color of the Shard icon after purchase",
		hc_z_shop = "Shop and stash",
		hc_z_shop_tip = "Shop window, quickbuy, sticky slot and stash",
		hc_gear_shop = "Shop colors",
		hc_gold = "Gold and buyback",
		hc_shop_bg = "Shop background",
		hc_shop_border = "Shop borders",
		hc_z_tab = "Scoreboard (TAB)",
		hc_z_tab_tip = "Recolors team scoreboard background and headers",
		hc_gear_tab = "Scoreboard colors",
		hc_tab_bg = "TAB background",
		hc_tab_border = "TAB borders",
		hc_z_topbar = "Top bar and clock",
		hc_z_topbar_tip = "Top bar skin, Radiant/Dire blocks and match clock",
		hc_gear_topbar = "Top bar colors",
		hc_tod = "Day / Night icon",
		hc_top_text = "Score and clock text",
		hc_z_extra = "Chat, courier, glyph",
		hc_z_extra_tip = "Recolors chat box, courier controls, glyph and scan",
		hc_gear_extra_c = "Glyph and courier",
		hc_glyph = "Glyph / courier tint",
		hc_z_bars = "HP / MP bars",
		hc_z_bars_tip = "Recolors health, mana bars and XP ring",
		hc_gear_bars = "Bars and XP",
		hc_hp = "HP bar color",
		hc_mp = "Mana bar color",
		hc_xp = "XP ring color",
		hc_level = "Hero level",
		hc_level_tip = "Colors the level number and its glow",
		hc_hp_regen = "HP regen text",
		hc_mp_regen = "MP regen text",
		hc_z_filter = "Texture color filter",
		hc_z_filter_tip = "Shift hue, saturation and brightness of HUD skins\nWorks even on custom .vtex_c HUD mods",
		hc_gear_filter = "Filter settings",
		hc_hue = "Hue rotation",
		hc_sat = "Saturation",
		hc_bri = "Brightness",
		hc_group_mouse = "Mouse effects",
		hc_click = "Recolor ground clicks",
		hc_click_tip = "Recolors the right-click movement arrow and trail",
		hc_gear_click = "Click settings",
		hc_click_color = "Arrow and trail color",
		hc_click_color_tip = "Color of the movement arrow and its trail",
		hc_box = "Recolor selection box",
		hc_box_tip = "Draws a custom drag-selection rectangle",
		hc_gear_box = "Selection box settings",
		hc_box_border = "Border",
		hc_box_color = "Border color",
		hc_box_color_tip = "Outline color of the selection rectangle",
		hc_box_width = "Border thickness",
		hc_box_width_tip = "Outline thickness in pixels",
		hc_box_fill = "Fill color",
		hc_box_fill_tip = "Fill color of the selection rectangle",
	},
	ru = {
		hc_group_main = "Основное",
		hc_group_zones = "Элементы HUD",
		hc_enable = "Включить",
		hc_enable_tip = "Перекрашивает HUD, лавку, TAB и чат прямо в матче",
		hc_gear_extra = "Дополнительно",
		hc_debug = "Отладка в лог",
		hc_debug_tip = "Пишет в debug.log, сколько панелей найдено и окрашено",
		hc_reapply = "Применить сейчас",
		hc_reapply_tip = "Принудительно обновить цвета на всех панелях HUD",
		hc_reset = "Сбросить HUD",
		hc_reset_tip = "Вернуть исходные цвета Dota 2 или твоего мода",
		hc_dump = "Лог размеров панелей",
		hc_dump_tip = "Записать точные ID и размеры панелей в debug.log",
		hc_copy = "Скопировать пресет в Свой",
		hc_copy_tip = "Перенести цвета текущего пресета или темы чита во все палитры\nи переключить режим на Свой",
		hc_preset = "Пресет",
		hc_preset_tip = "Готовая палитра, синхронизация с темой чита или ручные цвета",
		hc_p_custom = "Свой",
		hc_p_noir_rose = "Noir Rose",
		hc_p_sakura = "Sakura Yozakura",
		hc_p_crimson = "Crimson Velvet",
		hc_p_cyan = "Midnight Cyan",
		hc_p_matcha = "Matcha Sage",
		hc_p_amethyst = "Amethyst",
		hc_p_gold = "Obsidian Gold",
		hc_p_theme = "Тема чита",
		hc_theme_spread = "Разброс цветов",
		hc_theme_spread_tip = "Насколько сильно остальные цвета расходятся от темы чита\nРаботает в пресете «Тема чита»",
		hc_accent = "Основной акцент",
		hc_accent_tip = "Оттенок скинов HUD, кнопок, рамок и кольца опыта",
		hc_bg = "Фон панелей",
		hc_bg_tip = "Фон лавки, таблицы счёта, стеша и чата",
		hc_text = "Цвет текста",
		hc_text_tip = "Цвет золота, таймера матча, уровня и цифр HP/MP",
		hc_border = "Цвет обводок",
		hc_border_tip = "Общий цвет рамок HUD, лавки и TAB",
		hc_wash = "Сила тонировки",
		hc_wash_tip = "Насколько сильно акцент красит текстуры HUD",
		hc_bg_alpha = "Непрозрачность фона",
		hc_bg_alpha_tip = "Плотность заливки лавки, TAB и панелей",
		hc_z_hud = "Нижний HUD",
		hc_z_hud_tip = "Рамка портрета, скины способностей, инвентаря и боковины",
		hc_gear_hud = "Цвета нижнего HUD",
		hc_hud_border = "Рамки HUD и скиллов",
		hc_ability_border = "Обводка способностей",
		hc_ability_border_tip = "Красит рамки активных способностей, рамки зарядов и свечение фаски",
		hc_innate = "Врождённая способность",
		hc_innate_tip = "Красит иконку врождённой способности",
		hc_staff = "Скипетр",
		hc_gear_staff = "Цвета скипетра",
		hc_scepter = "Скипетр до покупки",
		hc_scepter_tip = "Цвет иконки скипетра до покупки",
		hc_scepter_on = "Скипетр после покупки",
		hc_scepter_on_tip = "Цвет иконки скипетра после покупки",
		hc_fragment = "Шард",
		hc_gear_shard = "Цвета шарда",
		hc_shard = "Шард до покупки",
		hc_shard_tip = "Цвет иконки шарда до покупки",
		hc_shard_on = "Шард после покупки",
		hc_shard_on_tip = "Цвет иконки шарда после покупки",
		hc_z_shop = "Лавка и стеш",
		hc_z_shop_tip = "Окно лавки, быстрая покупка, стики-слот и стеш",
		hc_gear_shop = "Цвета лавки",
		hc_gold = "Золото и байбэк",
		hc_shop_bg = "Фон лавки",
		hc_shop_border = "Рамки лавки",
		hc_z_tab = "Таблица счёта (TAB)",
		hc_z_tab_tip = "Перекрашивает фон и шапки команд в TAB",
		hc_gear_tab = "Цвета TAB",
		hc_tab_bg = "Фон TAB",
		hc_tab_border = "Рамки TAB",
		hc_z_topbar = "Топбар и часы",
		hc_z_topbar_tip = "Верхняя панель команд, фон и таймер матча",
		hc_gear_topbar = "Цвета топбара",
		hc_tod = "Иконка День / Ночь",
		hc_top_text = "Текст счёта и часов",
		hc_z_extra = "Чат, курьер, глиф",
		hc_z_extra_tip = "Перекрашивает чат, кнопки курьера, глиф и скан",
		hc_gear_extra_c = "Цвета глифа и курьера",
		hc_glyph = "Цвет глифа и курьера",
		hc_z_bars = "Полоски HP / MP",
		hc_z_bars_tip = "Перекрашивает здоровье, ману и кольцо опыта",
		hc_gear_bars = "Полоски и опыт",
		hc_hp = "Цвет HP",
		hc_mp = "Цвет маны",
		hc_xp = "Цвет кольца опыта",
		hc_level = "Уровень героя",
		hc_level_tip = "Красит цифру уровня и её свечение",
		hc_hp_regen = "Реген HP",
		hc_mp_regen = "Реген MP",
		hc_z_filter = "Фильтр текстур",
		hc_z_filter_tip = "Сдвиг оттенка, насыщенности и яркости скинов HUD\nРаботает даже поверх модов с .vtex_c",
		hc_gear_filter = "Параметры фильтра",
		hc_hue = "Сдвиг тона (Hue)",
		hc_sat = "Насыщенность",
		hc_bri = "Яркость",
		hc_group_mouse = "Эффекты мыши",
		hc_click = "Перекрасить клик по земле",
		hc_click_tip = "Красит стрелку и след движения по ПКМ",
		hc_gear_click = "Настройки клика",
		hc_click_color = "Цвет стрелки и следа",
		hc_click_color_tip = "Цвет стрелки движения и её следа",
		hc_box = "Перекрасить рамку выделения",
		hc_box_tip = "Рисует собственную рамку выделения",
		hc_gear_box = "Настройки рамки",
		hc_box_border = "Рамка",
		hc_box_color = "Цвет рамки",
		hc_box_color_tip = "Цвет обводки рамки выделения",
		hc_box_width = "Толщина рамки",
		hc_box_width_tip = "Толщина обводки в пикселях",
		hc_box_fill = "Цвет заливки",
		hc_box_fill_tip = "Цвет заливки рамки выделения",
	},
})

local chronos = require("chronos")
local defaultClicks = ConVar.Find("cl_show_mouseclick_effects")
local simpleBox = ConVar.Find("dota_draw_simple_selection_box")
local UI = localization.WrapLibrary(Menu)
local ui = {}
local state = {
	last_sig = nil,
	next_scan = 0,
	next_apply = 0,
	next_log = 0,
	force = false,
	want_reset = false,
	cleared_legacy = false,
	installed = false,
	logged_err = nil,
	in_game = false,
	particles = {},
	box_active = nil,
	mouse_down = false,
	start_x = nil,
	start_y = nil,
	theme_dirty = false,
	theme_base = nil,
	theme_sig = nil,
	next_theme_check = 0,
}

local PRESETS = {
	nil,
	{ accent = "ff597e", bg = "140b10", text = "ffe8ef", hp = "e8486c", mp = "8d82eb", xp = "ff8fa8", hue = 0, sat = 100, bri = 100 },
	{ accent = "f69bb9", bg = "140e13", text = "fff2f6", hp = "8ed1b8", mp = "a9a4ea", xp = "ffc4d8", hue = -8, sat = 88, bri = 106 },
	{ accent = "e04055", bg = "140a0d", text = "ffe8ec", hp = "e04055", mp = "7c8df0", xp = "ff7d8e", hue = 12, sat = 115, bri = 96 },
	{ accent = "5ac8fa", bg = "0a1118", text = "e8f6ff", hp = "4ce0b3", mp = "54b8ff", xp = "79f0ff", hue = -150, sat = 105, bri = 104 },
	{ accent = "7dd3b0", bg = "0d1512", text = "ecfdf5", hp = "6cd9a0", mp = "72b7f2", xp = "9decd0", hue = 172, sat = 78, bri = 102 },
	{ accent = "b392f0", bg = "120e1a", text = "f4eeff", hp = "7fd6b0", mp = "a78bfa", xp = "d0baff", hue = -75, sat = 100, bri = 102 },
	{ accent = "e8c068", bg = "11100c", text = "fff8e6", hp = "78cc9a", mp = "6fa8e8", xp = "f5d88a", hue = 52, sat = 95, bri = 106 },
}

local function log(text)
	if ui.debug and ui.debug:Get() then
		Log.Write("[Color Hud] " .. text)
	end
end

local function color_from_hex(hex, a)
	local r = tonumber(hex:sub(1, 2), 16) or 255
	local g = tonumber(hex:sub(3, 4), 16) or 255
	local b = tonumber(hex:sub(5, 6), 16) or 255
	return Color(r, g, b, a or 255)
end

local THEME_PRESET = 8
local PICKER_FIELDS = {
	"accent", "bg", "border", "text", "hud_border", "ability_border", "innate",
	"scepter", "scepter_on", "shard", "shard_on", "gold", "shop_bg", "shop_border",
	"tab_bg", "tab_border", "tod", "top_text", "glyph", "hp", "mp", "xp", "level",
	"hp_regen", "mp_regen",
}

local active_palette
local sync_mouse_colors

local function copy_preset_to_custom()
	if ui.preset:Get() == 0 then return end
	local pal = active_palette()
	if not pal then return end
	for i = 1, #PICKER_FIELDS do
		local field = PICKER_FIELDS[i]
		ui[field]:Set(color_from_hex(pal[field]))
	end
	ui.hue:Set(pal.hue)
	ui.sat:Set(pal.sat)
	ui.bri:Set(pal.bri)
	ui.preset:Set(0)
	sync_mouse_colors()
	state.force = true
end

do
	local tab = UI.Find("Changer", "Main", "Color Changer") or UI.Create("Changer", "Main", "Color Changer")
	local page = tab:Find("HUD") or tab:Create("HUD")
	local main = page:Create("hc_group_main", Enum.GroupSide.Left)
	local zones = page:Create("hc_group_zones", Enum.GroupSide.Right)

	ui.enable = main:Switch("hc_enable", false, "\u{f011}")
	ui.enable:ToolTip("hc_enable_tip")
	local extra = ui.enable:Gear("hc_gear_extra")
	ui.debug = extra:Switch("hc_debug", false, "\u{f188}")
	ui.debug:ToolTip("hc_debug_tip")
	ui.copy_btn = extra:Button("hc_copy", copy_preset_to_custom)
	ui.copy_btn:Icon("\u{f0c5}")
	ui.copy_btn:ToolTip("hc_copy_tip")
	ui.reapply = extra:Button("hc_reapply", function() state.force = true end)
	ui.reapply:Icon("\u{f021}")
	ui.reapply:ToolTip("hc_reapply_tip")
	ui.reset_btn = extra:Button("hc_reset", function() state.want_reset = true end)
	ui.reset_btn:Icon("\u{f0e2}")
	ui.reset_btn:ToolTip("hc_reset_tip")
	ui.dump_btn = extra:Button("hc_dump", function() state.dump_at = chronos.nanotime() + 4 end)
	ui.dump_btn:Icon("\u{f002}")
	ui.dump_btn:ToolTip("hc_dump_tip")

	ui.preset = main:Combo("hc_preset", {
		"hc_p_custom", "hc_p_noir_rose", "hc_p_sakura", "hc_p_crimson",
		"hc_p_cyan", "hc_p_matcha", "hc_p_amethyst", "hc_p_gold", "hc_p_theme",
	}, 2)
	ui.preset:Icon("\u{f53f}")
	ui.preset:ToolTip("hc_preset_tip")
	ui.theme_spread = main:Slider("hc_theme_spread", 50, 150, 100, "%d%%")
	ui.theme_spread:Icon("\u{f53f}")
	ui.theme_spread:ToolTip("hc_theme_spread_tip")

	ui.accent = main:ColorPicker("hc_accent", Color(246, 155, 185, 255), "\u{f1fc}")
	ui.accent:ToolTip("hc_accent_tip")
	ui.bg = main:ColorPicker("hc_bg", Color(20, 14, 19, 255), "\u{f576}")
	ui.bg:ToolTip("hc_bg_tip")
	ui.border = main:ColorPicker("hc_border", Color(246, 155, 185, 255), "\u{f24d}")
	ui.border:ToolTip("hc_border_tip")
	ui.text = main:ColorPicker("hc_text", Color(255, 242, 246, 255), "\u{f031}")
	ui.text:ToolTip("hc_text_tip")

	ui.wash = main:Slider("hc_wash", 0, 100, 55, "%d%%")
	ui.wash:Icon("\u{f043}")
	ui.wash:ToolTip("hc_wash_tip")
	ui.bg_alpha = main:Slider("hc_bg_alpha", 20, 100, 86, "%d%%")
	ui.bg_alpha:Icon("\u{f042}")
	ui.bg_alpha:ToolTip("hc_bg_alpha_tip")

	local cur_preset = PRESETS[ui.preset:Get() + 1]
	local default_accent = cur_preset and color_from_hex(cur_preset.accent) or ui.accent:Get()
	local default_text = cur_preset and color_from_hex(cur_preset.text) or ui.text:Get()

	ui.z_hud = zones:Switch("hc_z_hud", true, "\u{f2d0}")
	ui.z_hud:ToolTip("hc_z_hud_tip")
	local hgear = ui.z_hud:Gear("hc_gear_hud")
	ui.hud_border = hgear:ColorPicker("hc_hud_border", Color(246, 155, 185, 255), "\u{f24d}")
	local default_border = cur_preset and color_from_hex(cur_preset.accent) or ui.hud_border:Get()
	ui.ability_border = hgear:ColorPicker("hc_ability_border", default_border, "\u{f24d}")
	ui.ability_border:ToolTip("hc_ability_border_tip")
	ui.innate = hgear:ColorPicker("hc_innate", default_accent, "\u{f0eb}")
	ui.innate:ToolTip("hc_innate_tip")
	local staff = hgear:Label("hc_staff", "\u{f0d0}"):Gear("hc_gear_staff")
	ui.scepter = staff:ColorPicker("hc_scepter", default_accent, "\u{f0d0}")
	ui.scepter:ToolTip("hc_scepter_tip")
	ui.scepter_on = staff:ColorPicker("hc_scepter_on", default_accent, "\u{f0d0}")
	ui.scepter_on:ToolTip("hc_scepter_on_tip")
	local shard = hgear:Label("hc_fragment", "\u{f3a5}"):Gear("hc_gear_shard")
	ui.shard = shard:ColorPicker("hc_shard", default_accent, "\u{f3a5}")
	ui.shard:ToolTip("hc_shard_tip")
	ui.shard_on = shard:ColorPicker("hc_shard_on", default_accent, "\u{f3a5}")
	ui.shard_on:ToolTip("hc_shard_on_tip")

	ui.z_shop = zones:Switch("hc_z_shop", true, "\u{f07a}")
	ui.z_shop:ToolTip("hc_z_shop_tip")
	local sgear = ui.z_shop:Gear("hc_gear_shop")
	ui.gold = sgear:ColorPicker("hc_gold", Color(246, 155, 185, 255), "\u{f51e}")
	ui.shop_bg = sgear:ColorPicker("hc_shop_bg", Color(20, 14, 19, 255), "\u{f576}")
	ui.shop_border = sgear:ColorPicker("hc_shop_border", Color(246, 155, 185, 255), "\u{f24d}")

	ui.z_tab = zones:Switch("hc_z_tab", true, "\u{f0ce}")
	ui.z_tab:ToolTip("hc_z_tab_tip")
	local tgear = ui.z_tab:Gear("hc_gear_tab")
	ui.tab_bg = tgear:ColorPicker("hc_tab_bg", Color(20, 14, 19, 255), "\u{f576}")
	ui.tab_border = tgear:ColorPicker("hc_tab_border", Color(246, 155, 185, 255), "\u{f24d}")

	ui.z_topbar = zones:Switch("hc_z_topbar", true, "\u{f017}")
	ui.z_topbar:ToolTip("hc_z_topbar_tip")
	local tbgear = ui.z_topbar:Gear("hc_gear_topbar")
	ui.tod = tbgear:ColorPicker("hc_tod", Color(246, 155, 185, 255), "\u{f185}")
	ui.top_text = tbgear:ColorPicker("hc_top_text", Color(255, 242, 246, 255), "\u{f031}")

	ui.z_extra = zones:Switch("hc_z_extra", true, "\u{f086}")
	ui.z_extra:ToolTip("hc_z_extra_tip")
	local egear = ui.z_extra:Gear("hc_gear_extra_c")
	ui.glyph = egear:ColorPicker("hc_glyph", Color(246, 155, 185, 255), "\u{f3ed}")

	ui.z_bars = zones:Switch("hc_z_bars", true, "\u{f004}")
	ui.z_bars:ToolTip("hc_z_bars_tip")
	local bgear = ui.z_bars:Gear("hc_gear_bars")
	ui.hp = bgear:ColorPicker("hc_hp", Color(142, 209, 184, 255), "\u{f004}")
	ui.mp = bgear:ColorPicker("hc_mp", Color(169, 164, 234, 255), "\u{f043}")
	ui.xp = bgear:ColorPicker("hc_xp", Color(255, 196, 216, 255), "\u{f005}")
	ui.level = bgear:ColorPicker("hc_level", default_text, "\u{f062}")
	ui.level:ToolTip("hc_level_tip")
	ui.hp_regen = bgear:ColorPicker("hc_hp_regen", Color(246, 155, 185, 255), "\u{f067}")
	ui.mp_regen = bgear:ColorPicker("hc_mp_regen", Color(255, 196, 216, 255), "\u{f067}")

	ui.z_filter = zones:Switch("hc_z_filter", true, "\u{f1de}")
	ui.z_filter:ToolTip("hc_z_filter_tip")
	local fgear = ui.z_filter:Gear("hc_gear_filter")
	ui.hue = fgear:Slider("hc_hue", -180, 180, 0, "%d deg")
	ui.hue:Icon("\u{f53f}")
	ui.sat = fgear:Slider("hc_sat", 0, 200, 100, "%d%%")
	ui.sat:Icon("\u{f06e}")
	ui.bri = fgear:Slider("hc_bri", 50, 150, 100, "%d%%")
	ui.bri:Icon("\u{f185}")

	local mouse = page:Create("hc_group_mouse", Enum.GroupSide.Left)
	ui.click = mouse:Switch("hc_click", true, "\u{f245}")
	ui.click:ToolTip("hc_click_tip")
	ui.click_color = ui.click:Gear("hc_gear_click"):ColorPicker("hc_click_color", Color(255, 70, 190, 255), "\u{f53f}")
	ui.click_color:ToolTip("hc_click_color_tip")
	ui.box = mouse:Switch("hc_box", true, "\u{f065}")
	ui.box:ToolTip("hc_box_tip")
	local box = ui.box:Gear("hc_gear_box")
	local frame = box:Label("hc_box_border", "\u{f065}"):Gear("hc_gear_box")
	ui.box_color = frame:ColorPicker("hc_box_color", Color(255, 255, 255, 255), "\u{f53f}")
	ui.box_color:ToolTip("hc_box_color_tip")
	ui.box_width = frame:Slider("hc_box_width", 1, 8, 3, "%d px")
	ui.box_width:Icon("\u{f547}")
	ui.box_width:ToolTip("hc_box_width_tip")
	ui.box_fill = box:ColorPicker("hc_box_fill", Color(255, 255, 255, 25), "\u{f575}")
	ui.box_fill:ToolTip("hc_box_fill_tip")
end

local function refresh_disabled()
	local on = ui.enable:Get()
	local preset = ui.preset:Get()
	local custom = preset == 0
	local theme = preset == THEME_PRESET
	if sync_mouse_colors then sync_mouse_colors() end
	ui.debug:Disabled(not on)
	ui.copy_btn:Disabled(not on or custom)
	ui.reapply:Disabled(not on)
	ui.reset_btn:Disabled(not on)
	ui.dump_btn:Disabled(not on)
	ui.preset:Disabled(not on)
	ui.theme_spread:Disabled(not on or not theme)
	ui.accent:Disabled(not on or not custom)
	ui.bg:Disabled(not on or not custom)
	ui.border:Disabled(not on or not custom)
	ui.text:Disabled(not on or not custom)
	ui.wash:Disabled(not on)
	ui.bg_alpha:Disabled(not on)
	ui.z_hud:Disabled(not on)
	ui.hud_border:Disabled(not on or not ui.z_hud:Get() or not custom)
	ui.ability_border:Disabled(not on or not ui.z_hud:Get() or not custom)
	ui.innate:Disabled(not on or not ui.z_hud:Get() or not custom)
	ui.scepter:Disabled(not on or not ui.z_hud:Get() or not custom)
	ui.scepter_on:Disabled(not on or not ui.z_hud:Get() or not custom)
	ui.shard:Disabled(not on or not ui.z_hud:Get() or not custom)
	ui.shard_on:Disabled(not on or not ui.z_hud:Get() or not custom)
	ui.z_shop:Disabled(not on)
	ui.gold:Disabled(not on or not ui.z_shop:Get() or not custom)
	ui.shop_bg:Disabled(not on or not ui.z_shop:Get() or not custom)
	ui.shop_border:Disabled(not on or not ui.z_shop:Get() or not custom)
	ui.z_tab:Disabled(not on)
	ui.tab_bg:Disabled(not on or not ui.z_tab:Get() or not custom)
	ui.tab_border:Disabled(not on or not ui.z_tab:Get() or not custom)
	ui.z_topbar:Disabled(not on)
	ui.tod:Disabled(not on or not ui.z_topbar:Get() or not custom)
	ui.top_text:Disabled(not on or not ui.z_topbar:Get() or not custom)
	ui.z_extra:Disabled(not on)
	ui.glyph:Disabled(not on or not ui.z_extra:Get() or not custom)
	ui.z_bars:Disabled(not on)
	ui.hp:Disabled(not on or not ui.z_bars:Get() or not custom)
	ui.mp:Disabled(not on or not ui.z_bars:Get() or not custom)
	ui.xp:Disabled(not on or not ui.z_bars:Get() or not custom)
	ui.level:Disabled(not on or not ui.z_bars:Get() or not custom)
	ui.hp_regen:Disabled(not on or not ui.z_bars:Get() or not custom)
	ui.mp_regen:Disabled(not on or not ui.z_bars:Get() or not custom)
	ui.z_filter:Disabled(not on)
	ui.hue:Disabled(not on or not ui.z_filter:Get())
	ui.sat:Disabled(not on or not ui.z_filter:Get())
	ui.bri:Disabled(not on or not ui.z_filter:Get())
	ui.click:Disabled(not on)
	ui.box:Disabled(not on)
	ui.click_color:Disabled(not on or not ui.click:Get())
	ui.box_color:Disabled(not on or not ui.box:Get())
	ui.box_width:Disabled(not on or not ui.box:Get())
	ui.box_fill:Disabled(not on or not ui.box:Get())
	if not on then
		state.want_reset = true
	else
		state.force = true
	end
end

ui.enable:SetCallback(refresh_disabled, true)
ui.preset:SetCallback(function()
	state.theme_dirty = true
	refresh_disabled()
end)
ui.theme_spread:SetCallback(function()
	if sync_mouse_colors then sync_mouse_colors() end
end)
ui.accent:SetCallback(refresh_disabled)
ui.border:SetCallback(refresh_disabled)
ui.z_hud:SetCallback(refresh_disabled)
ui.z_shop:SetCallback(refresh_disabled)
ui.z_tab:SetCallback(refresh_disabled)
ui.z_topbar:SetCallback(refresh_disabled)
ui.z_extra:SetCallback(refresh_disabled)
ui.z_bars:SetCallback(refresh_disabled)
ui.z_filter:SetCallback(refresh_disabled)
ui.click:SetCallback(refresh_disabled, true)
ui.box:SetCallback(refresh_disabled, true)

local function hex_rgb(c)
	return string.format("%02x%02x%02x", math.floor(c.r), math.floor(c.g), math.floor(c.b))
end

local function hex_alpha(pct)
	local v = math.max(0, math.min(255, math.floor(pct * 2.55 + 0.5)))
	return string.format("%02x", v)
end

local function shade_hex(hex, factor)
	local r = tonumber(hex:sub(1, 2), 16) or 128
	local g = tonumber(hex:sub(3, 4), 16) or 128
	local b = tonumber(hex:sub(5, 6), 16) or 128
	local function clamp(v) return math.max(0, math.min(255, math.floor(v + 0.5))) end
	return string.format("%02x%02x%02x", clamp(r * factor), clamp(g * factor), clamp(b * factor))
end

local function clamp_range(x, lo, hi)
	if x < lo then return lo end
	if x > hi then return hi end
	return x
end

local function hex_from_rgb(r, g, b)
	local function byte(x)
		return math.floor(clamp_range(x, 0, 1) * 255 + 0.5)
	end
	return string.format("%02x%02x%02x", byte(r), byte(g), byte(b))
end

local function rgb_to_hsv(r, g, b)
	local mx = math.max(r, g, b)
	local mn = math.min(r, g, b)
	local d = mx - mn
	local h = 0
	if d > 1e-9 then
		if mx == r then
			h = ((g - b) / d) % 6
		elseif mx == g then
			h = (b - r) / d + 2
		else
			h = (r - g) / d + 4
		end
		h = h / 6
	end
	local s = 0
	if mx > 0 then s = d / mx end
	return h, s, mx
end

local function hsv_to_rgb(h, s, v)
	h = ((h % 1) + 1) % 1
	local i = math.floor(h * 6)
	local f = h * 6 - i
	local p = v * (1 - s)
	local q = v * (1 - f * s)
	local t = v * (1 - (1 - f) * s)
	local m = i % 6
	if m == 0 then return v, t, p end
	if m == 1 then return q, v, p end
	if m == 2 then return p, v, t end
	if m == 3 then return p, q, v end
	if m == 4 then return t, p, v end
	return v, p, q
end

local function style_rgb(name)
	local c = Menu.Style(name)
	if not c then return nil end
	local r, g, b = c.r, c.g, c.b
	if type(r) ~= "number" or type(g) ~= "number" or type(b) ~= "number" then return nil end
	if r > 1.5 or g > 1.5 or b > 1.5 then
		r, g, b = r / 255, g / 255, b / 255
	end
	return r, g, b
end

local THEME_ANCHORS = {
	"indication_active",
	"indication_inactive",
	"manabar",
	"healthbar_ally",
	"healthbar_enemy",
}

local function read_theme_base()
	local pr, pg, pb = style_rgb("primary")
	if not pr then pr, pg, pb = 0.72, 0.60, 1.0 end
	local bgr, bgg, bgb = style_rgb("additional_background")
	if not bgr then bgr, bgg, bgb = style_rgb("main_background") end
	if not bgr then bgr, bgg, bgb = 0.08, 0.07, 0.12 end
	local h0, s0, v0 = rgb_to_hsv(pr, pg, pb)
	local best_s, best_h, best_v = 0, 0, 0
	for i = 1, #THEME_ANCHORS do
		local ar, ag, ab = style_rgb(THEME_ANCHORS[i])
		if ar then
			local ah, as, av = rgb_to_hsv(ar, ag, ab)
			if as > best_s then
				best_s, best_h, best_v = as, ah, av
			end
		end
	end
	local hue, src_s, src_v = h0, s0, v0
	if s0 < 0.12 then
		if best_s > 0.15 then
			hue, src_s, src_v = best_h, best_s, best_v
		else
			hue, src_s, src_v = 0.75, 0.55, 0.95
		end
	end
	local base = {
		accent = hex_from_rgb(pr, pg, pb),
		hue = hue,
		sat = clamp_range(src_s * 1.3, 0.50, 0.82),
		val = clamp_range(src_v, 0.88, 1.0),
		bg_val = clamp_range(math.max(bgr, bgg, bgb) * 1.55, 0.075, 0.12),
	}
	local sig = string.format(
		"%.4f,%.4f,%.4f|%.4f,%.4f,%.4f|%.4f,%.4f,%.4f,%.4f",
		pr, pg, pb, bgr, bgg, bgb, base.hue, base.sat, base.val, base.bg_val
	)
	return base, sig
end

local function refresh_theme_base()
	local base, sig = read_theme_base()
	if state.theme_base and sig == state.theme_sig then
		state.theme_dirty = false
		return false
	end
	state.theme_base = base
	state.theme_sig = sig
	state.theme_dirty = false
	return true
end

local function ensure_theme_base()
	if not state.theme_base or state.theme_dirty then
		refresh_theme_base()
	end
	return state.theme_base
end

local function theme_palette()
	local base = ensure_theme_base()
	local spread = ui.theme_spread:Get() / 100
	local function c(offset, sat_mul, val_mul)
		local r, g, b = hsv_to_rgb(
			base.hue + (offset / 360) * spread,
			clamp_range(base.sat * sat_mul, 0, 1),
			clamp_range(base.val * val_mul, 0, 1)
		)
		return hex_from_rgb(r, g, b)
	end
	local function d(offset, sat_mul, val_mul)
		local r, g, b = hsv_to_rgb(
			base.hue + (offset / 360) * spread,
			clamp_range(base.sat * sat_mul, 0, 0.55),
			clamp_range(base.bg_val * val_mul, 0.05, 0.16)
		)
		return hex_from_rgb(r, g, b)
	end
	local function tint(sat, val, offset)
		local r, g, b = hsv_to_rgb(base.hue + (offset / 360) * spread, sat, val)
		return hex_from_rgb(r, g, b)
	end
	return {
		accent = base.accent,
		bg = d(0, 0.75, 1.0),
		shop_bg = d(8, 0.65, 1.06),
		tab_bg = d(-8, 0.65, 0.94),
		text = tint(0.09, 0.97, 0),
		top_text = tint(0.07, 0.95, 4),
		level = tint(0.20, 1.0, 8),
		border = c(6, 0.85, 0.84),
		hud_border = c(-10, 0.95, 0.93),
		ability_border = c(28, 1.05, 1.0),
		innate = c(-28, 1.0, 1.0),
		scepter = c(38, 0.55, 0.78),
		scepter_on = c(38, 1.02, 1.0),
		shard = c(-38, 0.55, 0.78),
		shard_on = c(-38, 1.02, 1.0),
		gold = c(12, 0.95, 1.0),
		shop_border = c(18, 0.85, 0.92),
		tab_border = c(-16, 0.85, 0.92),
		tod = c(24, 0.95, 1.0),
		glyph = c(-24, 0.95, 1.0),
		hp = c(46, 1.0, 0.96),
		mp = c(-46, 1.0, 0.96),
		xp = c(0, 0.55, 1.0),
		hp_regen = c(46, 0.78, 0.92),
		mp_regen = c(-46, 0.78, 0.92),
		wash = ui.wash:Get(),
		alpha = ui.bg_alpha:Get(),
		hue = 0,
		sat = 100,
		bri = 100,
	}
end

active_palette = function()
	local idx = ui.preset:Get()
	if idx == THEME_PRESET then return theme_palette() end
	local p = PRESETS[idx + 1]
	if p then
		return {
			accent = p.accent,
			bg = p.bg,
			border = p.accent,
			text = p.text,
			hud_border = p.accent,
			ability_border = p.accent,
			innate = p.accent,
			level = p.text,
			scepter = p.accent,
			scepter_on = p.accent,
			shard = p.accent,
			shard_on = p.accent,
			gold = p.accent,
			shop_bg = p.bg,
			shop_border = p.accent,
			tab_bg = p.bg,
			tab_border = p.accent,
			tod = p.accent,
			top_text = p.text,
			glyph = p.accent,
			hp = p.hp,
			mp = p.mp,
			xp = p.xp,
			hp_regen = p.accent,
			mp_regen = p.xp,
			wash = ui.wash:Get(),
			alpha = ui.bg_alpha:Get(),
			hue = p.hue,
			sat = p.sat,
			bri = p.bri,
		}
	end
	return {
		accent = hex_rgb(ui.accent:Get()),
		bg = hex_rgb(ui.bg:Get()),
		border = hex_rgb(ui.border:Get()),
		text = hex_rgb(ui.text:Get()),
		hud_border = hex_rgb(ui.hud_border:Get()),
		ability_border = hex_rgb(ui.ability_border:Get()),
		innate = hex_rgb(ui.innate:Get()),
		level = hex_rgb(ui.level:Get()),
		scepter = hex_rgb(ui.scepter:Get()),
		scepter_on = hex_rgb(ui.scepter_on:Get()),
		shard = hex_rgb(ui.shard:Get()),
		shard_on = hex_rgb(ui.shard_on:Get()),
		gold = hex_rgb(ui.gold:Get()),
		shop_bg = hex_rgb(ui.shop_bg:Get()),
		shop_border = hex_rgb(ui.shop_border:Get()),
		tab_bg = hex_rgb(ui.tab_bg:Get()),
		tab_border = hex_rgb(ui.tab_border:Get()),
		tod = hex_rgb(ui.tod:Get()),
		top_text = hex_rgb(ui.top_text:Get()),
		glyph = hex_rgb(ui.glyph:Get()),
		hp = hex_rgb(ui.hp:Get()),
		mp = hex_rgb(ui.mp:Get()),
		xp = hex_rgb(ui.xp:Get()),
		hp_regen = hex_rgb(ui.hp_regen:Get()),
		mp_regen = hex_rgb(ui.mp_regen:Get()),
		wash = ui.wash:Get(),
		alpha = ui.bg_alpha:Get(),
		hue = ui.hue:Get(),
		sat = ui.sat:Get(),
		bri = ui.bri:Get(),
	}
end

local function set_picker_color(picker, color)
	local cur = picker:Get()
	if math.floor(cur.r + 0.5) ~= color.r
		or math.floor(cur.g + 0.5) ~= color.g
		or math.floor(cur.b + 0.5) ~= color.b
		or math.floor(cur.a + 0.5) ~= color.a then
		picker:Set(color)
	end
end

sync_mouse_colors = function()
	local pal = active_palette()
	local accent = color_from_hex(pal.accent)
	local border = color_from_hex(pal.border)
	set_picker_color(ui.click_color, accent)
	set_picker_color(ui.box_color, border)
	set_picker_color(ui.box_fill, Color(accent.r, accent.g, accent.b, 25))
end

sync_mouse_colors()

local function hud_context()
	return Panorama.GetPanelByName("HUDElements", false)
		or Panorama.GetPanelByName("Hud", false)
		or Panorama.GetPanelByName("DotaHud", false)
		or "Hud"
end

local LEGACY_IDS = {
	"lower_hud", "HudChat", "ChatLinesPanel", "ChatControls", "FightRecap",
	"RoshanTimer", "TormentorTimer", "TopBarRadiantTeam", "TopBarDireTeam",
	"TopBarScoreAndClock", "stats_container", "inventory_composition_layer_container",
	"ScoreboardContainer", "TimeOfDayBG", "StatBranchBGBranchWell", "QuickBuyRows",
	"StickyItemSlotContainer", "stash_lower", "stash_middle", "stash_upper",
	"ItemBuild", "GuideBrowser", "NeutralItemPicker", "TeamScoreboard",
	"RadiantTeamContainer", "DireTeamContainer", "SharedUnitControl", "ScoreboardFooter",
	"scoreboard", "ChatInput", "HUDSkinPortrait", "HUDSkinAbilityContainerBG",
	"HUDSkinInventoryBG", "center_bg", "shop_launcher_bg", "ShopButton",
}

local LEGACY_JS_LIST = '["' .. table.concat(LEGACY_IDS, '","') .. '"]'

local RESET_JS = ([=[
(function(){
	var root = $.GetContextPanel();
	while (root && root.GetParent && root.GetParent()) { root = root.GetParent(); }
	if (!root) { return false; }
	function clearProp(p, k) {
		try {
			var css = k.replace(/[A-Z]/g, function(c) { return "-" + c.toLowerCase(); });
			if (p.ClearPropertyFromCode) { p.ClearPropertyFromCode(css); }
			p.style[k] = null;
		} catch (e) {}
	}
	if (root.__hc && root.__hc.reset) {
		try { root.__hc.reset(); } catch (e) {}
	}
	if (root.__hc_touched) {
		var list = root.__hc_touched;
		for (var i = 0; i < list.length; i++) {
			var item = list[i];
			if (item.p && item.p.IsValid && item.p.IsValid()) {
				clearProp(item.p, item.k);
			}
		}
	}
	var legacy = %s;
	var props = ["background-color", "border-color", "border-brush", "box-shadow", "wash-color", "hue-rotation", "saturation", "brightness", "text-shadow"];
	for (var j = 0; j < legacy.length; j++) {
		var p = root.FindChildTraverse(legacy[j]);
		if (p && p.IsValid && p.IsValid()) {
			for (var k = 0; k < props.length; k++) { clearProp(p, props[k]); }
		}
	}
	var forceClear = ["FightRecap", "lower_hud", "HudChat", "ChatLinesPanel"];
	for (var c = 0; c < forceClear.length; c++) {
		var fc = root.FindChildTraverse(forceClear[c]);
		if (fc && fc.IsValid && fc.IsValid()) {
			try { fc.style.backgroundColor = "#00000000"; } catch (e) {}
			try { fc.style.borderColor = "#00000000"; } catch (e) {}
		}
	}
	root.__hc = null;
	root.__hc_touched = [];
	root.__hc_map = {};
	return true;
})();
]=]):format(LEGACY_JS_LIST)

local INSTALL_JS = [=[
(function(){
	var root = $.GetContextPanel();
	while (root && root.GetParent && root.GetParent()) { root = root.GetParent(); }
	if (!root) { return false; }
	if (root.__hc && root.__hc.ver === 12) { return true; }
	function isValid(p) { return !!(p && p.IsValid && p.IsValid()); }
	function clearProp(p, k) {
		if (!isValid(p)) { return; }
		try {
			var css = k.replace(/[A-Z]/g, function(c) { return "-" + c.toLowerCase(); });
			if (p.ClearPropertyFromCode) { p.ClearPropertyFromCode(css); }
			p.style[k] = null;
		} catch (e) {}
	}
	var cache = {};
	var secs = {
		main: { gen: 0, list: [] },
		ab: { gen: 0, list: [] },
		aghs: { gen: 0, list: [] },
		shopItems: { gen: 0, list: [] },
		qb: { gen: 0, list: [] },
		comb: { gen: 0, list: [] },
		branch: { gen: 0, list: [] },
	};
	var cfg = null;
	var st = {
		abSig: "",
		aghsSig: "",
		shopOpen: false,
		shopDirty: true,
		shopGold: "",
		shopTabSig: "",
		shopItemsCache: null,
		shopSlotCache: null,
		shopOvCache: null,
		lastShopBorder: "",
		lastShopBorderSolid: "",
		qbSig: "",
		qbCache: null,
		combSig: "",
		branchSig: "",
		branchNext: 0,
		pinT: 0,
		topRadBars: null,
		topDirBars: null,
		topRadBg: null,
		topDirBg: null,
		hpLeft: null,
		hpRight: null,
		mpLeft: null,
		mpRight: null,
		courierIcons: null,
		courierBtns: null,
	};
	function get(key, fn) {
		var p = cache[key];
		if (isValid(p)) { return p; }
		p = fn();
		cache[key] = isValid(p) ? p : null;
		return cache[key];
	}
	function getRoot(id) {
		return get("r:" + id, function() { return root.FindChildTraverse(id); });
	}
	function getUnder(pKey, parent, id) {
		if (!isValid(parent)) { return null; }
		return get(pKey + ":" + id, function() { return parent.FindChildTraverse(id); });
	}
	function put(secName, p, prop, val) {
		if (!isValid(p)) { return 0; }
		var sec = secs[secName];
		var meta = null;
		try {
			meta = p.__hc_s;
			if (!meta) {
				meta = {};
				p.__hc_s = meta;
			}
		} catch (e) { meta = null; }
		var e = meta ? meta[prop] : null;
		if (e) {
			if (e.sec !== secName) {
				e.sec = secName;
				e.gen = sec.gen;
				sec.list.push(e);
			} else {
				e.gen = sec.gen;
			}
			if (e.v === val) { return 0; }
			try { p.style[prop] = val; e.v = val; return 1; } catch (err) { return 0; }
		}
		try {
			p.style[prop] = val;
			if (meta) {
				var ne = { p: p, k: prop, v: val, sec: secName, gen: sec.gen };
				meta[prop] = ne;
				sec.list.push(ne);
			}
			return 1;
		} catch (err) {
			return 0;
		}
	}
	function sweep(secName) {
		var sec = secs[secName];
		var list = sec.list;
		var gen = sec.gen;
		var w = 0;
		for (var i = 0; i < list.length; i++) {
			var e = list[i];
			if (e.sec !== secName) { continue; }
			if (!isValid(e.p)) { continue; }
			if (e.gen !== gen) {
				clearProp(e.p, e.k);
				var meta = e.p.__hc_s;
				if (meta && meta[e.k] === e) { delete meta[e.k]; }
				continue;
			}
			list[w++] = e;
		}
		list.length = w;
	}
	function clearSec(secName) {
		var sec = secs[secName];
		sec.gen++;
		sweep(secName);
	}
	function tint(secName, p, color, bri) {
		if (!isValid(p) || !color) { return; }
		put(secName, p, "saturation", "0");
		put(secName, p, "washColor", color);
		if (bri) { put(secName, p, "brightness", bri); }
	}
	function applyFilterList(secName, ids, c) {
		var hd = c.hue + "deg";
		for (var i = 0; i < ids.length; i++) {
			var fp = getRoot(ids[i]);
			if (fp) {
				put(secName, fp, "hue-rotation", hd);
				put(secName, fp, "saturation", c.sat);
				put(secName, fp, "brightness", c.bri);
			}
		}
	}
	function getHudHost() { return get("hudHost", function() { return root.FindChildTraverse("HUDElements"); }); }
	function getLower() {
		var hh = getHudHost();
		return hh ? getUnder("hh", hh, "lower_hud") : getRoot("lower_hud");
	}
	function getCenter() { return getUnder("lo", getLower(), "center_block"); }
	function getAbilities() { return getUnder("ct", getCenter(), "abilities"); }
	function getShop() { return getRoot("shop"); }
	function getSlb() { return getUnder("lo", getLower(), "shop_launcher_block"); }
	function getScoreboard() { return getRoot("scoreboard"); }
	function getTopbar() { return getRoot("topbar"); }
	function getQb() { return getRoot("QuickBuyRows"); }
	function getAghs() { return getUnder("ct", getCenter(), "AghsStatusContainer"); }
	function isShopOpen(shop) {
		if (isValid(shop) && shop.BHasClass && shop.BHasClass("ShopOpen")) { return true; }
		var stash = getRoot("stash");
		if (isValid(stash) && stash.BHasClass && stash.BHasClass("ShopOpen")) { return true; }
		var hh = getHudHost();
		if (isValid(hh) && hh.BHasClass && hh.BHasClass("ShopOpen")) { return true; }
		var hud = getRoot("Hud") || getRoot("DotaHud");
		if (isValid(hud) && hud.BHasClass && hud.BHasClass("ShopOpen")) { return true; }
		if (root.BHasClass && root.BHasClass("ShopOpen")) { return true; }
		return false;
	}
	function validArray(arr) {
		if (!arr || !arr.length) { return false; }
		for (var i = 0; i < arr.length; i++) {
			if (!isValid(arr[i])) { return false; }
		}
		return true;
	}
	function getClassCache(key, host, cls) {
		var arr = st[key];
		if (arr && validArray(arr)) { return arr; }
		if (!isValid(host) || !host.FindChildrenWithClassTraverse) { st[key] = null; return []; }
		arr = host.FindChildrenWithClassTraverse(cls);
		st[key] = arr;
		return arr;
	}
	function getNestedBars(key, topId) {
		var arr = st[key];
		if (arr && validArray(arr)) { return arr; }
		var host = getRoot(topId);
		if (!isValid(host) || !host.FindChildrenWithClassTraverse) { st[key] = null; return []; }
		var mids = host.FindChildrenWithClassTraverse("TopBarHealthBar");
		var out = [];
		for (var i = 0; i < mids.length; i++) {
			var leaves = mids[i].FindChildrenWithClassTraverse("ProgressBarLeft");
			for (var j = 0; j < leaves.length; j++) { out.push(leaves[j]); }
		}
		st[key] = out;
		return out;
	}
	function buildShopItemCache(shop) {
		var items = [];
		function walk(node, d) {
			if (!isValid(node) || d > 14) { return; }
			if (node.paneltype === "DOTAShopItem") {
				var ov = node.FindChildTraverse("CanPurchaseOverlay") || node.FindChildTraverse("Border") || node.FindChildTraverse("CanPurchase");
				items.push({ item: node, ov: isValid(ov) ? ov : null });
				return;
			}
			var cnt = node.GetChildCount ? node.GetChildCount() : 0;
			for (var k = 0; k < cnt; k++) { walk(node.GetChild(k), d + 1); }
		}
		walk(shop, 0);
		var slots = [];
		var slotClasses = ["ShopItemSlot", "ShopTab", "TabButton"];
		if (shop.FindChildrenWithClassTraverse) {
			for (var si = 0; si < slotClasses.length; si++) {
				var found = shop.FindChildrenWithClassTraverse(slotClasses[si]);
				for (var fi = 0; fi < found.length; fi++) { slots.push(found[fi]); }
			}
		}
		var ovs = shop.FindChildrenWithClassTraverse ? shop.FindChildrenWithClassTraverse("CanPurchaseOverlay") : [];
		st.shopItemsCache = items;
		st.shopSlotCache = slots;
		st.shopOvCache = ovs;
	}
	function checkShopCacheValid() {
		var items = st.shopItemsCache;
		if (!items || !items.length) { return false; }
		var mid = items.length >> 1;
		if (!isValid(items[0].item) || !isValid(items[mid].item) || !isValid(items[items.length - 1].item)) { return false; }
		var slots = st.shopSlotCache;
		if (slots && slots.length && (!isValid(slots[0]) || !isValid(slots[slots.length - 1]))) { return false; }
		var ovs = st.shopOvCache;
		if (ovs && ovs.length && (!isValid(ovs[0]) || !isValid(ovs[ovs.length - 1]))) { return false; }
		return true;
	}
	function getShopTabSig(shop) {
		var ids = ["GridMainShop", "GridBasicItems", "GridUpgrades", "GridNeutrals", "GridTeamItems", "GridCommonItems", "PinnedItems", "ItemBuild", "GuideBrowser"];
		var sig = "";
		for (var i = 0; i < ids.length; i++) {
			var p = getUnder("sh", shop, ids[i]);
			sig += (p && p.GetChildCount ? p.GetChildCount() : 0) + (p && p.visible ? "v" : "") + ":";
		}
		if (shop.BHasClass) {
			sig += (shop.BHasClass("ShowNeutralItems") ? "n" : "") + (shop.BHasClass("ShowTeamItems") ? "t" : "") + (shop.BHasClass("ShowSearchResults") ? "s" : "");
		}
		var search = getUnder("sh", shop, "SearchBox");
		sig += ":" + ((search && search.text) ? search.text : "");
		return sig;
	}
	function runShopItems(forceRebuild) {
		if (!cfg || !cfg.zShop) { clearSec("shopItems"); return; }
		var shop = getShop();
		if (!isValid(shop)) { return; }
		var tabSig = getShopTabSig(shop);
		if (forceRebuild || !checkShopCacheValid() || tabSig !== st.shopTabSig) {
			st.shopTabSig = tabSig;
			buildShopItemCache(shop);
		}
		secs.shopItems.gen++;
		var sb = cfg.shopBorder;
		var sbs = cfg.shopBorderSolid;
		var slots = st.shopSlotCache;
		for (var si = 0; si < slots.length; si++) {
			var sp = slots[si];
			if (isValid(sp)) {
				put("shopItems", sp, "borderBrush", sb);
				put("shopItems", sp, "borderColor", sb);
			}
		}
		var ovs = st.shopOvCache;
		for (var oi = 0; oi < ovs.length; oi++) {
			if (isValid(ovs[oi])) { tint("shopItems", ovs[oi], sbs, "1.45"); }
		}
		var items = st.shopItemsCache;
		for (var ii = 0; ii < items.length; ii++) {
			var row = items[ii];
			var it = row.item;
			if (!isValid(it)) { continue; }
			if (row.ov && isValid(row.ov)) { tint("shopItems", row.ov, sbs, "1.45"); }
			if (it.BHasClass && it.BHasClass("CanPurchase")) {
				put("shopItems", it, "borderBrush", sb);
				put("shopItems", it, "borderColor", sb);
			}
		}
		sweep("shopItems");
	}
	function getGoldText() {
		var sbtn = getUnder("slb", getSlb(), "ShopButton");
		var gl = sbtn ? getUnder("sb", sbtn, "GoldLabel") : null;
		return (gl && gl.text !== undefined) ? String(gl.text) : "";
	}
	function getQbSig(qb) {
		if (!isValid(qb)) { return ""; }
		var cnt = qb.GetChildCount ? qb.GetChildCount() : 0;
		var sig = String(cnt);
		for (var qi = 0; qi < cnt; qi++) {
			var r = qb.GetChild(qi);
			sig += ":" + (r && r.GetChildCount ? r.GetChildCount() : 0);
		}
		return sig;
	}
	function runQb(forceRebuild) {
		if (!cfg || !cfg.zShop) { clearSec("qb"); return; }
		var qb = getQb();
		if (!isValid(qb)) { return; }
		var sig = getQbSig(qb);
		if (forceRebuild || sig !== st.qbSig || !st.qbCache) {
			st.qbSig = sig;
			var arr = [];
			var qCnt = qb.GetChildCount();
			for (var qi = 0; qi < qCnt; qi++) {
				var qRow = qb.GetChild(qi);
				var qKids = qRow.GetChildCount ? qRow.GetChildCount() : 0;
				for (var qj = 0; qj < qKids; qj++) {
					var qp = qRow.GetChild(qj);
					var qo = qp && qp.FindChildTraverse && qp.FindChildTraverse("CanPurchaseOverlay");
					if (isValid(qo)) { arr.push(qo); }
				}
			}
			st.qbCache = arr;
		}
		secs.qb.gen++;
		var sbs = cfg.shopBorderSolid;
		for (var i = 0; i < st.qbCache.length; i++) {
			if (isValid(st.qbCache[i])) { tint("qb", st.qbCache[i], sbs, "1.45"); }
		}
		sweep("qb");
	}
	function getCombHost() {
		var shop = getShop();
		return isValid(shop) ? getUnder("sh", shop, "ItemCombines") : null;
	}
	function walkComb(node, d, fn) {
		if (!isValid(node) || d > 11) { return; }
		fn(node, d);
		var cnt = node.GetChildCount ? node.GetChildCount() : 0;
		for (var i = 0; i < cnt; i++) { walkComb(node.GetChild(i), d + 1, fn); }
	}
	function getCombSig() {
		var host = getCombHost();
		if (!isValid(host)) { return ""; }
		var sig = "";
		walkComb(host, 0, function(p) {
			sig += (p.id || "") + (p.itemname || "") + (p.GetChildCount ? p.GetChildCount() : 0) + ",";
		});
		return sig;
	}
	function runComb() {
		if (!cfg || !cfg.zShop) { clearSec("comb"); return; }
		var host = getCombHost();
		if (!isValid(host)) { return; }
		secs.comb.gen++;
		var sbs = cfg.shopBorderSolid;
		var sb = cfg.shopBorder;
		var conn = null;
		walkComb(host, 0, function(p) {
			var pt = p.paneltype || "";
			var id = p.id || "";
			if (id === "ConnectorsContainer") { conn = p; }
			if (pt === "DOTAShopItem") {
				var ov = p.FindChildTraverse("CanPurchaseOverlay") || p.FindChildTraverse("Border");
				if (ov) { tint("comb", ov, sbs, "1.45"); }
				put("comb", p, "borderBrush", sb);
				put("comb", p, "borderColor", sb);
			}
		});
		if (isValid(conn)) {
			walkComb(conn, 0, function(p, d) {
				if (d === 0) { return; }
				tint("comb", p, sbs, "1.3");
				put("comb", p, "backgroundColor", sbs);
			});
		}
		sweep("comb");
	}
	function getBranchHost() {
		var p = cache["branchHost"];
		if (isValid(p)) { return p; }
		cache["branchHost"] = null;
		var t = Date.now();
		if (t < st.branchNext) { return null; }
		st.branchNext = t + 600;
		var h = root.FindChildTraverse("DOTAStatBranch");
		if (isValid(h)) { cache["branchHost"] = h; return h; }
		return null;
	}
	function getBranchSig() {
		var host = getBranchHost();
		if (!isValid(host)) { return ""; }
		var sig = "";
		walkComb(host, 0, function(p) {
			if (!p.BHasClass) { return; }
			sig += (p.BHasClass("BranchChosen") ? "c" : "") + (p.BHasClass("BranchActive") ? "a" : "") + (p.BHasClass("LeftBranchActive") ? "l" : "") + (p.BHasClass("RightBranchActive") ? "r" : "") + (p.BHasClass("Disabled") ? "d" : "") + (p.BHasClass("active_level") ? "L" : "") + (p.BHasClass("BorderEdge") ? ((p.actuallayoutwidth || 0) > 0 ? "e" : "o") : "") + ",";
		});
		return sig + (host.BHasClass("ShowStatBranchAsTooltip") ? "T" : "");
	}
	function runBranch() {
		if (!cfg || !cfg.zHud) { clearSec("branch"); return; }
		var host = getBranchHost();
		if (!isValid(host)) { return; }
		secs.branch.gen++;
		var hb = cfg.hudBorder;
		var acc = cfg.accent;
		walkComb(host, 0, function(p) {
			if (!p.BHasClass) { return; }
			if (p.BHasClass("BranchChosen")) {
				put("branch", p, "borderBrush", acc);
				put("branch", p, "borderColor", acc);
			}
			if (p.BHasClass("LevelBG")) { tint("branch", p, acc, "1.35"); }
			if (p.BHasClass("BorderEdge")) { put("branch", p, "backgroundColor", acc); tint("branch", p, acc, "1.35"); put("branch", p, "boxShadow", "fill " + acc.substring(0, 7) + "66 0px 0px 6px 0px"); }
			if (p.id === "RecommendedUpgradeOverlay") { tint("branch", p, acc, "1.3"); }
			if (p.BHasClass("StatBonusLabel")) { var par = p.GetParent ? p.GetParent() : null; if (!(par && par.BHasClass && par.BHasClass("Disabled"))) { put("branch", p, "color", cfg.text); } }
			if (p.BHasClass("LevelPanel") && p.BHasClass("active_level")) { put("branch", p, "backgroundColor", acc); }
			if (p.BHasClass("BranchPair") && p.BHasClass("BranchActive")) { tint("branch", p, acc, "1.3"); }
		});
		sweep("branch");
	}
	function autoClosePinned() {
		var host = getBranchHost();
		if (!isValid(host)) { st.pinT = 0; return; }
		var pinned = null;
		var anc = host;
		for (var i = 0; i < 10 && anc; i++) {
			if (anc.BHasClass && anc.BHasClass("ShowStatBranch") && !anc.BHasClass("ShowStatBranchAsTooltip")) { pinned = anc; break; }
			anc = anc.GetParent ? anc.GetParent() : null;
		}
		if (!pinned) { st.pinT = 0; return; }
		var active = false;
		walkComb(host, 0, function(p) {
			if (p.BHasClass && p.BHasClass("BranchActive")) { active = true; }
		});
		var now = Date.now();
		if (active) { st.pinT = 0; return; }
		var hov = false;
		try { hov = host.BHasHoverStyle ? host.BHasHoverStyle() : false; } catch (e) { hov = false; }
		if (hov || !st.pinT) { st.pinT = now; return; }
		if (now - st.pinT > 1200) {
			try { pinned.SetHasClass("ShowStatBranch", false); } catch (e2) {}
			st.pinT = 0;
		}
	}
	function getAghsSig() {
		var aghs = getAghs();
		if (!isValid(aghs)) { return ""; }
		return (aghs.BHasClass("HasScepter") ? "1" : "0") + (aghs.BHasClass("HasShard") ? "1" : "0");
	}
	function runAghs() {
		if (!cfg || !cfg.zHud) { clearSec("aghs"); return; }
		var aghs = getAghs();
		if (!isValid(aghs)) { return; }
		secs.aghs.gen++;
		var hs = aghs.BHasClass("HasScepter");
		var hsh = aghs.BHasClass("HasShard");
		var sc = hs ? cfg.scepterOn : cfg.scepter;
		var sh = hsh ? cfg.shardOn : cfg.shard;
		tint("aghs", getUnder("ag", aghs, "AghsStatusScepter"), sc, hs ? "1.6" : "3.6");
		tint("aghs", getUnder("ag", aghs, "AghsStatusScepterScene"), sc);
		tint("aghs", getUnder("ag", aghs, "AghsStatusShard"), sh, hsh ? "1.6" : "3.6");
		tint("aghs", getUnder("ag", aghs, "AghsStatusShardScene"), sh);
		if (cfg.zFilter) {
			put("aghs", aghs, "hue-rotation", cfg.hue + "deg");
			put("aghs", aghs, "saturation", cfg.sat);
			put("aghs", aghs, "brightness", cfg.bri);
		}
		sweep("aghs");
	}
	function getAbSig() {
		var abilities = getAbilities();
		if (!isValid(abilities)) { return ""; }
		var cnt = abilities.GetChildCount();
		var sig = String(cnt);
		for (var i = 0; i < cnt; i++) {
			var ab = abilities.GetChild(i);
			sig += ab.BHasClass("could_level_up") ? "1" : "0";
			var lv = ab.FindChildTraverse("AbilityLevelContainer");
			if (lv) {
				var pcnt = lv.GetChildCount();
				for (var pi = 0; pi < pcnt; pi++) {
					var pip = lv.GetChild(pi);
					sig += pip.BHasClass("active_level") ? "a" : (pip.BHasClass("next_level") ? "n" : ".");
				}
			}
			sig += "|";
		}
		return sig;
	}
	function runAbilities() {
		if (!cfg || !cfg.zHud) { clearSec("ab"); return; }
		var abilities = getAbilities();
		if (!isValid(abilities)) { return; }
		secs.ab.gen++;
		var acc = cfg.accent;
		var hb = cfg.hudBorder;
		var abCol = cfg.abilityBorder;
		var hg = cfg.hudGlow;
		var hd = cfg.hue + "deg";
		var cnt = abilities.GetChildCount();
		var fIds = ["LevelUpTab", "LearnModeButton", "ActiveAbilityBorder", "AbilityLevelContainer"];
		for (var ai = 0; ai < cnt; ai++) {
			var ab = abilities.GetChild(ai);
			tint("ab", ab.FindChildTraverse("LevelUpButton"), acc);
			tint("ab", ab.FindChildTraverse("LevelUpIcon"), acc);
			tint("ab", ab.FindChildTraverse("LevelUpLight"), acc);
			var aab = ab.FindChildTraverse("ActiveAbilityBorder");
			put("ab", aab, "borderBrush", abCol);
			put("ab", aab, "borderColor", abCol);
			var acb = ab.FindChildTraverse("AbilityChargesBorder");
			put("ab", acb, "borderBrush", abCol);
			put("ab", acb, "boxShadow", "fill " + abCol.substring(0, 7) + "66 0px 0px 6px 0px");
			tint("ab", ab.FindChildTraverse("AbilityBevel"), abCol);
			var lv = ab.FindChildTraverse("AbilityLevelContainer");
			if (lv) {
				var clu = ab.BHasClass("could_level_up");
				var pcnt = lv.GetChildCount();
				for (var pi = 0; pi < pcnt; pi++) {
					var pip = lv.GetChild(pi);
					if (pip.BHasClass("LevelPanel") && pip.BHasClass("active_level")) {
						put("ab", pip, "backgroundColor", acc);
					}
					if (pip.BHasClass("next_level") && clu) {
						put("ab", pip, "borderBrush", hb);
						put("ab", pip, "boxShadow", hg);
					}
				}
			}
			if (cfg.zFilter) {
				for (var fj = 0; fj < fIds.length; fj++) {
					var fp = ab.FindChildTraverse(fIds[fj]);
					if (fp) {
						put("ab", fp, "hue-rotation", hd);
						put("ab", fp, "saturation", cfg.sat);
						put("ab", fp, "brightness", cfg.bri);
					}
				}
			}
		}
		sweep("ab");
	}
	function runMain() {
		var c = cfg;
		secs.main.gen++;
		var center = getCenter();
		if (c.zHud) {
			if (center) {
				tint("main", getUnder("ct", center, "InnateIcon"), c.innate, "1.45");
				tint("main", getUnder("ct", center, "StatBranchBGBranchWell"), c.accent, "1.6");
				tint("main", getUnder("ct", center, "StatBranchGraphics"), c.accent, "1.4");
				var lsf = getUnder("ct", center, "level_stats_frame");
				if (lsf) {
					tint("main", getUnder("lsf", lsf, "LevelUpButton"), c.accent);
					tint("main", getUnder("lsf", lsf, "LevelUpIcon"), c.accent);
					tint("main", getUnder("lsf", lsf, "LevelUpGlow"), c.accent);
				}
			}
			var hB = ["minimap_block", "minimap_container", "PortraitContainer", "center_bg"];
			for (var hi = 0; hi < hB.length; hi++) {
				var hp = getRoot(hB[hi]);
				put("main", hp, "borderBrush", c.hudBorder);
				put("main", hp, "borderColor", c.hudBorder);
			}
			var mm = getRoot("minimap_block");
			put("main", mm, "boxShadow", c.hudGlow);
			put("main", mm, "borderBrush", c.border);
			put("main", getRoot("center_bg"), "borderTopColor", c.border);
		}
		if (c.zShop) {
			var shop = getShop();
			if (shop) {
				var shopBgs = ["Main", "GridMainShop", "GridTeamItems", "GridCommonItems", "ShopHeader"];
				for (var sbi = 0; sbi < shopBgs.length; sbi++) {
					put("main", getUnder("sh", shop, shopBgs[sbi]), "backgroundColor", c.shopBg);
				}
				var shopBorderIds = ["Main", "ShopHeader", "GridMainShop", "GridMainShopContents", "GridBasicItems", "GridUpgrades", "GridNeutrals", "PinnedItems", "CommonItems", "QuickBuyRows", "ShopTabs", "SearchBox", "SearchContainer"];
				for (var sri = 0; sri < shopBorderIds.length; sri++) {
					var srp = getUnder("sh", shop, shopBorderIds[sri]);
					put("main", srp, "borderBrush", c.shopBorder);
					put("main", srp, "borderColor", c.shopBorder);
				}
				put("main", getUnder("sh", shop, "Main"), "boxShadow", c.shopGlow);
				var shopLines = ["Main", "PinnedItems", "ShopTabs", "ShopHeader"];
				for (var sli = 0; sli < shopLines.length; sli++) {
					var slp = getUnder("sh", shop, shopLines[sli]);
					put("main", slp, "borderTopColor", c.shopBorder);
					put("main", slp, "borderBottomColor", c.shopBorder);
					put("main", slp, "borderLeftColor", c.shopBorder);
					put("main", slp, "borderRightColor", c.shopBorder);
				}
			}
			var slb = getSlb();
			var sbtn = slb ? getUnder("slb", slb, "ShopButton") : null;
			if (sbtn) {
				put("main", sbtn, "backgroundColor", c.shopBg);
				put("main", sbtn, "backgroundImgOpacity", "0.28");
				tint("main", getUnder("sb", sbtn, "GoldIcon"), c.gold, "1.35");
				put("main", getUnder("sb", sbtn, "GoldLabel"), "color", c.gold);
			}
			if (slb) {
				var sbo = getUnder("slb", slb, "ShopButtonBuybackOverlay");
				tint("main", sbo, c.gold, "1.35");
				tint("main", getUnder("slb", slb, "shop_launcher_bg"), c.shopBg);
				put("main", sbo, "borderBrush", c.shopBorder);
				var qbo = getUnder("slb", slb, "QuickBuyRowsBuybackOverlay");
				put("main", qbo, "borderBrush", c.border);
				clearProp(qbo, "boxShadow");
			}
			var stash = getRoot("stash_bg");
			put("main", stash, "backgroundColor", c.shopBg);
			put("main", stash, "borderBrush", c.shopBorder);
			put("main", stash, "borderColor", c.shopBorder);
			put("main", getRoot("StickySlot"), "borderBrush", c.shopBorder);
			put("main", getRoot("BuybackHeader"), "color", c.gold);
			put("main", getRoot("BuybackDelta"), "washColor", c.gold);
		}
		if (c.zTab) {
			var sb = getScoreboard();
			if (sb) {
				var tabIds = ["Background", "RadiantHeader", "DireHeader"];
				for (var ti = 0; ti < tabIds.length; ti++) {
					var tp = getUnder("tab", sb, tabIds[ti]);
					put("main", tp, "backgroundColor", c.tabBg);
					put("main", tp, "borderBrush", c.tabBorder);
					put("main", tp, "borderColor", c.tabBorder);
				}
				put("main", getUnder("tab", sb, "Background"), "boxShadow", c.tabGlow);
			}
		}
		if (c.zTopbar) {
			var topText = ["GameTime", "TopBarRadiantScore", "TopBarDireScore", "TimeUntil"];
			for (var tti = 0; tti < topText.length; tti++) {
				put("main", getRoot(topText[tti]), "color", c.topText);
			}
			var tb = getTopbar();
			if (tb) {
				tint("main", getUnder("tb", tb, "DayTime"), c.tod);
				tint("main", getUnder("tb", tb, "DayGlow"), c.tod);
				tint("main", getUnder("tb", tb, "NightTime"), c.tod);
				tint("main", getUnder("tb", tb, "NightGlow"), c.tod);
			}
			var rBars = getNestedBars("topRadBars", "TopBarRadiantTeam");
			for (var rbi = 0; rbi < rBars.length; rbi++) { put("main", rBars[rbi], "backgroundColor", c.hpMid); }
			var dBars = getNestedBars("topDirBars", "TopBarDireTeam");
			for (var dbi = 0; dbi < dBars.length; dbi++) { put("main", dBars[dbi], "backgroundColor", c.hpDark); }
		}
		if (c.zExtra) {
			var slb2 = getSlb();
			if (slb2) {
				var cIcons = getClassCache("courierIcons", slb2, "CourierButtonIcon");
				for (var ci = 0; ci < cIcons.length; ci++) { tint("main", cIcons[ci], c.glyph, "1.4"); }
				var cBtns = getClassCache("courierBtns", slb2, "CourierButton");
				for (var cb = 0; cb < cBtns.length; cb++) { put("main", cBtns[cb], "borderBrush", c.border); }
			}
			var gIds = ["GlyphScanContainer", "glyph", "radar"];
			for (var gi = 0; gi < gIds.length; gi++) { tint("main", getRoot(gIds[gi]), c.glyph); }
		}
		if (c.zBars) {
			var hpHost = getRoot("HealthProgress");
			var hpL = getClassCache("hpLeft", hpHost, "ProgressBarLeft");
			for (var hli = 0; hli < hpL.length; hli++) { put("main", hpL[hli], "backgroundColor", c.hpGrad); }
			var hpR = getClassCache("hpRight", hpHost, "ProgressBarRight");
			for (var hri = 0; hri < hpR.length; hri++) { put("main", hpR[hri], "backgroundColor", c.track); }
			put("main", getRoot("HealthBurner"), "washColor", c.hpMid);
			put("main", getRoot("HealthRegenLabel"), "color", c.hpRegen);
			var mpHost = getRoot("ManaProgress");
			var mpL = getClassCache("mpLeft", mpHost, "ProgressBarLeft");
			for (var mli = 0; mli < mpL.length; mli++) { put("main", mpL[mli], "backgroundColor", c.mpGrad); }
			var mpR = getClassCache("mpRight", mpHost, "ProgressBarRight");
			for (var mri = 0; mri < mpR.length; mri++) { put("main", mpR[mri], "backgroundColor", c.track); }
			put("main", getRoot("ManaBurner"), "washColor", c.mpMid);
			put("main", getRoot("ManaRegenLabel"), "color", c.mpRegen);
			var xpHost = getRoot("xp");
			if (xpHost) {
				tint("main", getUnder("xp", xpHost, "CircularXPProgress"), c.xp);
				tint("main", getUnder("xp", xpHost, "CircularXPProgressBlur"), c.xp);
				var lvl = getUnder("xp", xpHost, "LevelLabel");
				if (lvl) {
					put("main", lvl, "color", c.level);
					put("main", lvl, "textShadow", c.levelShadow);
				}
			}
			var barLabels = ["HealthLabel", "MaxHealthLabel", "ManaLabel", "MaxManaLabel", "LevelUpLabel"];
			for (var bli = 0; bli < barLabels.length; bli++) {
				put("main", getRoot(barLabels[bli]), "color", c.text);
			}
		}
		if (c.zFilter) {
			var fTargets = [];
			if (c.zHud) {
				fTargets = fTargets.concat(["HUDSkinAbilityContainerBG", "HUDSkinInventoryBG", "HUDSkinMinimap", "HUDSkinPortrait", "HUDSkinStatBranchBG", "right_flare", "left_flare", "LevelUpButton", "LearnModeButton", "StatBranchBG"]);
			}
			if (c.zTopbar) {
				fTargets = fTargets.concat(["HUDSkinTopBarBG", "TimeOfDayBG", "TimeOfDayLeftFlare", "TimeOfDayRightFlare"]);
				var rBg = getClassCache("topRadBg", getRoot("TopBarRadiantTeam"), "TopBarBackground");
				var dBg = getClassCache("topDirBg", getRoot("TopBarDireTeam"), "TopBarBackground");
				var hd = c.hue + "deg";
				for (var ri = 0; ri < rBg.length; ri++) {
					put("main", rBg[ri], "hue-rotation", hd);
					put("main", rBg[ri], "saturation", c.sat);
					put("main", rBg[ri], "brightness", c.bri);
				}
				for (var di = 0; di < dBg.length; di++) {
					put("main", dBg[di], "hue-rotation", hd);
					put("main", dBg[di], "saturation", c.sat);
					put("main", dBg[di], "brightness", c.bri);
				}
			}
			if (c.zShop) {
				fTargets = fTargets.concat(["shop_launcher_bg", "ShopButton", "stash_bg", "stash_upper", "stash_lower", "grab_all_button", "QuickBuyRowsBuybackOverlay", "ShopButtonBuybackOverlay", "StickySlot", "ShopTabs"]);
			}
			if (c.zExtra) {
				fTargets = fTargets.concat(["glyph", "radar"]);
			}
			applyFilterList("main", fTargets, c);
		}
		sweep("main");
	}
	function apply(newCfg) {
		cfg = newCfg;
		runMain();
		st.abSig = getAbSig();
		runAbilities();
		st.aghsSig = getAghsSig();
		runAghs();
		st.shopGold = getGoldText();
		runQb(false);
		st.combSig = getCombSig();
		runComb();
		st.branchSig = getBranchSig();
		runBranch();
		var shop = getShop();
		st.shopOpen = isShopOpen(shop);
		var borderChanged = (cfg.shopBorder !== st.lastShopBorder) || (cfg.shopBorderSolid !== st.lastShopBorderSolid);
		st.lastShopBorder = cfg.shopBorder;
		st.lastShopBorderSolid = cfg.shopBorderSolid;
		if (cfg.zShop && (st.shopOpen || borderChanged || !st.shopItemsCache)) {
			st.shopDirty = false;
			runShopItems(false);
		} else if (!cfg.zShop) {
			clearSec("shopItems");
			st.shopDirty = false;
		} else {
			st.shopDirty = true;
		}
		return true;
	}
	function tick() {
		if (!cfg) { return false; }
		var hh = getHudHost();
		if (!isValid(hh)) { return false; }
		if (cfg.zHud) {
			autoClosePinned();
			var bS = getBranchSig();
			if (bS !== st.branchSig) {
				st.branchSig = bS;
				runBranch();
			}
			var abS = getAbSig();
			if (abS !== st.abSig) {
				st.abSig = abS;
				runAbilities();
			}
			var agS = getAghsSig();
			if (agS !== st.aghsSig) {
				st.aghsSig = agS;
				runAghs();
			}
		}
		if (cfg.zShop) {
			var gold = getGoldText();
			var goldChanged = gold !== st.shopGold;
			if (goldChanged) {
				st.shopGold = gold;
				st.shopDirty = true;
			}
			var qb = getQb();
			var qbS = getQbSig(qb);
			if (qbS !== st.qbSig || goldChanged) {
				runQb(qbS !== st.qbSig);
			}
			var cS = getCombSig();
			if (cS !== st.combSig) {
				st.combSig = cS;
				runComb();
			}
			var shop = getShop();
			var open = isShopOpen(shop);
			if (open) {
				var tabS = getShopTabSig(shop);
				if (st.shopDirty || tabS !== st.shopTabSig || !checkShopCacheValid()) {
					st.shopDirty = false;
					runShopItems(false);
				}
				st.shopOpen = true;
			} else {
				st.shopOpen = false;
			}
		}
		return true;
	}
	function reset() {
		for (var k in secs) {
			clearSec(k);
		}
		cache = {};
		cfg = null;
	}
	root.__hc = { ver: 12, apply: apply, tick: tick, reset: reset };
	return true;
})();
]=]

local TICK_JS = [[(function(){var r=$.GetContextPanel();while(r&&r.GetParent&&r.GetParent()){r=r.GetParent();}return !!(r&&r.__hc&&r.__hc.ver===12&&r.__hc.tick());})();]]

local function js_str(s)
	return '"' .. s .. '"'
end

local function build_apply_call(pal)
	local border_a = hex_alpha(math.min(90, math.max(18, pal.wash)))
	local bg_a = hex_alpha(pal.alpha)
	local bg_deep_a = hex_alpha(math.min(100, pal.alpha + 8))
	local hp_hi = "#" .. shade_hex(pal.hp, 1.12)
	local hp_mid = "#" .. pal.hp
	local hp_dark = "#" .. shade_hex(pal.hp, 0.48)
	local hp_grad = string.format("gradient(linear, 0%% 0%%, 0%% 100%%, from(%s), color-stop(0.2, %s), color-stop(0.5, %s), to(%s))", hp_dark, hp_hi, hp_mid, hp_dark)
	local mp_hi = "#" .. shade_hex(pal.mp, 1.12)
	local mp_mid = "#" .. pal.mp
	local mp_dark = "#" .. shade_hex(pal.mp, 0.48)
	local mp_grad = string.format("gradient(linear, 0%% 0%%, 0%% 100%%, from(%s), color-stop(0.2, %s), color-stop(0.5, %s), to(%s))", mp_dark, mp_hi, mp_mid, mp_dark)
	local cfg_parts = {
		"accent:" .. js_str("#" .. pal.accent .. "ff"),
		"border:" .. js_str("#" .. pal.border .. border_a),
		"glyph:" .. js_str("#" .. pal.glyph .. "ff"),
		"shopBg:" .. js_str("#" .. pal.shop_bg .. bg_a),
		"tabBg:" .. js_str("#" .. pal.tab_bg .. bg_deep_a),
		"hudBorder:" .. js_str("#" .. pal.hud_border .. border_a),
		"shopBorder:" .. js_str("#" .. pal.shop_border .. border_a),
		"shopBorderSolid:" .. js_str("#" .. pal.shop_border .. "ff"),
		"tabBorder:" .. js_str("#" .. pal.tab_border .. border_a),
		"shopGlow:" .. js_str("fill #" .. pal.shop_border .. "55 0px 0px 6px 0px"),
		"tabGlow:" .. js_str("fill #" .. pal.tab_border .. "66 0px 0px 8px 0px"),
		"hudGlow:" .. js_str("fill #" .. pal.hud_border .. "66 0px 0px 6px 0px"),
		"abilityBorder:" .. js_str("#" .. pal.ability_border .. "ff"),
		"innate:" .. js_str("#" .. pal.innate .. "ff"),
		"level:" .. js_str("#" .. pal.level .. "ff"),
		"levelShadow:" .. js_str("0px 0px 3px 1.5 #" .. pal.level .. "55"),
		"scepter:" .. js_str("#" .. pal.scepter .. "ff"),
		"scepterOn:" .. js_str("#" .. pal.scepter_on .. "ff"),
		"shard:" .. js_str("#" .. pal.shard .. "ff"),
		"shardOn:" .. js_str("#" .. pal.shard_on .. "ff"),
		"text:" .. js_str("#" .. pal.text .. "ff"),
		"topText:" .. js_str("#" .. pal.top_text .. "ff"),
		"gold:" .. js_str("#" .. pal.gold .. "ff"),
		"tod:" .. js_str("#" .. pal.tod .. "ff"),
		"hpRegen:" .. js_str("#" .. pal.hp_regen .. "ff"),
		"mpRegen:" .. js_str("#" .. pal.mp_regen .. "ff"),
		"hpMid:" .. js_str(hp_mid),
		"hpDark:" .. js_str(hp_dark),
		"hpGrad:" .. js_str(hp_grad),
		"mpMid:" .. js_str(mp_mid),
		"mpGrad:" .. js_str(mp_grad),
		"xp:" .. js_str("#" .. pal.xp .. "ff"),
		"track:" .. js_str("#" .. pal.bg .. "ee"),
		"zHud:" .. (ui.z_hud:Get() and "true" or "false"),
		"zShop:" .. (ui.z_shop:Get() and "true" or "false"),
		"zTab:" .. (ui.z_tab:Get() and "true" or "false"),
		"zTopbar:" .. (ui.z_topbar:Get() and "true" or "false"),
		"zExtra:" .. (ui.z_extra:Get() and "true" or "false"),
		"zBars:" .. (ui.z_bars:Get() and "true" or "false"),
		"zFilter:" .. (ui.z_filter:Get() and "true" or "false"),
		"hue:" .. tostring(pal.hue or 0),
		"sat:" .. js_str(string.format("%.2f", (pal.sat or 100) / 100)),
		"bri:" .. js_str(string.format("%.2f", (pal.bri or 100) / 100)),
	}
	return "(function(){var r=$.GetContextPanel();while(r&&r.GetParent&&r.GetParent()){r=r.GetParent();}return !!(r&&r.__hc&&r.__hc.ver===12&&r.__hc.apply({" .. table.concat(cfg_parts, ",") .. "}));})();"
end

local function make_sig(pal)
	return table.concat({
		tostring(ui.preset:Get()), pal.accent, pal.bg, pal.border, pal.text,
		pal.hud_border, pal.gold, pal.shop_bg, pal.shop_border,
		pal.ability_border, pal.innate, pal.level,
		pal.scepter, pal.scepter_on, pal.shard, pal.shard_on,
		pal.tab_bg, pal.tab_border, pal.tod, pal.top_text, pal.glyph,
		pal.hp, pal.mp, pal.xp, pal.hp_regen, pal.mp_regen,
		tostring(pal.wash), tostring(pal.alpha),
		ui.z_hud:Get() and "1" or "0", ui.z_shop:Get() and "1" or "0",
		ui.z_tab:Get() and "1" or "0", ui.z_topbar:Get() and "1" or "0",
		ui.z_extra:Get() and "1" or "0", ui.z_bars:Get() and "1" or "0",
		ui.z_filter:Get() and "1" or "0",
		tostring(pal.hue or 0), tostring(pal.sat or 100), tostring(pal.bri or 100),
	}, "|")
end

local DUMP_IDS = {
	"center_bg", "stats_container_bg", "inventory_bg", "shop_launcher_bg", "stash_bg",
	"QuickBuyRows", "StickyItemSlotContainer", "TimeOfDayBG", "HUDSkinTopBarBG",
	"HUDSkinAbilityContainerBG", "HUDSkinInventoryBG", "HUDSkinMinimap", "HUDSkinPortrait",
	"ChatInput", "HUDSkinXPBackground", "lower_hud", "HudChat", "ChatLinesPanel",
	"shop", "ItemCombines", "ShopItemCombines", "Combine", "Combines", "ItemBuild", "DOTAStatBranch", "StatBranchOuter", "StatBranchCenter",
}

local DUMP_SHOP_JS = [=[
(function(){
	var root = $.GetContextPanel();
	while (root && root.GetParent && root.GetParent()) { root = root.GetParent(); }
	if (!root) { return "no root"; }
	var out = [];
	var re = /combin|recipe|tree|line|connect|parent|purchas|border|build/i;
	var shop = root.FindChildTraverse("shop");
	function info(p, path) {
		var id = p.id || "";
		var pt = p.paneltype || "";
		var vis = p.visible ? "1" : "0";
		var w = p.actuallayoutwidth || 0;
		var h = p.actuallayoutheight || 0;
		var cls = "";
		try {
			var cs = ["ShopOpen","CanPurchase","Owned","Available","Highlight","Active","Selected","Missing","InInventory","Hidden","Collapsed"];
			var got = [];
			for (var i = 0; i < cs.length; i++) { if (p.BHasClass && p.BHasClass(cs[i])) { got.push(cs[i]); } }
			cls = got.join(",");
		} catch (e) {}
		out.push(path + " id=" + id + " type=" + pt + " v=" + vis + " " + Math.round(w) + "x" + Math.round(h) + (cls ? " [" + cls + "]" : ""));
	}
	function walkShop(p, path, d) {
		if (!p || d > 5 || out.length > 90) { return; }
		var id = p.id || "";
		var pt = p.paneltype || "";
		if (d <= 1 || re.test(id) || re.test(pt) || (p.BHasClass && (p.BHasClass("CanPurchase") || p.BHasClass("ItemCombines")))) {
			info(p, path);
		}
		if (pt === "DOTAShopItem" && d > 1) {
			var cnt0 = p.GetChildCount ? p.GetChildCount() : 0;
			for (var c0 = 0; c0 < cnt0 && out.length < 90; c0++) {
				var ch0 = p.GetChild(c0);
				if (ch0) { info(ch0, path + " > " + (ch0.id || ("#" + c0))); }
			}
			return;
		}
		var cnt = p.GetChildCount ? p.GetChildCount() : 0;
		for (var i = 0; i < cnt && out.length < 90; i++) {
			var ch = p.GetChild(i);
			if (ch && ch.visible) {
				walkShop(ch, path + "/" + (ch.id || ("#" + i)), d + 1);
			}
		}
	}
	if (shop) {
		walkShop(shop, "shop", 0);
	} else {
		out.push("NO #shop");
	}
	var ic = root.FindChildTraverse("ItemCombines") || root.FindChildTraverse("ShopItemCombines");
	if (ic && (!shop || true)) {
		out.push("--- IC SUBTREE ---");
		function walkIc(p, path, d) {
			if (!p || d > 5 || out.length > 140) { return; }
			info(p, path);
			var cnt = p.GetChildCount ? p.GetChildCount() : 0;
			for (var i = 0; i < cnt && out.length < 140; i++) {
				var ch = p.GetChild(i);
				if (ch) { walkIc(ch, path + "/" + (ch.id || ("#" + i)), d + 1); }
			}
		}
		walkIc(ic, ic.id || "IC", 0);
	}
	for (var k = 0; k < out.length; k++) { $.Msg("[Color Hud] " + out[k]); }
	return true;
})();
]=]

local function dump_bounds()
	local root = Panorama.GetPanelByName("HUDElements", false) or Panorama.GetPanelByName("Hud", false)
	if not root then
		Log.Write("[Color Hud] DUMP: no HUD root")
		return
	end
	local function show(label, panel)
		if not panel then return end
		local ok, b = pcall(panel.GetBounds, panel, true)
		local vis = panel.IsVisible and panel:IsVisible()
		if ok and b then
			Log.Write(string.format("[Color Hud] PANEL %s vis=%s x=%.0f y=%.0f w=%.0f h=%.0f",
				label, tostring(vis), b.x, b.y, b.w, b.h))
		else
			Log.Write(string.format("[Color Hud] PANEL %s vis=%s bounds=err", label, tostring(vis)))
		end
	end
	for _, id in ipairs(DUMP_IDS) do
		show(id, root:FindChildTraverse(id))
	end
	local sb = root:FindChildTraverse("DOTAStatBranch")
	if sb then
		local function full_branch(pn, pth, dp)
			if not pn or dp > 9 then return end
			local okc, cl = pcall(pn.GetClassList, pn)
			local okt, pt = pcall(pn.GetPanelType, pn)
			local ok, b = pcall(pn.GetBounds, pn, true)
			Log.Write(string.format("[Color Hud] SB %s type=%s vis=%s %s [%s]", pth,
				tostring(okt and pt or "?"), tostring(pn:IsVisible()),
				(ok and b) and string.format("x=%.0f y=%.0f w=%.0f h=%.0f", b.x, b.y, b.w, b.h) or "no-bounds",
				(okc and type(cl) == "table") and table.concat(cl, ",") or ""))
			local n = pn.GetChildCount and pn:GetChildCount() or 0
			for j = 0, n - 1 do
				local c = pn:GetChild(j)
				if c then
					local cid = c.GetID and c:GetID() or ""
					full_branch(c, pth .. "/" .. (cid ~= "" and cid or ("#" .. tostring(j))), dp + 1)
				end
			end
		end
		full_branch(sb, "DOTAStatBranch", 0)
	end
	local shop = root:FindChildTraverse("shop")
	if shop then
		local function scan_shop(panel, path, depth)
			if not panel or depth > 5 then return end
			local id = panel.GetID and panel:GetID() or ""
			local low = id:lower()
			if low == "itemcombines" then
				local function full(pn, pth, dp)
					if not pn or dp > 7 then return end
					local n = pn.GetChildCount and pn:GetChildCount() or 0
					for j = 0, n - 1 do
						local c = pn:GetChild(j)
						if c then
							local cid = c.GetID and c:GetID() or ""
							local lb = pth .. "/" .. (cid ~= "" and cid or ("#" .. tostring(j)))
							show("IC " .. lb, c)
							full(c, lb, dp + 1)
						end
					end
				end
				full(panel, path, 0)
			end
			if depth <= 1 or low:find("combin") or low:find("recipe") or low:find("tree") or low:find("line") or low:find("connect") or low:find("purchas") then
				show(path, panel)
			end
			local count = panel.GetChildCount and panel:GetChildCount() or 0
			for i = 0, count - 1 do
				local ch = panel:GetChild(i)
				if ch and ch:IsVisible() then
					local cid = ch.GetID and ch:GetID() or ""
					local label = path .. "/" .. (cid ~= "" and cid or ("#" .. tostring(i)))
					scan_shop(ch, label, depth + 1)
				end
			end
		end
		scan_shop(shop, "shop", 0)
	end
	local function scan(panel, path, depth)
		if not panel or depth > 4 then return end
		local count = panel.GetChildCount and panel:GetChildCount() or 0
		for i = 0, count - 1 do
			local ch = panel:GetChild(i)
			if ch and ch:IsVisible() then
				local id = ch.GetID and ch:GetID() or ""
				local label = path .. "/" .. (id ~= "" and id or ("#" .. tostring(i)))
				local ok, b = pcall(ch.GetBounds, ch, true)
				if ok and b and b.w >= 550 and b.h >= 400 and b.w < 1900 then
					Log.Write(string.format("[Color Hud] BIG %s x=%.0f y=%.0f w=%.0f h=%.0f", label, b.x, b.y, b.w, b.h))
				end
				scan(ch, label, depth + 1)
			end
		end
	end
	scan(root, "HUDElements", 0)
	pcall(Engine.RunScript, DUMP_SHOP_JS, hud_context())
end

local function run_js(js)
	local ctx = hud_context()
	local ok, res = pcall(Engine.RunScript, js, ctx)
	if not ok then
		if state.logged_err ~= res then
			state.logged_err = res
			log("RunScript error: " .. tostring(res))
		end
		return false
	end
	return res ~= false
end

local function mouse_click_active()
	return ui.enable and ui.enable:Get() and ui.click and ui.click:Get()
end

local function mouse_box_active()
	return ui.enable and ui.enable:Get() and ui.box and ui.box:Get()
end

local function canStartSelection()
	if not Menu.Opened() then return not Input.IsInputCaptured() and not Input.IsPopupOpen() end
	local pos, size = Menu.Pos(), Menu.Size()
	return not Input.IsCursorInRect(pos.x, pos.y, size.x, size.y)
end

local function drawSelection(x, y)
	if math.abs(x - state.start_x) + math.abs(y - state.start_y) < 6 then return end
	local color, width = ui.box_color:Get(), ui.box_width:Get()
	local offset = math.floor(width / 2)
	local left, right = math.min(state.start_x, x) - offset, math.max(state.start_x, x) + offset
	local top, bottom = math.min(state.start_y, y) - offset, math.max(state.start_y, y) + offset
	local innerTop, innerBottom = top + width, bottom - width
	local innerLeft, innerRight = left + width, right - width

	Render.FilledRect(Vec2(left, top), Vec2(right, innerTop), color, 0)
	Render.FilledRect(Vec2(left, math.max(innerTop, innerBottom)), Vec2(right, bottom), color, 0)
	if innerTop >= innerBottom then return end

	Render.FilledRect(Vec2(left, innerTop), Vec2(innerLeft, innerBottom), color, 0)
	Render.FilledRect(Vec2(math.max(innerLeft, innerRight), innerTop), Vec2(right, innerBottom), color, 0)
	if innerLeft < innerRight then
		Render.FilledRect(Vec2(innerLeft, innerTop), Vec2(innerRight, innerBottom), ui.box_fill:Get(), 0)
	end
end

local function setBoxActive(active)
	if state.box_active == active then return end
	if simpleBox then ConVar.SetBool(simpleBox, active) end
	state.box_active = active
	state.mouse_down = false
	state.start_x = nil
	state.start_y = nil
end

local script = {}

function script.OnPrepareUnitOrders(order)
	if not mouse_click_active() then return true end
	if order.order ~= Enum.UnitOrder.DOTA_UNIT_ORDER_MOVE_TO_POSITION then return true end
	if order.identifier and order.identifier ~= "" then return true end
	if not Input.IsKeyDown(Enum.ButtonCode.KEY_MOUSE2, true) then return true end
	local color = ui.click_color:Get()
	local id = Particle.Create("particles/ui_mouseactions/clicked_basemove.vpcf", Enum.ParticleAttachment.PATTACH_CUSTOMORIGIN, Heroes.GetLocal())
	Particle.SetControlPoint(id, 0, order.position)
	Particle.SetControlPoint(id, 1, Vector(color.r, color.g, color.b))
	state.particles[id] = GlobalVars.GetCurTime() + 1
	return true
end

function script.OnFrame()
	local showDefault = not mouse_click_active() or not Engine.IsInGame()
	if defaultClicks and ConVar.GetBool(defaultClicks) ~= showDefault then
		ConVar.SetBool(defaultClicks, showDefault)
	end
	if not next(state.particles) then return end
	local now = GlobalVars.GetCurTime()
	for id, expires in pairs(state.particles) do
		if now >= expires then
			Particle.Destroy(id)
			state.particles[id] = nil
		end
	end
end

function script.OnDraw()
	if not ui.box then return end
	setBoxActive(mouse_box_active() and Engine.IsInGame())
	if not state.box_active then return end
	local pressed = Input.IsKeyDown(Enum.ButtonCode.KEY_MOUSE1, true)
	if pressed ~= state.mouse_down then
		state.mouse_down = pressed
		state.start_x = nil
		state.start_y = nil
		if pressed and canStartSelection() then
			state.start_x, state.start_y = Input.GetCursorPos()
		end
	elseif state.start_x then
		drawSelection(Input.GetCursorPos())
	end
end

function script.OnUpdateEx()
	if not Engine.IsInGame() then
		if state.in_game then
			state.in_game = false
			state.theme_dirty = true
			state.next_theme_check = 0
			state.last_sig = nil
			state.installed = false
			setBoxActive(false)
		end
		state.want_reset = false
		state.want_dump = false
		return
	end
	state.in_game = true

	if not state.cleared_legacy then
		state.cleared_legacy = true
		state.installed = false
		run_js(RESET_JS)
	end

	if state.dump_at and chronos.nanotime() >= state.dump_at then
		state.dump_at = nil
		state.want_dump = true
	end

	if state.want_dump then
		state.want_dump = false
		pcall(dump_bounds)
	end

	if state.want_reset then
		state.want_reset = false
		state.last_sig = nil
		state.installed = false
		if run_js(RESET_JS) then
			log("HUD reset done")
		end
		return
	end

	if not ui.enable:Get() then return end

	local now = chronos.nanotime()
	if ui.preset:Get() == THEME_PRESET and (state.theme_dirty or now >= state.next_theme_check) then
		state.next_theme_check = now + 0.5
		if refresh_theme_base() then
			sync_mouse_colors()
		end
	end
	local pal = active_palette()
	local sig = make_sig(pal)
	local changed = sig ~= state.last_sig

	if not state.force and not changed and state.installed then
		if now < state.next_scan then return end
		state.next_scan = now + 0.15
		if not run_js(TICK_JS) then
			state.installed = false
			state.force = true
		end
		return
	end

	if not state.force and changed and now < state.next_apply then return end
	state.force = false
	state.next_apply = now + 0.06
	state.next_scan = now + 0.15

	if not state.installed then
		if not run_js(INSTALL_JS) then return end
		state.installed = true
	end

	if not run_js(build_apply_call(pal)) then
		state.installed = false
		state.force = true
		return
	end

	state.last_sig = sig
	if changed and now >= state.next_log then
		state.next_log = now + 0.65
		log("applied preset=" .. tostring(ui.preset:Get()) .. " accent=#" .. pal.accent .. " bg=#" .. pal.bg)
	end
end

function script.OnThemeUpdate()
	state.theme_dirty = true
end

function script.OnGameEnd()
	if state.in_game then run_js(RESET_JS) end
	setBoxActive(false)
	state.particles = {}
	if defaultClicks then ConVar.SetBool(defaultClicks, true) end
	state.in_game = false
	state.theme_dirty = true
	state.next_theme_check = 0
	state.last_sig = nil
	state.force = false
	state.want_reset = false
	state.cleared_legacy = false
	state.installed = false
	state.next_apply = 0
	state.next_scan = 0
	state.next_log = 0
end

return script
