--[[
     ~ Pets
     ~ Animated vector pets for Dota 2 main menu and HUD ledges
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

local localization = qLocalization.new({
	en = {
		pet_group_main = "Main",
		pet_enable = "Enable",
		pet_gear_extra = "Extra",
		pet_debug = "Debug log",
		pet_key = "Toggle hotkey",
		pet_bind_name = "Pets",
		pet_count = "Pet count",
		pet_size = "Size",
		pet_speed = "Speed",
		pet_species = "Species",
		pet_species_tip = "If all are unchecked, Cat is used.",
		pet_group_behavior = "Behavior & Look",
		pet_show_menu = "Show in main menu",
		pet_show_game = "Show in match",
		pet_cursor_react = "Cursor reactions",
		pet_cursor_react_tip = "In main menu, pets follow the cursor and jump when clicked.",
		pet_game_hud_only = "Keep on HUD in match",
		pet_game_hud_only_tip = "Pets stay calm on the lower HUD, minimap and top bar without chasing the cursor.",
		pet_use_theme = "Sync slime with theme",
		pet_use_theme_tip = "Uses the Umbrella primary theme color for Slime and accents.",
		pet_opacity = "Opacity",
		pet_show_emotes = "Show emotes",
	},
	ru = {
		pet_group_main = "Основное",
		pet_enable = "Включить",
		pet_gear_extra = "Дополнительно",
		pet_debug = "Отладка",
		pet_key = "Клавиша вкл/выкл",
		pet_bind_name = "Pets",
		pet_count = "Количество питомцев",
		pet_size = "Размер",
		pet_speed = "Скорость",
		pet_species = "Виды питомцев",
		pet_species_tip = "Если ничего не выбрано, используется кот.",
		pet_group_behavior = "Поведение и вид",
		pet_show_menu = "В главном меню",
		pet_show_game = "В матче",
		pet_cursor_react = "Реакция на курсор",
		pet_cursor_react_tip = "В главном меню питомцы бегают за курсором и прыгают при клике.",
		pet_game_hud_only = "На интерфейсе в матче",
		pet_game_hud_only_tip = "В матче питомцы спокойно живут на нижней панели, миникарте и топбаре.",
		pet_use_theme = "Цвет слайма под тему",
		pet_use_theme_tip = "Берёт основной цвет темы Umbrella для слайма и акцентов.",
		pet_opacity = "Прозрачность",
		pet_show_emotes = "Показывать эмоции",
	},
})

local UI = localization.WrapLibrary(Menu)
local L = localization.Get

local SPECIES_IDS = { "Cat", "Fox", "Slime", "Ghost", "Chicken" }
local MAX_PETS = 5
local MAX_PARTICLES = 48
local GRAVITY = 880.0
local LEDGE_REFRESH_SEC = 0.35
local TWO_PI = math.pi * 2.0

local CAT_COATS = {
	{ body = { 244, 232, 214 }, patch = { 228, 148, 76 }, ear = { 245, 175, 182 }, tail = { 228, 148, 76 }, dark = { 74, 58, 48 } },
	{ body = { 62, 66, 78 }, patch = { 240, 240, 245 }, ear = { 220, 145, 160 }, tail = { 54, 58, 70 }, dark = { 30, 32, 40 } },
	{ body = { 174, 178, 190 }, patch = { 234, 236, 240 }, ear = { 235, 168, 178 }, tail = { 132, 138, 152 }, dark = { 58, 62, 74 } },
}

local ui = {}

do
	local tab = UI.Create("Scripts", "Scripts", "Pets")
	tab:Icon("\u{f1b0}")

	local page = tab:Create("Settings")
	local g_main = page:Create("pet_group_main", Enum.GroupSide.Left)
	local g_behavior = page:Create("pet_group_behavior", Enum.GroupSide.Right)

	ui.enable = g_main:Switch("pet_enable", true, "\u{f011}")
	local g_gear = ui.enable:Gear("pet_gear_extra")
	ui.debug = g_gear:Switch("pet_debug", false, "\u{f188}")

	ui.toggle_key = g_main:Bind("pet_key", Enum.ButtonCode.KEY_NONE, "\u{f11c}")
	ui.count = g_main:Slider("pet_count", 1, MAX_PETS, 2, "%d")
	ui.count:Icon("\u{f1b0}")
	ui.size = g_main:Slider("pet_size", 50, 180, 100, "%d%%")
	ui.size:Icon("\u{f065}")
	ui.speed = g_main:Slider("pet_speed", 40, 180, 100, "%d%%")
	ui.speed:Icon("\u{f70c}")
	ui.species = g_main:MultiCombo("pet_species", SPECIES_IDS, SPECIES_IDS)
	ui.species:Icon("\u{f6be}")
	ui.species:ToolTip("pet_species_tip")

	ui.show_menu = g_behavior:Switch("pet_show_menu", true, "\u{f015}")
	ui.show_game = g_behavior:Switch("pet_show_game", true, "\u{f11b}")
	ui.cursor_react = g_behavior:Switch("pet_cursor_react", true, "\u{f245}")
	ui.cursor_react:ToolTip("pet_cursor_react_tip")
	ui.game_hud_only = g_behavior:Switch("pet_game_hud_only", true, "\u{f0db}")
	ui.game_hud_only:ToolTip("pet_game_hud_only_tip")
	ui.use_theme = g_behavior:Switch("pet_use_theme", true, "\u{f53f}")
	ui.use_theme:ToolTip("pet_use_theme_tip")
	ui.opacity = g_behavior:Slider("pet_opacity", 25, 100, 100, "%d%%")
	ui.opacity:Icon("\u{f043}")
	ui.show_emotes = g_behavior:Switch("pet_show_emotes", true, "\u{f004}")
end

local function refresh_disabled()
	local on = ui.enable:Get()
	ui.debug:Disabled(not on)
	ui.toggle_key:Disabled(not on)
	ui.count:Disabled(not on)
	ui.size:Disabled(not on)
	ui.speed:Disabled(not on)
	ui.species:Disabled(not on)
	ui.show_menu:Disabled(not on)
	ui.show_game:Disabled(not on)
	ui.cursor_react:Disabled(not on or not ui.show_menu:Get())
	ui.game_hud_only:Disabled(not on or not ui.show_game:Get())
	ui.use_theme:Disabled(not on)
	ui.opacity:Disabled(not on)
	ui.show_emotes:Disabled(not on)
end

local function refresh_bind_name()
	ui.toggle_key:Properties(L("pet_bind_name"))
end

refresh_bind_name()
local language_item = Menu.Find("SettingsHidden", "", "", "", "Main", "Language")
if language_item then
	language_item:SetCallback(refresh_bind_name)
end

local state = {
	pets = {},
	particles = {},
	ledges = {},
	topbar = nil,
	next_ledge_update = 0.0,
	last_clock = 0.0,
	clock_time = 0.0,
	last_cursor_x = 0.0,
	last_cursor_y = 0.0,
	cursor_speed = 0.0,
	was_in_game = nil,
	last_sw = 0.0,
	last_sh = 0.0,
	font = nil,
}

ui.enable:SetCallback(refresh_disabled, true)
ui.show_menu:SetCallback(refresh_disabled)
ui.show_game:SetCallback(refresh_disabled)
ui.game_hud_only:SetCallback(function()
	state.next_ledge_update = 0.0
end)

local function log(text)
	if ui.debug:Get() then
		Log.Write("[Pets] " .. text)
	end
end

local function is_finite(v)
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

local function clamp(v, lo, hi)
	if v < lo then return lo end
	if v > hi then return hi end
	return v
end

local function lerp(a, b, t)
	return a + (b - a) * t
end

local function rand_range(lo, hi)
	return lo + math.random() * (hi - lo)
end

local function get_alpha(a)
	local mult = ui.opacity:Get() * 0.01
	return math.floor(clamp(a * mult, 0, 255) + 0.5)
end

local function rgba(r, g, b, a)
	return Color(
		math.floor(clamp(r, 0, 255) + 0.5),
		math.floor(clamp(g, 0, 255) + 0.5),
		math.floor(clamp(b, 0, 255) + 0.5),
		get_alpha(a or 255)
	)
end

local function rgb_t(t, a)
	return rgba(t[1], t[2], t[3], a or 255)
end

local function get_theme_rgb()
	if ui.use_theme:Get() then
		local c = Menu.Style("primary")
		if c and is_finite(c.r) and is_finite(c.g) and is_finite(c.b) then
			return clamp(c.r, 0, 255), clamp(c.g, 0, 255), clamp(c.b, 0, 255)
		end
	end
	return 104, 212, 232
end

local function ensure_font()
	if state.font then return state.font end
	state.font = Render.LoadFont("Arial", Enum.FontCreate.FONTFLAG_ANTIALIAS, 700)
	return state.font
end

local function get_dt()
	local now = os.clock()
	local dt = GlobalVars.GetAbsFrameTime()
	if not is_finite(dt) or dt <= 0.0001 then
		if state.last_clock > 0.0 then
			dt = now - state.last_clock
		else
			dt = 1.0 / 60.0
		end
	end
	state.last_clock = now
	if not is_finite(dt) or dt <= 0.0 then
		dt = 1.0 / 60.0
	end
	dt = clamp(dt, 0.001, 0.05)
	state.clock_time = state.clock_time + dt
	return dt
end

local function get_enabled_species()
	local list = {}
	for i = 1, #SPECIES_IDS do
		local id = SPECIES_IDS[i]
		if ui.species:Get(id) then
			list[#list + 1] = id
		end
	end
	if #list == 0 then
		list[1] = "Cat"
	end
	return list
end

local function valid_rect(info, sw, sh, min_w, min_h)
	if not info then return false end
	local x, y, w, h = info.x, info.y, info.w, info.h
	if not (is_finite(x) and is_finite(y) and is_finite(w) and is_finite(h)) then
		return false
	end
	if w < min_w or h < min_h then return false end
	if x + w < 0 or x > sw or y + h < 0 or y > sh then return false end
	return true
end

local function query_panel_rect(path, sw, sh, min_w, min_h)
	local info = Panorama.GetPanelInfo(path, false, true)
	if valid_rect(info, sw, sh, min_w, min_h) then
		return info
	end
	return nil
end

local function build_ledges(sw, sh, in_game)
	local ledges = {}
	local topbar = nil

	if not in_game then
		ledges[#ledges + 1] = {
			id = "floor",
			x1 = 28.0,
			x2 = math.max(120.0, sw - 28.0),
			y = sh - 6.0,
			kind = "floor",
			weight = 5,
		}
		if Menu.Opened() then
			local mp = Menu.Pos()
			local ms = Menu.Size()
			if mp and ms and is_finite(mp.x) and is_finite(mp.y) and is_finite(ms.x) and is_finite(ms.y) then
				if ms.x > 160.0 and mp.y > 68.0 and mp.y < sh - 60.0 then
					local x1 = clamp(mp.x + 28.0, 20.0, sw - 80.0)
					local x2 = clamp(mp.x + ms.x - 28.0, x1 + 60.0, sw - 20.0)
					ledges[#ledges + 1] = {
						id = "menu",
						x1 = x1,
						x2 = x2,
						y = mp.y,
						kind = "menu",
						weight = 3,
					}
				end
			end
		end
		return ledges, nil
	end

	if not ui.game_hud_only:Get() then
		ledges[#ledges + 1] = {
			id = "floor",
			x1 = 28.0,
			x2 = math.max(120.0, sw - 28.0),
			y = sh - 6.0,
			kind = "floor",
			weight = 5,
		}
	end

	local center = query_panel_rect({ "HUDElements", "lower_hud", "center_with_stats", "center_block" }, sw, sh, 180.0, 40.0)
		or query_panel_rect({ "HUDElements", "lower_hud", "center_block" }, sw, sh, 180.0, 40.0)
	if center then
		local cy = clamp(center.y, sh * 0.62, sh - 24.0)
		ledges[#ledges + 1] = {
			id = "center_hud",
			x1 = clamp(center.x + 24.0, 16.0, sw - 120.0),
			x2 = clamp(center.x + center.w - 24.0, 120.0, sw - 16.0),
			y = cy,
			kind = "hud",
			weight = 5,
		}
	else
		ledges[#ledges + 1] = {
			id = "center_hud",
			x1 = sw * 0.27,
			x2 = sw * 0.73,
			y = sh * 0.855,
			kind = "hud",
			weight = 5,
		}
	end

	local minimap = query_panel_rect({ "HUDElements", "minimap_container" }, sw, sh, 90.0, 90.0)
		or query_panel_rect({ "HUDElements", "lower_hud", "minimap_container" }, sw, sh, 90.0, 90.0)
	if minimap then
		local my = clamp(minimap.y, sh * 0.55, sh - 40.0)
		ledges[#ledges + 1] = {
			id = "minimap",
			x1 = clamp(minimap.x + 18.0, 16.0, sw * 0.35),
			x2 = clamp(minimap.x + minimap.w - 18.0, 72.0, sw * 0.4),
			y = my,
			kind = "hud",
			weight = 2,
		}
	else
		ledges[#ledges + 1] = {
			id = "minimap",
			x1 = 18.0,
			x2 = math.max(120.0, sw * 0.14),
			y = sh * 0.745,
			kind = "hud",
			weight = 2,
		}
	end

	local rad = query_panel_rect({ "HUDElements", "topbar", "TopBarRadiantTeam" }, sw, sh, 60.0, 14.0)
	local dire = query_panel_rect({ "HUDElements", "topbar", "TopBarDireTeam" }, sw, sh, 60.0, 14.0)
	if rad and dire then
		topbar = {
			x1 = clamp(rad.x, 12.0, sw * 0.48),
			x2 = clamp(dire.x + dire.w, sw * 0.52, sw - 12.0),
			y = clamp(math.max(rad.y + rad.h, dire.y + dire.h) + 22.0, 40.0, sh * 0.18),
		}
	else
		topbar = {
			x1 = sw * 0.25,
			x2 = sw * 0.75,
			y = clamp(sh * 0.068, 42.0, 92.0),
		}
	end

	return ledges, topbar
end

local function pick_ledge_by_id(id)
	for i = 1, #state.ledges do
		if state.ledges[i].id == id then
			return state.ledges[i]
		end
	end
	return state.ledges[1]
end

local function choose_random_ledge(exclude_id)
	local total = 0
	for i = 1, #state.ledges do
		local l = state.ledges[i]
		if l.id ~= exclude_id then
			total = total + (l.weight or 1)
		end
	end
	if total <= 0 then
		return state.ledges[1]
	end
	local roll = math.random() * total
	local acc = 0
	for i = 1, #state.ledges do
		local l = state.ledges[i]
		if l.id ~= exclude_id then
			acc = acc + (l.weight or 1)
			if roll <= acc then
				return l
			end
		end
	end
	return state.ledges[1]
end

local function spawn_particle(kind, x, y, vx, vy, life, size, r, g, b)
	if not ui.show_emotes:Get() then return end
	if #state.particles >= MAX_PARTICLES then
		table.remove(state.particles, 1)
	end
	state.particles[#state.particles + 1] = {
		kind = kind,
		x = x,
		y = y,
		vx = vx,
		vy = vy,
		life = life,
		max_life = life,
		size = size,
		r = r,
		g = g,
		b = b,
		phase = math.random() * TWO_PI,
	}
end

local function spawn_boop_burst(pet, scale)
	local s = scale
	local tr, tg, tb = get_theme_rgb()
	spawn_particle("heart", pet.x, pet.y - 34.0 * s, rand_range(-16, 16), -46.0, 1.1, 6.0 * s, 255, 108, 148)
	for i = 1, 3 do
		local angle = (i - 2) * 0.75 + rand_range(-0.2, 0.2)
		spawn_particle(
			"sparkle",
			pet.x + math.sin(angle) * 10.0 * s,
			pet.y - 26.0 * s,
			math.sin(angle) * 34.0,
			-38.0 - math.random() * 24.0,
			0.75,
			4.5 * s,
			i == 2 and tr or 255,
			i == 2 and tg or 232,
			i == 2 and tb or 132
		)
	end
end

local function spawn_step_dust(pet, scale)
	local y = pet.y - 2.0
	spawn_particle(
		"dust",
		pet.x - pet.facing * 8.0 * scale,
		y,
		-pet.facing * rand_range(12, 26),
		rand_range(-18, -6),
		0.45,
		rand_range(2.2, 3.8) * scale,
		220, 224, 232
	)
end

local function create_pet(slot, species, sw, sh, in_game)
	local ledge = state.ledges[1] or { id = "floor", x1 = 40, x2 = sw - 40, y = sh - 6, kind = "floor" }
	local start_x = rand_range(ledge.x1 + 20.0, math.max(ledge.x1 + 20.0, ledge.x2 - 20.0))
	local start_y = ledge.y
	if species == "Ghost" then
		if in_game and state.topbar then
			start_x = rand_range(state.topbar.x1 + 20.0, state.topbar.x2 - 20.0)
			start_y = state.topbar.y
		else
			start_x = rand_range(sw * 0.18, sw * 0.82)
			start_y = rand_range(sh * 0.28, sh * 0.72)
		end
	end
	return {
		slot = slot,
		species = species,
		coat = CAT_COATS[((slot - 1) % #CAT_COATS) + 1],
		x = start_x,
		y = start_y,
		vx = 0.0,
		vy = 0.0,
		facing = math.random() < 0.5 and 1 or -1,
		state = species == "Ghost" and "hover" or "idle",
		state_timer = rand_range(1.2, 3.5),
		target_x = start_x,
		target_y = start_y,
		ledge_id = ledge.id,
		grounded = species ~= "Ghost",
		anim_t = math.random() * 10.0,
		blink_t = rand_range(1.5, 4.5),
		blink_dur = 0.0,
		sx = 1.0,
		sy = 1.0,
		happy_t = 0.0,
		cursor_cd = rand_range(2.0, 5.0),
		emote_t = rand_range(1.0, 2.5),
		dust_t = 0.0,
		look_x = 0.0,
		look_y = 0.0,
		pending_ledge_id = nil,
	}
end

local function sync_pets(sw, sh, in_game)
	local target_count = ui.count:Get()
	local species_pool = get_enabled_species()

	while #state.pets > target_count do
		state.pets[#state.pets] = nil
	end

	for i = 1, target_count do
		local desired_species = species_pool[((i - 1) % #species_pool) + 1]
		local pet = state.pets[i]
		if not pet then
			state.pets[i] = create_pet(i, desired_species, sw, sh, in_game)
		elseif pet.species ~= desired_species then
			pet.species = desired_species
			pet.state = desired_species == "Ghost" and "hover" or "idle"
			pet.state_timer = rand_range(0.8, 2.0)
			pet.grounded = desired_species ~= "Ghost"
			pet.vy = 0.0
		end
	end
end

local function reset_pets_to_mode(sw, sh, in_game)
	state.particles = {}
	state.ledges, state.topbar = build_ledges(sw, sh, in_game)
	state.next_ledge_update = state.clock_time + LEDGE_REFRESH_SEC
	for i = 1, #state.pets do
		local pet = state.pets[i]
		local ledge = state.ledges[1]
		if in_game and #state.ledges > 1 then
			ledge = state.ledges[((i - 1) % #state.ledges) + 1]
		end
		if pet.species == "Ghost" then
			if in_game and state.topbar then
				pet.x = lerp(state.topbar.x1 + 36.0, state.topbar.x2 - 36.0, (i / (#state.pets + 1)))
				pet.y = state.topbar.y
			else
				pet.x = rand_range(sw * 0.2, sw * 0.8)
				pet.y = rand_range(sh * 0.25, sh * 0.7)
			end
			pet.state = "hover"
			pet.grounded = false
		elseif ledge then
			pet.ledge_id = ledge.id
			pet.x = rand_range(ledge.x1 + 24.0, math.max(ledge.x1 + 24.0, ledge.x2 - 24.0))
			pet.y = ledge.y
			pet.state = "idle"
			pet.grounded = true
		end
		pet.vx = 0.0
		pet.vy = 0.0
		pet.state_timer = rand_range(1.0, 2.6)
		pet.sx = 1.0
		pet.sy = 1.0
		pet.pending_ledge_id = nil
	end
	log(in_game and "mode: match" or "mode: main menu")
end

local function trigger_jump(pet, vx, vy)
	pet.vx = vx
	pet.vy = vy
	pet.grounded = false
	pet.state = "jump"
	pet.sx = 0.78
	pet.sy = 1.24
end

local function pick_next_ground_state(pet, ledge, in_game, calm_mode, cursor_x, cursor_y)
	if not in_game and ui.cursor_react:Get() and pet.cursor_cd <= 0.0 then
		local dx = cursor_x - pet.x
		local dy = cursor_y - (pet.y - 18.0)
		local dist = math.sqrt(dx * dx + dy * dy)
		if dist > 48.0 and dist < 520.0 and math.random() < 0.42 then
			pet.state = "chase_cursor"
			pet.state_timer = rand_range(2.4, 4.4)
			pet.cursor_cd = rand_range(6.0, 12.0)
			if ui.show_emotes:Get() and math.random() < 0.65 then
				spawn_particle("exclaim", pet.x, pet.y - 36.0 * (ui.size:Get() * 0.01), 0.0, -28.0, 0.7, 13.0, 255, 224, 110)
			end
			return
		end
	end

	local roll = math.random()
	if calm_mode then
		if roll < 0.42 then
			pet.state = "walk"
			pet.target_x = rand_range(ledge.x1 + 18.0, math.max(ledge.x1 + 18.0, ledge.x2 - 18.0))
			pet.state_timer = rand_range(2.4, 5.2)
		elseif roll < 0.64 then
			pet.state = "sit"
			pet.state_timer = rand_range(3.5, 7.0)
		elseif roll < 0.80 then
			pet.state = "sleep"
			pet.state_timer = rand_range(5.0, 10.0)
		elseif roll < 0.91 then
			pet.state = "stretch"
			pet.state_timer = rand_range(1.6, 2.4)
		else
			pet.state = "idle"
			pet.state_timer = rand_range(1.8, 3.8)
		end
		return
	end

	if roll < 0.34 then
		pet.state = "walk"
		pet.target_x = rand_range(ledge.x1 + 18.0, math.max(ledge.x1 + 18.0, ledge.x2 - 18.0))
		pet.state_timer = rand_range(2.0, 4.5)
	elseif roll < 0.50 then
		pet.state = "run"
		pet.target_x = rand_range(ledge.x1 + 18.0, math.max(ledge.x1 + 18.0, ledge.x2 - 18.0))
		pet.state_timer = rand_range(1.5, 3.2)
	elseif roll < 0.60 then
		pet.state = "zoomies"
		pet.facing = math.random() < 0.5 and 1 or -1
		pet.state_timer = rand_range(1.8, 3.0)
		spawn_particle("music", pet.x, pet.y - 34.0 * (ui.size:Get() * 0.01), rand_range(-10, 10), -30.0, 1.0, 13.0, 140, 224, 255)
	elseif roll < 0.72 then
		if #state.ledges > 1 and math.random() < 0.45 then
			local other = choose_random_ledge(ledge.id)
			if other and other.id ~= ledge.id then
				local tx = rand_range(other.x1 + 24.0, math.max(other.x1 + 24.0, other.x2 - 24.0))
				local dx = tx - pet.x
				local dy = other.y - pet.y
				local apex = math.min(pet.y, other.y) - rand_range(65.0, 125.0)
				local vy = -math.sqrt(math.max(12000.0, 2.0 * GRAVITY * (pet.y - apex)))
				local t_up = -vy / GRAVITY
				local fall_h = math.max(10.0, other.y - apex)
				local t_down = math.sqrt(2.0 * fall_h / GRAVITY)
				local total_t = math.max(0.25, t_up + t_down)
				pet.pending_ledge_id = other.id
				trigger_jump(pet, clamp(dx / total_t, -520.0, 520.0), vy)
				return
			end
		end
		trigger_jump(pet, rand_range(-90.0, 90.0), -rand_range(240.0, 340.0))
	elseif roll < 0.82 then
		pet.state = "sit"
		pet.state_timer = rand_range(2.8, 6.0)
	elseif roll < 0.91 then
		pet.state = "sleep"
		pet.state_timer = rand_range(4.5, 9.0)
	else
		pet.state = "stretch"
		pet.state_timer = rand_range(1.6, 2.4)
	end
end

local function update_ghost(pet, dt, sw, sh, in_game, speed_mult, cursor_x, cursor_y, scale)
	pet.anim_t = pet.anim_t + dt * speed_mult
	pet.state_timer = pet.state_timer - dt
	pet.cursor_cd = math.max(0.0, pet.cursor_cd - dt)
	pet.happy_t = math.max(0.0, pet.happy_t - dt)
	pet.emote_t = pet.emote_t - dt

	local react = not in_game and ui.cursor_react:Get()
	if pet.state_timer <= 0.0 then
		if in_game and ui.game_hud_only:Get() and state.topbar then
			local side = math.random() < 0.5 and 0.0 or 1.0
			if side == 0.0 then
				pet.target_x = rand_range(state.topbar.x1 - 24.0, state.topbar.x1 + 90.0)
			else
				pet.target_x = rand_range(state.topbar.x2 - 90.0, state.topbar.x2 + 24.0)
			end
			pet.target_x = clamp(pet.target_x, 36.0, sw - 36.0)
			pet.target_y = state.topbar.y + rand_range(-4.0, 14.0)
			pet.state = "hover"
			pet.state_timer = rand_range(3.5, 6.5)
		elseif react and pet.cursor_cd <= 0.0 and math.random() < 0.45 then
			pet.state = "chase_cursor"
			pet.state_timer = rand_range(2.6, 4.8)
			pet.cursor_cd = rand_range(5.0, 9.5)
		else
			pet.target_x = rand_range(sw * 0.1, sw * 0.9)
			pet.target_y = rand_range(sh * 0.18, sh * 0.78)
			pet.state = math.random() < 0.25 and "sleep" or "hover"
			pet.state_timer = rand_range(2.5, 5.5)
		end
	end

	local tx, ty = pet.target_x, pet.target_y
	local max_speed = 68.0 * speed_mult
	if pet.state == "chase_cursor" and react then
		tx = clamp(cursor_x + pet.facing * 26.0, 32.0, sw - 32.0)
		ty = clamp(cursor_y - 26.0, 32.0, sh - 40.0)
		max_speed = 135.0 * speed_mult
	elseif pet.state == "sleep" then
		max_speed = 16.0 * speed_mult
		if pet.emote_t <= 0.0 then
			pet.emote_t = 1.4
			spawn_particle("zzz", pet.x + 12.0 * scale, pet.y - 28.0 * scale, 10.0, -24.0, 1.8, 12.0 * scale, 210, 226, 255)
		end
	end

	local dx = tx - pet.x
	local dy = ty - pet.y
	local dist = math.sqrt(dx * dx + dy * dy)
	if dist > 6.0 then
		local desired_vx = (dx / dist) * math.min(max_speed, dist * 1.4)
		local desired_vy = (dy / dist) * math.min(max_speed, dist * 1.4)
		pet.vx = lerp(pet.vx, desired_vx, clamp(dt * 3.2, 0.0, 1.0))
		pet.vy = lerp(pet.vy, desired_vy, clamp(dt * 3.2, 0.0, 1.0))
		if math.abs(pet.vx) > 6.0 then
			pet.facing = pet.vx >= 0 and 1 or -1
		end
	else
		pet.vx = lerp(pet.vx, 0.0, clamp(dt * 4.0, 0.0, 1.0))
		pet.vy = lerp(pet.vy, 0.0, clamp(dt * 4.0, 0.0, 1.0))
	end

	pet.x = clamp(pet.x + pet.vx * dt, 24.0, sw - 24.0)
	pet.y = clamp(pet.y + pet.vy * dt, 28.0, sh - 28.0)

	if react then
		pet.look_x = clamp((cursor_x - pet.x) / 140.0, -1.0, 1.0)
		pet.look_y = clamp((cursor_y - pet.y) / 140.0, -1.0, 1.0)
	else
		pet.look_x = pet.facing * 0.4
		pet.look_y = 0.0
	end

	pet.sx = lerp(pet.sx, 1.0, clamp(dt * 8.0, 0.0, 1.0))
	pet.sy = lerp(pet.sy, 1.0, clamp(dt * 8.0, 0.0, 1.0))
end

local function update_pet(pet, dt, sw, sh, in_game, cursor_x, cursor_y)
	local scale = ui.size:Get() * 0.01
	local speed_mult = ui.speed:Get() * 0.01
	local calm_mode = in_game and ui.game_hud_only:Get()

	pet.blink_t = pet.blink_t - dt
	if pet.blink_dur > 0.0 then
		pet.blink_dur = math.max(0.0, pet.blink_dur - dt)
	elseif pet.blink_t <= 0.0 then
		pet.blink_dur = 0.13
		pet.blink_t = rand_range(2.2, 5.4)
	end

	if pet.species == "Ghost" then
		update_ghost(pet, dt, sw, sh, in_game, speed_mult, cursor_x, cursor_y, scale)
		return
	end

	local ledge = pick_ledge_by_id(pet.ledge_id)
	if not ledge then
		return
	end
	pet.ledge_id = ledge.id

	pet.anim_t = pet.anim_t + dt * speed_mult
	pet.state_timer = pet.state_timer - dt
	pet.cursor_cd = math.max(0.0, pet.cursor_cd - dt)
	pet.happy_t = math.max(0.0, pet.happy_t - dt)
	pet.emote_t = pet.emote_t - dt
	pet.dust_t = pet.dust_t - dt

	local react = not in_game and ui.cursor_react:Get()
	if react then
		pet.look_x = clamp((cursor_x - pet.x) / 140.0, -1.0, 1.0)
		pet.look_y = clamp((cursor_y - (pet.y - 18.0 * scale)) / 140.0, -1.0, 1.0)
	else
		pet.look_x = pet.facing * 0.35
		pet.look_y = 0.0
	end

	if not pet.grounded then
		pet.vy = pet.vy + GRAVITY * dt
		pet.x = clamp(pet.x + pet.vx * dt, 22.0, sw - 22.0)
		pet.y = pet.y + pet.vy * dt
		if math.abs(pet.vx) > 8.0 then
			pet.facing = pet.vx >= 0 and 1 or -1
		end

		local land_ledge = ledge
		if pet.pending_ledge_id then
			local target_ledge = pick_ledge_by_id(pet.pending_ledge_id)
			if target_ledge then
				land_ledge = target_ledge
			end
		end

		if pet.vy >= 0.0 and pet.y >= land_ledge.y and pet.x >= land_ledge.x1 - 14.0 and pet.x <= land_ledge.x2 + 14.0 then
			pet.y = land_ledge.y
			pet.vy = 0.0
			pet.vx = 0.0
			pet.grounded = true
			pet.ledge_id = land_ledge.id
			pet.pending_ledge_id = nil
			pet.x = clamp(pet.x, land_ledge.x1 + 14.0, math.max(land_ledge.x1 + 14.0, land_ledge.x2 - 14.0))
			pet.sx = 1.26
			pet.sy = 0.74
			pet.state = "idle"
			pet.state_timer = rand_range(0.7, 2.0)
			spawn_step_dust(pet, scale)
		elseif pet.y > sh - 6.0 then
			pet.y = sh - 6.0
			pet.vy = 0.0
			pet.vx = 0.0
			pet.grounded = true
			pet.pending_ledge_id = nil
			pet.sx = 1.22
			pet.sy = 0.78
			pet.state = "idle"
			pet.state_timer = 1.0
		end
	else
		pet.y = lerp(pet.y, ledge.y, clamp(dt * 12.0, 0.0, 1.0))
		if pet.x < ledge.x1 + 12.0 or pet.x > ledge.x2 - 12.0 then
			pet.x = clamp(pet.x, ledge.x1 + 12.0, math.max(ledge.x1 + 12.0, ledge.x2 - 12.0))
		end

		if react and pet.state == "idle" and state.cursor_speed > 650.0 then
			local dx = cursor_x - pet.x
			local dy = cursor_y - (pet.y - 18.0 * scale)
			if dx * dx + dy * dy < 180.0 * 180.0 then
				pet.facing = dx >= 0 and 1 or -1
				trigger_jump(pet, clamp(dx * 0.45, -80.0, 80.0), -210.0)
				pet.happy_t = 0.9
			end
		end

		local base_walk = (calm_mode and 38.0 or 56.0) * speed_mult
		local base_run = (calm_mode and 68.0 or 128.0) * speed_mult
		if pet.species == "Slime" then
			base_walk = base_walk * 0.78
			base_run = base_run * 0.85
		elseif pet.species == "Chicken" then
			base_walk = base_walk * 1.12
			base_run = base_run * 1.18
		end

		if pet.state == "walk" or pet.state == "run" then
			local move_speed = pet.state == "run" and base_run or base_walk
			local dx = pet.target_x - pet.x
			if math.abs(dx) < 8.0 or pet.state_timer <= 0.0 then
				pet.vx = 0.0
				pet.state = "idle"
				pet.state_timer = rand_range(0.9, 2.4)
			else
				pet.facing = dx >= 0 and 1 or -1
				pet.vx = pet.facing * move_speed
				pet.x = clamp(pet.x + pet.vx * dt, ledge.x1 + 14.0, math.max(ledge.x1 + 14.0, ledge.x2 - 14.0))
				if pet.state == "run" and pet.dust_t <= 0.0 then
					pet.dust_t = 0.16
					spawn_step_dust(pet, scale)
				end
				if pet.species == "Slime" and pet.state == "run" and math.sin(pet.anim_t * 9.0) > 0.92 then
					trigger_jump(pet, pet.facing * move_speed * 0.8, -165.0)
				end
			end
		elseif pet.state == "zoomies" then
			local move_speed = base_run * 1.38
			pet.vx = pet.facing * move_speed
			pet.x = pet.x + pet.vx * dt
			if pet.x <= ledge.x1 + 18.0 then
				pet.x = ledge.x1 + 18.0
				pet.facing = 1
			elseif pet.x >= ledge.x2 - 18.0 then
				pet.x = ledge.x2 - 18.0
				pet.facing = -1
			end
			if pet.dust_t <= 0.0 then
				pet.dust_t = 0.1
				spawn_step_dust(pet, scale)
			end
			if pet.state_timer <= 0.0 then
				pet.vx = 0.0
				pet.state = "sit"
				pet.state_timer = rand_range(1.6, 2.8)
			end
		elseif pet.state == "chase_cursor" and react then
			local dx = cursor_x - pet.x
			local abs_dx = math.abs(dx)
			if abs_dx < 28.0 then
				pet.vx = 0.0
				pet.facing = dx >= 0 and 1 or -1
				pet.state = "sit"
				pet.state_timer = rand_range(1.8, 3.0)
				pet.happy_t = 1.4
				spawn_particle("heart", pet.x, pet.y - 34.0 * scale, 0.0, -34.0, 1.0, 5.5 * scale, 255, 114, 152)
			elseif pet.state_timer <= 0.0 then
				pet.vx = 0.0
				pet.state = "idle"
				pet.state_timer = rand_range(1.0, 2.0)
			else
				pet.facing = dx >= 0 and 1 or -1
				local speed = abs_dx > 120.0 and base_run or base_walk * 1.15
				pet.vx = pet.facing * speed
				pet.x = clamp(pet.x + pet.vx * dt, ledge.x1 + 14.0, math.max(ledge.x1 + 14.0, ledge.x2 - 14.0))
				if cursor_y < pet.y - 95.0 and abs_dx < 90.0 and math.random() < dt * 1.2 then
					trigger_jump(pet, pet.facing * 50.0, -245.0)
				end
			end
		elseif pet.state == "sleep" then
			pet.vx = 0.0
			if pet.emote_t <= 0.0 then
				pet.emote_t = 1.55
				spawn_particle("zzz", pet.x + 12.0 * scale * pet.facing, pet.y - 26.0 * scale, 8.0 * pet.facing, -22.0, 1.85, 12.0 * scale, 200, 218, 255)
			end
			if pet.state_timer <= 0.0 then
				pet.state = "stretch"
				pet.state_timer = rand_range(1.4, 2.2)
			end
		elseif pet.state_timer <= 0.0 then
			pet.vx = 0.0
			pick_next_ground_state(pet, ledge, in_game, calm_mode, cursor_x, cursor_y)
		end
	end

	pet.sx = lerp(pet.sx, 1.0, clamp(dt * 11.0, 0.0, 1.0))
	pet.sy = lerp(pet.sy, 1.0, clamp(dt * 11.0, 0.0, 1.0))
end

local function update_particles(dt)
	for i = #state.particles, 1, -1 do
		local p = state.particles[i]
		p.life = p.life - dt
		if p.life <= 0.0 then
			table.remove(state.particles, i)
		else
			p.x = p.x + p.vx * dt
			p.y = p.y + p.vy * dt
			if p.kind == "heart" or p.kind == "zzz" then
				p.x = p.x + math.sin(state.clock_time * 4.0 + p.phase) * 14.0 * dt
			elseif p.kind == "sparkle" or p.kind == "dust" then
				p.vx = p.vx * (1.0 - clamp(dt * 2.5, 0.0, 1.0))
				p.vy = p.vy * (1.0 - clamp(dt * 2.0, 0.0, 1.0))
			end
		end
	end
end

local function draw_shadow(x, ground_y, width, height, lift)
	local ratio = clamp(1.0 - lift / 160.0, 0.25, 1.0)
	local rx = width * ratio
	local outer_a = math.floor(42 * ratio)
	local inner_a = math.floor(82 * ratio)
	Render.FilledRect(
		Vec2(x - rx * 1.16, ground_y - height * 0.62),
		Vec2(x + rx * 1.16, ground_y + height * 0.62),
		rgba(0, 0, 0, outer_a),
		height * 0.62
	)
	Render.FilledRect(
		Vec2(x - rx * 0.82, ground_y - height * 0.42),
		Vec2(x + rx * 0.82, ground_y + height * 0.42),
		rgba(0, 0, 0, inner_a),
		height * 0.42
	)
end

local function draw_open_polyline(points, color, thickness)
	for i = 1, #points - 1 do
		Render.Line(points[i], points[i + 1], color, thickness)
	end
end

local function quad_bezier(p0, p1, p2, t)
	local it = 1.0 - t
	return Vec2(
		it * it * p0.x + 2.0 * it * t * p1.x + t * t * p2.x,
		it * it * p0.y + 2.0 * it * t * p1.y + t * t * p2.y
	)
end

local function draw_bezier_tapered(p0, p1, p2, steps, r_start, r_end, fill_c, outline_c, outline_w)
	if outline_c and outline_w > 0.0 then
		for i = 0, steps do
			local t = i / steps
			local pt = quad_bezier(p0, p1, p2, t)
			local r = lerp(r_start, r_end, t) + outline_w
			Render.FilledCircle(pt, r, outline_c, 0.0, 1.0, 14)
		end
	end
	for i = 0, steps do
		local t = i / steps
		local pt = quad_bezier(p0, p1, p2, t)
		local r = lerp(r_start, r_end, t)
		Render.FilledCircle(pt, r, fill_c, 0.0, 1.0, 14)
	end
end

local function draw_blush(x, y, spacing, s, r, g, b, a)
	local rx = 2.9 * s
	local ry = 1.8 * s
	for side = -1, 1, 2 do
		local bx = x + side * spacing * s
		Render.FilledRect(Vec2(bx - rx * 1.2, y - ry * 1.2), Vec2(bx + rx * 1.2, y + ry * 1.2), rgba(r, g, b, math.floor(a * 0.42)), ry * 1.2)
		Render.FilledRect(Vec2(bx - rx, y - ry), Vec2(bx + rx, y + ry), rgba(r, g, b, a), ry)
	end
end

local function draw_smile_w(x, y, s, color, thickness)
	local w = 2.0 * s
	local h = 1.5 * s
	draw_open_polyline({
		Vec2(x - w, y - h * 0.15),
		Vec2(x - w * 0.48, y + h),
		Vec2(x, y + h * 0.15),
		Vec2(x + w * 0.48, y + h),
		Vec2(x + w, y - h * 0.15),
	}, color, thickness)
end

local function draw_eyes(x, y, f, s, spacing, eye_r, color, blinking, happy, sleeping, look_x, look_y, iris_tint)
	local lx = look_x * 1.3 * s
	local ly = look_y * 0.85 * s
	local stroke = math.max(1.25, 1.65 * s)
	for side = -1, 1, 2 do
		local ex = x + side * spacing * s + lx
		local ey = y + ly
		if sleeping then
			draw_open_polyline({
				Vec2(ex - 2.6 * s, ey - 0.3 * s),
				Vec2(ex, ey + 1.3 * s),
				Vec2(ex + 2.6 * s, ey - 0.3 * s),
			}, color, stroke)
		elseif happy then
			draw_open_polyline({
				Vec2(ex - 2.7 * s, ey + 1.2 * s),
				Vec2(ex, ey - 1.9 * s),
				Vec2(ex + 2.7 * s, ey + 1.2 * s),
			}, color, stroke)
		elseif blinking then
			Render.Line(Vec2(ex - 2.5 * s, ey), Vec2(ex + 2.5 * s, ey), color, stroke)
		else
			local r = eye_r * s
			Render.FilledCircle(Vec2(ex, ey), r, color, 0.0, 1.0, 18)
			if iris_tint then
				Render.FilledCircle(Vec2(ex, ey + r * 0.36), r * 0.56, iris_tint, 0.0, 1.0, 12)
			end
			Render.FilledCircle(Vec2(ex - r * 0.32 * f, ey - r * 0.32), math.max(0.9, r * 0.4), rgba(255, 255, 255, 245), 0.0, 1.0, 10)
			Render.FilledCircle(Vec2(ex + r * 0.3 * f, ey + r * 0.32), math.max(0.6, r * 0.2), rgba(255, 255, 255, 210), 0.0, 1.0, 8)
		end
	end
end

local function draw_cat(pet, s)
	local f = pet.facing
	local coat = pet.coat
	local outline_c = rgba(38, 28, 32, 205)
	local ow = math.max(1.0, 1.35 * s)
	local body_c = rgb_t(coat.body, 255)
	local belly_c = rgba(
		math.min(255, coat.body[1] + 22),
		math.min(255, coat.body[2] + 20),
		math.min(255, coat.body[3] + 18),
		255
	)
	local patch_c = rgb_t(coat.patch, 255)
	local ear_c = rgb_t(coat.ear, 255)
	local tail_c = rgb_t(coat.tail, 255)
	local dark_c = rgb_t(coat.dark, 255)
	local collar_c = rgba(214, 72, 86, 255)
	local bell_c = rgba(252, 210, 86, 255)

	local sx = pet.sx
	local sy = pet.sy
	local moving = pet.state == "walk" or pet.state == "run" or pet.state == "zoomies" or pet.state == "chase_cursor"
	local fast = pet.state == "run" or pet.state == "zoomies"
	local sleeping = pet.state == "sleep"
	local sitting = pet.state == "sit"
	local stretching = pet.state == "stretch"

	local bob = moving and math.abs(math.sin(pet.anim_t * (fast and 15.0 or 9.5))) * 2.4 * s or math.sin(pet.anim_t * 2.7) * 0.65 * s
	local stretch_x = stretching and 1.18 or 1.0
	local stretch_y = stretching and 0.85 or 1.0
	local gx = pet.x
	local gy = pet.y - bob

	local tail_freq = fast and 12.0 or 3.8
	local tail_amp = fast and 7.5 or 4.8
	local t_sway = math.sin(pet.anim_t * tail_freq) * tail_amp * s
	local tb_x = gx - f * 10.5 * s * sx * stretch_x
	local tb_y = gy - (sleeping and 5.5 or 10.5) * s * sy
	local p0 = Vec2(tb_x, tb_y)
	local p1 = Vec2(tb_x - f * 13.0 * s, tb_y - 3.0 * s + t_sway * 0.4)
	local p2 = Vec2(tb_x - f * 10.5 * s + t_sway, tb_y - (sleeping and 13.0 or 20.5) * s)
	draw_bezier_tapered(p0, p1, p2, 10, 3.0 * s, 2.2 * s, tail_c, outline_c, ow * 0.85)
	Render.FilledCircle(p2, 2.1 * s, belly_c, 0.0, 1.0, 12)

	local leg_swing = moving and math.sin(pet.anim_t * (fast and 15.0 or 9.5)) * 4.4 * s or 0.0
	local paw_c = rgba(math.max(0, coat.body[1] - 18), math.max(0, coat.body[2] - 18), math.max(0, coat.body[3] - 16), 255)
	if not sleeping then
		local bx = gx - f * 7.0 * s - leg_swing
		local fx = gx + f * 6.8 * s + leg_swing
		Render.FilledCircle(Vec2(bx, gy - 2.6 * s), 3.3 * s + ow * 0.7, outline_c, 0.0, 1.0, 12)
		Render.FilledCircle(Vec2(bx, gy - 2.6 * s), 3.1 * s, paw_c, 0.0, 1.0, 12)
		Render.FilledCircle(Vec2(fx, gy - 2.6 * s), 3.3 * s + ow * 0.7, outline_c, 0.0, 1.0, 12)
		Render.FilledCircle(Vec2(fx, gy - 2.6 * s), 3.1 * s, belly_c, 0.0, 1.0, 12)
	end

	local bw = (sitting and 11.2 or (sleeping and 15.0 or 12.8)) * s * sx * stretch_x
	local bh = (sitting and 13.5 or (sleeping and 9.8 or 10.6)) * s * sy * stretch_y
	local b_top = gy - bh * 1.5 - (sleeping and 0.0 or 2.4 * s)
	local b_bot = gy - (sleeping and 0.0 or 2.0 * s)
	local b_rad = math.min(bw, bh) * 0.92
	Render.FilledRect(Vec2(gx - bw - ow, b_top - ow), Vec2(gx + bw + ow, b_bot + ow), outline_c, b_rad + ow)
	Render.FilledRect(Vec2(gx - bw, b_top), Vec2(gx + bw, b_bot), body_c, b_rad)
	Render.FilledCircle(Vec2(gx - f * 4.5 * s, (b_top + b_bot) * 0.52 - 1.5 * s), 5.6 * s, patch_c, 0.0, 1.0, 16)
	Render.FilledCircle(Vec2(gx + f * 3.8 * s, b_bot - 4.4 * s), 5.2 * s, belly_c, 0.0, 1.0, 14)

	if not sleeping then
		local fx2 = gx + f * 5.2 * s - leg_swing * 0.5
		local bx2 = gx - f * 5.2 * s + leg_swing * 0.5
		Render.FilledRect(Vec2(bx2 - 2.6 * s - ow * 0.7, gy - 5.2 * s - ow * 0.5), Vec2(bx2 + 2.6 * s + ow * 0.7, gy + ow * 0.6), outline_c, 2.8 * s)
		Render.FilledRect(Vec2(bx2 - 2.5 * s, gy - 5.0 * s), Vec2(bx2 + 2.5 * s, gy), body_c, 2.5 * s)
		Render.FilledRect(Vec2(fx2 - 2.6 * s - ow * 0.7, gy - 5.2 * s - ow * 0.5), Vec2(fx2 + 2.6 * s + ow * 0.7, gy + ow * 0.6), outline_c, 2.8 * s)
		Render.FilledRect(Vec2(fx2 - 2.5 * s, gy - 5.0 * s), Vec2(fx2 + 2.5 * s, gy), belly_c, 2.5 * s)
	end

	local head_x = gx + f * (sleeping and 6.2 or (sitting and 1.8 or 7.2)) * s
	local head_y = gy - (sleeping and 10.6 or (sitting and 22.8 or 19.6)) * s * sy
	local hr = 10.6 * s

	local ear_data = {}
	for side = -1, 1, 2 do
		local ex = head_x + side * 6.0 * s
		local ey = head_y - 4.2 * s
		local tip_x = head_x + side * 9.8 * s
		local tip_y = head_y - 16.0 * s
		ear_data[#ear_data + 1] = { side = side, ex = ex, ey = ey, tip_x = tip_x, tip_y = tip_y }
		Render.FilledTriangle({
			Vec2(ex - 5.4 * s, ey + 2.6 * s),
			Vec2(ex + 5.4 * s, ey + 2.6 * s),
			Vec2(tip_x, tip_y - ow * 1.1),
		}, outline_c)
	end
	Render.FilledCircle(Vec2(head_x, head_y), hr + ow, outline_c, 0.0, 1.0, 28)

	Render.FilledRect(
		Vec2(head_x - 6.8 * s, head_y + hr * 0.62),
		Vec2(head_x + 6.8 * s, head_y + hr * 1.08),
		collar_c,
		2.0 * s
	)
	Render.FilledCircle(Vec2(head_x + f * 1.4 * s, head_y + hr * 1.05), 2.5 * s + ow * 0.6, outline_c, 0.0, 1.0, 12)
	Render.FilledCircle(Vec2(head_x + f * 1.4 * s, head_y + hr * 1.05), 2.3 * s, bell_c, 0.0, 1.0, 12)
	Render.FilledCircle(Vec2(head_x + f * 1.0 * s, head_y + hr * 0.98), 0.7 * s, rgba(255, 248, 210, 240), 0.0, 1.0, 8)

	Render.FilledCircle(Vec2(head_x, head_y), hr, body_c, 0.0, 1.0, 28)
	for i = 1, #ear_data do
		local e = ear_data[i]
		Render.FilledTriangle({
			Vec2(e.ex - 4.2 * s, e.ey + 2.0 * s),
			Vec2(e.ex + 4.2 * s, e.ey + 2.0 * s),
			Vec2(e.tip_x, e.tip_y + ow * 0.2),
		}, body_c)
		Render.FilledTriangle({
			Vec2(e.ex - 2.3 * s, e.ey + 1.2 * s),
			Vec2(e.ex + 2.3 * s, e.ey + 1.2 * s),
			Vec2(e.tip_x * 0.88 + head_x * 0.12, e.tip_y + 3.4 * s),
		}, ear_c)
	end

	Render.FilledRect(Vec2(head_x - 1.1 * s, head_y - hr * 0.9), Vec2(head_x + 1.1 * s, head_y - hr * 0.42), patch_c, 1.0 * s)
	Render.FilledRect(Vec2(head_x - 4.4 * s, head_y - hr * 0.78), Vec2(head_x - 2.5 * s, head_y - hr * 0.46), patch_c, 0.9 * s)
	Render.FilledRect(Vec2(head_x + 2.5 * s, head_y - hr * 0.78), Vec2(head_x + 4.4 * s, head_y - hr * 0.46), patch_c, 0.9 * s)

	draw_blush(head_x, head_y + 3.2 * s, 5.6, s, 255, 148, 168, 155)
	draw_eyes(head_x, head_y - 0.5 * s, f, s, 4.3, 2.35, dark_c, pet.blink_dur > 0.0, pet.happy_t > 0.0, sleeping, pet.look_x, pet.look_y, rgba(118, 86, 70, 120))

	Render.FilledCircle(Vec2(head_x, head_y + 2.6 * s), 1.45 * s, ear_c, 0.0, 1.0, 10)
	draw_smile_w(head_x, head_y + 4.1 * s, s * 0.92, dark_c, math.max(1.0, 1.2 * s))

	for side = -1, 1, 2 do
		Render.Line(
			Vec2(head_x + side * 7.6 * s, head_y + 2.2 * s),
			Vec2(head_x + side * 12.2 * s, head_y + 1.5 * s),
			rgba(255, 255, 255, 165),
			math.max(0.8, 0.95 * s)
		)
		Render.Line(
			Vec2(head_x + side * 7.5 * s, head_y + 3.8 * s),
			Vec2(head_x + side * 11.6 * s, head_y + 4.6 * s),
			rgba(255, 255, 255, 165),
			math.max(0.8, 0.95 * s)
		)
	end
end

local function draw_fox(pet, s)
	local f = pet.facing
	local outline_c = rgba(48, 26, 20, 210)
	local ow = math.max(1.0, 1.35 * s)
	local orange_c = rgba(238, 124, 52, 255)
	local shade_c = rgba(206, 94, 34, 255)
	local cream_c = rgba(254, 244, 230, 255)
	local ear_in_c = rgba(248, 222, 198, 255)
	local dark_c = rgba(46, 30, 26, 255)

	local sx = pet.sx
	local sy = pet.sy
	local moving = pet.state == "walk" or pet.state == "run" or pet.state == "zoomies" or pet.state == "chase_cursor"
	local fast = pet.state == "run" or pet.state == "zoomies"
	local sleeping = pet.state == "sleep"
	local sitting = pet.state == "sit"
	local stretching = pet.state == "stretch"

	local bob = moving and math.abs(math.sin(pet.anim_t * (fast and 15.0 or 10.0))) * 2.8 * s or math.sin(pet.anim_t * 2.9) * 0.65 * s
	local gx = pet.x
	local gy = pet.y - bob

	local tail_sway = math.sin(pet.anim_t * (fast and 13.0 or 4.6)) * 4.6 * s
	local tp0 = Vec2(gx - f * 9.5 * s, gy - (sleeping and 6.0 or 9.5) * s)
	local tp1 = Vec2(gx - f * 22.0 * s, gy - (sleeping and 8.5 or 11.5) * s + tail_sway * 0.35)
	local tp2 = Vec2(gx - f * 23.0 * s + tail_sway * 0.55, gy - (sleeping and 14.5 or 21.5) * s + tail_sway * 0.35)
	draw_bezier_tapered(tp0, tp1, tp2, 10, 4.4 * s, 6.2 * s, orange_c, outline_c, ow * 0.85)
	Render.FilledCircle(tp2, 5.4 * s, cream_c, 0.0, 1.0, 16)
	Render.FilledTriangle({
		Vec2(tp2.x - f * 3.8 * s, tp2.y + 3.2 * s),
		Vec2(tp2.x + f * 3.8 * s, tp2.y + 3.2 * s),
		Vec2(tp2.x - f * 2.0 * s + tail_sway * 0.2, tp2.y - 8.2 * s),
	}, cream_c)

	local leg_swing = moving and math.sin(pet.anim_t * (fast and 15.0 or 10.0)) * 5.0 * s or 0.0
	if not sleeping then
		local bx = gx - f * 7.2 * s - leg_swing
		local fx = gx + f * 7.2 * s + leg_swing
		Render.FilledRect(Vec2(bx - 2.6 * s - ow * 0.6, gy - 6.6 * s - ow * 0.5), Vec2(bx + 2.6 * s + ow * 0.6, gy + ow * 0.6), outline_c, 2.8 * s)
		Render.FilledRect(Vec2(bx - 2.4 * s, gy - 6.4 * s), Vec2(bx + 2.4 * s, gy), dark_c, 2.4 * s)
		Render.FilledRect(Vec2(fx - 2.6 * s - ow * 0.6, gy - 6.6 * s - ow * 0.5), Vec2(fx + 2.6 * s + ow * 0.6, gy + ow * 0.6), outline_c, 2.8 * s)
		Render.FilledRect(Vec2(fx - 2.4 * s, gy - 6.4 * s), Vec2(fx + 2.4 * s, gy), dark_c, 2.4 * s)
	end

	local stretch_x = stretching and 1.2 or 1.0
	local bw = (sitting and 11.4 or (sleeping and 15.0 or 13.0)) * s * sx * stretch_x
	local bh = (sitting and 13.2 or (sleeping and 9.8 or 10.5)) * s * sy
	local b_top = gy - bh * 1.48 - (sleeping and 0.0 or 2.2 * s)
	local b_bot = gy - (sleeping and 0.0 or 2.0 * s)
	local b_rad = math.min(bw, bh) * 0.88
	Render.FilledRect(Vec2(gx - bw - ow, b_top - ow), Vec2(gx + bw + ow, b_bot + ow), outline_c, b_rad + ow)
	Render.FilledRect(Vec2(gx - bw, b_top), Vec2(gx + bw, b_bot), orange_c, b_rad)
	Render.FilledRect(Vec2(gx - bw * 0.86, b_top + 1.0 * s), Vec2(gx + bw * 0.86, b_top + bh * 0.45), shade_c, b_rad * 0.6)
	Render.FilledCircle(Vec2(gx + f * 5.2 * s, b_bot - 6.2 * s), 6.2 * s, cream_c, 0.0, 1.0, 16)

	local head_x = gx + f * (sleeping and 6.4 or (sitting and 2.2 or 7.6)) * s
	local head_y = gy - (sleeping and 10.8 or (sitting and 23.0 or 19.6)) * s * sy
	local hr = 10.6 * s

	local ears = {}
	for side = -1, 1, 2 do
		local ex = head_x + side * 6.0 * s
		local ey = head_y - 4.4 * s
		local tip_x = head_x + side * 10.2 * s
		local tip_y = head_y - 18.2 * s
		ears[#ears + 1] = { ex = ex, ey = ey, tip_x = tip_x, tip_y = tip_y }
		Render.FilledTriangle({
			Vec2(ex - 5.6 * s, ey + 2.8 * s),
			Vec2(ex + 5.6 * s, ey + 2.8 * s),
			Vec2(tip_x, tip_y - ow * 1.1),
		}, outline_c)
	end
	Render.FilledCircle(Vec2(head_x, head_y), hr + ow, outline_c, 0.0, 1.0, 28)
	for side = -1, 1, 2 do
		Render.FilledCircle(Vec2(head_x + side * 8.2 * s, head_y + 2.8 * s), 5.2 * s + ow, outline_c, 0.0, 1.0, 14)
	end

	Render.FilledCircle(Vec2(head_x, head_y), hr, orange_c, 0.0, 1.0, 28)
	for i = 1, #ears do
		local e = ears[i]
		local b_left = Vec2(e.ex - 4.4 * s, e.ey + 2.2 * s)
		local b_right = Vec2(e.ex + 4.4 * s, e.ey + 2.2 * s)
		local tip = Vec2(e.tip_x, e.tip_y + ow * 0.2)
		Render.FilledTriangle({ b_left, b_right, tip }, orange_c)
		Render.FilledTriangle({
			Vec2(e.ex - 2.3 * s, e.ey + 1.4 * s),
			Vec2(e.ex + 2.3 * s, e.ey + 1.4 * s),
			Vec2(lerp(e.ex, e.tip_x, 0.72), lerp(e.ey, e.tip_y, 0.72)),
		}, ear_in_c)
		Render.FilledTriangle({
			Vec2(lerp(b_left.x, tip.x, 0.64), lerp(b_left.y, tip.y, 0.64)),
			Vec2(lerp(b_right.x, tip.x, 0.64), lerp(b_right.y, tip.y, 0.64)),
			tip,
		}, dark_c)
	end

	for side = -1, 1, 2 do
		Render.FilledCircle(Vec2(head_x + side * 8.2 * s, head_y + 2.8 * s), 5.0 * s, cream_c, 0.0, 1.0, 14)
	end
	Render.FilledCircle(Vec2(head_x, head_y + 4.4 * s), 6.2 * s, cream_c, 0.0, 1.0, 18)

	draw_blush(head_x, head_y + 3.0 * s, 5.8, s, 255, 138, 128, 120)
	draw_eyes(head_x, head_y - 0.9 * s, f, s, 4.4, 2.35, dark_c, pet.blink_dur > 0.0, pet.happy_t > 0.0, sleeping, pet.look_x, pet.look_y, rgba(168, 92, 42, 135))

	Render.FilledCircle(Vec2(head_x, head_y + 3.2 * s), 2.1 * s, dark_c, 0.0, 1.0, 12)
	Render.FilledCircle(Vec2(head_x - 0.6 * s, head_y + 2.6 * s), 0.7 * s, rgba(255, 255, 255, 200), 0.0, 1.0, 8)
	draw_smile_w(head_x, head_y + 5.1 * s, s * 0.85, dark_c, math.max(1.0, 1.15 * s))
end

local function draw_slime(pet, s)
	local tr, tg, tb = get_theme_rgb()
	local rim_c = rgba(math.max(0, tr - 78), math.max(0, tg - 78), math.max(0, tb - 68), 235)
	local body_c = rgba(tr, tg, tb, 212)
	local deep_c = rgba(math.max(0, tr - 32), math.max(0, tg - 32), math.max(0, tb - 24), 190)
	local glow_c = rgba(math.min(255, tr + 62), math.min(255, tg + 62), math.min(255, tb + 62), 165)
	local dark_c = rgba(24, 30, 44, 248)

	local wobble = math.sin(pet.anim_t * 6.0) * 0.055
	local moving = pet.state == "walk" or pet.state == "run" or pet.state == "zoomies" or pet.state == "chase_cursor"
	if moving then
		wobble = math.sin(pet.anim_t * 12.5) * 0.12
	end
	local sx = pet.sx + wobble
	local sy = pet.sy - wobble
	local gx = pet.x
	local gy = pet.y
	local rw = 16.5 * s * sx
	local rh = 13.8 * s * sy
	local ow = math.max(1.1, 1.55 * s)

	Render.CircleGradient(Vec2(gx, gy - rh * 0.6), rw * 1.45, rgba(tr, tg, tb, 0), rgba(tr, tg, tb, 48))

	local dome_cy = gy - rh * 0.54
	local dome_r = rw * 0.78
	local base_top = gy - rh * 0.68
	local base_rad = rh * 0.52

	Render.FilledCircle(Vec2(gx, dome_cy), dome_r + ow, rim_c, 0.0, 1.0, 26)
	Render.FilledRect(Vec2(gx - rw * 0.96 - ow, base_top - ow), Vec2(gx + rw * 0.96 + ow, gy + ow), rim_c, base_rad + ow)

	Render.FilledCircle(Vec2(gx, dome_cy), dome_r, body_c, 0.0, 1.0, 26)
	Render.FilledRect(Vec2(gx - rw * 0.96, base_top), Vec2(gx + rw * 0.96, gy), body_c, base_rad)

	Render.FilledRect(Vec2(gx - rw * 0.84, gy - rh * 0.36), Vec2(gx + rw * 0.84, gy - 1.2 * s), deep_c, rh * 0.2)
	Render.FilledCircle(Vec2(gx - rw * 0.14, gy - rh * 0.76), dome_r * 0.58, glow_c, 0.0, 1.0, 18)

	local b_drift = math.sin(pet.anim_t * 2.4) * 1.4 * s
	Render.FilledCircle(Vec2(gx + rw * 0.48, gy - rh * 0.32 + b_drift), 2.1 * s, rgba(255, 255, 255, 95), 0.0, 1.0, 10)
	Render.FilledCircle(Vec2(gx - rw * 0.56, gy - rh * 0.25 - b_drift * 0.6), 1.4 * s, rgba(255, 255, 255, 85), 0.0, 1.0, 8)

	Render.FilledCircle(Vec2(gx - rw * 0.38, gy - rh * 0.96), 3.3 * s, rgba(255, 255, 255, 225), 0.0, 1.0, 12)
	Render.FilledCircle(Vec2(gx - rw * 0.12, gy - rh * 1.08), 1.65 * s, rgba(255, 255, 255, 210), 0.0, 1.0, 10)

	local eye_y = gy - rh * 0.54
	draw_blush(gx, eye_y + 2.8 * s, 6.8, s, 255, 130, 165, 160)
	draw_eyes(gx, eye_y, pet.facing, s, 4.9, 2.35, dark_c, pet.blink_dur > 0.0, pet.happy_t > 0.0, pet.state == "sleep", pet.look_x, pet.look_y, rgba(255, 255, 255, 65))
	if pet.state ~= "sleep" then
		draw_smile_w(gx, eye_y + 3.5 * s, s * 0.85, dark_c, math.max(1.0, 1.2 * s))
	end
end

local function draw_ghost(pet, s)
	local float_y = math.sin(pet.anim_t * 3.0) * 5.0 * s
	local gx = pet.x
	local gy = pet.y + float_y
	local r = 13.8 * s
	local ow = math.max(1.0, 1.3 * s)

	local tr, tg, tb = get_theme_rgb()
	Render.CircleGradient(Vec2(gx, gy - r * 0.35), r * 2.35, rgba(tr, tg, tb, 0), rgba(tr, tg, tb, 62))

	local rim_c = rgba(138, 162, 212, 215)
	local body_c = rgba(244, 248, 255, 238)
	local shade_c = rgba(214, 226, 250, 195)
	local dark_c = rgba(42, 48, 72, 248)

	local arm_wave = math.sin(pet.anim_t * 4.4) * 3.0 * s
	Render.FilledCircle(Vec2(gx - r - 2.4 * s, gy - r * 0.18 + arm_wave), 3.8 * s + ow * 0.7, rim_c, 0.0, 1.0, 12)
	Render.FilledCircle(Vec2(gx + r + 2.4 * s, gy - r * 0.18 - arm_wave), 3.8 * s + ow * 0.7, rim_c, 0.0, 1.0, 12)

	Render.FilledCircle(Vec2(gx, gy - r * 0.68), r + ow, rim_c, 0.0, 1.0, 26)
	Render.FilledRect(Vec2(gx - r - ow, gy - r * 0.72), Vec2(gx + r + ow, gy + r * 0.38), rim_c, 3.0 * s)
	for i = -1, 1 do
		local wx = gx + i * r * 0.66
		local wy = gy + r * 0.34 + math.sin(pet.anim_t * 4.8 + i * 1.35) * 2.2 * s
		Render.FilledCircle(Vec2(wx, wy), r * 0.4 + ow * 0.75, rim_c, 0.0, 1.0, 14)
	end

	Render.FilledCircle(Vec2(gx, gy - r * 0.68), r, body_c, 0.0, 1.0, 26)
	Render.FilledRect(Vec2(gx - r, gy - r * 0.72), Vec2(gx + r, gy + r * 0.34), body_c, 2.5 * s)
	Render.FilledRect(Vec2(gx - r * 0.94, gy + r * 0.02), Vec2(gx + r * 0.94, gy + r * 0.34), shade_c, 2.0 * s)

	for i = -1, 1 do
		local wx = gx + i * r * 0.66
		local wy = gy + r * 0.34 + math.sin(pet.anim_t * 4.8 + i * 1.35) * 2.2 * s
		Render.FilledCircle(Vec2(wx, wy), r * 0.39, shade_c, 0.0, 1.0, 14)
	end

	Render.FilledCircle(Vec2(gx - r - 2.4 * s, gy - r * 0.18 + arm_wave), 3.6 * s, body_c, 0.0, 1.0, 12)
	Render.FilledCircle(Vec2(gx + r + 2.4 * s, gy - r * 0.18 - arm_wave), 3.6 * s, body_c, 0.0, 1.0, 12)

	Render.FilledCircle(Vec2(gx - r * 0.38, gy - r * 1.08), 3.2 * s, rgba(255, 255, 255, 225), 0.0, 1.0, 12)

	draw_blush(gx, gy - r * 0.3, 6.2, s, 255, 152, 184, 165)
	draw_eyes(gx, gy - r * 0.62, pet.facing, s, 4.7, 2.45, dark_c, pet.blink_dur > 0.0, pet.happy_t > 0.0, pet.state == "sleep", pet.look_x, pet.look_y, rgba(162, 184, 240, 140))
	if pet.happy_t > 0.0 then
		Render.FilledCircle(Vec2(gx, gy - r * 0.2), 1.8 * s, rgba(255, 134, 168, 220), 0.0, 1.0, 10)
	elseif pet.state ~= "sleep" then
		draw_smile_w(gx, gy - r * 0.24, s * 0.72, dark_c, math.max(1.0, 1.1 * s))
	end
end

local function draw_chicken(pet, s)
	local f = pet.facing
	local outline_c = rgba(68, 52, 42, 205)
	local ow = math.max(1.0, 1.3 * s)
	local white_c = rgba(254, 250, 240, 255)
	local cream_c = rgba(238, 226, 200, 255)
	local comb_c = rgba(232, 62, 68, 255)
	local beak_c = rgba(248, 174, 48, 255)
	local beak_shade = rgba(214, 126, 26, 255)
	local strap_c = rgba(132, 76, 38, 255)
	local bag_c = rgba(188, 124, 58, 255)
	local bag_flap_c = rgba(154, 94, 40, 255)
	local gold_c = rgba(252, 214, 88, 255)
	local dark_c = rgba(42, 34, 28, 255)

	local moving = pet.state == "walk" or pet.state == "run" or pet.state == "zoomies" or pet.state == "chase_cursor"
	local fast = pet.state == "run" or pet.state == "zoomies"
	local sleeping = pet.state == "sleep"
	local bob = moving and math.abs(math.sin(pet.anim_t * (fast and 17.0 or 11.5))) * 2.6 * s or math.sin(pet.anim_t * 3.1) * 0.65 * s
	local gx = pet.x
	local gy = pet.y - bob

	local leg_swing = moving and math.sin(pet.anim_t * (fast and 17.0 or 11.5)) * 4.4 * s or 0.0
	if not sleeping then
		for side = -1, 1, 2 do
			local lx = gx + side * 3.8 * s + side * leg_swing * 0.9
			Render.Line(Vec2(lx, gy - 6.0 * s), Vec2(lx, gy - 1.0 * s), beak_c, math.max(1.8, 2.3 * s))
			Render.Line(Vec2(lx - f * 1.4 * s, gy - 0.6 * s), Vec2(lx + f * 3.6 * s, gy - 0.6 * s), beak_c, math.max(1.6, 2.1 * s))
		end
	end

	local body_y = gy - (sleeping and 10.6 or 14.2) * s
	local br = 12.2 * s * pet.sx

	local tail_cx = gx - f * 11.5 * s
	local tail_cy = body_y - 3.6 * s
	for i = 0, 2 do
		local ang_off = (i - 1) * 3.2 * s
		Render.FilledCircle(Vec2(tail_cx - f * (2.6 + i * 0.8) * s, tail_cy + ang_off), 4.3 * s + ow * 0.7, outline_c, 0.0, 1.0, 12)
	end

	local head_x = gx + f * 5.6 * s
	local head_y = body_y - (sleeping and 5.2 or 9.2) * s
	local hr = 8.4 * s

	Render.FilledCircle(Vec2(head_x - f * 1.6 * s, head_y - 7.8 * s), 3.0 * s + ow * 0.6, outline_c, 0.0, 1.0, 12)
	Render.FilledCircle(Vec2(head_x + f * 1.4 * s, head_y - 9.0 * s), 3.5 * s + ow * 0.6, outline_c, 0.0, 1.0, 12)
	Render.FilledCircle(Vec2(head_x + f * 4.2 * s, head_y - 7.2 * s), 2.7 * s + ow * 0.6, outline_c, 0.0, 1.0, 12)

	Render.FilledCircle(Vec2(gx, body_y), br + ow, outline_c, 0.0, 1.0, 26)
	Render.FilledCircle(Vec2(head_x, head_y), hr + ow, outline_c, 0.0, 1.0, 22)

	for i = 0, 2 do
		local ang_off = (i - 1) * 3.2 * s
		Render.FilledCircle(Vec2(tail_cx - f * (2.6 + i * 0.8) * s, tail_cy + ang_off), 4.1 * s, i == 1 and white_c or cream_c, 0.0, 1.0, 12)
	end

	Render.FilledCircle(Vec2(gx, body_y), br, white_c, 0.0, 1.0, 26)
	Render.FilledCircle(Vec2(gx + f * 1.2 * s, body_y + 3.2 * s), br * 0.72, cream_c, 0.0, 1.0, 18)
	Render.FilledCircle(Vec2(gx + f * 0.8 * s, body_y + 1.0 * s), br * 0.7, white_c, 0.0, 1.0, 18)

	Render.FilledCircle(Vec2(head_x - f * 1.6 * s, head_y - 7.8 * s), 2.9 * s, comb_c, 0.0, 1.0, 12)
	Render.FilledCircle(Vec2(head_x + f * 1.4 * s, head_y - 9.0 * s), 3.3 * s, comb_c, 0.0, 1.0, 12)
	Render.FilledCircle(Vec2(head_x + f * 4.2 * s, head_y - 7.2 * s), 2.6 * s, comb_c, 0.0, 1.0, 12)
	Render.FilledCircle(Vec2(head_x, head_y), hr, white_c, 0.0, 1.0, 22)

	Render.Line(Vec2(gx - f * 5.0 * s, body_y - 9.2 * s), Vec2(gx + f * 4.8 * s, body_y + 8.6 * s), strap_c, math.max(1.9, 2.7 * s))
	local bag_x = gx - f * 8.2 * s
	Render.FilledRect(Vec2(bag_x - 4.8 * s - ow * 0.6, body_y - 5.2 * s - ow * 0.6), Vec2(bag_x + 4.8 * s + ow * 0.6, body_y + 4.6 * s + ow * 0.6), outline_c, 2.8 * s)
	Render.FilledRect(Vec2(bag_x - 4.6 * s, body_y - 5.0 * s), Vec2(bag_x + 4.6 * s, body_y + 4.4 * s), bag_c, 2.4 * s)
	Render.FilledRect(Vec2(bag_x - 4.6 * s, body_y - 5.0 * s), Vec2(bag_x + 4.6 * s, body_y - 0.6 * s), bag_flap_c, 2.2 * s)
	Render.FilledCircle(Vec2(bag_x, body_y - 0.4 * s), 1.4 * s, gold_c, 0.0, 1.0, 8)

	local flap = (not pet.grounded or fast) and math.sin(pet.anim_t * 24.0) * 5.2 * s or math.sin(pet.anim_t * 3.1) * 0.8 * s
	local wx = gx - f * 1.4 * s
	local wy = body_y + 1.4 * s - flap * 0.5
	Render.FilledCircle(Vec2(wx, wy), 5.6 * s + ow * 0.6, rgba(168, 150, 128, 165), 0.0, 1.0, 16)
	Render.FilledCircle(Vec2(wx, wy), 5.4 * s, cream_c, 0.0, 1.0, 16)
	Render.FilledCircle(Vec2(wx - f * 2.2 * s, wy - 0.8 * s), 3.6 * s, white_c, 0.0, 1.0, 12)

	Render.FilledCircle(Vec2(head_x + f * 6.4 * s, head_y + 2.8 * s), 1.8 * s, comb_c, 0.0, 1.0, 10)
	Render.FilledTriangle({
		Vec2(head_x + f * 5.6 * s, head_y - 1.6 * s),
		Vec2(head_x + f * 5.6 * s, head_y + 2.8 * s),
		Vec2(head_x + f * 12.2 * s, head_y + 0.8 * s),
	}, beak_c)
	Render.Line(Vec2(head_x + f * 6.0 * s, head_y + 1.4 * s), Vec2(head_x + f * 11.4 * s, head_y + 1.0 * s), beak_shade, math.max(0.9, 1.1 * s))

	draw_blush(head_x + f * 1.6 * s, head_y + 2.2 * s, 3.6, s, 255, 146, 156, 150)
	draw_eyes(head_x + f * 1.4 * s, head_y - 1.0 * s, f, s, 2.9, 1.9, dark_c, pet.blink_dur > 0.0, pet.happy_t > 0.0, sleeping, pet.look_x, pet.look_y, rgba(110, 88, 66, 110))
end

local function draw_pet(pet)
	local s = ui.size:Get() * 0.01
	if pet.species ~= "Ghost" then
		local ledge = pick_ledge_by_id(pet.ledge_id)
		local ground_y = ledge and ledge.y or pet.y
		local lift = math.max(0.0, ground_y - pet.y)
		draw_shadow(pet.x, ground_y + 1.0, 15.0 * s, 5.2 * s, lift)
	end

	if pet.species == "Cat" then
		draw_cat(pet, s)
	elseif pet.species == "Fox" then
		draw_fox(pet, s)
	elseif pet.species == "Slime" then
		draw_slime(pet, s)
	elseif pet.species == "Ghost" then
		draw_ghost(pet, s)
	else
		draw_chicken(pet, s)
	end
end

local function draw_particles()
	local font = ensure_font()
	for i = 1, #state.particles do
		local p = state.particles[i]
		local alpha = math.floor(255 * clamp(p.life / p.max_life, 0.0, 1.0))
		local c = rgba(p.r, p.g, p.b, alpha)
		if p.kind == "heart" then
			local r = p.size * 0.45
			Render.FilledCircle(Vec2(p.x - r * 0.85, p.y - r * 0.35), r, c, 0.0, 1.0, 12)
			Render.FilledCircle(Vec2(p.x + r * 0.85, p.y - r * 0.35), r, c, 0.0, 1.0, 12)
			Render.FilledTriangle({
				Vec2(p.x - r * 1.7, p.y),
				Vec2(p.x + r * 1.7, p.y),
				Vec2(p.x, p.y + r * 2.1),
			}, c)
		elseif p.kind == "sparkle" then
			local d = p.size
			Render.Line(Vec2(p.x - d, p.y), Vec2(p.x + d, p.y), c, 1.6)
			Render.Line(Vec2(p.x, p.y - d), Vec2(p.x, p.y + d), c, 1.6)
		elseif p.kind == "dust" then
			Render.FilledCircle(Vec2(p.x, p.y), p.size, rgba(p.r, p.g, p.b, math.floor(alpha * 0.5)), 0.0, 1.0, 10)
		elseif p.kind == "zzz" then
			Render.Text(font, math.max(10.0, p.size), "Z", Vec2(p.x, p.y), c)
		elseif p.kind == "exclaim" then
			Render.Text(font, math.max(12.0, p.size), "!", Vec2(p.x, p.y), c)
		elseif p.kind == "music" then
			local r = math.max(2.6, p.size * 0.25)
			Render.FilledCircle(Vec2(p.x, p.y), r, c, 0.0, 1.0, 10)
			Render.Line(Vec2(p.x + r * 0.85, p.y), Vec2(p.x + r * 0.85, p.y - r * 3.4), c, math.max(1.3, r * 0.45))
			Render.Line(Vec2(p.x + r * 0.85, p.y - r * 3.4), Vec2(p.x + r * 2.5, p.y - r * 2.4), c, math.max(1.3, r * 0.45))
		end
	end
end

local function handle_toggle_hotkey()
	if ui.toggle_key:IsPressed() and not Input.IsInputCaptured() then
		local next_state = not ui.enable:Get()
		ui.enable:Set(next_state)
		refresh_disabled()
		log(next_state and "toggled on" or "toggled off")
	end
end

local script = {}

function script.OnFrame()
	handle_toggle_hotkey()
	if not ui.enable:Get() then return end

	local in_game = Engine.IsInGame()
	if in_game and not ui.show_game:Get() then return end
	if not in_game and not ui.show_menu:Get() then return end

	local screen = Render.ScreenSize()
	if not screen or not is_finite(screen.x) or not is_finite(screen.y) or screen.x < 100 or screen.y < 100 then
		return
	end
	local sw, sh = screen.x, screen.y
	local dt = get_dt()

	local cursor_x, cursor_y = Input.GetCursorPos()
	if not is_finite(cursor_x) or not is_finite(cursor_y) then
		cursor_x, cursor_y = sw * 0.5, sh * 0.5
	end
	local cdx = cursor_x - state.last_cursor_x
	local cdy = cursor_y - state.last_cursor_y
	state.cursor_speed = math.sqrt(cdx * cdx + cdy * cdy) / dt
	state.last_cursor_x = cursor_x
	state.last_cursor_y = cursor_y

	local resized = (sw ~= state.last_sw or sh ~= state.last_sh)
	state.last_sw = sw
	state.last_sh = sh

	if state.was_in_game ~= in_game or resized or state.clock_time >= state.next_ledge_update then
		state.ledges, state.topbar = build_ledges(sw, sh, in_game)
		state.next_ledge_update = state.clock_time + LEDGE_REFRESH_SEC
	end

	sync_pets(sw, sh, in_game)

	if state.was_in_game ~= in_game then
		state.was_in_game = in_game
		reset_pets_to_mode(sw, sh, in_game)
	end

	for i = 1, #state.pets do
		update_pet(state.pets[i], dt, sw, sh, in_game, cursor_x, cursor_y)
	end
	local min_sep = 34.0 * (ui.size:Get() * 0.01)
	for i = 1, #state.pets do
		local a = state.pets[i]
		if a.grounded and a.species ~= "Ghost" then
			local ledge = pick_ledge_by_id(a.ledge_id)
			for j = i + 1, #state.pets do
				local b = state.pets[j]
				if b.grounded and b.species ~= "Ghost" and b.ledge_id == a.ledge_id then
					local dx = b.x - a.x
					local abs_dx = math.abs(dx)
					if abs_dx < min_sep and a.state ~= "chase_cursor" and b.state ~= "chase_cursor" then
						local dir = dx >= 0.0 and 1.0 or -1.0
						local push = (min_sep - abs_dx) * clamp(dt * 2.4, 0.0, 0.5)
						if ledge then
							a.x = clamp(a.x - dir * push * 0.5, ledge.x1 + 14.0, math.max(ledge.x1 + 14.0, ledge.x2 - 14.0))
							b.x = clamp(b.x + dir * push * 0.5, ledge.x1 + 14.0, math.max(ledge.x1 + 14.0, ledge.x2 - 14.0))
						end
					end
				end
			end
		end
	end
	update_particles(dt)

	for i = 1, #state.pets do
		draw_pet(state.pets[i])
	end
	draw_particles()
end

function script.OnKeyEvent(data)
	if not ui.enable:Get() then return true end
	if not ui.cursor_react:Get() then return true end
	if Engine.IsInGame() then return true end
	if not ui.show_menu:Get() then return true end
	if not data or data.key ~= Enum.ButtonCode.KEY_MOUSE1 or data.event ~= Enum.EKeyEvent.EKeyEvent_KEY_DOWN then
		return true
	end

	local cx, cy = Input.GetCursorPos()
	if not is_finite(cx) or not is_finite(cy) then return true end
	local s = ui.size:Get() * 0.01
	local hit_r = 28.0 * s

	for i = #state.pets, 1, -1 do
		local pet = state.pets[i]
		local dx = cx - pet.x
		local dy = cy - (pet.y - 16.0 * s)
		if dx * dx + dy * dy <= hit_r * hit_r then
			pet.happy_t = 1.6
			pet.cursor_cd = 3.0
			spawn_boop_burst(pet, s)
			if pet.species ~= "Ghost" then
				trigger_jump(pet, rand_range(-40.0, 40.0), -250.0)
			else
				pet.vy = -120.0
				pet.sx = 1.2
				pet.sy = 0.84
			end
			log("booped " .. pet.species)
			return true
		end
	end

	for i = 1, #state.pets do
		local pet = state.pets[i]
		if pet.species ~= "Ghost" and pet.grounded and pet.state ~= "sleep" and math.abs(cx - pet.x) < 260.0 then
			pet.target_x = cx
			pet.state = "chase_cursor"
			pet.state_timer = 2.6
		end
	end

	return true
end

function script.OnGameEnd()
	state.particles = {}
	state.was_in_game = nil
	state.next_ledge_update = 0.0
	log("game ended")
end

return script
