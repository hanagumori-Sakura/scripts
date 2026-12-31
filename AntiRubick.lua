--[[
     ~ AntiRubick
     ~ automatically casts a configured cover ability after a trigger spell to counter Rubick's Spell Steal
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

local function open_branch(parent, key)
	if parent[key] == nil then parent[key] = {} end
	local branch = parent[key]
	if type(branch) ~= "userdata" or type(branch.to_table) ~= "function" then
		error("Unexpected db value at " .. tostring(key))
	end
	return branch
end

local storage = open_branch(db, "anti_rubick")
local profiles = open_branch(storage, "profiles")

local K = {
	ORDER_ID = "AntiRubick",
	RUBICK_NAME = "npc_dota_hero_rubick",
	MAX_ABILITY_SLOTS = 24,
	SCAN_INTERVAL = 0.5,
	RUBICK_INTERVAL = 0.5,
	TRIGGER_DEBOUNCE = 0.4,
	PENDING_TIMEOUT = 2.0,
	CHANNEL_EXTRA_TIMEOUT = 8.0,
	NOTIFY_DURATION = 1.85,
	ORDER_TARGET_TTL = 3.5,
	DEFAULT_CAST_RANGE = 600,
	DEFAULT_AOE_RADIUS = 300,
	ISLAND_Y = 54,
	ISLAND_COLLAPSED_W = 88,
	ISLAND_COLLAPSED_H = 24,
	ISLAND_EXPANDED_H = 38,
	FONT_NAME = "MuseoSansEx",
	FONT_SIZE = 14,
	FONT_BADGE_SIZE = 12,
	ICON_PREFIX = "panorama/images/spellicons/",
	ICON_SUFFIX = "_png.vtex_c",
}

local IGNORED_ABILITIES = {
	ability_base = true,
	ability_capture = true,
	ability_lamp_use = true,
	ability_pluck_famango = true,
	twin_gate_portal_warp = true,
	plus_high_five = true,
	plus_guild_banner = true,
	generic_hidden = true,
	necronomicon_warrior_last_will = true,
	portal_warp = true,
	fountain_glyph = true,
}

local HERO_PRESETS = {
	npc_dota_hero_hoodwink = {
		triggers = {
			hoodwink_sharpshooter = true,
			hoodwink_sharpshooter_release = true,
		},
		cover = "hoodwink_scurry",
	},
	npc_dota_hero_axe = {
		triggers = {
			axe_culling_blade = true,
		},
		cover = "axe_berserkers_call",
	},
	npc_dota_hero_pudge = {
		triggers = {
			pudge_meat_hook = true,
			pudge_dismember = true,
		},
		cover = "pudge_rot",
	},
	npc_dota_hero_enigma = {
		triggers = {
			enigma_black_hole = true,
		},
		cover = "enigma_demonic_conversion",
	},
	npc_dota_hero_magnataur = {
		triggers = {
			magnataur_reverse_polarity = true,
		},
		cover = "magnataur_empower",
	},
	npc_dota_hero_tidehunter = {
		triggers = {
			tidehunter_ravage = true,
		},
		cover = "tidehunter_anchor_smash",
	},
	npc_dota_hero_earthshaker = {
		triggers = {
			earthshaker_echo_slam = true,
		},
		cover = "earthshaker_enchant_totem",
	},
	npc_dota_hero_faceless_void = {
		triggers = {
			faceless_void_chronosphere = true,
		},
		cover = "faceless_void_time_dilation",
	},
	npc_dota_hero_doom_bringer = {
		triggers = {
			doom_bringer_doom = true,
		},
		cover = "doom_bringer_scorched_earth",
	},
	npc_dota_hero_sand_king = {
		triggers = {
			sandking_epicenter = true,
		},
		cover = "sandking_sand_storm",
	},
}

local localization = qLocalization.new({
	en = {
		ar_group_main = "Main",
		ar_group_hero = "Hero Setup",
		ar_enable = "Enable",
		ar_gear_extra = "Settings",
		ar_debug = "Debug log",
		ar_notify = "On-screen alert",
		ar_only_vs_rubick = "Only vs Rubick",
		ar_only_vs_rubick_tip = "Triggers only when Rubick is on the enemy team.",
		ar_respect_channel = "Wait for channel",
		ar_respect_channel_tip = "Do not interrupt channelled spells unless cover ignores channeling.",
		ar_delay_ms = "Cast delay",
		ar_toggle_restore = "Restore toggle",
		ar_toggle_restore_tip = "Automatically turns off toggle cover spells (e.g. Rot) after a short delay.",
		ar_toggle_restore_ms = "Restore delay",
		ar_range_check = "Rubick range check",
		ar_rubick_range = "Trigger radius",
		ar_trigger_if_hidden = "Trigger if in fog",
		ar_key = "Toggle hotkey",
		ar_bind_name = "AntiRubick",
		ar_point_mode = "Smart cast mode",
		ar_point_smart = "Smart (enemy / cluster)",
		ar_point_self = "Hero position",
		ar_point_cursor = "Cursor position",
		ar_hero_none = "Waiting for hero...",
		ar_hero_fmt = "Hero: %s",
		ar_triggers = "Trigger abilities",
		ar_triggers_tip = "When you cast any checked ability, the cover ability fires right after.",
		ar_cover = "Cover ability",
		ar_cover_tip = "Spell cast immediately after a trigger ability to hide it from Spell Steal.",
		ar_cover_none = "None",
		ar_reset_hero = "Reset hero defaults",
		ar_notify_title = "AntiRubick",
		ar_badge_on = "ON",
		ar_badge_off = "OFF",
	},
	ru = {
		ar_group_main = "Основное",
		ar_group_hero = "Настройка героя",
		ar_enable = "Включить",
		ar_gear_extra = "Параметры",
		ar_debug = "Отладка",
		ar_notify = "Уведомление на экране",
		ar_only_vs_rubick = "Только против Rubick",
		ar_only_vs_rubick_tip = "Срабатывает только если Rubick есть во вражеской команде.",
		ar_respect_channel = "Не сбивать каст",
		ar_respect_channel_tip = "Ждёт окончания поддерживаемого заклинания, если прикрытие не игнорирует ченнелинг.",
		ar_delay_ms = "Задержка каста",
		ar_toggle_restore = "Выключать тогл",
		ar_toggle_restore_tip = "Автоматически выключает тогл-способности прикрытия (например, Rot) после паузы.",
		ar_toggle_restore_ms = "Пауза выключения",
		ar_range_check = "Проверка радиуса Rubick",
		ar_rubick_range = "Радиус угрозы",
		ar_trigger_if_hidden = "Срабатывать в тумане",
		ar_key = "Клавиша вкл/выкл",
		ar_bind_name = "AntiRubick",
		ar_point_mode = "Цель для point/target-скилла",
		ar_point_smart = "Умная (враг / толпа)",
		ar_point_self = "Позиция героя",
		ar_point_cursor = "Позиция курсора",
		ar_hero_none = "Ожидание героя...",
		ar_hero_fmt = "Герой: %s",
		ar_triggers = "Триггер-способности",
		ar_triggers_tip = "После каста любой отмеченной способности сразу нажмётся способность прикрытия.",
		ar_cover = "Способность прикрытия",
		ar_cover_tip = "Способность, которая нажмётся сразу после триггера.",
		ar_cover_none = "Нет",
		ar_reset_hero = "Сбросить настройки героя",
		ar_notify_title = "AntiRubick",
		ar_badge_on = "ВКЛ",
		ar_badge_off = "ВЫКЛ",
	},
})

local UI = localization.WrapLibrary(Menu)
local L = localization.Get

local ui = {}
local state = {
	hero = nil,
	hero_name = nil,
	ability_signature = "",
	trigger_entries = {},
	cover_names = {},
	cover_labels = {},
	ability_snap = {},
	enemy_rubick = nil,
	rubick_checked_at = 0,
	scan_at = 0,
	last_trigger_time = -10,
	last_order_target = nil,
	last_order_pos = nil,
	last_order_time = -10,
	pending = nil,
	toggle_restore = nil,
	notify_title = nil,
	notify_badge = nil,
	notify_color = nil,
	notify_started = 0,
	notify_until = 0,
	font = nil,
	font_bold = nil,
	ui_updating = false,
}

do
	local tab = UI.Create("General", "Main", "AntiRubick")
	tab:Icon("\u{f3ed}")

	local page = tab:Create("Settings")
	local g_main = page:Create("ar_group_main", Enum.GroupSide.Left)
	local g_hero = page:Create("ar_group_hero", Enum.GroupSide.Right)

	ui.enable = g_main:Switch("ar_enable", true, "\u{f011}")
	local g_gear = ui.enable:Gear("ar_gear_extra")
	ui.only_vs_rubick = g_gear:Switch("ar_only_vs_rubick", true, "\u{f06e}")
	ui.only_vs_rubick:ToolTip("ar_only_vs_rubick_tip")
	ui.respect_channel = g_gear:Switch("ar_respect_channel", true, "\u{f017}")
	ui.respect_channel:ToolTip("ar_respect_channel_tip")
	ui.delay_ms = g_gear:Slider("ar_delay_ms", 0, 500, 0, "%d ms")
	ui.delay_ms:Icon("\u{f2f2}")
	ui.toggle_restore = g_gear:Switch("ar_toggle_restore", true, "\u{f021}")
	ui.toggle_restore:ToolTip("ar_toggle_restore_tip")
	ui.toggle_restore_ms = g_gear:Slider("ar_toggle_restore_ms", 100, 1500, 250, "%d ms")
	ui.toggle_restore_ms:Icon("\u{f252}")
	ui.range_check = g_gear:Switch("ar_range_check", false, "\u{f1ce}")
	ui.rubick_range = g_gear:Slider("ar_rubick_range", 600, 3000, 1600, "%d")
	ui.rubick_range:Icon("\u{f337}")
	ui.trigger_if_hidden = g_gear:Switch("ar_trigger_if_hidden", true, "\u{f070}")
	ui.notify = g_gear:Switch("ar_notify", true, "\u{f0f3}")
	ui.debug = g_gear:Switch("ar_debug", false, "\u{f188}")

	ui.key = g_main:Bind("ar_key", Enum.ButtonCode.KEY_NONE, "\u{f11c}")
	ui.key:Properties(L("ar_bind_name"))
	ui.point_mode = g_main:Combo("ar_point_mode", { "ar_point_smart", "ar_point_self", "ar_point_cursor" }, 0)
	ui.point_mode:Icon("\u{f05b}")

	ui.hero_label = g_hero:Label("ar_hero_none", "\u{f007}")
	ui.triggers = g_hero:MultiSelect("ar_triggers", {}, true)
	ui.triggers:Icon("\u{f0e7}")
	ui.triggers:ToolTip("ar_triggers_tip")
	ui.cover = g_hero:Combo("ar_cover", { "ar_cover_none" }, 0)
	ui.cover:Icon("\u{f3ed}")
	ui.cover:ToolTip("ar_cover_tip")
	ui.reset_hero = g_hero:Button("ar_reset_hero", function() end)
end

local function log(text)
	if ui.debug:Get() then
		Log.Write("[AntiRubick] " .. text)
	end
end

local function format_name(raw, hero_name)
	if type(raw) ~= "string" or raw == "" then return "" end
	local clean = raw
	if type(hero_name) == "string" and hero_name ~= "" then
		local short = hero_name:gsub("^npc_dota_hero_", "")
		local prefix = short .. "_"
		if clean:sub(1, #prefix) == prefix then
			clean = clean:sub(#prefix + 1)
		end
	end
	clean = clean:gsub("_", " ")
	clean = clean:gsub("(%a)([%w']*)", function(first, rest)
		return first:upper() .. rest
	end)
	return clean
end

local function ability_icon(name)
	local icon_name = Ability.GetDefaultName(name)
	if type(icon_name) ~= "string" or icon_name == "" then
		icon_name = name
	end
	return K.ICON_PREFIX .. icon_name .. K.ICON_SUFFIX
end

local function has_behavior(behavior, flag)
	return (behavior & flag) ~= 0
end

local IGNORED_PREFIXES = {
	"^seasonal_",
	"^plus_",
	"^special_bonus_",
	"^generic_",
	"^event_",
	"^consumable_",
	"^frostivus",
	"^diretide",
	"^guild_",
	"^crownfall_",
	"^ti%d+_",
	"^ability_",
}

local function is_ignored_ability(name)
	if not name or name == "" or IGNORED_ABILITIES[name] then return true end
	for i = 1, #IGNORED_PREFIXES do
		if name:find(IGNORED_PREFIXES[i]) then
			return true
		end
	end
	return false
end

local function is_usable_ability(ability, hero_name, preset)
	if not ability then return false end
	local name = Ability.GetName(ability)
	if is_ignored_ability(name) then return false end
	if Ability.IsAttributes(ability) then return false end
	if Ability.IsInnatePassive(ability) then return false end
	if Ability.IsPassive(ability) then return false end
	local is_preset_trigger = preset and preset.triggers and preset.triggers[name] == true
	if Ability.IsHidden(ability) and not is_preset_trigger then
		return false
	end
	if Ability.GetLevel(ability) <= 0 and not is_preset_trigger then
		return false
	end
	return true
end

local function is_valid_cover(ability, name)
	if not ability or not name or name == "" then return false end
	if Ability.IsHidden(ability) then return false end
	if Ability.GetLevel(ability) <= 0 then return false end
	local behavior = Ability.GetBehavior(ability)
	if has_behavior(behavior, Enum.AbilityBehavior.DOTA_ABILITY_BEHAVIOR_PASSIVE) then return false end
	if has_behavior(behavior, Enum.AbilityBehavior.DOTA_ABILITY_BEHAVIOR_TOGGLE) then return true end
	if has_behavior(behavior, Enum.AbilityBehavior.DOTA_ABILITY_BEHAVIOR_NO_TARGET) then return true end
	if has_behavior(behavior, Enum.AbilityBehavior.DOTA_ABILITY_BEHAVIOR_POINT) then return true end
	if has_behavior(behavior, Enum.AbilityBehavior.DOTA_ABILITY_BEHAVIOR_UNIT_TARGET) then return true end
	return false
end

local function find_ability_by_name(hero, target_name)
	if not hero or not target_name or target_name == "" then return nil end
	for i = 0, K.MAX_ABILITY_SLOTS do
		local ability = NPC.GetAbilityByIndex(hero, i)
		if ability and Ability.GetName(ability) == target_name then
			return ability
		end
	end
	return nil
end

local function collect_hero_abilities(hero, hero_name)
	local preset = HERO_PRESETS[hero_name]
	local seen = {}
	local triggers = {}
	local covers = {}
	local sig_parts = {}

	for i = 0, K.MAX_ABILITY_SLOTS do
		local ability = NPC.GetAbilityByIndex(hero, i)
		if is_usable_ability(ability, hero_name, preset) then
			local name = Ability.GetName(ability)
			if not seen[name] then
				seen[name] = true
				local label = format_name(name, hero_name)
				local behavior = Ability.GetBehavior(ability)
				local is_ult = Ability.IsUltimate(ability)
				triggers[#triggers + 1] = {
					name = name,
					label = label,
					icon = ability_icon(name),
					is_ult = is_ult,
					behavior = behavior,
				}
				sig_parts[#sig_parts + 1] = name .. ":" .. tostring(Ability.GetLevel(ability))
				if is_valid_cover(ability, name) then
					covers[#covers + 1] = {
						name = name,
						label = label,
						is_ult = is_ult,
						behavior = behavior,
						cooldown_len = Ability.GetCooldownLength(ability),
					}
				end
			end
		end
	end

	return triggers, covers, table.concat(sig_parts, "|")
end

local function pick_default_cover(covers, hero_name)
	local preset = HERO_PRESETS[hero_name]
	if preset and preset.cover then
		for _, entry in ipairs(covers) do
			if entry.name == preset.cover then
				return entry.name
			end
		end
	end

	local best_name = ""
	local best_score = -1000
	for _, entry in ipairs(covers) do
		local score = 0
		if not entry.is_ult then score = score + 50 end
		if has_behavior(entry.behavior, Enum.AbilityBehavior.DOTA_ABILITY_BEHAVIOR_TOGGLE) then
			score = score + 35
		end
		if has_behavior(entry.behavior, Enum.AbilityBehavior.DOTA_ABILITY_BEHAVIOR_IGNORE_CHANNEL) then
			score = score + 25
		end
		if has_behavior(entry.behavior, Enum.AbilityBehavior.DOTA_ABILITY_BEHAVIOR_NO_TARGET) then
			score = score + 30
		end
		if has_behavior(entry.behavior, Enum.AbilityBehavior.DOTA_ABILITY_BEHAVIOR_IMMEDIATE) then
			score = score + 20
		end
		if entry.cooldown_len and entry.cooldown_len > 0 then
			score = score - math.min(entry.cooldown_len, 60) * 0.5
		end
		if score > best_score then
			best_score = score
			best_name = entry.name
		end
	end
	return best_name
end

local function build_default_profile(hero_name, triggers, covers)
	local preset = HERO_PRESETS[hero_name]
	local selected_triggers = {}
	local any_selected = false

	for _, entry in ipairs(triggers) do
		local enabled = false
		if preset and preset.triggers then
			enabled = preset.triggers[entry.name] == true
		else
			enabled = entry.is_ult == true
		end
		selected_triggers[entry.name] = enabled
		if enabled then any_selected = true end
	end

	if not any_selected and #triggers > 0 then
		selected_triggers[triggers[1].name] = true
	end

	return {
		triggers = selected_triggers,
		cover = pick_default_cover(covers, hero_name),
	}
end

local function read_profile(hero_name, triggers, covers)
	local saved = profiles[hero_name]
	if type(saved) ~= "userdata" or type(saved.to_table) ~= "function" then
		return build_default_profile(hero_name, triggers, covers)
	end

	local raw = saved:to_table()
	local result = {
		triggers = {},
		cover = "",
	}

	if type(raw.triggers) == "table" then
		for k, v in pairs(raw.triggers) do
			if type(k) == "string" and type(v) == "boolean" then
				result.triggers[k] = v
			end
		end
	end

	if type(raw.cover) == "string" then
		result.cover = raw.cover
	end

	return result
end

local function save_current_profile()
	if state.ui_updating or not state.hero_name then return end
	local selected = {}
	for _, entry in ipairs(state.trigger_entries) do
		selected[entry.name] = ui.triggers:Get(entry.name) == true
	end
	local cover_idx = ui.cover:Get()
	local cover_name = state.cover_names[cover_idx + 1] or ""
	profiles[state.hero_name] = {
		triggers = selected,
		cover = cover_name,
	}
	log("saved profile for " .. state.hero_name .. " cover=" .. cover_name)
end

local function get_selected_cover_name()
	local idx = ui.cover:Get()
	return state.cover_names[idx + 1] or ""
end

local function refresh_disabled()
	local on = ui.enable:Get()
	local range_on = on and ui.range_check:Get()
	local restore_on = on and ui.toggle_restore:Get()
	ui.only_vs_rubick:Disabled(not on)
	ui.respect_channel:Disabled(not on)
	ui.delay_ms:Disabled(not on)
	ui.toggle_restore:Disabled(not on)
	ui.toggle_restore_ms:Disabled(not restore_on)
	ui.range_check:Disabled(not on)
	ui.rubick_range:Disabled(not range_on)
	ui.trigger_if_hidden:Disabled(not range_on)
	ui.notify:Disabled(not on)
	ui.debug:Disabled(not on)
	ui.key:Disabled(not on)
	ui.point_mode:Disabled(not on)
	ui.triggers:Disabled(not on)
	ui.cover:Disabled(not on)
	ui.reset_hero:Disabled(not on or not state.hero_name)
end

local function refresh_bind_name()
	ui.key:Properties(L("ar_bind_name"))
end

local function rebuild_hero_menu(hero, force_default)
	local hero_name = NPC.GetUnitName(hero)
	local triggers, covers, sig = collect_hero_abilities(hero, hero_name)
	state.hero = hero
	state.hero_name = hero_name
	state.ability_signature = sig
	state.trigger_entries = triggers

	local profile
	if force_default then
		profile = build_default_profile(hero_name, triggers, covers)
		profiles[hero_name] = profile
	else
		profile = read_profile(hero_name, triggers, covers)
	end

	local ms_items = {}
	for _, entry in ipairs(triggers) do
		local enabled = profile.triggers[entry.name] == true
		ms_items[#ms_items + 1] = { entry.name, entry.icon, enabled }
	end

	local cover_names = { "" }
	local cover_labels = { L("ar_cover_none") }
	local cover_index = 0
	for _, entry in ipairs(covers) do
		local idx = #cover_names
		cover_names[idx + 1] = entry.name
		cover_labels[idx + 1] = entry.label
		if entry.name == profile.cover then
			cover_index = idx
		end
	end

	state.cover_names = cover_names
	state.cover_labels = cover_labels

	state.ui_updating = true
	ui.hero_label:Name(string.format(L("ar_hero_fmt"), format_name(hero_name, nil)))
	ui.triggers:Update(ms_items, true, false)
	ui.cover:Update(cover_labels, cover_index)
	state.ui_updating = false

	state.ability_snap = {}
	for _, entry in ipairs(triggers) do
		local ab = find_ability_by_name(hero, entry.name)
		if ab then
			state.ability_snap[entry.name] = {
				cd = Ability.GetCooldown(ab),
				since = Ability.SecondsSinceLastUse(ab),
				charges = Ability.GetCurrentCharges(ab),
			}
		end
	end

	refresh_disabled()
	log("menu rebuilt for " .. hero_name .. " triggers=" .. tostring(#triggers) .. " covers=" .. tostring(#covers))
end

local function refresh_hero_label()
	if state.hero_name then
		ui.hero_label:Name(string.format(L("ar_hero_fmt"), format_name(state.hero_name, nil)))
	else
		ui.hero_label:Name(L("ar_hero_none"))
	end
	if #state.cover_labels > 0 then
		local idx = ui.cover:Get()
		state.cover_labels[1] = L("ar_cover_none")
		state.ui_updating = true
		ui.cover:Update(state.cover_labels, idx)
		state.ui_updating = false
	end
end

local function clear_match()
	state.hero = nil
	state.hero_name = nil
	state.ability_signature = ""
	state.trigger_entries = {}
	state.cover_names = {}
	state.cover_labels = {}
	state.ability_snap = {}
	state.enemy_rubick = nil
	state.rubick_checked_at = 0
	state.scan_at = 0
	state.last_trigger_time = -10
	state.last_order_target = nil
	state.last_order_pos = nil
	state.last_order_time = -10
	state.pending = nil
	state.toggle_restore = nil
	state.notify_title = nil
	state.notify_badge = nil
	state.notify_color = nil
	state.notify_started = 0
	state.notify_until = 0
	state.ui_updating = true
	ui.hero_label:Name(L("ar_hero_none"))
	ui.triggers:Update({}, true, false)
	ui.cover:Update({ L("ar_cover_none") }, 0)
	state.ui_updating = false
	refresh_disabled()
end

local function find_enemy_rubick(hero)
	local heroes = Heroes.GetAll()
	for i = 1, #heroes do
		local enemy = heroes[i]
		if enemy and not Entity.IsSameTeam(hero, enemy) and NPC.GetUnitName(enemy) == K.RUBICK_NAME then
			return enemy
		end
	end
	return nil
end

local function should_counter_rubick(hero, now)
	if not ui.only_vs_rubick:Get() then return true end
	if now - state.rubick_checked_at >= K.RUBICK_INTERVAL then
		state.rubick_checked_at = now
		state.enemy_rubick = find_enemy_rubick(hero)
	end
	local rubick = state.enemy_rubick
	if not rubick then return false end
	if not ui.range_check:Get() then return true end
	if not Entity.IsAlive(rubick) then return false end
	if Entity.IsDormant(rubick) then
		return ui.trigger_if_hidden:Get()
	end
	return NPC.IsEntityInRange(hero, rubick, ui.rubick_range:Get())
end

local function show_status_notify(enabled, now)
	if not ui.notify:Get() then return end
	state.notify_title = L("ar_notify_title")
	state.notify_badge = enabled and L("ar_badge_on") or L("ar_badge_off")
	state.notify_color = enabled and Color(52, 211, 153, 255) or Color(248, 113, 113, 255)
	state.notify_started = now
	state.notify_until = now + K.NOTIFY_DURATION
end

local function show_notify(trigger_name, cover_name, now)
	if not ui.notify:Get() then return end
	local t_label = format_name(trigger_name, state.hero_name)
	local c_label = format_name(cover_name, state.hero_name)
	state.notify_title = t_label
	state.notify_badge = c_label
	state.notify_color = Color(96, 165, 250, 255)
	state.notify_started = now
	state.notify_until = now + K.NOTIFY_DURATION
end

local function queue_cover_cast(trigger_name, now)
	if now - state.last_trigger_time < K.TRIGGER_DEBOUNCE then return end
	local cover_name = get_selected_cover_name()
	if cover_name == "" or cover_name == trigger_name then return end
	if not ui.triggers:Get(trigger_name) then return end
	if not should_counter_rubick(state.hero, now) then return end

	state.last_trigger_time = now
	local delay_sec = ui.delay_ms:Get() / 1000.0
	local extra_timeout = NPC.IsChannellingAbility(state.hero) and K.CHANNEL_EXTRA_TIMEOUT or 0
	state.pending = {
		trigger_name = trigger_name,
		cover_name = cover_name,
		fire_at = now + delay_sec,
		expire_at = now + delay_sec + K.PENDING_TIMEOUT + extra_timeout,
	}
	log("queued cover=" .. cover_name .. " for trigger=" .. trigger_name)
end

local function get_cover_cast_range(ability)
	local range = Ability.GetCastRange(ability)
	if not range or range <= 0 then
		return K.DEFAULT_CAST_RANGE
	end
	return range
end

local function get_cover_aoe_radius(ability)
	local keys = { "radius", "aoe", "area", "aoe_radius", "width", "start_width" }
	for i = 1, #keys do
		local val = Ability.GetLevelSpecialValueFor(ability, keys[i])
		if val and val > 40 then
			return val
		end
	end
	return K.DEFAULT_AOE_RADIUS
end

local function is_valid_hero_target(unit)
	if not unit or not Entity.IsAlive(unit) or Entity.IsDormant(unit) then
		return false
	end
	if NPC.IsIllusion(unit) then
		return false
	end
	if NPC.HasState(unit, Enum.ModifierState.MODIFIER_STATE_UNTARGETABLE) then
		return false
	end
	if NPC.HasState(unit, Enum.ModifierState.MODIFIER_STATE_INVULNERABLE) then
		return false
	end
	return true
end

local function get_reference_pos(now)
	if state.last_order_pos and now - state.last_order_time <= K.ORDER_TARGET_TTL then
		return state.last_order_pos
	end
	return Input.GetWorldCursorPos()
end

local function find_best_cluster_pos(units, aoe_radius, ref_pos)
	local best_pos = nil
	local best_count = 0
	local best_dist = math.huge
	local count = #units
	if count == 0 then return nil, 0 end

	for i = 1, count do
		local anchor = Entity.GetAbsOrigin(units[i])
		local in_aoe = 0
		local sum_x, sum_y, sum_z = 0, 0, 0
		for j = 1, count do
			local pos = Entity.GetAbsOrigin(units[j])
			if anchor:Distance(pos) <= aoe_radius then
				in_aoe = in_aoe + 1
				sum_x = sum_x + pos.x
				sum_y = sum_y + pos.y
				sum_z = sum_z + pos.z
			end
		end
		local center = Vector(sum_x / in_aoe, sum_y / in_aoe, sum_z / in_aoe)
		local dist = ref_pos and center:Distance(ref_pos) or 0
		if in_aoe > best_count or (in_aoe == best_count and dist < best_dist) then
			best_count = in_aoe
			best_dist = dist
			best_pos = center
		end
	end
	return best_pos, best_count
end

local function collect_valid_heroes(hero_pos, cast_range, my_team, team_type)
	local raw = Heroes.InRadius(hero_pos, cast_range, my_team, team_type, true, true)
	local list = {}
	for i = 1, #raw do
		local h = raw[i]
		if is_valid_hero_target(h) then
			list[#list + 1] = h
		end
	end
	return list
end

local function find_best_point_pos(hero, cover_ability, target_team, now)
	local mode = ui.point_mode:Get()
	if mode == 1 then
		return Entity.GetAbsOrigin(hero)
	end
	if mode == 2 then
		return Input.GetWorldCursorPos()
	end

	local hero_pos = Entity.GetAbsOrigin(hero)
	local my_team = Entity.GetTeamNum(hero)
	local cast_range = get_cover_cast_range(cover_ability)
	local aoe_radius = get_cover_aoe_radius(cover_ability)
	local ref_pos = get_reference_pos(now)
	local can_enemy = (target_team & Enum.TargetTeam.DOTA_UNIT_TARGET_TEAM_ENEMY) ~= 0
		or target_team == Enum.TargetTeam.DOTA_UNIT_TARGET_TEAM_NONE
	local can_friendly = (target_team & Enum.TargetTeam.DOTA_UNIT_TARGET_TEAM_FRIENDLY) ~= 0

	if can_enemy then
		local enemies = collect_valid_heroes(hero_pos, cast_range, my_team, Enum.TeamType.TEAM_ENEMY)
		if #enemies > 0 then
			local pos = find_best_cluster_pos(enemies, aoe_radius, ref_pos)
			if pos then return pos end
		end
	end

	if can_friendly then
		local allies = collect_valid_heroes(hero_pos, cast_range, my_team, Enum.TeamType.TEAM_FRIEND)
		if #allies > 0 then
			local pos = find_best_cluster_pos(allies, aoe_radius, ref_pos)
			if pos then return pos end
		end
		return hero_pos
	end

	return nil
end

local function find_best_unit_target(hero, cover_ability, target_team, now)
	local hero_pos = Entity.GetAbsOrigin(hero)
	local my_team = Entity.GetTeamNum(hero)
	local cast_range = get_cover_cast_range(cover_ability)
	local ref_pos = get_reference_pos(now)
	local can_enemy = (target_team & Enum.TargetTeam.DOTA_UNIT_TARGET_TEAM_ENEMY) ~= 0
	local can_friendly = (target_team & Enum.TargetTeam.DOTA_UNIT_TARGET_TEAM_FRIENDLY) ~= 0
	local recent_target = (state.last_order_target and now - state.last_order_time <= K.ORDER_TARGET_TTL)
		and state.last_order_target or nil

	if can_enemy then
		if recent_target and not Entity.IsSameTeam(hero, recent_target)
			and is_valid_hero_target(recent_target)
			and NPC.IsEntityInRange(hero, recent_target, cast_range) then
			return recent_target
		end
		local enemies = collect_valid_heroes(hero_pos, cast_range, my_team, Enum.TeamType.TEAM_ENEMY)
		local best_enemy = nil
		local best_dist = math.huge
		for i = 1, #enemies do
			local e = enemies[i]
			local dist = Entity.GetAbsOrigin(e):Distance(ref_pos)
			if dist < best_dist then
				best_dist = dist
				best_enemy = e
			end
		end
		if best_enemy then return best_enemy end
	end

	if can_friendly then
		if recent_target and Entity.IsSameTeam(hero, recent_target)
			and is_valid_hero_target(recent_target)
			and NPC.IsEntityInRange(hero, recent_target, cast_range) then
			return recent_target
		end
		local allies = collect_valid_heroes(hero_pos, cast_range, my_team, Enum.TeamType.TEAM_FRIEND)
		local best_ally = nil
		local lowest_pct = 0.85
		for i = 1, #allies do
			local a = allies[i]
			local max_hp = Entity.GetMaxHealth(a)
			if max_hp > 0 then
				local pct = Entity.GetHealth(a) / max_hp
				if pct < lowest_pct then
					lowest_pct = pct
					best_ally = a
				end
			end
		end
		if best_ally then return best_ally end
		return hero
	end

	return nil
end

local function try_cast_cover(hero, cover_ability, cover_name, now)
	local behavior = Ability.GetBehavior(cover_ability)
	local is_toggle = has_behavior(behavior, Enum.AbilityBehavior.DOTA_ABILITY_BEHAVIOR_TOGGLE)

	if is_toggle then
		local toggled = Ability.GetToggleState(cover_ability)
		Ability.Toggle(cover_ability, false, false, true, K.ORDER_ID)
		if ui.toggle_restore:Get() then
			state.toggle_restore = {
				name = cover_name,
				restore_at = now + ui.toggle_restore_ms:Get() / 1000.0,
				desired_state = toggled,
			}
		end
		return true, "ok"
	end

	if Ability.CanBeExecuted(cover_ability) ~= Enum.AbilityCastResult.READY then
		return false, "busy"
	end

	if has_behavior(behavior, Enum.AbilityBehavior.DOTA_ABILITY_BEHAVIOR_NO_TARGET) then
		Ability.CastNoTarget(cover_ability, false, false, true, K.ORDER_ID)
		return true, "ok"
	end

	local target_team = Ability.GetTargetTeam(cover_ability)

	if has_behavior(behavior, Enum.AbilityBehavior.DOTA_ABILITY_BEHAVIOR_POINT) then
		local pos = find_best_point_pos(hero, cover_ability, target_team, now)
		if not pos then
			return false, "no_target"
		end
		Ability.CastPosition(cover_ability, pos, false, false, true, K.ORDER_ID, false)
		return true, "ok"
	end

	if has_behavior(behavior, Enum.AbilityBehavior.DOTA_ABILITY_BEHAVIOR_UNIT_TARGET) then
		local target = find_best_unit_target(hero, cover_ability, target_team, now)
		if not target then
			return false, "no_target"
		end
		Ability.CastTarget(cover_ability, target, false, false, true, K.ORDER_ID)
		return true, "ok"
	end

	return false, "unsupported"
end

local function process_pending(hero, now)
	local pending = state.pending
	if not pending then return end
	if now > pending.expire_at or not Entity.IsAlive(hero) then
		log("pending expired for " .. pending.cover_name)
		state.pending = nil
		return
	end
	if now < pending.fire_at then return end

	local cover_ab = find_ability_by_name(hero, pending.cover_name)
	if not cover_ab then
		state.pending = nil
		return
	end

	local behavior = Ability.GetBehavior(cover_ab)
	local ignore_channel = has_behavior(behavior, Enum.AbilityBehavior.DOTA_ABILITY_BEHAVIOR_IGNORE_CHANNEL)
	local ignore_silence = has_behavior(behavior, Enum.AbilityBehavior.DOTA_ABILITY_BEHAVIOR_IGNORE_SILENCE)

	if ui.respect_channel:Get() and NPC.IsChannellingAbility(hero) and not ignore_channel then
		return
	end
	if NPC.IsStunned(hero) or NPC.HasState(hero, Enum.ModifierState.MODIFIER_STATE_HEXED) then
		return
	end
	if NPC.IsSilenced(hero) and not ignore_silence then
		return
	end

	local ok, reason = try_cast_cover(hero, cover_ab, pending.cover_name, now)
	if ok then
		log("cast cover=" .. pending.cover_name .. " after trigger=" .. pending.trigger_name)
		show_notify(pending.trigger_name, pending.cover_name, now)
		state.pending = nil
	elseif reason == "no_target" or reason == "unsupported" then
		log("skipped cover=" .. pending.cover_name .. " reason=" .. tostring(reason))
		state.pending = nil
	else
		if Ability.GetCooldown(cover_ab) > 0.1 or not Ability.IsOwnersManaEnough(cover_ab) then
			log("cover unavailable: " .. pending.cover_name)
			state.pending = nil
		end
	end
end

local function process_toggle_restore(hero, now)
	local tr = state.toggle_restore
	if not tr then return end
	if now < tr.restore_at then return end
	state.toggle_restore = nil
	if not Entity.IsAlive(hero) then return end
	local ab = find_ability_by_name(hero, tr.name)
	if not ab then return end
	if Ability.GetToggleState(ab) ~= tr.desired_state then
		Ability.Toggle(ab, false, false, true, K.ORDER_ID)
		log("restored toggle=" .. tr.name)
	end
end

local function watch_triggers(hero, now)
	for _, entry in ipairs(state.trigger_entries) do
		local ab = find_ability_by_name(hero, entry.name)
		if ab then
			local cd = Ability.GetCooldown(ab)
			local since = Ability.SecondsSinceLastUse(ab)
			local charges = Ability.GetCurrentCharges(ab)
			local prev = state.ability_snap[entry.name]
			if prev then
				local started_cd = cd > prev.cd + 0.05 and prev.cd <= 0.05
				local recent_use = since >= 0 and since < 0.35 and (prev.since < 0 or prev.since >= 0.5 or since < prev.since)
				local spent_charge = charges < prev.charges and prev.charges > 0
				if started_cd or recent_use or spent_charge then
					queue_cover_cast(entry.name, now)
				end
			end
			state.ability_snap[entry.name] = {
				cd = cd,
				since = since,
				charges = charges,
			}
		end
	end
end

ui.enable:SetCallback(refresh_disabled, true)
ui.range_check:SetCallback(refresh_disabled)
ui.toggle_restore:SetCallback(refresh_disabled)
ui.triggers:SetCallback(save_current_profile)
ui.cover:SetCallback(save_current_profile)
ui.reset_hero:SetCallback(function()
	if state.hero then
		rebuild_hero_menu(state.hero, true)
	end
end)

do
	local language = Menu.Find("SettingsHidden", "", "", "", "Main", "Language")
	if language then
		language:SetCallback(function()
			refresh_bind_name()
			refresh_hero_label()
		end)
	end
end

local script = {}

function script.OnUpdate()
	if ui.key:IsPressed() and not Input.IsInputCaptured() then
		local next_state = not ui.enable:Get()
		ui.enable:Set(next_state)
		refresh_disabled()
		show_status_notify(next_state, GameRules.GetGameTime())
		log("toggled via hotkey: " .. tostring(next_state))
	end

	if not ui.enable:Get() then return end

	local hero = Heroes.GetLocal()
	if not hero then
		if state.hero then clear_match() end
		return
	end

	local now = GameRules.GetGameTime()
	if hero ~= state.hero then
		clear_match()
		rebuild_hero_menu(hero, false)
	elseif now >= state.scan_at then
		state.scan_at = now + K.SCAN_INTERVAL
		local _, _, sig = collect_hero_abilities(hero, state.hero_name)
		if sig ~= state.ability_signature then
			rebuild_hero_menu(hero, false)
		end
	end

	if not Entity.IsAlive(hero) then
		state.pending = nil
		state.toggle_restore = nil
		return
	end

	watch_triggers(hero, now)
	process_pending(hero, now)
	process_toggle_restore(hero, now)
end

function script.OnPrepareUnitOrders(data)
	if not ui.enable:Get() then return true end
	if not data or not data.ability then return true end
	if data.identifier == K.ORDER_ID then return true end
	local hero = state.hero or Heroes.GetLocal()
	if not hero or data.npc ~= hero then return true end

	local now = GameRules.GetGameTime()
	local name = Ability.GetName(data.ability)
	if name and ui.triggers:Get(name) then
		if data.order == Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_TARGET and data.target and Entity.IsNPC(data.target) then
			state.last_order_target = data.target
			state.last_order_pos = Entity.GetAbsOrigin(data.target)
			state.last_order_time = now
		elseif (data.order == Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_POSITION
			or data.order == Enum.UnitOrder.DOTA_UNIT_ORDER_VECTOR_TARGET_POSITION)
			and data.position then
			state.last_order_target = nil
			state.last_order_pos = data.position
			state.last_order_time = now
		end
	end

	if data.order == Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_NO_TARGET and name and name:find("_release$") then
		queue_cover_cast(name, now)
	end
	return true
end

function script.OnDraw()
	if not ui.notify:Get() or not state.notify_title then return end
	local now = GameRules.GetGameTime()
	local elapsed = now - state.notify_started
	local remaining = state.notify_until - now
	if remaining <= 0 or elapsed < 0 then
		state.notify_title = nil
		state.notify_badge = nil
		return
	end

	if not state.font then
		state.font = Render.LoadFont(K.FONT_NAME, Enum.FontCreate.FONTFLAG_ANTIALIAS, Enum.FontWeight.MEDIUM)
	end
	if not state.font_bold then
		state.font_bold = Render.LoadFont(K.FONT_NAME, Enum.FontCreate.FONTFLAG_ANTIALIAS, Enum.FontWeight.SEMIBOLD)
	end

	local open_t = math.min(1, elapsed / 0.24)
	local close_t = math.min(1, remaining / 0.28)
	local open_ease = 1 - (1 - open_t) ^ 3
	local close_ease = close_t * close_t * (3 - 2 * close_t)
	local morph = math.min(open_ease, close_ease)
	local content_a = math.max(0, math.min(1, (morph - 0.35) / 0.65))

	local accent = state.notify_color or Color(96, 165, 250, 255)
	local title = state.notify_title
	local badge = state.notify_badge or ""

	local title_sz = Render.TextSize(state.font_bold, K.FONT_SIZE, title)
	local badge_sz = Render.TextSize(state.font, K.FONT_BADGE_SIZE, badge)
	local badge_pad_x = 9
	local badge_h = 22
	local badge_w = badge_sz.x + badge_pad_x * 2
	local gap = 10
	local dot_area = 26
	local side_pad = 14
	local target_w = side_pad + dot_area + title_sz.x + gap + badge_w + side_pad

	local w = K.ISLAND_COLLAPSED_W + (target_w - K.ISLAND_COLLAPSED_W) * morph
	local h = K.ISLAND_COLLAPSED_H + (K.ISLAND_EXPANDED_H - K.ISLAND_COLLAPSED_H) * morph
	local rounding = h * 0.5

	local screen = Render.ScreenSize()
	local cx = screen.x * 0.5
	local cy = K.ISLAND_Y
	local p1 = Vec2(cx - w * 0.5, cy - h * 0.5)
	local p2 = Vec2(cx + w * 0.5, cy + h * 0.5)

	local bg_alpha = math.floor(245 * math.min(1, morph * 1.4))
	local border_alpha = math.floor(38 * math.min(1, morph * 1.3))
	local shadow_alpha = math.floor(130 * math.min(1, morph * 1.3))

	Render.Shadow(p1, p2, Color(0, 0, 0, shadow_alpha), 18, rounding)
	Render.FilledRect(p1, p2, Color(7, 7, 10, bg_alpha), rounding)
	Render.Rect(p1, p2, Color(255, 255, 255, border_alpha), rounding, Enum.DrawFlags.None, 1.0)

	if content_a <= 0.01 then return end

	local text_alpha = math.floor(255 * content_a)
	local dot_x = p1.x + side_pad + 8
	local dot_y = cy

	Render.FilledCircle(Vec2(dot_x, dot_y), 8.5, Color(accent.r, accent.g, accent.b, math.floor(55 * content_a)))
	Render.FilledCircle(Vec2(dot_x, dot_y), 4.2, Color(accent.r, accent.g, accent.b, text_alpha))

	local title_x = p1.x + side_pad + dot_area
	local title_y = cy - title_sz.y * 0.5
	Render.Text(state.font_bold, K.FONT_SIZE, title, Vec2(title_x, title_y), Color(245, 247, 252, text_alpha))

	local badge_x1 = p2.x - side_pad - badge_w
	local badge_y1 = cy - badge_h * 0.5
	Render.FilledRect(
		Vec2(badge_x1, badge_y1),
		Vec2(badge_x1 + badge_w, badge_y1 + badge_h),
		Color(accent.r, accent.g, accent.b, math.floor(42 * content_a)),
		badge_h * 0.5
	)
	Render.Rect(
		Vec2(badge_x1, badge_y1),
		Vec2(badge_x1 + badge_w, badge_y1 + badge_h),
		Color(accent.r, accent.g, accent.b, math.floor(110 * content_a)),
		badge_h * 0.5,
		Enum.DrawFlags.None,
		1.0
	)
	Render.Text(
		state.font,
		K.FONT_BADGE_SIZE,
		badge,
		Vec2(badge_x1 + badge_pad_x, cy - badge_sz.y * 0.5),
		Color(accent.r, accent.g, accent.b, text_alpha)
	)
end

function script.OnGameEnd()
	clear_match()
end

return script
