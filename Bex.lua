--[[
     ~ Bex
     ~ Полное комбо, предикт, предметы, контроль юнитов и логика Howling Mass / Engorge для Bex
     ~ author: Hanagumori
]]

local SCRIPT_VERSION = "1.6.0"
local UPDATE_URL = "https://raw.githubusercontent.com/hanagumori-Sakura/scripts/main/Bex.lua"
local CHANGELOG_URL = "https://raw.githubusercontent.com/hanagumori-Sakura/scripts/main/changelogs/Bex.txt"

local storage
if db ~= nil then
	if db.bex_script == nil then db.bex_script = {} end
	local branch = db.bex_script
	if type(branch) == "userdata" and type(branch.to_table) == "function" then
		storage = branch
	end
end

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
			if state.on_change then
				state.on_change(language_index)
			end
		end, true)
	end

	lib.SetOnChange = function(fn)
		state.on_change = fn
	end

	return lib
end)()

local localization = qLocalization.new({
	en = {
		bex_tab_main = "Main Settings",
		bex_tab_extra = "Custom Settings",
		bex_tab_update = "Update",
		bex_grp_hero = "Hero Settings",
		bex_enable = "Enable",
		bex_gear_enable = "Extra",
		bex_combo_in_reflect = "Combo into damage return",
		bex_combo_key = "Combo Key",
		bex_bind_name = "Bex",
		bex_abilities = "Abilities",
		bex_order_normal = "Outside ultimate",
		bex_order_ult = "During ultimate",
		bex_ult_spell_order = "Spell order",
		bex_cosmic_predict = "Predict Cosmic Horrors",
		bex_grasp_target = "Eldritch Grasp target",
		bex_grasp_nearest_unit = "Nearest unit",
		bex_grasp_self = "Self",
		bex_grasp_nearest_ally = "Nearest ally",
		bex_grasp_closest_to_target = "Closest to target",
		bex_shriek_turn = "Turn Shriek to target",
		bex_shriek_stop = "Auto stop Shriek",
		bex_shriek_stop_tip = "Stops Shriek when the target is lost or dead",
		bex_tendril_enemies = "Tendril min enemies",
		bex_ult_enemies = "Howling Mass min enemies",
		bex_ult_hp = "Howling Mass below HP",
		bex_engorge_enemies = "Engorge min enemies",

		bex_grp_items = "Items Settings",
		bex_lbl_usage = "Items Usage",
		bex_gear_usage = "Items Usage",
		bex_items_important = "Important Items",
		bex_items_semi = "Semi-Important Items",
		bex_items_other = "Other Items",
		bex_items_extra = "Utility Items",
		bex_items_neutral = "Neutral Items",
		bex_distance_from_target = "Distance from Target",
		bex_hurricane_mode = "Hurricane Pike Mode",
		bex_hurricane_push = "Push Enemy",
		bex_hurricane_chase = "Catch Chase",

		bex_lbl_team = "Support Settings",
		bex_gear_team = "Support Settings",
		bex_team_pipe = "Pipe of Insight",
		bex_team_crimson = "Crimson Guard",
		bex_team_greaves = "Mek / Greaves",
		bex_team_bearing = "Boots of Bearing",
		bex_team_shivas = "Shiva's Guard",
		bex_team_glimmer_hp = "Glimmer Cape (ally HP)",
		bex_team_solar_hp = "Solar Crest / Pavise (ally HP)",
		bex_team_lotus = "Lotus Orb (ally save)",
		bex_team_locket_hp = "Holy Locket / Wand (HP)",

		bex_lbl_cond = "Items Conditions",
		bex_gear_cond = "Items Conditions",
		bex_attack_invis = "Only Attack when Active",
		bex_smart_nullifier = "Smart Usage",
		bex_brick_mode = "Brick Mode",
		bex_brick_always = "Always",
		bex_brick_wait = "Wait for Ready Barriers",
		bex_brick_active = "Active Barrier Only",
		bex_use_in_stun = "Use in Stun",
		bex_satanic_hp = "Use if HP Lower than",
		bex_bloodstone_hp = "Use if HP Lower than",
		bex_soul_ring_hp = "Use if HP Bigger than",
		bex_refresher_enable = "Use Refresher",
		bex_gear_refresher = "Refresher Conditions",
		bex_refresher_spells = "Spells on CD",
		bex_refresher_enemies = "Min enemies",
		bex_refresher_hp = "If HP lower than",
		bex_refresher_min_mana = "Min mana",
		bex_tip_refresher = "Uses Refresher when all enabled learned spells are on cooldown",

		bex_break_lotus = "Include Mirror Shield",
		bex_linken = "Linkbreaker Items",

		bex_grp_target = "Target Selector",
		bex_target_style = "Style",
		bex_target_style_free = "Free",
		bex_target_style_locked = "Locked",
		bex_target_mode = "Priority",
		bex_target_mode_cursor = "Cursor",
		bex_target_mode_closest = "Closest",
		bex_target_mode_lowest = "Lowest HP",
		bex_search_radius = "Search radius",
		bex_target_indicator = "Target indicator",
		bex_gear_target_ind = "Target indicator",
		bex_target_ind_style = "Style",
		bex_target_ind_off = "Disabled",
		bex_target_ind_default = "Default",
		bex_target_ind_beam = "Beam",
		bex_target_ind_effect = "Target effect",
		bex_target_eff_off = "Disabled",
		bex_target_eff_complex = "Complex Scope",
		bex_target_eff_arrows = "Arrows",
		bex_target_eff_scope = "Scope",
		bex_target_eff_dartboard = "Dartboard",
		bex_target_eff_ninja = "Ninja",
		bex_target_ind_color = "Particle color",
		bex_lethal_ind = "Lethal indicator",
		bex_tip_lethal_ind = "Draws combo damage and lethal badge\nabove enemy heroes",
		bex_lethal_color = "Lethal color",
		bex_warn_color = "Near-lethal color",
		bex_lethal_label = "LETHAL",
		bex_range_displays = "Range circles",
		bex_tip_range_displays = "Draws selected ability and Blink\nrange circles around Bex",
		bex_range_style = "Range style",
		bex_range_color = "Range color",
		bex_move_to_cursor = "Move to cursor",
		bex_include_units = "Include units",
		bex_unsafe_target = "Unsafe target selection",
		bex_debug = "Debug logs",

		bex_grp_units = "Units Controller",
		bex_units_in_combo = "Units",
		bex_gear_units_range = "Units search range",
		bex_units_search_range = "Search range",
		bex_unit_abilities = "Abilities",
		bex_bodyblock = "Bodyblock enemies in combo",
		bex_gear_bodyblock = "Bodyblock enemies in combo",
		bex_surround_enemy = "Surround Block",

		bex_grp_hnr = "Hit & Run",
		bex_hnr_enable = "Enabled",
		bex_auto_attack = "Attack Target",
		bex_move_style = "Move Style",
		bex_move_none = "Don't move",
		bex_move_enemy = "To enemy",
		bex_move_cursor = "To cursor",
		bex_no_target_move = "Cant Attack",
		bex_no_target_none = "Don't move",
		bex_no_target_cursor = "To cursor",
		bex_keep_distance = "Keep Distance",
		bex_gear_keep_distance = "Keep Distance",
		bex_min_move_distance = "Min move distance",
		bex_kiting = "Kiting",

		bex_grp_ind = "Abilities & Items Indicator",
		bex_show_ability_ind = "Abilities indicator",
		bex_show_item_ind = "Items indicator",
		bex_lbl_hotkeys = "Keybinds to Toggle",
		bex_gear_hotkeys = "Keybinds to Toggle",
		bex_ind_lmb_toggle = 'LMB on "ON/OFF"',
		bex_ind_mmb_toggle = "MMB on Icon",

		bex_ind_on = "ON",
		bex_ind_off = "OFF",

		bex_grp_update = "Update",
		bex_upd_version = "Current version: v%s",
		bex_upd_auto_check = "Auto-check on load",
		bex_upd_check = "Check for updates",
		bex_upd_apply = "Update & reload",
		bex_upd_whats_new = "What's new?",
		bex_upd_idle = "Status: not checked yet",
		bex_upd_checking = "Status: checking GitHub...",
		bex_upd_up_to_date = "Status: you are using the latest version",
		bex_upd_available = "Status: new version v%s available",
		bex_upd_downloading = "Status: downloading v%s...",
		bex_upd_error = "Status: update check failed",
		bex_upd_write_err = "Status: failed to write Bex.lua",
		bex_upd_panel_close = "Close",
		bex_upd_panel_sub = "Changelog",
		bex_grp_info = "Script Info",
		bex_info_hero = "Hero: Bex (ID 150)",
		bex_info_author = "Author: Hanagumori",
		bex_info_source = "Source: GitHub",

		bex_tip_reflect = "Keeps running combo against Blade Mail\nand other damage return effects",
		bex_tip_cosmic_predict = "Leads Cosmic Horrors using projectile\ntravel time (0.75s) and target velocity",
		bex_tip_grasp_target = "Friendly unit to cast Eldritch Grasp on\n(enemies are pulled toward that unit)",
		bex_tip_shriek_turn = "Turns Shriek smoothly toward the target\nwhile channeling",
		bex_tip_tendril_enemies = "Minimum enemies within 800 range\nto place Scepter Tendril",
		bex_tip_ult_enemies = "Minimum enemies nearby to cast Howling Mass\n(works with OR logic alongside HP threshold)",
		bex_tip_ult_hp = "Casts Howling Mass when Bex HP is below this\n(works with OR logic alongside min enemies)",
		bex_tip_engorge_enemies = "Minimum enemies in 350 radius\nto cast Engorge during ultimate",
		bex_tip_distance = "Final distance between blink point and target\nATK - Attack Range",
		bex_tip_hurricane = "Push enemy away or close the gap\nto finish the target",
		bex_tip_attack_invis = "Avoids breaking the selected invisibility\nwith auto-attacks",
		bex_tip_smart_nullifier = "Casts Nullifier only against save items\nand buffs (Glimmer, Ghost, Eul, Aeon)",
		bex_tip_brick_mode = "Use Brick always, wait for ready barriers,\nor cast only on active barriers",
		bex_tip_use_in_stun = "Allows casting Orchid or Bloodthorn\non targets that are already stunned",
		bex_tip_break_lotus = "Also pops Mirror Shield\nin addition to Linken's Sphere",
		bex_tip_linken = "Item order used to break protection;\ndrag items to reorder priority",
		bex_tip_target_style = "Free switches targets dynamically;\nLocked keeps one target until lost or dead",
		bex_tip_target_mode = "Priority when picking a new target:\ncursor, closest enemy, or lowest HP",
		bex_tip_move_to_cursor = "Walks toward the cursor while holding combo\nif there is no target in range",
		bex_tip_include_units = "Treats selected summons (Bear, Arc clone,\nVenge illusion) as valid hero targets",
		bex_tip_unsafe_target = "Allows locking onto targets even when\nthey are protected or in risky positions",
		bex_tip_units_in_combo = "Which unit types controlled summons\nare allowed to attack during combo",
		bex_tip_bodyblock = "Moves controlled units ahead of the target\nto block its escape path",
		bex_tip_surround = "Surrounds the target with 4+ controllable units\nwhile it is stunned, rooted, or hexed",
		bex_tip_hnr = "Moves between auto-attacks to chase\nor hold position during combo",
		bex_tip_keep_distance = "Percent of attack range the hero tries\nto maintain from the target",
		bex_tip_min_move_dist = "Skips move orders shorter than\nthis distance to reduce jitter",
		bex_tip_kiting = "Steps away during attack cooldown\ninstead of closing in on the target",
		bex_tip_ability_ind = "Draws On/Off badges over Bex ability icons\non the HUD",
		bex_tip_item_ind = "Draws On/Off badges over inventory\nand neutral item slots on the HUD",
		bex_tip_team_glimmer = "Casts Glimmer Cape on the lowest-HP ally below threshold (0% = off)",
		bex_tip_team_solar = "Casts Solar Crest or Pavise on the lowest-HP ally below threshold (0% = off)",
		bex_tip_team_lotus = "Casts Lotus Orb on a silenced, rooted, or low-HP ally hero",
		bex_tip_team_locket = "Uses Holy Locket on a low-HP ally or Wand/Stick on self (0% = off)",
		bex_tip_order_normal = "Spell order and toggles outside Howling Mass;\ndrag icons to reorder priority",
		bex_tip_order_ult = "Spell order and toggles during Howling Mass;\ndrag icons to reorder priority",
	},
	ru = {
		bex_tab_main = "Основные настройки",
		bex_tab_extra = "Индивидуальные настройки",
		bex_tab_update = "Обновление",
		bex_grp_hero = "Настройки героя",
		bex_enable = "Включить",
		bex_gear_enable = "Дополнительно",
		bex_combo_in_reflect = "Комбо в возврат урона",
		bex_combo_key = "Клавиша комбо",
		bex_bind_name = "Bex",
		bex_abilities = "Способности",
		bex_order_normal = "Вне ульты",
		bex_order_ult = "Во время ульты",
		bex_ult_spell_order = "Порядок способностей",
		bex_cosmic_predict = "Предикт Cosmic Horrors",
		bex_grasp_target = "Цель Eldritch Grasp",
		bex_grasp_nearest_unit = "Ближайший юнит",
		bex_grasp_self = "На себя",
		bex_grasp_nearest_ally = "Ближайший союзник",
		bex_grasp_closest_to_target = "Ближайший к цели",
		bex_shriek_turn = "Поворот Shriek к цели",
		bex_shriek_stop = "Автостоп Shriek",
		bex_shriek_stop_tip = "Останавливает Shriek при потере или смерти цели",
		bex_tendril_enemies = "Tendril мин. врагов",
		bex_ult_enemies = "Howling Mass мин. врагов",
		bex_ult_hp = "Howling Mass ниже HP",
		bex_engorge_enemies = "Engorge мин. врагов",

		bex_grp_items = "Настройки предметов",
		bex_lbl_usage = "Использование предметов",
		bex_gear_usage = "Использование предметов",
		bex_items_important = "Важные предметы",
		bex_items_semi = "Полу-важные предметы",
		bex_items_other = "Другие предметы",
		bex_items_extra = "Утилити предметы",
		bex_items_neutral = "Нейтральные предметы",
		bex_distance_from_target = "Расстояние от цели",
		bex_hurricane_mode = "Режим Hurricane Pike",
		bex_hurricane_push = "Оттолкнуть врага",
		bex_hurricane_chase = "Догнать цель",

		bex_lbl_team = "Настройки поддержки",
		bex_gear_team = "Настройки поддержки",
		bex_team_pipe = "Pipe of Insight",
		bex_team_crimson = "Crimson Guard",
		bex_team_greaves = "Mek / Greaves",
		bex_team_bearing = "Boots of Bearing",
		bex_team_shivas = "Shiva's Guard",
		bex_team_glimmer_hp = "Glimmer Cape (HP союзника)",
		bex_team_solar_hp = "Solar Crest / Pavise (HP союзника)",
		bex_team_lotus = "Lotus Orb (сейв союзника)",
		bex_team_locket_hp = "Holy Locket / Wand (HP)",

		bex_lbl_cond = "Условия предметов",
		bex_gear_cond = "Условия предметов",
		bex_attack_invis = "Атаковать только при включенном",
		bex_smart_nullifier = "Умное использование",
		bex_brick_mode = "Режим Brick",
		bex_brick_always = "Всегда",
		bex_brick_wait = "Ждать готовые барьеры",
		bex_brick_active = "Только по активному барьеру",
		bex_use_in_stun = "Использовать в станы",
		bex_satanic_hp = "Если HP меньше чем",
		bex_bloodstone_hp = "Если HP меньше чем",
		bex_soul_ring_hp = "Если HP больше чем",
		bex_refresher_enable = "Использовать Refresher",
		bex_gear_refresher = "Условия Refresher",
		bex_refresher_spells = "Скиллы в КД",
		bex_refresher_enemies = "Мин. врагов",
		bex_refresher_hp = "Если HP меньше чем",
		bex_refresher_min_mana = "Мин. мана",
		bex_tip_refresher = "Жмёт Refresher, когда все отмеченные изученные скиллы находятся в КД",

		bex_break_lotus = "Учитывать Mirror Shield",
		bex_linken = "Сбитие Линки",

		bex_grp_target = "Выбор цели",
		bex_target_style = "Стиль",
		bex_target_style_free = "Свободный",
		bex_target_style_locked = "Фиксация",
		bex_target_mode = "Приоритет",
		bex_target_mode_cursor = "У курсора",
		bex_target_mode_closest = "Ближайший",
		bex_target_mode_lowest = "Мин. HP",
		bex_search_radius = "Радиус поиска",
		bex_target_indicator = "Индикатор цели",
		bex_gear_target_ind = "Индикатор цели",
		bex_target_ind_style = "Стиль",
		bex_target_ind_off = "Отключено",
		bex_target_ind_default = "Стандарт",
		bex_target_ind_beam = "Луч",
		bex_target_ind_effect = "Эффект на цели",
		bex_target_eff_off = "Отключено",
		bex_target_eff_complex = "Сложный прицел",
		bex_target_eff_arrows = "Стрелки",
		bex_target_eff_scope = "Прицел",
		bex_target_eff_dartboard = "Мишень",
		bex_target_eff_ninja = "Ниндзя",
		bex_target_ind_color = "Цвет партикла",
		bex_lethal_ind = "Индикатор летала",
		bex_tip_lethal_ind = "Показывает урон прокаста и метку летала\nнад вражескими героями",
		bex_lethal_color = "Цвет летала",
		bex_warn_color = "Цвет почти-летала",
		bex_lethal_label = "ЛЕТАЛ",
		bex_range_displays = "Радиусы способностей",
		bex_tip_range_displays = "Отображает выбранные радиусы\nспособностей и Blink вокруг Bex",
		bex_range_style = "Стиль радиуса",
		bex_range_color = "Цвет радиуса",
		bex_move_to_cursor = "Перемещение к курсору",
		bex_include_units = "Работает на",
		bex_unsafe_target = "Небезопасный выбор",
		bex_debug = "Логи отладки",

		bex_grp_units = "Контроллер юнитов",
		bex_units_in_combo = "Юниты",
		bex_gear_units_range = "Радиус поиска юнитов",
		bex_units_search_range = "Радиус поиска",
		bex_unit_abilities = "Способности",
		bex_bodyblock = "Блок врагов в комбо",
		bex_gear_bodyblock = "Блок врагов в комбо",
		bex_surround_enemy = "Окружать врага",

		bex_grp_hnr = "Hit & Run",
		bex_hnr_enable = "Включено",
		bex_auto_attack = "Атака в комбо",
		bex_move_style = "Стиль движения",
		bex_move_none = "Не двигаться",
		bex_move_enemy = "К врагу",
		bex_move_cursor = "К курсору",
		bex_no_target_move = "Если нет цели",
		bex_no_target_none = "Стоять",
		bex_no_target_cursor = "К курсору",
		bex_keep_distance = "Дистанция",
		bex_gear_keep_distance = "Дистанция",
		bex_min_move_distance = "Мин. шаг движения",
		bex_kiting = "Кайтинг",

		bex_grp_ind = "Индикаторы способностей и предметов",
		bex_show_ability_ind = "Индикатор способностей",
		bex_show_item_ind = "Индикатор предметов",
		bex_lbl_hotkeys = "Горячие клавиши",
		bex_gear_hotkeys = "Горячие клавиши",
		bex_ind_lmb_toggle = 'ЛКМ по "ВКЛ/ВЫКЛ"',
		bex_ind_mmb_toggle = "СКМ по иконке",

		bex_ind_on = "ВКЛ",
		bex_ind_off = "ВЫКЛ",

		bex_grp_update = "Обновление",
		bex_upd_version = "Текущая версия: v%s",
		bex_upd_auto_check = "Автопроверка при загрузке",
		bex_upd_check = "Проверить обновления",
		bex_upd_apply = "Обновить и перезагрузить",
		bex_upd_whats_new = "Что нового?",
		bex_upd_idle = "Статус: ещё не проверялось",
		bex_upd_checking = "Статус: проверка GitHub...",
		bex_upd_up_to_date = "Статус: используется актуальная версия",
		bex_upd_available = "Статус: доступна новая версия v%s",
		bex_upd_downloading = "Статус: загрузка v%s...",
		bex_upd_error = "Статус: ошибка проверки обновлений",
		bex_upd_write_err = "Статус: не удалось перезаписать Bex.lua",
		bex_upd_panel_close = "Закрыть",
		bex_upd_panel_sub = "Что нового",
		bex_grp_info = "О скрипте",
		bex_info_hero = "Герой: Bex (ID 150)",
		bex_info_author = "Автор: Hanagumori",
		bex_info_source = "Источник: GitHub",

		bex_tip_reflect = "Не останавливает комбо против Blade Mail\nи других эффектов возврата урона",
		bex_tip_cosmic_predict = "Бросает Cosmic Horrors на упреждение\nс учётом полёта (0.75 с) и скорости цели",
		bex_tip_grasp_target = "Союзная цель для Eldritch Grasp\n(врагов притягивает к этому юниту)",
		bex_tip_shriek_turn = "Плавно поворачивает Shriek вслед за целью\nво время применения",
		bex_tip_tendril_enemies = "Минимум врагов в радиусе 800\nдля установки щупальца с Аганимом",
		bex_tip_ult_enemies = "Минимум врагов рядом для Howling Mass\n(достаточно любого из условий: враги или HP)",
		bex_tip_ult_hp = "Нажимает ульту если HP Bex ниже порога\n(достаточно любого из условий: враги или HP)",
		bex_tip_engorge_enemies = "Минимум врагов в радиусе 350\nдля нажатия Engorge во время ульты",
		bex_tip_distance = "Итоговая дистанция от точки блинка до цели\nАТК - дальность атаки",
		bex_tip_hurricane = "Оттолкнуть врага от себя\nили сократить дистанцию для добивания",
		bex_tip_attack_invis = "Не сбивает выбранную невидимость\nавтоатакой",
		bex_tip_smart_nullifier = "Жмёт Nullifier только в сейв-предметы\nи баффы (Glimmer, Ghost, Eul, Aeon)",
		bex_tip_brick_mode = "Всегда использовать, ждать готовый барьер\nили жать только по активному барьеру",
		bex_tip_use_in_stun = "Разрешает жать Orchid и Bloodthorn\nпо цели, уже находящейся в стане",
		bex_tip_break_lotus = "Сбивает Mirror Shield\nвместе с Linken's Sphere",
		bex_tip_linken = "Порядок предметов для сбития защиты,\nможно менять перетаскиванием",
		bex_tip_target_style = "Свободный меняет цель динамически;\nФиксация держит одну цель до смерти или потери",
		bex_tip_target_mode = "Приоритет при выборе новой цели:\nу курсора, ближайший враг или меньше HP",
		bex_tip_move_to_cursor = "Идёт к курсору при зажатом комбо,\nесли цели нет в радиусе",
		bex_tip_include_units = "Считает выбранных юнитов (медведь, клон Арка,\nиллюзия Венги) полноценными целями",
		bex_tip_unsafe_target = "Разрешает выбирать цель даже под защитой\nили в опасной позиции",
		bex_tip_units_in_combo = "Какие типы целей могут атаковать\nподконтрольные юниты в комбо",
		bex_tip_bodyblock = "Ставит подконтрольных юнитов перед целью,\nперекрывая путь отхода",
		bex_tip_surround = "Окружает цель при 4+ подконтрольных юнитах,\nпока она в стане, руте или хексе",
		bex_tip_hnr = "Двигается между автоатаками для погони\nили удержания позиции",
		bex_tip_keep_distance = "Процент от дальности атаки, который герой\nстарается держать до цели",
		bex_tip_min_move_dist = "Не отдаёт приказ на шаг короче\nэтой дистанции, чтобы не дёргаться",
		bex_tip_kiting = "Отходит назад на перезарядке атаки\nвместо сближения с целью",
		bex_tip_ability_ind = "Рисует плашки Вкл/Выкл поверх иконок\nспособностей Bex на HUD",
		bex_tip_item_ind = "Рисует плашки Вкл/Выкл поверх слотов\nинвентаря и нейтрального предмета",
		bex_tip_team_glimmer = "Кидает Glimmer Cape на союзника с низким HP (0% = выкл)",
		bex_tip_team_solar = "Кидает Solar Crest или Pavise на союзника с низким HP (0% = выкл)",
		bex_tip_team_lotus = "Кидает Lotus Orb на союзника в сайленсе, руте или с низким HP",
		bex_tip_team_locket = "Жмёт Holy Locket на союзника или Wand/Stick на себя (0% = выкл)",
		bex_tip_order_normal = "Порядок и включение скиллов вне Howling Mass;\nперетаскивайте иконки для смены приоритета",
		bex_tip_order_ult = "Порядок и включение скиллов во время Howling Mass;\nперетаскивайте иконки для смены приоритета",
	},
})

local UI = localization.WrapLibrary(Menu)
local L = localization.Get

local Config = {
	HERO_NAME = "npc_dota_hero_bex",
	HERO_TAB = "Bex",
	HERO_ID = 150,
	HERO_ATTR = Enum.Attributes.DOTA_ATTRIBUTE_INTELLECT,
	ORDER_PREFIX = "bex",
	LINE_HEIGHT = 80,
	HERO_ICON = "panorama/images/heroes/icons/npc_dota_hero_bex_png.vtex_c",
	HERO_PORTRAIT = "panorama/images/heroes/npc_dota_hero_bex_png.vtex_c",
	CENTER_BLOCK_PATH = {
		"DotaHud", "Hud", "HUDElements", "lower_hud", "center_with_stats", "center_block",
	},
	S = Enum.ModifierState,
	U = Enum.UnitOrder,
	I = Enum.PlayerOrderIssuer,
	ABILITIES = {
		{ id = "bex_cosmic_horrors", enabled = true },
		{ id = "bex_eldritch_grasp", enabled = true },
		{ id = "bex_shriek", enabled = true },
		{ id = "bex_tendril", enabled = true },
		{ id = "bex_howling_mass", enabled = false },
		{ id = "bex_engorge", enabled = true },
	},
	DEFAULT_ITEMS = {
		important = {
			"item_black_king_bar", "item_sheepstick", "item_nullifier", "item_abyssal_blade",
			"item_orchid", "item_bloodthorn", "item_satanic", "item_blink", "item_fallen_sky",
			"item_cyclone", "item_wind_waker",
		},
		semi = {
			"item_bloodstone", "item_rod_of_atos", "item_gungir", "item_heavens_halberd",
			"item_skypiercer", "item_harpoon", "item_veil_of_discord", "item_ethereal_blade",
			"item_dagon", "item_shivas_guard", "item_crellas_crozier",
		},
		other = {
			"item_diffusal_blade", "item_disperser", "item_mjollnir", "item_mask_of_madness",
			"item_armlet", "item_berserkers_sabatons", "item_manta", "item_blade_mail",
			"item_silver_edge", "item_invis_sword", "item_phase_boots", "item_meteor_hammer",
			"item_starforge", "item_blood_grenade", "item_bloodslinger", "item_refresher",
			"item_ghost",
		},
		extra = {
			"item_soul_ring", "item_hurricane_pike", "item_ancient_janggo", "item_boots_of_bearing",
			"item_crimson_guard", "item_pipe", "item_urn_of_shadows", "item_essence_distiller",
			"item_spirit_vessel", "item_solar_crest", "item_mekansm", "item_guardian_greaves",
			"item_force_staff", "item_caduceus", "item_glimmer_cape", "item_lotus_orb",
		},
		neutral = {
			"item_demonicon", "item_minotaur_horn", "item_heavy_blade", "item_crippling_crossbow",
			"item_polliwog_charm", "item_kobold_cup", "item_jidi_pollen_bag", "item_brick",
			"item_ash_legion_shield", "item_idol_of_screeauk", "item_riftshadow_prism",
		},
		breakers = {
			"item_force_staff", "item_caduceus", "item_hurricane_pike", "item_cyclone",
			"item_wind_waker", "item_diffusal_blade", "item_disperser", "item_rod_of_atos",
			"item_gungir", "item_harpoon", "item_heavens_halberd", "item_skypiercer",
			"item_abyssal_blade", "item_orchid", "item_bloodthorn", "item_nullifier",
			"item_ethereal_blade", "item_dagon", "item_brick", "item_sheepstick",
		},
	},
	DEFAULT_OFF = {
		item_black_king_bar = true,
		item_blink = true,
		item_fallen_sky = true,
		item_cyclone = true,
		item_wind_waker = true,
		item_manta = true,
		item_armlet = true,
		item_mask_of_madness = true,
		item_blade_mail = true,
		item_invis_sword = true,
		item_silver_edge = true,
		item_berserkers_sabatons = true,
		item_refresher = true,
		item_ghost = true,
		item_hurricane_pike = true,
		item_force_staff = true,
		item_caduceus = true,
		item_ancient_janggo = true,
		item_urn_of_shadows = true,
		item_spirit_vessel = true,
		item_essence_distiller = true,
		item_ash_legion_shield = true,
		item_idol_of_screeauk = true,
	},
	DEFAULT_BREAKER_OFF = {
		item_heavens_halberd = true,
		item_cyclone = true,
		item_wind_waker = true,
		item_orchid = true,
		item_nullifier = true,
		item_sheepstick = true,
		item_bloodthorn = true,
		item_abyssal_blade = true,
		item_harpoon = true,
		item_skypiercer = true,
		item_brick = true,
	},
	UNIT_ABILITIES = {
		{ id = "big_thunder_lizard_frenzy", tex = "big_thunder_lizard_frenzy" },
		{ id = "big_thunder_lizard_slam", tex = "big_thunder_lizard_slam" },
		{ id = "black_dragon_fireball", tex = "black_dragon_fireball" },
		{ id = "centaur_khan_war_stomp", tex = "centaur_khan_war_stomp" },
		{ id = "dark_troll_warlord_ensnare", tex = "dark_troll_warlord_ensnare" },
		{ id = "dark_troll_warlord_raise_dead", tex = "dark_troll_warlord_raise_dead" },
		{ id = "eimermole_miners_slam", tex = "eimermole_miners_slam" },
		{ id = "enraged_wildkin_hurricane", tex = "enraged_wildkin_hurricane" },
		{ id = "enraged_wildkin_tornado", tex = "enraged_wildkin_tornado" },
		{ id = "fel_beast_haunt", tex = "fel_beast_haunt" },
		{ id = "forest_troll_high_priest_heal", tex = "forest_troll_high_priest_heal" },
		{ id = "frogmen_arm_of_the_deep", tex = "frogmen_arm_of_the_deep" },
		{ id = "frogmen_congregation_of_the_deep", tex = "frogmen_congregation_of_the_deep" },
		{ id = "frogmen_tendrils_of_the_deep", tex = "frogmen_tendrils_of_the_deep" },
		{ id = "frogmen_water_bubble_large", tex = "frogmen_water_bubble_large" },
		{ id = "frogmen_water_bubble_medium", tex = "frogmen_water_bubble_medium" },
		{ id = "frogmen_water_bubble_small", tex = "frogmen_water_bubble_small" },
		{ id = "giant_wolf_intimidate", tex = "giant_wolf_intimidate" },
		{ id = "harpy_storm_chain_lightning", tex = "harpy_storm_chain_lightning" },
		{ id = "ice_shaman_incendiary_bomb", tex = "ice_shaman_incendiary_bomb" },
		{ id = "kobold_disarm", tex = "kobold_disarm" },
		{ id = "lycan_summon_wolves_hightail", tex = "lycan_summon_wolves_hightail" },
		{ id = "mud_golem_hurl_big_boulder", tex = "mud_golem_hurl_boulder" },
		{ id = "mud_golem_hurl_boulder", tex = "mud_golem_hurl_boulder" },
		{ id = "ogre_bruiser_ogre_smash", tex = "ogre_bruiser_ogre_smash" },
		{ id = "ogre_magi_frost_armor", tex = "ogre_magi_frost_armor" },
		{ id = "ogre_seal_flop", tex = "ogre_seal_flop" },
		{ id = "polar_furbolg_ursa_warrior_thunder_clap", tex = "polar_furbolg_ursa_warrior_thunder_clap" },
		{ id = "radigull_eggstremism", tex = "radigull_eggstremism" },
		{ id = "satyr_hellcaller_shockwave", tex = "satyr_hellcaller_shockwave" },
		{ id = "satyr_soulstealer_mana_burn", tex = "satyr_soulstealer_mana_burn" },
		{ id = "satyr_trickster_purge", tex = "satyr_trickster_purge" },
		{ id = "spawnlord_master_stomp", tex = "spawnlord_master_stomp" },
		{ id = "warpine_raider_seed_shot", tex = "odobenus_frostmage_snowball_shot" },
	},
	TOMBSTONE_NAMES = {
		npc_dota_unit_tombstone1 = true,
		npc_dota_unit_tombstone2 = true,
		npc_dota_unit_tombstone3 = true,
		npc_dota_unit_tombstone4 = true,
	},
	IMMOBILE_STATES = {
		Enum.ModifierState.MODIFIER_STATE_STUNNED,
		Enum.ModifierState.MODIFIER_STATE_ROOTED,
		Enum.ModifierState.MODIFIER_STATE_FROZEN,
	},
	HARD_DISABLE_STATES = {
		Enum.ModifierState.MODIFIER_STATE_STUNNED,
		Enum.ModifierState.MODIFIER_STATE_HEXED,
		Enum.ModifierState.MODIFIER_STATE_FROZEN,
	},
	SAVE_MODIFIERS = {
		"modifier_item_glimmer_cape_fade",
		"modifier_ghost_state",
		"modifier_item_ethereal_blade_ethereal",
		"modifier_eul_cyclone",
		"modifier_wind_waker",
		"modifier_item_aeon_disk_buff",
		"modifier_necrolyte_sadist_active",
		"modifier_necrolyte_ghost_shroud_active",
		"modifier_necrophos_death_seeker_ethereal",
		"modifier_pugna_decrepify",
		"modifier_windrunner_windrun",
		"modifier_ember_spirit_flame_guard",
		"modifier_item_solar_crest_armor_addition",
		"modifier_item_pavise_shield",
	},
	REFLECT_MODIFIERS = {
		"modifier_item_lotus_orb_active",
		"modifier_antimage_counterspell",
		"modifier_item_mirror_shield",
		"modifier_spirit_breaker_planar_pocket",
	},
	DAMAGE_RETURN_MODIFIERS = {
		"modifier_item_blade_mail_reflect",
		"modifier_nyx_assassin_spiked_carapace",
	},
	ETHEREAL_MODIFIERS = {
		"modifier_ghost_state",
		"modifier_item_ethereal_blade_ethereal",
		"modifier_necrolyte_ghost_shroud_active",
		"modifier_necrolyte_sadist_active",
		"modifier_necrophos_death_seeker_ethereal",
		"modifier_pugna_decrepify",
		"modifier_muerta_pierce_the_veil_buff",
		"modifier_item_book_of_shadows_buff",
	},
	BARRIER_MODIFIERS = {
		"modifier_item_pipe_barrier",
		"modifier_item_crimson_guard_extra",
		"modifier_item_pavise_shield",
		"modifier_item_solar_crest_armor_addition",
		"modifier_abaddon_aphotic_shield",
		"modifier_item_eternal_shroud_barrier",
		"modifier_item_glimmer_cape_barrier",
	},
	MODIFIER_CATEGORIES = {
		modifier_invoker_tornado = "tornado",
		modifier_eul_cyclone = "tornado",
		modifier_wind_waker = "tornado",
		modifier_brewmaster_storm_cyclone = "tornado",
		modifier_cyclone = "tornado",
		modifier_rooted = "root",
		modifier_rooted_undispellable = "root",
		modifier_rod_of_atos_debuff = "root",
		modifier_gungnir_debuff = "root",
		modifier_bex_cosmic_horrors_rooted = "root",
		modifier_sheepstick_debuff = "hex",
		modifier_lion_voodoo = "hex",
		modifier_shadow_shaman_voodoo = "hex",
		modifier_hexxed = "hex",
		modifier_ghost_state = "ghost",
		modifier_item_ethereal_blade_ethereal = "ghost",
		modifier_necrolyte_ghost_shroud_active = "ghost",
		modifier_necrophos_death_seeker_ethereal = "ghost",
		modifier_pugna_decrepify = "ghost",
		modifier_muerta_pierce_the_veil_buff = "ghost",
		modifier_bex_madness_debuff = "silence",
		modifier_bex_engorge_victim = "astral",
		modifier_item_outworld_staff = "astral",
	},
	BREAKER_SPEC = {
		item_diffusal_blade = { pierce = false, mode = "target" },
		item_disperser = { pierce = false, mode = "target" },
		item_hurricane_pike = { pierce = false, mode = "target" },
		item_force_staff = { pierce = false, mode = "target" },
		item_caduceus = { pierce = false, mode = "target" },
		item_rod_of_atos = { pierce = false, mode = "target" },
		item_gungir = { pierce = false, mode = "position" },
		item_dagon = { pierce = false, mode = "target" },
		item_ethereal_blade = { pierce = false, mode = "target" },
		item_harpoon = { pierce = false, mode = "target" },
		item_heavens_halberd = { pierce = false, mode = "target" },
		item_skypiercer = { pierce = false, mode = "target" },
		item_brick = { pierce = false, mode = "target" },
		item_cyclone = { pierce = false, mode = "target" },
		item_wind_waker = { pierce = false, mode = "target" },
		item_orchid = { pierce = false, mode = "target" },
		item_nullifier = { pierce = true, mode = "target" },
		item_sheepstick = { pierce = false, mode = "target" },
		item_bloodthorn = { pierce = false, mode = "target" },
		item_abyssal_blade = { pierce = true, mode = "target" },
	},
	INVIS_MODS = {
		"modifier_item_silver_edge_windwalk",
		"modifier_item_invisibility_edge_windwalk",
		"modifier_bounty_hunter_wind_walk",
	},
	COMBO_LINE_PATHS = {
		[1] = "materials/ensage_ui/particles/target.vpcf",
		[2] = "particles/stranger_move/stranger_move.vpcf",
	},
	TARGET_MARK_PATHS = {
		[1] = "particles/particle_get_target/particle_get_target.vpcf",
		[2] = "particles/particle_get_target/particle_get_target_2.vpcf",
		[3] = "particles/particle_get_target/particle_get_target_3.vpcf",
		[4] = "particles/particle_get_target/particle_get_target_5.vpcf",
		[5] = "particles/particle_get_target/particle_get_target_6.vpcf",
	},
	RADIUS_STYLES = {
		{ name = "Dota", path = "materials/ui_mouseactions/range_display.vpcf", add = 0 },
		{ name = "Solid Glow", path = "materials/radius_particle/glow_solid.vpcf", add = 0 },
		{ name = "Solid", path = "materials/radius_particle/solid.vpcf", add = 0 },
		{ name = "Dotted", path = "materials/radius_particle/dotted_finish.vpcf", add = 0 },
		{ name = "Fade", path = "materials/radius_particle/fade_finish.vpcf", add = -12 },
		{ name = "Fade Dynamic", path = "materials/radius_particle/fade_dynamic.vpcf", add = 0 },
		{ name = "Dust", path = "materials/radius_particle/dust.vpcf", add = 0 },
		{ name = "Fog", path = "materials/radius_particle/fog.vpcf", add = 0 },
		{ name = "Pulse", path = "particles/new_particle_radius/new_particle_radius_1.vpcf", add = 0 },
		{ name = "Waves", path = "particles/new_particle_radius/new_particle_radius_2.vpcf", add = 0 },
		{ name = "Link", path = "particles/new_particle_radius/new_particle_radius_3.vpcf", add = 0 },
		{ name = "Infinity", path = "particles/new_particle_radius/new_particle_radius_4.vpcf", add = 0 },
		{ name = "Rounded", path = "particles/new_particle_radius/new_particle_radius_5.vpcf", add = 0 },
		{ name = "Slide", path = "particles/new_particle_radius/new_particle_radius_6.vpcf", add = 0 },
		{ name = "Flashlight", path = "particles/new_particle_radius/28.vpcf", add = 0 },
		{ name = "Searching", path = "particles/new_particle_radius/29.vpcf", add = 0 },
		{ name = "Illuminate", path = "particles/new_particle_radius/31.vpcf", add = 0 },
		{ name = "Scene", path = "particles/new_particle_radius/32.vpcf", add = 0 },
		{ name = "Portal", path = "particles/new_particle_radius/33.vpcf", add = 0 },
	},
	FALLBACK_CHANGELOG = [[
ver: 1.6.0
ru: Модульная архитектура скрипта (Config, Core, CastGuard, Target, Items, Units, Orbwalker, Visuals, PanoramaInd, Hero, Updater)
ru: Нативные Panorama-индикаторы ВКЛ/ВЫКЛ с автообновлением по событиям и Render-фоллбэком
ru: Улучшенный Hit & Run с динамическим расчётом окна атаки и мгновенным сбросом по OnUnitAnimationEnd
ru: Поддержка Tombstone бункера, яйца Phoenix, Planar Pocket, _custom модификаторов и кластерный AoE-солвер для Cosmic Horrors, Tendril, Meteor Hammer и Starforge
ru: Добавлены индикатор летального урона и отображение радиусов (Blink, Shriek, Cosmic Horrors, Howling Mass) с выбором стиля
en: Modular script architecture (Config, Core, CastGuard, Target, Items, Units, Orbwalker, Visuals, PanoramaInd, Hero, Updater)
en: Native Panorama ON/OFF HUD badges with event-driven updates and Render fallback
en: Upgraded Hit & Run with dynamic attack timing and instant reset on OnUnitAnimationEnd
en: Added Tombstone bunker swap, Phoenix egg targeting, Planar Pocket handling, _custom modifier resolver, and shared cluster AoE solver for Cosmic Horrors, Tendril, Meteor Hammer, and Starforge
en: Added lethal combo damage indicator and range circles (Blink, Shriek, Cosmic Horrors, Howling Mass) with style picker
]],
}

function Config.ability_icon(name)
	return "panorama/images/spellicons/" .. name .. "_png.vtex_c"
end

function Config.item_icon(name)
	return "~/items_square/" .. name:gsub("^item_", "") .. "_png.png"
end

function Config.ability_rows(list)
	local out = {}
	for i = 1, #list do
		local a = list[i]
		out[i] = { a.id, Config.ability_icon(a.id), a.enabled }
	end
	return out
end

function Config.item_rows(names, off_map)
	local out = {}
	for i = 1, #names do
		local n = names[i]
		out[i] = { n, Config.item_icon(n), not (off_map and off_map[n]) }
	end
	return out
end

local ui = {
	_item_owner = {},
	_spell_ids = {},
	_lockable = {},
	_indicator_hits = {},
	_bind_island_visible = nil,
}

;(function()
	local hero_tab = UI.Find("Heroes", "Hero List", Config.HERO_TAB)
	if not hero_tab then
		hero_tab = UI.Create("Heroes", "Hero List", Config.HERO_TAB)
	end
	hero_tab:Image(Config.HERO_ICON)
	hero_tab:LinkHero(Engine.GetHeroIDByName(Config.HERO_NAME) or Config.HERO_ID, Config.HERO_ATTR)

	local main_tab = hero_tab:Create(L("bex_tab_main"))
	main_tab:Icon("\u{f013}")
	local left = main_tab:Create("bex_grp_hero", Enum.GroupSide.Left)
	local right = main_tab:Create("bex_grp_items", Enum.GroupSide.Right)

	local extra_tab = hero_tab:Create(L("bex_tab_extra"))
	extra_tab:Icon("\u{f1de}")
	local target_grp = extra_tab:Create("bex_grp_target", Enum.GroupSide.Left)
	local units_grp = extra_tab:Create("bex_grp_units", Enum.GroupSide.Left)
	local hnr_grp = extra_tab:Create("bex_grp_hnr", Enum.GroupSide.Right)
	local ind_grp = extra_tab:Create("bex_grp_ind", Enum.GroupSide.Right)

	ui.tab = hero_tab
	ui.main_tab = main_tab
	ui.extra_tab = extra_tab

	ui.enabled = left:Switch("bex_enable", true, "\u{f00c}")
	local g_enable = ui.enabled:Gear("bex_gear_enable")
	ui.combo_in_reflect = g_enable:Switch("bex_combo_in_reflect", false, "\u{f7a9}")
	ui.combo_in_reflect:ToolTip("bex_tip_reflect")
	ui.debug = g_enable:Switch("bex_debug", false, "\u{f188}")
	ui.combo_key = left:Bind("bex_combo_key", Enum.ButtonCode.BUTTON_CODE_INVALID, "\u{e1c1}")
	ui.combo_key:ShowInBindIsland(false)

	for i = 1, #Config.ABILITIES do
		ui._spell_ids[Config.ABILITIES[i].id] = true
	end
	ui.abilities = left:MultiSelect("bex_abilities", Config.ability_rows(Config.ABILITIES), true)
	ui.abilities:Icon("\u{f890}")
	ui.abilities:DragAllowed(true)
	ui.abilities:ToolTip("bex_tip_order_normal")

	local lbl_normal = left:Label("bex_order_normal", "\u{f890}")
	local g_normal = lbl_normal:Gear("bex_order_normal", "\u{f0c9}", false)

	ui.cosmic_predict = g_normal:Switch("bex_cosmic_predict", true, "\u{f05b}")
	ui.cosmic_predict:ToolTip("bex_tip_cosmic_predict")
	ui.cosmic_predict:Image(Config.ability_icon("bex_cosmic_horrors"))
	ui.grasp_target = g_normal:Combo("bex_grasp_target", {
		"bex_grasp_nearest_unit",
		"bex_grasp_self",
		"bex_grasp_nearest_ally",
		"bex_grasp_closest_to_target",
	}, 0)
	ui.grasp_target:ToolTip("bex_tip_grasp_target")
	ui.grasp_target:Image(Config.ability_icon("bex_eldritch_grasp"))
	ui.shriek_turn = g_normal:Switch("bex_shriek_turn", true, "\u{f01e}")
	ui.shriek_turn:ToolTip("bex_tip_shriek_turn")
	ui.shriek_turn:Image(Config.ability_icon("bex_shriek"))
	ui.shriek_stop = g_normal:Switch("bex_shriek_stop", false, "\u{f28d}")
	ui.shriek_stop:ToolTip("bex_shriek_stop_tip")
	ui.shriek_stop:Image(Config.ability_icon("bex_shriek"))
	ui.tendril_enemies = g_normal:Slider("bex_tendril_enemies", 1, 5, 1, "%d")
	ui.tendril_enemies:ToolTip("bex_tip_tendril_enemies")
	ui.tendril_enemies:Image(Config.ability_icon("bex_tendril"))
	ui.ult_enemies = g_normal:Slider("bex_ult_enemies", 1, 5, 2, "%d")
	ui.ult_enemies:ToolTip("bex_tip_ult_enemies")
	ui.ult_enemies:Image(Config.ability_icon("bex_howling_mass"))
	ui.ult_hp = g_normal:Slider("bex_ult_hp", 10, 100, 85, "%d%%")
	ui.ult_hp:ToolTip("bex_tip_ult_hp")
	ui.ult_hp:Image(Config.ability_icon("bex_howling_mass"))

	local lbl_ult = left:Label("bex_order_ult", "\u{f890}")
	lbl_ult:Image(Config.ability_icon("bex_howling_mass"))
	local g_ult = lbl_ult:Gear("bex_order_ult", "\u{f0c9}", false)
	ui.order_ult = g_ult:MultiSelect("bex_ult_spell_order", {
		{ "bex_engorge", Config.ability_icon("bex_engorge"), true },
		{ "bex_tendril", Config.ability_icon("bex_tendril"), true },
		{ "bex_eldritch_grasp", Config.ability_icon("bex_eldritch_grasp"), true },
		{ "bex_cosmic_horrors", Config.ability_icon("bex_cosmic_horrors"), true },
		{ "bex_shriek", Config.ability_icon("bex_shriek"), true },
	}, true)
	ui.order_ult:ToolTip("bex_tip_order_ult")
	ui.order_ult:Icon("\u{f890}")
	ui.order_ult:DragAllowed(true)

	ui.engorge_enemies = g_ult:Slider("bex_engorge_enemies", 1, 5, 1, "%d")
	ui.engorge_enemies:ToolTip("bex_tip_engorge_enemies")
	ui.engorge_enemies:Image(Config.ability_icon("bex_engorge"))
	ui.ult_cosmic_predict = g_ult:Switch("bex_cosmic_predict", true, "\u{f05b}")
	ui.ult_cosmic_predict:ToolTip("bex_tip_cosmic_predict")
	ui.ult_cosmic_predict:Image(Config.ability_icon("bex_cosmic_horrors"))
	ui.ult_grasp_target = g_ult:Combo("bex_grasp_target", {
		"bex_grasp_nearest_unit",
		"bex_grasp_self",
		"bex_grasp_nearest_ally",
		"bex_grasp_closest_to_target",
	}, 0)
	ui.ult_grasp_target:ToolTip("bex_tip_grasp_target")
	ui.ult_grasp_target:Image(Config.ability_icon("bex_eldritch_grasp"))
	ui.ult_tendril_enemies = g_ult:Slider("bex_tendril_enemies", 1, 5, 1, "%d")
	ui.ult_tendril_enemies:ToolTip("bex_tip_tendril_enemies")
	ui.ult_tendril_enemies:Image(Config.ability_icon("bex_tendril"))

	local lbl_usage = right:Label("bex_lbl_usage", "\u{e196}")
	local g_usage = lbl_usage:Gear("bex_gear_usage", "\u{f0c9}", false)
	ui.items_important = g_usage:MultiSelect("bex_items_important", Config.item_rows(Config.DEFAULT_ITEMS.important, Config.DEFAULT_OFF), true)
	ui.items_semi = g_usage:MultiSelect("bex_items_semi", Config.item_rows(Config.DEFAULT_ITEMS.semi, Config.DEFAULT_OFF), true)
	ui.items_other = g_usage:MultiSelect("bex_items_other", Config.item_rows(Config.DEFAULT_ITEMS.other, Config.DEFAULT_OFF), true)
	ui.items_extra = g_usage:MultiSelect("bex_items_extra", Config.item_rows(Config.DEFAULT_ITEMS.extra, Config.DEFAULT_OFF), true)
	ui.items_neutral = g_usage:MultiSelect("bex_items_neutral", Config.item_rows(Config.DEFAULT_ITEMS.neutral, Config.DEFAULT_OFF), true)
	ui.distance_from_target = g_usage:Slider("bex_distance_from_target", -99, 1500, -50, function(value)
		local ru = localization.GetLanguage() == "ru"
		if value <= 0 then
			return (ru and "АТК " or "ATK ") .. tostring(value + 100) .. "%%"
		elseif value <= 300 then
			return (ru and "АТК 100%% + " or "ATK 100%% + ") .. tostring(value)
		end
		return tostring(value - 300)
	end)
	ui.distance_from_target:ToolTip("bex_tip_distance")
	ui.distance_from_target:Image(Config.item_icon("item_blink"))
	ui.hurricane_mode = g_usage:Combo("bex_hurricane_mode", {
		"bex_hurricane_push",
		"bex_hurricane_chase",
	}, 0)
	ui.hurricane_mode:ToolTip("bex_tip_hurricane")
	ui.hurricane_mode:Image(Config.item_icon("item_hurricane_pike"))

	local function register_owner(widget, names)
		for i = 1, #names do
			ui._item_owner[names[i]] = widget
		end
	end
	register_owner(ui.items_important, Config.DEFAULT_ITEMS.important)
	register_owner(ui.items_semi, Config.DEFAULT_ITEMS.semi)
	register_owner(ui.items_other, Config.DEFAULT_ITEMS.other)
	register_owner(ui.items_extra, Config.DEFAULT_ITEMS.extra)
	register_owner(ui.items_neutral, Config.DEFAULT_ITEMS.neutral)

	local function nearby_fmt()
		return localization.GetLanguage() == "ru" and "%d рядом" or "%d nearby"
	end
	local lbl_team = right:Label("bex_lbl_team", "\u{e05c}")
	local g_team = lbl_team:Gear("bex_gear_team", "\u{f0c9}", false)
	ui.team_greaves = g_team:Slider("bex_team_greaves", 1, 5, 3, nearby_fmt)
	ui.team_bearing = g_team:Slider("bex_team_bearing", 1, 5, 3, nearby_fmt)
	ui.team_pipe = g_team:Slider("bex_team_pipe", 1, 5, 3, nearby_fmt)
	ui.team_crimson = g_team:Slider("bex_team_crimson", 1, 5, 3, nearby_fmt)
	ui.team_shivas = g_team:Slider("bex_team_shivas", 1, 5, 2, nearby_fmt)
	ui.team_glimmer_hp = g_team:Slider("bex_team_glimmer_hp", 0, 100, 40, "%d%%")
	ui.team_solar_hp = g_team:Slider("bex_team_solar_hp", 0, 100, 55, "%d%%")
	ui.team_lotus = g_team:Switch("bex_team_lotus", true, "\u{f0e2}")
	ui.team_locket_hp = g_team:Slider("bex_team_locket_hp", 0, 100, 45, "%d%%")
	ui.team_greaves:Image(Config.item_icon("item_guardian_greaves"))
	ui.team_bearing:Image(Config.item_icon("item_boots_of_bearing"))
	ui.team_pipe:Image(Config.item_icon("item_pipe"))
	ui.team_crimson:Image(Config.item_icon("item_crimson_guard"))
	ui.team_shivas:Image(Config.item_icon("item_shivas_guard"))
	ui.team_glimmer_hp:Image(Config.item_icon("item_glimmer_cape"))
	ui.team_glimmer_hp:ToolTip("bex_tip_team_glimmer")
	ui.team_solar_hp:Image(Config.item_icon("item_solar_crest"))
	ui.team_solar_hp:ToolTip("bex_tip_team_solar")
	ui.team_lotus:Image(Config.item_icon("item_lotus_orb"))
	ui.team_lotus:ToolTip("bex_tip_team_lotus")
	ui.team_locket_hp:Image(Config.item_icon("item_holy_locket"))
	ui.team_locket_hp:ToolTip("bex_tip_team_locket")

	local lbl_cond = right:Label("bex_lbl_cond", "\u{f1de}")
	local g_cond = lbl_cond:Gear("bex_gear_cond", "\u{f0c9}", false)
	ui.attack_invis = g_cond:MultiSelect("bex_attack_invis", {
		{ "modifier_item_silver_edge_windwalk", Config.item_icon("item_silver_edge"), true },
		{ "modifier_item_invisibility_edge_windwalk", Config.item_icon("item_invis_sword"), false },
		{ "modifier_bounty_hunter_wind_walk", Config.ability_icon("bounty_hunter_wind_walk_ally"), true },
		{ "all_invis", Config.ability_icon("rune_invis"), false },
	}, true)
	ui.attack_invis:ToolTip("bex_tip_attack_invis")
	ui.attack_invis:Icon("\u{e41b}")
	ui.smart_nullifier = g_cond:Switch("bex_smart_nullifier", true, "\u{f00c}")
	ui.smart_nullifier:ToolTip("bex_tip_smart_nullifier")
	ui.smart_nullifier:Image(Config.item_icon("item_nullifier"))
	ui.brick_mode = g_cond:Combo("bex_brick_mode", {
		"bex_brick_always",
		"bex_brick_wait",
		"bex_brick_active",
	}, 1)
	ui.brick_mode:ToolTip("bex_tip_brick_mode")
	ui.brick_mode:Image(Config.item_icon("item_brick"))
	ui.use_in_stun = g_cond:MultiSelect("bex_use_in_stun", {
		{ "item_bloodthorn", Config.item_icon("item_bloodthorn"), true },
		{ "item_orchid", Config.item_icon("item_orchid"), false },
	}, false)
	ui.use_in_stun:ToolTip("bex_tip_use_in_stun")
	ui.use_in_stun:Icon("\u{e3a5}")
	ui.satanic_hp = g_cond:Slider("bex_satanic_hp", 5, 100, 25, "%d%%")
	ui.satanic_hp:Image(Config.item_icon("item_satanic"))
	ui.bloodstone_hp = g_cond:Slider("bex_bloodstone_hp", 5, 100, 25, "%d%%")
	ui.bloodstone_hp:Image(Config.item_icon("item_bloodstone"))
	ui.soul_ring_hp = g_cond:Slider("bex_soul_ring_hp", 5, 100, 30, "%d%%")
	ui.soul_ring_hp:Image(Config.item_icon("item_soul_ring"))

	ui.linken = right:MultiSelect("bex_linken", Config.item_rows(Config.DEFAULT_ITEMS.breakers, Config.DEFAULT_BREAKER_OFF), false)
	ui.linken:Image(Config.item_icon("item_sphere"))
	ui.linken:ToolTip("bex_tip_linken")
	ui.linken:DragAllowed(true)

	ui.break_lotus = right:Switch("bex_break_lotus", true, "\u{f0e2}")
	ui.break_lotus:Image(Config.item_icon("item_mirror_shield"))
	ui.break_lotus:ToolTip("bex_tip_break_lotus")

	ui.refresher_enable = right:Switch("bex_refresher_enable", false)
	ui.refresher_enable:Image(Config.item_icon("item_refresher"))
	ui.refresher_enable:ToolTip("bex_tip_refresher")
	local g_refresher = ui.refresher_enable:Gear("bex_gear_refresher")
	ui.refresher_spells = g_refresher:MultiSelect("bex_refresher_spells", {
		{ "bex_howling_mass", Config.ability_icon("bex_howling_mass"), true },
		{ "bex_cosmic_horrors", Config.ability_icon("bex_cosmic_horrors"), true },
		{ "bex_eldritch_grasp", Config.ability_icon("bex_eldritch_grasp"), false },
		{ "bex_shriek", Config.ability_icon("bex_shriek"), false },
	}, true)
	ui.refresher_spells:Icon("\u{f890}")
	ui.refresher_enemies = g_refresher:Slider("bex_refresher_enemies", 1, 5, 1, "%d")
	ui.refresher_enemies:Icon("\u{f0c0}")
	ui.refresher_hp = g_refresher:Slider("bex_refresher_hp", 0, 100, 100, "%d%%")
	ui.refresher_hp:Icon("\u{f004}")
	ui.refresher_min_mana = g_refresher:Slider("bex_refresher_min_mana", 0, 100, 25, "%d%%")
	ui.refresher_min_mana:Icon("\u{f043}")

	ui.target_style = target_grp:Combo("bex_target_style", {
		"bex_target_style_free",
		"bex_target_style_locked",
	}, 1)
	ui.target_style:ToolTip("bex_tip_target_style")
	ui.target_style:Icon("\u{f05b}")
	ui.target_mode = target_grp:Combo("bex_target_mode", {
		"bex_target_mode_cursor",
		"bex_target_mode_closest",
		"bex_target_mode_lowest",
	}, 0)
	ui.target_mode:ToolTip("bex_tip_target_mode")
	ui.target_mode:Icon("\u{e4bd}")
	ui.search_radius = target_grp:Slider("bex_search_radius", 400, 2200, 900, "%d")
	ui.search_radius:Icon("\u{e024}")
	ui.target_indicator = target_grp:Switch("bex_target_indicator", true, "\u{f649}")
	local g_target_ind = ui.target_indicator:Gear("bex_gear_target_ind")
	ui.target_ind_style = g_target_ind:Combo("bex_target_ind_style", {
		"bex_target_ind_off",
		"bex_target_ind_default",
		"bex_target_ind_beam",
	}, 2)
	ui.target_ind_style:Icon("\u{f05b}")
	ui.target_ind_effect = g_target_ind:Combo("bex_target_ind_effect", {
		"bex_target_eff_off",
		"bex_target_eff_complex",
		"bex_target_eff_arrows",
		"bex_target_eff_scope",
		"bex_target_eff_dartboard",
		"bex_target_eff_ninja",
	}, 3)
	ui.target_ind_effect:Icon("\u{f05b}")
	ui.target_ind_color = g_target_ind:ColorPicker("bex_target_ind_color", Color(200, 108, 72, 255), "\u{f53f}")
	ui.lethal_ind = g_target_ind:Switch("bex_lethal_ind", false, "\u{f714}")
	ui.lethal_ind:ToolTip("bex_tip_lethal_ind")
	ui.lethal_color = g_target_ind:ColorPicker("bex_lethal_color", Color(235, 76, 76, 255), "\u{f53f}")
	ui.warn_color = g_target_ind:ColorPicker("bex_warn_color", Color(255, 195, 70, 255), "\u{f53f}")

	local style_names = {}
	for i = 1, #Config.RADIUS_STYLES do
		style_names[i] = Config.RADIUS_STYLES[i].name
	end
	ui.range_displays = g_target_ind:MultiCombo("bex_range_displays", {
		"Blink", "Shriek", "Cosmic Horrors", "Howling Mass",
	}, {})
	ui.range_displays:ToolTip("bex_tip_range_displays")
	ui.range_displays:Icon("\u{e105}")
	ui.range_style = g_target_ind:Combo("bex_range_style", style_names, 0)
	ui.range_style:Icon("\u{e105}")
	ui.range_color = g_target_ind:ColorPicker("bex_range_color", Color(216, 152, 152, 200), "\u{f53f}")

	ui.move_to_cursor = target_grp:Switch("bex_move_to_cursor", true, "\u{f245}")
	ui.move_to_cursor:ToolTip("bex_tip_move_to_cursor")
	ui.include_units = target_grp:MultiSelect("bex_include_units", {
		{ "lone_druid_spirit_bear", Config.ability_icon("lone_druid_spirit_bear"), true },
		{ "arc_warden_tempest_double", Config.ability_icon("arc_warden_tempest_double"), true },
		{ "vengefulspirit_command_aura", Config.ability_icon("vengefulspirit_command_aura"), true },
	}, false)
	ui.include_units:ToolTip("bex_tip_include_units")
	ui.include_units:Icon("\u{f509}")
	ui.unsafe_target = target_grp:Switch("bex_unsafe_target", true, "\u{f188}")
	ui.unsafe_target:ToolTip("bex_tip_unsafe_target")
	ui.unsafe_target:Unsafe(true)

	ui.units_in_combo = units_grp:MultiCombo("bex_units_in_combo", {
		"Heroes", "Illusions", "Creeps",
	}, { "Heroes", "Illusions", "Creeps" })
	ui.units_in_combo:ToolTip("bex_tip_units_in_combo")
	ui.units_in_combo:Icon("\u{f0c0}")
	local g_units_range = ui.units_in_combo:Gear("bex_gear_units_range")
	ui.units_search_range = g_units_range:Slider("bex_units_search_range", 100, 3000, 1500, "%d")
	ui.units_search_range:Icon("\u{e024}")

	local unit_ab_rows = {}
	for i = 1, #Config.UNIT_ABILITIES do
		local entry = Config.UNIT_ABILITIES[i]
		unit_ab_rows[i] = { entry.id, Config.ability_icon(entry.tex), true }
	end
	ui.unit_abilities = units_grp:MultiSelect("bex_unit_abilities", unit_ab_rows, false)
	ui.unit_abilities:Icon("\u{f890}")

	ui.bodyblock = units_grp:Switch("bex_bodyblock", true, "\u{e553}")
	ui.bodyblock:ToolTip("bex_tip_bodyblock")
	local g_bodyblock = ui.bodyblock:Gear("bex_gear_bodyblock")
	ui.surround_enemy = g_bodyblock:Switch("bex_surround_enemy", false, "\u{e595}")
	ui.surround_enemy:ToolTip("bex_tip_surround")

	ui.hit_and_run = hnr_grp:Switch("bex_hnr_enable", true, "\u{f554}")
	ui.hit_and_run:ToolTip("bex_tip_hnr")
	ui.auto_attack = hnr_grp:Switch("bex_auto_attack", true, "\u{f71c}")
	ui.move_style = hnr_grp:Combo("bex_move_style", {
		"bex_move_none",
		"bex_move_enemy",
		"bex_move_cursor",
	}, 1)
	ui.move_style:Icon("\u{f554}")
	ui.no_target_move = hnr_grp:Combo("bex_no_target_move", {
		"bex_no_target_none",
		"bex_no_target_cursor",
	}, 1)
	ui.no_target_move:Icon("\u{e19c}")
	ui.keep_distance = hnr_grp:Slider("bex_keep_distance", 0, 100, 95, "%d%%")
	ui.keep_distance:ToolTip("bex_tip_keep_distance")
	ui.keep_distance:Icon("\u{e4ba}")
	local g_keep_dist = ui.keep_distance:Gear("bex_gear_keep_distance")
	ui.min_move_distance = g_keep_dist:Slider("bex_min_move_distance", 0, 150, 25, "%d")
	ui.min_move_distance:ToolTip("bex_tip_min_move_dist")
	ui.min_move_distance:Icon("\u{e4ba}")
	ui.kiting = hnr_grp:Switch("bex_kiting", false, "\u{e551}")
	ui.kiting:ToolTip("bex_tip_kiting")

	ui.show_ability_ind = ind_grp:Switch("bex_show_ability_ind", true, "\u{f890}")
	ui.show_ability_ind:ToolTip("bex_tip_ability_ind")
	ui.show_item_ind = ind_grp:Switch("bex_show_item_ind", true, "\u{f71c}")
	ui.show_item_ind:ToolTip("bex_tip_item_ind")
	local lbl_hotkeys = ind_grp:Label("bex_lbl_hotkeys", "\u{e1c0}")
	local g_hotkeys = lbl_hotkeys:Gear("bex_gear_hotkeys", "\u{f0c9}", false)
	ui.ind_lmb_toggle = g_hotkeys:Switch("bex_ind_lmb_toggle", true, "\u{f8cc}")
	ui.ind_mmb_toggle = g_hotkeys:Switch("bex_ind_mmb_toggle", true, "\u{f8cd}")

	local update_tab = hero_tab:Create(L("bex_tab_update"))
	update_tab:Icon("\u{f021}")
	local upd_grp = update_tab:Create("bex_grp_update", Enum.GroupSide.Left)
	local info_grp = update_tab:Create("bex_grp_info", Enum.GroupSide.Right)
	ui.update_tab = update_tab
	ui.upd_version_lbl = upd_grp:Label("bex_upd_version", "\u{f05a}")
	ui.upd_version_lbl:ForceLocalization(string.format(L("bex_upd_version"), SCRIPT_VERSION))
	ui.upd_status_lbl = upd_grp:Label("bex_upd_idle", "\u{f021}")
	ui.upd_auto_check = upd_grp:Switch("bex_upd_auto_check", true, "\u{f021}")
	ui.upd_check_btn = upd_grp:Button("bex_upd_check", function()
		if ui._on_check_update then ui._on_check_update() end
	end)
	ui.upd_apply_btn = upd_grp:Button("bex_upd_apply", function()
		if ui._on_apply_update then ui._on_apply_update() end
	end)
	ui.upd_apply_btn:Disabled(true)
	ui.upd_whats_new_btn = upd_grp:Button("bex_upd_whats_new", function()
		if ui._on_toggle_panel then ui._on_toggle_panel() end
	end, true)

	local info_hero = info_grp:Label("bex_info_hero", "\u{f007}")
	info_hero:Image(Config.HERO_ICON)
	info_grp:Label("bex_info_author", "\u{f508}")
	info_grp:Label("bex_info_source", "\u{f0c1}")

	ui._lbl_hotkeys = lbl_hotkeys
	ui._lockable = {
		ui.combo_in_reflect, ui.debug,
		ui.combo_key, ui.abilities,
		lbl_normal, lbl_ult, ui.order_ult, ui.cosmic_predict, ui.grasp_target, ui.shriek_turn, ui.shriek_stop,
		ui.tendril_enemies, ui.ult_enemies, ui.ult_hp, ui.engorge_enemies,
		ui.ult_cosmic_predict, ui.ult_grasp_target, ui.ult_tendril_enemies,
		lbl_usage, ui.items_important, ui.items_semi, ui.items_other, ui.items_extra, ui.items_neutral,
		ui.distance_from_target, ui.hurricane_mode,
		lbl_team, ui.team_pipe, ui.team_crimson, ui.team_greaves, ui.team_bearing, ui.team_shivas,
		ui.team_glimmer_hp, ui.team_solar_hp, ui.team_lotus, ui.team_locket_hp,
		lbl_cond, ui.attack_invis, ui.smart_nullifier, ui.brick_mode, ui.use_in_stun,
		ui.satanic_hp, ui.bloodstone_hp, ui.soul_ring_hp,
		ui.refresher_enable, ui.refresher_spells, ui.refresher_enemies, ui.refresher_hp, ui.refresher_min_mana,
		ui.break_lotus, ui.linken,
		ui.target_style, ui.target_mode, ui.search_radius, ui.target_indicator,
		ui.target_ind_style, ui.target_ind_effect, ui.target_ind_color,
		ui.lethal_ind, ui.lethal_color, ui.warn_color,
		ui.range_displays, ui.range_style, ui.range_color,
		ui.move_to_cursor, ui.include_units, ui.unsafe_target,
		ui.units_in_combo, ui.units_search_range, ui.unit_abilities, ui.bodyblock, ui.surround_enemy,
		ui.hit_and_run, ui.auto_attack, ui.move_style, ui.no_target_move,
		ui.keep_distance, ui.min_move_distance, ui.kiting,
		ui.show_ability_ind, ui.show_item_ind, lbl_hotkeys, ui.ind_lmb_toggle, ui.ind_mmb_toggle,
	}
end)()

local state = {
	hero = nil,
	target = nil,
	tombstone_patient = nil,
	pending_key = nil,
	combo_key_down = false,
}

local combat = {
	motion = {},
	next_order = 0,
	next_move = 0,
	next_attack = 0,
	await_attack_until = 0,
	next_units = 0,
	next_shriek_turn = 0,
	next_shriek_cast = 0,
	shriek_guard_until = 0,
	shriek_auto = false,
	meteor_guard_until = 0,
	root_cast_until = 0,
	root_cast_target = nil,
	push_until = 0,
	target_push_until = 0,
	target_push_target = nil,
	eblade_fly_until = 0,
	eblade_fly_target = nil,
	next_target_log = 0,
	shriek_lost_at = nil,
	engorge_cast_until = 0,
	engorge_check_at = 0,
	engorge_cached = false,
	ult_pending_until = 0,
	cosmic_aim_pos = nil,
	cosmic_aim_target = nil,
	cosmic_phase_end = 0,
	fountain_pos = nil,
	unit_cd = {},
	item_cd = {},
}

local Core = {
	logger = Logger and Logger("Bex") or nil,
	menu_blur_widget = Menu.Find("SettingsHidden", "", "", "", "Visual", "Menu Blur Factor"),
}

function Core.log(text)
	if not ui.debug:Get() then return end
	local msg = tostring(text)
	if Core.logger then
		Core.logger:info(msg)
	else
		Log.Write("[Bex] " .. msg)
	end
end

function Core.refresh_disabled()
	local on = ui.enabled:Get()
	for i = 1, #ui._lockable do
		ui._lockable[i]:Disabled(not on)
	end
	if not on then return end

	local push_on = ui.items_extra:Get("item_hurricane_pike")
		or ui.items_extra:Get("item_force_staff")
		or ui.items_extra:Get("item_caduceus")
	ui.hurricane_mode:Disabled(not push_on)

	local ref_on = ui.refresher_enable:Get()
	ui.refresher_spells:Disabled(not ref_on)
	ui.refresher_enemies:Disabled(not ref_on)
	ui.refresher_hp:Disabled(not ref_on)
	ui.refresher_min_mana:Disabled(not ref_on)

	local tind_on = ui.target_indicator:Get()
	ui.target_ind_style:Disabled(not tind_on)
	ui.target_ind_effect:Disabled(not tind_on)
	ui.target_ind_color:Disabled(not tind_on)

	local lethal_on = ui.lethal_ind:Get()
	ui.lethal_color:Disabled(not lethal_on)
	ui.warn_color:Disabled(not lethal_on)

	local has_range = #ui.range_displays:ListEnabled() > 0
	ui.range_style:Disabled(not has_range)
	ui.range_color:Disabled(not has_range)

	local bb_on = ui.bodyblock:Get()
	ui.surround_enemy:Disabled(not bb_on)

	local hnr_on = ui.hit_and_run:Get()
	ui.move_style:Disabled(not hnr_on)
	ui.keep_distance:Disabled(not hnr_on)
	ui.min_move_distance:Disabled(not hnr_on)
	ui.kiting:Disabled(not hnr_on)

	local ind_on = ui.show_ability_ind:Get() or ui.show_item_ind:Get()
	ui._lbl_hotkeys:Disabled(not ind_on)
	ui.ind_lmb_toggle:Disabled(not ind_on)
	ui.ind_mmb_toggle:Disabled(not ind_on)
end

function Core.refresh_bind_name()
	ui.combo_key:Properties(L("bex_bind_name"))
end

function Core.update_bind_island(visible)
	if ui._bind_island_visible == visible then return end
	ui._bind_island_visible = visible
	ui.combo_key:ShowInBindIsland(visible)
end

function Core.hook_method(tbl, name)
	if type(tbl) == "table" and type(tbl[name]) == "function" then
		return tbl[name]
	end
	return nil
end

function Core.clamp(v, lo, hi)
	if v < lo then return lo end
	if v > hi then return hi end
	return v
end

function Core.latency()
	return Core.clamp(NetChannel.GetLatency(Enum.Flow.FLOW_OUTGOING) or 0, 0, 0.35)
end

function Core.tick_interval()
	if type(GlobalVars.GetIntervalPerTick) == "function" then
		return math.max(0.01, GlobalVars.GetIntervalPerTick() or 0.033)
	end
	return 0.033
end

function Core.to_tick(seconds)
	return math.ceil((seconds or 0) / Core.tick_interval())
end

function Core.can_exec(ab)
	if not ab or Ability.IsHidden(ab) or Ability.GetLevel(ab) <= 0 then
		return false
	end
	return Ability.CanBeExecuted(ab) == -1
end

function Core.true_cast_range(me, ab, fallback)
	if ab and type(Ability.GetTrueCastRange) == "function" then
		local r = Ability.GetTrueCastRange(ab)
		if r and r > 0 then return r end
	end
	local base = ab and (Ability.GetCastRange(ab) or 0) or 0
	if base <= 0 then base = fallback or 0 end
	return base + (NPC.GetCastRangeBonus(me) or 0)
end

function Core.left_cast_point(ab)
	if ab and type(Ability.GetLeftCastPoint) == "function" then
		return Ability.GetLeftCastPoint(ab) or 0
	end
	return ab and (Ability.GetCastPoint(ab, true) or 0) or 0
end

function Core.time_to_face(me, target_or_pos)
	if not target_or_pos then return 0 end
	local tt = type(Enum) == "table" and rawget(Enum, "TurnType") or nil
	local turn_type = tt and tt.ATTACK or 0
	if Entity.IsEntity(target_or_pos) then
		if type(NPC.TimeToFace) == "function" then
			local pos = Entity.GetAbsOrigin(target_or_pos)
			if pos then
				return NPC.TimeToFace(me, pos, turn_type) or 0
			end
		end
		return NPC.GetTimeToFace(me, target_or_pos) or 0
	end
	if type(NPC.TimeToFace) == "function" then
		return NPC.TimeToFace(me, target_or_pos, turn_type) or 0
	end
	return NPC.GetTimeToFacePosition(me, target_or_pos) or 0
end

function Core.attack_phase_left(me)
	if type(NPC.GetAttackPhaseLeftTime) == "function" then
		return NPC.GetAttackPhaseLeftTime(me) or 0
	end
	return 0
end

function Core.attack_cd_left(me)
	if type(NPC.GetAttackCooldownLeftTime) == "function" then
		return NPC.GetAttackCooldownLeftTime(me) or 0
	end
	return 0
end

function Core.io_delay(order_type)
	if type(NetChannel.GetIODelay) == "function" then
		return NetChannel.GetIODelay(order_type) or Core.latency()
	end
	return Core.latency()
end

function Core.move_to_dir(me, pos)
	if type(NPC.MoveToDir) == "function" then
		NPC.MoveToDir(me, pos)
		return true
	end
	local player = Players.GetLocal()
	if not player then return false end
	Player.PrepareUnitOrders(
		player, Config.U.DOTA_UNIT_ORDER_MOVE_TO_DIRECTION, nil, pos,
		nil, Config.I.DOTA_ORDER_ISSUER_PASSED_UNIT_ONLY, me,
		false, false, false, false, "bex_shriek_aim", false
	)
	return true
end

function Core.push_under_ui()
	if type(Render.PushUnderUI) == "function" then
		Render.PushUnderUI()
	end
end

function Core.pop_under_ui()
	if type(Render.PopUnderUI) == "function" then
		Render.PopUnderUI()
	end
end

function Core.is_bex_hero(hero)
	return hero ~= nil and NPC.GetUnitName(hero) == Config.HERO_NAME
end

function Core.spell_on(name)
	return ui._spell_ids[name] and ui.abilities:Get(name) or false
end

function Core.item_on(name)
	local widget = ui._item_owner[name]
	return widget ~= nil and widget:Get(name) or false
end

function Core.dist_xy(ax, ay, bx, by)
	local dx, dy = ax - bx, ay - by
	return math.sqrt(dx * dx + dy * dy)
end

function Core.dist_entities(a, b)
	local ax, ay = Entity.GetAbsOriginXYZ(a)
	local bx, by = Entity.GetAbsOriginXYZ(b)
	if not ax or not bx then return math.huge end
	return Core.dist_xy(ax, ay, bx, by)
end

function Core.hp_percent(unit)
	local max_hp = Entity.GetMaxHealth(unit)
	if not max_hp or max_hp <= 0 then return 100 end
	return (Entity.GetHealth(unit) / max_hp) * 100
end

function Core.point_in_rect(px, py, rect)
	return px >= rect.x and py >= rect.y and px <= (rect.x + rect.w) and py <= (rect.y + rect.h)
end

function Core.normalize_item_key(name)
	if not name then return nil end
	if name:find("^item_dagon_") then return "item_dagon" end
	if name == "item_overwhelming_blink" or name == "item_swift_blink" or name == "item_arcane_blink" then
		return "item_blink"
	end
	return name
end

function Core.is_hero_selected(me)
	if not me then return false end
	local player = Players.GetLocal()
	if not player then return false end
	local selected = Player.GetSelectedUnits(player)
	return selected ~= nil and selected[1] == me
end

function Core.resolve_mod_category(name)
	if not name then return nil end
	local cat = Config.MODIFIER_CATEGORIES[name]
	if cat then return cat end
	if name:sub(-7) == "_custom" then
		return Config.MODIFIER_CATEGORIES[name:sub(1, -8)]
	end
	return nil
end

function Core.is_ethereal(unit)
	return unit ~= nil and NPC.HasAnyModifier(unit, Config.ETHEREAL_MODIFIERS)
end

function Core.is_immune(unit)
	return NPC.HasState(unit, Config.S.MODIFIER_STATE_MAGIC_IMMUNE)
		or NPC.HasState(unit, Config.S.MODIFIER_STATE_DEBUFF_IMMUNE)
end

function Core.is_hard_disabled(unit)
	return NPC.HasState(unit, Config.S.MODIFIER_STATE_STUNNED)
		or NPC.HasState(unit, Config.S.MODIFIER_STATE_HEXED)
		or NPC.HasState(unit, Config.S.MODIFIER_STATE_FROZEN)
end

function Core.is_immobilized(unit)
	return Core.is_hard_disabled(unit) or NPC.HasState(unit, Config.S.MODIFIER_STATE_ROOTED)
end

function Core.state_remaining(unit, states)
	local rem = 0
	for _, dur in pairs(NPC.GetStatesDuration(unit, states, true)) do
		if dur > rem then rem = dur end
	end
	return rem
end

function Core.get_item(me, name)
	if name == "item_dagon" then
		for lvl = 5, 1, -1 do
			local d = NPC.GetItem(me, "item_dagon_" .. lvl, true)
			if d then return d end
		end
		return NPC.GetItem(me, "item_dagon", true)
	end
	if name == "item_blink" then
		for _, bn in ipairs({ "item_overwhelming_blink", "item_swift_blink", "item_arcane_blink", "item_blink" }) do
			local b = NPC.GetItem(me, bn, true)
			if b then return b end
		end
		return nil
	end
	return NPC.GetItem(me, name, true)
end

function Core.has_modifier_fragment(unit, fragment)
	local mods = NPC.GetModifiers(unit)
	if not mods then return false end
	for i = 1, #mods do
		local name = Modifier.GetName(mods[i])
		if name and name:find(fragment, 1, true) then
			return true
		end
	end
	return false
end

function Core.is_in_forced_motion(me, now)
	return now < combat.push_until
		or NPC.HasModifier(me, "modifier_item_forcestaff_active")
		or NPC.HasModifier(me, "modifier_item_hurricane_pike_active")
end

function Core.is_casting_phase(me)
	for idx = 0, 7 do
		local ab = NPC.GetAbilityByIndex(me, idx)
		if ab and Ability.IsInAbilityPhase(ab) then
			return true
		end
	end
	for slot = 0, 5 do
		local item = NPC.GetItemByIndex(me, slot)
		if item and Ability.IsInAbilityPhase(item) then
			return true
		end
	end
	local neutral = NPC.GetItemByIndex(me, 16)
	if neutral and Ability.IsInAbilityPhase(neutral) then
		return true
	end
	return false
end

function Core.special(ab, key, fallback)
	if not ab then return fallback end
	local val = Ability.GetLevelSpecialValueFor(ab, key)
	if val and val > 0 then return val end
	return fallback
end

function Core.enemies_in_radius(me, pos, radius, ignore_ill)
	return Heroes.InRadius(pos, radius, Entity.GetTeamNum(me), Enum.TeamType.TEAM_ENEMY, ignore_ill, true) or {}
end

function Core.allies_in_radius(me, pos, radius, ignore_ill)
	return Heroes.InRadius(pos, radius, Entity.GetTeamNum(me), Enum.TeamType.TEAM_FRIEND, ignore_ill, true) or {}
end

function Core.clamp_to_range(from_pos, to_pos, min_r, max_r)
	local dx, dy = to_pos.x - from_pos.x, to_pos.y - from_pos.y
	local d = math.sqrt(dx * dx + dy * dy)
	if d < 1 then
		return Vector(from_pos.x + min_r, from_pos.y, from_pos.z)
	end
	local clamped = Core.clamp(d, min_r, max_r)
	if math.abs(clamped - d) < 1 then return to_pos end
	return Vector(from_pos.x + (dx / d) * clamped, from_pos.y + (dy / d) * clamped, to_pos.z)
end

function Core.blocked_by_invis(me)
	for i = 1, #Config.INVIS_MODS do
		local mod = Config.INVIS_MODS[i]
		if ui.attack_invis:Get(mod) and NPC.HasModifier(me, mod) then
			return true
		end
	end
	if ui.attack_invis:Get("all_invis") and NPC.HasState(me, Config.S.MODIFIER_STATE_INVISIBLE) then
		return true
	end
	return false
end

function Core.update_motion(me, now)
	local all = Heroes.GetAll()
	for i = 1, #all do
		local h = all[i]
		if not Entity.IsSameTeam(me, h) then
			local idx = Entity.GetIndex(h)
			if Entity.IsAlive(h) and not Entity.IsDormant(h) and NPC.IsVisible(h) then
				local x, y = Entity.GetAbsOriginXYZ(h)
				if x then
					local prev = combat.motion[idx]
					if not prev then
						combat.motion[idx] = { x = x, y = y, at = now, vx = 0, vy = 0 }
					else
						local dt = now - prev.at
						if dt >= 0.03 then
							local jump = Core.dist_xy(prev.x, prev.y, x, y)
							if dt > 0.6 or jump > 600 then
								prev.vx, prev.vy = 0, 0
							else
								local rvx = (x - prev.x) / dt
								local rvy = (y - prev.y) / dt
								prev.vx = prev.vx * 0.35 + rvx * 0.65
								prev.vy = prev.vy * 0.35 + rvy * 0.65
							end
							prev.x, prev.y, prev.at = x, y, now
						end
					end
				end
			else
				combat.motion[idx] = nil
			end
		end
	end
end

function Core.predict_pos(target, seconds)
	local tx, ty, tz = Entity.GetAbsOriginXYZ(target)
	if not tx then return nil end
	local immobile = Core.state_remaining(target, Config.IMMOBILE_STATES)
	local horizon = Core.clamp(seconds - immobile, 0, 1.35)
	if horizon <= 0 then return Vector(tx, ty, tz) end

	local ms = NPC.GetMoveSpeed(target) or 300
	local track = combat.motion[Entity.GetIndex(target)]
	local vx, vy = 0, 0
	if track then
		local spd = math.sqrt(track.vx * track.vx + track.vy * track.vy)
		if spd > 20 then
			vx, vy = track.vx, track.vy
		end
	end
	if vx == 0 and vy == 0 and NPC.IsRunning(target) and not Core.is_immobilized(target) then
		local fwd = Entity.GetRotation(target):GetForward()
		if fwd then
			vx, vy = fwd.x * ms, fwd.y * ms
		end
	end
	local spd = math.sqrt(vx * vx + vy * vy)
	if spd > ms * 1.1 then
		local scale = (ms * 1.1) / spd
		vx, vy = vx * scale, vy * scale
	end
	return Vector(tx + vx * horizon, ty + vy * horizon, tz)
end

function Core.find_best_aoe_circle(me, target, radius, max_range, min_range, cast_time)
	local safe_r = math.max(10, radius - 25)
	local my_pos = Entity.GetAbsOrigin(me)
	if not my_pos then return nil, 0 end

	local find_fn = Core.hook_method(AoEPositioner, "find_circle")
	if find_fn then
		local pos, count = find_fn(AoEPositioner, my_pos, safe_r, max_range, cast_time, target)
		if pos then
			return Core.clamp_to_range(my_pos, pos, min_range or 0, max_range), count or 1
		end
	end

	local p0 = Core.predict_pos(target, cast_time) or Entity.GetAbsOrigin(target)
	if not p0 then return nil, 0 end

	local function fit_center(cand)
		local d = Core.dist_xy(my_pos.x, my_pos.y, cand.x, cand.y)
		if d > max_range or d < (min_range or 0) then
			cand = Core.clamp_to_range(my_pos, cand, min_range or 0, max_range)
		end
		if Core.dist_xy(cand.x, cand.y, p0.x, p0.y) > safe_r then
			return nil
		end
		return cand
	end

	local best_pos = fit_center(p0)
	if not best_pos then return nil, 0 end

	local search = Core.enemies_in_radius(me, p0, radius * 2, true)
	local pts = { p0 }
	for i = 1, #search do
		local e = search[i]
		if e ~= target and Entity.IsAlive(e) and not Entity.IsDormant(e) and NPC.IsVisible(e) and not Core.is_immune(e) then
			local pe = Core.predict_pos(e, cast_time) or Entity.GetAbsOrigin(e)
			if pe then
				pts[#pts + 1] = pe
			end
		end
	end
	if #pts == 1 then return best_pos, 1 end

	local candidates = { best_pos }
	for i = 2, #pts do
		local pe = pts[i]
		local mid = Vector((p0.x + pe.x) * 0.5, (p0.y + pe.y) * 0.5, p0.z)
		candidates[#candidates + 1] = mid
		local dx, dy = pe.x - p0.x, pe.y - p0.y
		local len = math.sqrt(dx * dx + dy * dy)
		if len > 1 then
			candidates[#candidates + 1] = Vector(p0.x + (dx / len) * safe_r, p0.y + (dy / len) * safe_r, p0.z)
		end
	end

	local best_hits = 0
	local best_d = math.huge
	for i = 1, #candidates do
		local cand = fit_center(candidates[i])
		if cand then
			local hits = 0
			for j = 1, #pts do
				if Core.dist_xy(cand.x, cand.y, pts[j].x, pts[j].y) <= radius then
					hits = hits + 1
				end
			end
			local cd = Core.dist_xy(cand.x, cand.y, p0.x, p0.y)
			if hits > best_hits or (hits == best_hits and cd < best_d) then
				best_pos, best_hits, best_d = cand, hits, cd
			end
		end
	end
	return best_pos, best_hits
end

local CastGuard = {
	marks = {},
	timers = {},
}

function CastGuard.clear()
	CastGuard.marks = {}
	CastGuard.timers = {}
end

function CastGuard.mark(ab, now)
	if ab then
		CastGuard.marks[ab] = now
	end
end

function CastGuard.in_flight(ab, now)
	if not ab then return false end
	if Ability.IsInAbilityPhase(ab) then return true end
	local marked = CastGuard.marks[ab]
	if not marked then return false end
	if not Core.can_exec(ab) then
		CastGuard.marks[ab] = nil
		return false
	end
	local cp = Ability.GetCastPoint(ab, true) or 0
	local window = math.max(0.35, cp + Core.latency() + 0.1)
	if now - marked >= window then
		CastGuard.marks[ab] = nil
		return false
	end
	return true
end

function CastGuard.lock_ticks(key, now, ticks)
	local count = ticks or (3 + Core.to_tick(Core.latency()))
	CastGuard.timers[key] = now + count * Core.tick_interval()
end

function CastGuard.locked(key, now)
	local until_t = CastGuard.timers[key]
	return until_t ~= nil and now < until_t
end

function Core.can_ability(me, ab)
	if not Core.can_exec(ab) then return false end
	local name = Ability.GetName(ab)
	local now = GameRules.GetGameTime()
	if name and (now < (combat.item_cd[name] or 0) or CastGuard.locked(name, now)) then
		return false
	end
	if CastGuard.in_flight(ab, now) then return false end
	return Ability.IsCastable(ab, NPC.GetMana(me))
end

function Core.can_item(me, item)
	if not item then return false end
	local name = Ability.GetName(item)
	local now = GameRules.GetGameTime()
	if name and (now < (combat.item_cd[name] or 0) or CastGuard.locked(name, now)) then
		return false
	end
	if Ability.CanBeExecuted(item) ~= -1 then return false end
	if CastGuard.in_flight(item, now) then return false end
	return Ability.IsCastable(item, NPC.GetMana(me))
end

function Core.delay_order(now, ab, min_delay)
	combat.await_attack_until = 0
	local cp = ab and (Ability.GetCastPoint(ab, true) or 0) or 0
	local lat = Core.latency()
	if ab then
		CastGuard.mark(ab, now)
		local name = Ability.GetName(ab)
		if name then
			combat.item_cd[name] = now + math.max(0.22, cp + 0.18) + lat
			CastGuard.lock_ticks(name, now, 3 + Core.to_tick(lat))
		end
	end
	if cp <= 0.01 then
		local beh = ab and (Ability.GetBehavior(ab, false) or 0) or 0
		if (beh & Enum.AbilityBehavior.DOTA_ABILITY_BEHAVIOR_NO_TARGET) ~= 0 then
			combat.next_order = now + math.max(0.045, min_delay or 0.045)
		else
			combat.next_order = now + math.max(0.055, min_delay or 0.055) + lat
		end
	else
		combat.next_order = now + math.max(min_delay or 0.08, cp + 0.04) + lat
	end
end

ui.debug:SetCallback(function()
	if ui.debug:Get() then
		Core.log("debug logging enabled")
	end
end)
ui.enabled:SetCallback(Core.refresh_disabled, true)
ui.items_extra:SetCallback(Core.refresh_disabled)
ui.refresher_enable:SetCallback(Core.refresh_disabled)
ui.target_indicator:SetCallback(Core.refresh_disabled)
ui.lethal_ind:SetCallback(Core.refresh_disabled)
ui.range_displays:SetCallback(Core.refresh_disabled)
ui.bodyblock:SetCallback(Core.refresh_disabled)
ui.hit_and_run:SetCallback(Core.refresh_disabled)
ui.show_ability_ind:SetCallback(Core.refresh_disabled)
ui.show_item_ind:SetCallback(Core.refresh_disabled)
Core.refresh_bind_name()

local Target = {}

function Target.is_included_unit(unit)
	local name = NPC.GetUnitName(unit)
	if name == "npc_dota_lone_druid_bear" or name:find("lone_druid_spirit_bear", 1, true) then
		return ui.include_units:Get("lone_druid_spirit_bear")
	end
	if name == "npc_dota_hero_arc_warden" and NPC.IsIllusion(unit) then
		return ui.include_units:Get("arc_warden_tempest_double")
	end
	if name == "npc_dota_hero_vengefulspirit" and NPC.IsIllusion(unit) then
		return ui.include_units:Get("vengefulspirit_command_aura")
	end
	return false
end

function Target.resolve_tombstone_swap(unit, cached_patient)
	if unit and NPC.HasModifier(unit, "modifier_undying_tombstone_bunker_friendly") then
		local allies = NPCs.InRadius(Entity.GetAbsOrigin(unit), 180, Entity.GetTeamNum(unit), Enum.TeamType.TEAM_FRIEND, false, true)
		local best_tomb, best_d
		for i = 1, #allies do
			local a = allies[i]
			if Config.TOMBSTONE_NAMES[NPC.GetUnitName(a)] and Entity.IsAlive(a) then
				local d = Core.dist_entities(unit, a)
				if not best_d or d < best_d then
					best_tomb, best_d = a, d
				end
			end
		end
		if best_tomb then
			return best_tomb, unit
		end
	elseif unit and Config.TOMBSTONE_NAMES[NPC.GetUnitName(unit)] and cached_patient then
		if Entity.IsAlive(cached_patient) and not NPC.HasModifier(cached_patient, "modifier_undying_tombstone_bunker_friendly") then
			return cached_patient, nil
		end
	end
	return unit, cached_patient
end

function Target.select(me)
	local radius = ui.search_radius:Get()
	local locked_style = ui.target_style:Get() == 1
	local unsafe = ui.unsafe_target:Get()

	local function can_pick(unit)
		if not unit or not Entity.IsAlive(unit) or Entity.IsDormant(unit) or not NPC.IsVisible(unit) then
			return false
		end
		if Entity.IsSameTeam(me, unit) then return false end
		local uname = NPC.GetUnitName(unit)
		if not unsafe and (NPC.HasState(unit, Config.S.MODIFIER_STATE_INVULNERABLE)
			or NPC.HasState(unit, Config.S.MODIFIER_STATE_OUT_OF_GAME)) then
			local meteor_eul_ok = (Core.item_on("item_starforge") and NPC.GetItem(me, "item_starforge", true) ~= nil)
				or (Core.item_on("item_meteor_hammer") and NPC.GetItem(me, "item_meteor_hammer", true) ~= nil)
			if not (meteor_eul_ok and (NPC.HasModifier(unit, "modifier_eul_cyclone") or NPC.HasModifier(unit, "modifier_wind_waker"))) then
				return false
			end
		end
		if NPC.IsIllusion(unit) then
			return Target.is_included_unit(unit)
		end
		if uname == "npc_dota_phoenix_sun" or Config.TOMBSTONE_NAMES[uname] then
			return true
		end
		return Entity.IsHero(unit) or Target.is_included_unit(unit)
	end

	local now = GameRules.GetGameTime()
	local debug_on = ui.debug:Get() and now >= combat.next_target_log

	local cursor = Input.GetWorldCursorPos()
	local mx, my, mz = Entity.GetAbsOriginXYZ(me)
	if not mx then return nil end

	local center = cursor or Vector(mx, my, mz)
	if locked_style and state.target and can_pick(state.target) then
		local swapped, patient = Target.resolve_tombstone_swap(state.target, state.tombstone_patient)
		state.tombstone_patient = patient
		local tx, ty = Entity.GetAbsOriginXYZ(swapped)
		local dist_center = tx and Core.dist_xy(center.x, center.y, tx, ty) or math.huge
		local dist_me = Core.dist_entities(me, swapped)
		local eng = NPC.GetAbility(me, "bex_engorge")
		local in_ult_now = eng ~= nil and not Ability.IsHidden(eng)
		local lock_dist = in_ult_now and 1600 or math.max(radius + 250, 1150)
		if dist_center <= radius + 250 or dist_me <= lock_dist then
			return swapped
		end
	end

	local mode = ui.target_mode:Get()
	local enemies = NPCs.InRadius(center, radius, Entity.GetTeamNum(me), Enum.TeamType.TEAM_ENEMY, false, true)
	local best, best_score
	local debug_parts = debug_on and {} or nil
	for i = 1, #enemies do
		local enemy = enemies[i]
		local d_me = Core.dist_entities(me, enemy)
		if can_pick(enemy) then
			local score = d_me
			if mode == 0 and cursor then
				local ex, ey = Entity.GetAbsOriginXYZ(enemy)
				if ex then
					score = Core.dist_xy(cursor.x, cursor.y, ex, ey)
					if not locked_style and enemy == state.target then
						score = score - 25
					end
				end
			elseif mode == 2 then
				score = Core.hp_percent(enemy) * 10000 + d_me
			end
			if debug_parts then
				debug_parts[#debug_parts + 1] = string.format("%s(d=%.0f,s=%.0f)", NPC.GetUnitName(enemy) or "?", d_me, score)
			end
			if not best_score or score < best_score then
				best, best_score = enemy, score
			end
		elseif debug_parts and Entity.IsHero(enemy) then
			debug_parts[#debug_parts + 1] = string.format("%s(SKIP,d=%.0f)", NPC.GetUnitName(enemy) or "?", d_me)
		end
	end

	if best then
		best, state.tombstone_patient = Target.resolve_tombstone_swap(best, state.tombstone_patient)
	end

	if debug_on then
		combat.next_target_log = now + 0.35
		Core.log(string.format(
			"select: mode=%d style=%d r=%d src=%s found=%d picked=%s [%s]",
			mode, ui.target_style:Get(), radius, cursor and "cursor" or "hero",
			#enemies, best and NPC.GetUnitName(best) or "none", table.concat(debug_parts, ", ")
		))
	end

	return best
end

local Items = {}

function Items.needs_linken_break(target)
	if NPC.IsLinkensProtected(target) then return true end
	if ui.break_lotus:Get() and NPC.IsMirrorProtected(target) then return true end
	return false
end

function Items.target_blocks_single(target)
	return NPC.HasAnyModifier(target, Config.REFLECT_MODIFIERS)
		or NPC.HasModifier(target, "modifier_spirit_breaker_planar_pocket")
end

function Items.try_linken_break(me, target, now)
	if NPC.HasState(me, Config.S.MODIFIER_STATE_MUTED) or not Items.needs_linken_break(target) then
		return false
	end
	if NPC.HasModifier(target, "modifier_spirit_breaker_planar_pocket") then
		return false
	end
	local immune = Core.is_immune(target)
	local dist = Core.dist_entities(me, target)
	local order = ui.linken:ListEnabled()
	for i = 1, #order do
		local name = order[i]
		local spec = Config.BREAKER_SPEC[name]
		if spec and (not immune or spec.pierce) then
			local item = Core.get_item(me, name)
			if Core.can_item(me, item) and dist <= Core.true_cast_range(me, item, 600) + (NPC.GetHullRadius(target) or 24) + 12 then
				if spec.mode == "position" then
					local pos = Core.predict_pos(target, 0.15 + Core.latency())
					if pos then
						Ability.CastPosition(item, pos)
						Core.delay_order(now, item, 0.12)
						Core.log("linken break: " .. name)
						return true
					end
				else
					Ability.CastTarget(item, target)
					Core.delay_order(now, item, 0.12)
					Core.log("linken break: " .. name)
					return true
				end
			end
		end
	end
	return false
end

function Items.should_cast_refresher(me, target, near_en, hp, mp)
	if not ui.refresher_enable:Get() or not Core.item_on("item_refresher") or not target then
		return false
	end
	if mp < ui.refresher_min_mana:Get() or hp > ui.refresher_hp:Get() then
		return false
	end
	if near_en < ui.refresher_enemies:Get() or (Core.hp_percent(target) < 25 and near_en < 2) then
		return false
	end
	local ref_item = Core.get_item(me, "item_refresher")
	if not Core.can_item(me, ref_item) then return false end

	local req_spells = ui.refresher_spells:ListEnabled()
	local tracked = 0
	local total_cost = 0
	local fail_fn = Core.hook_method(_G_FailSwitch, "IsRefresherFailSwitchAbility")
	for i = 1, #req_spells do
		local sname = req_spells[i]
		if Core.spell_on(sname) then
			local ab = NPC.GetAbility(me, sname)
			if ab and Ability.GetLevel(ab) > 0 then
				tracked = tracked + 1
				total_cost = total_cost + (Ability.GetManaCost(ab) or 0)
				if fail_fn and fail_fn(_G_FailSwitch, sname, false, nil) and Ability.GetCooldown(ab) <= 0 then
					return false
				end
				if Ability.IsReady(ab) then
					return false
				end
			end
		end
	end
	local ref_cost = Ability.GetManaCost(ref_item) or 0
	if ref_cost <= 0 then ref_cost = 325 end
	return tracked > 0 and (NPC.GetMana(me) - ref_cost) >= total_cost
end

function Items.try_team_and_hp_items(me, target, now)
	if NPC.HasState(me, Config.S.MODIFIER_STATE_MUTED) then return false end
	local my_pos = Entity.GetAbsOrigin(me)
	local allies = #Core.allies_in_radius(me, my_pos, 1100, true)
	local hp = Core.hp_percent(me)
	local mp = NPC.GetMaxMana(me) > 0 and (NPC.GetMana(me) / NPC.GetMaxMana(me)) * 100 or 100

	local function cast_nt(name)
		if not Core.item_on(name) then return false end
		local item = Core.get_item(me, name)
		if not Core.can_item(me, item) then return false end
		Ability.CastNoTarget(item)
		Core.delay_order(now, item, 0.08)
		Core.log("item: " .. name)
		return true
	end

	if Core.item_on("item_manta") and (NPC.IsSilenced(me) or NPC.HasState(me, Config.S.MODIFIER_STATE_ROOTED)) then
		local manta = Core.get_item(me, "item_manta")
		if Core.can_item(me, manta) then
			Ability.CastNoTarget(manta)
			Core.delay_order(now, manta, 0.08)
			Core.log("item: item_manta")
			return true
		end
	end

	if Core.item_on("item_disperser") and (NPC.IsSilenced(me) or NPC.HasState(me, Config.S.MODIFIER_STATE_ROOTED)) then
		local disp = Core.get_item(me, "item_disperser")
		if Core.can_item(me, disp) then
			Ability.CastTarget(disp, me)
			Core.delay_order(now, disp, 0.08)
			Core.log("item: item_disperser")
			return true
		end
	end

	if allies >= ui.team_pipe:Get() and cast_nt("item_pipe") then return true end
	if allies >= ui.team_crimson:Get() and cast_nt("item_crimson_guard") then return true end
	if allies >= ui.team_bearing:Get() and cast_nt("item_boots_of_bearing") then return true end
	if allies >= ui.team_greaves:Get() or hp <= 55 then
		if cast_nt("item_guardian_greaves") then return true end
		if cast_nt("item_mekansm") then return true end
	end
	if #Core.enemies_in_radius(me, my_pos, 650, true) >= ui.team_shivas:Get() then
		if cast_nt("item_shivas_guard") then return true end
	end

	local ally_list = Core.allies_in_radius(me, my_pos, 1000, true)
	local function find_low_ally(max_r, hp_limit)
		if hp_limit <= 0 then return nil end
		local best, best_hp
		for i = 1, #ally_list do
			local a = ally_list[i]
			if Entity.IsAlive(a) and Core.dist_entities(me, a) <= max_r then
				local ahp = Core.hp_percent(a)
				if ahp <= hp_limit and (not best_hp or ahp < best_hp) then
					best, best_hp = a, ahp
				end
			end
		end
		return best
	end

	local function cast_ally_item(name, ally)
		if not ally then return false end
		if name ~= "item_pavise" and name ~= "item_holy_locket" and not Core.item_on(name) then
			return false
		end
		if name == "item_glimmer_cape" and (NPC.HasModifier(ally, "modifier_item_glimmer_cape_fade") or NPC.HasModifier(ally, "modifier_item_glimmer_cape_barrier")) then
			return false
		end
		if name == "item_solar_crest" and NPC.HasModifier(ally, "modifier_item_solar_crest_armor_addition") then
			return false
		end
		if name == "item_pavise" and NPC.HasModifier(ally, "modifier_item_pavise_shield") then
			return false
		end
		if name == "item_lotus_orb" and NPC.HasModifier(ally, "modifier_item_lotus_orb_active") then
			return false
		end
		local item = Core.get_item(me, name)
		if not Core.can_item(me, item) then return false end
		Ability.CastTarget(item, ally)
		Core.delay_order(now, item, 0.08)
		combat.item_cd[name] = now + 0.6 + Core.latency()
		Core.log("team save: " .. name)
		return true
	end

	local glimmer_ally = find_low_ally(600, ui.team_glimmer_hp:Get())
	if glimmer_ally and cast_ally_item("item_glimmer_cape", glimmer_ally) then return true end

	local solar_ally = find_low_ally(1000, ui.team_solar_hp:Get())
	if solar_ally then
		if cast_ally_item("item_solar_crest", solar_ally) then return true end
		if cast_ally_item("item_pavise", solar_ally) then return true end
	end

	if ui.team_lotus:Get() then
		local lotus_ally
		for i = 1, #ally_list do
			local a = ally_list[i]
			if Entity.IsAlive(a) and Core.dist_entities(me, a) <= 900
				and (NPC.IsSilenced(a) or NPC.HasState(a, Config.S.MODIFIER_STATE_ROOTED) or Core.hp_percent(a) <= 50) then
				lotus_ally = a
				break
			end
		end
		if lotus_ally and not NPC.HasModifier(lotus_ally, "modifier_item_lotus_orb_active")
			and cast_ally_item("item_lotus_orb", lotus_ally) then
			return true
		end
	end

	local locket_hp = ui.team_locket_hp:Get()
	if locket_hp > 0 then
		local locket = Core.get_item(me, "item_holy_locket")
		if Core.can_item(me, locket) and (Ability.GetCurrentCharges(locket) or 0) >= 5 then
			local l_ally = find_low_ally(500, locket_hp)
			if l_ally and cast_ally_item("item_holy_locket", l_ally) then return true end
		end
		if hp <= locket_hp then
			for _, wname in ipairs({ "item_magic_wand", "item_magic_stick" }) do
				local wand = Core.get_item(me, wname)
				if Core.can_item(me, wand) and (Ability.GetCurrentCharges(wand) or 0) >= 5 then
					Ability.CastNoTarget(wand)
					Core.delay_order(now, wand, 0.08)
					Core.log("team heal: " .. wname)
					return true
				end
			end
		end
	end

	if hp <= ui.satanic_hp:Get() and cast_nt("item_satanic") then return true end
	if hp <= ui.bloodstone_hp:Get() and target and Core.dist_entities(me, target) <= 600 and cast_nt("item_bloodstone") then return true end
	if hp >= ui.soul_ring_hp:Get() and mp <= 85 and cast_nt("item_soul_ring") then return true end

	if target and Core.dist_entities(me, target) <= 900 then
		if cast_nt("item_crellas_crozier") then return true end
		if Core.item_on("item_polliwog_charm") then
			local charm = Core.get_item(me, "item_polliwog_charm")
			if Core.can_item(me, charm) then
				Ability.CastTarget(charm, me)
				Core.delay_order(now, charm, 0.08)
				Core.log("item: item_polliwog_charm")
				return true
			end
		end
	end

	if target and Core.dist_entities(me, target) <= 850 then
		if cast_nt("item_black_king_bar") then return true end
		if cast_nt("item_minotaur_horn") then return true end
		if cast_nt("item_blade_mail") then return true end
		if cast_nt("item_phase_boots") then return true end
		if cast_nt("item_armlet") then return true end
		if Core.item_on("item_mask_of_madness") then
			local ready_spell = false
			for _, ab_name in ipairs({ "bex_cosmic_horrors", "bex_shriek", "bex_eldritch_grasp", "bex_tendril", "bex_howling_mass", "bex_engorge" }) do
				if Core.can_ability(me, NPC.GetAbility(me, ab_name)) then
					ready_spell = true
					break
				end
			end
			if not ready_spell and cast_nt("item_mask_of_madness") then return true end
		end
		if cast_nt("item_ancient_janggo") then return true end
		if cast_nt("item_ash_legion_shield") then return true end
		if cast_nt("item_kobold_cup") then return true end
		if cast_nt("item_demonicon") then return true end
		if cast_nt("item_idol_of_screeauk") then return true end
		if cast_nt("item_berserkers_sabatons") then return true end
	end

	local near_en = #Core.enemies_in_radius(me, my_pos, 900, true)
	if Items.should_cast_refresher(me, target, near_en, hp, mp) then
		if cast_nt("item_refresher") then return true end
	end

	return false
end

function Items.try_blink(me, target, now)
	if NPC.HasState(me, Config.S.MODIFIER_STATE_MUTED) or NPC.HasState(me, Config.S.MODIFIER_STATE_ROOTED) or not Core.item_on("item_blink") then
		return false
	end
	if Core.is_in_forced_motion(me, now) or NPC.HasModifier(me, "modifier_item_hurricane_pike_range") then return false end
	if now < combat.engorge_cast_until or combat.engorge_cached or Core.has_modifier_fragment(me, "engorge") then return false end
	local blink = Core.get_item(me, "item_blink")
	if not Core.can_item(me, blink) then return false end
	local dist = Core.dist_entities(me, target)
	local atk_range = NPC.GetAttackRange(me) + NPC.GetAttackRangeBonus(me)
	local raw_dist = ui.distance_from_target:Get()
	local desired_dist
	if raw_dist <= 0 then
		desired_dist = atk_range * ((raw_dist + 100) / 100)
	elseif raw_dist <= 300 then
		desired_dist = atk_range + raw_dist
	else
		desired_dist = raw_dist - 300
	end
	desired_dist = Core.clamp(desired_dist, 120, 1200)
	local blink_range = Core.special(blink, "blink_range", 1200) - 20
	if dist <= math.max(desired_dist + 180, 520) or dist > blink_range + desired_dist then
		return false
	end
	local my_pos = Entity.GetAbsOrigin(me)
	local target_pos = Core.predict_pos(target, 0.1 + Core.latency()) or Entity.GetAbsOrigin(target)
	local dx, dy = my_pos.x - target_pos.x, my_pos.y - target_pos.y
	local len = math.sqrt(dx * dx + dy * dy)
	if len < 1 then return false end
	local land = Vector(target_pos.x + (dx / len) * desired_dist, target_pos.y + (dy / len) * desired_dist, target_pos.z)
	land = Core.clamp_to_range(my_pos, land, 150, blink_range)
	Ability.CastPosition(blink, land)
	Core.delay_order(now, blink, 0.12)
	Core.log("blink")
	return true
end

function Items.try_meteor_or_starforge(me, target, now, cc_rem, root_flying, cyclone_only)
	local engorging_now = now < combat.engorge_cast_until or combat.engorge_cached or Core.has_modifier_fragment(me, "engorge")
	if engorging_now or Core.is_in_forced_motion(me, now) then return false end

	local target_pos = Entity.GetAbsOrigin(target)
	if not target_pos then return false end
	local dist = Core.dist_entities(me, target)

	local lead = 0
	if not cyclone_only and cc_rem < 1.35 and not root_flying then
		lead = Core.clamp(2.5 - cc_rem, 0.2, 1.4) * 0.55 + Core.latency()
	end

	for _, mname in ipairs({ "item_starforge", "item_meteor_hammer" }) do
		if Core.item_on(mname) then
			local mitem = Core.get_item(me, mname)
			if Core.can_item(me, mitem) then
				local mr = Core.true_cast_range(me, mitem, 600)
				local mrad = Core.special(mitem, "impact_radius", 315)
				if dist <= mr + mrad then
					local aim
					if cyclone_only then
						local my_pos = Entity.GetAbsOrigin(me)
						aim = my_pos and Core.clamp_to_range(my_pos, target_pos, 0, mr) or target_pos
					else
						aim = Core.find_best_aoe_circle(me, target, mrad, mr, 0, lead)
					end
					if aim then
						Ability.CastPosition(mitem, aim)
						combat.meteor_guard_until = now + 0.55 + Core.latency()
						Core.delay_order(now, mitem, 0.45)
						Core.log("item: " .. mname .. (cyclone_only and " (cyclone)" or ""))
						return true
					end
				end
			end
		end
	end
	return false
end

function Items.try_offensive_items(me, target, now)
	if NPC.HasState(me, Config.S.MODIFIER_STATE_MUTED) then return false end
	local single_blocked = Items.target_blocks_single(target)
	local linken_up = Items.needs_linken_break(target)
	if linken_up and Items.try_linken_break(me, target, now) then
		return true
	end

	local dist = Core.dist_entities(me, target)
	local tid = Entity.GetIndex(target)
	local immune = Core.is_immune(target)
	local disable_rem = Core.state_remaining(target, Config.HARD_DISABLE_STATES)
	local immobile_rem = Core.state_remaining(target, Config.IMMOBILE_STATES)
	local can_cc = disable_rem <= 0.3

	local function cast_nt_near(name, max_r)
		if not Core.item_on(name) then return false end
		local item = Core.get_item(me, name)
		if not Core.can_item(me, item) or dist > (max_r or 600) then return false end
		Ability.CastNoTarget(item)
		Core.delay_order(now, item, 0.08)
		Core.log("item: " .. name)
		return true
	end

	local function cast_tgt(name, extra)
		if not Core.item_on(name) then return false end
		local item = Core.get_item(me, name)
		if not Core.can_item(me, item) or dist > Core.true_cast_range(me, item, 600) + (NPC.GetHullRadius(target) or 24) + (extra or 12) then return false end
		Ability.CastTarget(item, target)
		Core.delay_order(now, item, 0.08)
		Core.log("item: " .. name)
		return true
	end

	local function cast_pos(name, travel_speed, extra, windup)
		if not Core.item_on(name) then return false end
		local item = Core.get_item(me, name)
		if not Core.can_item(me, item) or dist > Core.true_cast_range(me, item, 700) + (extra or 30) then return false end
		local delay = Core.latency() + (windup or 0) + (travel_speed and (dist / travel_speed) or 0.2)
		local pos = Core.predict_pos(target, delay)
		if not pos then return false end
		Ability.CastPosition(item, pos)
		Core.delay_order(now, item, 0.09)
		Core.log("item: " .. name)
		return true
	end

	if Core.item_on("item_nullifier") and not NPC.HasModifier(target, "modifier_spirit_breaker_planar_pocket") then
		if not ui.smart_nullifier:Get() or NPC.HasAnyModifier(target, Config.SAVE_MODIFIERS) then
			if cast_tgt("item_nullifier") then return true end
		end
	end

	if Core.item_on("item_brick") and not NPC.HasModifier(target, "modifier_spirit_breaker_planar_pocket") then
		local mode = ui.brick_mode:Get()
		local has_barrier = NPC.HasAnyModifier(target, Config.BARRIER_MODIFIERS)
		if not has_barrier and type(NPC.GetBarriers) == "function" then
			local b = NPC.GetBarriers(target)
			if b and ((b.all and b.all.current > 0) or (b.physical and b.physical.current > 0) or (b.magic and b.magic.current > 0)) then
				has_barrier = true
			end
		end
		if mode == 0 or has_barrier or (mode == 1 and Core.hp_percent(target) <= 45) then
			if cast_tgt("item_brick") then return true end
		end
	end

	if not immune then
		local can_target = not linken_up and not single_blocked
		if can_target and can_cc and cast_tgt("item_sheepstick") then return true end

		local target_stunned = NPC.HasState(target, Config.S.MODIFIER_STATE_STUNNED)
		if can_target and not NPC.HasState(target, Config.S.MODIFIER_STATE_SILENCED) then
			if (not target_stunned or ui.use_in_stun:Get("item_bloodthorn")) and cast_tgt("item_bloodthorn") then
				return true
			end
			if (not target_stunned or ui.use_in_stun:Get("item_orchid")) and cast_tgt("item_orchid") then
				return true
			end
		end

		if immobile_rem <= 0.35 then
			if cast_pos("item_gungir", 1600) then
				combat.root_cast_until = now + dist / 1600 + 0.35 + Core.latency()
				combat.root_cast_target = tid
				return true
			end
			if can_target and cast_tgt("item_rod_of_atos") then
				combat.root_cast_until = now + dist / 1600 + 0.35 + Core.latency()
				combat.root_cast_target = tid
				return true
			end
		end

		if can_target and cast_tgt("item_disperser") then return true end
		if can_target and cast_tgt("item_diffusal_blade") then return true end
		if not NPC.HasModifier(target, "modifier_item_veil_of_discord_debuff") and cast_nt_near("item_veil_of_discord", 600) then return true end
		if can_target and cast_tgt("item_ethereal_blade") then
			combat.eblade_fly_until = now + dist / 1275 + 0.08 + Core.latency()
			combat.eblade_fly_target = tid
			return true
		end
		if can_target and cast_tgt("item_skypiercer") then return true end
		local wait_eblade = now < combat.eblade_fly_until and combat.eblade_fly_target == tid
		if can_target and not wait_eblade and cast_tgt("item_dagon") then return true end
		if not NPC.HasModifier(target, "modifier_item_blood_grenade_debuff") and cast_pos("item_blood_grenade", 1100, 30, 0.2) then return true end
		if cast_pos("item_bloodslinger", 1400) then return true end
		if can_target and not NPC.HasModifier(target, "modifier_item_spirit_vessel_damage") and cast_tgt("item_spirit_vessel") then return true end
		if can_target and not NPC.HasModifier(target, "modifier_item_urn_damage") and cast_tgt("item_urn_of_shadows") then return true end
		if can_target and cast_tgt("item_essence_distiller") then return true end
		if cast_nt_near("item_jidi_pollen_bag", 600) then return true end
		if can_target and cast_tgt("item_crippling_crossbow") then return true end
		if cast_pos("item_heavy_blade", 1400) then return true end
		if cast_nt_near("item_riftshadow_prism", 600) then return true end
		if can_target and dist >= 300 and cast_tgt("item_harpoon") then return true end
		if can_target and can_cc and NPC.IsAttacking(target) and not NPC.HasState(target, Config.S.MODIFIER_STATE_DISARMED) then
			if cast_tgt("item_heavens_halberd") then return true end
		end
		if cast_pos("item_fallen_sky", 1400) then return true end

		local cc_rem = math.max(immobile_rem, disable_rem)
		local target_pos = Entity.GetAbsOrigin(target)
		local base_ms = NPC.GetBaseSpeed(target) or 300
		local ms = NPC.GetMoveSpeed(target) or 300
		local slowed = ms <= 280 or (base_ms > 0 and ms <= base_ms * 0.92)
		local root_flying = now < combat.root_cast_until and combat.root_cast_target == tid
		local own_cc_ready = not NPC.IsSilenced(me) and (
			(Core.spell_on("bex_cosmic_horrors") and Core.can_ability(me, NPC.GetAbility(me, "bex_cosmic_horrors")))
			or (Core.spell_on("bex_eldritch_grasp") and Core.can_ability(me, NPC.GetAbility(me, "bex_eldritch_grasp")))
		)
		local clump_ok = target_pos ~= nil and #Core.enemies_in_radius(me, target_pos, 400, true) >= 2
		local cc_ok = cc_rem > 0 or root_flying
		local safe_hp = Core.hp_percent(me) > 25 or (Core.hp_percent(target) <= 40 and cc_rem > 0)
		if safe_hp and (cc_ok or (not own_cc_ready and (slowed or clump_ok))) then
			if Items.try_meteor_or_starforge(me, target, now, cc_rem, root_flying, false) then
				return true
			end
		end

		for _, push_name in ipairs({ "item_hurricane_pike", "item_force_staff", "item_caduceus" }) do
			if Core.item_on(push_name) then
				local push_item = Core.get_item(me, push_name)
				if Core.can_item(me, push_item) then
					local mode = ui.hurricane_mode:Get()
					if mode == 0 then
						if can_target and dist <= Core.true_cast_range(me, push_item, 550) + 20 and cast_tgt(push_name) then
							combat.target_push_until = now + 0.55
							combat.target_push_target = tid
							return true
						end
					elseif mode == 1 and dist >= 420 and not Core.is_in_forced_motion(me, now) then
						local my_pos = Entity.GetAbsOrigin(me)
						local t_pos = Entity.GetAbsOrigin(target)
						local fwd = Entity.GetRotation(me):GetForward()
						if my_pos and t_pos and fwd then
							local dx, dy = t_pos.x - my_pos.x, t_pos.y - my_pos.y
							local len = math.sqrt(dx * dx + dy * dy)
							if len > 1 and (fwd.x * (dx / len) + fwd.y * (dy / len)) >= 0.78 then
								Ability.CastTarget(push_item, me)
								combat.push_until = now + 0.55
								Core.delay_order(now, push_item, 0.06)
								Core.log("item: " .. push_name .. " (chase)")
								return true
							end
						end
					end
				end
			end
		end
	end

	if can_cc and not NPC.HasModifier(target, "modifier_spirit_breaker_planar_pocket") and cast_tgt("item_abyssal_blade", 80) then
		return true
	end

	if Core.item_on("item_manta") and NPC.IsSilenced(me) then
		local manta = Core.get_item(me, "item_manta")
		if Core.can_item(me, manta) then
			Ability.CastNoTarget(manta)
			Core.delay_order(now, manta, 0.08)
			return true
		end
	end

	if Core.item_on("item_mjollnir") and not NPC.HasModifier(me, "modifier_item_mjollnir_static") then
		local mj = Core.get_item(me, "item_mjollnir")
		if Core.can_item(me, mj) then
			Ability.CastTarget(mj, me)
			Core.delay_order(now, mj, 0.08)
			return true
		end
	end

	local cyclone_mod = NPC.GetModifier(target, "modifier_eul_cyclone") or NPC.GetModifier(target, "modifier_wind_waker")
	local cyclone_rem = cyclone_mod and ((Modifier.GetDieTime(cyclone_mod) or 0) - now) or 0
	if cyclone_rem >= 1.9 and cyclone_rem <= 2.7 then
		if Items.try_meteor_or_starforge(me, target, now, cyclone_rem, false, true) then
			return true
		end
	end

	return false
end

function Items.try_pull_escape_items(me, dest, now)
	if NPC.HasState(me, Config.S.MODIFIER_STATE_MUTED) or not dest then return false end
	local my_pos = Entity.GetAbsOrigin(me)
	local d_dest = Core.dist_xy(my_pos.x, my_pos.y, dest.x, dest.y)
	if d_dest < 180 then return false end

	local function cast_nt(name)
		if not Core.item_on(name) then return false end
		local item = Core.get_item(me, name)
		if not Core.can_item(me, item) then return false end
		Ability.CastNoTarget(item)
		Core.delay_order(now, item, 0.08)
		Core.log("pull item: " .. name)
		return true
	end

	local function cast_self(name)
		if not Core.item_on(name) then return false end
		local item = Core.get_item(me, name)
		if not Core.can_item(me, item) then return false end
		Ability.CastTarget(item, me)
		Core.delay_order(now, item, 0.08)
		Core.log("pull item: " .. name)
		return true
	end

	local near_enemies = #Core.enemies_in_radius(me, my_pos, 850, true)
	local close_enemies = #Core.enemies_in_radius(me, my_pos, 700, true)
	local my_hp = Core.hp_percent(me)
	local controlled = NPC.IsSilenced(me) or NPC.HasState(me, Config.S.MODIFIER_STATE_ROOTED)
	local threat = near_enemies > 0 or my_hp <= 75
	local bkb_threat = controlled or close_enemies >= 2 or my_hp <= 60
	local dispel_threat = controlled or my_hp <= 60
	if bkb_threat and not Core.is_immune(me) then
		if cast_nt("item_black_king_bar") then return true end
		if cast_nt("item_minotaur_horn") then return true end
	end

	if dispel_threat and cast_self("item_disperser") then return true end
	if dispel_threat and cast_nt("item_manta") then return true end
	if cast_nt("item_phase_boots") then return true end
	if cast_nt("item_boots_of_bearing") then return true end
	if cast_nt("item_ancient_janggo") then return true end
	if cast_nt("item_crellas_crozier") then return true end
	if cast_nt("item_kobold_cup") then return true end
	if threat and cast_nt("item_ash_legion_shield") then return true end
	if threat and cast_nt("item_idol_of_screeauk") then return true end

	local fwd = Entity.GetRotation(me):GetForward()
	if fwd and d_dest >= 250 and not Core.is_in_forced_motion(me, now) then
		local dx, dy = (dest.x - my_pos.x) / d_dest, (dest.y - my_pos.y) / d_dest
		if (fwd.x * dx + fwd.y * dy) >= 0.82 then
			for _, push_name in ipairs({ "item_hurricane_pike", "item_force_staff", "item_caduceus" }) do
				if cast_self(push_name) then
					combat.push_until = now + 0.55
					return true
				end
			end
		end
	end

	if threat and cast_nt("item_silver_edge") then return true end
	if threat and cast_nt("item_invis_sword") then return true end
	if threat and cast_self("item_solar_crest") then return true end
	if threat and cast_nt("item_guardian_greaves") then return true end
	if threat and cast_nt("item_mekansm") then return true end
	if threat and cast_nt("item_pipe") then return true end
	if threat and cast_nt("item_crimson_guard") then return true end

	return false
end

function Items.is_meteor_active(me, now)
	if now < combat.meteor_guard_until then return true end
	for _, mname in ipairs({ "item_starforge", "item_meteor_hammer" }) do
		local it = Core.get_item(me, mname)
		if it and Ability.IsChannelling(it) then
			return true
		end
	end
	return false
end

local Units = {}

function Units.control(me, target, now)
	if now < combat.next_units then return end
	combat.next_units = now + 0.15

	local player = Players.GetLocal()
	if not player then return end
	local player_id = Player.GetPlayerID(player)
	local search_r = ui.units_search_range:Get()

	if not target then
		if ui.no_target_move:Get() == 1 and ui.move_to_cursor:Get() then
			local cursor = Input.GetWorldCursorPos()
			if cursor then
				local all = NPCs.GetAll()
				for i = 1, #all do
					local u = all[i]
					if u ~= me and Entity.IsAlive(u) and Entity.IsSameTeam(me, u)
						and not NPC.IsCourier(u)
						and Entity.IsControllableByPlayer(u, player_id)
						and NPC.GetUnitName(u) ~= "npc_dota_bex_tendril"
						and Core.dist_entities(me, u) <= search_r then
						Player.PrepareUnitOrders(
							player, Config.U.DOTA_UNIT_ORDER_MOVE_TO_POSITION, nil, cursor,
							nil, Config.I.DOTA_ORDER_ISSUER_PASSED_UNIT_ONLY, u,
							false, false, false, false, "bex_unit_cursor", false
						)
					end
				end
			end
		end
		return
	end

	local is_hero = Entity.IsHero(target)
	local is_ill = NPC.IsIllusion(target)
	if is_hero and not is_ill and not ui.units_in_combo:Get("Heroes") then return end
	if is_ill and not ui.units_in_combo:Get("Illusions") then return end
	if not is_hero and not is_ill and not ui.units_in_combo:Get("Creeps") then return end

	local target_pos = Entity.GetAbsOrigin(target)
	local all = NPCs.GetAll()
	local blockers = {}

	for i = 1, #all do
		local u = all[i]
		if u ~= me and Entity.IsAlive(u) and Entity.IsSameTeam(me, u)
			and not NPC.IsCourier(u)
			and Entity.IsControllableByPlayer(u, player_id)
			and Core.dist_entities(target, u) <= search_r then
			local uname = NPC.GetUnitName(u)
			if uname == "npc_dota_bex_tendril" then
				local uid = Entity.GetIndex(u)
				local strike = NPC.GetAbility(u, "bex_tendril_strike")
				if strike and not Core.is_immune(target) and now >= (combat.unit_cd[uid] or 0)
					and Ability.IsCastable(strike, 0) and Core.dist_entities(u, target) <= 800 + (NPC.GetHullRadius(target) or 24) then
					local aim = Core.predict_pos(target, 0.36 + Core.latency()) or target_pos
					Ability.CastPosition(strike, aim)
					combat.unit_cd[uid] = now + 0.5
				end
			else
				local cast_done = false
				local uid = Entity.GetIndex(u)
				if now >= (combat.unit_cd[uid] or 0) then
					for idx = 0, 5 do
						local ab = NPC.GetAbilityByIndex(u, idx)
						if ab and Core.can_ability(u, ab) then
							local aname = Ability.GetName(ab)
							if ui.unit_abilities:Get(aname) then
								local beh = Ability.GetBehavior(ab, false) or 0
								local tteam = Ability.GetTargetTeam(ab, false) or 0
								local d = Core.dist_entities(u, target)
								if (beh & Enum.AbilityBehavior.DOTA_ABILITY_BEHAVIOR_NO_TARGET) ~= 0 then
									if d <= Core.special(ab, "radius", 250) then
										Ability.CastNoTarget(ab)
										combat.unit_cd[uid] = now + 0.5
										cast_done = true
										break
									end
								elseif (beh & Enum.AbilityBehavior.DOTA_ABILITY_BEHAVIOR_POINT) ~= 0 then
									if d <= Core.true_cast_range(u, ab, 600) then
										local aim = Core.predict_pos(target, 0.25 + Core.latency()) or target_pos
										Ability.CastPosition(ab, aim)
										combat.unit_cd[uid] = now + 0.5
										cast_done = true
										break
									end
								elseif (tteam & Enum.TargetTeam.DOTA_UNIT_TARGET_TEAM_FRIENDLY) ~= 0 then
									if Core.dist_entities(u, me) <= Core.true_cast_range(u, ab, 600) then
										if aname ~= "forest_troll_high_priest_heal" or Core.hp_percent(me) < 95 then
											Ability.CastTarget(ab, me)
											combat.unit_cd[uid] = now + 0.5
											cast_done = true
											break
										end
									end
								elseif d <= Core.true_cast_range(u, ab, 600) then
									Ability.CastTarget(ab, target)
									combat.unit_cd[uid] = now + 0.5
									cast_done = true
									break
								end
							end
						end
					end
				end
				if not cast_done then
					blockers[#blockers + 1] = u
				end
			end
		end
	end

	local count = #blockers
	if count == 0 then return end
	local use_block = ui.bodyblock:Get()
	local surround = ui.surround_enemy:Get() and count >= 4 and (Core.is_hard_disabled(target) or Core.is_immobilized(target))
	local fwd = Entity.GetRotation(target):GetForward()
	local pred_pos = Core.predict_pos(target, 0.25 + Core.latency()) or target_pos

	for i = 1, count do
		local u = blockers[i]
		if not Core.is_casting_phase(u) and not NPC.IsChannellingAbility(u) then
			local d_target = Core.dist_entities(u, target)
			if use_block and surround and d_target <= 320 then
				local angle = ((i - 1) / count) * math.pi * 2
				local spot = Vector(pred_pos.x + math.cos(angle) * 75, pred_pos.y + math.sin(angle) * 75, pred_pos.z)
				local ux, uy = Entity.GetAbsOriginXYZ(u)
				if ux and Core.dist_xy(ux, uy, spot.x, spot.y) > 45 then
					Player.PrepareUnitOrders(
						player, Config.U.DOTA_UNIT_ORDER_MOVE_TO_POSITION, nil, spot,
						nil, Config.I.DOTA_ORDER_ISSUER_PASSED_UNIT_ONLY, u,
						false, false, false, false, "bex_unit_surround", false
					)
				else
					Player.PrepareUnitOrders(
						player, Config.U.DOTA_UNIT_ORDER_ATTACK_TARGET, target, Vector(0, 0, 0),
						nil, Config.I.DOTA_ORDER_ISSUER_PASSED_UNIT_ONLY, u,
						false, false, false, false, "bex_unit_attack", false
					)
				end
			elseif use_block and NPC.IsRunning(target) and fwd and d_target <= 260 then
				local ahead = Vector(pred_pos.x + fwd.x * 95, pred_pos.y + fwd.y * 95, pred_pos.z)
				local ux, uy = Entity.GetAbsOriginXYZ(u)
				if ux and Core.dist_xy(ux, uy, ahead.x, ahead.y) > 55 then
					Player.PrepareUnitOrders(
						player, Config.U.DOTA_UNIT_ORDER_MOVE_TO_POSITION, nil, ahead,
						nil, Config.I.DOTA_ORDER_ISSUER_PASSED_UNIT_ONLY, u,
						false, false, false, false, "bex_unit_block", false
					)
				else
					Player.PrepareUnitOrders(
						player, Config.U.DOTA_UNIT_ORDER_ATTACK_TARGET, target, Vector(0, 0, 0),
						nil, Config.I.DOTA_ORDER_ISSUER_PASSED_UNIT_ONLY, u,
						false, false, false, false, "bex_unit_attack", false
					)
				end
			else
				Player.PrepareUnitOrders(
					player, Config.U.DOTA_UNIT_ORDER_ATTACK_TARGET, target, Vector(0, 0, 0),
					nil, Config.I.DOTA_ORDER_ISSUER_PASSED_UNIT_ONLY, u,
					false, false, false, false, "bex_unit_attack", false
				)
			end
		end
	end
end

local Orbwalker = {}

function Orbwalker.real_time_to_face(me, target_pos)
	local face = Core.time_to_face(me, target_pos)
	if NPC.IsTurning(me) then
		face = face + Core.tick_interval()
	end
	return math.max(face, 0) + Core.io_delay(Config.U.DOTA_UNIT_ORDER_ATTACK_TARGET)
end

function Orbwalker.damage_return_safe(me, target, now)
	local nightmare = NPC.GetModifier(target, "modifier_bane_nightmare")
	if nightmare and not Entity.IsSameTeam(me, Modifier.GetCaster(nightmare) or me) then
		local nm_rem = (Modifier.GetDieTime(nightmare) or 0) - now
		local imm_rem = Core.state_remaining(me, { Config.S.MODIFIER_STATE_DEBUFF_IMMUNE })
		if imm_rem < nm_rem then
			return false
		end
	end
	if NPC.HasModifier(target, "modifier_abaddon_borrowed_time") then
		return false
	end
	if not ui.combo_in_reflect:Get() and NPC.HasAnyModifier(target, Config.DAMAGE_RETURN_MODIFIERS) then
		return false
	end
	return true
end

function Orbwalker.on_animation_end(data)
	if state.hero and data and data.unit == state.hero then
		combat.await_attack_until = 0
		combat.next_move = 0
		combat.next_attack = 0
	end
end

function Orbwalker.on_projectile(data)
	if not data or not state.hero or data.source ~= state.hero then return end
	local is_bex_atk = data.isAttack
		or (data.name and data.name:find("bex_attack", 1, true) ~= nil)
		or (data.fullName and data.fullName:find("bex_attack", 1, true) ~= nil)
	if is_bex_atk then
		combat.await_attack_until = 0
		combat.next_move = 0
	end
end

function Orbwalker.step(me, target, now)
	local player = Players.GetLocal()
	if not player then return end

	if not target then
		combat.await_attack_until = 0
		if ui.no_target_move:Get() == 1 and ui.move_to_cursor:Get() and now >= combat.next_move then
			local cursor = Input.GetWorldCursorPos()
			if cursor then
				Player.PrepareUnitOrders(
					player, Config.U.DOTA_UNIT_ORDER_MOVE_TO_POSITION, nil, cursor,
					nil, Config.I.DOTA_ORDER_ISSUER_PASSED_UNIT_ONLY, me,
					false, false, false, false, "bex_move_cursor", false
				)
				combat.next_move = now + 0.12
			end
		end
		return
	end

	local atk_range = NPC.GetAttackRange(me) + NPC.GetAttackRangeBonus(me)
	local dist = Core.dist_entities(me, target)
	local target_pos = Entity.GetAbsOrigin(target)
	if not target_pos or not Entity.IsAlive(target) or dist > atk_range + 80 then
		combat.await_attack_until = 0
	end

	if Core.is_ethereal(me) or Core.is_ethereal(target) then
		combat.await_attack_until = 0
		if ui.hit_and_run:Get() and ui.move_style:Get() ~= 0 and now >= combat.next_move and now >= combat.next_order then
			local cursor = Input.GetWorldCursorPos()
			local my_pos = Entity.GetAbsOrigin(me)
			if cursor and my_pos and Core.dist_xy(my_pos.x, my_pos.y, cursor.x, cursor.y) >= ui.min_move_distance:Get() then
				Player.PrepareUnitOrders(
					player, Config.U.DOTA_UNIT_ORDER_MOVE_TO_POSITION, nil, cursor,
					nil, Config.I.DOTA_ORDER_ISSUER_PASSED_UNIT_ONLY, me,
					false, false, false, false, "bex_ethereal_move", false
				)
				combat.next_move = now + 0.1
			end
		end
		return
	end

	local safe_reflect = Orbwalker.damage_return_safe(me, target, now)
	local invis_block = Core.blocked_by_invis(me)
	local can_atk = ui.auto_attack:Get() and safe_reflect and not invis_block and not NPC.HasState(me, Config.S.MODIFIER_STATE_DISARMED)
	local spa = math.max(0.25, NPC.GetSecondsPerAttack(me, false) or 1.2)
	local pike_buff = NPC.GetModifier(me, "modifier_item_hurricane_pike_range") ~= nil

	if pike_buff and ui.hurricane_mode:Get() == 0 then
		if can_atk and now >= combat.next_attack and now >= combat.next_order then
			Player.PrepareUnitOrders(
				player, Config.U.DOTA_UNIT_ORDER_ATTACK_TARGET, target, Vector(0, 0, 0),
				nil, Config.I.DOTA_ORDER_ISSUER_PASSED_UNIT_ONLY, me,
				false, false, false, false, "bex_pike_attack", false
			)
			combat.next_attack = now + spa * 0.8
		end
		return
	end

	local phase_left = Core.attack_phase_left(me)
	if phase_left > 0 then
		if not safe_reflect then
			Player.HoldPosition(player, me)
		end
		return
	end

	local cd_left = Core.attack_cd_left(me)
	local ttf = Orbwalker.real_time_to_face(me, target_pos)
	local ready_to_atk = (cd_left <= 0 or cd_left <= ttf) and now >= combat.next_attack and now >= combat.await_attack_until

	if can_atk and ready_to_atk and now >= combat.next_order and dist <= atk_range + 20 then
		Player.PrepareUnitOrders(
			player, Config.U.DOTA_UNIT_ORDER_ATTACK_TARGET, target, Vector(0, 0, 0),
			nil, Config.I.DOTA_ORDER_ISSUER_PASSED_UNIT_ONLY, me,
			false, false, false, false, "bex_attack", false
		)
		local atk_point = spa * (0.45 / 1.7)
		local release_time = atk_point + ttf + 0.06
		combat.next_attack = now + spa
		combat.await_attack_until = now + release_time
		combat.next_move = combat.await_attack_until
		return
	end

	if not ui.hit_and_run:Get() or now < combat.await_attack_until or now < combat.next_move or now < combat.next_order then
		return
	end
	if NPC.IsChannellingAbility(me) or NPC.HasState(me, Config.S.MODIFIER_STATE_ROOTED) then return end

	local move_style = ui.move_style:Get()
	if move_style == 0 then return end
	local my_pos = Entity.GetAbsOrigin(me)
	if not my_pos then return end

	local dest
	if move_style == 2 then
		dest = Input.GetWorldCursorPos()
	else
		local keep_dist = atk_range * (ui.keep_distance:Get() / 100)
		local dx, dy = my_pos.x - target_pos.x, my_pos.y - target_pos.y
		local len = math.max(1, math.sqrt(dx * dx + dy * dy))
		local nx, ny = dx / len, dy / len
		if ui.kiting:Get() and dist < keep_dist - 35 then
			dest = Vector(target_pos.x + nx * keep_dist, target_pos.y + ny * keep_dist, target_pos.z)
		elseif dist > keep_dist + 35 then
			dest = Vector(target_pos.x + nx * math.max(120, keep_dist - 40), target_pos.y + ny * math.max(120, keep_dist - 40), target_pos.z)
		end
	end

	if dest and Core.dist_xy(my_pos.x, my_pos.y, dest.x, dest.y) >= ui.min_move_distance:Get() then
		Player.PrepareUnitOrders(
			player, Config.U.DOTA_UNIT_ORDER_MOVE_TO_POSITION, nil, dest,
			nil, Config.I.DOTA_ORDER_ISSUER_PASSED_UNIT_ONLY, me,
			false, false, false, false, "bex_hnr_move", false
		)
		combat.next_move = now + 0.1
	end
end

local Visuals = {
	fonts = {},
	anim = {},
	lethal_state = {},
	particles = {},
	text_size_cache = {},
	hud_cache = { ready = false, at = 0, w = 0, h = 0, ab_count = 0, abilities = {}, items = {}, neutral = nil },
}

function Visuals.ease_out_quart(t)
	return 1 - (1 - t) ^ 4
end

function Visuals.animate(key, active, speed, min_v, max_v)
	min_v = min_v or 0
	max_v = max_v or 1
	speed = speed or 6
	local dt = math.min(0.1, GlobalVars.GetAbsFrameTime and GlobalVars.GetAbsFrameTime() or 0.016)
	local cur = Visuals.anim[key]
	if cur == nil then
		cur = active and max_v or min_v
	end
	local step = (max_v - min_v) * speed * dt
	if active then
		cur = math.min(max_v, cur + step)
	else
		cur = math.max(min_v, cur - step)
	end
	Visuals.anim[key] = cur
	return cur
end

function Visuals.theme()
	return {
		primary = Menu.Style("primary") or Color(216, 152, 152, 255),
		text = Menu.Style("primary_widgets_text") or Color(235, 235, 240, 255),
		text_active = Menu.Style("active_widgets_text") or Color(255, 255, 255, 255),
		bg = Menu.Style("main_background") or Color(16, 16, 20, 235),
		popup = Menu.Style("popup_background") or Color(20, 20, 26, 240),
		border = Menu.Style("popup_border") or Menu.Style("outline") or Color(60, 62, 72, 210),
		sep = Menu.Style("separator") or Menu.Style("outline") or Color(60, 62, 72, 140),
		btn_bg = Menu.Style("button_background") or Menu.Style("primary") or Color(55, 50, 56, 180),
		btn_active = Menu.Style("button_active_background") or Menu.Style("primary") or Color(216, 152, 152, 220),
		active = Menu.Style("indication_active") or Color(76, 232, 102, 255),
		inactive = Menu.Style("indication_inactive") or Color(224, 88, 88, 255),
		hp_enemy = Menu.Style("healthbar_enemy") or Color(235, 76, 76, 255),
	}
end

function Visuals.font(name, weight)
	local key = name .. ":" .. tostring(weight)
	local f = Visuals.fonts[key]
	if not f then
		f = Render.LoadFont(name, Enum.FontCreate.FONTFLAG_ANTIALIAS, weight or 500)
		Visuals.fonts[key] = f
	end
	return f
end

function Visuals.destroy_particle(slot)
	local entry = Visuals.particles[slot]
	if entry and entry.index then
		Particle.Destroy(entry.index)
		Visuals.particles[slot] = nil
	end
end

function Visuals.destroy_all_particles()
	for k, entry in pairs(Visuals.particles) do
		if entry and entry.index then
			Particle.Destroy(entry.index)
		end
		Visuals.particles[k] = nil
	end
end

function Visuals.update_line_particle(me, target_pos, color)
	local style_index = ui.target_ind_style:Get()
	local path = Config.COMBO_LINE_PATHS[style_index]
	if not path then
		Visuals.destroy_particle("target_line")
		return
	end
	local entry = Visuals.particles.target_line
	if entry and entry.path ~= path then
		Visuals.destroy_particle("target_line")
		entry = nil
	end
	if not entry then
		local idx = Particle.Create(path, Enum.ParticleAttachment.PATTACH_WORLDORIGIN, me)
		if not idx or idx == 0 then return end
		entry = { index = idx, path = path }
		Visuals.particles.target_line = entry
	end
	local lift = Vector(0, 0, Config.LINE_HEIGHT)
	local from_pos = Entity.GetAbsOrigin(me) + lift
	local to_pos = target_pos + lift
	if style_index == 1 then
		Particle.SetControlPoint(entry.index, 2, from_pos)
		Particle.SetControlPoint(entry.index, 5, Vector(color.r, color.g, color.b))
		Particle.SetControlPoint(entry.index, 6, Vector(1, 0, 0))
		Particle.SetControlPoint(entry.index, 7, to_pos)
	else
		Particle.SetControlPoint(entry.index, 0, from_pos)
		Particle.SetControlPoint(entry.index, 1, to_pos)
		Particle.SetControlPoint(entry.index, 3, Vector(color.r, color.g, color.b))
		Particle.SetControlPoint(entry.index, 4, Vector(0, color.a, 0))
	end
end

function Visuals.update_mark_particle(target, color)
	local mark_index = ui.target_ind_effect:Get()
	local path = Config.TARGET_MARK_PATHS[mark_index]
	if not path then
		Visuals.destroy_particle("target_mark")
		return
	end
	local target_index = Entity.GetIndex(target)
	local entry = Visuals.particles.target_mark
	if entry and (entry.path ~= path or entry.target_index ~= target_index) then
		Visuals.destroy_particle("target_mark")
		entry = nil
	end
	if not entry then
		local idx = Particle.Create(path, Enum.ParticleAttachment.PATTACH_POINT_FOLLOW, target)
		if not idx or idx == 0 then return end
		Particle.SetControlPointEnt(idx, 1, target, Enum.ParticleAttachment.PATTACH_POINT_FOLLOW, "attach_hitloc", Vector(0, 0, 0), false)
		entry = { index = idx, path = path, target_index = target_index }
		Visuals.particles.target_mark = entry
	end
	Particle.SetControlPoint(entry.index, 2, Vector(color.r, color.g, color.b))
	Particle.SetControlPoint(entry.index, 3, Vector(0, color.a, 0))
end

function Visuals.update_radius_circle(slot, entity, style_idx, radius, color)
	local spec = Config.RADIUS_STYLES[style_idx]
	local entry = Visuals.particles[slot]
	if not spec or not entity or not Entity.IsAlive(entity) or not radius or radius <= 0 then
		Visuals.destroy_particle(slot)
		return
	end
	if entry and (entry.path ~= spec.path or entry.entity ~= entity) then
		Visuals.destroy_particle(slot)
		entry = nil
	end
	if not entry then
		local idx = Particle.Create(spec.path, Enum.ParticleAttachment.PATTACH_ABSORIGIN_FOLLOW, entity)
		if not idx or idx == 0 then return end
		entry = { index = idx, path = spec.path, entity = entity }
		Visuals.particles[slot] = entry
	end
	local final_r = math.max(10, radius + spec.add)
	Particle.SetControlPoint(entry.index, 0, Entity.GetAbsOrigin(entity))
	Particle.SetControlPoint(entry.index, 1, Vector(final_r, 1, 1))
	Particle.SetControlPoint(entry.index, 2, Vector(color.r, color.g, color.b))
	Particle.SetControlPoint(entry.index, 3, Vector(color.a, 0, 0))
end

function Visuals.update_range_displays(me)
	if not ui.enabled:Get() or not me or not Entity.IsAlive(me) then
		Visuals.destroy_particle("range_blink")
		Visuals.destroy_particle("range_shriek")
		Visuals.destroy_particle("range_cosmic")
		Visuals.destroy_particle("range_ult")
		return
	end
	local style_idx = ui.range_style:Get() + 1
	local color = ui.range_color:Get()

	local blink_r = 0
	if ui.range_displays:Get("Blink") then
		local blink = Core.get_item(me, "item_blink")
		if blink then blink_r = Core.special(blink, "blink_range", 1200) end
	end
	Visuals.update_radius_circle("range_blink", me, style_idx, blink_r, color)

	local shriek_r = 0
	if ui.range_displays:Get("Shriek") then
		local ab = NPC.GetAbility(me, "bex_shriek")
		if ab and Ability.GetLevel(ab) > 0 then
			local beh = Ability.GetBehavior(ab, false) or 0
			if (beh & Enum.AbilityBehavior.DOTA_ABILITY_BEHAVIOR_NO_TARGET) ~= 0 then
				shriek_r = Core.special(ab, "radial_blast_radius", 550)
			else
				shriek_r = Core.true_cast_range(me, ab, 1100)
			end
		end
	end
	Visuals.update_radius_circle("range_shriek", me, style_idx, shriek_r, color)

	local cosmic_r = 0
	if ui.range_displays:Get("Cosmic Horrors") then
		local ab = NPC.GetAbility(me, "bex_cosmic_horrors")
		if ab and Ability.GetLevel(ab) > 0 then
			cosmic_r = Core.true_cast_range(me, ab, 900)
		end
	end
	Visuals.update_radius_circle("range_cosmic", me, style_idx, cosmic_r, color)

	local ult_r = 0
	if ui.range_displays:Get("Howling Mass") then
		local ab = NPC.GetAbility(me, "bex_engorge")
		if ab and not Ability.IsHidden(ab) and Ability.GetLevel(ab) > 0 then
			ult_r = Core.special(ab, "radius", 350)
		end
	end
	Visuals.update_radius_circle("range_ult", me, style_idx, ult_r, color)
end

function Visuals.update_target_particle(me, active_target)
	if not ui.enabled:Get() or not ui.target_indicator:Get()
		or not ui.combo_key:IsDown()
		or not me or not Entity.IsAlive(me)
		or not active_target or not Entity.IsAlive(active_target)
		or Entity.IsDormant(active_target) then
		Visuals.destroy_particle("target_line")
		Visuals.destroy_particle("target_mark")
		return
	end
	local color = ui.target_ind_color:Get()
	local target_pos = Entity.GetAbsOrigin(active_target)
	Visuals.update_line_particle(me, target_pos, color)
	Visuals.update_mark_particle(active_target, color)
end

function Visuals.calc_combo_damage(me, enemy)
	if not me or not enemy or not Entity.IsAlive(enemy) then return 0 end
	if NPC.HasState(enemy, Config.S.MODIFIER_STATE_INVULNERABLE)
		or NPC.HasState(enemy, Config.S.MODIFIER_STATE_OUT_OF_GAME)
		or Core.is_immune(enemy) then
		return 0
	end

	local total_magic = 0
	local cosmic = NPC.GetAbility(me, "bex_cosmic_horrors")
	if Core.spell_on("bex_cosmic_horrors") and Core.can_exec(cosmic) then
		total_magic = total_magic + Core.special(cosmic, "damage", 0)
	end
	local grasp = NPC.GetAbility(me, "bex_eldritch_grasp")
	if Core.spell_on("bex_eldritch_grasp") and Core.can_exec(grasp) then
		local gd = Core.special(grasp, "damage", 0)
		if gd <= 0 then
			gd = Core.special(grasp, "damage_per_second", 0) * Core.special(grasp, "duration", 1)
		end
		total_magic = total_magic + gd
	end
	local shriek = NPC.GetAbility(me, "bex_shriek")
	if Core.spell_on("bex_shriek") and Core.can_exec(shriek) then
		local sd = Core.special(shriek, "damage", 0)
		if sd <= 0 then
			sd = Core.special(shriek, "damage_per_second", 0) * Core.special(shriek, "channel_duration", 1.5)
		end
		total_magic = total_magic + sd
	end
	local tendril = NPC.GetAbility(me, "bex_tendril")
	if Core.spell_on("bex_tendril") and Core.can_exec(tendril) then
		total_magic = total_magic + Core.special(tendril, "damage", 0)
	end
	local engorge = NPC.GetAbility(me, "bex_engorge")
	if Core.spell_on("bex_engorge") and Core.can_exec(engorge) then
		total_magic = total_magic + Core.special(engorge, "damage", 0)
	end

	local dagon = Core.get_item(me, "item_dagon")
	if Core.item_on("item_dagon") and dagon and Core.can_exec(dagon) then
		total_magic = total_magic + Core.special(dagon, "damage", 400)
	end
	local eb = Core.get_item(me, "item_ethereal_blade")
	local eb_ready = Core.item_on("item_ethereal_blade") and eb and Core.can_exec(eb)
	if eb_ready then
		local base = Core.special(eb, "blast_damage_base", 50)
		local stat_mult = Core.special(eb, "blast_stat_multiplier", 1)
		local stats = (Hero.GetStrengthTotal(me) or 0) + (Hero.GetAgilityTotal(me) or 0) + (Hero.GetIntellectTotal(me) or 0)
		total_magic = total_magic + base + stat_mult * stats
	end
	local shiva = Core.get_item(me, "item_shivas_guard")
	if Core.item_on("item_shivas_guard") and shiva and Core.can_exec(shiva) then
		total_magic = total_magic + Core.special(shiva, "blast_damage", 0)
	end
	local bg = Core.get_item(me, "item_blood_grenade")
	if Core.item_on("item_blood_grenade") and bg and Core.can_exec(bg) then
		total_magic = total_magic + Core.special(bg, "impact_damage", 50)
	end
	local bs = Core.get_item(me, "item_bloodslinger")
	if Core.item_on("item_bloodslinger") and bs and Core.can_exec(bs) then
		total_magic = total_magic + Core.special(bs, "impact_damage", 50)
	end
	local meteor = Core.get_item(me, "item_meteor_hammer")
	if Core.item_on("item_meteor_hammer") and meteor and Core.can_exec(meteor) then
		total_magic = total_magic + Core.special(meteor, "impact_damage_units", 150)
	end
	local starforge = Core.get_item(me, "item_starforge")
	if Core.item_on("item_starforge") and starforge and Core.can_exec(starforge) then
		local sf = Core.special(starforge, "impact_damage_units", 150)
		sf = sf + (Entity.GetMaxHealth(enemy) or 0) * Core.special(starforge, "impact_damage_units_pct_health", 15) / 100
		total_magic = total_magic + sf
	end
	local fsky = Core.get_item(me, "item_fallen_sky")
	if Core.item_on("item_fallen_sky") and fsky and Core.can_exec(fsky) then
		total_magic = total_magic + Core.special(fsky, "impact_damage_units", 150)
	end

	if total_magic <= 0 then return 0 end

	local amp_mul = 1
	if type(NPC.GetSpellAmplification) == "function" then
		local raw_amp = NPC.GetSpellAmplification(me)
		if type(raw_amp) == "number" and raw_amp > 0 then
			amp_mul = raw_amp
		end
	elseif type(NPC.GetBaseSpellAmp) == "function" then
		amp_mul = 1 + (NPC.GetBaseSpellAmp(me) or 0) / 100
	end

	local veil_mul = 1
	local veil = Core.get_item(me, "item_veil_of_discord")
	if not NPC.HasModifier(enemy, "modifier_item_veil_of_discord_debuff")
		and Core.item_on("item_veil_of_discord") and veil and Core.can_exec(veil) then
		veil_mul = 1 + Core.special(veil, "spell_amp", 16) / 100
	end

	local eb_mul = 1
	if eb_ready and not Core.is_ethereal(enemy) then
		eb_mul = 1 + Core.special(eb, "ethereal_damage_bonus", 40) / 100
	end

	local mres = 0.25
	if type(NPC.GetMagicalArmorValue) == "function" then
		mres = Core.clamp(NPC.GetMagicalArmorValue(enemy) or 0.25, -1, 0.99)
	end
	if mres >= 0.99 then return 0 end

	local dmg = total_magic * amp_mul * veil_mul * eb_mul * (1 - mres)
	if type(NPC.GetBarriers) == "function" then
		local barriers = NPC.GetBarriers(enemy)
		if barriers then
			local m_bar = barriers.magic and barriers.magic.current or 0
			local a_bar = barriers.all and barriers.all.current or 0
			dmg = dmg - m_bar - a_bar
		end
	end
	return math.max(0, dmg)
end

function Visuals.draw_lethal_indicator(me)
	if not ui.enabled:Get() or not ui.lethal_ind:Get() or not me or not Entity.IsAlive(me) then
		return
	end
	local enemies = Core.enemies_in_radius(me, Entity.GetAbsOrigin(me), 1800, true)
	if #enemies == 0 then return end

	local f_main = Visuals.font("MuseoSansEx", 600)
	local f_icon = Visuals.font("FontAwesomeEx", 400)
	local s = Render.ScreenSize().y / 1080
	local th = Visuals.theme()
	local lethal_col = ui.lethal_color:Get()
	local warn_col = ui.warn_color:Get()
	local font_sz = math.max(10, math.floor(11 * s + 0.5))

	for i = 1, #enemies do
		local enemy = enemies[i]
		if enemy and Entity.IsAlive(enemy) and not Entity.IsDormant(enemy) then
			local e_idx = Entity.GetIndex(enemy)
			local dmg = Visuals.calc_combo_damage(me, enemy) or 0
			local hp = Entity.GetHealth(enemy)
			local max_hp = math.max(1, Entity.GetMaxHealth(enemy))
			local final_hp = hp - dmg
			local is_lethal = dmg > 0 and final_hp <= 0
			local is_warn = (not is_lethal) and dmg > 0 and (final_hp / max_hp) <= 0.25
			local active = is_lethal or is_warn
			local st = Visuals.lethal_state[e_idx]
			if not st then
				st = { txt = "", lethal = false }
				Visuals.lethal_state[e_idx] = st
			end
			if active then
				st.lethal = is_lethal
				st.txt = is_lethal and L("bex_lethal_label") or string.format("-%d", math.floor(dmg + 0.5))
			end
			local alpha = Visuals.ease_out_quart(Visuals.animate("lethal_" .. e_idx, active, 7.0, 0, 1))
			if alpha > 0.02 and st.txt ~= "" then
				local base_pos = Entity.GetAbsOrigin(enemy)
				if base_pos then
					local hbo = NPC.GetHealthBarOffset(enemy, true) or 160
					local sp, vis = Render.WorldToScreen(base_pos + Vector(0, 0, hbo))
					if vis then
						local col = st.lethal and lethal_col or warn_col
						local draw_col = Color(col.r, col.g, col.b, math.floor(col.a * alpha + 0.5))
						local bg_col = Color(th.bg.r, th.bg.g, th.bg.b, math.floor(215 * alpha + 0.5))
						local ts = Render.TextSize(f_main, font_sz, st.txt)
						local pw = ts.x + 24 * s
						local ph = ts.y + 6 * s
						local px = math.floor(sp.x - pw * 0.5 + 0.5)
						local py = math.floor(sp.y - 54 * s + 0.5)
						Render.FilledRect(Vec2(px, py), Vec2(px + pw, py + ph), bg_col, 4)
						Render.Rect(Vec2(px, py), Vec2(px + pw, py + ph), draw_col, 4, Enum.DrawFlags.None, 1)
						Render.Text(f_icon, font_sz, "\u{f714}", Vec2(px + 5 * s, py + 3 * s), draw_col)
						Render.Text(f_main, font_sz, st.txt, Vec2(px + 19 * s, py + 3 * s), draw_col)
					end
				end
			end
		end
	end
end

function Visuals.read_panel_bounds(panel)
	if not panel then return nil end
	local bounds = panel:GetBounds()
	if bounds and bounds.w and bounds.h and bounds.w > 8 and bounds.h > 8 then
		return { x = bounds.x, y = bounds.y, w = bounds.w, h = bounds.h }
	end
	return nil
end

function Visuals.panel_rect(panel_name, child_names)
	local panel = Panorama.GetPanelByName(panel_name, false)
	if not panel then return nil end
	if child_names then
		for i = 1, #child_names do
			local rect = Visuals.read_panel_bounds(panel:FindChildTraverse(child_names[i]))
			if rect then return rect end
		end
	end
	return Visuals.read_panel_bounds(panel)
end

function Visuals.refresh_hud_bounds(screen, ab_count)
	local hc = Visuals.hud_cache
	if hc.ready and hc.w == screen.x and hc.h == screen.y and hc.ab_count == ab_count then
		return
	end
	local now = GameRules.GetGameTime()
	if (now - hc.at) < 0.25 and hc.w == screen.x and hc.h == screen.y and hc.ab_count == ab_count then
		return
	end
	hc.at = now
	hc.w = screen.x
	hc.h = screen.y
	hc.ab_count = ab_count
	hc.abilities = {}
	hc.items = {}
	local found_item = false
	for i = 0, 5 do
		local rect = Visuals.panel_rect("inventory_slot_" .. i, { "ItemImage" })
		hc.items[i] = rect
		if rect then found_item = true end
	end
	hc.neutral = Visuals.panel_rect("inventory_neutral_slot", { "ItemImage" })
	local found_ab = false
	local top_row_y = hc.items[0] and hc.items[0].y or nil
	for i = 0, 6 do
		local rect = Visuals.panel_rect("Ability" .. i, { "AbilityImage", "AbilityButton" })
		if rect and top_row_y and rect.y < top_row_y - 20 then
			rect.y = top_row_y
			rect.h = rect.w
		end
		hc.abilities[i] = rect
		if rect then found_ab = true end
	end
	hc.ready = found_item and found_ab
end

function Visuals.cached_text_size(font, font_sz, txt)
	local key = font_sz .. ":" .. txt
	local ts = Visuals.text_size_cache[key]
	if not ts then
		ts = Render.TextSize(font, font_sz, txt)
		Visuals.text_size_cache[key] = ts
	end
	return ts
end

function Visuals.draw_pill(right_x, top_y, enabled, on_txt, off_txt, font_sz, scale, theme)
	local font = Visuals.font("MuseoSansEx", 700)
	local txt = enabled and on_txt or off_txt
	local ts = Visuals.cached_text_size(font, font_sz, txt)
	local pad_x = math.max(3, math.floor(3.5 * scale + 0.5))
	local pad_y = math.max(1, math.floor(1 * scale + 0.5))
	local w = math.floor(ts.x + pad_x * 2 + 0.5)
	local h = math.floor(ts.y + pad_y * 2 + 0.5)
	local x = math.floor(right_x - w + 0.5)
	local y = math.floor(top_y + 0.5)
	local r = math.max(2, math.floor(2.5 * scale + 0.5))
	local tc = enabled and theme.active or theme.inactive
	Render.FilledRect(Vec2(x, y), Vec2(x + w, y + h), Color(14, 16, 20, 225), r)
	Render.Rect(Vec2(x, y), Vec2(x + w, y + h), Color(0, 0, 0, 175), r, Enum.DrawFlags.None, 1)
	local tx = x + (w - ts.x) * 0.5
	local ty = y + (h - ts.y) * 0.5
	Render.Text(font, font_sz, txt, Vec2(tx, ty + 1), Color(0, 0, 0, 190))
	Render.Text(font, font_sz, txt, Vec2(tx, ty), tc)
	return { x = x, y = y, w = w, h = h }
end

function Visuals.draw_fallback_indicators(me)
	ui._indicator_hits = {}
	if not ui.enabled:Get() or not me or not Entity.IsAlive(me) or not Core.is_hero_selected(me) then
		return
	end
	local show_ab = ui.show_ability_ind:Get()
	local show_it = ui.show_item_ind:Get()
	if not show_ab and not show_it then return end

	local visible_abs = {}
	if show_ab then
		for idx = 0, 6 do
			local ab = NPC.GetAbilityByIndex(me, idx)
			if ab and not Ability.IsHidden(ab) then
				local name = Ability.GetName(ab)
				if name and name ~= "generic_hidden" then
					visible_abs[#visible_abs + 1] = { idx = idx, name = name }
				end
			end
		end
	end

	local screen = Render.ScreenSize()
	Visuals.refresh_hud_bounds(screen, #visible_abs)
	local s = screen.y / 1080
	local cx = screen.x * 0.5
	local on_txt = L("bex_ind_on")
	local off_txt = L("bex_ind_off")
	local font_sz = math.max(9, math.floor(11 * s + 0.5))
	local theme = Visuals.theme()
	local hc = Visuals.hud_cache

	if show_ab and #visible_abs > 0 then
		local count = #visible_abs
		local slot_w = (count >= 6 and 50 or (count == 5 and 56 or 60)) * s
		local gap = 5 * s
		local total_w = count * slot_w + (count - 1) * gap
		local start_x = cx - total_w * 0.5 - 14 * s
		local icon_y = screen.y - 134 * s
		for i = 1, count do
			local entry = visible_abs[i]
			if ui._spell_ids[entry.name] then
				local rect = hc.abilities[entry.idx] or { x = start_x + (i - 1) * (slot_w + gap), y = icon_y, w = slot_w, h = slot_w }
				local pill = Visuals.draw_pill(rect.x + rect.w - 2 * s, rect.y + 2 * s, Core.spell_on(entry.name), on_txt, off_txt, font_sz, s, theme)
				ui._indicator_hits[#ui._indicator_hits + 1] = { widget = ui.abilities, key = entry.name, pill = pill, icon = rect }
			end
		end
	end

	if show_it then
		local inv_x = cx + 188 * s
		local col_w = 58 * s
		local row_h = 44 * s
		local col_gap = 6 * s
		local row_gap = 4 * s
		local inv_y = screen.y - 138 * s
		for slot = 0, 5 do
			local item = NPC.GetItemByIndex(me, slot)
			if item then
				local key = Core.normalize_item_key(Ability.GetName(item))
				local widget = key and ui._item_owner[key] or nil
				if widget then
					local col = slot % 3
					local row = math.floor(slot / 3)
					local rect = hc.items[slot] or { x = inv_x + col * (col_w + col_gap), y = inv_y + row * (row_h + row_gap), w = col_w, h = row_h }
					local pill = Visuals.draw_pill(rect.x + rect.w - 2 * s, rect.y + 2 * s, Core.item_on(key), on_txt, off_txt, font_sz, s, theme)
					ui._indicator_hits[#ui._indicator_hits + 1] = { widget = widget, key = key, pill = pill, icon = rect }
				end
			end
		end
		local neutral = NPC.GetItemByIndex(me, 16)
		if neutral then
			local key = Core.normalize_item_key(Ability.GetName(neutral))
			local widget = key and ui._item_owner[key] or nil
			if widget then
				local rect = hc.neutral or { x = cx + 384 * s, y = screen.y - 116 * s, w = 42 * s, h = 42 * s }
				local pill = Visuals.draw_pill(rect.x + rect.w - 2 * s, rect.y + 2 * s, Core.item_on(key), on_txt, off_txt, font_sz, s, theme)
				ui._indicator_hits[#ui._indicator_hits + 1] = { widget = widget, key = key, pill = pill, icon = rect }
			end
		end
	end
end

function Visuals.handle_fallback_key(data)
	local pending = state.pending_key
	if data.event == Enum.EKeyEvent.EKeyEvent_KEY_UP and pending and pending.key == data.key then
		state.pending_key = nil
		if Core.is_bex_hero(state.hero) and ui.enabled:Get() and Core.is_hero_selected(state.hero) and not Input.IsInputCaptured() then
			local cx, cy = Input.GetCursorPos()
			local hits = ui._indicator_hits
			for i = 1, #hits do
				local hit = hits[i]
				if hit.widget == pending.widget and hit.key == pending.item_key then
					local matched = (pending.lmb and Core.point_in_rect(cx, cy, hit.pill))
						or (pending.mmb and (Core.point_in_rect(cx, cy, hit.pill) or Core.point_in_rect(cx, cy, hit.icon)))
					if matched then
						hit.widget:Set(hit.key, not hit.widget:Get(hit.key))
					end
					break
				end
			end
		end
		return false
	end
	if data.event ~= Enum.EKeyEvent.EKeyEvent_KEY_DOWN then return true end
	if not Core.is_bex_hero(state.hero) or not ui.enabled:Get() or not Core.is_hero_selected(state.hero) or Input.IsInputCaptured() then
		return true
	end
	local lmb = data.key == Enum.ButtonCode.KEY_MOUSE1 and ui.ind_lmb_toggle:Get()
	local mmb = data.key == Enum.ButtonCode.KEY_MOUSE3 and ui.ind_mmb_toggle:Get()
	if not lmb and not mmb then return true end
	local cx, cy = Input.GetCursorPos()
	local hits = ui._indicator_hits
	for i = 1, #hits do
		local hit = hits[i]
		local matched = (lmb and Core.point_in_rect(cx, cy, hit.pill))
			or (mmb and (Core.point_in_rect(cx, cy, hit.pill) or Core.point_in_rect(cx, cy, hit.icon)))
		if matched then
			state.pending_key = { key = data.key, widget = hit.widget, item_key = hit.key, lmb = lmb, mmb = mmb }
			return false
		end
	end
	return true
end

function Visuals.clear()
	Visuals.destroy_all_particles()
	Visuals.anim = {}
	Visuals.lethal_state = {}
	ui._indicator_hits = {}
	local hc = Visuals.hud_cache
	hc.ready = false
	hc.at = 0
	hc.w = 0
	hc.h = 0
	hc.ab_count = 0
	hc.abilities = {}
	hc.items = {}
	hc.neutral = nil
end

local PanoramaInd = {
	marker_class = "BexComboIndicator",
	cache = {},
	abilities = {},
	items = {},
	box_panels = {},
	all_labels = {},
	need_rebuild = true,
	need_refresh = true,
	prev_local_hud = false,
	swallow_key = nil,
	next_refresh = 0,
	ready = false,
}

function PanoramaInd.get_panel_cached(key, path)
	local cached = PanoramaInd.cache[key]
	if cached and cached:IsValid() then return cached end
	if type(Panorama.GetPanelByPath) ~= "function" then return nil end
	local panel = Panorama.GetPanelByPath(path, false)
	if panel and panel:IsValid() then
		PanoramaInd.cache[key] = panel
		return panel
	end
	PanoramaInd.cache[key] = nil
	return nil
end

function PanoramaInd.find_child_chain(root, names)
	local cur = root
	for i = 1, #names do
		if not cur or not cur:IsValid() then return nil end
		cur = cur:FindChild(names[i])
	end
	if cur and cur:IsValid() then return cur end
	return nil
end

function PanoramaInd.cursor_in_panel(cx, cy, panel)
	if not panel or not panel:IsValid() or not panel:IsVisible() then return false end
	local b = panel:GetBounds()
	if not b or not b.w or not b.h then return false end
	return cx >= b.x and cy >= b.y and cx <= b.x + b.w and cy <= b.y + b.h
end

function PanoramaInd.is_local_hero_hud(me)
	local center = PanoramaInd.get_panel_cached("center_block", Config.CENTER_BLOCK_PATH)
	if center and center:IsValid() and center:HasClass("IsLocalHero") then
		return true
	end
	return Core.is_hero_selected(me)
end

function PanoramaInd.create_label(hotkey_container, is_item)
	if type(Panorama.CreatePanel) ~= "function" then return nil end
	local count = hotkey_container:GetChildCount() or 0
	for i = 0, count - 1 do
		local child = hotkey_container:GetChild(i)
		if child and child:IsValid() and child:HasClass(PanoramaInd.marker_class) then
			local existing = child:FindChild("HotkeyText")
			if existing and existing:IsValid() then return existing end
		end
	end
	local panel = Panorama.CreatePanel("Panel", nil, hotkey_container, nil, nil)
	if not panel or not panel:IsValid() then return nil end
	local p_cls = PanoramaInd.marker_class .. " Reborn LowVisualQuality" .. (is_item and " ItemInventory" or "")
	panel:AddClasses(p_cls)
	panel:SetID("Hotkey")
	panel:SetStyle("horizontal-align: right;")
	panel:SetStyle("vertical-align: top;")
	local label = Panorama.CreatePanel("Label", nil, panel, nil, nil)
	if not label or not label:IsValid() then return nil end
	label:AddClasses("Reborn" .. (is_item and " ItemInventory" or ""))
	label:SetID("HotkeyText")
	if type(label.SetTextType) == "function" then
		label:SetTextType(2)
	end
	return label
end

function PanoramaInd.resolve_name(me, slot_idx, is_item)
	if not me then return nil end
	if is_item then
		local item = NPC.GetItemByIndex(me, slot_idx)
		return item and Core.normalize_item_key(Ability.GetName(item)) or nil
	end
	local ab = NPC.GetAbilityByIndex(me, slot_idx)
	if not ab or Ability.IsHidden(ab) then return nil end
	local name = Ability.GetName(ab)
	return (name and name ~= "generic_hidden") and name or nil
end

function PanoramaInd.hide_all()
	for i = 1, #PanoramaInd.all_labels do
		local lbl = PanoramaInd.all_labels[i]
		if lbl and lbl:IsValid() then
			lbl:SetVisible(false)
			local parent = lbl:GetParent()
			if parent and parent:IsValid() then
				parent:SetVisible(false)
			end
		end
	end
end

function PanoramaInd.reset()
	PanoramaInd.hide_all()
	PanoramaInd.cache = {}
	PanoramaInd.abilities = {}
	PanoramaInd.items = {}
	PanoramaInd.box_panels = {}
	PanoramaInd.all_labels = {}
	PanoramaInd.need_rebuild = true
	PanoramaInd.need_refresh = true
	PanoramaInd.prev_local_hud = false
	PanoramaInd.swallow_key = nil
	PanoramaInd.ready = false
end

function PanoramaInd.mark_dirty(rebuild)
	PanoramaInd.need_refresh = true
	if rebuild then PanoramaInd.need_rebuild = true end
	PanoramaInd.next_refresh = GameRules.GetGameTime() + Core.tick_interval() + 0.005
end

function PanoramaInd.rebuild(me)
	if type(Panorama.CreatePanel) ~= "function" then
		PanoramaInd.ready = false
		return
	end
	if not PanoramaInd.is_local_hero_hud(me) then return end
	local center = PanoramaInd.get_panel_cached("center_block", Config.CENTER_BLOCK_PATH)
	if not center then
		PanoramaInd.ready = false
		return
	end

	PanoramaInd.abilities = {}
	PanoramaInd.items = {}
	PanoramaInd.box_panels = {}
	PanoramaInd.all_labels = {}

	local ab_branch = center:FindChild("AbilitiesAndStatBranch")
	local ab_holder = ab_branch and ab_branch:GetChild(0)
	local ab_base = ab_holder and ab_holder:FindChild("abilities")
	if ab_base and ab_base:IsValid() then
		for slot = 0, 6 do
			local container = ab_base:FindChild("Ability" .. slot)
			if container and container:IsValid() then
				local hk = PanoramaInd.find_child_chain(container, { "ButtonAndLevel", "ButtonWithLevelUpTab", "HotkeyContainer" })
				local box = PanoramaInd.find_child_chain(container, { "ButtonAndLevel", "ButtonWithLevelUpTab", "ButtonWell", "ButtonSize" })
				if hk then
					local lbl = PanoramaInd.create_label(hk, false)
					if lbl then
						PanoramaInd.abilities[slot] = { label = lbl, panel = container }
						PanoramaInd.box_panels[lbl] = box or container
						PanoramaInd.all_labels[#PanoramaInd.all_labels + 1] = lbl
					end
				end
			end
		end
	end

	local inv_base = PanoramaInd.find_child_chain(center, { "inventory", "inventory_items", "InventoryContainer", "inventory_list_container" })
	if inv_base then
		for slot = 0, 5 do
			local row = inv_base:FindChild(slot < 3 and "inventory_list" or "inventory_list2")
			local container = row and row:FindChild("inventory_slot_" .. slot)
			if container and container:IsValid() then
				local hk = PanoramaInd.find_child_chain(container, { "ButtonAndLevel", "ButtonWithLevelUpTab", "HotkeyContainer" })
				local box = PanoramaInd.find_child_chain(container, { "ButtonAndLevel", "ButtonWithLevelUpTab", "ButtonWell", "ButtonSize" })
				if hk then
					local lbl = PanoramaInd.create_label(hk, true)
					if lbl then
						PanoramaInd.items[slot] = { label = lbl, panel = container }
						PanoramaInd.box_panels[lbl] = box or container
						PanoramaInd.all_labels[#PanoramaInd.all_labels + 1] = lbl
					end
				end
			end
		end
	end

	local neutral_container = PanoramaInd.find_child_chain(center, { "inventory", "inventory_composition_layer_container", "inventory_neutral_slot_container" })
	if neutral_container then
		local hk = neutral_container:FindChild("inventory_neutral_slot_HotkeyContainer")
		local slot_panel = neutral_container:FindChild("inventory_neutral_slot")
		local box = slot_panel and PanoramaInd.find_child_chain(slot_panel, { "ButtonAndLevel", "ButtonWithLevelUpTab", "ButtonWell", "ButtonSize" })
		if hk and hk:IsValid() then
			hk:SetStyle("width: 50px;")
			hk:SetStyle("margin-right: 0px;")
			local lbl = PanoramaInd.create_label(hk, true)
			if lbl then
				PanoramaInd.items[16] = { label = lbl, panel = slot_panel }
				PanoramaInd.box_panels[lbl] = box or slot_panel
				PanoramaInd.all_labels[#PanoramaInd.all_labels + 1] = lbl
			end
		end
	end

	PanoramaInd.ready = #PanoramaInd.all_labels > 0
	PanoramaInd.need_rebuild = false
	PanoramaInd.need_refresh = true
end

function PanoramaInd.apply_label(lbl, visible, enabled)
	if not lbl or not lbl:IsValid() then
		PanoramaInd.need_rebuild = true
		return
	end
	local parent = lbl:GetParent()
	if not parent or not parent:IsValid() or not parent:HasClass(PanoramaInd.marker_class) then
		PanoramaInd.need_rebuild = true
		return
	end
	lbl:SetVisible(visible)
	parent:SetVisible(visible)
	if not visible then return end
	local th = Visuals.theme()
	local c = enabled and th.active or th.inactive
	local r = math.floor(Core.clamp(tonumber(c and c.r) or 0, 0, 255))
	local g = math.floor(Core.clamp(tonumber(c and c.g) or 0, 0, 255))
	local b = math.floor(Core.clamp(tonumber(c and c.b) or 0, 0, 255))
	local hex = string.format("#%02X%02X%02X", r, g, b)
	lbl:SetText(enabled and L("bex_ind_on") or L("bex_ind_off"))
	lbl:SetStyle("color: " .. hex .. ";")
end

function PanoramaInd.refresh(me)
	if not ui.enabled:Get() or not Entity.IsAlive(me) or not PanoramaInd.is_local_hero_hud(me) then
		PanoramaInd.hide_all()
		return
	end
	local show_ab = ui.show_ability_ind:Get()
	for slot, entry in pairs(PanoramaInd.abilities) do
		local name = show_ab and PanoramaInd.resolve_name(me, slot, false) or nil
		if name and ui._spell_ids[name] then
			PanoramaInd.apply_label(entry.label, true, Core.spell_on(name))
		else
			PanoramaInd.apply_label(entry.label, false, false)
		end
	end
	local show_it = ui.show_item_ind:Get()
	for slot, entry in pairs(PanoramaInd.items) do
		local name = show_it and PanoramaInd.resolve_name(me, slot, true) or nil
		if name and ui._item_owner[name] then
			PanoramaInd.apply_label(entry.label, true, Core.item_on(name))
		else
			PanoramaInd.apply_label(entry.label, false, false)
		end
	end
	PanoramaInd.need_refresh = false
end

function PanoramaInd.on_update(me, now)
	if PanoramaInd.need_rebuild then
		PanoramaInd.rebuild(me)
	end
	if not PanoramaInd.ready then return end
	local local_hud = PanoramaInd.is_local_hero_hud(me)
	if local_hud ~= PanoramaInd.prev_local_hud then
		PanoramaInd.prev_local_hud = local_hud
		PanoramaInd.need_refresh = true
	end
	if PanoramaInd.need_refresh and now >= PanoramaInd.next_refresh then
		PanoramaInd.refresh(me)
	end
end

function PanoramaInd.on_key_event(me, data)
	if not PanoramaInd.ready then return true end
	if data.event == Enum.EKeyEvent.EKeyEvent_KEY_UP and PanoramaInd.swallow_key == data.key then
		PanoramaInd.swallow_key = nil
		return false
	end
	if data.event ~= Enum.EKeyEvent.EKeyEvent_KEY_DOWN then return true end
	if not ui.enabled:Get() or not PanoramaInd.is_local_hero_hud(me) or Input.IsInputCaptured() then
		return true
	end
	local lmb = data.key == Enum.ButtonCode.KEY_MOUSE1 and ui.ind_lmb_toggle:Get()
	local mmb = data.key == Enum.ButtonCode.KEY_MOUSE3 and ui.ind_mmb_toggle:Get()
	if not lmb and not mmb then return true end

	local cx, cy = Input.GetCursorPos()
	for slot, entry in pairs(PanoramaInd.abilities) do
		local hit = (lmb and PanoramaInd.cursor_in_panel(cx, cy, entry.label))
			or (mmb and PanoramaInd.cursor_in_panel(cx, cy, PanoramaInd.box_panels[entry.label]))
		if hit then
			local name = PanoramaInd.resolve_name(me, slot, false)
			if name and ui._spell_ids[name] then
				ui.abilities:Set(name, not ui.abilities:Get(name))
				PanoramaInd.refresh(me)
				PanoramaInd.swallow_key = data.key
				return false
			end
		end
	end
	for slot, entry in pairs(PanoramaInd.items) do
		local hit = (lmb and PanoramaInd.cursor_in_panel(cx, cy, entry.label))
			or (mmb and PanoramaInd.cursor_in_panel(cx, cy, PanoramaInd.box_panels[entry.label]))
		if hit then
			local name = PanoramaInd.resolve_name(me, slot, true)
			local widget = name and ui._item_owner[name] or nil
			if widget then
				widget:Set(name, not widget:Get(name))
				PanoramaInd.refresh(me)
				PanoramaInd.swallow_key = data.key
				return false
			end
		end
	end
	return true
end

local Hero = {}

function Hero.clear_match()
	Visuals.clear()
	PanoramaInd.reset()
	CastGuard.clear()
	Core.update_bind_island(false)
	combat.motion = {}
	combat.next_order = 0
	combat.next_move = 0
	combat.next_attack = 0
	combat.await_attack_until = 0
	combat.next_units = 0
	combat.next_shriek_turn = 0
	combat.next_shriek_cast = 0
	combat.shriek_guard_until = 0
	combat.shriek_auto = false
	combat.meteor_guard_until = 0
	combat.root_cast_until = 0
	combat.root_cast_target = nil
	combat.push_until = 0
	combat.target_push_until = 0
	combat.target_push_target = nil
	combat.eblade_fly_until = 0
	combat.eblade_fly_target = nil
	combat.next_target_log = 0
	combat.shriek_lost_at = nil
	combat.engorge_cast_until = 0
	combat.engorge_check_at = 0
	combat.engorge_cached = false
	combat.ult_pending_until = 0
	combat.cosmic_aim_pos = nil
	combat.cosmic_aim_target = nil
	combat.cosmic_phase_end = 0
	combat.fountain_pos = nil
	combat.unit_cd = {}
	combat.item_cd = {}
	state.hero = nil
	state.target = nil
	state.tombstone_patient = nil
	state.pending_key = nil
	state.combo_key_down = false
end

function Hero.pick_grasp_unit(me, target, grasp, mode_override)
	local mode = mode_override or ui.grasp_target:Get()
	local my_range = Core.true_cast_range(me, grasp, 700)
	local tentacle_range = Core.special(grasp, "tentacle_range", 425)
	local first_delay = Core.special(grasp, "latch_first_tick_delay", 0.25)
	local hit_range = math.max(150, tentacle_range - 35)
	local target_pos = Entity.GetAbsOrigin(target)
	local pred_pos = Core.predict_pos(target, first_delay + Core.latency()) or target_pos

	local function valid_anchor(unit)
		if not unit or not Entity.IsAlive(unit) or not Entity.IsSameTeam(me, unit) then return false end
		if Core.dist_entities(me, unit) > my_range + (NPC.GetHullRadius(unit) or 24) then return false end
		local ux, uy = Entity.GetAbsOriginXYZ(unit)
		if not ux then return false end
		if Core.dist_xy(ux, uy, target_pos.x, target_pos.y) > hit_range then return false end
		if Core.dist_xy(ux, uy, pred_pos.x, pred_pos.y) > tentacle_range then return false end
		return true
	end

	if mode == 1 then
		return valid_anchor(me) and me or nil
	end

	local units = NPCs.InRadius(Entity.GetAbsOrigin(me), my_range + 64, Entity.GetTeamNum(me), Enum.TeamType.TEAM_FRIEND, false, true)
	local best, best_score
	for i = 1, #units do
		local u = units[i]
		local hero_ok = mode ~= 2 or (Entity.IsHero(u) and u ~= me)
		if hero_ok and valid_anchor(u) then
			local score = mode == 3 and Core.dist_entities(u, target) or Core.dist_entities(me, u)
			if not best_score or score < best_score then
				best, best_score = u, score
			end
		end
	end
	if not best and valid_anchor(me) then
		return me
	end
	return best
end

function Hero.is_in_howling_mass(me)
	local engorge = NPC.GetAbility(me, "bex_engorge")
	if engorge and not Ability.IsHidden(engorge) then return true end
	return NPC.HasModifier(me, "modifier_bex_howling_mass_transform") or Core.has_modifier_fragment(me, "bex_howling_mass")
end

function Hero.is_ult_pending(me, now)
	return now < combat.ult_pending_until or NPC.HasModifier(me, "modifier_bex_howling_mass_transform")
end

function Hero.is_engorging(me, now)
	if now < combat.engorge_check_at then return combat.engorge_cached end
	combat.engorge_check_at = now + 0.06
	if Core.has_modifier_fragment(me, "engorge") then
		combat.engorge_cached = true
		return true
	end
	local my_pos = Entity.GetAbsOrigin(me)
	if my_pos then
		local near = Core.enemies_in_radius(me, my_pos, 450, true)
		for i = 1, #near do
			local mods = NPC.GetModifiers(near[i])
			if mods then
				for j = 1, #mods do
					local m = mods[j]
					local mname = Modifier.GetName(m)
					if mname and mname:find("engorge", 1, true) and Modifier.GetCaster(m) == me then
						combat.engorge_cached = true
						return true
					end
				end
			end
		end
	end
	combat.engorge_cached = false
	return false
end

function Hero.get_ally_fountain_pos(me)
	if combat.fountain_pos then return combat.fountain_pos end
	local all = NPCs.GetAll()
	for i = 1, #all do
		local u = all[i]
		if Entity.IsSameTeam(me, u) then
			local name = NPC.GetUnitName(u)
			if name and name:find("fountain", 1, true) then
				combat.fountain_pos = Entity.GetAbsOrigin(u)
				return combat.fountain_pos
			end
		end
	end
	local team = Entity.GetTeamNum(me)
	combat.fountain_pos = (team == Enum.TeamNum.TEAM_DIRE) and Vector(7200, 6800, 384) or Vector(-7200, -6800, 384)
	return combat.fountain_pos
end

function Hero.find_pull_destination(me)
	local fountain = Hero.get_ally_fountain_pos(me)
	local allies = Core.allies_in_radius(me, Entity.GetAbsOrigin(me), 2500, true)
	local best_ally, best_score
	for i = 1, #allies do
		local ally = allies[i]
		if ally ~= me and Entity.IsAlive(ally) and Core.hp_percent(ally) >= 25 then
			local d_self = Core.dist_entities(me, ally)
			local ally_pos = Entity.GetAbsOrigin(ally)
			local d_base = Core.dist_xy(ally_pos.x, ally_pos.y, fountain.x, fountain.y)
			local score = d_self + d_base * 0.25
			if not best_score or score < best_score then
				best_ally, best_score = ally_pos, score
			end
		end
	end
	return best_ally or fountain
end

function Hero.has_madness_debuff(unit)
	return unit ~= nil and NPC.HasModifier(unit, "modifier_bex_madness_debuff")
end

function Hero.find_shriek_target(me, primary_target, shriek_range)
	local function valid_enemy(u)
		return u and Entity.IsAlive(u) and not Entity.IsDormant(u)
			and NPC.IsVisible(u) and not Core.is_immune(u) and Core.dist_entities(me, u) <= shriek_range
	end
	if valid_enemy(primary_target) and not Hero.has_madness_debuff(primary_target) then
		return primary_target
	end
	local my_pos = Entity.GetAbsOrigin(me)
	local ref = valid_enemy(primary_target) and primary_target or me
	local enemies = Core.enemies_in_radius(me, my_pos, shriek_range, true)
	local best, best_dist
	for i = 1, #enemies do
		local enemy = enemies[i]
		if enemy ~= primary_target and valid_enemy(enemy) and not Hero.has_madness_debuff(enemy) then
			local d = Core.dist_entities(ref, enemy)
			if not best_dist or d < best_dist then
				best, best_dist = enemy, d
			end
		end
	end
	return best
end

function Hero.check_cosmic_phase(me, target, now)
	local cosmic = NPC.GetAbility(me, "bex_cosmic_horrors")
	if not cosmic or not Ability.IsInAbilityPhase(cosmic) then
		combat.cosmic_aim_pos = nil
		combat.cosmic_aim_target = nil
		return false
	end
	local aim = combat.cosmic_aim_pos
	if not aim then return false end
	local radius = math.max(100, Core.special(cosmic, "impact_radius", 275) - 25)
	local rem = math.max(0.05, combat.cosmic_phase_end - now)
	if target and Entity.IsAlive(target) and not Entity.IsDormant(target) and Entity.GetIndex(target) == combat.cosmic_aim_target then
		local pred = Core.predict_pos(target, rem) or Entity.GetAbsOrigin(target)
		if pred and Core.dist_xy(pred.x, pred.y, aim.x, aim.y) <= radius + 15 then
			return false
		end
	end
	local others = Core.enemies_in_radius(me, aim, radius + 180, true)
	for i = 1, #others do
		local e = others[i]
		if Entity.IsAlive(e) and not Entity.IsDormant(e) and NPC.IsVisible(e) and not Core.is_immune(e) then
			local pe = Core.predict_pos(e, rem) or Entity.GetAbsOrigin(e)
			if pe and Core.dist_xy(pe.x, pe.y, aim.x, aim.y) <= radius + 15 then
				return false
			end
		end
	end
	local player = Players.GetLocal()
	if player then
		Player.HoldPosition(player, me, false, false, false, "bex_cosmic_cancel")
	end
	combat.cosmic_aim_pos = nil
	combat.cosmic_aim_target = nil
	combat.next_order = now + 0.06
	Core.log("cancel: bex_cosmic_horrors (escaped)")
	return true
end

function Hero.cast_spell_by_id(me, target, now, id, in_ult, engorging, pull_dest)
	if not in_ult and not Core.spell_on(id) then return false end
	local my_pos = Entity.GetAbsOrigin(me)
	local target_pos = Entity.GetAbsOrigin(target)
	local dist = Core.dist_entities(me, target)
	local tid = Entity.GetIndex(target)
	local immune = Core.is_immune(target)
	local tag = in_ult and "ult cast: " or "cast: "

	if id == "bex_engorge" then
		if engorging then return false end
		local engorge = NPC.GetAbility(me, "bex_engorge")
		if Core.can_ability(me, engorge) then
			local r = Core.special(engorge, "radius", 350) + 24
			if #Core.enemies_in_radius(me, my_pos, r, true) >= ui.engorge_enemies:Get() then
				Ability.CastNoTarget(engorge)
				local cp = Core.left_cast_point(engorge)
				combat.engorge_cast_until = now + cp + Core.latency() + 0.14
				combat.next_move = math.max(combat.next_move, combat.engorge_cast_until)
				Core.delay_order(now, engorge, 0.15)
				Core.log(tag .. id)
				return true
			end
		end
		return false
	end

	if id == "bex_howling_mass" then
		if in_ult then return false end
		local ult = NPC.GetAbility(me, "bex_howling_mass")
		if Core.can_ability(me, ult) then
			local hp_ok = Core.hp_percent(me) <= ui.ult_hp:Get()
			local enemies_ok = #Core.enemies_in_radius(me, my_pos, 800, true) >= ui.ult_enemies:Get()
			if hp_ok or enemies_ok then
				Ability.CastNoTarget(ult)
				local cp = Core.left_cast_point(ult)
				local tdur = Core.special(ult, "transform_duration", 0.35)
				combat.ult_pending_until = now + cp + tdur + Core.latency()
				combat.next_move = 0
				Core.delay_order(now, ult, 0.35)
				Core.log(tag .. id)
				return true
			end
		end
		return false
	end

	if id == "bex_tendril" then
		if not NPC.HasScepter(me) then return false end
		local tendril = NPC.GetAbility(me, "bex_tendril")
		if Core.can_ability(me, tendril) and not immune then
			local r = Core.true_cast_range(me, tendril, 900)
			local anchor_pos = (in_ult and engorging) and (pull_dest or my_pos) or target_pos
			local count_pos = (in_ult and engorging) and my_pos or target_pos
			local min_en = in_ult and ui.ult_tendril_enemies:Get() or ui.tendril_enemies:Get()
			if Core.dist_xy(my_pos.x, my_pos.y, anchor_pos.x, anchor_pos.y) <= r + 150
				and #Core.enemies_in_radius(me, count_pos, 800, true) >= min_en then
				local place
				if in_ult and engorging then
					place = Core.clamp_to_range(my_pos, anchor_pos, 150, r)
				else
					local lead = Core.left_cast_point(tendril) + 0.3 + Core.latency()
					place = Core.find_best_aoe_circle(me, target, 325, r, 150, lead)
				end
				if place then
					Ability.CastPosition(tendril, place)
					Core.delay_order(now, tendril, in_ult and 0.15 or 0.18)
					Core.log(tag .. id)
					return true
				end
			end
		end
		return false
	end

	if id == "bex_eldritch_grasp" then
		local grasp = NPC.GetAbility(me, "bex_eldritch_grasp")
		if Core.can_ability(me, grasp) and not immune
			and not NPC.HasModifier(target, "modifier_bex_eldritch_grasp_latch")
			and not NPC.HasModifier(target, "modifier_bex_eldritch_grasp_pull") then
			local mode = in_ult and ui.ult_grasp_target:Get() or ui.grasp_target:Get()
			local anchor = Hero.pick_grasp_unit(me, target, grasp, mode)
			if anchor then
				Ability.CastTarget(grasp, anchor)
				Core.delay_order(now, grasp, 0.08)
				Core.log(tag .. id)
				return true
			end
		end
		return false
	end

	if id == "bex_cosmic_horrors" then
		local cosmic = NPC.GetAbility(me, "bex_cosmic_horrors")
		local target_pushed = now < combat.target_push_until and combat.target_push_target == tid
		if Core.can_ability(me, cosmic) and not immune and not target_pushed then
			local max_r = Core.true_cast_range(me, cosmic, 900)
			local min_r = Core.special(cosmic, "min_range", 200)
			local impact_r = Core.special(cosmic, "impact_radius", 275)
			local travel = Core.special(cosmic, "projectile_travel_time", 0.75)
			local cp = Core.left_cast_point(cosmic)
			local use_predict
			if in_ult then
				use_predict = ui.ult_cosmic_predict:Get()
			else
				use_predict = ui.cosmic_predict:Get()
			end
			local cast_pos
			if in_ult and engorging then
				if Core.dist_xy(my_pos.x, my_pos.y, (pull_dest or my_pos).x, (pull_dest or my_pos).y) > 10 then
					cast_pos = Core.clamp_to_range(my_pos, pull_dest or my_pos, min_r, max_r)
				end
			elseif use_predict then
				local lead = travel + cp + Core.latency()
				cast_pos = Core.find_best_aoe_circle(me, target, impact_r, max_r, min_r, lead)
			elseif dist <= max_r + math.max(100, impact_r - 25) then
				cast_pos = Core.clamp_to_range(my_pos, target_pos, min_r, max_r)
			end
			if cast_pos then
				Ability.CastPosition(cosmic, cast_pos)
				combat.cosmic_aim_pos = cast_pos
				combat.cosmic_aim_target = tid
				combat.cosmic_phase_end = now + cp + travel + Core.latency()
				Core.delay_order(now, cosmic, in_ult and 0.15 or 0.18)
				Core.log(tag .. id)
				return true
			end
		end
		return false
	end

	if id == "bex_shriek" then
		local shriek = NPC.GetAbility(me, "bex_shriek")
		if now >= combat.next_shriek_cast and Core.can_ability(me, shriek)
			and not Ability.IsChannelling(shriek) and not NPC.HasModifier(me, "modifier_bex_shriek") then
			local beh = Ability.GetBehavior(shriek, false) or 0
			local is_no_target = (beh & Enum.AbilityBehavior.DOTA_ABILITY_BEHAVIOR_NO_TARGET) ~= 0
			if is_no_target or in_ult then
				local rad = Core.special(shriek, "radial_blast_radius", 550)
				local reach = rad + (NPC.GetHullRadius(target) or 24)
				local hit_ok = not immune and dist <= reach
				if not hit_ok then
					local near_en = Core.enemies_in_radius(me, my_pos, rad + 24, true)
					for i = 1, #near_en do
						if Entity.IsAlive(near_en[i]) and not Core.is_immune(near_en[i]) then
							hit_ok = true
							break
						end
					end
				end
				if hit_ok then
					if is_no_target then
						Ability.CastNoTarget(shriek)
					else
						local aim = Core.predict_pos(target, 0.3 + dist / 1500 + Core.latency()) or target_pos
						Ability.CastPosition(shriek, aim)
					end
					combat.next_shriek_cast = now + 0.6
					combat.next_move = math.max(combat.next_move, now + Core.left_cast_point(shriek) + Core.latency() + 0.08)
					Core.delay_order(now, shriek, 0.2)
					Core.log(tag .. id .. " (no_target=" .. tostring(is_no_target) .. ")")
					return true
				end
			else
				local target_pushed = now < combat.target_push_until and combat.target_push_target == tid
				if Core.is_in_forced_motion(me, now) or target_pushed then
					return false
				end
				local r = Core.true_cast_range(me, shriek, 1100)
				local aim_target = Hero.find_shriek_target(me, target, r + (NPC.GetHullRadius(target) or 24) + 60)
				if aim_target then
					local aim_dist = Core.dist_entities(me, aim_target)
					local aim_pos = Entity.GetAbsOrigin(aim_target)
					local aim = Core.predict_pos(aim_target, 0.3 + aim_dist / 1500 + Core.latency()) or aim_pos
					local cp = Core.left_cast_point(shriek)
					Ability.CastPosition(shriek, aim)
					combat.next_shriek_cast = now + 0.55
					combat.next_shriek_turn = now + cp + Core.latency() + 0.08
					combat.shriek_guard_until = now + cp + Core.latency() + 0.12
					combat.shriek_auto = true
					Core.delay_order(now, shriek, 0.2)
					Core.log(tag .. id)
					return true
				end
			end
		end
		return false
	end

	return false
end

function Hero.try_ult_spells(me, target, now, engorging, pull_dest)
	if NPC.IsSilenced(me) then return false end
	if not target and not engorging then return false end
	local order = ui.order_ult:ListEnabled()
	for i = 1, #order do
		local id = order[i]
		if target or id == "bex_tendril" or id == "bex_cosmic_horrors" then
			if Hero.cast_spell_by_id(me, target or me, now, id, true, engorging, pull_dest) then
				return true
			end
		end
	end
	return false
end

function Hero.try_bex_abilities(me, target, now)
	if NPC.IsSilenced(me) then return false end
	local order = ui.abilities:ListEnabled()
	for i = 1, #order do
		if Hero.cast_spell_by_id(me, target, now, order[i], false, false, nil) then
			return true
		end
	end
	return false
end

function Hero.is_shriek_active(me, shriek)
	if not shriek then return false end
	if GameRules.GetGameTime() < combat.shriek_guard_until then return true end
	if Ability.IsChannelling(shriek) then return true end
	local stop_ab = NPC.GetAbility(me, "bex_shriek_stop")
	if stop_ab and not Ability.IsHidden(stop_ab) then return true end
	return Core.has_modifier_fragment(me, "shriek")
end

function Hero.handle_shriek_channel(me, target, now)
	if Hero.is_in_howling_mass(me) then
		combat.shriek_lost_at = nil
		return false
	end
	local shriek = NPC.GetAbility(me, "bex_shriek")
	if not Hero.is_shriek_active(me, shriek) then
		combat.shriek_lost_at = nil
		return false
	end
	local shriek_range = Core.true_cast_range(me, shriek, 1100) + 180
	local aim_target = Hero.find_shriek_target(me, target, shriek_range)
	if not aim_target then
		if ui.shriek_stop:Get() and combat.shriek_auto and now >= combat.shriek_guard_until then
			if not combat.shriek_lost_at then
				combat.shriek_lost_at = now
			elseif (now - combat.shriek_lost_at) >= 0.25 then
				local stop_ab = NPC.GetAbility(me, "bex_shriek_stop")
				if stop_ab and Ability.IsCastable(stop_ab, 0) then
					Ability.CastNoTarget(stop_ab)
					combat.shriek_lost_at = nil
					combat.shriek_auto = false
					Core.log("cast: bex_shriek_stop")
				end
			end
		end
		return true
	end
	combat.shriek_lost_at = nil
	if ui.shriek_turn:Get() and now >= combat.next_shriek_turn then
		local dist = Core.dist_entities(me, aim_target)
		local aim = Core.predict_pos(aim_target, dist / 1500 + Core.latency()) or Entity.GetAbsOrigin(aim_target)
		if aim then
			Core.move_to_dir(me, aim)
			combat.next_shriek_turn = now + Core.tick_interval() * 3
		end
	end
	return true
end

function Hero.handle_howling_mass(me, target, now)
	if not Hero.is_in_howling_mass(me) then return false end
	local player = Players.GetLocal()
	if not player then return true end
	local my_pos = Entity.GetAbsOrigin(me)
	if not my_pos then return true end
	if now < combat.engorge_cast_until or Hero.is_ult_pending(me, now) then return true end
	local busy = NPC.IsChannellingAbility(me) or Core.is_casting_phase(me)
	local can_act = now >= combat.next_order and not NPC.IsStunned(me) and not busy
	local allow_reflect = ui.combo_in_reflect:Get() or not (target and NPC.HasAnyModifier(target, Config.DAMAGE_RETURN_MODIFIERS))

	if Hero.is_engorging(me, now) then
		local dest = Hero.find_pull_destination(me)
		if can_act then
			if Items.try_pull_escape_items(me, dest, now) then return true end
			if allow_reflect then
				if Items.try_team_and_hp_items(me, target, now) then return true end
				if Hero.try_ult_spells(me, target, now, true, dest) then return true end
			end
		end
		if not busy and now >= combat.next_move then
			Player.PrepareUnitOrders(
				player, Config.U.DOTA_UNIT_ORDER_MOVE_TO_POSITION, nil, dest,
				nil, Config.I.DOTA_ORDER_ISSUER_PASSED_UNIT_ONLY, me,
				false, false, false, false, "bex_engorge_pull", false
			)
			combat.next_move = now + 0.12
		end
		return true
	end

	if can_act and target then
		if Items.try_team_and_hp_items(me, target, now) then return true end
		if allow_reflect then
			if Items.try_offensive_items(me, target, now) then return true end
			if Hero.try_ult_spells(me, target, now, false, nil) then return true end
		end
	end

	if not busy and now >= combat.next_move then
		if target then
			local aim = Core.predict_pos(target, 0.25 + Core.latency()) or Entity.GetAbsOrigin(target)
			local dx, dy = aim.x - my_pos.x, aim.y - my_pos.y
			local len = math.sqrt(dx * dx + dy * dy)
			local roll_dest = len > 1 and Vector(aim.x + (dx / len) * 220, aim.y + (dy / len) * 220, aim.z) or aim
			Player.PrepareUnitOrders(
				player, Config.U.DOTA_UNIT_ORDER_MOVE_TO_POSITION, nil, roll_dest,
				nil, Config.I.DOTA_ORDER_ISSUER_PASSED_UNIT_ONLY, me,
				false, false, false, false, "bex_ult_roll", false
			)
			combat.next_move = now + 0.12
		elseif ui.no_target_move:Get() == 1 and ui.move_to_cursor:Get() then
			local cursor = Input.GetWorldCursorPos()
			if cursor then
				Player.PrepareUnitOrders(
					player, Config.U.DOTA_UNIT_ORDER_MOVE_TO_POSITION, nil, cursor,
					nil, Config.I.DOTA_ORDER_ISSUER_PASSED_UNIT_ONLY, me,
					false, false, false, false, "bex_ult_cursor", false
				)
				combat.next_move = now + 0.12
			end
		end
	end
	return true
end

function Hero.run_combo(me, target, now)
	if not me or not Entity.IsAlive(me) then return end
	Core.update_motion(me, now)

	if Hero.check_cosmic_phase(me, target, now) then
		Units.control(me, target, now)
		return
	end
	if Hero.handle_shriek_channel(me, target, now) then
		Units.control(me, target, now)
		return
	end
	if Items.is_meteor_active(me, now) then
		Units.control(me, target, now)
		return
	end
	if Hero.handle_howling_mass(me, target, now) then
		Units.control(me, target, now)
		return
	end
	if not target then
		Units.control(me, nil, now)
		if Core.is_casting_phase(me) or NPC.IsChannellingAbility(me) then return end
		Orbwalker.step(me, nil, now)
		return
	end

	Units.control(me, target, now)
	local allow_reflect = ui.combo_in_reflect:Get() or not NPC.HasAnyModifier(target, Config.DAMAGE_RETURN_MODIFIERS)
	if now >= combat.next_order and not NPC.IsChannellingAbility(me) and not Core.is_casting_phase(me) and not NPC.IsStunned(me) then
		if allow_reflect and Items.try_blink(me, target, now) then return end
		if Items.try_team_and_hp_items(me, target, now) then return end
		if allow_reflect then
			if Items.try_offensive_items(me, target, now) then return end
			if Hero.try_bex_abilities(me, target, now) then return end
		end
	end
	if not Core.is_casting_phase(me) then
		Orbwalker.step(me, target, now)
	end
end

local Updater = {
	busy = false,
	checked = false,
	remote_ver = nil,
	remote_body = nil,
	changelog_busy = false,
	changelog_loaded = false,
	history = {},
	history_index = 1,
	panel_open = false,
	panel_alpha = 0,
	panel_rect = nil,
	close_rect = nil,
	prev_rect = nil,
	next_rect = nil,
	hero_img = nil,
	hero_is_portrait = false,
	status_key = "bex_upd_idle",
}

function Updater.parse_version(text)
	return text and text:match('local%s+SCRIPT_VERSION%s*=%s*"([%d%.]+)"') or nil
end

function Updater.compare_versions(a, b)
	local pa, pb = {}, {}
	for n in (a or "0"):gmatch("%d+") do pa[#pa + 1] = tonumber(n) or 0 end
	for n in (b or "0"):gmatch("%d+") do pb[#pb + 1] = tonumber(n) or 0 end
	for i = 1, math.max(#pa, #pb) do
		local va, vb = pa[i] or 0, pb[i] or 0
		if va > vb then return 1 end
		if va < vb then return -1 end
	end
	return 0
end

function Updater.parse_changelog(text)
	local entries = {}
	if not text or text == "" then return entries end
	local current
	for line in text:gmatch("[^\r\n]+") do
		local clean = line:gsub("^%s*%-%-%s*", "")
		local v = clean:match("^%s*ver:%s*([%d%.]+)%s*$")
		if v then
			current = { ver = v, ru = {}, en = {} }
			entries[#entries + 1] = current
		elseif current then
			local r = clean:match("^%s*ru:%s*(.+)%s*$")
			local e = clean:match("^%s*en:%s*(.+)%s*$")
			if r and r ~= "" then current.ru[#current.ru + 1] = r end
			if e and e ~= "" then current.en[#current.en + 1] = e end
		end
	end
	return entries
end

;(function()
	local cached_hist = (storage and type(storage.changelog_raw) == "string") and Updater.parse_changelog(storage.changelog_raw) or {}
	local fb_hist = Updater.parse_changelog(Config.FALLBACK_CHANGELOG)
	if #cached_hist == 0 or Updater.compare_versions(cached_hist[1].ver, SCRIPT_VERSION) < 0 then
		Updater.history = fb_hist
	else
		Updater.history = cached_hist
	end
end)()

function Updater.fetch_changelog()
	if Updater.changelog_busy then return end
	Updater.changelog_busy = true
	HTTP.Request("GET", CHANGELOG_URL .. "?t=" .. tostring(os.time()), { timeout = 12 }, function(res)
		Updater.changelog_busy = false
		local code = tonumber(res and res.code) or 0
		local body = res and res.response or ""
		if code ~= 200 or #body < 10 then
			Core.log("changelog fetch failed: HTTP " .. tostring(code))
			return
		end
		local parsed = Updater.parse_changelog(body)
		if #parsed == 0 then
			Core.log("changelog fetch failed: empty entries")
			return
		end
		Updater.history = parsed
		Updater.changelog_loaded = true
		Updater.history_index = 1
		if storage and storage.changelog_raw ~= body then
			storage.changelog_raw = body
		end
	end)
end

function Updater.wrap_text(font, font_sz, text, max_w)
	local lines = {}
	local cur = ""
	for word in tostring(text or ""):gmatch("%S+") do
		local cand = cur == "" and word or (cur .. " " .. word)
		local ts = Render.TextSize(font, font_sz, cand)
		if cur ~= "" and ts and ts.x > max_w then
			lines[#lines + 1] = cur
			cur = word
		else
			cur = cand
		end
	end
	if cur ~= "" then lines[#lines + 1] = cur end
	return #lines > 0 and lines or { "" }
end

function Updater.active_notes()
	local is_ru = localization.GetLanguage() == "ru"
	local hist = Updater.history
	local idx = Core.clamp(Updater.history_index, 1, math.max(1, #hist))
	Updater.history_index = idx
	local entry = hist[idx]
	if not entry then
		return { Updater.changelog_busy and L("bex_upd_checking") or L("bex_upd_idle") }, SCRIPT_VERSION, 1, 1
	end
	return is_ru and entry.ru or entry.en, entry.ver, idx, #hist
end

function Updater.refresh_labels()
	ui.upd_version_lbl:ForceLocalization(string.format(L("bex_upd_version"), SCRIPT_VERSION))
	if Updater.status_key == "bex_upd_available" or Updater.status_key == "bex_upd_downloading" then
		ui.upd_status_lbl:ForceLocalization(string.format(L(Updater.status_key), Updater.remote_ver or SCRIPT_VERSION))
	else
		ui.upd_status_lbl:ForceLocalization(L(Updater.status_key))
	end
end

function Updater.check()
	if Updater.busy then return end
	Updater.busy = true
	Updater.checked = true
	Updater.status_key = "bex_upd_checking"
	ui.upd_check_btn:Disabled(true)
	ui.upd_apply_btn:Disabled(true)
	Updater.refresh_labels()
	HTTP.Request("GET", UPDATE_URL .. "?t=" .. tostring(os.time()), { timeout = 12 }, function(res)
		Updater.busy = false
		ui.upd_check_btn:Disabled(false)
		local code = tonumber(res and res.code) or 0
		local body = res and res.response or ""
		if code ~= 200 or #body < 1000 then
			Updater.status_key = "bex_upd_error"
			Updater.refresh_labels()
			Core.log("update check failed: HTTP " .. tostring(code))
			return
		end
		local remote_ver = Updater.parse_version(body)
		if not remote_ver then
			Updater.status_key = "bex_upd_error"
			Updater.refresh_labels()
			Core.log("update check failed: version marker not found")
			return
		end
		Updater.remote_ver = remote_ver
		Updater.remote_body = body
		Updater.fetch_changelog()
		if Updater.compare_versions(remote_ver, SCRIPT_VERSION) > 0 then
			Updater.status_key = "bex_upd_available"
			ui.upd_apply_btn:Disabled(false)
		else
			Updater.status_key = "bex_upd_up_to_date"
			ui.upd_apply_btn:Disabled(true)
		end
		Updater.refresh_labels()
		Core.log("update check done: local=" .. SCRIPT_VERSION .. " remote=" .. remote_ver)
	end)
end

function Updater.apply()
	if Updater.busy or not Updater.remote_body or not Updater.remote_ver then return end
	local body = Updater.remote_body
	if #body < 2000 or not body:find("qLocalization", 1, true) or not body:find("return script", 1, true) then
		Updater.status_key = "bex_upd_error"
		Updater.refresh_labels()
		return
	end
	Updater.status_key = "bex_upd_downloading"
	Updater.refresh_labels()

	local cheat_dir = Engine.GetCheatDirectory()
	local path = (cheat_dir and cheat_dir ~= "" and (cheat_dir .. "/scripts/Bex.lua")) or "scripts/Bex.lua"
	local bak_path = path .. ".bak"
	local tmp_path = path .. ".tmp"

	local old_file = io.open(path, "rb")
	if old_file then
		local old_data = old_file:read("*a")
		old_file:close()
		if old_data and #old_data > 0 then
			local bak = io.open(bak_path, "wb")
			if bak then
				bak:write(old_data)
				bak:close()
			end
		end
	end

	local tmp = io.open(tmp_path, "wb")
	if not tmp then
		Updater.status_key = "bex_upd_write_err"
		Updater.refresh_labels()
		return
	end
	local w_ok = tmp:write(body)
	local c_ok = tmp:close()
	if not w_ok or not c_ok then
		os.remove(tmp_path)
		Updater.status_key = "bex_upd_write_err"
		Updater.refresh_labels()
		return
	end

	local rm_ok = os.remove(path)
	if not rm_ok then
		local direct = io.open(path, "wb")
		if not direct or not direct:write(body) or not direct:close() then
			os.remove(tmp_path)
			Updater.status_key = "bex_upd_write_err"
			Updater.refresh_labels()
			return
		end
		os.remove(tmp_path)
	elseif not os.rename(tmp_path, path) then
		os.rename(bak_path, path)
		Updater.status_key = "bex_upd_write_err"
		Updater.refresh_labels()
		return
	end
	os.remove(bak_path)
	Core.log("updated to v" .. Updater.remote_ver .. ", reloading")
	Engine.ReloadScriptSystem()
end

function Updater.toggle_panel()
	Updater.panel_open = not Updater.panel_open
	if Updater.panel_open and not Updater.changelog_loaded then
		Updater.fetch_changelog()
	end
end

function Updater.with_alpha(c, a)
	if not c then return Color(255, 255, 255, math.floor(Core.clamp(a, 0, 255))) end
	return Color(c.r, c.g, c.b, math.floor(Core.clamp(a, 0, 255)))
end

function Updater.ensure_assets()
	if not Updater.hero_img then
		local portrait = Render.LoadImage(Config.HERO_PORTRAIT)
		if portrait and portrait ~= 0 then
			Updater.hero_img = portrait
			Updater.hero_is_portrait = true
		else
			Updater.hero_img = Render.LoadImage(Config.HERO_ICON)
			Updater.hero_is_portrait = false
		end
	end
end

function Updater.draw_panel()
	local dt = math.min(0.1, GlobalVars.GetAbsFrameTime() or 0.016)
	local target_a = Updater.panel_open and 1 or 0
	Updater.panel_alpha = Updater.panel_alpha + (target_a - Updater.panel_alpha) * (1 - math.exp(-dt * 12))
	if Updater.panel_alpha < 0.02 then
		Updater.panel_rect = nil
		Updater.close_rect = nil
		Updater.prev_rect = nil
		Updater.next_rect = nil
		return
	end

	Updater.ensure_assets()
	local title_font = Visuals.font("MuseoSansEx", 700)
	local body_font = Visuals.font("MuseoSansEx", 500)
	if not body_font or not title_font then return end

	local screen = Render.ScreenSize()
	local s = Core.clamp(screen.y / 1080, 0.9, 1.8)
	local a = Updater.panel_alpha
	local notes, ver, idx, total = Updater.active_notes()
	local title_sz = math.floor(24 * s + 0.5)
	local sub_sz = math.floor(15 * s + 0.5)
	local body_sz = math.floor(15 * s + 0.5)
	local btn_sz = math.floor(15 * s + 0.5)
	local nav_font_sz = math.floor(13 * s + 0.5)
	local radius = math.floor(12 * s + 0.5)
	local pad_x = math.floor(28 * s + 0.5)
	local top_pad = math.floor(22 * s + 0.5)
	local img_w = math.floor((Updater.hero_is_portrait and 144 or 64) * s + 0.5)
	local img_h = math.floor((Updater.hero_is_portrait and 81 or 64) * s + 0.5)
	local w = math.floor(math.max(460 * s, math.min(580 * s, screen.x * 0.85)))
	local text_offset = math.floor(16 * s + 0.5)
	local text_max_w = w - pad_x * 2 - text_offset
	local wrapped_notes = {}
	local line_h = math.floor(22 * s + 0.5)
	local note_gap = math.floor(8 * s + 0.5)
	local notes_h = 0
	for i = 1, #notes do
		local lines = Updater.wrap_text(body_font, body_sz, notes[i], text_max_w)
		wrapped_notes[i] = lines
		notes_h = notes_h + #lines * line_h + note_gap
	end
	if #wrapped_notes == 0 then notes_h = line_h + note_gap end

	local header_h = top_pad + img_h + math.floor(68 * s + 0.5)
	local btn_w = math.floor(128 * s + 0.5)
	local btn_h = math.floor(34 * s + 0.5)
	local footer_h = btn_h + math.floor(30 * s + 0.5)
	local h = header_h + math.floor(14 * s + 0.5) + notes_h + footer_h
	local x = math.floor((screen.x - w) * 0.5)
	local y = math.floor((screen.y - h) * 0.5)
	local p_start = Vec2(x, y)
	local p_end = Vec2(x + w, y + h)
	Updater.panel_rect = { x = x, y = y, w = w, h = h }

	local th = Visuals.theme()
	local blur_factor = Core.menu_blur_widget and Core.menu_blur_widget:Get() or 0
	local bg_alpha = (th.popup.a or 225) * a
	if blur_factor > 0 and bg_alpha < 250 then
		Render.Blur(p_start, p_end, blur_factor, a, radius)
	end
	Render.FilledRect(p_start, p_end, Updater.with_alpha(th.popup, bg_alpha), radius)
	Render.Rect(p_start, p_end, Updater.with_alpha(th.border, (th.border.a or 180) * a), radius, Enum.DrawFlags.None, 1)

	local icon_x = math.floor(x + (w - img_w) * 0.5)
	local icon_y = y + top_pad
	if Updater.hero_img and Updater.hero_img ~= 0 then
		local r = math.floor((Updater.hero_is_portrait and 8 or 12) * s + 0.5)
		Render.Image(Updater.hero_img, Vec2(icon_x, icon_y), Vec2(img_w, img_h), Color(255, 255, 255, math.floor(255 * a)), r)
		if Updater.hero_is_portrait then
			Render.Rect(Vec2(icon_x, icon_y), Vec2(icon_x + img_w, icon_y + img_h), Updater.with_alpha(th.border, (th.border.a or 180) * a), r, Enum.DrawFlags.None, 1)
		end
	end

	local title = "Bex"
	local title_ts = Render.TextSize(title_font, title_sz, title)
	Render.Text(title_font, title_sz, title, Vec2(math.floor(x + (w - title_ts.x) * 0.5), icon_y + img_h + math.floor(8 * s + 0.5)), Updater.with_alpha(th.text_active, (th.text_active.a or 255) * a))

	local sub = string.format("%s  ·  v%s", L("bex_upd_panel_sub"), ver)
	local sub_ts = Render.TextSize(body_font, sub_sz, sub)
	local sub_x = math.floor(x + (w - sub_ts.x) * 0.5)
	local sub_y = icon_y + img_h + math.floor(38 * s + 0.5)
	Render.Text(body_font, sub_sz, sub, Vec2(sub_x, sub_y), Updater.with_alpha(th.primary, (th.primary.a or 240) * a))

	Updater.prev_rect = nil
	Updater.next_rect = nil
	local mx, my = Input.GetCursorPos()
	if total > 1 then
		local nav_sz = math.floor(22 * s + 0.5)
		local nav_gap = math.floor(10 * s + 0.5)
		local prev_x = sub_x - nav_sz - nav_gap
		local next_x = sub_x + math.ceil(sub_ts.x) + nav_gap
		local nav_y = math.floor(sub_y + (sub_ts.y - nav_sz) * 0.5)
		local can_prev = idx < total
		local can_next = idx > 1
		Updater.prev_rect = { x = prev_x, y = nav_y, w = nav_sz, h = nav_sz }
		Updater.next_rect = { x = next_x, y = nav_y, w = nav_sz, h = nav_sz }
		local ph = can_prev and Core.point_in_rect(mx, my, Updater.prev_rect)
		local nh = can_next and Core.point_in_rect(mx, my, Updater.next_rect)
		local p_col = can_prev and (ph and th.primary or th.text_active) or th.text
		local n_col = can_next and (nh and th.primary or th.text_active) or th.text
		local nav_r = math.floor(5 * s + 0.5)
		Render.FilledRect(Vec2(prev_x, nav_y), Vec2(prev_x + nav_sz, nav_y + nav_sz), Updater.with_alpha(ph and th.btn_active or th.btn_bg, (ph and 140 or 80) * a), nav_r)
		Render.FilledRect(Vec2(next_x, nav_y), Vec2(next_x + nav_sz, nav_y + nav_sz), Updater.with_alpha(nh and th.btn_active or th.btn_bg, (nh and 140 or 80) * a), nav_r)
		local l_ts = Render.TextSize(title_font, nav_font_sz, "<")
		local r_ts = Render.TextSize(title_font, nav_font_sz, ">")
		Render.Text(title_font, nav_font_sz, "<", Vec2(math.floor(prev_x + (nav_sz - l_ts.x) * 0.5), math.floor(nav_y + (nav_sz - l_ts.y) * 0.5)), Updater.with_alpha(p_col, (can_prev and 220 or 90) * a))
		Render.Text(title_font, nav_font_sz, ">", Vec2(math.floor(next_x + (nav_sz - r_ts.x) * 0.5), math.floor(nav_y + (nav_sz - r_ts.y) * 0.5)), Updater.with_alpha(n_col, (can_next and 220 or 90) * a))
	end

	local div_y = y + header_h
	Render.FilledRect(Vec2(x + pad_x, div_y), Vec2(x + w - pad_x, div_y + 1), Updater.with_alpha(th.sep, (th.sep.a or 140) * a), 0)

	local dot_sz = math.max(5, math.floor(5 * s + 0.5))
	local dot_y_off = math.floor((line_h - dot_sz) * 0.5)
	local ny = div_y + math.floor(14 * s + 0.5)
	for i = 1, #wrapped_notes do
		local lines = wrapped_notes[i]
		for j = 1, #lines do
			if j == 1 then
				Render.FilledRect(Vec2(x + pad_x, ny + dot_y_off), Vec2(x + pad_x + dot_sz, ny + dot_y_off + dot_sz), Updater.with_alpha(th.primary, (th.primary.a or 235) * a), 2)
			end
			Render.Text(body_font, body_sz, lines[j], Vec2(x + pad_x + text_offset, ny), Updater.with_alpha(th.text, (th.text.a or 245) * a))
			ny = ny + line_h
		end
		ny = ny + note_gap
	end

	local bx = math.floor(x + (w - btn_w) * 0.5)
	local by = y + h - btn_h - math.floor(16 * s + 0.5)
	local btn_r = math.floor(8 * s + 0.5)
	Updater.close_rect = { x = bx, y = by, w = btn_w, h = btn_h }
	local hover = Core.point_in_rect(mx, my, Updater.close_rect)
	local btn_fill = hover and th.btn_active or th.btn_bg
	Render.FilledRect(Vec2(bx, by), Vec2(bx + btn_w, by + btn_h), Updater.with_alpha(btn_fill, (btn_fill.a or 140) * a), btn_r)
	Render.Rect(Vec2(bx, by), Vec2(bx + btn_w, by + btn_h), Updater.with_alpha(hover and th.primary or th.border, (hover and (th.primary.a or 220) or (th.border.a or 165)) * a), btn_r, Enum.DrawFlags.None, 1)
	local cls = L("bex_upd_panel_close")
	local cls_ts = Render.TextSize(title_font, btn_sz, cls)
	Render.Text(title_font, btn_sz, cls, Vec2(math.floor(bx + (btn_w - cls_ts.x) * 0.5), math.floor(by + (btn_h - cls_ts.y) * 0.5)), Updater.with_alpha(th.text_active, (th.text_active.a or 255) * a))
end

function Updater.handle_key(data)
	if not Updater.panel_open then return true end
	if data.event ~= Enum.EKeyEvent.EKeyEvent_KEY_DOWN then return true end
	if data.key == Enum.ButtonCode.KEY_ESCAPE then
		Updater.panel_open = false
		return false
	end
	if data.key == Enum.ButtonCode.KEY_LEFT then
		if Updater.history_index < #Updater.history then
			Updater.history_index = Updater.history_index + 1
		end
		return false
	end
	if data.key == Enum.ButtonCode.KEY_RIGHT then
		if Updater.history_index > 1 then
			Updater.history_index = Updater.history_index - 1
		end
		return false
	end
	if data.key == Enum.ButtonCode.KEY_MOUSE1 then
		local cx, cy = Input.GetCursorPos()
		if Updater.close_rect and Core.point_in_rect(cx, cy, Updater.close_rect) then
			Updater.panel_open = false
			return false
		end
		if Updater.prev_rect and Core.point_in_rect(cx, cy, Updater.prev_rect) then
			if Updater.history_index < #Updater.history then
				Updater.history_index = Updater.history_index + 1
			end
			return false
		end
		if Updater.next_rect and Core.point_in_rect(cx, cy, Updater.next_rect) then
			if Updater.history_index > 1 then
				Updater.history_index = Updater.history_index - 1
			end
			return false
		end
		if Updater.panel_rect and Core.point_in_rect(cx, cy, Updater.panel_rect) then
			return false
		end
	end
	return true
end

ui._on_check_update = Updater.check
ui._on_apply_update = Updater.apply
ui._on_toggle_panel = Updater.toggle_panel
Updater.refresh_labels()

qLocalization.SetOnChange(function()
	Core.refresh_bind_name()
	Updater.refresh_labels()
end)

local script = {}

function script.OnUpdateEx()
	if not Updater.checked and ui.upd_auto_check:Get() then
		Updater.check()
	end
end

function script.OnUpdate()
	local me = Heroes.GetLocal()
	if not Core.is_bex_hero(me) then
		if state.hero then Hero.clear_match() end
		return
	end

	if me ~= state.hero then
		Hero.clear_match()
		state.hero = me
		Core.log("active on " .. Config.HERO_NAME)
	end

	local now = GameRules.GetGameTime()
	Core.update_bind_island(ui.enabled:Get())
	if not ui.enabled:Get() then
		state.target = nil
		state.combo_key_down = false
		Visuals.destroy_all_particles()
		PanoramaInd.hide_all()
		return
	end
	PanoramaInd.on_update(me, now)

	local key_down = ui.combo_key:IsDown()
	local captured = Input.IsInputCaptured()
	local alive = Entity.IsAlive(me)
	if key_down ~= state.combo_key_down then
		state.combo_key_down = key_down
		Core.log("combo_key=" .. tostring(key_down) .. " captured=" .. tostring(captured) .. " alive=" .. tostring(alive))
	end
	if not key_down or captured or not alive then
		state.target = nil
		combat.shriek_auto = false
		combat.shriek_lost_at = nil
		return
	end

	local prev = state.target
	state.target = Target.select(me)
	if state.target ~= prev and state.target then
		Core.log("target: " .. NPC.GetUnitName(state.target))
	end

	Hero.run_combo(me, state.target, now)
end

function script.OnProjectile(data)
	Orbwalker.on_projectile(data)
end

function script.OnUnitAnimationEnd(data)
	Orbwalker.on_animation_end(data)
end

function script.OnUnitInventoryUpdated()
	PanoramaInd.mark_dirty(false)
end

;(function()
	local cm_set = Core.hook_method(CallbacksManager, "set")
	if cm_set then
		cm_set(CallbacksManager, "OnDotaInventoryItemChangedEvent", function()
			PanoramaInd.mark_dirty(false)
		end, "Bex")
		cm_set(CallbacksManager, "OnDotaPortraitAbilityLayoutChangedEvent", function()
			PanoramaInd.mark_dirty(true)
		end, "Bex")
		cm_set(CallbacksManager, "OnPlayerUpdateSelectedUnitsEvent", function()
			PanoramaInd.mark_dirty(true)
		end, "Bex")
		cm_set(CallbacksManager, "OnPreReload", function()
			PanoramaInd.hide_all()
			Visuals.destroy_all_particles()
		end, "Bex")
	end
end)()

function script.OnKeyEvent(data)
	if not Updater.handle_key(data) then return false end
	if PanoramaInd.ready then
		return PanoramaInd.on_key_event(state.hero, data)
	end
	return Visuals.handle_fallback_key(data)
end

function script.OnFrame()
	Updater.draw_panel()
end

function script.OnDraw()
	if not Core.is_bex_hero(state.hero) then return end
	Visuals.update_target_particle(state.hero, state.target)
	Visuals.update_range_displays(state.hero)
	Visuals.draw_lethal_indicator(state.hero)
	if not PanoramaInd.ready then
		Visuals.draw_fallback_indicators(state.hero)
	end
end

function script.OnGameEnd()
	Hero.clear_match()
end

return script
